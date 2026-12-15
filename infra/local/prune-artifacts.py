"""Keep artifacts/local to evidence only.

Removes dependency and build caches (node_modules, .next, .dart_tool, build, Pods, ...) from every folder under
artifacts/local, and with --dedupe turns byte-identical files into copy-on-write clones so repeated screenshots and
copied goldens share one set of blocks. Evidence files (screenshots, logs, reports, manifests, hashes, packages) are
never deleted or changed in content.

    python3 infra/local/prune-artifacts.py            # report what would be removed
    python3 infra/local/prune-artifacts.py --apply    # remove caches
    python3 infra/local/prune-artifacts.py --apply --dedupe
"""
import argparse, ctypes, hashlib, os, shutil, subprocess, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TARGET = ROOT / 'artifacts' / 'local'
CACHES = {
    'node_modules', '.next', '.turbo', '.dart_tool', 'build', '.gradle', '.kotlin', '.cxx', 'Pods',
    'DerivedData', 'ephemeral', '.symlinks', '__pycache__', '.pytest_cache', 'xcuserdata', '.swiftpm',
}


def caches(folder):
    for current, dirs, _ in os.walk(folder):
        for name in list(dirs):
            path = Path(current) / name
            if name in CACHES and not path.is_symlink():
                dirs.remove(name)
                yield path


def size(path):
    total = 0
    for current, _, files in os.walk(path):
        for name in files:
            try:
                total += os.lstat(os.path.join(current, name)).st_size
            except OSError:
                pass
    return total


def digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.digest()


_libc = ctypes.CDLL(None, use_errno=True) if sys.platform == 'darwin' else None


def clone(source, dest):
    tmp = dest.with_name(dest.name + '.prune-tmp')
    if _libc is not None and _libc.clonefile(os.fsencode(source), os.fsencode(tmp), 0) == 0:
        pass
    else:
        subprocess.run(['cp', '--reflink=always', str(source), str(tmp)], check=True)
    shutil.copystat(dest, tmp)
    os.replace(tmp, dest)


def dedupe(folder, apply, minimum=64 * 1024):
    by_size = defaultdict(list)
    for current, _, files in os.walk(folder):
        for name in files:
            path = Path(current) / name
            try:
                st = path.lstat()
            except OSError:
                continue
            if path.is_file() and not path.is_symlink() and st.st_size >= minimum:
                by_size[st.st_size].append((path, st.st_ino))
    saved = 0
    for length, group in by_size.items():
        if len(group) < 2:
            continue
        by_hash = defaultdict(list)
        for path, inode in group:
            by_hash[digest(path)].append((path, inode))
        for same in by_hash.values():
            keep, keep_inode = same[0]
            for path, inode in same[1:]:
                if inode == keep_inode:
                    continue
                if apply:
                    clone(keep, path)
                saved += length
    return saved


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--apply', action='store_true', help='Remove caches (default: report only).')
    parser.add_argument('--dedupe', action='store_true', help='Also clone byte-identical files (APFS or reflink file systems).')
    args = parser.parse_args()
    if not TARGET.is_dir():
        print('Nothing to prune: artifacts/local does not exist.')
        return
    found = list(caches(TARGET))
    total = 0
    for path in found:
        bytes_ = size(path)
        total += bytes_
        if args.apply:
            shutil.rmtree(path, ignore_errors=True)
    verb = 'Removed' if args.apply else 'Would remove'
    print(f'{verb} {len(found)} cache folders, {total / 1e9:.2f} GB')
    if args.dedupe:
        saved = dedupe(TARGET, args.apply)
        # Clones made on an earlier run cannot be told apart from full copies, so they are counted again.
        print(f'{"Cloned" if args.apply else "Would clone"} identical copies: {saved / 1e9:.2f} GB '
              '(includes copies already cloned on earlier runs)')


if __name__ == '__main__':
    main()
