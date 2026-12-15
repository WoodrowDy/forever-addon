-- A small measured fixture exercises both pools even on a source-only build.
local ns={}
local function loadAddon(name) assert(loadfile(name..".lua"))("BiSFit",ns) end
loadAddon("Compare")
loadAddon("Classes/Shaman")
loadAddon("Classes/Druid")
ns.data={pool="preraid"}
loadAddon("Pools")
assert(not ns.raid)

local class,role=ns.classes[1],"enhancement"
local base={gear={1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,0,17},dps=100,se=0.1}
local raidRows={base}
ns.data={items={},sets={enhancement=raidRows},iterations=1600,builds={},referenceRanks={enhancement=5},
         date="test",pool="raid"}
ns.itemEP={enhancement={}}
ns.itemHit={[2]=20}
ns.hitWeight={enhancement=2}
ns.gearStats={}
ns.druidSets={}
ns.customItems={SHAMAN={}}
ns.preRaidItems={SHAMAN={},DRUID={}}
ns.hitCaps={["enhancement/1/0/0"]={max=30}}
ns.preRaidCaps={["enhancement/1/0/0"]={max=20}}
local function item(id,kind,armor)
    ns.data.items[id]={tostring(id),"test",armor,4}
    ns.customItems.SHAMAN[id]={kind,armor,kind==13 and 4 or 0,1,0,1,0,0}
    ns.itemEP.enhancement[id]=100
end
for slot,kind in ipairs({1,2,3,4,5,6,7,8,9,10,11,11,12,12,13,0,14}) do
    if kind~=0 then
        item(slot,kind,3)
        ns.preRaidItems.SHAMAN[slot]=ns.customItems.SHAMAN[slot]
    end
end
item(101,1,3)
item(103,3,3)
item(104,3,2)
ns.hitSet={[101]=2111,[103]=2111,[105]=2111,[201]=2114,[203]=2114,
           [301]=121,[302]=121,[303]=121,[304]=121,[305]=121,[401]=122,[403]=122}
ns.hitBonuses={[121]={5,20},[122]={2,5},[2111]={2,10},[2114]={2,10}}
for _,shoulder in ipairs({103,104}) do
    local gear={unpack(base.gear)}
    gear[1],gear[3]=101,shoulder
    raidRows[#raidRows+1]={gear=gear,dps=shoulder+10,se=0.1}
end
loadAddon("Pools")
loadAddon("Planner")
assert(#ns.planRows(role)==1 and not ns.data.items[101])
local winner=ns.raid.data.sets.enhancement[2]
local invalid={unpack(base.gear)}
invalid[14]=invalid[13]
assert(not ns.customResult(class,role,{},invalid), "duplicate unique trinket in an old save")
assert(not ns.customScore(role,winner.gear,5))
assert(ns.selectPool("raid")=="raid")
assert(ns.gearHitRating({101,201})==0 and ns.gearHitRating({201,203})==10)
assert(ns.gearHitRating({101,103,105})==10)
assert(ns.gearHitRating({301,302,303,304})==0)
assert(ns.gearHitRating({301,302,303,304,305,401,403})==25)
assert(ns.gearEP(role,winner.gear,2.5)-ns.gearEP(role,base.gear,2.5)==10)
assert(ns.gearEP(role,winner.gear,2)==ns.gearEP(role,base.gear,2))
assert(ns.swapDelta(role,winner,3,104,5,class)==1)
local strict=ns.plan(class,role,{target=3})
assert(strict.row==winner and strict.hit==3)
assert(not ns.oneArmorUpgrade(class,role,{target=3},strict),"shoulder swap loses two-piece hit")
assert(ns.selectPool("preraid")=="preraid")
assert(not ns.swapDelta(role,winner,3,104,5,class))
assert(not ns.customResult(class,role,{},winner.gear))

-- Minimal frame doubles. Record the two columns of actual item buttons.
local nodes={}
local methods={}
function methods:SetScript(event,fn) self[event]=fn end
function methods:SetText(s) self.text=s end
function methods:Show() self.visible=true end
function methods:Hide() self.visible=false end
function methods:IsShown() return self.visible end
function methods:GetWidth() return 1200 end
function methods:GetHeight() return 900 end
function methods:GetFrameLevel() return 1 end
local function noop() end
function CreateFrame(kind,name)
    local node=setmetatable({kind=kind},{__index=function(_,k) return methods[k] or (k:match("^%u") and noop) end})
    nodes[#nodes+1]=node
    if name then _G[name]=node end
    return node
end
function methods:CreateTexture() return CreateFrame("Texture") end
function methods:CreateFontString() return CreateFrame("FontString") end
UIParent=CreateFrame("Frame")
SlashCmdList,UISpecialFrames={},{}
C_Item={GetItemIconByID=function(id) return id end}
loadAddon("PlannerWindow")
local saved={rank=5,target=3,pins={[1]={slot=1,id=1}}}
BiSFitCharacter={profiles={enhancement=saved}}
SlashCmdList.BISFITPLAN()
local frame=BiSFitPlanner
local gear={}
for _,node in ipairs(nodes) do
    if node.kind=="Button" and node.icon then gear[#gear+1]=node end
end
local head,shoulder=gear[1],gear[5]
assert(saved.pins[1][1]==1 and head.item==1 and ns.pool=="preraid")
frame.raid:OnClick()
assert(head.item==101 and shoulder.item==103 and frame.statRows[7][1].text=="30")
assert(ns.maxGearHit(role,{},true)==3 and BiSFitCharacter.pool=="raid")
head:OnClick("RightButton")
shoulder:OnClick("RightButton")
frame.calculate:OnClick()
assert(saved.raid.pins[1][1]==101 and saved.raid.pins[1][3]==103)
assert(saved.pins[1][1]==1 and not saved.pins[1][3])
local rightHead,rightShoulder=gear[2],gear[6]
rightHead:OnClick("LeftButton")
for _,node in ipairs(nodes) do
    if node.text=="커스텀 · 전체 EP 순위" then node:OnClick();break end
end
for _,node in ipairs(nodes) do
    if node.id==1 then node:OnClick();break end
end
assert(saved.raid.custom and not saved.custom and rightHead.item==1 and rightShoulder.item==103)
frame.preraid:OnClick()
assert(head.item==1 and shoulder.item==3 and ns.maxGearHit(role,{},true)==2)
assert(head.lockIcon:IsShown() and not shoulder.lockIcon:IsShown())
assert(rightShoulder.item==3 and frame.statRows[7][1].text=="20" and not ns.customItems.SHAMAN[101])
frame.raid:OnClick()
assert(head.item==101 and shoulder.item==103 and frame.target.text=="3")
assert(rightHead.item==1 and rightShoulder.item==103)
assert(head.lockIcon:IsShown() and shoulder.lockIcon:IsShown())
SlashCmdList.BISFITPLAN()
ns.selectPool("preraid")
SlashCmdList.BISFITPLAN()
assert(ns.pool=="raid" and head.item==101 and rightShoulder.item==103)
print("OK: raid pool switch, saved locks, equipment hit, set bonus EP and swap measurements")
