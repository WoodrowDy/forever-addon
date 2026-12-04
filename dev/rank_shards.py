"""Partition ranked shaman simulations and attach results to the exact base dataset."""
import hashlib
import json
import math
import re
import subprocess
import sys
from pathlib import Path

from shard import gear_shard
from talent_profiles import DPS_RANK_LIMITS, reference_rank, talents_for

parts = 16
base = Path('Data.lua')
data = base.read_text()
digest = hashlib.sha256(data.encode()).hexdigest()
batches = [[] for _ in range(parts)]
for role in ('enhancement', 'elemental'):
    section = data.split(role+'={{', 1)[1].split('={{', 1)[0]
    build = re.search('^'+role+'="([^"]+)"', data, re.M)[1]
    if build != talents_for(role):
        raise ValueError(f'{role} baseline does not match the registered reference build')
    ref = reference_rank(role)
    for index, gear in enumerate(re.findall(r'gear=\{([\d,]+)\}', section), 1):
        items = list(map(int, gear.split(',')))
        batches[gear_shard(role, items, parts)].append((role, index, items, ref))

if {r[0] for batch in batches for r in batch} != {'enhancement','elemental'}:
    raise ValueError('Missing shaman measurement rows')

if sys.argv[1] == 'merge':
    # Reuse one Lua local; a local declaration per row exhausts Lua 5.1's prototype limit.
    output = ['local r']
    for part in range(parts):
        artifact = json.loads(Path(f'rank-{part}.json').read_text())
        batch = batches[part]
        if (artifact.get('layout') != 'gear-v1' or artifact.get('part') != part
                or artifact['source'] != digest or len(artifact['scores']) != len(batch)):
            raise ValueError('Rank shard does not match base data')
        for (role, index, _, ref), values in zip(batch,artifact['scores']):
            scores = []
            for rank in range(DPS_RANK_LIMITS[role] + 1):
                if rank == ref:
                    scores.append('{r.dps,r.se}')
                else:
                    dps,se = values[str(rank)]
                    if not (math.isfinite(dps) and dps > 0 and math.isfinite(se) and se >= 0):
                        raise ValueError('Invalid measurement')
                    scores.append('{%s,%s}' % (dps,se))
            output.append('r=ns.data.sets.%s[%d];r.ranks={%s}' %
                          (role,index,','.join(scores)))
    base.write_text(data+'\n'+'\n'.join(output)+'\n')
else:
    part = int(sys.argv[1])
    if not 0 <= part < parts:
        raise ValueError('Invalid shard')
    batch = batches[part]
    scores = [{} for _ in batch]
    for rank in range(6):
        picks = [(i,{'spec':role,'gear':gear}) for i,(role,_,gear,ref) in enumerate(batch) if rank!=ref]
        if not picks:
            continue
        proc = subprocess.run(['node','dev/refresh.ts',sys.argv[2],sys.argv[3],
                               re.search(r'revision="(\w+)"', data)[1],'--rank-shard',str(rank)],
                              input=json.dumps([r for _,r in picks]),text=True,stdout=subprocess.PIPE,check=True)
        results = proc.stdout.splitlines()
        if len(results)!=len(picks): raise ValueError('Incomplete rank shard')
        for (i,_), line in zip(picks,results): scores[i][rank]=json.loads(line)
    Path(f'rank-{part}.json').write_text(json.dumps({'layout':'gear-v1','part':part,'source':digest,'scores':scores}))
