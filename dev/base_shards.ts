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
export function writeBasePart(filename: string, plan: Plan, part: number, rows: MeasuredRow[]) {
  const pending = filename + "." + process.pid + ".tmp";
  try {
    fs.writeFileSync(pending, JSON.stringify({fingerprint: plan.fingerprint, part, rows}));
    fs.renameSync(pending, filename);
  } finally {
    fs.rmSync(pending, {force: true});
  }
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
      if (!row || measured.spec !== expected.spec ||
          !Array.isArray(row.gear) || row.gear.length !== expected.gear.length ||
          !row.gear.every((id: number, slot: number) => id === expected.gear[slot]) ||
          !Number.isFinite(row.perf) || row.perf <= 0 || !Number.isFinite(row.se) || row.se < 0 ||
          !Number.isFinite(row.heal) ||
          (expected.spec === "restoration" ? !Number.isFinite(row.cast) || row.cast <= 0 || row.heal <= 0 : row.dps !== row.perf) ||
          !Array.isArray(row.stats) || row.stats.length !== 19 || !row.stats.every(Number.isFinite) ||
          !Array.isArray(row.bonuses) || !row.bonuses.every((v: unknown) => typeof v === "string") ||
          [row.mail, row.rep, row.tier].some(value => typeof value !== "boolean")) {
        throw Error(`Invalid shaman baseline row ${offset + 1} in ${file}`);
      }
      ordered[index] = measured;
    });
  });
  return ordered;
}
