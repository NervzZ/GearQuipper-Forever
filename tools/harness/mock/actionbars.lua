-- actionbars.lua: action bars per spec group, the action cursor, the spell book (ranks, overrides, flyouts), macros,
-- mounts, pets, equipment sets. Modelled on the forever branch: Blizzard_ActionBar/Shared/ActionButton.lua
-- (GetActionInfo / PickupAction(slot, ignoreActionRemoval) / PlaceAction globals, C_ActionBar.GetActionText),
-- Blizzard_APIDocumentationGenerated (ActionBarFrame: ACTIONBAR_SLOT_CHANGED is a SynchronousEvent; SpellBook,
-- MountJournal, EquipmentManager), Blizzard_MacroUI (account macros 1-120, character macros 121-150).
--
-- Bars: H.actionBars[group][slot] = {type, id, subType}; type "macro" keeps the macro index as id, "spell" the spell
-- the player placed (an active override, H.spellOverride[base] = id, is what GetActionInfo reports). The client shows
-- H.barGroup's bars. On this client a macro slot reports the spell (or item) the macro shows ("macro", spellId,
-- "spell"), and C_ActionBar.GetActionText(slot) the macro name.
-- Spec swap (H.setSpecGroup): the server swaps the bars too. H.barSwap = {when = "after", delay = 0.3}: delay
-- seconds after ACTIVE_TALENT_GROUP_CHANGED; when = "before": synchronously before the event reaches add-ons. Every
-- slot that differs fires ACTIONBAR_SLOT_CHANGED(slot) (H.barSwap.allSlotsEvent: one ACTIONBAR_SLOT_CHANGED(0) too).
-- Writes: PickupAction / PlaceAction from add-on code in combat are blocked (H.blocked, ADDON_ACTION_BLOCKED);
-- H.actionWrites logs the add-on's slot writes {fn, slot, t}. A slot outside 1..H.MAX_ACTION_SLOT is an error (the
-- client can crash on an invalid slot).
-- Player actions (secure): H.playerPlaceSpell(slot, id), H.playerPlaceMacro(slot, index), H.playerPlaceItem(slot, id),
-- H.playerPlaceAction(slot, action), H.playerClearSlot(slot), H.playerMoveAction(from, to) (swap, like a drag).
-- H.wipeBars() empties every slot of the shown bars (Forever's dual-spec bug).
-- Data: H.learnSpell(id, name, rank) (known spells, ranks within a name), H.unlearnSpell(id), H.spellOverride,
-- H.macros[index] = {name, body, spell}, H.mounts = {{id, name, spell}} with H.hiddenMounts[id] (journal filters),
-- H.pets[guid] = name, H.equipmentSets[name] = id, H.flyouts[flyoutId] = name (in the spell book).
-- H.barSlot(slot[, group]) -> the action table (nil when empty).
local H = ...;

H.MAX_ACTION_SLOT = 216;
H.actionBars = {{}, {}};
H.barGroup = 1;
H.barSwap = {when = "after", delay = 0.3};
H.actionWrites = {};
H.knownSpells = {};   -- id -> rank
H.spellOverride = {}; -- base id -> override id (reported by GetActionInfo while active)
H.macros = {};
H.mounts = {};
H.hiddenMounts = {};
H.pets = {};
H.equipmentSets = {};
H.flyouts = {};
H.RANDOM_FAVORITE_MOUNT = 268435455;

MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = 120, 30;
EMPTY = EMPTY or "Empty";

local actionCursor; -- {type, id, subType}

local function bars()
    return H.actionBars[H.barGroup];
end

function H.barSlot(slot, group)
    return H.actionBars[group or H.barGroup][slot];
end

local function checkSlot(slot, fname)
    if type(slot) ~= "number" or slot < 1 or slot > H.MAX_ACTION_SLOT or slot % 1 ~= 0 then
        error(fname .. ": invalid action slot " .. tostring(slot), 3);
    end
end

local function copy(action)
    return action and {type = action.type, id = action.id, subType = action.subType} or nil;
end

local function sameAction(a, b)
    if a == nil or b == nil then
        return a == b;
    end
    return a.type == b.type and a.id == b.id and a.subType == b.subType;
end

local function setSlot(slot, action)
    local before = bars()[slot];
    bars()[slot] = copy(action);
    if not sameAction(before, action) then
        H.fire("ACTIONBAR_SLOT_CHANGED", slot);
    end
end

local function blocked(fname)
    if InCombatLockdown() and not H.secureCall then
        H.blocked[#H.blocked + 1] = {fn = fname, t = H.now};
        H.fire("ADDON_ACTION_BLOCKED", H.addonName, fname .. "()");
        return true;
    end
    return false;
end

local function asPlayer(fn, ...)
    local was = H.secureCall;
    H.secureCall = true;
    fn(...);
    H.secureCall = was;
end

---------------------------------------------------------------------------
-- spells
---------------------------------------------------------------------------
function H.learnSpell(id, name, rank)
    H.spells[id] = name;
    H.knownSpells[id] = rank or 1;
end

function H.unlearnSpell(id)
    H.knownSpells[id] = nil;
end

local function isHighestRank(id)
    local rank, name = H.knownSpells[id], H.spells[id];
    if not rank then
        return false;
    end
    for other, otherRank in pairs(H.knownSpells) do
        if other ~= id and H.spells[other] == name and otherRank > rank then
            return false;
        end
    end
    return true;
end

local function baseOf(id)
    for base, override in pairs(H.spellOverride) do
        if override == id then
            return base;
        end
    end
    return id;
end

C_Spell.GetBaseSpell = function(id)
    return baseOf(id);
end

C_Spell.PickupSpell = function(identifier)
    local id = identifier;
    if type(identifier) == "string" then
        id = nil;
        for known in pairs(H.knownSpells) do
            if H.spells[known] == identifier and isHighestRank(known) then
                id = known;
            end
        end
    end
    if id and H.knownSpells[baseOf(id)] then
        actionCursor = {type = "spell", id = baseOf(id)};
        return;
    end
    -- a collected mount's summon spell picks up the mount
    for _, mount in ipairs(H.mounts) do
        if mount.spell == id then
            actionCursor = {type = "summonmount", id = mount.id};
        end
    end
end

-- One skill line: the known spells (ranks ascending within a name), then the flyouts.
local function spellBookItems()
    local items = {};
    for id, rank in pairs(H.knownSpells) do
        items[#items + 1] = {actionID = id, spellID = H.spellOverride[id] or id, name = H.spells[id], rank = rank,
            itemType = Enum.SpellBookItemType.Spell};
    end
    table.sort(items, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name;
        end
        return a.rank < b.rank;
    end);
    local flyoutIds = {};
    for flyoutId in pairs(H.flyouts) do
        flyoutIds[#flyoutIds + 1] = flyoutId;
    end
    table.sort(flyoutIds);
    for _, flyoutId in ipairs(flyoutIds) do
        items[#items + 1] = {actionID = flyoutId, name = H.flyouts[flyoutId], itemType = Enum.SpellBookItemType.Flyout};
    end
    return items;
end

C_SpellBook = C_SpellBook or {};
C_SpellBook.GetNumSpellBookSkillLines = function()
    return 1;
end
C_SpellBook.GetSpellBookSkillLineInfo = function(line)
    if line == 1 then
        return {name = "General", iconID = 136000, itemIndexOffset = 0, numSpellBookItems = #spellBookItems()};
    end
end
C_SpellBook.GetSpellBookItemInfo = function(index, bank)
    local item = spellBookItems()[index];
    if item and bank == Enum.SpellBookSpellBank.Player then
        return {actionID = item.actionID, spellID = item.spellID, itemType = item.itemType, name = item.name,
            subName = item.rank and ("Rank " .. item.rank) or "", iconID = 136000, isPassive = false, isOffSpec = false,
            skillLineIndex = 1};
    end
end
C_SpellBook.PickupSpellBookItem = function(index, bank)
    local item = spellBookItems()[index];
    if item and bank == Enum.SpellBookSpellBank.Player then
        if item.itemType == Enum.SpellBookItemType.Flyout then
            actionCursor = {type = "flyout", id = item.actionID};
        else
            actionCursor = {type = "spell", id = item.actionID};
        end
    end
end

---------------------------------------------------------------------------
-- macros, items, mounts, pets, equipment sets
---------------------------------------------------------------------------
function GetMacroInfo(index)
    local macro = H.macros[index];
    if macro then
        return macro.name, 134400, macro.body or "";
    end
end

function PickupMacro(index)
    if H.macros[index] then
        actionCursor = {type = "macro", id = index};
    end
end

C_Item.PickupItem = function(item)
    local def = H.parseItemArg(item);
    if def then
        actionCursor = {type = "item", id = def.id};
    end
end

C_Item.GetItemNameByID = function(id)
    local def = H.parseItemArg(id);
    return def and def.name;
end

C_MountJournal = {
    GetNumDisplayedMounts = function()
        local n = 0;
        for _, mount in ipairs(H.mounts) do
            if not H.hiddenMounts[mount.id] then
                n = n + 1;
            end
        end
        return n;
    end,
    GetDisplayedMountID = function(index)
        local n = 0;
        for _, mount in ipairs(H.mounts) do
            if not H.hiddenMounts[mount.id] then
                n = n + 1;
                if n == index then
                    return mount.id;
                end
            end
        end
    end,
    Pickup = function(index)
        if index == 0 then
            actionCursor = {type = "summonmount", id = H.RANDOM_FAVORITE_MOUNT};
            return;
        end
        local id = C_MountJournal.GetDisplayedMountID(index);
        if id then
            actionCursor = {type = "summonmount", id = id};
        end
    end,
    GetMountInfoByID = function(id)
        for _, mount in ipairs(H.mounts) do
            if mount.id == id then
                return mount.name, mount.spell, 132261, false, true, 0, false, false, nil, false, true, id;
            end
        end
    end
};

C_PetJournal = {
    PickupPet = function(guid)
        if H.pets[guid] then
            actionCursor = {type = "summonpet", id = guid};
        end
    end
};

C_EquipmentSet = {
    GetEquipmentSetID = function(name)
        return H.equipmentSets[name];
    end,
    PickupEquipmentSet = function(id)
        for name, setId in pairs(H.equipmentSets) do
            if setId == id then
                actionCursor = {type = "equipmentset", id = name};
            end
        end
    end
};

---------------------------------------------------------------------------
-- action slots
---------------------------------------------------------------------------
function GetActionInfo(slot)
    checkSlot(slot, "GetActionInfo");
    local action = bars()[slot];
    if not action then
        return nil;
    end
    if action.type == "macro" then
        local macro = H.macros[action.id];
        if macro and macro.spell then
            return "macro", macro.spell, "spell";
        end
        return "macro", action.id, nil;
    end
    if action.type == "spell" then
        return "spell", H.spellOverride[action.id] or action.id, action.subType;
    end
    return action.type, action.id, action.subType;
end

C_ActionBar = C_ActionBar or {};
C_ActionBar.HasAction = function(slot)
    return bars()[slot] ~= nil;
end
C_ActionBar.GetActionText = function(slot)
    local action = bars()[slot];
    if action and action.type == "macro" and H.macros[action.id] then
        return H.macros[action.id].name;
    end
end
C_ActionBar.IsHighestSpellRank = function(id)
    return isHighestRank(id);
end

-- ignoreActionRemoval: copy the action to the cursor, the slot keeps it
function PickupAction(slot, ignoreActionRemoval)
    checkSlot(slot, "PickupAction");
    if blocked("PickupAction") then
        return;
    end
    if not H.secureCall then
        H.actionWrites[#H.actionWrites + 1] = {fn = "PickupAction", slot = slot, t = H.now};
    end
    local action = bars()[slot];
    if action then
        actionCursor = copy(action);
        if not ignoreActionRemoval then
            setSlot(slot, nil);
        end
    end
end

-- the cursor's action goes into the slot; the slot's old action goes to the cursor
function PlaceAction(slot)
    checkSlot(slot, "PlaceAction");
    if blocked("PlaceAction") then
        return;
    end
    if not H.secureCall then
        H.actionWrites[#H.actionWrites + 1] = {fn = "PlaceAction", slot = slot, t = H.now};
    end
    local placed = actionCursor;
    if not placed then
        local inst = H.cursorItem();
        if not inst then
            return;
        end
        placed = {type = "item", id = inst.id};
        ClearCursor();
    end
    local old = copy(bars()[slot]);
    if sameAction(old, placed) then
        actionCursor = nil;
        return;
    end
    setSlot(slot, placed);
    actionCursor = old;
end

local clearItemCursor, itemCursorInfo = ClearCursor, GetCursorInfo;

function ClearCursor()
    actionCursor = nil;
    clearItemCursor();
end

function GetCursorInfo()
    local a = actionCursor;
    if a then
        if a.type == "spell" then
            return "spell", 1, "spell", a.id;
        elseif a.type == "macro" then
            return "macro", a.id;
        elseif a.type == "summonmount" then
            return "mount", a.id, 1;
        elseif a.type == "summonpet" then
            return "battlepet", a.id;
        end
        return a.type, a.id;
    end
    return itemCursorInfo();
end

function H.actionCursor()
    return actionCursor;
end

---------------------------------------------------------------------------
-- player actions (secure)
---------------------------------------------------------------------------
function H.playerPlaceAction(slot, action)
    asPlayer(setSlot, slot, action);
end

function H.playerPlaceSpell(slot, id)
    H.playerPlaceAction(slot, {type = "spell", id = id});
end

function H.playerPlaceMacro(slot, index)
    H.playerPlaceAction(slot, {type = "macro", id = index});
end

function H.playerPlaceItem(slot, id)
    H.playerPlaceAction(slot, {type = "item", id = id});
end

function H.playerClearSlot(slot)
    H.playerPlaceAction(slot, nil);
end

-- a drag from one slot onto another swaps them
function H.playerMoveAction(from, to)
    local a, b = copy(bars()[from]), copy(bars()[to]);
    asPlayer(function()
        setSlot(to, a);
        setSlot(from, b);
    end);
end

function H.wipeBars()
    asPlayer(function()
        for slot = 1, H.MAX_ACTION_SLOT do
            if bars()[slot] then
                setSlot(slot, nil);
            end
        end
    end);
end

---------------------------------------------------------------------------
-- the server's bar swap on a spec change
---------------------------------------------------------------------------
local function swapBars(group)
    if H.barGroup == group then
        return;
    end
    local before = bars();
    H.barGroup = group;
    local after = bars();
    if H.barSwap.allSlotsEvent then
        H.fire("ACTIONBAR_SLOT_CHANGED", 0);
    end
    for slot = 1, H.MAX_ACTION_SLOT do
        if not sameAction(before[slot], after[slot]) then
            H.fire("ACTIONBAR_SLOT_CHANGED", slot);
        end
    end
end

local fire = H.fire;
function H.fire(event, ...)
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        local group = ...;
        if H.barSwap.when == "before" then
            swapBars(group);
            fire(event, ...);
        else
            fire(event, ...);
            C_Timer.After(H.barSwap.delay or 0, function()
                swapBars(group);
            end);
        end
        return;
    end
    fire(event, ...);
end
