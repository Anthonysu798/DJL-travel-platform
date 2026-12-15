"""Index real captured images and the tracker without inferring passes from file counts.

Writes docs/qa/README.md (pass --output to write elsewhere, or --print to write nothing and print it). Tasks are
counted per release gate (PRD.json release_gates): a gate's tasks are the ones its `requires` names, and the mock gate
holds every task no other gate names (its own `requires` is only the HANDOFF task that closes it). A gate with a
docs/qa/<gate>-gate.md report links it.
"""
from pathlib import Path
import argparse, json, sys

root = Path(__file__).resolve().parents[2]
qa = root / 'docs/qa'
GATE_ORDER = ('mock', 'v11', 'v12', 'live')


def gate_tasks(prd: dict) -> dict[str, list[dict]]:
    """Tasks per release gate, in GATE_ORDER then any other gate. A task no named gate claims belongs to the mock gate."""
    gates = prd.get('release_gates', {})
    names = [name for name in GATE_ORDER if name in gates] + sorted(name for name in gates if name not in GATE_ORDER)
    claimed = {task_id: name for name in names if name != 'mock' for task_id in gates[name].get('requires', [])}
    grouped = {name: [] for name in names}
    for task in prd['tasks']:
        gate = claimed.get(task['id'], 'mock')
        grouped.setdefault(gate, []).append(task)
    return grouped


def gate_lines(prd: dict, qa_dir: Path) -> list[str]:
    """One table row per gate: tasks verified of total, the gate status and its report when there is one."""
    gates = prd.get('release_gates', {})
    rows = ['| Release gate | Tasks verified | Gate status | Report |', '| --- | --- | --- | --- |']
    for name, tasks in gate_tasks(prd).items():
        verified = sum(task.get('status') == 'verified' for task in tasks)
        status = gates.get(name, {}).get('status', 'pending')
        report = qa_dir / f'{name}-gate.md'
        link = (f'[{name.upper()} gate report]({report.name})' if report.is_file()
                else 'this page (cases below)' if name == 'mock' else 'none yet')
        rows.append(f'| {name} | {verified} of {len(tasks)} | {status} | {link} |')
    return rows


def images(folder: Path) -> list[Path]:
    return sorted(p for p in folder.glob('*') if p.is_file() and p.suffix.lower() in ['.png', '.jpg', '.jpeg', '.webp'])


def render(prd: dict, qa_dir: Path) -> str:
    cases = prd['computer_use_cases']
    passed = sum(c['result'] == 'pass' for c in cases)
    lines = ['# Release evidence', '',
             '[Current website redesign and previews](travel-desk-redesign.md) · [Website component migration](component-migration.md) · [Coastal theme and native previews](coastal-theme.md)', '',
             'The full mock release-gate results below refer to the qualified baseline build. Each later gate has its own report.', '',
             'The tracker counts tasks per release gate (from `PRD.json` `release_gates`):', '',
             *gate_lines(prd, qa_dir), '',
             f'**{passed} of {len(cases)} Computer Use cases passed.**', '',
             '[Integration runs](lead-runs.md) · [Independent case-by-surface report](independent-evidence.md) · [Service test verdicts](service-checks.json) · [Cross-client ledger](cross-client-ledger.json) · [Native builds](native-clean-build.json) · [Web privacy](web-privacy.md) · [Native specialist runs](mobile-specialist.md)', '',
             '## Cases', '',
             '| Case | Journey | Required surfaces | Tracker result | Captured states |', '| --- | --- | --- | --- | --- |']
    for c in cases:
        links = []
        for surface in c['surfaces']:
            folder = qa_dir / 'screenshots' / surface / c['id']
            n = len(images(folder))
            if n:
                links.append(f"[{surface.replace('_', ' ')} ({n})]({folder.relative_to(qa_dir).as_posix()}/)")
        lines.append('| ' + ' | '.join([c['id'], c['name'], ', '.join(s.replace('_', ' ') for s in c['surfaces']), c['result'],
                                         ', '.join(links) or 'See reviewer disposition']) + ' |')
    lines += ['', '## Capture inventory', '',
              'Each link opens a screen captured from the running browser or native app. A capture documents that state only. The independent report supplies the outcome, fixture and ledger comparison. Supplemental compiled Chromium and specialist checks are listed under their run directories.', '']
    shots = qa_dir / 'screenshots'
    for surface in sorted(shots.iterdir()) if shots.is_dir() else []:
        if not surface.is_dir():
            continue
        lines += ['### ' + surface.name.replace('_', ' ').title(), '']
        for group in sorted(surface.iterdir()):
            if not group.is_dir():
                continue
            files = images(group)
            if not files:
                continue
            entries = ', '.join(f"[{p.stem.replace('-', ' ')}]({p.relative_to(qa_dir).as_posix()})" for p in files)
            lines.append('- **' + group.name + '** ' + entries)
        lines.append('')
    return '\n'.join(lines) + '\n'


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--prd', type=Path, default=root / 'PRD.json', help='tracker to read (default PRD.json)')
    parser.add_argument('--qa-dir', type=Path, default=qa, help='evidence folder whose captures are indexed (default docs/qa)')
    parser.add_argument('--output', type=Path, help='file to write (default <qa-dir>/README.md)')
    parser.add_argument('--print', dest='print_only', action='store_true', help='print the index and write nothing')
    options = parser.parse_args(argv)
    text = render(json.loads(options.prd.read_text()), options.qa_dir)
    if options.print_only:
        sys.stdout.write(text)
    else:
        (options.output or options.qa_dir / 'README.md').write_text(text)
    return 0


if __name__ == '__main__':
    sys.exit(main())
