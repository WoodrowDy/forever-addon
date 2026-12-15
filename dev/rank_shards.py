"""Measure shaman hit ranks and attach them to the matching baseline rows."""
import hashlib
import json
import math
import re
import subprocess
import sys
from pathlib import Path

from shard import gear_shard
from talent_profiles import DPS_RANK_LIMITS, UPSTREAM_REVISION, reference_rank, talents_for

DPS_ROLES = ('enhancement', 'elemental')
ROLE_PARTS = 16
BUNDLE_PARTS = 16


def read_role(role):
    raw = Path(f'shaman-role-{role}.json').read_bytes()
    artifact = json.loads(raw)
    if (artifact.get('role') != role or artifact.get('revision') != UPSTREAM_REVISION
            or not re.fullmatch(r'[0-9a-f]{64}', artifact.get('fingerprint', ''))
            or not isinstance(artifact.get('sets'), list) or not artifact['sets']):
        raise ValueError(f'Invalid baseline for {role}')
    rows = []
    for row in artifact['sets']:
        gear = row['gear']
        score = row['dps'] if role in DPS_ROLES else row['perf']
        if (not isinstance(gear, list) or len(gear) != 17
                or any(type(item) is not int or item < 0 for item in gear)
                or score != row['perf'] or not valid_score(score, row['se'])):
            raise ValueError(f'Invalid {role} baseline row')
        rows.append((gear, score, row['se']))
    return rows, hashlib.sha256(raw).hexdigest()


def read_bundle(role_names):
    base = Path('Data.lua')
    # A second merge replaces the rank appendix on the same baseline.
    data = base.read_text().partition('\nlocal r\nr=ns.data.sets.')[0]
    if f'revision="{UPSTREAM_REVISION}"' not in data:
        raise ValueError('Unexpected simulator revision in Data.lua')
    sets = data.split('\nsets={\n', 1)[1]
    roles = {}
    for role in role_names:
        if not re.search('^' + role + '="' + re.escape(talents_for(role)) + '",?$', data, re.M):
            raise ValueError(f'{role} baseline does not match the registered reference build')
        section = sets.split(role + '={{', 1)[1].split('={{', 1)[0]
        gears = [list(map(int, gear.split(','))) for gear in re.findall(r'^gear=\{([\d,]+)\},', section, re.M)]
        field = 'dps' if role in DPS_ROLES else 'perf'
        values = [float(v) for v in re.findall('^' + field + r'=([^,]+),', section, re.M)]
        errors = [float(v) for v in re.findall(r'^se=([^,]+),', section, re.M)]
        if not gears or len(values) != len(gears) or len(errors) != len(gears):
            raise ValueError(f'Missing {role} measurement rows in Data.lua')
        roles[role] = list(zip(gears, values, errors))
    return base, data, roles


def partition(roles, count):
    batches = [[] for _ in range(count)]
    for role, rows in roles.items():
        for index, (gear, _, _) in enumerate(rows, 1):
            batches[gear_shard(role, gear, count)].append((role, index, gear))
    return batches


def valid_score(dps, se):
    return (type(dps) in (int, float) and math.isfinite(dps) and dps > 0
            and type(se) in (int, float) and math.isfinite(se) and se >= 0)


def measure(batch, checkout, helper):
    scores = [{} for _ in batch]
    for rank in range(max(DPS_RANK_LIMITS[role] for role in DPS_ROLES) + 1):
        picks = [(i, {'spec': role, 'gear': gear}) for i, (role, _, gear) in enumerate(batch)
                 if rank != reference_rank(role)]
        if not picks:
            continue
        proc = subprocess.run(['node', 'dev/refresh.ts', checkout, helper, UPSTREAM_REVISION,
                               '--rank-shard', str(rank)], input=json.dumps([r for _, r in picks]),
                              text=True, stdout=subprocess.PIPE, check=True)
        results = proc.stdout.splitlines()
        if len(results) != len(picks):
            raise ValueError('Incomplete rank shard')
        for (i, _), line in zip(picks, results):
            dps, se = json.loads(line)
            if not valid_score(dps, se):
                raise ValueError('Invalid rank measurement')
            scores[i][str(rank)] = [dps, se]
    return scores


