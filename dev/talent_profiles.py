"""The fixed, level-60 builds used for BiSFit equipment comparisons."""
from functools import lru_cache
import json
from pathlib import Path
import subprocess

UPSTREAM_REVISION = "32522a2dbc7c1145a71bed2e805a659fd16454b4"
REFERENCE = Path(__file__).resolve().parent / "reference"

# Each family's maximum-hit build and a utility talent to receive unused hit points.
# Enhancement makes room for three points by dropping Trial by Fire (2) and one
# Reverberation rank from the upstream preset. Cat frees one Restoration Naturalist
# point (4/5), keeping its charge, opening movement and Feral tree intact.
# These allocations stay fixed across every hit rank.
# All spell IDs below identify talents in the pinned Forever tree, not their positions.
DPS_PROFILES = {
    # role: (class, maximum-hit build, hit spell ID, reserve spell ID, reference rank)
    "enhancement": ("shaman", "0532031-053030310051012251-05", 16179, 16182, 2),
    "elemental": ("shaman", "5500331023001351-05500001-053", 16179, 16182, 5),
    "balance": ("druid", "5532220115001321--5553", 16819, 16918, 2),
    "cat": ("druid", "050022-53200032123012125001-054", 16819, 17063, 1),
}
DPS_RANK_LIMITS = {"enhancement": 5, "elemental": 5, "balance": 2, "cat": 2}
# The healers have single-spell models; they do not take part in the DPS rank sweep.
FIXED_BUILDS = {
    "bear": "050022-5023030212310112501-055",
    "restoration": "--5530000115513151",
    "druidHeal": "",
}


@lru_cache(maxsize=2)
def _trees(character_class):
    return json.loads((REFERENCE / "trees" / f"{character_class}.json").read_text())


def _decode(character_class, build):
    trees = _trees(character_class)
    encoded = build.split("-")
    if len(encoded) > len(trees):
        raise ValueError(f"Too many {character_class} talent trees: {build}")
    points = []
    for index, tree in enumerate(trees):
        digits = encoded[index] if index < len(encoded) else ""
        if len(digits) > len(tree["talents"]) or any(c not in "0123456789" for c in digits):
            raise ValueError(f"Invalid {tree['name']} talent string: {digits}")
        points.append([int(c) for c in digits.ljust(len(tree["talents"]), "0")])
    return points


@lru_cache(maxsize=None)
def _talent_slot(character_class, spell):
    for tree_index, tree in enumerate(_trees(character_class)):
        for index, node in enumerate(tree["talents"]):
            if node["spellId"] == spell:
                return tree_index, index
    raise ValueError(f"Missing {character_class} talent spell {spell}")


def reference_rank(role):
    if role in DPS_PROFILES:
        return DPS_PROFILES[role][4]
    if role not in FIXED_BUILDS:
        raise ValueError(f"Unknown role: {role}")
    return 2 if role == "bear" else None


@lru_cache(maxsize=None, typed=True)
def talents_for(role, rank=None):
    if role in FIXED_BUILDS:
        if rank is not None and (role != "bear" or type(rank) is not int or rank != 2):
            raise ValueError(f"{role} uses a fixed build")
        return FIXED_BUILDS[role]
    if role not in DPS_PROFILES:
        raise ValueError(f"Unknown role: {role}")
    character_class, maximum_build, hit, reserve, default_rank = DPS_PROFILES[role]
    rank = default_rank if rank is None else rank
    maximum = DPS_RANK_LIMITS[role]
    if type(rank) is not int or not 0 <= rank <= maximum:
        raise ValueError(f"{role} hit talent rank must be 0–{maximum}, got {rank!r}")
    points = _decode(character_class, maximum_build)
    hit_tree, hit_index = _talent_slot(character_class, hit)
    other_tree, other_index = _talent_slot(character_class, reserve)
    if points[hit_tree][hit_index] != maximum:
        raise ValueError(f"{role} maximum-hit build does not have {maximum} hit points")
    points[hit_tree][hit_index] = rank
    points[other_tree][other_index] += maximum - rank
    return "-".join("".join(map(str, tree)).rstrip("0") for tree in points).rstrip("-")


def _validate_build(character_class, build, expected_total=None):
    points = _decode(character_class, build)
    total = sum(map(sum, points))
    if total > 51 or (expected_total is not None and total != expected_total):
        raise ValueError(f"{build}: invalid total of {total} points")
    for tree, ranks in zip(_trees(character_class), points):
        by_location = {}
        points_per_row = {}
        for node, rank in zip(tree["talents"], ranks):
            loc = node["location"]
            row = loc["rowIdx"]
            by_location[row, loc["colIdx"]] = (node, rank)
            points_per_row[row] = points_per_row.get(row, 0) + rank
        for node, rank in zip(tree["talents"], ranks):
            if not rank:
                continue
            row = node["location"]["rowIdx"]
            name = node["fancyName"]
            if rank > node["maxPoints"]:
                raise ValueError(f"{build}: {name} exceeds its maximum rank")
            if sum(n for r, n in points_per_row.items() if r < row) < 5 * row:
                raise ValueError(f"{build}: too few points above {name}")
            if "prereqLocation" in node:
                loc = node["prereqLocation"]
                parent, spent = by_location[loc["rowIdx"], loc["colIdx"]]
                if spent != parent["maxPoints"]:
                    raise ValueError(f"{build}: {name} requires {parent['fancyName']}")
    return points


def validate_profiles(checkout=None):
    """Validate packaged talent data; also verify its source when given a full checkout."""
    if checkout is not None:
        checkout = Path(checkout)
        revision = subprocess.check_output(["git", "-C", checkout, "rev-parse", "HEAD"], text=True).strip()
        if revision != UPSTREAM_REVISION:
            raise ValueError(f"Expected WoWSims {UPSTREAM_REVISION}, got {revision}")
        for character_class in ("shaman", "druid"):
            filename = f"{character_class}.json"
            if (checkout / "ui/sim/talents/trees" / filename).read_bytes() != (REFERENCE / "trees" / filename).read_bytes():
                raise ValueError(f"Talent tree differs from the pinned checkout: {filename}")
    for role, (character_class, _, hit, _, _) in DPS_PROFILES.items():
        tree, column = _talent_slot(character_class, hit)
        maximum = DPS_RANK_LIMITS[role]
        if _trees(character_class)[tree]["talents"][column]["maxPoints"] != maximum:
            raise ValueError(f"{role} hit talent rank limit differs from the game data")
        for rank in range(maximum + 1):
            build = talents_for(role, rank)
            points = _validate_build(character_class, build, 51)
            if points[tree][column] != rank:
                raise ValueError(f"{role} {build}: expected hit rank {rank}")
    bear = _validate_build("druid", FIXED_BUILDS["bear"], 51)
    tree, column = _talent_slot("druid", 16819)
    if bear[tree][column] != reference_rank("bear"):
        raise ValueError("Bear survival model requires Nature's Reach rank 2")
    restoration = _validate_build("shaman", FIXED_BUILDS["restoration"], 36)
    # The single-spell healing and fixed Mana Spring models assume these ranks.
    for spell in (16179, 16178, 16187):
        tree, column = _talent_slot("shaman", spell)
        if restoration[tree][column] != 5:
            name = _trees("shaman")[tree]["talents"][column]["fancyName"]
            raise ValueError(f"Restoration shaman healing model requires {name} rank 5")
    _validate_build("druid", FIXED_BUILDS["druidHeal"], 0)
