-- professions.lua: the character's professions, the profession window's events (Blizzard_Professions on Forever) and the
-- spell cursor that waits for an item (Disenchant, enchants).
--   H.learnProfession("cooking")      "cooking", "enchanting", "herbalism" (has no window)
--   H.openProfession("cooking")       opens the window, or changes the profession of the open one (its side tabs)
--     opts.linked = true              someone else's linked profession
--     opts.lag = seconds              the client knows the profession only that much later (TRADE_SKILL_LIST_UPDATE)
--     opts.closeFirst = true          changing the profession closes the old one first (TRADE_SKILL_CLOSE)
--   H.closeProfession()
--   H.spellTargeting = "Disenchant"   the cursor waits for an item: picking one up casts the spell on it instead
--                                     (H.spellTargets lists the hit items; inventory.lua)
local H = ...;

H.professionDefs = {
    cooking = {name = "Cooking", skillLine = 185, spell = 2550, window = true},
    enchanting = {name = "Enchanting", skillLine = 333, spell = 7411, window = true},
    herbalism = {name = "Herbalism", skillLine = 182, spell = 2366, window = false},
};
H.professions = {}; -- learned, in GetProfessions order

for _, def in pairs(H.professionDefs) do
    H.spells[def.spell] = def.name;
end

function H.learnProfession(key)
    local def = H.professionDefs[key] or error("harness: unknown profession " .. tostring(key), 2);
    H.professions[#H.professions + 1] = def;
    H.learnSpell(def.spell);
end

-- primary professions may be missing: the list has holes like the client's
function GetProfessions()
    return nil, H.professions[1] and 1, H.professions[2] and 2, H.professions[3] and 3, nil;
end

function GetProfessionInfo(index)
    local def = H.professions[index];
    if not def then
        error("Usage: GetProfessionInfo(index)", 2);
    end
    local spellOffset;
    for i = 1, 200 do
        local item = C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Player);
        if item and item.spellID == def.spell then
            spellOffset = i - 1;
        end
    end
    return def.name, 136000, 75, 300, 1, spellOffset, def.skillLine, 0, nil, nil, def.name;
end

local open, linked; -- the profession the client reports

local function info()
    return {professionID = open and open.skillLine or 0, professionName = open and open.name or "", sourceCounter = 1,
        skillLevel = 75, maxSkillLevel = 300, skillModifier = 0, isPrimaryProfession = false};
end

C_TradeSkillUI = {
    GetBaseProfessionInfo = info,
    GetChildProfessionInfo = info,
    IsTradeSkillLinked = function()
        return linked == true, linked and "Otherchar" or nil;
    end,
    IsTradeSkillGuild = function()
        return false;
    end,
    IsTradeSkillGuildMember = function()
        return false;
    end,
    CanTradeSkillShowCraftingUI = function(spellId)
        for _, def in pairs(H.professionDefs) do
            if def.spell == spellId then
                return def.window;
            end
        end
        return false;
    end,
};

H.professionWindow = nil; -- the shown profession's key

function H.openProfession(key, opts)
    opts = opts or {};
    local def = H.professionDefs[key];
    if H.professionWindow and opts.closeFirst then
        open, linked = nil, nil;
        H.fire("TRADE_SKILL_CLOSE");
    end
    H.professionWindow = key;
    local function known()
        if H.professionWindow == key then
            open, linked = def, opts.linked;
            H.fire("TRADE_SKILL_DATA_SOURCE_CHANGED");
            H.fire("TRADE_SKILL_LIST_UPDATE");
        end
    end
    if opts.lag then
        H.fire("TRADE_SKILL_SHOW");
        C_Timer.After(opts.lag, known);
    else
        open, linked = def, opts.linked;
        H.fire("TRADE_SKILL_SHOW");
        known();
    end
end

function H.closeProfession()
    H.professionWindow, open, linked = nil, nil, nil;
    H.fire("TRADE_SKILL_CLOSE");
end

function SpellCanTargetItem()
    return H.spellTargeting ~= nil;
end
function SpellCanTargetItemID()
    return false;
end
function SpellIsTargeting()
    return H.spellTargeting ~= nil;
end
