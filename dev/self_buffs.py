"""Build single-character requests with only equipped items and the character's own spells."""
from functools import lru_cache
import json
from pathlib import Path
import sys

from talent_profiles import (DPS_RANK_LIMITS, UPSTREAM_REVISION, reference_rank,
                             talents_for, validate_profiles)

MEASUREMENT_PROFILE = 'self-buffs-v2'
DPS_ITERATIONS = 1600
BEAR_ITERATIONS = 256
RANKING_SEED = 251122
REFERENCE = Path(__file__).resolve().parent / 'reference'
# Role, class and positioning are explicit even for stat-only healing snapshots.
# The class-specific range is measured in yards and the reaction time in ms.
SHAMAN_ROLES = ('enhancement', 'elemental', 'restoration')
DRUID_ROLES = ('balance', 'cat', 'bear', 'druidHeal')
PLAYER_SETTINGS = {
    'enhancement': ('enhancementShaman', 5, 100),
    'elemental': ('elementalShaman', 20, 100),
    'restoration': ('restorationShaman', 20, 100),
    'balance': ('balanceDruid', 20, 100),
    'cat': ('feralCatDruid', 25, 250),
    'bear': ('feralBearDruid', 25, 250),
    'druidHeal': ('restorationDruid', 20, 100),
}
ROTATIONS = {'enhancement': 'enhancement', 'elemental': 'elemental', 'balance': 'balance',
             'cat': 'feralcat', 'bear': 'feralbear'}


@lru_cache(maxsize=None)
def equipment_ids(checkout):
    database = json.loads((Path(checkout) / 'assets/database/db.json').read_text())
    return {item['id'] for item in database['items'] if item.get('type')}


def equipment_rotation(rotation, checkout):
    # Potion selectors and bag-item casts can appear in prepull, the main list or groups.
    # A wearable item's spell is registered by WoWSims only when it is equipped.
    wearables = equipment_ids(checkout)

    def allowed(row):
        action = row['action']
        cast = action.get('castSpell', {}).get('spellId', {})
        return ('itemSwap' not in action and
                'Potion' not in str(cast.get('otherId', '')) and
                ('itemId' not in cast or cast['itemId'] in wearables))

    for key in ('prepullActions', 'priorityList'):
        rotation[key] = [row for row in rotation.get(key, []) if allowed(row)]
    for group in rotation.get('groups', []):
        group['actions'] = [row for row in group['actions'] if allowed(row)]
    return rotation


def role_profile(checkout, role, iterations, rank=None, seed=RANKING_SEED):
    """Build the request used by the search, rank sweep and independent confirmations."""
    spec, distance, reaction = PLAYER_SETTINGS[role]
    shaman = role in SHAMAN_ROLES
    damage = role in DPS_RANK_LIMITS
    options = {'imbueMh': 'WindfuryWeapon'} if role == 'enhancement' else {}
    player = {
        'name': 'BiSFit', 'class': 'ClassShaman' if shaman else 'ClassDruid',
        'race': 'RaceTauren', 'talentsString': talents_for(role, rank),
        'reactionTimeMs': reaction, 'distanceFromTarget': distance,
        spec: {'options': {'classOptions': options}},
    }
    if role in ROTATIONS:
        preset = json.loads((REFERENCE / (ROTATIONS[role] + '.json')).read_text())
        rotation = preset['player']['rotation'] if shaman else preset
        player['rotation'] = equipment_rotation(rotation, checkout)

    # Every role attacks the same target. Only copy the encounter, never preset gear,
    # consumables, external buffs, professions, swaps or target debuffs.
    encounter = json.loads((REFERENCE / 'elemental.json').read_text())['encounter']
    encounter.update(duration=300 if damage else 180, durationVariation=60 if damage else 0)
    party = {'players': [player]}
    raid = {'parties': [party]}
    if not shaman:
        # WoWSims represents this solo druid's own Mark via a raid flag.
        raid['buffs'] = {'markOfTheWild': True}
    if role == 'restoration':
        # ComputeStats does not cast this build's own improved Mana Spring Totem.
        party['buffs'] = {'manaSpringTotem': 'TristateEffectImproved'}
    if role == 'bear':
        raid['tanks'] = [{'type': 'Player', 'index': 0}]
        player['healingModel'] = {'burstWindow': 6, 'hps': 5000, 'cadenceSeconds': 2}
        encounter['targets'][0]['tankIndex'] = 0
    samples = iterations if damage else BEAR_ITERATIONS if role == 'bear' else 0
    return {'raid': raid, 'encounter': encounter, 'type': 'SimTypeIndividual',
            'simOptions': {'iterations': samples, 'randomSeed': str(seed)}}


def shaman_profiles(checkout, iterations):
    return {role: role_profile(checkout, role, iterations) for role in SHAMAN_ROLES}


if __name__ == '__main__':
    validate_profiles()
    print(json.dumps({
        'upstreamRevision': UPSTREAM_REVISION,
        'measurementProfile': MEASUREMENT_PROFILE, 'iterations': DPS_ITERATIONS,
        'builds': {role: talents_for(role) for role in PLAYER_SETTINGS},
        'rankBuilds': {role: [talents_for(role, rank) for rank in range(limit + 1)]
                       for role, limit in DPS_RANK_LIMITS.items()},
        'referenceRanks': {role: reference_rank(role) for role in DPS_RANK_LIMITS},
        'profiles': shaman_profiles(sys.argv[1], DPS_ITERATIONS),
    }))
