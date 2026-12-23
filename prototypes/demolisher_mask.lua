-- Demolishers never break the cave's rock. Digging is the player's work:
-- a demolisher crushing the rock face would tunnel for them, open
-- unsupported ceilings and pour out rubble. Its crush is an area impact
-- on "not-same" force, which the neutral rock is part of, so the rock face
-- gets its own trigger target type and every trigger a demolisher carries
-- (head, segments, and the fissures, ash clouds and trails they create)
-- targets every other type. Prototypes only: no script cost.
-- Player weapons set no mask, so grenades and explosives still break rock.
local ROCK_FACE = "diggy-rock-face"
local COVER_PREFIXES = { "diggy-rock", "diggy-rubble", "diggy-tree" }
local UNIT_TYPES = { "segmented-unit", "segment" }

data:extend({ { type = "trigger-target-type", name = ROCK_FACE } })

local function is_cover(name)
    for _, prefix in pairs(COVER_PREFIXES) do
        if name:sub(1, #prefix) == prefix then return true end
    end
    return false
end

for _, t in pairs({ "simple-entity", "tree" }) do
    for name, p in pairs(data.raw[t] or {}) do
        if is_cover(name) then p.trigger_target_mask = { ROCK_FACE } end
    end
end

local OTHERS = { "common" }
for name in pairs(data.raw["trigger-target-type"]) do
    if name ~= ROCK_FACE then OTHERS[#OTHERS + 1] = name end
end

-- A demolisher's own effect entities carry its name (small-demolisher-fissure).
local owners = {}
for name in pairs(data.raw["segmented-unit"] or {}) do owners[#owners + 1] = name end
local function owned(name)
    for _, owner in pairs(owners) do
        if name:sub(1, #owner) == owner then return true end
    end
    return false
end

local function find(name)
    for _, list in pairs(data.raw) do
        if list[name] then return list[name] end
    end
end

local function is_trigger(t)
    return t.action_delivery ~= nil or t.type == "area" or t.type == "line" or t.type == "cluster"
end

local function walk(node, seen)
    if type(node) ~= "table" or seen[node] then return end
    seen[node] = true
    if is_trigger(node) and node.trigger_target_mask == nil then node.trigger_target_mask = OTHERS end
    for _, v in pairs(node) do
        if type(v) == "string" then
            if owned(v) then walk(find(v), seen) end
        else
            walk(v, seen)
        end
    end
end

local seen = {}
for _, t in pairs(UNIT_TYPES) do
    for _, p in pairs(data.raw[t] or {}) do walk(p, seen) end
end
