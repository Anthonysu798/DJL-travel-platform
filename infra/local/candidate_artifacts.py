"""Validate the binary handoff, independently of build command arguments."""
from pathlib import PurePosixPath
import plistlib
import re
import stat
import zipfile

TARGETS = {
    'shop': ('apps/travel_host', 'Shop QA', 'com.djltravel.qa.shop'),
    'standalone': ('apps/mobile', 'Travel QA', 'com.djltravel.qa.standalone'),
}


def verify_badging(badging, target, number):
    _, label, app_id = TARGETS[target]
    if (not badging.startswith(f"package: name='{app_id}' versionCode='{number}' ")
            or f"application-label:'{label}'" not in badging.splitlines()
            or 'application-debuggable' not in badging.splitlines()
            or "native-code: 'arm64-v8a'" not in badging.splitlines()):
        raise ValueError('Unexpected Android identity, build number, build mode or ABI.')


def inspect_package(path, platform, target, number, port):
    """Reject an incomplete, mislabeled or mixed product before recording it."""
    _, label, app_id = TARGETS[target]
    host = target == 'shop'
    with zipfile.ZipFile(path) as bundle:
        names = set()
        for entry in bundle.infolist():
            name = PurePosixPath(entry.filename)
            if any(part.lower().startswith('stripe') and part.endswith('.framework') for part in name.parts):
                raise ValueError('The mock product contains an unexpected card framework.')
            if name.suffix == '.dex' and re.search(rb'Lcom/(?:stripe/android|flutter/stripe)/', bundle.read(entry)):
                raise ValueError('The mock product contains an unexpected card SDK.')
            if (name.is_absolute() or '..' in name.parts or '\\' in entry.filename
                    or stat.S_ISLNK(entry.external_attr >> 16) or entry.filename in names
                    or name.name.startswith(('._', '.env')) or name.name == 'key.properties'
                    or name.suffix.lower() in ('.pem', '.jks', '.keystore', '.p8', '.p12', '.key', '.mobileprovision')):
                raise ValueError('Unexpected metadata or private material in a package.')
            names.add(entry.filename)

        if platform == 'android':
            abis = {name.split('/')[1] for name in names if name.startswith('lib/') and name.endswith('.so')}
            if abis != {'arm64-v8a'} or 'lib/arm64-v8a/libflutter.so' not in names:
                raise ValueError('Every advertised Android ABI must have the intended Flutter engine.')
            assets = 'assets/flutter_assets/'
            address = f'http://10.0.2.2:{port}'
        elif platform == 'ios':
            info = plistlib.loads(bundle.read('Runner.app/Info.plist'))
            expected = [{'CFBundleURLName': app_id, 'CFBundleURLSchemes': ['djltravelqa']}] if host else []
            if (info.get('CFBundleIdentifier') != app_id or info.get('CFBundleVersion') != str(number)
                    or info.get('CFBundleDisplayName') != label
                    or info.get('CFBundleSupportedPlatforms') != ['iPhoneSimulator']
                    or info.get('NSAppTransportSecurity') != {'NSAllowsLocalNetworking': True}
                    or (host and info.get('FlutterDeepLinkingEnabled') is not False)
                    or info.get('CFBundleURLTypes', []) != expected):
                raise ValueError('Unexpected simulator identity, version, network policy or scheme.')
            assets = 'Runner.app/Frameworks/App.framework/flutter_assets/'
            address = f'http://127.0.0.1:{port}'
        else:
            raise ValueError('Unknown platform.')

        font = ('packages/djl_travel/' if host else '') + 'assets/fonts/Geist-Latin.ttf'
        resources = [font, *[f'packages/djl_languages/messages/{code}.json'
                             for code in ('fr', 'es', 'zh-Hans', 'zh-Hant')]]
        if any(assets + resource not in names or not bundle.getinfo(assets + resource).file_size for resource in resources):
            raise ValueError('Missing Travel asset in handoff.')
        # This checks the embedded address, not service availability. The
        # running profile header, capability response and native run are separate gates.
        kernel = bundle.read(assets + 'kernel_blob.bin')
        if b'package:flutter_stripe/' in kernel or b'package:stripe_platform_interface/' in kernel:
            raise ValueError('The mock product links the Dart card plugin.')
        if not re.search(re.escape(address.encode()) + rb'(?![0-9])', kernel) or (b'djltravelqa' in kernel) != host:
            raise ValueError('Unexpected local endpoint or QA host in application code.')
