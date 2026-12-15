-- Run at the addon repository root: lua5.1 dev/test.lua
local ns={}
local function loadAddon(name) assert(loadfile(name..".lua"))("BiSFit",ns) end
loadAddon("Data");loadAddon("Compare")
loadAddon("Classes/Shaman");loadAddon("Classes/Druid")
loadAddon("PlannerData");loadAddon("HitCaps");loadAddon("ConfirmedDPS");loadAddon("Pools")
local d=ns.data
assert(d.items[277117][2]:find("그리즐"));assert(d.items[11726][2]:find("고로쉬"))
local referenceFound = false
for _, row in ipairs(d.sets.enhancement) do
    local gear = row.gear
    if gear[1]==20134 and gear[2]==22150 and gear[3]==14503 and gear[5]==11726
        and gear[7]==14615 and gear[8]==14614 and gear[9]==14612 and gear[10]==14616
        and gear[13]==272437 and gear[14]==11815 and gear[15]==280056 then
        referenceFound = true
        break
    end
end
assert(referenceFound, "missing measured WoWF reference variant")
local armor={1,3,5,6,7,8,9,10}
assert(not d.items[279260],"craft locked behind an unreleased raid material")
local totals=0
for spec,rows in pairs(d.sets) do
    assert(ns.specNames[spec] and #rows>0)
    local previous=math.huge
    local seen={}
    for _,r in ipairs(rows) do
        totals=totals+1;assert(r.perf>0 and r.perf<=previous);previous=r.perf
        assert(#r.gear==17 and #r.stats==19 and r.se>=0)
        local key=table.concat(r.gear,",");assert(not seen[key],"duplicate set");seen[key]=true
        local mail=true
        for _,slot in ipairs(armor) do if d.items[r.gear[slot]][3]~=3 then mail=false end end
        assert(mail==r.mail)
        for i,id in ipairs(r.gear) do assert(d.items[id] or (i==16 and id==0),"missing item") end
        if spec=="restoration" then assert(r.heal>0 and r.se==0) else assert(r.heal==0 and r.se>0) end
    end
    for _,noRep in ipairs({false,true}) do
      for _,noTier in ipairs({false,true}) do
        local state=ns.newState({spec=spec,noRep=noRep,noTier=noTier})
        local m,x=ns.compare(state)
        assert(m and x and m.mail and x.perf>=m.perf)
        if noRep then assert(not m.rep and not x.rep) end
        if noTier then assert(not m.tier and not x.tier) end
        for slot=1,17 do
            for _,id in ipairs(ns.options(state,slot,true)) do
                state.pin=id;m,x=ns.compare(state)
                assert(m and x,"missing pinned comparison")
                local found=false
                for _,g in ipairs(m.gear) do if g==id then found=true end end
                assert(found)
            end
        end
      end
    end
end
local mail,mix=ns.compare({spec="enhancement",pin=14503})
assert(not mail and mix,"leather pin should only match mixed gear")
assert(ns.newState({spec="priest",pin=-7}).spec=="enhancement")
assert(ns.newState({spec="priest",pin=-7}).pin==nil)
assert(ns.difference(nil,mix)==nil)
local same,percent=ns.difference(mix,mix);assert(same==0 and percent==0)

-- Smoke the full slash-command/UI path using frame doubles. A client test is separate.
local nodes,events={},{}
local blank=function() end
local methods={}
function methods:SetScript(key,f) self.hooks[key]=f end
function methods:RegisterEvent(key) events[key]=self end
function methods:SetText(text) self.text=text end
function methods:SetSize(w,h) self.w=w;self.h=h end
function methods:GetWidth() return self.w or 1200 end
function methods:GetHeight() return self.h or 800 end
function methods:GetFrameLevel() return 5 end
function methods:Show() self.visible=true end
function methods:Hide() self.visible=false;if self.hooks.OnHide then self.hooks.OnHide(self) end end
function methods:IsShown() return self.visible==true end
local function new(kind,name)
    local t=setmetatable({kind=kind,hooks={}}, {__index=function(_,k) return methods[k] or (k:match("^%u") and blank) end})
    nodes[#nodes+1]=t;if name then _G[name]=t end;return t
end
function methods:CreateTexture() return new("Texture") end
function methods:CreateFontString() return new("FontString") end
CreateFrame=new;UISpecialFrames={};SlashCmdList={};UIParent=new("Frame");GameTooltip=new("Frame")
C_Timer={After=function(_,f) f() end}
GetBuildInfo=function() return "1.60.1","test" end
if not unpack then unpack=table.unpack end
C_Item={GetItemIconByID=function(id) return id end}
assert(ns.druidIterations.dps == d.iterations and ns.druidIterations.bear > 0)
loadAddon("Planner");loadAddon("PlannerWindow")
function methods:GetText() return self.text end
for _,class in ipairs(ns.classes) do
    for _,role in ipairs(class.roles) do
        local strict,mixed=ns.plan(class,role,{target=0})
        assert(strict and strict.other==0 and mixed)
        local left,right=ns.plan(class,role,{target=100,prefer=true})
        assert(left and right);if ns.roles[role][2] then assert(left.hit==right.hit) end
        if ns.roles[role][2] then assert(ns.planStatus(left):find("목표 미달성")) end
        local pinned=select(2,ns.plan(class,role,{target=3,pin=mixed.row.gear[1]}))
        assert(pinned and pinned.row.gear[1]==mixed.row.gear[1])
    end
end
local old=ns.druidSets.cat
local leather,mixed=ns.plan(ns.classes[2],"cat",{target=100})
local preferred=ns.plan(ns.classes[2],"cat",{target=mixed.hit,prefer=true})
for _,row in ipairs(old) do
    local rating,other=ns.gearHitRating(row.gear),0
    for _,slot in ipairs(armor) do if ns.data.items[row.gear[slot]][3]~=2 then other=other+1 end end
    if rating/10>=mixed.hit then assert(other>=preferred.other) end
end
assert(ns.planStatus(nil,true)=="조건에 맞는 후보 없음")
local healLeft,healRight=ns.plan(ns.classes[2],"druidHeal",{})
BiSFitCharacter={profiles={
    druidHeal={pins={[1]={slot=3,id=healLeft.row.gear[3]},[2]={slot=2,id=healRight.row.gear[2]}}},
    cat={pins={[2]={slot=7,id=2147480000}}}, -- item removed from the catalog
}}
SlashCmdList.BISFITPLAN();assert(BiSFitPlanner:IsShown())
local function plannerClick(label)
    for _,b in ipairs(nodes) do
        if b.kind=="Button" and b.text==label then b.hooks.OnClick(b);return end
    end
    error("planner control missing: "..label)
end
local savedProfile=d.measurementProfile
d.measurementProfile=nil
plannerClick("조회")
assert(BiSFitPlanner.criteria:find("이전 측정 조건",1,true))
d.measurementProfile="self-buffs-v1"
plannerClick("조회")
assert(BiSFitPlanner.criteria:find("장비 + 자체 버프",1,true))
assert(BiSFitPlanner.criteria:find("51점 미검증",1,true))
d.measurementProfile="self-buffs-v2"
local savedRanks,savedBuilds=d.referenceRanks,d.rankBuilds
local defaultRank=ns.referenceRank("enhancement")
local strings={}
for rank=0,5 do strings[rank+1]="test-rank-"..rank end
d.referenceRanks={enhancement=defaultRank}
d.rankBuilds={enhancement=strings}
plannerClick("조회")
assert(BiSFitPlanner.criteria:find("51점 검증 빌드",1,true))
assert(BiSFitPlanner.criteria:find("측정 특성  test-rank-"..defaultRank,1,true))
d.referenceRanks,d.rankBuilds=savedRanks,savedBuilds
d.measurementProfile=savedProfile
plannerClick("드루이드");plannerClick("회복")
local migrated=BiSFitCharacter.profiles.druidHeal.pins
assert(migrated[1][3]==healLeft.row.gear[3] and migrated[2][2]==healRight.row.gear[2],
    "old per-column locks lost during migration")
plannerClick("야성 · 표범")
local retiredButton
for _,node in ipairs(nodes) do
    if rawget(node,"item")==2147480000 then retiredButton=node;break end
end
assert(retiredButton,"the retired item needs a removable placeholder")
retiredButton.hooks.OnEnter(retiredButton)
retiredButton.hooks.OnLeave(retiredButton)
retiredButton.hooks.OnClick(retiredButton,"RightButton")
assert(not BiSFitCharacter.profiles.cat.pins[2],"could not clear a retired item's saved lock")
plannerClick("야성 · 곰")
assert(BiSFitCharacter.profiles.bear.pins)
assert(BiSFitPlanner.target:IsShown() and not BiSFitPlanner.bonus:IsShown() and not BiSFitPlanner.mine:IsShown())
assert(BiSFitPlanner.notice:GetText():find("자연의 테두리 2점 고정",1,true))
plannerClick("주술사");plannerClick("드루이드")
assert(BiSFitCharacter.lastRole[2]=="bear")
SlashCmdList.BISFITPLAN();assert(not BiSFitPlanner:IsShown())
print("OK: seven planner profiles, hit goals, armor priorities, pins and class UI")
UnitClass=function() return "드루이드","DRUID" end
GetNumTalents=function() return 1 end
GetTalentInfo=function() return "Nature's Reach","icon",2,4,2,2 end
assert(ns.currentTalentRank(ns.classes[2])==2 and ns.currentTalentRank(ns.classes[1])==nil)
SlashCmdList.BISFITPLAN()
plannerClick("조화");plannerClick("내 특성 복귀")
assert(BiSFitPlanner.target.text=="13")
local boxes={}
for _,node in ipairs(nodes) do if node.kind=="EditBox" then boxes[#boxes+1]=node end end
boxes[2]:SetText("3");plannerClick("특성 수동 적용")
assert(BiSFitPlanner.notice.text=="입력 범위 0–2점")
boxes[1]:SetText("12");plannerClick("조회")
assert(BiSFitCharacter.profiles.balance.target==12)
boxes[1]:SetText("-1");plannerClick("조회")
assert(BiSFitCharacter.profiles.balance.target==12)
plannerClick("주술사");plannerClick("드루이드")
assert(boxes[1].text=="12")
print("OK: detected talent points, manual override, invalid input and saved targets")

assert(SLASH_BISFITPLAN1=="/bis" and SLASH_BISFITPLAN2=="/bisfit" and SLASH_BISFITPLAN3=="/sfit")
local gearButtons={}
for _,node in ipairs(nodes) do
    if node.kind=="Button" and rawget(node,"icon") and rawget(node,"source") then
        gearButtons[#gearButtons+1]=node
    end
end
assert(#gearButtons==34)
local gearButton,rightButton,shoulder=gearButtons[1],gearButtons[2],gearButtons[5]
local function visibleGear(side)
    local ids={}
    for i=side or 1,#gearButtons,side and 2 or 1 do
        ids[#ids+1]=gearButtons[i].item or "-"
    end
    return table.concat(ids,",")
end
local recommendedGear=visibleGear()
local recommendedLeft=visibleGear(1)
local recommendedRight=visibleGear(2)
gearButton.hooks.OnClick(gearButton,"RightButton")
assert(visibleGear()==recommendedGear,"locking a recommended item changed gear")
plannerClick("왼쪽 고정 해제")
assert(visibleGear()==recommendedGear,"clearing a recommended item lock changed gear")
gearButton.hooks.OnClick(gearButton,"LeftButton")
local choice
for _,node in ipairs(nodes) do
    if rawget(node,"id") and node.id~=gearButton.item then choice=node;break end
end
assert(choice);local selected=choice.id
local original=gearButton.item
choice.hooks.OnClick(choice)
assert(BiSFitPlanner.restore:IsShown())
assert(visibleGear(2)==recommendedRight and visibleGear(1)==recommendedLeft:gsub("^%d+",tostring(selected)),
    "selecting a head preview replaced other equipment")
plannerClick("미리보기 · 추천으로 복귀")
assert(gearButton.item==original and not BiSFitPlanner.restore:IsShown())
gearButton.hooks.OnClick(gearButton,"LeftButton");choice.hooks.OnClick(choice)
assert(gearButton.item==selected and not BiSFitCharacter.profiles.balance.pins[1])
local previewGear=visibleGear()
rightButton.hooks.OnClick(rightButton,"RightButton")
assert(visibleGear()==previewGear and BiSFitPlanner.restore:IsShown(),"locking the opposite column cleared the preview")
plannerClick("오른쪽 고정 해제")
assert(visibleGear()==previewGear and BiSFitPlanner.restore:IsShown(),"clearing the opposite column cleared the preview")
gearButton.hooks.OnClick(gearButton,"RightButton")
local balancePins=BiSFitCharacter.profiles.balance.pins
assert(balancePins[1][1]==selected and not balancePins[2])
assert(visibleGear()==previewGear,"locking the preview changed gear")
rightButton.hooks.OnClick(rightButton,"RightButton")
shoulder.hooks.OnClick(shoulder,"RightButton")
assert(balancePins[1][1]==selected and balancePins[1][3]==shoulder.item and balancePins[2][1]==rightButton.item,
    "second slot or opposite column displaced an existing lock")
assert(gearButton.title:GetText():find("◆",1,true) and shoulder.title:GetText():find("◆",1,true)
    and rightButton.title:GetText():find("◆",1,true),"each locked item needs its own marker")
assert(visibleGear()==previewGear,"adding a second lock changed gear")
SlashCmdList.BISFITPLAN();SlashCmdList.BISFITPLAN()
assert(visibleGear()==previewGear and balancePins[1][1]==selected and balancePins[1][3]==shoulder.item,
    "reopening the planner lost the locked loadout")
gearButton.hooks.OnClick(gearButton,"RightButton")
assert(not balancePins[1][1] and balancePins[1][3]==shoulder.item and balancePins[2][1]==rightButton.item)
assert(not gearButton.title:GetText():find("◆",1,true) and shoulder.title:GetText():find("◆",1,true))
assert(visibleGear()==previewGear,"unlocking the preview changed gear")
gearButton.hooks.OnClick(gearButton,"RightButton")
plannerClick("왼쪽 고정 해제")
assert(not balancePins[1] and balancePins[2][1]==rightButton.item,"clearing a column must only clear locks in that column")
assert(visibleGear()==previewGear,"clearing both slots in one column changed gear")
plannerClick("오른쪽 고정 해제")
assert(not balancePins[2])
gearButton.hooks.OnClick(gearButton,"LeftButton")
plannerClick("커스텀 · 전체 EP 순위")
plannerClick("추천 세트로 초기화")
assert(visibleGear()==recommendedGear,"explicit reset did not restore recommendations")
local before,opposite=gearButton.item,rightButton.item
local chest=gearButtons[9]
local function chooseCustomHead(id)
    gearButton.hooks.OnClick(gearButton,"LeftButton")
    plannerClick("커스텀 · 전체 EP 순위")
    for _,entry in ipairs(nodes) do
        if rawget(entry,"id")==id and entry:IsShown() then
            entry.hooks.OnClick(entry)
            assert(gearButton.item==id)
            return
        end
    end
    error("replacement head missing from picker")
end
gearButton.hooks.OnClick(gearButton,"LeftButton")
plannerClick("커스텀 · 전체 EP 순위")
local picked
for _,entry in ipairs(nodes) do
    if rawget(entry,"id") and entry:IsShown() and entry.id~=before then
        assert(entry:GetText():find("교체 후 적중",1,true) and entry:GetText():find("ΔDPS",1,true)
            and entry:GetText():find("ΔEP",1,true))
        picked=entry.id
        entry.hooks.OnClick(entry)
        break
    end
end
assert(picked and gearButton.item==picked and rightButton.item==opposite)
local customGear=visibleGear()
shoulder.hooks.OnClick(shoulder,"RightButton")
assert(visibleGear()==customGear,"locking a different slot discarded custom gear")
plannerClick("야성 · 곰");plannerClick("조화")
assert(visibleGear()==customGear,"switching specialization discarded the locked custom gear")
plannerClick("왼쪽 고정 해제")
assert(visibleGear()==customGear,"clearing a lock discarded custom gear")
-- Make the missing-pair case deterministic even when the refreshed dataset
-- measures every head visible on the first picker page with this chest.
local chestId=chest.item
local allBalance=ns.druidSets.balance
ns.druidSets.balance={}
for _,row in ipairs(allBalance) do
    if row.gear[1]~=picked or row.gear[5]~=chestId then
        table.insert(ns.druidSets.balance,row)
    end
end
assert(not ns.plan(ns.classes[2],"balance",{rank=2,target=12,pins={[1]=picked,[5]=chestId}}))
gearButton.hooks.OnClick(gearButton,"RightButton")
chest.hooks.OnClick(chest,"RightButton")
plannerClick("고정 장비로 계산")
assert(BiSFitPlanner.status[1]:GetText():find("없",1,true),"no measured set should match these locks")
assert(gearButton.item==picked and chest.item==chestId and balancePins[1][1]==picked and balancePins[1][5]==chestId,
    "an unsuccessful calculation must leave both locked items available to unlock")
ns.druidSets.balance=allBalance
gearButton.hooks.OnClick(gearButton,"RightButton")
assert(not balancePins[1][1] and balancePins[1][5]==chestId)
plannerClick("고정 장비로 계산")
assert(visibleGear(1)==recommendedLeft,"remaining chest lock should allow the original best set")
plannerClick("왼쪽 고정 해제")
-- Start from a custom head, then optimize two other slots while keeping the opposite preview.
chooseCustomHead(picked)
shoulder.hooks.OnClick(shoulder,"RightButton")
chest.hooks.OnClick(chest,"RightButton")
rightButton.hooks.OnClick(rightButton,"LeftButton")
for _,entry in ipairs(nodes) do
    if rawget(entry,"id") and entry:IsShown() and entry.id~=rightButton.item then entry.hooks.OnClick(entry);break end
end
local oppositePreview=visibleGear(2)
assert(BiSFitPlanner.restore:IsShown() and rightButton.item~=opposite)
plannerClick("고정 장비로 계산")
assert(visibleGear(1)==recommendedLeft and balancePins[1][3]==shoulder.item and balancePins[1][5]==chestId,
    "explicit calculation must display the best measured set matching both locks")
assert(visibleGear(2)==oppositePreview and BiSFitPlanner.restore:IsShown(),"calculation changed an unpinned preview")
plannerClick("미리보기 · 추천으로 복귀")
plannerClick("왼쪽 고정 해제")
chooseCustomHead(picked)
plannerClick("추천 세트로 초기화")
assert(gearButton.item==before and rightButton.item==opposite)
print("OK: stable gear in both columns across locks, previews, custom edits and reset")
-- 18 hit rating goes from 7.0 to 8.8% equipment hit; only 8 rating contributes
-- to the chosen 7.8% goal. A spell hit goal can value all 18 rating on the same kit.
ns.itemEP.example={[1]=140,[2]=36,[3]=10,[4]=14}
local oldHit,oldWeight=ns.itemHit,ns.hitWeight.example
ns.itemHit={[1]=70,[2]=18}
ns.hitWeight.example=2
local current={1,0}
local equipped={1,2}
assert(ns.gearEP("example",equipped,7.8)-ns.gearEP("example",current,7.8)==16)
assert(ns.gearEP("example",equipped,17)-ns.gearEP("example",current,17)==36)
assert(ns.gearEP("example",current,7.8)-ns.gearEP("example",equipped,7.8)==-16)
ns.itemEP.example=nil
ns.itemHit,ns.hitWeight.example=oldHit,oldWeight
local h,m=ns.healingBudget(100,2,50,100,0)
assert(h==200/180 and m==0)
local more,ending=ns.healingBudget(100,2,50,100,5)
assert(more>h and ending>=0 and ending<=100)
for _,role in ipairs({"balance","cat","bear","druidHeal"}) do
    for _,row in ipairs(ns.planRows(role)) do
        local b=assert(row.bench)
        if role=="bear" then assert(b.tmi>0 and b.dtps>0)
        elseif role=="druidHeal" then assert(b.mana>0 and b.heal>0)
        else assert(b.dps>0 and b.se>=0) end
    end
end
local _,tank=ns.plan(ns.classes[2],"bear",{})
for _,row in ipairs(ns.planRows("bear")) do assert(tank.score<=row.bench.tmi) end
for _,role in ipairs({"restoration","druidHeal"}) do
    local class=role=="restoration" and ns.classes[1] or ns.classes[2]
    local _,r=ns.plan(class,role,{})
    assert(r.healing and r.score==r.healing.hps and r.healing.ending>=0)
end
print("OK: measured druid DPS, tank survival ordering and mana-limited healing")

for _,strict in ipairs({false,true}) do
    local caps=ns.maxGearHit("elemental",{target=12},strict)
    local left,right=ns.plan(ns.classes[1],"elemental",{target=100})
    assert(caps==(strict and left or right).hit,"unrestricted maximum-hit witness missing")
end

-- Guard against publishing a shortlist that misses the attainable Elemental raid target.
local elemental=ns.classes[1]
local pure,mixed=ns.plan(elemental,"elemental",{target=12})
assert(pure and mixed and pure.short==0 and mixed.short==0)
assert(mixed.score>=pure.score)
local pinned={target=8,pin=12927,pinSlot=3}
assert(ns.maxGearHit("enhancement",pinned,true)==nil)
local _,leather=ns.plan(elemental,"enhancement",pinned)
assert(leather and leather.hit<=ns.maxGearHit("enhancement",pinned,false))
local baseline=ns.plan(elemental,"enhancement",{target=8})
local step=ns.oneArmorUpgrade(elemental,"enhancement",{target=8},baseline)
if step then assert(step.score>baseline.score) end
assert(type(ns.confirmedDPS)=="table","missing confirmation data")
for _,value in pairs(ns.confirmedDPS) do assert(value[1]>0 and value[2]>0) end
print("OK: feasible hit targets, pinned material limits and independent DPS confirmations")

-- Client API doubles exercise Korean talent detection, including zero vs lookup failure.
UnitClass=function() return "주술사","SHAMAN" end
C_Spell={GetSpellName=function(id) if id==16179 then return "해일의 집중" end end}
local talentPoints=5
GetTalentInfo=function() return "해일의 집중","icon",1,3,talentPoints,5 end
plannerClick("주술사");plannerClick("고양");plannerClick("내 특성 복귀")
assert(BiSFitPlanner.target.text=="3")
assert(BiSFitPlanner.notice.text:find("내 특성 자동 5점"))
talentPoints=0;plannerClick("내 특성 복귀")
assert(BiSFitPlanner.target.text=="8" and BiSFitPlanner.notice.text:find("자동 0점"))
talentPoints=nil;plannerClick("내 특성 복귀")
assert(BiSFitPlanner.notice.text:find("확인 불가"))

-- Two otherwise-identical rows reverse order between the measured talent profiles.
local oldRows=ns.data.sets.enhancement
local a,b={},{}
for k,v in pairs(oldRows[1]) do a[k]=v;b[k]=v end
a.ranks={{30,1},{30,1},{30,1},{30,1},{30,1},{50,1}}
b.ranks={{40,1},{40,1},{40,1},{40,1},{40,1},{45,1}}
ns.data.sets.enhancement={a,b}
local _,low=ns.plan(ns.classes[1],"enhancement",{target=0,rank=0})
local _,high=ns.plan(ns.classes[1],"enhancement",{target=0,rank=5})
assert(low.row==b and low.score==40 and high.row==a and high.score==50)
ns.data.sets.enhancement=oldRows
print("OK: localized 0/5 talent detection, missing rank and rank-specific winners")

-- Current DPS fields take precedence over old search scores; legacy rows keep
-- their original layout. Druid EP must never be read as measured DPS.
a.ranks,b.ranks=nil,nil
a.dps,a.perf=41,3
b.dps,b.perf=40,9
ns.data.sets.enhancement={a,b}
local _,winner=ns.plan(ns.classes[1],"enhancement",{target=0})
assert(winner.row==a and winner.score==41)
assert(ns.difference(a,b)==1)
ns.data.sets.enhancement=oldRows
local catRows=ns.druidSets.cat
local catRow={gear=catRows[1].gear,ep=600,bench={dps=42,se=1}}
ns.druidSets.cat={catRow}
local _,feral=ns.plan(ns.classes[2],"cat",{target=0})
assert(feral.score==42)
ns.druidSets.cat=catRows

for _,role in ipairs({"enhancement","elemental","balance","cat"}) do
    local class=(role=="enhancement" or role=="elemental") and ns.classes[1] or ns.classes[2]
    for rank=0,class.talent.max do
        local target=ns.roles[role][2]-rank*class.talent.step
        local a,b=ns.plan(class,role,{rank=rank,target=target})
        assert(a and b and a.other==0 and b.short<=a.short,"missing rank-specific material comparison")
        assert(b.short<a.short or b.score>=a.score,"mixed pool lost the strict winner")
    end
end
local _,pinnedMixed=ns.plan(ns.classes[1],"enhancement",{rank=5,target=3,pin=12927,pinSlot=3})
assert(pinnedMixed and pinnedMixed.row.gear[3]==12927 and pinnedMixed.short==0)
print("OK: measured gear comparisons at every DPS rank and pinned shaman shoulder")

local shaman=ns.classes[1]
local base=ns.plan(shaman,"enhancement",{target=3,rank=5})
local gear=base.row.gear
local candidates=ns.customOptions(shaman,"enhancement",{rank=5},false,gear,3)
assert(#candidates>=10)
for i=2,#candidates do assert(ns.itemEP.enhancement[candidates[i-1]]>=ns.itemEP.enhancement[candidates[i]]) end
assert(ns.customScore("enhancement",gear,5)==base.score)
for _,id in ipairs(ns.customOptions(shaman,"enhancement",{},true,gear,3)) do assert(ns.data.items[id][3]==3) end
print("OK: custom enhancement shoulder options",#candidates)

for _,noRep in ipairs({true,false}) do
    for _,noTier in ipairs({true,false}) do
        local found={}
        for _,r in ipairs(ns.planRows("enhancement")) do
            if r.ranks and r.ranks[6] and not (noRep and r.rep) and not (noTier and r.tier) then
                local hit=ns.gearHitRating(r.gear)
                if hit>=30 and hit<40 then found[r.mail]=true end
            end
        end
        assert(found[true] and found[false],"missing measured 3% enhancement candidates")
    end
end
