#!/usr/bin/env python3
"""Create a repeatable source handoff for a matching internal native build."""
import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path
import stat
import subprocess
import sys
import tarfile

import demo
from candidate_artifacts import TARGETS, inspect_package
from source_tree import excluded

ROOT = Path(__file__).resolve().parents[2]
# Include the runtime, tests, build tools, and integration guide. Evidence
# arrives separately after sign-off. No private folders or workspace copies.
TREES = ('apps', 'infra', 'packages', 'services', 'tests', 'tooling', 'docs/operations', 'docs/integrations')
DOCUMENTS = (
    '.nvmrc', '.gitignore', '.dockerignore', 'AGENTS.md', 'PRD.json', 'README.md',
    'SUPER_APP_INTEGRATION.md', 'ARCHITECTURE.md', 'DATABASE_OWNERSHIP.md',
    'MIGRATION_ROLLBACK.md', 'MONOREPO_MIGRATION.md', 'PLATFORM_CONTRACTS.md',
    'DESIGN.md', 'PRODUCT.md', 'docs/design/mobile.md', 'docs/qa/platform-integration.md',
    'docs/qa/testing-strategy.md',
)
# A private database, device dump or unreviewed archive in an otherwise
# legitimate source folder must fail the cut rather than be swept up.
SUFFIXES = set("""png dart svg mjs tsx webp ts json py md sql css xml yaml woff2 yml
    kts txt xcconfig lock mts properties ttf swift storyboard plist xcworkspacedata
    xcsettings pro kt bat podspec h entitlements pbxproj xcscheme sh jpg""".split())
SPECIAL = {'.gitignore', '.metadata', '.env.example', 'gradlew', 'Podfile', 'Dockerfile',
           'djl-travel', 'preview-platform'}


def package_files(root):
    root = Path(root).resolve()
    def walk(folder):
        for path in sorted(folder.iterdir()):
            if excluded(path):
                continue
            if path.is_dir():
                yield from walk(path)
                continue
            relative = path.relative_to(root).as_posix()
            if not path.is_file() or (
                    path.name not in SPECIAL and path.suffix[1:] not in SUFFIXES
                    and relative != 'apps/mobile/android/gradle/wrapper/gradle-wrapper.jar'):
                raise ValueError(f'Unreviewed file in source tree: {relative}')
            yield relative

    for tree in TREES:
        folder = root / tree
        if folder.is_dir():
            if folder.resolve() != folder:
                raise ValueError('Refusing redirected source directory')
            yield from walk(folder)
    for item in DOCUMENTS:
        path = root / item
        if path.is_file() and path.resolve() == path:
            yield item


def archive_source(root, path, spec):
    root = Path(root).resolve()
    demo.validate(spec)
    files = list(package_files(root))
    marker = (json.dumps(spec, sort_keys=True, indent=2) + '\n').encode()
    with path.open('xb') as output, gzip.GzipFile(filename='', mode='wb', fileobj=output, mtime=0, compresslevel=4) as gz:
        with tarfile.open(fileobj=gz, mode='w|') as bundle:
            for filename in [*files, demo.RECORD]:
                info = tarfile.TarInfo('travel/' + filename)
                info.mtime = spec.get('builtAt', 0)
                if filename == demo.RECORD:
                    info.size = len(marker)
                    bundle.addfile(info, io.BytesIO(marker))
                    continue
                source = root / filename
                if source.resolve() != source:
                    raise ValueError('Source changed during packaging')
                with source.open('rb') as stream:
                    details = source.stat()
                    info.size = details.st_size
                    info.mode = 0o755 if details.st_mode & stat.S_IXUSR else 0o644
                    bundle.addfile(info, stream)


def validate_handoff(spec, source):
    demo.validate(spec)
    if spec['source'] != source:
        raise ValueError('Build the native packages from the exact handoff source.')
    suffixes = ['android-arm64.apk', 'ios-simulator-arm64.zip']
    expected = {f'{product}-{suffix}' for product in TARGETS for suffix in suffixes}
    if set(spec.get('artifacts', {})) != expected:
        raise ValueError('Both products on both target platforms are required.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('build', type=Path, help='Directory produced by internal-candidate.py')
    parser.add_argument('output', type=Path, help='New internal source .tar.gz file')
    args = parser.parse_args()
    build = args.build.resolve()
    spec = json.loads((build / 'manifest.json').read_text())
    actual = json.loads(subprocess.check_output([sys.executable,'infra/local/build-id.py','--json'], cwd=ROOT))
    validate_handoff(spec, actual)
    for filename, recorded in spec['artifacts'].items():
        product = filename.split('-')[0]
        file = build / filename
        if (file.is_symlink() or recorded['id'] != TARGETS[product][2] or file.stat().st_size != recorded['bytes']
                or hashlib.sha256(file.read_bytes()).hexdigest() != recorded['sha256']):
            raise ValueError('Package differs from the recorded native build.')
        inspect_package(file, 'android' if file.suffix == '.apk' else 'ios', product, spec['number'], spec['apiPort'])
    archive_source(ROOT, args.output, spec)
    print('Packaged', actual['build'], spec['number'], hashlib.sha256(args.output.read_bytes()).hexdigest())


if __name__ == '__main__':
    main()
