"""Measure druid finalists with the same revision as the equipment database."""
import concurrent.futures
import json
import math
import subprocess

from self_buffs import RANKING_SEED, role_profile


def shortlist(states):
    # Retain EP leaders under every whole-percent gear target and material count.
    groups={}
    for (rating,other),(ep,gear) in states.items():
        groups.setdefault(other,[]).append((rating,ep,gear))
    selected=set()
    for group in groups.values():
        for target in range(0,max(r[0] for r in group)+10,10):
            top=sorted(group,key=lambda r:(max(0,target-r[0]),-r[1],r[2]))
            selected.update(r[2] for r in top[:2])
    return sorted(selected)

def measure(checkout, helper, role, gears, dps_iterations, seed=RANKING_SEED, rank=None):
    req = role_profile(checkout, role, dps_iterations, rank, seed)
    player = req['raid']['parties'][0]['players'][0]
    inputs=[]
    for gear in gears:
        player['equipment']={'items':[{'id':i} if i else {} for i in gear]}
        inputs.append(json.dumps(req))
    def run(batch):
        proc=subprocess.run([str(helper)],input='\n'.join(batch)+'\n',text=True,capture_output=True)
        if proc.returncode: raise ValueError(proc.stderr[-3000:])
        result=[json.loads(line) for line in proc.stdout.splitlines()]
        if len(result)!=len(batch): raise ValueError("Incomplete benchmark")
        return result
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        results=[m for batch in ex.map(run,[inputs[i:i+24] for i in range(0,len(inputs),24)]) for m in batch]
    metrics={}
    for gear,m in zip(gears,results):
        if role=='bear':
            record={'dtps':m['dtps'],'tmi':m['tmi']}
        elif role=='druidHeal':
            stats,pseudo=m['stats'],m['pseudo']
            heal=(1946.4+stats[4])*(1+max(0,min(100,pseudo[15]))/200)
            record={'heal':heal,'cast':max(1,3.5/(1+pseudo[22]/100)),'mana':stats[30],'mp5':stats[31]}
        else:record={'dps':m['mean'],'se':m['sd']/math.sqrt(dps_iterations)}
        if not all(math.isfinite(x) and x>=0 for x in record.values()) or not next(iter(record.values())) or (role=="bear" and record["tmi"]<=0):
            raise ValueError(f"Invalid {role} benchmark {record}")
        metrics[gear]={k:round(v,4) for k,v in record.items()}
    return metrics
