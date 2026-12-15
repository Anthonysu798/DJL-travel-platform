"""Source-only inputs shared by local reproducibility and internal build tools."""
from pathlib import Path

CACHE = {
    'node_modules', '.next', '.dart_tool', '.gradle', '.idea', 'build', 'Pods',
    'ephemeral', '.symlinks', '.git', '__pycache__', '.swiftpm', 'xcuserdata',
    'DerivedData', '.kotlin', 'coverage', '.vscode', '.cxx', '.impeccable',
    'failures', 'artifacts', 'outputs', '.pytest_cache',
}
GENERATED = {
    'local.properties', 'Generated.xcconfig', 'flutter_export_environment.sh',
    '.flutter-plugins-dependencies', '.DS_Store', 'next-env.d.ts',
    'GeneratedPluginRegistrant.java', 'GeneratedPluginRegistrant.h',
    'GeneratedPluginRegistrant.m', 'key.properties', '.npmrc', '.netrc',
}
NON_SOURCE = ('.tsbuildinfo', '.iml', '.pyc', '.keystore', '.jks', '.pem',
              '.p12', '.p8', '.mobileprovision', '.log', '.key')


def excluded(path):
    name = path.name
    return (name in CACHE or name in GENERATED or name.endswith(NON_SOURCE)
            or (name.startswith('.env') and not name.endswith('.example'))
            or path.is_symlink())


def ignore(folder, names):
    return [name for name in names if excluded(Path(folder) / name)]
