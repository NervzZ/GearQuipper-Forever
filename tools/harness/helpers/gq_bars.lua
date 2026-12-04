-- gq_bars.lua: spells, macros, mounts and two bar layouts for the action-bar scenarios (mock/actionbars.lua).
-- Usage: local B = H.include("helpers/gq_bars.lua"); B.setupWorld(); B.setBars(B.LAYOUT_A);
local H = ...;
local B = {};

B.FIREBALL1, B.FIREBALL2, B.FIREBALL3 = 10001, 10002, 10003;
B.FROSTBOLT, B.ARCANE, B.BLINK = 10101, 10201, 10301;
B.HORSE, B.WOLF = 41, 42;
B.PORTALS = 7;
B.PET = "BattlePet-0-000000000001";
B.BURST_BODY = "/cast Fireball";
B.RING = H.items.twinRing.id;

function B.setupWorld()
    H.learnSpell(B.FIREBALL1, "Fireball", 1);
    H.learnSpell(B.FIREBALL2, "Fireball", 2);
    H.learnSpell(B.FROSTBOLT, "Frostbolt", 1);
    H.learnSpell(B.ARCANE, "Arcane Missiles", 1);
    H.learnSpell(B.BLINK, "Blink", 1);
    H.macros[1] = {name = "Burst", body = B.BURST_BODY, spell = B.FIREBALL2};
    H.macros[121] = {name = "Food", body = "/use Bread"};
    H.mounts = {{id = B.HORSE, name = "Brown Horse", spell = 4581}, {id = B.WOLF, name = "Timber Wolf", spell = 4582}};
    H.pets[B.PET] = "Mechanical Squirrel";
    H.equipmentSets["PvP"] = 0;
    H.flyouts[B.PORTALS] = "Portals";
end

local function spell(id)
    return {type = "spell", id = id};
end

-- Tank's bars
B.LAYOUT_A = {
    [1] = spell(B.FIREBALL2), [2] = spell(B.FROSTBOLT), [3] = {type = "macro", id = 1},
    [13] = {type = "summonmount", id = B.HORSE}, [25] = {type = "flyout", id = B.PORTALS},
    [80] = spell(B.BLINK), [145] = {type = "item", id = nil}, [180] = {type = "summonpet", id = B.PET}
};
-- DPS's bars
B.LAYOUT_B = {
    [1] = spell(B.FROSTBOLT), [3] = {type = "macro", id = 121}, [4] = spell(B.ARCANE),
    [13] = {type = "summonmount", id = B.WOLF}, [37] = {type = "equipmentset", id = "PvP"}, [180] = spell(B.BLINK)
};

local function resolve(layout)
    local out = {};
    for slot, action in pairs(layout) do
        out[slot] = {type = action.type, id = action.id, subType = action.subType};
        if action.type == "item" and action.id == nil then
            out[slot].id = B.RING;
        end
    end
    return out;
end

function B.setBars(layout, group)
    H.actionBars[group or H.barGroup] = resolve(layout);
end

local function describe(action)
    return action and (action.type .. ":" .. tostring(action.id)) or "empty";
end

-- the shown bars hold exactly the layout (overrides: changes on top of it, false = empty)
function B.assertBars(layout, msg, overrides, group)
    local want = resolve(layout);
    for slot, action in pairs(overrides or {}) do
        want[slot] = action or nil;
    end
    for slot = 1, H.MAX_ACTION_SLOT do
        local have = H.barSlot(slot, group);
        if describe(have) ~= describe(want[slot]) then
            error(string.format("%sslot %d: expected %s, got %s", msg and (msg .. ": ") or "", slot,
                describe(want[slot]), describe(have)), 2);
        end
    end
end

function B.spell(id)
    return spell(id);
end

return B;
