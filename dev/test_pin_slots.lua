-- Run at the addon root: lua5.1 dev/test_pin_slots.lua
local ns = {}
for _, name in ipairs({"Data", "Compare", "Classes/Shaman", "Classes/Druid", "PlannerData", "HitCaps", "Pools", "Planner"}) do
    assert(loadfile(name .. ".lua"))("BiSFit", ns)
end

-- A ring belongs to a specific finger. Count the measured rows that actually
-- have both rings in the requested positions, independently of the planner.
for _, class in ipairs(ns.classes) do
    for _, role in ipairs(class.roles) do
        local strict = assert(ns.plan(class, role, {target=0}))
        local gear = strict.row.gear
        local pins = {[11]=gear[11], [12]=gear[12]}
        local count = 0
        for _, row in ipairs(ns.planRows(role)) do
            if row.gear[11] == pins[11] and row.gear[12] == pins[12] then
                count = count + 1
            end
        end
        local picker = {slot=11, side=2, ids={}}
        local left, right, _, mixedCount = ns.plan(class, role, {target=0, pins=pins}, picker)
        assert(mixedCount == count, role .. ": ring locks must intersect")
        for _, result in ipairs({assert(left), assert(right)}) do
            assert(result.row.gear[11] == pins[11] and result.row.gear[12] == pins[12])
        end
        assert(picker.ids[pins[11]])
        for id in pairs(picker.ids) do assert(id == pins[11]) end
    end
end

local shaman = ns.classes[1]
local role = "enhancement"
local gear
for _, row in ipairs(ns.planRows(role)) do
    if row.gear[16] > 0 then gear = row.gear; break end
end
assert(gear, "expected a measured set with an off hand")
local allPins = {}
for slot, id in ipairs(gear) do allPins[slot] = id end
local cap = ns.maxGearHit(role, {pins=allPins}, false)
assert(cap == nil or cap == ns.gearHitRating(gear)/10, "all 17 locks leave only one possible hit value")
local shoulder = {pinSlot=3, pin=gear[3]}
assert(ns.maxGearHit(role, {pins={[3]=gear[3]}}, false) == ns.maxGearHit(role, shoulder, false))

local function hasTwoHander(options)
    for _, id in ipairs(options) do
        if ns.customItems.SHAMAN[id][3] == 4 then return true end
    end
    return false
end
local pins = {[1]=gear[1], [16]=gear[16]}
assert(hasTwoHander(ns.customOptions(shaman, role, {}, false, gear, 15)))
assert(not hasTwoHander(ns.customOptions(shaman, role, {pins=pins}, false, gear, 15)),
    "a two-handed main hand would remove the locked off hand")
local heads = ns.customOptions(shaman, role, {pins=pins}, false, gear, 1)
assert(#heads == 1 and heads[1] == gear[1])

-- Each of these two shoulder/ring combinations exists by itself. No measured
-- row combines the changed shoulder with the changed ring.
local base = assert(ns.plan(shaman, role, {target=0}))
local otherShoulder, otherRing
for _, row in ipairs(ns.planRows(role)) do
    if ns.data.items[row.gear[3]][3] ~= shaman.armor then otherShoulder = row.gear[3] end
    if row.gear[11] ~= base.row.gear[11] then otherRing = row.gear[11] end
    if otherShoulder and otherRing then break end
end
assert(otherShoulder and otherRing)
local function swapped(slot, id, score)
    local items = {unpack(base.row.gear)}
    items[slot] = id
    return {gear=items, dps=score}
end
local shoulderRow = swapped(3, otherShoulder, base.score+1)
local ringRow = swapped(11, otherRing, base.score+2)
ns.data.sets[role] = {base.row, shoulderRow, ringRow}
local incompatible = {pins={[3]=otherShoulder, [11]=otherRing}}
local picker = {slot=1, side=2, ids={}}
local left, right, leftCount, rightCount = ns.plan(shaman, role, incompatible, picker)
assert(not left and not right and leftCount == 0 and rightCount == 0 and not next(picker.ids))
local upgrade, slot = ns.oneArmorUpgrade(shaman, role, {target=0, pins={[1]=base.row.gear[1], [11]=base.row.gear[11]}}, base)
assert(upgrade and slot == 3)
pins = {[1]=base.row.gear[1], [3]=base.row.gear[3]}
assert(not ns.oneArmorUpgrade(shaman, role, {target=0, pins=pins}, base), "locked armor cannot be an upgrade suggestion")

print("OK: joint locks across seven roles, both ring slots, hand conflicts, hit caps and armor upgrades")
