local _, ns = ...
-- Legacy packages have a single dataset. Switch the generated tables together
-- so the item picker, hit ceilings and measurements always describe one pool.
local preraid
ns.pool="preraid"
function ns.selectPool(pool)
    if not ns.raid then return ns.pool end
    if not preraid then
        preraid={}
        for key in pairs(ns.raid) do preraid[key]=ns[key] end
    end
    ns.pool=pool=="raid" and "raid" or "preraid"
    local source=ns.pool=="raid" and ns.raid or preraid
    for key in pairs(ns.raid) do ns[key]=source[key] end
    return ns.pool
end

local armorSlots = {1,3,5,6,7,8,9,10}
local armorNames={"천","가죽","사슬","판금"}
function ns.slotItemName(slot,id)
    for _,armorSlot in ipairs(armorSlots) do
        if slot==armorSlot then
            local material=armorNames[ns.data.items[id][3]]
            if material then return "["..material.."] "..ns.itemName(id) end
        end
    end
    return ns.itemName(id)
end
local function matchesPins(gear,p)
    if p.pins then
        for slot,id in pairs(p.pins) do
            if gear[slot]~=id then return false end
        end
    end
    if not p.pin then return true end
    if p.pinSlot then return gear[p.pinSlot]==p.pin end
    for _,id in ipairs(gear) do if id==p.pin then return true end end
    return false
end
function ns.planRows(role)
    return ns.data.sets[role] or ns.druidSets[role]
end
-- All equipment hit values are rating points (10 rating = one percentage point).
local function equipmentHit(gear)
    local hit,bonus,counts=0,0
    local hitSet=ns.hitBonuses and ns.hitSet
    for _,id in ipairs(gear) do
        hit=hit+(ns.itemHit[id] or 0)
        local set=hitSet and hitSet[id]
        if set then
            counts=counts or {}
            counts[set]=(counts[set] or 0)+1
            local rule=ns.hitBonuses[set]
            if rule and counts[set]==rule[1] then bonus=bonus+rule[2] end
        end
    end
    return hit+bonus,bonus
end
function ns.gearHitRating(gear)
    return (equipmentHit(gear))
end
-- Item EP includes the printed hit. Add the set bonus before capping both.
function ns.gearEP(role,gear,target)
    local base=0
    for _,id in ipairs(gear) do
        if id~=0 then
            local ep=ns.itemEP[role][id]
            if not ep then return nil end
            base=base+ep
        end
    end
    local hit,bonus=equipmentHit(gear)
    local surplus=target and math.max(0,hit-10*target) or 0
    return base+(bonus-surplus)*ns.hitWeight[role]
end
function ns.replacementGear(class,gear,slot,id)
    local updated={unpack(gear)}
    updated[slot]=id
    local item=ns.customItems[class.token][id]
    if slot==15 and item and item[3]==4 then updated[16]=0 end
    return updated
end
local function better(a,b,mode)
    if not b then return true end
    if a.short~=b.short then return a.short<b.short end
    if mode=="prefer" and a.other~=b.other then return a.other<b.other end
    if a.score==b.score and a.dtps then return a.dtps<b.dtps end
    if a.dtps then return a.score<b.score end
    return a.score>b.score
end
-- Continuous static MP5, full mana at pull, no overheal or consumables.
-- Stop casting until enough mana is available; only completed casts heal.
function ns.healingBudget(heal, cast, cost, maximum, mp5)
    local elapsed,mana,count=0,maximum,0
    local regen=mp5/5
    while mana>=cost or (regen>0 and maximum>=cost) do
        local wait=mana>=cost and 0 or (cost-mana)/regen
        if elapsed+wait+cast>180 then break end
        mana=math.min(maximum,mana+wait*regen)-cost
        elapsed=elapsed+wait+cast
        mana=math.min(maximum,mana+cast*regen)
        count=count+1
    end
    return count*heal/180,math.min(maximum,mana+(180-elapsed)*regen)
end
local healCache={}
local function healing(role,row)
    if not healCache[row] then
        local heal,cast,cost,mana,mp5
        if role=="restoration" then
            heal,cast,cost,mana,mp5=row.heal,row.cast or row.heal/row.perf,361,row.stats[11],row.stats[10]
        else
            local b=row.bench
            heal,cast,cost,mana,mp5=b.heal,b.cast,755,b.mana,b.mp5
        end
        local hps,ending=ns.healingBudget(heal,cast,cost,mana,mp5)
        healCache[row]={hps=hps,ending=ending,mp5=mp5}
    end
    return healCache[row]
end
function ns.referenceRank(role)
    if ns.data.referenceRanks then return ns.data.referenceRanks[role] end
    if role=="balance" then return 2 elseif role=="cat" then return 1 end
    local build=ns.data.builds[role]
    if build and role~="restoration" then
        local tree=build:match("^[^-]*%-[^-]*%-(.*)$") or ""
        return tonumber(tree:sub(2,2)) or 0
    end
