"""A source fingerprint independent of checkout path, test outputs and generated caches."""
from pathlib import Path
from hashlib import sha256
import json,sys
root=Path(__file__).resolve().parents[2]
from source_tree import excluded

def sources(folder):
    for p in sorted(folder.iterdir()):
        if excluded(p): continue
        if p.is_dir(): yield from sources(p)
        elif p.is_file(): yield p
def fingerprint(folders):
    h=sha256()
    for base in folders:
        for p in sources(root/base):
            h.update(p.relative_to(root).as_posix().encode()+b'\0')
            h.update(sha256(p.read_bytes()).digest())
    return h.hexdigest()[:16]
build='mock-'+fingerprint(['apps','services','packages','infra'])
if '--json' in sys.argv:
    print(json.dumps({'build':build,'api':fingerprint(['services/api']),'web':fingerprint(['apps/web','packages/contracts/generated','packages/design-tokens','packages/i18n','packages/browser-session']),'staff':fingerprint(['apps/staff','packages/contracts/generated','packages/design-tokens','packages/i18n','packages/browser-session']),'mobile':fingerprint(['apps/mobile','packages/contracts/generated/dart','packages/i18n']),'sampleHost':fingerprint(['apps/travel_host','apps/mobile','packages/contracts/generated/dart','packages/i18n']),'contracts':fingerprint(['packages/contracts'])},indent=2))
else: print(build)
