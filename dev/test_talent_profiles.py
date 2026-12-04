"""Exercise the talent layouts that previously slipped into the equipment data."""
import unittest

from talent_profiles import DPS_PROFILES, DPS_RANK_LIMITS, _trees, _validate_build, talents_for, validate_profiles


class TalentProfileTests(unittest.TestCase):
    def test_all_hit_ranks_use_a_full_build_and_one_utility_reserve(self):
        validate_profiles()
        for role, (character_class, _, hit, reserve, _) in DPS_PROFILES.items():
            maximum = DPS_RANK_LIMITS[role]
            baseline = _validate_build(character_class, talents_for(role, 0))
            # Check by spell identity rather than trusting the numeric offset in the encoded build.
            trees = _trees(character_class)
            for rank in range(1, maximum + 1):
                with self.subTest(role=role, rank=rank):
                    rows = _validate_build(character_class, talents_for(role, rank), 51)
                    changes = {}
                    for tree, before, after in zip(trees, baseline, rows):
                        for node, old, new in zip(tree["talents"], before, after):
                            if old != new:
                                changes[node["spellId"]] = new - old
                    self.assertEqual(changes, {hit: rank, reserve: -rank})

    def test_rejects_old_unplayable_profiles(self):
        cases = [
            ("shaman", "053303102-053030310051012251-05", "invalid total of 54"),
            ("shaman", "5500331023001351-05500001-003", "too few points above Mindfulness"),
            ("druid", "5232220115501351--5053", "Improved Starfire exceeds"),
            ("druid", "050022-53200032123012125001-055", "invalid total of 52"),
            # Enough spent in earlier rows for Nature's Splendor, but not in its parent.
            ("druid", "55320101", "requires Nature's Majesty"),
        ]
        for character_class, build, message in cases:
            with self.subTest(build=build), self.assertRaisesRegex(ValueError, message):
                _validate_build(character_class, build)


if __name__ == "__main__":
    unittest.main()