end
local function roleScore(role,row,rank)
    if rank~=nil and ns.referenceRank(role)~=nil then
        local ranks=(row.bench or row).ranks
        if ranks and ranks[rank+1] then return ranks[rank+1][1] end
        if rank~=ns.referenceRank(role) then return nil end
    end
    if role=="restoration" or role=="druidHeal" then return healing(role,row).hps end
    if role=="bear" then return row.bench.tmi end
    if row.bench then return row.bench.dps end
    return row.dps or row.perf
end
local function gearTarget(role,p)
    return ns.roles[role][2] and (p.target or (role=="bear" and 0 or ns.roles[role][2])) or 0
end
local function gearResult(class,role,row,score,target)
    local hit,other=ns.gearHitRating(row.gear)/10,0
    for _,slot in ipairs(armorSlots) do
        if ns.data.items[row.gear[slot]][3]~=class.armor then other=other+1 end
    end
    local result={row=row,score=score,hit=hit,short=math.max(0,target-hit),other=other}
    if score then
        if role=="bear" then result.dtps=row.bench.dtps end
        if role=="restoration" or role=="druidHeal" then result.healing=healing(role,row) end
    end
    return result
end
function ns.plan(class,role,p,picker,preview)
    local left,right
    local leftCount,rightCount=0,0
    local target=gearTarget(role,p)
    for _,row in ipairs(ns.planRows(role)) do
        local score=roleScore(role,row,p.rank)
        if score and matchesPins(row.gear,p) and not (p.noRep and row.rep) and not (p.noTier and row.tier) then
            local result=gearResult(class,role,row,score,target)
            local leftOK=result.other==0 or p.prefer
            if picker and (picker.side==2 or leftOK) then
                local id=row.gear[picker.slot]
                if id>0 then picker.ids[id]=true end
            end
            local selected=not preview or row.gear[preview.slot]==preview.id
            if not preview or preview.side~=2 or selected then
                rightCount=rightCount+1
                if better(result,right,"mixed") then right=result end
            end
            if leftOK and (not preview or preview.side~=1 or selected) then
                leftCount=leftCount+1
                if better(result,left,p.prefer and "prefer" or "strict") then left=result end
            end
        end
    end
    return left,right,leftCount,rightCount
end
-- A farming step changes exactly one equipped armor piece; all other slots stay fixed.
function ns.oneArmorUpgrade(class,role,p,base)
    if not base or base.other~=0 or base.short>0 then return end
    local best,slotIndex
    for _,row in ipairs(ns.planRows(role)) do
        local score=roleScore(role,row,p.rank)
        if score and score>base.score and (not best or score>best.score)
            and not (p.noRep and row.rep or p.noTier and row.tier) then
            local changed
            for i,id in ipairs(row.gear) do
                if id~=base.row.gear[i] then
                    if changed then changed=nil;break end
                    changed=i
                end
            end
            if changed and matchesPins(row.gear,p) then
                for _,slot in ipairs(armorSlots) do
                    if changed==slot then
                        local id=row.gear[slot]
                        local hit=ns.gearHitRating(row.gear)
                        if ns.data.items[id][3]~=class.armor and hit+0.00001>=10*(p.target or 0) then
                            best={score=score,item=id};slotIndex=slot
                        end
                        break
                    end
                end
            end
        end
    end
    return best,slotIndex
end
function ns.maxGearHit(role,p,strict)
    local shaman=role=="enhancement" or role=="elemental"
    local key=table.concat({role,strict and 1 or 0,shaman and p.noRep and 1 or 0,shaman and p.noTier and 1 or 0},"/")
    local caps=ns.hitCaps and ns.hitCaps[key]
    if not caps then return end
    local pinnedId,pinnedSlot=p.pin,p.pinSlot
    for slot,id in pairs(p.pins or {}) do
        -- HitCaps stores a ceiling for one pinned item at a time.
        if pinnedId and (id~=pinnedId or (pinnedSlot and slot~=pinnedSlot)) then return end
        pinnedId,pinnedSlot=id,slot
    end
    if not pinnedId then return caps.max/10 end
    if pinnedSlot then
        local hit=caps[pinnedSlot] and caps[pinnedSlot][pinnedId]
        return hit and hit/10
    end
    local best
    for slot=1,17 do
        local hit=caps[slot][pinnedId]
        if hit and (not best or hit>best) then best=hit end
    end
    if best then return best/10 end
end
function ns.materialSummary(class,result)
    if result.other==0 then return "" end
    if result.other==1 then
        for _,slot in ipairs(armorSlots) do
            local armor=ns.data.items[result.row.gear[slot]][3]
            if armor~=class.armor then
                return (armor==1 and "천" or "가죽").." "..ns.slotNames[slot].." 1부위"
            end
        end
    end
    return "다른 재질 "..result.other.."부위"
