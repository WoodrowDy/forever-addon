"""Expand measured DPS leaders by the same rule for both classes (rating units)."""
from collections import Counter, defaultdict
from pathlib import Path
import json
import sys

ARMOR_SLOTS = (0, 2, 4, 5, 6, 7, 8, 9)
# Gear hit targets with the maximum and minimum hit talent, respectively.
HIT_TARGETS = {"enhancement": (30, 80), "elemental": (120, 170),
               "balance": (130, 170), "cat": (40, 80)}


# Set ID -> (pieces required, additional hit rating). 10 rating = 1 percentage point.
HIT_SETS = {int(k): tuple(v) for k, v in json.loads(
    Path(__file__).with_name("hit_sets.json").read_text()).items()}


def hit_bonus(sets):
    counts = Counter(sets)
    return sum(bonus for key, (pieces, bonus) in HIT_SETS.items() if counts[key] >= pieces)


def equipment_hit(gear, items):
    bonus = hit_bonus(items[i]["set"] for i in gear if i)
    return sum(items[i]["hit"] for i in gear if i) + bonus


def expand(role, measured, items):
    """Return new legal gear tuples only; measured maps gear tuples to baseline DPS."""
    material = 3 if role in ("elemental", "enhancement") else 2
    hit = {gear: equipment_hit(gear, items) for gear in measured}
    seen = set(measured)

    def add(gear):
        ids = set()
        categories = set()
        for item_id in gear:
            if not item_id:
                continue
            item = items[item_id]
            category = item["category"]
            if item["unique"] and item_id in ids or category and category in categories:
                return
            ids.add(item_id)
            if category:
                categories.add(category)
        if not {13965, 13968} <= ids:
            seen.add(tuple(gear))

    for strict in (True, False):
        eligible = [gear for gear in measured if not strict or
                    all(items[gear[s]]["armor"] == material for s in ARMOR_SLOTS)]
        if not eligible:
            continue
        # Match the planner: smallest hit deficit first, then highest measured DPS.
        leaders = {min(eligible, key=lambda g: (max(0, target-hit[g]), -measured[g], g))
                   for target in HIT_TARGETS[role]}
        by_slot = defaultdict(list)
        set_pieces = defaultdict(dict)
        for item_id, item in items.items():
            slot = item["type"] - 1
            if slot not in ARMOR_SLOTS or strict and item["armor"] != material:
                continue
            if item["set"] == 1679:
                start = {"elemental": 227001, "enhancement": 227017}.get(role)
                if start is None or not start <= item_id < start + 8:
                    continue
            by_slot[slot].append(item_id)
            if item["set"]:
                pieces = set_pieces[item["set"]]
                previous = pieces.get(slot)
                if previous is None or (item["ep"], -item_id) > (items[previous]["ep"], -previous):
                    pieces[slot] = item_id
        for leader in leaders:
            for slot, choices in by_slot.items():
                for item_id in choices:
                    gear = list(leader)
                    gear[slot] = item_id
                    add(gear)
            for pieces in set_pieces.values():
                if len(pieces) < 2:
                    continue
                gear = list(leader)
                for slot, item_id in pieces.items():
                    gear[slot] = item_id
                add(gear)
    return sorted(seen.difference(measured))


if __name__ == "__main__":
    data = json.load(sys.stdin)
    measured = {tuple(gear): dps for gear, dps in data["measured"]}
    items = {item["id"]: item for item in data["items"]}
    print(json.dumps(expand(data["role"], measured, items)))
