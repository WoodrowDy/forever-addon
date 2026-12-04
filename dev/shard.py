"""Keep each gear combination on the same cache worker as the catalog changes."""
import hashlib


def gear_shard(role, gear, parts):
    key = role + "/" + ",".join(map(str, gear))
    return int.from_bytes(hashlib.sha256(key.encode()).digest()[:8], "big") % parts