end

function ns.planStatus(result,class)
    if not result then return "조건에 맞는 후보 없음" end
    local status=result.short>0 and string.format("목표 미달성 · %.1f%%p 부족",result.short) or "목표 달성"
    if class and result.other>0 then status=status.." · "..ns.materialSummary(class,result) end
    return status
end

function ns.currentTalentRank(class)
    if not UnitClass or select(2,UnitClass("player"))~=class.token then return end
    if not GetNumTalents or not GetTalentInfo then return end
    local t=class.talent
    local localized=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(t.spell)
    if not localized and GetSpellInfo then localized=GetSpellInfo(t.spell) end
    local count=GetNumTalents(t.tree)
    for index=1,count or 0 do
        local name,_,tier,column,rank,maxRank=GetTalentInfo(t.tree,index)
        if name and type(rank)=="number" and rank>=0 and rank<=t.max and tier==t.tier and column==t.column and maxRank==t.max
            and (name==localized or name==t.name) then return rank end
    end
end

-- Index each pool's rows once. Talent ranks use the same measured equipment.
local customRows={}
function ns.customScore(role,gear,rank)
    local source=ns.planRows(role)
    if not customRows[source] then
        local rows={}
        for _,row in ipairs(source) do
            local key=table.concat(row.gear,",")
            rows[key]=rows[key] or row
        end
        customRows[source]=rows
    end
    local row=customRows[source][table.concat(gear,",")]
    if row then return roleScore(role,row,rank),row end
end

-- Only report a swap measurement when the whole resulting set was benchmarked.
function ns.swapDelta(role,from,slot,to,rank,class)
    if not from or not to or not ns.planRows(role) then return end
    local gear=ns.replacementGear(class or ns.classes[ns.druidSets[role] and 2 or 1],from.gear,slot,to)
    local score=ns.customScore(role,gear,rank)
    local previous=ns.customScore(role,from.gear,rank)
    if score and previous then return score-previous end
end

local slotTypes={1,2,3,4,5,6,7,8,9,10,11,11,12,12,13,13,14}
local tierStarts={enhancement=227017,elemental=227001,restoration=227009}

-- Recheck saved custom sets against current equipment restrictions as well.
local function canEquip(class,role,p,strict,gear,slot,id)
    local catalog=ns.customItems[class.token]
    local item=catalog[id]
    if not item or item[1]~=slotTypes[slot] or not ns.itemEP[role][id] or not ns.data.items[id] then return false end
    local _,armor,hand,weapon,category,unique,rep,set=unpack(item)
    if strict and (slot==1 or slot==3 or (slot>=5 and slot<=10)) and armor~=class.armor then return false end
    if p.noRep and rep==1 then return false end
    local start=tierStarts[role]
    if set==1679 and start and (p.noTier or id<start or id>=start+8) then return false end
    if slot==15 then
        if (hand~=1 and hand~=2 and hand~=4) or weapon==5 or weapon==7 then return false end
    elseif slot==16 then
        local main=catalog[gear[15]]
        if hand~=3 or not main or main[3]==4 then return false end
        if weapon~=5 and not (class.token=="SHAMAN" and weapon==7) then return false end
    end
    for other,equipped in ipairs(gear) do
        if other~=slot and not (slot==15 and hand==4 and other==16) then
            local peer=catalog[equipped]
            if (unique==1 and equipped==id) or (peer and category~=0 and peer[5]==category)
                or (id==13965 and equipped==13968) or (id==13968 and equipped==13965) then
                return false
            end
        end
    end
    return true
end

function ns.customOptions(class,role,p,strict,gear,slot)
    local options={}
    local hasPins=p.pin or (p.pins and next(p.pins))
    for id in pairs(ns.customItems[class.token]) do
        if canEquip(class,role,p,strict,gear,slot,id)
            and (not hasPins or matchesPins(ns.replacementGear(class,gear,slot,id),p)) then
            options[#options+1]=id
        end
    end
    table.sort(options,function(a,b)
        local x,y=ns.itemEP[role][a],ns.itemEP[role][b]
        if x==y then return a<b end
        return x>y
    end)
    return options
end

function ns.customResult(class,role,p,gear,strict)
    if type(gear)~="table" or #gear~=17 or not matchesPins(gear,p) then return end
    for slot=1,17 do
        local id=gear[slot]
        if not (id==0 and slot==16) and not canEquip(class,role,p,strict,gear,slot,id) then return end
    end
    local score,row=ns.customScore(role,gear,p.rank)
    local result=gearResult(class,role,row or {gear=gear},score,gearTarget(role,p))
    result.custom=true
    return result
end