def rank_file(role, part):
    return Path(f'rank-{role}-{part}.json' if role else f'rank-{part}.json')


def metadata(role, part, source):
    if role:
        return {'layout': 'role-gear-v1', 'role': role, 'part': part, 'source': source}
    return {'layout': 'gear-v1', 'part': part, 'source': source}


def write_part(role, part, batches, source, checkout, helper):
    if not 0 <= part < len(batches):
        raise ValueError('Invalid rank shard')
    batch = batches[part]
    scores = measure(batch, checkout, helper)
    if role:
        scores = [[index, values] for (_, index, _), values in zip(batch, scores)]
    target = rank_file(role, part)
    pending = target.with_suffix('.tmp')
    pending.write_text(json.dumps({**metadata(role, part, source), 'scores': scores}))
    pending.replace(target)


def load_parts(role, batches, source):
    collected = {}
    for part, batch in enumerate(batches):
        artifact = json.loads(rank_file(role, part).read_text())
        scores = artifact.get('scores')
        if (any(artifact.get(k) != v for k, v in metadata(role, part, source).items())
                or not isinstance(scores, list) or len(scores) != len(batch)):
            raise ValueError('Rank shard does not match base data')
        for (spec, index, _), values in zip(batch, scores):
            if role:
                row_index, values = values
                if row_index != index:
                    raise ValueError(f'{role} rank shard references the wrong baseline row')
            expected = set(range(DPS_RANK_LIMITS[spec] + 1)) - {reference_rank(spec)}
            if set(values) != {str(n) for n in expected} or not all(valid_score(*v) for v in values.values()):
                raise ValueError('Invalid rank measurements')
            collected[spec, index] = values
    return collected


def write_bundle(base, data, batches, collected):
    # Preserve the original sixteen-bucket Lua order and Lua 5.1's local-variable budget.
    output = ['local r']
    for batch in batches:
        for role, index, _ in batch:
            values = collected[role, index]
            scores = ['{r.dps,r.se}' if n == reference_rank(role) else '{%s,%s}' % tuple(values[str(n)])
                      for n in range(DPS_RANK_LIMITS[role] + 1)]
            output.append('r=ns.data.sets.%s[%d];r.ranks={%s}' % (role, index, ','.join(scores)))
    pending = base.with_suffix('.tmp')
    pending.write_text(data + '\n' + '\n'.join(output) + '\n')
    pending.replace(base)


def main(args):
    mode = args[0]
    if mode == 'role':
        _, role, part, checkout, helper = args
        if role not in DPS_ROLES:
            raise ValueError('Hit-rank workers require a shaman DPS specialization')
        rows, source = read_role(role)
        write_part(role, int(part), partition({role: rows}, ROLE_PARTS), source, checkout, helper)
        return

    split_roles = mode == 'merge-roles'
    base, data, roles = read_bundle((*DPS_ROLES, 'restoration') if split_roles else DPS_ROLES)
    batches = partition({role: roles[role] for role in DPS_ROLES}, BUNDLE_PARTS)
    if split_roles:
        collected = {}
        for role, baseline in roles.items():
            rows, source = read_role(role)
            if rows != baseline:
                raise ValueError(f'{role} role rows do not match Data.lua')
            if role in DPS_ROLES:
                collected.update(load_parts(role, partition({role: rows}, ROLE_PARTS), source))
        write_bundle(base, data, batches, collected)
    else:
        source = hashlib.sha256(data.encode()).hexdigest()
        if mode == 'merge':
            write_bundle(base, data, batches, load_parts(None, batches, source))
        else:
            part, checkout, helper = args
            write_part(None, int(part), batches, source, checkout, helper)


if __name__ == '__main__':
    main(sys.argv[1:])
