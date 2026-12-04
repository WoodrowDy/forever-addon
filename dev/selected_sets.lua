-- Use the same 1-based row numbers as the bundled role dataset.
local ns = {}
assert(loadfile("Data.lua"))("BiSFit", ns)
assert(loadfile("PlannerData.lua"))("BiSFit", ns)
local role, first, count = arg[1], tonumber(arg[2]), tonumber(arg[3])
local rows = assert(ns.data.sets[role] or ns.druidSets[role], "Unknown specialization")
assert(first >= 1 and first + count - 1 <= #rows, "Selection exceeds " .. #rows .. " bundled sets")
for index = first, first + count - 1 do
    print(table.concat(rows[index].gear, ","))
end
