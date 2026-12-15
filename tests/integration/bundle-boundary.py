"""Check that the active local fixture secrets are absent from internal deliverables."""
import argparse
import os
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[2]
SKIP = {'artifacts', 'node_modules', '.next', '.git', 'build', 'Pods', '.dart_tool', '.gradle', '.symlinks',
        'ephemeral', '.idea', '__pycache__', 'xcuserdata', 'outputs'}


def runtime_state(root, instance):
    path = root / 'artifacts/local'
    if instance:
        if not re.fullmatch(r'[A-Za-z0-9-]{1,40}', instance):
            raise ValueError('Invalid local instance')
        path = path / 'instances' / instance
    if path.resolve() != path:
        raise ValueError('Refusing redirected fixture path')
    return path


def scan_stream(stream, values):
    tail = b''
    overlap = max(map(len, values))
    while part := stream.read(2**20):
        payload = tail + part
        if any(value in payload for value in values):
            raise ValueError('Sensitive fixture material found')
        tail = payload[-overlap:]


def scan_file(path, values):
    if path.is_symlink() or not path.is_file():
        raise ValueError('Expected a regular artifact')
    with path.open('rb') as stream:
        scan_stream(stream, values)


def scan_zip(path, values):
    if path.is_symlink() or not path.is_file():
        raise ValueError('Expected a regular package')
    count = 0
    with zipfile.ZipFile(path) as package:
        for entry in package.infolist():
            if not entry.is_dir():
                with package.open(entry) as stream:
                    scan_stream(stream, values)
                count += 1
    if not count:
        raise ValueError('Empty package')
    return count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native-dir', type=Path, help='Check both internal products and both target platforms.')
    args = parser.parse_args()
    state = runtime_state(ROOT, os.environ.get('DJL_INSTANCE', ''))
    names = ['db-password', 'mock-key', 'staff-identity-key', 'webhook-key', 'idempotency-key', 'lookup-key']
    if (state/'backup-key').exists():
        names.append('backup-key')
    values = []
    for name in names:
        source = state / name
        if source.is_symlink() or not source.is_file():
            raise ValueError('Expected local fixture not present')
        value = source.read_bytes().strip()
        if not 32 <= len(value) <= 512:
            raise ValueError('Invalid local fixture')
        values.append(value)
    count = 0
    for parent, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in SKIP and not (Path(parent)/d).is_symlink()]
        for name in files:
            path = Path(parent) / name
            if not path.is_symlink() and path.is_file():
                scan_file(path, values)
                count += 1
    scripts = 0
    for app in ('web', 'staff'):
        bundles = list((ROOT / 'apps' / app / '.next/static').rglob('*.js'))
        if not bundles:
            raise ValueError('Build both web apps first')
        for path in bundles:
            scan_file(path, values)
        scripts += len(bundles)
    print(f'PASS {len(values)} active runtime secrets absent from {count} source/evidence files and {scripts} compiled public JavaScript files.')

    if args.native_dir:
        entries = 0
        for target in ('standalone','shop'):
            for package in ('android-arm64.apk','ios-simulator-arm64.zip'):
                entries += scan_zip(args.native_dir / f'{target}-{package}', values)
        scan_file(args.native_dir / 'manifest.json', values)
        print(f'PASS same fixture secrets absent from four packages ({entries} decompressed files) and manifest.')
    # Retain the original single-product handoff check when it is present.
    release = state/'release'
    if (release/'djl-travel-debug.apk').exists():
        entries = scan_zip(release/'djl-travel-debug.apk', values)
        ios = [p for p in (release/'Runner.app').rglob('*') if p.is_file() and not p.is_symlink()]
        if not ios:
            raise ValueError('Missing simulator application')
        for p in ios:
            scan_file(p, values)
        print(f'PASS same fixture secrets absent from {entries} decompressed APK entries and {len(ios)} iOS bundle files.')


if __name__ == '__main__':
    main()
