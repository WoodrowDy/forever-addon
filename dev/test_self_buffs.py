"""Offline regression checks for the requests used to rank items, without a simulator build."""
import json
from pathlib import Path
import tempfile
from unittest.mock import patch
from types import SimpleNamespace

from role_benchmarks import measure
from self_buffs import DRUID_ROLES, DPS_ITERATIONS, role_profile, shaman_profiles
from talent_profiles import DPS_RANK_LIMITS, talents_for, reference_rank


def check_request(raid):
    assert len(raid['parties']) == 1
    party, = raid['parties']
    player, = party['players']
    assert not raid.get('debuffs')
    for key in ('buffs', 'consumables', 'bonusStats', 'profession1', 'profession2', 'itemSwap'):
        assert not player.get(key), key
    rotation = player.get('rotation', {})
    lists = [rotation.get('prepullActions', []), rotation.get('priorityList', [])]
    lists.extend(group['actions'] for group in rotation.get('groups', []))
    for rows in lists:
        for row in rows:
            action = row['action']
            assert 'itemSwap' not in action
            spell = action.get('castSpell', {}).get('spellId', {})
            assert 'Potion' not in str(spell.get('otherId', ''))
            assert 'itemId' not in spell or spell['itemId'] == 9449  # sole wearable in fixture
    return player


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        checkout = Path(tmp)
        db = checkout / 'assets/database/db.json'
        db.parent.mkdir(parents=True)
        db.write_text('{"items":[{"id":9449,"type":13}]}')
        profiles = shaman_profiles(checkout, DPS_ITERATIONS)
        for role, request in profiles.items():
            raid = request['raid']
            player = check_request(raid)
            assert not raid.get('buffs')
            assert raid['parties'][0].get('buffs', {}) == (
                {'manaSpringTotem': 'TristateEffectImproved'} if role == 'restoration' else {})
            if role == 'enhancement':
                assert player['enhancementShaman']['options']['classOptions']['imbueMh'] == 'WindfuryWeapon'
                prepull = player['rotation']['prepullActions']
                assert 10442 in [row['action']['castSpell']['spellId']['spellId'] for row in prepull]

        # A rank choice may change the registered allocation, never target, APL,
        # buffs, seed, timings or simulation duration for that role.
        settings = {'enhancement': (5, 100), 'elemental': (20, 100),
                    'balance': (20, 100), 'cat': (25, 250)}
        target = profiles['elemental']['encounter']
        assert target['duration'] == 300 and target['durationVariation'] == 60
        assert [t['level'] for t in target['targets']] == [63]
        for role, maximum in DPS_RANK_LIMITS.items():
            base = role_profile(checkout, role, DPS_ITERATIONS)
            assert base == role_profile(checkout, role, DPS_ITERATIONS, reference_rank(role))
            assert base['encounter'] == target
            player = base['raid']['parties'][0]['players'][0]
            assert (player['distanceFromTarget'], player['reactionTimeMs']) == settings[role]
            for rank in range(maximum + 1):
                candidate = role_profile(checkout, role, DPS_ITERATIONS, rank)
                changed = candidate['raid']['parties'][0]['players'][0]
                assert changed['talentsString'] == talents_for(role, rank)
                changed['talentsString'] = player['talentsString']
                assert base == candidate
        for role in DRUID_ROLES:
            # Capture the request at the same boundary used by baseline, ranks and confirmations.
            with patch('role_benchmarks.subprocess.run') as run:
                run.return_value = SimpleNamespace(returncode=0, stdout=json.dumps({
                    'stats': [10] * 40, 'pseudo': [0] * 50, 'mean': 50, 'sd': 2, 'dtps': 5, 'tmi': 10}))
                measure(checkout, 'simulator', role, [(9449,)], 2)
                raid = json.loads(run.call_args.kwargs['input'])['raid']
            assert raid['buffs'] == {'markOfTheWild': True}
            assert not raid['parties'][0].get('buffs')
            player = check_request(raid)
            assert player['equipment'] == {'items': [{'id': 9449}]}
            if role == 'cat':
                assert any(row['action'].get('castSpell', {}).get('spellId') == {'itemId': 9449}
                           for row in player['rotation']['priorityList'])
    print('OK: self-buff requests for all seven roles and equipped on-use item')
