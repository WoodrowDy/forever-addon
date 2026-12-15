import fs from "node:fs";
import { catalog } from "./catalog.ts";
const db = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const excluded = new Map<number,string>();
const items = catalog(db,11,excluded);
const preRaid = process.env.BISFIT_POOL === "raid"
  ? catalog(db, 11, new Map(), "preraid").map(item => item.id)
  : undefined;
console.log(JSON.stringify({items, preRaid, excluded: Object.fromEntries(excluded)}));
