-- Run after assembling the complete, rank-verified refresh artifact.
local ns={}
for file in io.lines("BiSFit.toc") do
    if file=="PlannerWindow.lua" then break end
    if file:match("%.lua$") then assert(loadfile(file))("BiSFit",ns) end
end
assert(ns.raid and ns.pool=="preraid", "missing raid measurements")
local function inCatalog(gear, catalog)
    for slot,id in ipairs(gear) do
        if not (slot==16 and id==0) and not catalog[id] then return false end
    end
    return true
end
for _,class in ipairs(ns.classes) do
    local pre=ns.customItems[class.token]
    local all=ns.raid.customItems[class.token]
    for id in pairs(pre) do assert(all[id], "raid pool lost a pre-raid item") end
    for _,role in ipairs(class.roles) do
        ns.selectPool("preraid")
        local base=ns.planRows(role)
        assert(#base>0)
        ns.selectPool("raid")
        local rows=ns.planRows(role)
        local index=0
        local seen={}
        for _,row in ipairs(rows) do
            local key=table.concat(row.gear,",")
            assert(not seen[key],role.." duplicate gear")
            seen[key]=true
            assert(inCatalog(row.gear,all),role.." invalid item")
            if inCatalog(row.gear,pre) then
                index=index+1
                assert(base[index]==row,role.." missing pre-raid combination")
            end
            if ns.referenceRank(role)~=nil then
                local scores=(row.bench or row).ranks
                assert(#scores==class.talent.max+1)
                for _,result in ipairs(scores) do
                    assert(result[1]>0 and result[2]>=0,role.." missing rank score")
                end
            end
        end
        assert(index==#base and index<#rows,role.." scope mismatch")
        for _,pool in ipairs({"preraid","raid"}) do
            ns.selectPool(pool)
            local pure,mixed=ns.plan(class,role,{target=100})
            assert(pure and mixed and pure.other==0,role.." incomplete material comparison")
            if ns.referenceRank(role)~=nil then
                assert(ns.maxGearHit(role,{},true)==pure.hit,role.." missing strict maximum")
                assert(ns.maxGearHit(role,{},false)==mixed.hit,role.." missing mixed maximum")
            end
        end
        print(role,"preraid",#base,"raid",#rows)
        ns.selectPool("preraid")
    end
end
print("OK: shared rows, both equipment pools, rank coverage and hit ceilings")
