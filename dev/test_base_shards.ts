// A sharded baseline must restore the exact single-worker order and refuse mismatched artifacts.
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { BASE_PARTS, basePlan, readBaseParts, writeBasePart, readRoleResults, writeRoleResults, type MeasuredRow } from "./base_shards.ts";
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
  const role = "enhancement";
  const roleFile = path.join(directory, "shaman-role-enhancement.json");
  const roleCandidates = candidates.filter(row => row.spec === role);
  const rolePlan = basePlan(roleCandidates, "same binary / profiles / revision");
  const sets = single.filter(row => row.spec === role).map(row => row.entry);
  const readRole = () => readRoleResults(roleFile, role, "revision", rolePlan, roleCandidates);
  writeRoleResults(roleFile, role, "revision", rolePlan, sets);
  assert.deepEqual(readRole(), sets);
  assert.throws(() => readRoleResults(roleFile, "elemental", "revision", rolePlan, roleCandidates), /Incompatible/);
  assert.throws(() => readRoleResults(roleFile, role, "other revision", rolePlan, roleCandidates), /Incompatible/);
  assert.throws(() => readRoleResults(roleFile, role, "revision", differentBuild, roleCandidates), /Incompatible/);
  const corruptRole = JSON.parse(fs.readFileSync(roleFile, "utf8"));
  corruptRole.sets[0].perf++;
  fs.writeFileSync(roleFile, JSON.stringify(corruptRole));
  assert.throws(readRole, /Incompatible/);
  writeRoleResults(roleFile, role, "revision", rolePlan, sets.slice(1));
  assert.throws(readRole, /Incompatible/);
  writeRoleResults(roleFile, role, "revision", rolePlan, [sets[1], ...sets.slice(1)]);
  assert.throws(readRole, /Invalid/);
  const missing = {...sets[0], gear: sets[0].gear.map(id => id + 10000)};
  writeRoleResults(roleFile, role, "revision", rolePlan, [missing, ...sets.slice(1)]);
  assert.throws(readRole, /Missing baseline/);
  console.log("OK: stable baseline and per-specialization results, missing/duplicate rows and provenance checks");
} finally {
  fs.rmSync(directory, {recursive: true, force: true});
}
