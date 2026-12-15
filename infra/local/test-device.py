#!/usr/bin/env python3
"""Run synthetic Flutter journeys in a fresh application on a booted QA simulator or emulator."""
import argparse
import json
import os
from pathlib import Path
import re
import runpy
import secrets
import shutil
import subprocess
import tempfile

LOCAL = Path(__file__).resolve().parent
builder = runpy.run_path(str(LOCAL / 'internal-candidate.py'))


def android_ready(serial, env):
    sdk = env.get('ANDROID_HOME') or env.get('ANDROID_SDK_ROOT') or Path.home() / 'Library/Android/sdk'
    adb = Path(sdk) / 'platform-tools/adb'
    if not re.fullmatch('emulator-[0-9]+', serial):
        return False

    def prop(name):
        return subprocess.check_output([adb, '-s', serial, 'shell', 'getprop', name],
                                       text=True, timeout=15, env=env).strip()

    return (prop('sys.boot_completed') == '1' and prop('ro.kernel.qemu') == '1'
            and prop('ro.product.cpu.abi') == 'arm64-v8a' and int(prop('ro.build.version.sdk')) >= 34)


def ios_ready(udid, env):
    if not re.fullmatch(r'[0-9a-fA-F-]{36}', udid):
        return False
    inventory = json.loads(subprocess.check_output(
        ['xcrun', 'simctl', 'list', 'devices', 'booted', '-j'], env=env))
    return any(device['udid'] == udid and device['state'] == 'Booted'
               for runtime, devices in inventory['devices'].items() if '.iOS-' in runtime for device in devices)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument('--ios-simulator', help='Booted iOS Simulator UDID')
    group.add_argument('--android-emulator', help='Booted emulator-NNNN, Android 14 or newer, ARM64')
    args = parser.parse_args()
    env = builder['build_environment']()
    serial = args.ios_simulator or args.android_emulator
    ready = ios_ready if args.ios_simulator else android_ready
    if not ready(serial, env):
        parser.error('Select a supported, booted QA simulator or emulator. Physical devices are excluded.')
    flutter = shutil.which('flutter')
    if not flutter:
        parser.error('Flutter SDK required.')
    tests = ['install_check', 'booking_journey', 'picker_close']
    if args.android_emulator:
        tests.append('predictive_back')
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix='djl-device-') as scratch:
        product = 'com.djltravel.qa.checks' + secrets.token_hex(5)
        app = builder['stage'](Path(scratch), 'standalone', device_test_id=product)
        if args.android_emulator:
            wrapper = app/'android/gradlew'
            command = 'org.gradle.wrapper.GradleWrapperMain "$@"'
            script = wrapper.read_text()
            if script.count(command) != 1:
                raise ValueError('Review the Gradle wrapper before running the offline tests.')
            wrapper.write_text(script.replace(command, 'org.gradle.wrapper.GradleWrapperMain --offline --max-workers=2 "$@"'))
        def run(*command):
            subprocess.run([flutter, '--suppress-analytics', '--no-version-check', *command],
                           cwd=app, env=env, check=True)
        run('pub', 'get', '--offline', '--enforce-lockfile')
        run('test', '--no-pub', '--reporter', 'expanded', '--timeout', '6m', '-d', serial,
            *[f'integration_test/{name}_test.dart' for name in tests])
        if args.android_emulator:
            installed = subprocess.check_output(
                [Path(env.get('ANDROID_HOME') or env.get('ANDROID_SDK_ROOT') or Path.home() / 'Library/Android/sdk')
                 / 'platform-tools/adb','-s',serial,'shell','pm','list','packages',product], env=env, text=True)
            if f'package:{product}' in installed.splitlines():
                raise RuntimeError('Integration package still installed. Review Flutter cleanup.')


if __name__ == '__main__':
    main()
