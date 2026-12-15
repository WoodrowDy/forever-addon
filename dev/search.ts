import fs from "node:fs";
import { armorSlots, type Item } from "./catalog.ts";
export type Spec = "enhancement" | "elemental" | "restoration";
export const specs: Spec[] = ["enhancement", "elemental", "restoration"];
const epConfig = JSON.parse(fs.readFileSync(new URL("./ep_weights.json", import.meta.url), "utf8"));
const weights: Record<Spec, Record<number, number>> = epConfig.stats;
const emphasis: Record<Spec, number[]> = {
  enhancement: [
    15062, 15063, 15065, 19044, 19049, 277117, 14503, 12927, 11726, 14615, 14614, 14612, 14616, 11815, 272437,
    280056, 280018, 12784, 19323, 13965, 22395, 272432,
  ],
  elemental: [
    277117, 14503, 11726, 12930, 13968, 272438, 272433, 272432, 280082,
  ],
  restoration: [277117, 11726, 23200, 272431, 272407, 18371],
};
const hitSets: Record<number, [number, number]> = JSON.parse(
  fs.readFileSync(new URL("./hit_sets.json", import.meta.url), "utf8"),
);
export function hitSet(item: Item) {
  return hitSets[item.set] ? item.set : 0;
}
type HitOption = {hit: number; hitSet: number};
type Option = HitOption & { ids: number[]; value: number; exp: number };

function setBonus(gear: HitOption[]) {
  let bonus = 0;
  const counts: Record<number, number> = {};
  for (const {hitSet: set} of gear) {
    if (!set) continue;
    counts[set] = (counts[set] ?? 0) + 1;
    const [needed, rating] = hitSets[set];
    if (counts[set] === needed) bonus += rating;
  }
  return bonus;
}

// In each slot group keep the highest native rating for each hit set (including
// no set). Only armor has hit sets. Enumerating those few choices gives the
// exact maximum under each pin, even when several bonuses compete for a slot.
export function hitPlans<T extends HitOption>(groups: T[][]) {
  type Plan = {fit: T[]; freeHit: number};
  const leaders = groups.map(group => {
    const options = new Map<number, T>();
    for (const item of group) {
      if (item.hit > (options.get(item.hitSet)?.hit ?? -Infinity)) options.set(item.hitSet, item);
    }
    return [...options.values()];
  });
  const best: Plan = {fit: [], freeHit: -Infinity};
  const pinned: Record<number, Plan>[] = groups.map(() => ({}));
  const fit: T[] = [];
  function visit(slot: number, rawHit: number) {
    if (slot < groups.length) {
      for (const item of leaders[slot]) {
        fit[slot] = item;
        visit(slot + 1, rawHit + item.hit);
      }
      return;
    }
    const total = rawHit + setBonus(fit);
    if (total > best.freeHit) {
      best.freeHit = total;
      best.fit = fit.slice();
    }
    for (let i = 0; i < fit.length; i++) {
      const {hit, hitSet} = fit[i];
      const freeHit = total - hit;
      // Any item of the same hit set can replace the representative here.
      if (freeHit > (pinned[i][hitSet]?.freeHit ?? -Infinity))
        pinned[i][hitSet] = {fit: fit.slice(), freeHit};
    }
  }
  visit(0, 0);
  return {best, pinned};
}

// Options are EP-sorted. In a free group, lower EP at identical hit and
// bonus eligibility cannot improve an EP/hit target. Pins still see all items.
function hitLeaders(options: Option[]) {
  const best = new Map<string, Option>();
  for (const option of options) {
    const key = option.hit + "/" + option.hitSet;
    if (!best.has(key)) best.set(key, option);
  }
  return [...best.values()];
}

function pairable(a: Item, b: Item) {
  return (
    !(a.id === b.id && a.unique) &&
    !(a.category && a.category === b.category) &&
    !([13965, 13968].includes(a.id) && [13965, 13968].includes(b.id))
  );
}
export function itemEP(item: Item, spec: Spec): number {
  const statWeights = weights[spec];
  return Object.entries(item.rating).reduce(
    (sum, [key, value]) => sum + (statWeights[Number(key)] ?? 0) * value, 0,
  ) + (epConfig.weaponDps[spec] ?? 0) * item.dps;
}

