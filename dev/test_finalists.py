"""Regression checks for shared, legal and deterministic DPS gear expansion."""
from finalists import ARMOR_SLOTS, HIT_TARGETS, expand


def check_role(role, material):
    initial = tuple(range(1, 18))
    items = {}
    for slot, i in enumerate(initial):
        item_type = (1,2,3,4,5,6,7,8,9,10,11,11,12,12,13,13,14)[slot]
        items[i] = {"type": item_type, "armor": material, "hit": 0, "ep": 0,
                    "category": 0, "unique": False, "set": 0}
    # Armour-only and unrestricted leaders can coincide. Every legal swap must still be tried.
    items[100] = {**items[1], "armor": 1, "set": 123, "ep": 8}
    items[101] = {**items[3], "set": 123, "ep": 2}
    items[102] = {**items[3], "set": 123, "ep": 1}
    items[103] = {**items[2], "ep": 100}  # Neck slot isn't expanded.
    items[104] = {**items[3], "category": 778}
    items[12]["category"] = 778
    items[227009] = {**items[1], "set": 1679}  # Restoration Shaman tier outside all DPS pools.

    known = {initial: 100.0}
    result = expand(role, known, items)
    def swap(changes):
        gear = list(initial)
        for slot, item_id in changes.items():
            gear[slot] = item_id
        return tuple(gear)
    assert set(result) == {swap({0: 100}), swap({2: 101}), swap({2: 102}), swap({0: 100, 2: 101})}
    assert result == expand(role, known, dict(reversed(items.items())))
    assert all(g[i] == initial[i] for g in result for i in range(17) if i not in ARMOR_SLOTS)

    # Boots identify the leaders without changing the comparison slot (head).
    # Every other stat on these test boots is inert; the same gear at different hit
    # targets should reach a different winner, with DPS breaking equal deficits.
    low, high = HIT_TARGETS[role]
    leaders = {}
    for boot_id, rating, score in ((201, low-1, 900), (202, low, 800), (203, high, 700)):
        items[boot_id] = {**items[10], 'hit': rating}
        leaders[swap({9: boot_id})] = score
    expanded = set(expand(role, leaders, items))
    assert swap({0: 100, 9: 201}) not in expanded
    assert swap({0: 100, 9: 202}) in expanded and swap({0: 100, 9: 203}) in expanded
    assert sorted(expanded) == expand(role, dict(reversed(leaders.items())), items)


if __name__ == "__main__":
    for role, material in (("enhancement",3), ("elemental",3), ("balance",2), ("cat",2)):
        check_role(role, material)
    print("OK: shared DPS finalist search, material/slot/tier constraints, unique categories and set bonuses")
