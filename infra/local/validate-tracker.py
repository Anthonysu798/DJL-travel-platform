"""Fail on broken references, cycles or unsupported verification claims."""
import json
from pathlib import Path
doc=json.loads((Path(__file__).resolve().parents[2]/"PRD.json").read_text())
tasks={t['id']:t for t in doc['tasks']}
cases=doc['computer_use_cases']
ids=[t['id'] for t in doc['tasks']]+[c['id'] for t in tasks.values() for c in t['checks']]+[c['id'] for c in cases]
assert len(ids)==len(set(ids))
def visit(key,path):
    assert key not in path, (key,path)
    for dep in tasks[key]['depends_on']: visit(dep,path+[key])
for key,t in tasks.items():
    visit(key,[])
    assert t['status'] in doc['tracking']['states']
    for c in t['checks']:
        assert c['result'] in doc['tracking']['check_results']
        assert c['result']=='not_run' or c['evidence'],c
    if t['status']=='verified':
        assert all(c['result']=='pass' for c in t['checks'])
        assert all(tasks[d]['status']=='verified' for d in t['depends_on'])
for c in cases: assert set(c['task_ids'])<=tasks.keys()
for g in doc['release_gates'].values(): assert set(g['requires'])<=tasks.keys()
print(f"Valid tracker: {len(tasks)} tasks, {len(cases)} journeys")
