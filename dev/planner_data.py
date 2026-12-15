"""Build item EP and a bounded druid set catalog from the same upstream DB as Data.lua."""
import hashlib
import math
from functools import lru_cache
import subprocess
import json
import re
import sys
from pathlib import Path

from shard import gear_shard
from self_buffs import BEAR_ITERATIONS, DPS_ITERATIONS
from role_benchmarks import measure
from druid_search import candidates_for
from finalists import expand, HIT_SETS, hit_bonus
from talent_profiles import UPSTREAM_REVISION, reference_rank, validate_profiles

root = Path(__file__).resolve().parents[1]
db_file = Path(sys.argv[1]).resolve()
checkout = db_file.parents[2]
helper = Path(sys.argv[2]).resolve()
db_bytes = db_file.read_bytes()
if (checkout / '.git').exists():
    validate_profiles(checkout)
else:
    # Class jobs receive the DB and revision as one artifact. Also support the original source archive.
    marker = checkout / 'BISFIT_REVISION'
    if marker.exists():
        if marker.read_text().strip() != UPSTREAM_REVISION:
            raise ValueError(f"Expected WoWSims {UPSTREAM_REVISION} in {marker}")
    elif hashlib.sha256(db_bytes).hexdigest() != 'f0c3fbb56720ca66f144abb8e6e1a04f1dc887eb45e93a114b3b69268be92504':
        raise ValueError(f"Expected the WoWSims equipment database from {UPSTREAM_REVISION}")
    validate_profiles()
db = {i['id']: i for i in json.loads(db_bytes)['items']}
stage = sys.argv[3] if len(sys.argv)>3 else "local"
workers = ("baseline", "followup", "ranks", "final")
roles = ('balance', 'cat', 'bear', 'druidHeal')
dps_roles = ('balance', 'cat')
if stage not in (*workers, "assemble", "local"):
    raise ValueError(f"Unknown druid measurement stage: {stage}")
parts = 8
part = None
if stage in workers:
    if len(sys.argv) != 6 or sys.argv[4] not in roles:
        raise ValueError(f"{stage} requires a druid role and shard number")
    if stage in ("followup", "ranks") and sys.argv[4] not in dps_roles:
        raise ValueError(f"{sys.argv[4]} uses a fixed build")
    part = int(sys.argv[5])
    if not 0 <= part < parts:
        raise ValueError("Invalid druid shard")

dps_iterations = DPS_ITERATIONS
templates = (root/'Classes/Druid.lua').read_text().split('ns.druidItemIDs = {')[1].split('\n}')[0]
bases = [list(map(int, row.split(','))) for row in re.findall(r'\{([\d, ]+)\}', templates)]
# The same coefficients drive the search and the in-game base EP for every class.
ep_config = json.loads((root/'dev/ep_weights.json').read_text())
weights = {role: {int(stat): value for stat,value in stats.items()}
           for role,stats in ep_config['stats'].items()}

def stats(i):
    return db[i]['scalingOptions']['0'].get('stats',{}) if i else {}

def hit(i):
    return stats(i).get('17',0)

@lru_cache(maxsize=None)
def ep(role,i):
    if not i: return 0
    w = weights[role]
    dps = db[i]['scalingOptions']['0'].get('unroundedDps',0)
    return sum(w.get(int(k),0)*v for k,v in stats(i).items()) + dps*ep_config['weaponDps'].get(role,0)

def lua(v):
    if isinstance(v,dict):
        return '{'+','.join('['+lua(k)+']='+lua(x) for k,x in v.items())+'}'
    if isinstance(v,(tuple,list)):return '{'+','.join(map(lua,v))+'}'
    return json.dumps(v,ensure_ascii=False)

out = ['local _, ns = ...','ns.itemHit = {}','ns.itemEP = {}','ns.druidSets = {}',
       f'ns.druidIterations = {{dps={dps_iterations}, bear={BEAR_ITERATIONS}}}']
audit = json.loads(subprocess.check_output(
    ['node', str(root/'dev/druid_catalog.ts'), sys.argv[1]], text=True))
catalog = {item['id']: item for item in audit['items']}
pools = [catalog]
if 'preRaid' in audit:
    pools.insert(0, {i: catalog[i] for i in audit['preRaid']})
# Only the package writer merges catalogs. Class workers can start independently.
if part is None:
    shaman_data = (root / 'Data.lua').read_text()
    shared = set(map(int, re.findall(r'^\[(\d+)\]=', shaman_data, re.M)))
    catalog_ids = shared | set(catalog)
    out.append('ns.hitBonuses='+lua(HIT_SETS))
    out.append('ns.hitSet='+lua({i:db[i]['setId'] for i in sorted(catalog_ids)
                                if db[i].get('setId') in HIT_SETS}))
    for role,base in zip(roles,bases):
        for slot,i in enumerate(base,1):
            if i and i not in catalog:
                print(f"WOWF {role} slot={slot} id={i}: {audit['excluded'].get(str(i),'원본 DB 미수록')}")
    print(f"드루이드 공통 기준 통과: {len(catalog)}개")
    out.append('ns.gearStats='+lua({i:{int(k):v for k,v in stats(i).items()} for i in sorted(catalog_ids)}))
    out.append('ns.hitWeight='+lua({role:w.get(17,0) for role,w in weights.items()}))
    for i in sorted(catalog_ids):
        out.append(f'ns.itemHit[{i}]={hit(i)}')
    for role in weights:
        out.append('ns.itemEP.'+role+'='+lua({i:round(ep(role,i),4) for i in sorted(catalog_ids)}))
