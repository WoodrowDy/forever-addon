"""Build item EP and a bounded druid set catalog from the same upstream DB as Data.lua."""
import itertools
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
from role_benchmarks import measure, shortlist
from finalists import expand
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
    elif hashlib.sha256(db_bytes).hexdigest() != '08ef6cb341d93125a3e7abeb472aec715ca4e200bddc62a6d070f104c909d393':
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
armor = {0, 2, 4, 5, 6, 7, 8, 9}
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
# Only the package writer merges catalogs. Class workers can start independently.
if part is None:
    shaman_data = (root / 'Data.lua').read_text()
    shared = set(map(int, re.findall(r'^\[(\d+)\]=', shaman_data, re.M)))
    catalog_ids = shared | set(catalog)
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
by_type = {t:sorted(i for i,v in catalog.items() if v['type']==t) for t in range(1,15)}
# Clusters must cover every shared unique-equipped category.
category_types={}
for v in catalog.values():
    if v['category']:
        category_types.setdefault(v['category'],set()).add(v['type'])
if any(len(types)>1 for types in category_types.values()):
    raise ValueError("Cross-slot equipment category needs joint validation")

def compatible(a,b):
    if not b: return True
    return not ((a==b and catalog[a]['unique']) or
                (catalog[a]['category'] and catalog[a]['category']==catalog[b]['category']) or
                {a,b}=={13965,13968})

def pairs(group):
    if group in (11,12):
        return [(a,b) for a,b in itertools.combinations_with_replacement(by_type[group],2)
                if compatible(a,b)]
    if group==13:
        offhands=[i for i in by_type[13] if catalog[i]['weapon']==5]
        return [(a,b) for a in by_type[13] if catalog[a]['hand'] in (1,2,4)
                and catalog[a]['weapon']!=5
                for b in ([0] if catalog[a]['hand']==4 else [0,*offhands]) if compatible(a,b)]
    return [(i,) for i in by_type[group]]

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
    states = {(0,0):(0,())}
    for group in range(1,15):
        slot=group-1
        pool=pairs(group)
        # A reference item can break an EP tie only after passing the catalog rules.
        if group==14:
            pool.sort(key=lambda ids: ids[0]!=base[16])
        # For identical rating and material count only the best group can win.
        options={}
        for group_ids in pool:
            wrong=int(slot in armor and db[group_ids[0]].get('armorType')!=2)
            key=(sum(hit(i) for i in group_ids),wrong)
            score=sum(ep(role,i) for i in group_ids)
            if key not in options or options[key][0]<score:options[key]=(score,group_ids)
        next_states={}
        for (h1,n1),(points,group_ids) in options.items():
            for (h,n),(score,gear) in states.items():
                key=(h+h1,n+n1)
                if key not in next_states or next_states[key][0]<score+points:
                    next_states[key]=(score+points,gear+group_ids)
        states=next_states
    candidates=shortlist(states)
    if role in dps_roles:
        pinned_sets = set(candidates)
        targets = range(130, 171, 20) if role == "balance" else range(40, 81, 20)
        for strict in (False, True):
            groups = [sorted((ids for ids in pairs(g) if not strict or g-1 not in armor
                              or db[ids[0]].get('armorType') == 2),
                             key=lambda ids: -sum(ep(role, i) for i in ids)) for g in range(1, 15)]
            rated = [[(ids, sum(map(hit, ids))) for ids in options] for options in groups]
            maxima = [max(options, key=lambda x: x[1]) for options in rated]
            for target in targets:
                for pos, options in enumerate(rated):
                    seen = set()
                    free = sum(h for _, h in maxima) - maxima[pos][1]
                    for ids, h in sorted(options, key=lambda x: max(0, target-free-x[1])):
                        keys = {(slot, i) for slot, i in enumerate(ids) if i}
                        if keys <= seen: continue
                        seen.update(keys)
                        fit = maxima.copy()
                        fit[pos] = (ids, h)
                        total = free + h
                        for j, choices in enumerate(rated):
                            if j == pos: continue
                            rest = total - fit[j][1]
                            fit[j] = max((o for o in choices if rest+o[1]>=target),
                                         key=lambda o: sum(ep(role,i) for i in o[0])
                                         - (rest+o[1]-target)*weights[role][17], default=fit[j])
                            total = rest + fit[j][1]
                        pinned_sets.add(tuple(i for option, _ in fit for i in option))
        candidates = sorted(pinned_sets)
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
        measured_dps = {gear: result['dps'] for gear,result in metrics.items()}
        candidates = sorted([*candidates, *expand(role, measured_dps, items)])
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
    rows=['{gear='+lua(g)+',ep='+str(round(sum(ep(role,i) for i in g),4))+',bench='+lua(metrics[g])+'}' for g in sorted(candidates,key=lambda g:(-sum(ep(role,i) for i in g),g))]
    out.append('ns.druidSets.'+role+'={\n'+',\n'.join(rows)+'\n}')
if part is not None: sys.exit(0)
for i in sorted(catalog_ids - shared):
    x=db[i]
    detail=catalog[i]['source']
    out.append(f'ns.data.items[{i}]='+lua([x['name'], detail,x.get('armorType',0),x['quality'],x.get('icon','')]))
(root/'PlannerData.lua').write_text('\n'.join(out)+'\n')
