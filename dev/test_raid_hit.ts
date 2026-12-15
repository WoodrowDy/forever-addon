import assert from "node:assert/strict";
import { hitPlans } from "./search.ts";

// Compare every pin with exhaustive equipment enumeration. Different raw-hit
// pieces of the same set share a context, but must retain their own rating.
function item(hit: number, hitSet = 0) {
  return {hit, hitSet};
}
type Choice = ReturnType<typeof item>;
function total(gear: Choice[]) {
  let rating = gear.reduce((sum, x) => sum + x.hit, 0);
  const count = (set: number) => gear.filter(x => x.hitSet === set).length;
  if (count(121) >= 5) rating += 20;
  if (count(122) >= 2) rating += 5;
  if (count(143) >= 2) rating += 20;
  if (count(2111) >= 2 || count(2114) >= 2) rating += 10;
  return rating;
}

for (const tier of [2111, 2114]) {
  const groups = [
    [item(9), item(8, tier), item(5, tier)],
    [item(1), item(0, tier), item(0, 122)],
    [item(1), item(0, 121), item(0, 122), item(1, tier)],
    [item(9), item(0, 121), item(0, 143)],
    [item(0), item(0, 121)],
    [item(8), item(0, 121), item(0, 143)],
    [item(1), item(0, 121), item(0, 122)],
  ];
  let gear: Choice[][] = [[]];
  for (const group of groups) gear = gear.flatMap(g => group.map(piece => [...g, piece]));
  const {best, pinned} = hitPlans(groups);
  assert.equal(best.freeHit, Math.max(...gear.map(total)));
  assert.equal(total(best.fit), best.freeHit);
  for (const [slot, options] of groups.entries()) {
    for (const choice of options) {
      const plan = pinned[slot][choice.hitSet];
      const expected = Math.max(...gear.filter(g => g[slot] === choice).map(total));
      const witness = plan.fit.slice();
      witness[slot] = choice;
      assert.equal(plan.freeHit + choice.hit, expected);
      assert.equal(total(witness), expected);
    }
  }
}
assert.equal(hitPlans(Array.from({length: 5}, () => [item(0, 121)])).best.freeHit, 20);
assert.equal(hitPlans(Array.from({length: 3}, () => [item(0, 2111)])).best.freeHit, 10);
console.log("OK: maximum hit and pinned witnesses with competing equipment sets");
