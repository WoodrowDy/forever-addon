// A sharded baseline must restore the exact single-worker order and refuse mismatched artifacts.
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { BASE_PARTS, basePlan, readBaseParts, writeBasePart, type MeasuredRow } from "./base_shards.ts";
import type { Spec } from "./search.ts";

const directory = fs.mkdtempSync(path.join(os.tmpdir(), "bisfit-base-check-"));
const file = (i: number) => path.join(directory, `part-${i}.json`);
try {
  const specs: Spec[] = ["enhancement", "elemental", "restoration"];
  const candidates = Array.from({length: 120}, (_, i) => ({
    spec: specs[i % specs.length], gear: Array.from({length: 17}, (_, j) => i * 20 + j + 1),
  }));
  const single: MeasuredRow[] = candidates.map(({spec, gear}, i) => ({spec, entry: {
    gear, perf: i + 1, se: 0.1, heal: 10, stats: Array(19).fill(1), bonuses: [],
    mail: false, rep: false, tier: false, ...(spec === "restoration" ? {cast: 1.5} : {dps: i + 1}),
  }}));
  const plan = basePlan(candidates, "same binary / profiles / revision");
  assert.equal(plan.parts.length, BASE_PARTS);
  assert.equal(new Set(plan.parts.flat()).size, candidates.length);
  for (const [part, indexes] of plan.parts.entries()) {
    assert.ok(indexes.length >= 2);
    writeBasePart(file(part), plan, part, indexes.map(index => single[index]));
  }
  const collect = () => readBaseParts(plan, candidates, file);
  assert.deepEqual(collect(), single);
  const differentBuild = basePlan(candidates, "changed talent allocation");
  assert.throws(() => readBaseParts(differentBuild, candidates, file), /Incompatible/);
  const target = file(0), contents = fs.readFileSync(target, "utf8");
  function corrupt(edit: (artifact: any) => void) {
    const artifact = JSON.parse(contents);
    edit(artifact);
    fs.writeFileSync(target, JSON.stringify(artifact));
    assert.throws(collect, /baseline/);
  }
  corrupt(artifact => artifact.rows.pop());
  corrupt(artifact => { artifact.rows[1] = artifact.rows[0]; });
  corrupt(artifact => { artifact.part = 1; });
  corrupt(artifact => { artifact.rows[0].entry.perf = null; });
  fs.rmSync(target);
  assert.throws(collect, /ENOENT/);
  console.log("OK: eight baseline shards, stable order, missing/duplicate rows and revision mismatch checks");
} finally {
  fs.rmSync(directory, {recursive: true, force: true});
}