export function search(items: Item[], spec: Spec) {
  const gears = new Map<string, number[]>(),
    byID = new Map(items.map((i) => [i.id, i]));
  const wanted = new Set(emphasis[spec]);
  const statWeights = weights[spec],
    hitCap = spec === "enhancement" ? 80 : 170;
  function option(ids: number[]): Option {
    let value = 0,
      hit = 0,
      exp = 0;
    for (const id of ids) {
      const a = byID.get(id);
      if (a) {
        value += itemEP(a, spec);
        hit += a.rating[17] ?? 0;
        exp += a.rating[21] ?? 0;
      }
    }
    return { ids, value, hit, exp, hitSet: hitSet(byID.get(ids[0])!) };
  }
  function score(opts: Option[]) {
    let value = 0,
      hit = 0,
      exp = 0;
    for (const o of opts) {
      value += o.value;
      hit += o.hit;
      exp += o.exp;
    }
    const bonus = setBonus(opts);
    hit += bonus;
    value += bonus * (statWeights[17] ?? 0);
    return (
      value -
      Math.max(0, hit - hitCap) * (statWeights[17] ?? 0) -
      Math.max(0, exp - 65) * (statWeights[21] ?? 0)
    );
  }
  for (const mail of [true, false])
    for (const withRep of [false, true])
      for (const tier of [false, true]) {
        const tierStart = {
          elemental: 227001,
          restoration: 227009,
          enhancement: 227017,
        }[spec];
        const pool = items.filter(
          (x) =>
            (x.set !== 1679 ||
              (tier && x.id >= tierStart && x.id < tierStart + 8)) &&
            (withRep || !x.rep) &&
            (!mail || !armorSlots.includes(x.type - 1) || x.armor === 3),
        );
        const group: Option[][] = Array.from({ length: 10 }, (_, n) =>
          pool.filter((x) => x.type === n + 1).map((x) => option([x.id])),
        );
        for (const t of [11, 12]) {
          const candidates = pool.filter((x) => x.type === t),
            paired: Option[] = [];
          for (let n = 0; n < candidates.length; n++)
            for (let j = n; j < candidates.length; j++) {
              if (pairable(candidates[n], candidates[j]))
                paired.push(option([candidates[n].id, candidates[j].id]));
            }
          group.push(paired);
        }
        const weapons: Option[] = [];
        for (const main of pool.filter(
          (x) =>
            x.type === 13 &&
            [1, 2, 4].includes(x.hand) &&
            ![5, 7].includes(x.weapon),
        )) {
          if (main.hand === 4) {
            weapons.push(option([main.id, 0]));
            continue;
          }
          for (const off of pool.filter(
            (x) => x.type === 13 && [5, 7].includes(x.weapon),
          ))
            if (pairable(main, off)) weapons.push(option([main.id, off.id]));
        }
        group.push(
          weapons,
          pool.filter((x) => x.type === 14).map((x) => option([x.id])),
        );
        if (group.some((g) => !g.length))
          throw Error("Incomplete equipment pool: " + spec);
        for (const g of group)
          g.sort(
            (a, b) =>
              b.value - a.value || a.ids.join().localeCompare(b.ids.join()),
          );
        const leaders = group.map(hitLeaders);
        // Keep piece counts up to each hit threshold until all slots are filled.
        if (spec === "enhancement") {
          type State = {hit: number; pieces: Record<number, number>; value: number; ids: number[]};
          let states: State[] = [{hit: 0, pieces: {}, value: 0, ids: []}];
          for (const options of leaders) {
            const next = new Map<string, State>();
            for (const state of states) for (const option of options) {
              let pieces = state.pieces, bonus = 0;
              if (option.hitSet) {
                const set = option.hitSet;
                const [needed, rating] = hitSets[set];
                const count = (pieces[set] ?? 0) + 1;
                if (count <= needed) pieces = {...pieces, [set]: count};
                if (count === needed) bonus = rating;
              }
              const hit = state.hit + option.hit + bonus;
              if (hit >= 40) continue;
              const value = state.value + option.value + bonus * statWeights[17];
              const key = hit + "/" + JSON.stringify(pieces);
              if (value > (next.get(key)?.value ?? -Infinity))
                next.set(key, { hit, pieces, value, ids: [...state.ids, ...option.ids] });
            }
            states = [...next.values()];
          }
          // Highest EP at 3% or the nearest feasible tenth above.
          const first = states.filter(s => s.hit >= 30).sort((a,b) => a.hit-b.hit || b.value-a.value)[0];
          if (first) gears.set(first.ids.join(), first.ids);
        }
        function improve(initial: Option[], pinned = -1) {
          const fit = initial.slice();
          for (let pass = 0; pass < 3; pass++) {
            let changed = false;
            for (let i = 0; i < fit.length; i++) {
              if (i === pinned) continue;
              const before = fit[i],
                others = fit.filter((_, n) => n !== i);
              let best = before,
                bestScore = score([...others, before]);
              for (const candidate of group[i]) {
                const value = score([...others, candidate]);
                if (value > bestScore + 1e-8) {
                  best = candidate;
                  bestScore = value;
                }
              }
              fit[i] = best;
              if (best !== before) changed = true;
            }
            if (!changed) break;
          }
          const ids = fit.flatMap((x) => x.ids);
          gears.set(ids.join(), ids);
          return fit;
        }
        // Preserve a maximum-hit witness under each filter, then trade surplus hit for EP.
        if (spec !== "restoration") {
          const plans = hitPlans(leaders);
          const maxHit = plans.best.fit;
          gears.set(maxHit.flatMap(o => o.ids).join(), maxHit.flatMap(o => o.ids));
          const targets = spec === "elemental" ? [120, 130, 140, 150, 160, 170] : [30, 40, 50, 60, 70, 80];
          for (const target of targets) {
            // Preserve a target-feasible witness per item, reselecting every free group.
            for (let pinned = 0; pinned < group.length; pinned++) {
              const seen = new Set<string>();
              const plansForSlot = plans.pinned[pinned];
              const deficit = (o: Option) => Math.max(0, target - plansForSlot[o.hitSet].freeHit - o.hit);
              const options = [...group[pinned]].sort((a,b) => deficit(a)-deficit(b) || b.value-a.value);
              for (const fixed of options) {
                const keys = fixed.ids.map((id,i) => id ? i + "/" + id : "").filter(Boolean);
                if (keys.every(key => seen.has(key))) continue;
                keys.forEach(key => seen.add(key));
                const fit = plansForSlot[fixed.hitSet].fit.slice();
                fit[pinned] = fixed;
                let total = fit.reduce((sum, o) => sum + o.hit, 0);
                for (let i = 0; i < fit.length; i++) {
                  if (i === pinned) continue;
                  const rest = total - fit[i].hit;
                  const others = fit.filter((_, index) => index !== i);
                  let value = -Infinity;
                  for (const o of leaders[i]) {
                    // The useful hit is capped at target, including the set bonus.
                    const useful = o.value - (rest + o.hit - target) * statWeights[17];
                    if (useful <= value) continue;
                    if (rest + o.hit < target && rest + o.hit + setBonus([...others, o]) < target) continue;
                    fit[i] = o;
                    value = useful;
                  }
                  total = rest + fit[i].hit;
                }
                const gear = fit.flatMap(o => o.ids);
                gears.set(gear.join(), gear);
              }
            }
            const fit = maxHit.slice();
            for (let slot = 0; slot < group.length; slot++) {
              const otherHit = fit.reduce((sum, item, index) => sum + (index === slot ? 0 : item.hit), 0);
              const others = fit.filter((_, index) => index !== slot);
              const choice = leaders[slot].find(item =>
                otherHit + item.hit + setBonus([...others, item]) >= target);
              if (choice) fit[slot] = choice;
            }
            const gear = fit.flatMap(o => o.ids);
            gears.set(gear.join(), gear);
          }
        }
        const base = improve(group.map((g) => g[0]));
        for (let n = 0; n < group.length; n++) {
          const others = base.filter((_, j) => j !== n);
          const sorted = group[n]
            .slice()
            .sort((a, b) => score([...others, b]) - score([...others, a]));
          const candidates = new Set(sorted.slice(0, 4));
          // Preserve both 2H and main hand + shield/focus among weapon candidates.
          if (n === 12)
            for (const handed of [true, false]) {
              const o = sorted.find((x) => !!x.ids[1] === handed);
              if (o) candidates.add(o);
            }
          for (const id of wanted) {
            const o = sorted.find((x) => x.ids.includes(id));
            if (o) candidates.add(o);
          }
          for (const o of candidates) {
            const fit = base.slice();
            fit[n] = o;
            improve(fit, n);
          }
        }
        {
          for (const set of spec === "enhancement" ? [1, 123, 1679] : [1679]) {
            const fit = base.slice();
            for (let n = 0; n < 10; n++) {
              const piece = group[n].find(
                (o) => byID.get(o.ids[0])?.set === set,
              );
              if (piece) fit[n] = piece;
            }
            const ids = fit.flatMap((o) => o.ids);
            gears.set(ids.join(), ids);
          }
        }
        // Measure the relevant Tier 1 breakpoints even when the basic stat
        // weights miss cooldowns or healing bonuses. Keep the best EP piece
        // of each slot and replace the lowest-cost slots first.
        const tierOne = {enhancement: 2110, elemental: 2111, restoration: 2109}[spec];
        const upgrades = [];
        for (const slot of armorSlots) {
          const piece = group[slot].find(o => byID.get(o.ids[0])?.set === tierOne);
          if (piece && piece !== base[slot])
            upgrades.push({slot, piece, cost: base[slot].value - piece.value});
        }
        const fit = base.slice();
        let pieces = fit.filter(o => byID.get(o.ids[0])?.set === tierOne).length;
        for (const change of upgrades.sort((a,b) => a.cost - b.cost)) {
          fit[change.slot] = change.piece;
          pieces++;
          if (pieces === 2 || pieces >= 4) {
            const gear = fit.flatMap(o => o.ids);
            gears.set(gear.join(), gear);
          }
        }
      }
  return [...gears.values()];
}
