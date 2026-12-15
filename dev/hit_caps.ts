// Build maximum equipment hit from legal slot groups, independent of the DPS shortlist.
import fs from "node:fs";
import { armorSlots, catalog, type Item } from "./catalog.ts";
import { hitSet, hitPlans } from "./search.ts";

const db = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const output = ["local _,ns=..."];

function writePool(pool: string, itemsKey: string, capsKey: string) {
  output.push(`ns.${capsKey}={}`, `ns.${itemsKey}={}`);
  for (const [token, classId] of [["SHAMAN", 7], ["DRUID", 11]] as const) {
    const items = catalog(db, classId, new Map(), pool);
    output.push(`ns.${itemsKey}.${token}={`);
    for (const i of items) {
      output.push(`[${i.id}]={${[i.type,i.armor,i.hand,i.weapon,i.category,+i.unique,+i.rep,i.set].join(",")}},`);
    }
    output.push("}");
    if (classId === 7) {
      writeCaps(items, capsKey, "enhancement", classId, 227017);
      writeCaps(items, capsKey, "elemental", classId, 227001);
    } else {
      writeCaps(items, capsKey, "cat", classId, 0);
      writeCaps(items, capsKey, "balance", classId, 0);
    }
  }
}

function writeCaps(items: Item[], capsKey: string, role: string, classId: number, tierStart: number) {
  const categorySlot = new Map<number,number>();
  for (const item of items) {
    if (!item.category) continue;
    if (categorySlot.has(item.category) && categorySlot.get(item.category)!==item.type)
      throw Error("Cross-slot unique category requires joint optimization");
    categorySlot.set(item.category,item.type);
  }
  for (const strict of [false,true]) for (const noRep of (classId===7?[false,true]:[false]))
    for (const noTier of (classId===7?[false,true]:[false])) {
      const pool=items.filter(i => !(noRep && i.rep) &&
        !(classId===7 && i.set===1679 && (noTier || i.id<tierStart || i.id>=tierStart+8)) &&
        !(strict && armorSlots.includes(i.type-1) && i.armor!==(classId===7?3:2)));
      type Choice = {hit: number; hitSet: number};
      const groups: Choice[][] = Array.from({length: 14}, () => []);
      const slots: Map<number, Choice>[] = Array.from({length:17},()=>new Map());
      const groupForSlot: number[]=[];
      function option(group:number, firstSlot:number, ids: (Item|undefined)[]) {
        const hit = ids.reduce((n,i)=>n+(i?.rating[17]??0),0);
        const choice = {hit, hitSet: hitSet(ids[0]!)};
        groups[group-1].push(choice);
        ids.forEach((i,k)=>{
          const slot=firstSlot+k;
          groupForSlot[slot]=group-1;
          if (i && hit > (slots[slot].get(i.id)?.hit ?? -1)) slots[slot].set(i.id, choice);
        });
      }
      function compatible(a:Item,b:Item) {
        return !(a.id===b.id && a.unique) && !(a.category && a.category===b.category)
          && !(a.id!==b.id && [13965,13968].includes(a.id) && [13965,13968].includes(b.id));
      }
      for (let type=1;type<=14;type++) {
        const group=pool.filter(i=>i.type===type);
        if(type===11 || type===12) {
          for(const a of group) for(const b of group)
            if(compatible(a,b)) option(type,type===11?10:12,[a,b]);
        } else if(type===13) {
          const offTypes=classId===7?[5,7]:[5];
          for(const a of group.filter(i=>[1,2,4].includes(i.hand) && !offTypes.includes(i.weapon))) {
            if(a.hand===4 || classId===11) option(type,14,[a,undefined]);
            if(a.hand!==4) for(const b of group.filter(i=>offTypes.includes(i.weapon)))
              if(compatible(a,b)) option(type,14,[a,b]);
          }
        } else for(const a of group) option(type,type===14?16:type-1,[a]);
      }
      if(groups.some(g => !g.length)) throw Error("Incomplete gear pool for "+role);
      const plans = hitPlans(groups);
      const tables = slots.map((slot,index) => {
        const pinned = plans.pinned[groupForSlot[index]];
        const entries = [...slot].map(([id, choice]) => {
          const free = pinned[choice.hitSet].freeHit;
          return `[${id}]=${free + choice.hit}`;
        });
        return "{" + entries.join(",") + "}";
      });
      const key = [role,+strict,+noRep,+noTier].join("/");
      output.push(`ns.${capsKey}["${key}"]={max=${plans.best.freeHit},${tables.join(",")}}`);
    }
}
const pool = process.env.BISFIT_POOL ?? "preraid";
writePool(pool, "customItems", "hitCaps");
if (pool === "raid") writePool("preraid", "preRaidItems", "preRaidCaps");
fs.writeFileSync("HitCaps.lua.tmp", output.join("\n")+"\n");
fs.renameSync("HitCaps.lua.tmp","HitCaps.lua");
