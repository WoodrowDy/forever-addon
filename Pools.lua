local _,ns=...
-- Older measured bundles have just the pre-raid catalog.
if ns.data.pool ~= "raid" then return end

-- Full and pre-raid views share the measured rows. Only the indexes differ.
local function preRaidRows(sets, items)
    local result={}
    for role,rows in pairs(sets) do
        local selected={}
        for _,row in ipairs(rows) do
            local eligible=true
            for _,id in ipairs(row.gear) do
                if id~=0 and not items[id] then
                    eligible=false
                    break
                end
            end
            if eligible then selected[#selected+1]=row end
        end
        result[role]=selected
    end
    return result
end

ns.raid={data=ns.data, druidSets=ns.druidSets, customItems=ns.customItems, hitCaps=ns.hitCaps}
local data={}
for key,value in pairs(ns.data) do data[key]=value end
data.pool="preraid"
data.items={}
data.catalogSize=0
for token,catalog in pairs(ns.preRaidItems) do
    for id in pairs(catalog) do
        data.items[id]=ns.data.items[id]
        if token=="SHAMAN" then data.catalogSize=data.catalogSize+1 end
    end
end
data.sets=preRaidRows(ns.data.sets, ns.preRaidItems.SHAMAN)
ns.data=data
ns.druidSets=preRaidRows(ns.druidSets, ns.preRaidItems.DRUID)
ns.customItems=ns.preRaidItems
ns.hitCaps=ns.preRaidCaps