# Clusters must cover every shared unique-equipped category.
category_types={}
for v in catalog.values():
    if v['category']:
        category_types.setdefault(v['category'],set()).add(v['type'])
if any(len(types)>1 for types in category_types.values()):
    raise ValueError("Cross-slot equipment category needs joint validation")

# Each worker uses the same sorted candidates. Only the measurement calls are partitioned.
def index_shard(role, n, rows):
    records = {}
    for gear, metric in rows:
        key = tuple(gear)
        if gear_shard(role, gear, parts) != n:
            raise ValueError("wrong gear shard")
        if key in records:
            raise ValueError("duplicate gear in shard results")
        if role in dps_roles and not (math.isfinite(metric['dps']) and metric['dps'] > 0
                                      and math.isfinite(metric['se']) and metric['se'] >= 0):
            raise ValueError("invalid DPS measurement")
        records[key] = metric
    return records

def read_parts(prefix, role):
    records = {}
    for n in range(parts):
        rows = json.loads(Path(f"{prefix}-{role}-{n}.json").read_text())
        records.update(index_shard(role, n, rows))
    return records

def followup_origin(role, part, baseline):
    # Ranks can only consume reference measurements from the same engine and baseline.
    digest = hashlib.sha256(helper.read_bytes())
    digest.update(json.dumps(sorted(baseline.items()), sort_keys=True).encode())
    return {'role': role, 'part': part, 'revision': UPSTREAM_REVISION, 'digest': digest.hexdigest()}

for role,base in zip(roles,bases):
    if part is not None and role != sys.argv[4]: continue
    hit_weight = weights[role].get(17, 0)
    candidates = sorted({gear for pool in pools
                         for gear in candidates_for(role, pool, base[16], ep, hit, hit_weight)})
    if stage=="baseline":
        assigned = [gear for gear in candidates if gear_shard(role, gear, parts) == part]
        records=measure(checkout,helper,role,assigned,dps_iterations)
        Path(f"baseline-{role}-{part}.json").write_text(json.dumps(list(records.items())))
        continue
    metrics=(measure(checkout,helper,role,candidates,dps_iterations) if stage=="local"
             else read_parts("baseline",role))
    if set(metrics)!=set(candidates): raise ValueError("incomplete baseline candidates")
    if role in dps_roles:
        items = {i: {**item, 'ep': ep(role,i), 'hit': hit(i)} for i,item in catalog.items()}
        expanded = set(candidates)
        for pool in pools:
            measured_dps = {gear: result['dps'] for gear, result in metrics.items()
                            if all(not i or i in pool for i in gear)}
            expanded.update(expand(role, measured_dps, {i: items[i] for i in pool}))
        candidates = sorted(expanded)
    if stage=="assemble":
        if role in dps_roles:
            metrics=read_parts("final",role)
        if set(metrics)!=set(candidates): raise ValueError("incomplete final candidates")
    else:
        if part is not None:
            candidates = [gear for gear in candidates if gear_shard(role, gear, parts) == part]
        missing = [gear for gear in candidates if gear not in metrics]
        if stage in ("followup", "ranks"):
            followup_path = Path(f"followup-{role}-{part}.json")
            origin = followup_origin(role, part, metrics)
        if stage == "ranks":
            artifact = json.loads(followup_path.read_text())
            if artifact.get('origin') != origin:
                raise ValueError("incompatible druid followup artifact")
            additions = index_shard(role, part, artifact['rows'])
            if set(additions) != set(missing):
                raise ValueError("incomplete druid followup candidates")
        else:
            additions = measure(checkout,helper,role,missing,dps_iterations) if missing else {}
        if stage == "followup":
            followup_path.write_text(json.dumps({'origin': origin, 'rows': list(additions.items())}))
            continue
        metrics.update(additions)
        metrics = {gear: metrics[gear] for gear in candidates}
        if role in dps_roles:
            baseline_rank=reference_rank(role)
            by_rank=[metrics if rank==baseline_rank else measure(checkout,helper,role,candidates,
                     dps_iterations,rank=rank) for rank in range(3)]
            for gear,result in metrics.items():
                result['ranks']=[[m[gear]['dps'],m[gear]['se']] for m in by_rank]
        if stage in ("final", "ranks"):
            Path(f"final-{role}-{part}.json").write_text(json.dumps(list(metrics.items())))
            continue
    print(role,len(metrics),flush=True)
    # Ship only benchmarked finalists.
    def gear_ep(gear):
        bonus = hit_bonus(catalog[i]['set'] for i in gear if i)
        return sum(ep(role, i) for i in gear) + bonus * hit_weight

    rows = ['{gear='+lua(g)+',ep='+str(round(gear_ep(g),4))+',bench='+lua(metrics[g])+'}'
            for g in sorted(candidates, key=lambda g: (-gear_ep(g), g))]
    out.append('ns.druidSets.'+role+'={\n'+',\n'.join(rows)+'\n}')
if part is not None: sys.exit(0)
for i in sorted(catalog_ids - shared):
    x=db[i]
    detail=catalog[i]['source']
    out.append(f'ns.data.items[{i}]='+lua([x['name'], detail,x.get('armorType',0),x['quality'],x.get('icon','')]))
(root/'PlannerData.lua').write_text('\n'.join(out)+'\n')
