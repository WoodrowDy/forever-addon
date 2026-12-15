// Node 24+, no npm packages. Run after building the WoWSims measurement helper.
import fs from "node:fs";
import { createHash } from "node:crypto";
import path from "node:path";
import os from "node:os";
import { execFileSync, spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { BASE_PARTS, basePlan, readBaseParts, writeBasePart, readRoleResults, writeRoleResults, type MeasuredRow } from "./base_shards.ts";
import { catalog, armorSlots, validateGear } from "./catalog.ts";
import { itemEP, search, specs, type Spec } from "./search.ts";
const [checkout, helper, suppliedRevision] = process.argv.slice(2);
if (!checkout || !helper)
  throw Error("Usage: node dev/refresh.ts WOWSIMS_CHECKOUT MEASURE [REVISION]");
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const json = (file: string) =>
  JSON.parse(fs.readFileSync(path.join(checkout, file), "utf8"));
const revision =
  suppliedRevision ||
  execFileSync("git", ["-C", checkout, "rev-parse", "HEAD"], {
    encoding: "utf8",
  }).trim();
const {upstreamRevision, measurementProfile, iterations, builds, referenceRanks, rankBuilds, profiles} =
  JSON.parse(execFileSync("python3", [path.join(root, "dev/self_buffs.py"), checkout], {encoding: "utf8"}));
if (revision !== upstreamRevision)
  throw Error(`Measurement profile ${measurementProfile} requires WoWSims ${upstreamRevision}, received ${revision}`);
const db = json("assets/database/db.json");
const items = catalog(db);
// Shortlist both scopes independently. A shared gear tuple only enters one worker.
const pools = process.env.BISFIT_POOL === "raid"
  ? [catalog(db, 7, new Map(), "preraid"), items]
  : [items];
const byId = new Map(items.map((i) => [i.id, i]));
// Reuse the exact search profile for independent confirmation of close finalists.
if (process.argv[5] === "--confirm") {
  const results = [];
  for (const entry of JSON.parse(fs.readFileSync(0, "utf8"))) {
    const req = structuredClone(profiles[entry.role]);
    req.raid.parties[0].players[0].equipment = {items: entry.gear.map((id: number) => id ? {id} : {})};
    req.simOptions = {...req.simOptions, iterations: entry.iterations, randomSeed: String(entry.seed)};
    const result = JSON.parse(execFileSync(path.resolve(helper), [], {input: JSON.stringify(req) + "\n", encoding: "utf8"}));
    results.push({dps: result.mean, se: result.sd / Math.sqrt(result.iterations)});
  }
  console.log(JSON.stringify(results));
  process.exit(0);
}
const r2 = (n: number) => Math.round(n * 100) / 100;
// Rank workers consume only complete gear sets from this refresh's base artifact.
if (process.argv[5] === "--rank-shard") {
  const rows = JSON.parse(fs.readFileSync(0, "utf8"));
  const scratchDir = fs.mkdtempSync(path.join(os.tmpdir(), "bisfit-rank-"));
  try {
    for (let begin = 0; begin < rows.length; begin += 64) {
      const slice = rows.slice(begin, begin + 64);
      const rank = Number(process.argv[6]);
      const batches = await Promise.all(Array.from({length: Math.ceil(slice.length/16)}, (_, i) =>
        shard(slice.slice(i*16,i*16+16), i, rank, scratchDir)));
      for (const {entry} of batches.flat()) console.log(JSON.stringify([entry.dps,entry.se]));
    }
  } finally { fs.rmSync(scratchDir,{recursive:true,force:true}); }
  process.exit(0);
}
const mode = process.argv[5];
const roleMode = mode === "--role-base" || mode === "--role-final";
const role = process.argv[6] as Spec;
if (roleMode && !specs.includes(role)) throw Error("Unknown shaman specialization: " + role);
const activeSpecs = roleMode ? [role] : specs;
const records: { spec: Spec; gear: number[] }[] = activeSpecs.flatMap((spec) =>
  [...new Map(pools.flatMap(pool => search(pool, spec)).map(gear => [gear.join(), gear])).values()]
    .map(gear => ({ spec, gear })),
);
console.log(
  "Catalog:",
  items.length,
  "sets:",
  Object.fromEntries(
    activeSpecs.map((s) => [s, records.filter((r) => r.spec === s).length]),
  ),
);
const bundle: any = {
  date: new Date().toISOString().slice(0, 10),
  measurementProfile,
  pool: process.env.BISFIT_POOL ?? "preraid",
  revision,
  iterations,
  builds,
  referenceRanks,
  rankBuilds,
  catalogSize: items.length,
  items: {},
  sets: { enhancement: [], elemental: [], restoration: [] },
};
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "bisfit-"));
const ident = (s: string) => /^[A-Za-z_][A-Za-z0-9_]*$/.test(s);
function toLua(x: any): string {
  if (typeof x === "number") {
    if (!Number.isFinite(x)) throw Error("Non-finite result");
    return String(x);
  }
  if (typeof x === "boolean") return String(x);
  if (typeof x === "string") return JSON.stringify(x);
  if (Array.isArray(x)) return "{" + x.map(toLua).join(",") + "}";
  return (
    "{\n" +
    Object.entries(x)
      .map(([k, v]) => (ident(k) ? k : "[" + Number(k) + "]") + "=" + toLua(v))
      .join(",\n") +
    "\n}"
  );
}
async function shard(rows: typeof records, n: number, rank?: number, directory = scratch) {
  const input = path.join(directory, n + ".in"),
    output = path.join(directory, n + ".out");
  const requests = rows.map(({ spec, gear }) => {
    validateGear(gear, byId);
    const req = structuredClone(profiles[spec]);
    if (rank !== undefined) {
      const talents = rankBuilds[spec]?.[rank];
      if (!talents) throw Error(`Invalid hit rank ${rank} for ${spec}`);
      req.raid.parties[0].players[0].talentsString = talents;
    }
    req.raid.parties[0].players[0].equipment = {
      items: gear.map((id) => (id ? { id } : {})),
    };
    return JSON.stringify(req);
  });
  fs.writeFileSync(input, requests.join("\n") + "\n");
  const infd = fs.openSync(input, "r"),
    outfd = fs.openSync(output, "w");
  try {
    await new Promise<void>((ok, fail) => {
      const child = spawn(path.resolve(helper), [], {
        stdio: [infd, outfd, "inherit"],
      });
      child.once("error", fail);
      child.once("exit", (code, signal) =>
        code === 0
          ? ok()
          : fail(Error("Measurement failed: " + (signal ?? code))),
      );
    });
  } finally {
    fs.closeSync(infd);
    fs.closeSync(outfd);
  }
  const measured = fs.readFileSync(output, "utf8").trim().split("\n");
  if (measured.length !== rows.length) throw Error("Incomplete batch");
  return measured.map((line, j) => {
    const { spec, gear } = rows[j],
      m = JSON.parse(line),
      s = m.stats,
      p = m.pseudo;
    const loot = gear.filter(Boolean).map((id) => byId.get(id)!);
    const heal =
      (820 + 0.429 * s[4]) *
      1.1 *
      (1 + Math.min(100, Math.max(0, p[15])) / 200);
    const bonuses: string[] = [...(m.sets ?? [])];
    if (loot.filter((i) => i.set === 1).length >= 2)
      bonuses.unshift("검투사 2 · 받는 공포 적중 −8%");
    const cast = Math.max(1, 1.5 / (1 + p[22] / 100));
    const hps = heal / cast;
    const stats = [
      s[27],
      s[0],
      s[1],
      s[2],
      s[3],
      s[13],
      s[14],
      s[5],
      s[4],
      s[31],
      s[30],
      p[12],
      p[13],
      p[27],
      p[14],
      p[15],
      s[10],
      s[7],
      p[22],
    ].map(r2);
    return {
      spec,
      entry: {
        gear,
        mail: armorSlots.every((i) => byId.get(gear[i])?.armor === 3),
        rep: loot.some((i) => i.rep),
        tier: loot.some((i) => i.set === 1679),
        // perf remains the shaman search score for compatibility with older consumers.
        ...(spec === "restoration" ? {cast} : {dps: r2(m.mean)}),
        perf: r2(spec === "restoration" ? hps : m.mean),
        se: r2(spec === "restoration" ? 0 : m.sd / Math.sqrt(m.iterations)),
        heal: r2(spec === "restoration" ? heal : 0),
        stats,
        bonuses,
      },
    };
  });
}
const addRow = ({spec, entry}: MeasuredRow) => { bundle.sets[spec].push(entry); };

