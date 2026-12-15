import assert from "node:assert/strict";
import fs from "node:fs";
import { catalog } from "./catalog.ts";

// Exercise the allowlist without downloading WoWSims during a normal push.
const hyjal = { drop: { zoneId: 16597, npcId: 249790 } };
function item(id: number, fields: object = {}) {
  return {
    id, name: String(id), type: 1, phase: 1, quality: 4,
    scalingOptions: { "0": { ilvl: 68, stats: { 17: 12 } } },
    ...fields,
  };
}
const fixture = {
  npcs: [{ id: 249790, name: "Bandalar" }],
  items: [
    item(277117), item(11726, { sources: [{ drop: { zoneId: 1584, npcId: 9027 } }] }),
    item(1, { sources: [hyjal], unique: true, limitCategory: 721 }),
    item(2, { sources: [{ drop: { zoneId: 16871, otherName: "Trash" } }] }),
    item(3, { sources: [{ drop: { zoneId: 2159 } }], armorType: 3 }),
    item(4, { sources: [{ drop: { zoneId: 16597, faction: 1 } }] }),
    item(5, { sources: [hyjal], factionRestriction: 1 }),
    item(6, { sources: [hyjal], phase: 2 }),
    item(7, { sources: [hyjal], type: 13, weaponType: 6, handType: 4 }),
    item(8, { sources: [hyjal], type: 13, weaponType: 3, handType: 3 }),
    item(9, { sources: [{ drop: { zoneId: 99999 } }] }),
    item(280951, { classAllowlist: [7], setId: 2109 }),
    item(280977, { classAllowlist: [11], setId: 2112 }),
    item(273937, { classAllowlist: [7], setId: 2109, limitCategory: 708,
      scalingOptions: { "0": { ilvl: 60 } }, sources: [{ crafted: { profession: 8 } }] }),
    item(278433), item(278444), item(278488, { sources: [hyjal] }),
  ],
};
assert.throws(() => catalog(fixture, 7, new Map(), "unknown"), /Unknown equipment pool/);
const preraid = catalog(fixture, 7, new Map(), "preraid");
const shaman = catalog(fixture, 7, new Map(), "raid");
const druid = catalog(fixture, 11, new Map(), "raid");
assert.deepEqual(catalog(fixture), process.env.BISFIT_POOL === "raid" ? shaman : preraid);
assert.deepEqual(preraid.map(i => i.id), [11726, 277117]);
assert.deepEqual(shaman.map(i => i.id), [1, 2, 3, 11726, 277117, 278433, 278488, 280951]);
assert.deepEqual(druid.map(i => i.id), [1, 2, 7, 11726, 277117, 278433, 278488, 280977]);
assert.equal(shaman[0].unique, true);
assert.equal(shaman[0].category, 721);
assert.equal(shaman[1].source, "지하 심굴 · 일반 몬스터");
assert.equal(shaman[2].source, "오닉시아의 둥지");
assert.equal(shaman.find(i => i.id === 278433)?.rating[17], 12);
assert.equal(shaman.find(i => i.id === 278488)?.source, "하이잘 정상 · Bandalar");

// A refresh also has the pinned database available. Check both complete pools.
if (process.argv[2]) {
  const db = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
  for (const cls of [7, 11] as const) {
    const base = catalog(db, cls, new Map(), "preraid");
    const raid = catalog(db, cls, new Map(), "raid");
    const byId = new Map(raid.map(i => [i.id, i]));
    assert.equal(byId.size, raid.length);
    for (const item of base) assert.deepEqual(byId.get(item.id), item);
    const sets = cls === 7 ? [2109, 2110, 2111] : [2112, 2113, 2114, 2115];
    for (const set of sets) {
      assert(!base.some(i => i.set === set));
      assert.deepEqual(raid.filter(i => i.set === set).map(i => i.type).sort((a, b) => a - b),
        [1, 3, 5, 7, 9, 10]);
    }
    for (const id of [17064, 278433, 278488]) {
      assert(!base.some(i => i.id === id));
      assert(byId.has(id));
    }
    assert.equal(byId.has(278614), cls === 11);
    assert(!byId.has(18202));
    assert(byId.get(22268)?.unique);
    console.log("class", cls, "preraid", base.length, "raid", raid.length);
  }
}
