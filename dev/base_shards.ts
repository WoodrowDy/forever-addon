// Keep each shaman gear set on a stable worker and restore the original search order on merge.
import { createHash } from "node:crypto";
import fs from "node:fs";
import type { Spec } from "./search.ts";

export const BASE_PARTS = 8;
type Candidate = {spec: Spec; gear: number[]};
export type MeasuredRow = {spec: Spec; entry: {gear: number[]; perf: number; se: number;
  dps?: number; cast?: number; heal: number; stats: number[]; bonuses: string[];
  mail: boolean; rep: boolean; tier: boolean}};

export function basePlan(candidates: Candidate[], inputs: string) {
  const parts: number[][] = Array.from({length: BASE_PARTS}, () => []);
  const fingerprint = createHash("sha256").update(inputs);
  candidates.forEach(({spec, gear}, index) => {
    const key = spec + "/" + gear.join(",");
    fingerprint.update("\n" + key);
    // Matches gear_shard's first 64 bits modulo eight, without Number precision loss.
    const part = Number(createHash("sha256").update(key).digest().readBigUInt64BE() % BigInt(BASE_PARTS));
    parts[part].push(index);
  });
  return {parts, fingerprint: fingerprint.digest("hex")};
}

type Plan = ReturnType<typeof basePlan>;
function writeArtifact(filename: string, value: unknown) {
  const pending = filename + "." + process.pid + ".tmp";
  try {
    fs.writeFileSync(pending, JSON.stringify(value));
    fs.renameSync(pending, filename);
  } finally {
    fs.rmSync(pending, {force: true});
  }
}

export function writeBasePart(filename: string, plan: Plan, part: number, rows: MeasuredRow[]) {
  writeArtifact(filename, {fingerprint: plan.fingerprint, part, rows});
}

type Entry = MeasuredRow["entry"];

function validEntry(spec: Spec, row: Entry) {
  return row && Number.isFinite(row.perf) && row.perf > 0 && Number.isFinite(row.se) && row.se >= 0 &&
    Number.isFinite(row.heal) &&
    (spec === "restoration" ? Number.isFinite(row.cast) && row.cast! > 0 && row.heal > 0 : row.dps === row.perf) &&
    Array.isArray(row.stats) && row.stats.length === 19 && row.stats.every(Number.isFinite) &&
    Array.isArray(row.bonuses) && row.bonuses.every(v => typeof v === "string") &&
    [row.mail, row.rep, row.tier].every(v => typeof v === "boolean");
}

export function readBaseParts(plan: Plan, candidates: Candidate[], filename: (part: number) => string) {
  const ordered: MeasuredRow[] = new Array(candidates.length);
  plan.parts.forEach((indexes, part) => {
    const file = filename(part);
    const artifact = JSON.parse(fs.readFileSync(file, "utf8"));
    if (artifact.fingerprint !== plan.fingerprint || artifact.part !== part ||
        !Array.isArray(artifact.rows) || artifact.rows.length !== indexes.length) {
      throw Error("Incompatible shaman baseline artifact: " + file);
    }
    indexes.forEach((index, offset) => {
      const expected = candidates[index], measured = artifact.rows[offset];
      const row = measured?.entry;
      if (!validEntry(expected.spec, row) || measured.spec !== expected.spec ||
          !Array.isArray(row.gear) || row.gear.length !== expected.gear.length ||
          !row.gear.every((id: number, slot: number) => id === expected.gear[slot])) {
        throw Error(`Invalid shaman baseline row ${offset + 1} in ${file}`);
      }
      ordered[index] = measured;
    });
  });
  return ordered;
}


function roleDigest(sets: Entry[]) {
  return createHash("sha256").update(JSON.stringify(sets)).digest("hex");
}

export function writeRoleResults(filename: string, role: Spec, revision: string, plan: Plan, sets: Entry[]) {
  writeArtifact(filename, {role, revision, fingerprint: plan.fingerprint, digest: roleDigest(sets), sets});
}

export function readRoleResults(filename: string, role: Spec, revision: string, plan: Plan, baseline: Candidate[]): Entry[] {
  const data = JSON.parse(fs.readFileSync(filename, "utf8"));
  if (data.role !== role || data.revision !== revision || data.fingerprint !== plan.fingerprint ||
      !Array.isArray(data.sets) || data.sets.length < baseline.length || data.digest !== roleDigest(data.sets)) {
    throw Error("Incompatible shaman specialization results: " + filename);
  }
  const seen = new Set<string>();
  for (const row of data.sets) {
    if (!validEntry(role, row) || !Array.isArray(row.gear) || row.gear.length !== 17 ||
        !row.gear.every((id: number) => Number.isSafeInteger(id) && id >= 0) || seen.has(row.gear.join())) {
      throw Error("Invalid shaman specialization row: " + filename);
    }
    seen.add(row.gear.join());
  }
  if (!baseline.every(({gear}) => seen.has(gear.join()))) throw Error("Missing baseline gear in " + filename);
  return data.sets;
}
