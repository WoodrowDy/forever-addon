"""Build single-character requests with only equipped items and the character's own spells."""
from functools import lru_cache
import json
from pathlib import Path
import sys

MEASUREMENT_PROFILE = 'self-buffs-v1'
DPS_ITERATIONS = 1600
REFERENCE = Path(__file__).resolve().parent / 'reference'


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


def shaman_profiles(checkout, iterations):
    profiles = {}
    for role in ('enhancement', 'elemental', 'restoration'):
        source = 'elemental' if role == 'restoration' else role
        reference = json.loads((REFERENCE / f'{source}.json').read_text())
        preset = reference['player']
        healing = role == 'restoration'
        # Whitelist fields. Upstream example characters carry other players' buffs,
        # professions, potions, enchants, swap sets and target debuffs.
        player = {
            'name': 'BiSFit', 'class': 'ClassShaman', 'race': 'RaceTauren',
            'talentsString': '--5530000115513151' if healing else preset['talentsString'],
            'reactionTimeMs': preset['reactionTimeMs'], 'distanceFromTarget': preset['distanceFromTarget'],
            role + 'Shaman': {'options': {'classOptions': (
                {'imbueMh': 'WindfuryWeapon'} if role == 'enhancement' else {}
            )}},
        }
        if not healing:
            # Actual totem casts provide the aura; an additional permanent totem would be external.
            player['rotation'] = equipment_rotation(preset['rotation'], checkout)
        encounter = reference['encounter']
        encounter.update(duration=180 if healing else 300, durationVariation=0 if healing else 60)
        party = {'players': [player]}
        if healing:
            # ComputeStats has no rotation. Represent this build's own precast Mana Spring
            # (5/5 Restorative Totems) in the party field, for this single shaman only.
            party['buffs'] = {'manaSpringTotem': 'TristateEffectImproved'}
        profiles[role] = {
            'raid': {'parties': [party]},
            'encounter': encounter, 'type': 'SimTypeIndividual',
            'simOptions': {'iterations': 0 if healing else iterations, 'randomSeed': '251122'},
        }
    return profiles


if __name__ == '__main__':
    print(json.dumps({
        'measurementProfile': MEASUREMENT_PROFILE, 'iterations': DPS_ITERATIONS,
        'profiles': shaman_profiles(sys.argv[1], DPS_ITERATIONS),
    }))
