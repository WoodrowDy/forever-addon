"""Generate candidates for one druid specialization and one equipment pool."""
from collections import Counter
from itertools import combinations_with_replacement, product
from typing import NamedTuple

from finalists import ARMOR_SLOTS, HIT_SETS, hit_bonus
from role_benchmarks import shortlist


class Option(NamedTuple):
    ids: tuple
    rating: int
    points: float
    hit_set: int
    other: int


def equipment_groups(catalog, role, relic, ep, hit):
    by_type = {kind: sorted(i for i, v in catalog.items() if v['type'] == kind)
               for kind in range(1, 15)}

    def compatible(a, b):
        if not b:
            return True
        return not ((a == b and catalog[a]['unique']) or
                    (catalog[a]['category'] and catalog[a]['category'] == catalog[b]['category']) or
                    {a, b} == {13965, 13968})

    def pairs(kind):
        if kind in (11, 12):
            return [(a, b) for a, b in combinations_with_replacement(by_type[kind], 2)
                    if compatible(a, b)]
        if kind == 13:
            offhands = [i for i in by_type[13] if catalog[i]['weapon'] == 5]
            return [(a, b) for a in by_type[13] if catalog[a]['hand'] in (1, 2, 4)
                    and catalog[a]['weapon'] != 5
                    for b in ([0] if catalog[a]['hand'] == 4 else [0, *offhands]) if compatible(a, b)]
        return [(i,) for i in by_type[kind]]

    groups = []
    for kind in by_type:
        choices = []
        for ids in pairs(kind):
            item = catalog[ids[0]]
            set_id = item['set'] if item['set'] in HIT_SETS else 0
            cloth = int(kind - 1 in ARMOR_SLOTS and item['armor'] != 2)
            choices.append(Option(ids, sum(map(hit, ids)), sum(ep(role, i) for i in ids), set_id, cloth))
        # The verified reference relic only breaks ties.
        if kind == 14:
            choices.sort(key=lambda option: option.ids[0] != relic)
        choices.sort(key=lambda option: -option.points)
        groups.append(choices)
    return groups


def leaders(groups, hit_weight):
    # Keep incomplete hit sets distinct until all eight armor slots are filled.
    states = {(0, 0, ()): (0, ())}
    for slot, group in enumerate(groups):
        choices = {}
        for option in group:
            choices.setdefault((option.rating, option.other, option.hit_set), option)
        updated = {}
        for (rating, other, sets), (points, gear) in states.items():
            for option in choices.values():
                next_sets = tuple(sorted((*sets, option.hit_set))) if option.hit_set else sets
                bonus = 0
                if slot == max(ARMOR_SLOTS):
                    bonus = hit_bonus(next_sets)
                    next_sets = ()
                key = (rating + option.rating + bonus, other + option.other, next_sets)
                value = points + option.points + bonus * hit_weight
                if key not in updated or value > updated[key][0]:
                    updated[key] = (value, gear + option.ids)
        states = updated
    return shortlist({(rating, other): value for (rating, other, _), value in states.items()})


def max_hit_layouts(groups):
    # For a pinned armor item the best free slots depend only on its hit-set ID.
    # One max-rating representative of each set per slot suffices.
    representatives = []
    for group in groups:
        best = {}
        for option in group:
            prev = best.get(option.hit_set)
            if not prev or option.rating > prev.rating:
                best[option.hit_set] = option
        representatives.append(list(best.values()))

    layouts = {}
    for fit in product(*representatives):
        total = sum(o.rating for o in fit) + hit_bonus(o.hit_set for o in fit)
        for pos, option in enumerate(fit):
            key = (pos, option.hit_set)
            free = total - option.rating
            if key not in layouts or free > layouts[key][0]:
                layouts[key] = (free, fit)
    return layouts


def pinned_candidates(groups, targets, hit_weight):
    layouts = max_hit_layouts(groups)
    # Only the highest EP option for a given hit rating and set can win a free slot.
    free_choices = []
    for group in groups:
        choices = {}
        for option in group:
            choices.setdefault((option.rating, option.hit_set), option)
        free_choices.append(list(choices.values()))

    for target in targets:
        for pos, group in enumerate(groups):
            seen = set()
            def deficit(option):
                free, _ = layouts[pos, option.hit_set]
                return max(0, target - free - option.rating)

            for fixed in sorted(group, key=deficit):
                slots = {(slot, i) for slot, i in enumerate(fixed.ids) if i}
                if slots <= seen:
                    continue
                seen.update(slots)
                free, layout = layouts[pos, fixed.hit_set]
                fit = list(layout)
                fit[pos] = fixed
                total = free + fixed.rating
                counts = Counter(o.hit_set for o in fit)
                # Trade excess rating for EP without losing the best attainable target.
                for j, choices in enumerate(free_choices):
                    if j == pos:
                        continue
                    old = fit[j]
                    counts[old.hit_set] -= 1
                    def marginal(option):
                        rule = HIT_SETS.get(option.hit_set)
                        return rule[1] if rule and counts[option.hit_set] == rule[0] - 1 else 0

                    rest = total - old.rating - marginal(old)
                    best = float('-inf')
                    for option in choices:
                        bonus = marginal(option)
                        rating = rest + option.rating + bonus
                        if rating < target:
                            continue
                        value = option.points + (bonus - (rating - target)) * hit_weight
                        if value > best:
                            best, fit[j], total = value, option, rating
                    counts[fit[j].hit_set] += 1
                yield tuple(i for option in fit for i in option.ids)


def candidates_for(role, catalog, relic, ep, hit, hit_weight):
    groups = equipment_groups(catalog, role, relic, ep, hit)
    selected = set(leaders(groups, hit_weight))
    tier = {'balance': 2114, 'cat': 2115, 'bear': 2113, 'druidHeal': 2112}[role]
    for strict in (False, True):
        pool = [[o for o in group if not strict or not o.other] for group in groups]
        # Even a low base-EP tier piece can activate a strong bonus.
        fit = [group[0] for group in pool]
        pieces = []
        for slot in ARMOR_SLOTS:
            piece = next((o for o in pool[slot] if catalog[o.ids[0]]['set'] == tier), None)
            if piece:
                pieces.append((fit[slot].points - piece.points, slot, piece))
        for count, (_, slot, piece) in enumerate(sorted(pieces), 1):
            fit[slot] = piece
            if count >= 2:
                selected.add(tuple(i for option in fit for i in option.ids))
        if role in ('balance', 'cat'):
            targets = (130, 150, 170) if role == 'balance' else (40, 60, 80)
            selected.update(pinned_candidates(pool, targets, hit_weight))
    return sorted(selected)