async function evaluate(list: typeof records, collect = addRow) {
  if (!list.length) return;
  const shards = Math.min(6, os.availableParallelism(), list.length);
  for (let start = 0; start < list.length; start += 32 * shards) {
    const slice = list.slice(start, start + 32 * shards);
    const batches = await Promise.all(Array.from(
      {length: Math.ceil(slice.length / 32)},
      (_, n) => shard(slice.slice(n * 32, (n + 1) * 32), n),
    ));
    for (const measured of batches.flat()) collect(measured);
  }
}

function planInputs() {
  const binary = createHash("sha256").update(fs.readFileSync(path.resolve(helper))).digest("hex");
  return JSON.stringify({revision, measurementProfile, iterations, profiles, binary, referenceRanks, format: 1});
}

async function refresh() {
  if (mode === "--merge-roles") {
    const inputs = planInputs();
    for (const spec of specs) {
      const baseline = records.filter(record => record.spec === spec);
      const plan = basePlan(baseline, inputs);
      bundle.sets[spec] = readRoleResults(`shaman-role-${spec}.json`, spec, revision, plan, baseline);
    }
    writeBundle();
    return;
  }
  if (mode === undefined) {
    await evaluate(records);
  } else {
    if (!roleMode && mode !== "--base-shard" && mode !== "--assemble-base") throw Error("Unknown refresh mode: " + mode);
    const plan = basePlan(records, planInputs());
    const prefix = roleMode ? `shaman-base-${role}` : "shaman-base";
    const filename = (part: number) => `${prefix}-${part}.json`;
    if (mode === "--base-shard" || mode === "--role-base") {
      const part = Number(process.argv[roleMode ? 7 : 6]);
      if (!Number.isInteger(part) || part < 0 || part >= BASE_PARTS) throw Error("Invalid baseline shard");
      const measurements: MeasuredRow[] = [];
      await evaluate(plan.parts[part].map(index => records[index]), row => { measurements.push(row); });
      writeBasePart(filename(part), plan, part, measurements);
      console.log(`Measured ${roleMode ? role : "shaman"} baseline shard ${part + 1}/${BASE_PARTS}: ${measurements.length} sets`);
      return;
    }
    for (const row of readBaseParts(plan, records, filename)) addRow(row);
    if (mode === "--role-final") {
      await measureFollowups();
      writeRoleResults(`shaman-role-${role}.json`, role, revision, plan, bundle.sets[role]);
      return;
    }
  }
  await measureFollowups();
  writeBundle();
}

