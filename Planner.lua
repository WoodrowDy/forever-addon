local _, ns = ...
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
function ns.gearHitRating(gear)
    local hit=0
    for _,id in ipairs(gear) do hit=hit+(ns.itemHit[id] or 0) end
    return hit
end
-- Item EP already includes all hit. Remove only the portion exceeding this
-- equipment goal. This score ranks swaps; it does not model attack outcomes.
function ns.gearEP(role,gear,target)
    local base=0
    for _,id in ipairs(gear) do
        if id~=0 then
            local ep=ns.itemEP[role][id]
            if not ep then return nil end
            base=base+ep
        end
    end
    if target then
        local surplus=math.max(0,ns.gearHitRating(gear)-10*target)
        base=base-surplus*ns.hitWeight[role]
    end
    return base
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
                        local hit=base.hit*10-(ns.itemHit[base.row.gear[slot]] or 0)+(ns.itemHit[id] or 0)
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

-- Only report a swap measurement when the whole resulting set was benchmarked.
local measured={}
function ns.swapDelta(role,from,slot,to,rank,class)
    if not from or not to or not ns.planRows(role) then return end
    local key=role..tostring(rank)
    if not measured[key] then
        local map={}
        for _,r in ipairs(ns.planRows(role)) do map[table.concat(r.gear,",")]=roleScore(role,r,rank) end
        measured[key]=map
    end
    local gear=ns.replacementGear(class or ns.classes[ns.druidSets[role] and 2 or 1],from.gear,slot,to)
    local score=measured[key][table.concat(gear,",")]
    local previous=measured[key][table.concat(from.gear,",")]
    if score and previous then return score-previous end
end

local slotTypes={1,2,3,4,5,6,7,8,9,10,11,11,12,12,13,13,14}
local tierStarts={enhancement=227017,elemental=227001,restoration=227009}

function ns.customOptions(class,role,p,strict,gear,slot)
    local catalog=ns.customItems[class.token]
    local options={}
    local hasPins=p.pin or (p.pins and next(p.pins))
    for id,item in pairs(catalog) do
        local kind,armor,hand,weapon,category,unique,rep,set=unpack(item)
        local valid=kind==slotTypes[slot] and ns.itemEP[role][id] and ns.data.items[id]
        if strict and (slot==1 or slot==3 or (slot>=5 and slot<=10)) and armor~=class.armor then valid=false end
        if p.noRep and rep==1 then valid=false end
        if set==1679 and tierStarts[role] then
            valid=valid and not p.noTier and id>=tierStarts[role] and id<tierStarts[role]+8
        end
        if slot==15 then
            valid=valid and (hand==1 or hand==2 or hand==4) and weapon~=5 and weapon~=7
        elseif slot==16 then
            local main=catalog[gear[15]]
            valid=valid and main and main[3]~=4 and (weapon==5 or (class.token=="SHAMAN" and weapon==7))
        end
        if valid then
            for other,equipped in ipairs(gear) do
                if other~=slot and not (slot==15 and hand==4 and other==16) then
                    local peer=catalog[equipped]
                    if (unique==1 and equipped==id) or (peer and category~=0 and peer[5]==category)
                        or (id==13965 and equipped==13968) or (id==13968 and equipped==13965) then
                        valid=false;break
                    end
                end
            end
        end
        if valid and (not hasPins or matchesPins(ns.replacementGear(class,gear,slot,id),p)) then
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

local customRows={}
function ns.customScore(role,gear,rank)
    if not customRows[role] then
        local rows={}
        for _,row in ipairs(ns.planRows(role)) do
            local key=table.concat(row.gear,",")
            rows[key]=rows[key] or row
        end
        customRows[role]=rows
    end
    local row=customRows[role][table.concat(gear,",")]
    if row then return roleScore(role,row,rank),row end
end

function ns.customResult(class,role,p,gear)
    if type(gear)~="table" or #gear~=17 or not matchesPins(gear,p) then return end
    for slot=1,17 do
        local id=gear[slot]
        if not (id==0 and slot==16) and (not ns.data.items[id] or not ns.itemEP[role][id]) then return end
    end
    local score,row=ns.customScore(role,gear,p.rank)
    local result=gearResult(class,role,row or {gear=gear},score,gearTarget(role,p))
    result.custom=true
    return result
end