async function measureFollowups() {
  // Recombine the strongest measured complete sets, preserving legal weapon and ring pairs.
  const followups: typeof records = [];
  const blocks = Array.from({ length: 10 }, (_, i) => [i]).concat([
    [10, 11],
    [12, 13],
    [14, 15],
    [16],
  ]);
  for (const spec of activeSpecs) {
    const prior = bundle.sets[spec]
      .slice()
      .sort((a: any, b: any) => b.perf - a.perf);
    const known = new Set(prior.map((r: any) => r.gear.join(",")));
    for (const pool of pools) {
      const allowed = new Set(pool.map(item => item.id));
      const eligible = prior.filter((r: any) => r.gear.every((id: number) => !id || allowed.has(id)));
      for (const mail of [true, false])
        for (const noRep of [true, false])
          for (const noTier of [true, false]) {
            const finalists = eligible
              .filter(
                (r: any) =>
                  (!mail || r.mail) && (!noRep || !r.rep) && (!noTier || !r.tier),
              )
              .slice(0, 8);
            for (const base of finalists.slice(0, 2))
              for (const donor of finalists)
                for (const slots of blocks) {
                  const gear = base.gear.slice();
                  for (const i of slots) gear[i] = donor.gear[i];
                  const key = gear.join(",");
                  if (known.has(key)) continue;
                  known.add(key);
                  followups.push({ spec, gear });
                }
          }
    }
  }
  // The benchmark gives several relics equal direct healing. Include the Water Shield relic for tie-breaking.
  const healing = [...records, ...followups].filter(
    (r) => r.spec === "restoration",
  );
  const healKeys = new Set(healing.map((r) => r.gear.join(",")));
  for (const r of healing) {
    const gear = r.gear.slice();
    gear[16] = 23200;
    if (byId.has(23200) && !healKeys.has(gear.join(","))) {
      healKeys.add(gear.join(","));
      followups.push({ spec: "restoration", gear });
    }
  }
  console.log("Rechecking", followups.length, "recombined sets.");
  await evaluate(followups);
  records.push(...followups);
  // Explore armor changes around measured hit-capped leaders even when EP ranks a piece poorly.
  const known = new Set(records.filter(row => row.spec === "enhancement").map(row => row.gear.join()));
  // Verified pieces from the supplied WoWF profile. Fill unverified or out-of-phase slots
  // from a legal measured set; never label the resulting hybrid as the full WoWF set.
  const reference: Record<number, number> = {
    0: 20134, 1: 22150, 2: 14503, 4: 11726, 5: 13211, 6: 14615, 7: 14614,
    8: 14612, 9: 14616, 12: 272437, 13: 11815, 14: 280056, 15: 0, 16: 272432,
  };
  const references: typeof records = [];
  if (Object.values(reference).every(id => id === 0 || byId.has(id))) {
    for (const row of bundle.sets.enhancement) {
      const gear = Object.assign(row.gear.slice(), reference);
      if (known.has(gear.join())) continue;
      validateGear(gear, byId);
      known.add(gear.join());
      references.push({spec: "enhancement", gear});
    }
  }
  await evaluate(references);
  records.push(...references);
  for (const spec of activeSpecs) {
    if (spec === "restoration") continue;
    const additions = new Map<string, number[]>();
    const existing = new Set(bundle.sets[spec].map((row: any) => row.gear.join()));
    for (const pool of pools) {
      const allowed = new Set(pool.map(item => item.id));
      const measured = bundle.sets[spec]
        .filter((row: any) => row.gear.every((id: number) => !id || allowed.has(id)))
        .map((row: any) => [row.gear, row.dps]);
      const candidates = pool.map(item => ({
        id: item.id, armor: item.armor, type: item.type, set: item.set, unique: item.unique,
        category: item.category, ep: itemEP(item, spec), hit: item.rating[17] ?? 0,
      }));
      const gears: number[][] = JSON.parse(execFileSync("python3", [path.join(root, "dev/finalists.py")], {
        input: JSON.stringify({role: spec, measured, items: candidates}), encoding: "utf8",
        maxBuffer: 16 * 1024 * 1024,
      }));
      for (const gear of gears) {
        const key = gear.join();
        if (!existing.has(key)) additions.set(key, gear);
      }
    }
    const extra = Array.from(additions.values(), gear => ({spec, gear}));
    await evaluate(extra);
    records.push(...extra);
  }
  for (const spec of activeSpecs) {
    bundle.sets[spec].sort(
      (a: any, b: any) =>
        b.perf - a.perf ||
        (spec === "restoration"
          ? Number(b.gear[16] === 23200) - Number(a.gear[16] === 23200)
          : 0) ||
        a.gear.join().localeCompare(b.gear.join()),
    );
    for (const needMail of [true, false])
      for (const noRep of [true, false])
        if (
          !bundle.sets[spec].some(
            (r: any) =>
              (!needMail || r.mail) && (!noRep || !r.rep) && r.perf > 0,
          )
        )
          throw Error("Missing comparison for " + spec);
  }
}

function writeBundle() {
  // The custom picker needs item stats even if no finalist wears the item.
  for (const x of items) {
    const id = x.id;
    bundle.items[id] = [x.name, x.source, x.armor, x.quality, x.icon];
  }
  const data = "local _, ns = ...\nns.data = " + toLua(bundle) + "\n";
  fs.writeFileSync(path.join(root, "Data.lua.tmp"), data);
  fs.renameSync(path.join(root, "Data.lua.tmp"), path.join(root, "Data.lua"));
  console.log(
    "Wrote Data.lua",
    data.length,
    "characters,",
    items.length,
    "catalog items.",
  );
}

try {
  await refresh();
} finally {
  fs.rmSync(scratch, { recursive: true, force: true });
}
