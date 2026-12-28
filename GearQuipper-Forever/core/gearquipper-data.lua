-- scope stuff
gearquipper = gearquipper or {};
local c = gearquipper;

----- [ general ] -----

-- character fields
local FIELD_CURRENTSET = "FIELD_CURRENTSET";
local FIELD_LASTSET = "FIELD_LASTSET";
local FIELD_SETS = "FIELD_SETS";
local FIELD_EVENTS = "FIELD_EVENTS";
local FIELD_EVENTS_ENABLED = "FIELD_EVENTS_ENABLED";
local FIELD_INVENTORY = "FIELD_INVENTORY";
local FIELD_BANK = "FIELD_BANK";
local FIELD_IGNOREDSLOTS = "FIELD_IGNOREDSLOTS";

-- set fields
local FIELD_SHOWCLOAK = "FIELD_SHOWCLOAK";
local FIELD_SHOWHELMET = "FIELD_SHOWHELMET";
local FIELD_SLOTS = "FIELD_SLOTS";
local FIELD_SLOTSTATES = "FIELD_SLOTSTATES";

-- additional set fields
local FIELD_AFFECTS_HELMET = "FIELD_AFFECTS_HELMET";
local FIELD_AFFECTS_CLOAK = "FIELD_AFFECTS_CLOAK";

local FIELD_OPT_PARTIAL = "FIELD_OPT_PARTIAL";
local FIELD_COLOR = "FIELD_COLOR"; -- "rrggbb"
local FIELD_OPT_ACTIONBARS = "FIELD_OPT_ACTIONBARS"; -- true: the set saves and loads the action bars
local FIELD_WORN_SET = "FIELD_WORN_SET"; -- previous equipment: the current set back then (false: none)
local FIELD_ACTIONBARS = "FIELD_ACTIONBARS"; -- action slot -> saved action (gearquipper-actionbars.lua) or VALUE_NONE

-- set fields written by GearQuipper v54: key bindings, and its action slots (opted every set in; their WotLK
-- spell ids would replay on Forever). Action bars per set use new fields.
local OBSOLETE_SET_FIELDS = {"FIELD_ACTIONSLOTS", "FIELD_OPT_ACTIONSLOTS", "FIELD_KEYBINDINGS"};
-- character fields of dropped features (the L-Alt set comparison)
local OBSOLETE_CHAR_FIELDS = {"FIELD_COMPARISON_SETNAME"};

-- misc fields
c.FIELD_ID = "FIELD_ID";
c.FIELD_TYPE = "FIELD_TYPE";
c.FIELD_SUBTYPE = "FIELD_SUBTYPE";
c.FIELD_SUBSUBTYPE = "FIELD_SUBSUBTYPE"; -- transient
c.FIELD_NAME = "FIELD_NAME";
c.FIELD_PVE = "FIELD_PVE";
c.FIELD_PVP = "FIELD_PVP";
c.FIELD_BATTLEGROUND = "FIELD_BATTLEGROUND"; -- nil in bindings from before 1.4.0
c.FIELD_ENABLED = "FIELD_ENABLED";

function c:InitDatabase()
    GQ_DATA[c:GetRealmName()] = GQ_DATA[c:GetRealmName()] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()] = GQ_DATA[c:GetRealmName()][c:GetCharName()] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS] =
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS] =
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY] =
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK] =
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK] or {};
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS] =
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS] or {};

    for _, field in ipairs(OBSOLETE_CHAR_FIELDS) do
        GQ_DATA[c:GetRealmName()][c:GetCharName()][field] = nil;
    end

    -- every set needs its slot tables; sets saved by v54 may also carry data of dropped features
    local sets = GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS];
    for setName, set in pairs(sets) do
        if type(set) ~= "table" then
            sets[setName] = nil;
        else
            set[FIELD_SLOTS] = set[FIELD_SLOTS] or {};
            set[FIELD_SLOTSTATES] = set[FIELD_SLOTSTATES] or {};
            for _, field in ipairs(OBSOLETE_SET_FIELDS) do
                set[field] = nil;
            end
        end
    end
end

-- Up to 1.2.0 the saved data was keyed by the first name only, so on Forever every character with the same first
-- name shared one entry. At login and at the bank (bank items count while it is open) a character keyed by its full
-- name takes the sets of that old entry whose items it mostly carries (worn, in the bags), with their event bindings;
-- the first character to take a set also takes the sets without items and the bindings to no set ([Previous set],
-- [Previous equipment]). A binding for an event the character already binds is dropped (its own one wins). Sets
-- nobody carries stay for later; the old entry is deleted once it has no set left.
function c:ClaimSharedSets()
    local realm = GQ_DATA[c:GetRealmName()];
    local fullName, firstName = c:GetCharName(), c:GetCharFirstName();
    if not fullName or not firstName or fullName == firstName then
        return;
    end
    -- Forever's character creation requires a surname: an entry under the bare first name is 1.2.0's shared one
    local old, own = realm[firstName], realm[fullName];
    if type(old) ~= "table" or type(old[FIELD_SETS]) ~= "table" or type(own) ~= "table" then
        return;
    end
    local oldSets = old[FIELD_SETS];

    local carried = {};
    for slotId in pairs(c:GetSlotInfo()) do
        if slotId ~= INVSLOT_AMMO then
            carried[c:GetItemString(slotId)] = true;
        end
    end
    for _, bagIds in ipairs({c:GetBagIds(), c:GetBankBagIds()}) do
        for _, bagId in ipairs(bagIds) do
            for slotId = 1, c:GetContainerNumSlots(bagId) do
                carried[c:GetItemString(c:GetContainerItemLink(bagId, slotId))] = true;
            end
        end
    end

    local claimed, itemless = {}, {};
    for setName, set in pairs(oldSets) do
        if setName ~= c.KEYWORD_PREVIOUSEQUIPMENT and type(set) == "table" and not own[FIELD_SETS][setName] then
            -- a partial set is its ticked slots only (the others keep stale items)
            local partial, states = set[FIELD_OPT_PARTIAL], type(set[FIELD_SLOTSTATES]) == "table" and
                set[FIELD_SLOTSTATES] or {};
            local total, owned = 0, 0;
            for slotId, value in pairs(type(set[FIELD_SLOTS]) == "table" and set[FIELD_SLOTS] or {}) do
                local itemString = (not partial or states[slotId]) and type(value) == "string" and
                    c:NormalizeItemString(value);
                if itemString then
                    total = total + 1;
                    if carried[itemString] then
                        owned = owned + 1;
                    end
                end
            end
            if total == 0 then
                tinsert(itemless, setName);
            elseif owned * 2 > total then
                tinsert(claimed, setName);
            end
        end
    end
    if #claimed == 0 then
        return;
    end
    -- whatever belongs to no set leaves the old entry with its first claim
    for _, setName in ipairs(itemless) do
        tinsert(claimed, setName);
    end
    table.sort(claimed);

    local isClaimed = {};
    for _, setName in ipairs(claimed) do
        own[FIELD_SETS][setName] = oldSets[setName];
        oldSets[setName] = nil;
        isClaimed[setName] = true;
    end

    local kept, moved = {}, false;
    for _, binding in ipairs(type(old[FIELD_EVENTS]) == "table" and old[FIELD_EVENTS] or {}) do
        local setName = type(binding) == "table" and binding[c.FIELD_NAME];
        if setName and (isClaimed[setName] or setName == c.KEYWORD_PREVIOUSEQUIPMENT or not oldSets[setName]) then
            if not c:BindingExists(binding) then
                tinsert(own[FIELD_EVENTS], binding);
                moved = true;
            end
        else
            tinsert(kept, binding);
        end
    end
    old[FIELD_EVENTS] = kept;
    if moved and own[FIELD_EVENTS_ENABLED] == nil then
        own[FIELD_EVENTS_ENABLED] = old[FIELD_EVENTS_ENABLED];
    end

    if own[FIELD_CURRENTSET] == nil and isClaimed[old[FIELD_CURRENTSET]] then
        own[FIELD_CURRENTSET] = old[FIELD_CURRENTSET];
        if isClaimed[old[FIELD_LASTSET]] then
            own[FIELD_LASTSET] = old[FIELD_LASTSET];
        end
    end

    local left = false;
    for setName in pairs(oldSets) do
        if setName ~= c.KEYWORD_PREVIOUSEQUIPMENT then
            left = true;
        end
    end
    if not left then
        realm[firstName] = nil;
    end

    c:Println(c:GetText("Sets saved for every character named %s now belong to this character: %s.", firstName,
        table.concat(claimed, ", ")));
    c:RefreshSetList();
    c:RefreshEventEntries();
    c:SetPaperDollLabelText();
end

----- [ sets ] -----

function c:LoadSetNames(includePrevious)
    local setNames = {};
    for setName in pairs(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS]) do
        if setName ~= c.KEYWORD_PREVIOUSEQUIPMENT or includePrevious then
            table.insert(setNames, setName);
        end
    end

    table.sort(setNames);
    return setNames;
end

function c:LoadCurrentSetName()
    return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_CURRENTSET];
end

function c:LoadPreviousSetName()
    return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_LASTSET];
end

-- lastSetName: what the previous set is from now on (false: none) instead of the set worn until now
function c:SaveCurrentSetName(setName, lastSetName)
    c:DebugPrint("SaveCurrentSetName", setName, lastSetName);
    local charData = GQ_DATA[c:GetRealmName()][c:GetCharName()];
    if charData[FIELD_CURRENTSET] ~= setName then
        charData[FIELD_LASTSET] = charData[FIELD_CURRENTSET];
        charData[FIELD_CURRENTSET] = setName;
    end
    if lastSetName ~= nil and lastSetName ~= setName then
        charData[FIELD_LASTSET] = lastSetName or nil;
    end
end

function c:SaveSet(setName, notifyInChat)
    c:DebugPrint("SaveSet", setName);
    if setName then
        if notifyInChat == nil then
            notifyInChat = true;
        end

        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] =
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] or {};
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTS] =
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTS] or {};
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES] =
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES] or {};

        for slotId, slotName in pairs(c:GetSlotInfo()) do
            local slotState = c:LoadSlotState(slotId, setName);
            if not c:LoadPartialOption(setName) or slotState == nil or slotState then
                c:SaveSlot(slotId, setName, notifyInChat);
            end
        end

        if setName ~= c.KEYWORD_PREVIOUSEQUIPMENT then
            if GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_OPT_PARTIAL] == nil then
                GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_OPT_PARTIAL] = false;
            end

            c:SaveCloakAndHelmet(setName, notifyInChat);
            if c:LoadActionBarsOption(setName) then
                c:SaveActionBars(setName, notifyInChat);
            end
            c:SaveCurrentSetName(setName);

            c:RefreshSetList(setName);
            c:SetPaperDollLabelText();

            if notifyInChat then
                c:Println(c:GetText("Set \"%s\" has been saved.", setName));
            end
        else
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_OPT_PARTIAL] = false;
        end

        c:NotifyEventListeners(GQ_EVENT_SET_SAVED, setName);
    end
end

function c:LoadSet(setName)
    setName = setName or c:LoadCurrentSetName();
    if setName then
        local result = {};
        for slotId, slotName in pairs(c:GetSlotInfo()) do
            result[slotId] = c:LoadSlot(slotId, setName);
        end
        return result;
    end
end

function c:CreateDefaultSet()
    if #c:LoadSetNames() == 0 then
        c:SaveSet(DEFAULT, false);
    end
end

----- [ previous equipment ] -----

-- every snapshot of worn gear that is still in use, so that an enchant finds its item in them as well
local wornGear = setmetatable({}, {
    __mode = "k"
});

-- slot -> item string
function c:GetWornGear()
    local gear = {};
    for slotId in pairs(c:GetSlotInfo()) do
        gear[slotId] = c:GetItemString(slotId);
    end
    wornGear[gear] = true;
    return gear;
end

-- The hidden set behind [Previous equipment]: the gear (slot -> item string) worn right before the last switch that
-- moved items, and the current set back then.
function c:SavePreviousEquipment(gear, setName)
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][c.KEYWORD_PREVIOUSEQUIPMENT] = {
        [FIELD_SLOTS] = gear,
        [FIELD_SLOTSTATES] = {},
        [FIELD_OPT_PARTIAL] = false,
        [FIELD_WORN_SET] = setName or false
    };
end

-- a SWITCHARG_GEAR
function c:LoadPreviousEquipment()
    local set = GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][c.KEYWORD_PREVIOUSEQUIPMENT];
    return {
        slots = set[FIELD_SLOTS],
        set = set[FIELD_WORN_SET] or nil
    };
end

function c:CreatePreviousEquipmentSet()
    c:DebugPrint("CreatePreviousEquipmentSet");
    local set = GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][c.KEYWORD_PREVIOUSEQUIPMENT];
    if set and set[FIELD_WORN_SET] ~= nil then
        wornGear[set[FIELD_SLOTS]] = true;
    else
        -- up to 1.4.0 it held the item last put on by hand in each slot, a mix of several sets
        c:SavePreviousEquipment(c:GetWornGear(), c:LoadCurrentSetName());
    end
end

function c:RemoveSet(setName)
    c:DebugPrint("RemoveSet", setName);
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] = nil;

    if c:LoadCurrentSetName() == setName then
        c:SaveCurrentSetName(nil);
    end

    -- remove the event bindings that switch to this set (backwards: DeleteEventBinding shifts the indices)
    local bindings = c:LoadEventBindings();
    for index = #bindings, 1, -1 do
        if bindings[index][c.FIELD_NAME] == setName then
            c:DeleteEventBinding(index);
        end
    end

    CloseDropDownMenus();
    c:RefreshSetList();
    c:RefreshEventEntries();
    c:SetPaperDollLabelText();
    c:HideSlotStateBoxes();
    c:NotifyEventListeners(GQ_EVENT_SET_REMOVED, setName, setName);
end

----- [ set colours ] -----

-- Light colours that read on dark tooltips and on the panel. No red (missing items, "Expected Item") and no gold
-- (default text); none is an item-quality colour.
local SET_COLOR_PALETTE = {
    {name = "Sky", hex = "66b3ff"},
    {name = "Teal", hex = "33d6c2"},
    {name = "Mint", hex = "7ff0a8"},
    {name = "Lime", hex = "c2f060"},
    {name = "Apricot", hex = "ff9e6b"},
    {name = "Pink", hex = "ff85c8"},
    {name = "Lavender", hex = "b8a1ff"},
    {name = "Silver", hex = "c9d1dc"}
};

function c:GetSetColorPalette()
    return SET_COLOR_PALETTE;
end

local function NormalizeHex(hex)
    if type(hex) == "string" and hex:match("^%x%x%x%x%x%x$") then
        return hex:lower();
    end
end

local function GetColorableSet(setName)
    if setName and setName ~= c.KEYWORD_PREVIOUSEQUIPMENT then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName];
    end
end

-- "rrggbb", or nil when the set has no (valid) colour
function c:LoadSetColor(setName)
    local set = GetColorableSet(setName);
    return set and NormalizeHex(set[FIELD_COLOR]);
end

-- hex "rrggbb" or nil (no colour); returns true when saved
function c:SaveSetColor(setName, hex)
    c:DebugPrint("SaveSetColor", setName, hex);
    local set = GetColorableSet(setName);
    if not set or (hex ~= nil and not NormalizeHex(hex)) then
        return false;
    end
    set[FIELD_COLOR] = NormalizeHex(hex);
    c:RefreshSetColors();
    return true;
end

function c:GetSetColorRGB(setName)
    local hex = c:LoadSetColor(setName);
    if hex then
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255;
    end
end

-- the set name wrapped in its colour; plain without one
function c:ColorizeSetName(setName)
    local hex = c:LoadSetColor(setName);
    if hex then
        return c:FormatTextWithColor(setName, hex);
    end
    return setName;
end

----- [ slots ] -----

function c:SaveSlot(slotId, setName, notifyInChat, itemString)
    c:DebugPrint("SaveSlot", slotId, setName, notifyInChat, itemString);
    setName = setName or c:LoadCurrentSetName();
    if notifyInChat == nil then
        notifyInChat = true;
    end

    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        itemString = itemString or c:GetItemString(slotId);
        if GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTS][slotId] ~= itemString then
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTS][slotId] = itemString;
            if notifyInChat then
                c:NotifyInChat(c:GetText("<%s> Saved slot %s (%s): %s", setName, slotId, c:GetDisplaySlotName(slotId),
                    c:GetItemLink(itemString)));
            end

            c:NotifyEventListeners(GQ_EVENT_SLOT_SAVED, setName, slotId);
            return true;
        end
    end
end

function c:LoadSlot(slotId, setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTS][slotId];
    end
end

function c:LoadSlotState(slotId, setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES][slotId];
    end
end

function c:SaveSlotState(slotId, active, notify, setName)
    c:DebugPrint("SaveSlotState", slotId, active, notify, setName);
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES] =
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES] or {};
        if GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES][slotId] ~= active then
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SLOTSTATES][slotId] = active;
            if notify then
                c:NotifyInChat(c:GetText("<%s> Saved slot state for %s (%s): %s", setName, slotId,
                    c:GetDisplaySlotName(slotId), c:BoolToText(active, c:GetText("active"), c:GetText("not active"))));
            end
        end

        c:NotifyEventListeners(GQ_EVENT_SLOT_STATE_SAVED, setName, slotId);
        return true;
    end
end

function c:ReplaceItemStringInAllSets(oldString, newString, notify)
    c:DebugPrint("ReplaceItemStringInAllSets", oldString, newString, notify);
    for _, setName in ipairs(c:LoadSetNames()) do
        for slotId, itemString in pairs(c:LoadSet(setName)) do
            if itemString == oldString and (not c:LoadPartialOption(setName) or c:LoadSlotState(slotId, setName)) then
                c:SaveSlot(slotId, setName, notify, newString);
            end
        end
    end
    for gear in pairs(wornGear) do
        for slotId, itemString in pairs(gear) do
            if itemString == oldString then
                gear[slotId] = newString;
            end
        end
    end
end

----- [ event ] -----

-- the events of entering and leaving a battleground have no battleground tick
function c:HasBattlegroundTick(eventType)
    return eventType ~= c.EVENT_BG_ENTER and eventType ~= c.EVENT_BG_LEAVE;
end

-- Whether the binding runs inside battlegrounds. Bindings from before this tick existed follow their PvP tick (a
-- battleground is a PvP situation).
function c:LoadBattlegroundTick(binding)
    local value = binding[c.FIELD_BATTLEGROUND];
    if value == nil then
        value = binding[c.FIELD_PVP];
    end
    return value and true or false;
end

-- "on entering zone (Durotar)", or nil for an event this version does not know
local function GetEventText(binding)
    local event = c:GetEvents()[binding[c.FIELD_TYPE]];
    local subType = binding[c.FIELD_SUBTYPE];
    if event and subType then
        if subType["mapID"] then
            event = event .. " (" .. c:GetZoneDisplayName(subType["mapID"]) .. ")";
        elseif subType["skillLineId"] then
            event = event .. " (" .. subType["name"] .. ")";
        end
    end
    return event;
end

function c:SaveEventBinding(binding, index)
    c:DebugPrint("SaveEventBinding", binding, index);
    if index then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS][index] = binding;
    else
        if binding[c.FIELD_SUBSUBTYPE] then
            binding[c.FIELD_SUBTYPE] = binding[c.FIELD_SUBSUBTYPE];
            binding[c.FIELD_SUBSUBTYPE] = nil;
        end
        table.insert(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS], binding);
    end

    -- notification
    local event = GetEventText(binding);

    local setName = binding[c.FIELD_NAME];
    if setName == c.KEYWORD_PREVIOUS then
        setName = c:GetText("[Previous set]");
    end
    c:NotifyInChat(string.format("%s %s -> %s", c:GetText("Saved event:"), event, setName));

    c:NotifyEventListeners(GQ_EVENT_EVENT_BINDING_SAVED, setName, event);
    return true;
end

function c:LoadEventBindings(filter)
    if filter then
        local result = {};
        for index, binding in ipairs(c:LoadEventBindings()) do
            local applies = true;
            for filterName, filterValue in pairs(filter) do
                if not c:Equals(filterValue, binding[filterName]) then
                    applies = false;
                    break
                end
            end
            if applies then
                result[index] = binding;
            end
        end
        return result;
    else
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS];
    end
end

function c:DeleteEventBinding(index)
    c:DebugPrint("DeleteEventBinding", index);
    if index and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS][index] then
        local binding = c:Deepcopy(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS][index]);
        table.remove(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS], index);

        -- notification
        local event = GetEventText(binding);

        local setName = binding[c.FIELD_NAME];
        if setName == c.KEYWORD_PREVIOUS then
            setName = c:GetText("[Previous set]");
        end
        c:NotifyInChat(string.format("%s %s -> %s", c:GetText("Removed event:"), event or c:GetText("Deprecated event"),
            setName));

        c:NotifyEventListeners(GQ_EVENT_EVENT_BINDING_REMOVED, setName, event);
        return true;
    end
end

function c:BindingExists(binding)
    -- subsubtype gets persisted as subtype (existing bindings do not have a subsubtype)
    local setBindings = c:LoadEventBindings();
    if setBindings then
        for index, b in pairs(setBindings) do
            if b[c.FIELD_TYPE] == binding[c.FIELD_TYPE] then
                if (binding[c.FIELD_SUBSUBTYPE] == nil and c:Equals(b[c.FIELD_SUBTYPE], binding[c.FIELD_SUBTYPE])) or
                    (binding[c.FIELD_SUBSUBTYPE] ~= nil and c:Equals(b[c.FIELD_SUBTYPE], binding[c.FIELD_SUBSUBTYPE])) then
                    return true;
                end
            end
        end
    end
end

local function SetBindingEnabled(setName, value)
    c:DebugPrint("SetBindingEnabled", setName, value);
    local setBindings = c:LoadEventBindings();
    if setBindings then
        for index, binding in pairs(setBindings) do
            if binding[c.FIELD_NAME] == setName then
                GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS][index][c.FIELD_ENABLED] = value;
            end
        end
    end
end

function c:EnableBindings(setName)
    c:DebugPrint("EnableBindings", setName);
    SetBindingEnabled(setName, true);
end

function c:DisableBindings(setName)
    c:DebugPrint("DisableBindings", setName);
    SetBindingEnabled(setName, false);
end

----- [ other ] -----

function c:SaveCloakAndHelmet(setName, notify)
    c:DebugPrint("SaveCloakAndHelmet", setName, notify);
    setName = setName or c:LoadCurrentSetName();
    if notify == nil then
        notify = true;
    end

    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        if ShowingHelm() ~= GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWHELMET] then
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWHELMET] = ShowingHelm();
            if notify then
                c:NotifyInChat(string.format("<%s> %s %s", setName, c:GetText("Saved helmet visibility:"), c:BoolToText(
                    ShowingHelm(), c:GetText("visible"), c:GetText("not visible"))));
            end
        end

        if ShowingCloak() ~= GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWCLOAK] then
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWCLOAK] = ShowingCloak();
            if notify then
                c:NotifyInChat(string.format("<%s> %s %s", setName, c:GetText("Saved cloak visibility:"), c:BoolToText(
                    ShowingCloak(), c:GetText("visible"), c:GetText("not visible"))));
            end
        end
    end
end

function c:LoadCloakAndHelmet(setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        if c:GetAffectsHelmet(setName) and
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWHELMET] ~= nil then
            ShowHelm(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWHELMET]);
        end
        if c:GetAffectsCloak(setName) and
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWCLOAK] ~= nil then
            ShowCloak(GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_SHOWCLOAK]);
        end
    end
end

function c:SetAffectsHelmet(value, setName, notify)
    c:DebugPrint("SaveAffectsHelmet", value, setName, notify);
    setName = setName or c:LoadCurrentSetName();
    if notify == nil then
        notify = true;
    end

    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_AFFECTS_HELMET] = value;
        if notify then
            c:NotifyInChat(string.format("<%s> %s %s", setName, c:GetText("Affects helmet visibility:"),
                c:BoolToText(value, YES, NO)));
        end
    end
end

function c:GetAffectsHelmet(setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        -- weird syntax for backwards compatibility
        if GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_AFFECTS_HELMET] == false then
            return false;
        end
        return true;
    end
end

function c:SetAffectsCloak(value, setName, notify)
    c:DebugPrint("SaveAffectsCloak", value, setName, notify);
    setName = setName or c:LoadCurrentSetName();
    if notify == nil then
        notify = true;
    end

    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_AFFECTS_CLOAK] = value;
        if notify then
            c:NotifyInChat(string.format("<%s> %s %s", setName, c:GetText("Affects cloak visibility:"),
                c:BoolToText(value, YES, NO)));
        end
    end
end

function c:GetAffectsCloak(setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        -- weird syntax for backwards compatibility
        if GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_AFFECTS_CLOAK] == false then
            return false;
        end
        return true;
    end
end

function c:IsEventsEnabled()
    if GQ_DATA[c:GetRealmName()][c:GetCharName()] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS_ENABLED];
    end
end

function c:SetEventsEnabled(value)
    if GQ_DATA[c:GetRealmName()][c:GetCharName()] then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_EVENTS_ENABLED] = value;
    end
    if not value then
        -- events that end from now on go unnoticed
        c:ResetEventLayers();
    end
end

function c:LoadPartialOption(setName)
    setName = setName or c:LoadCurrentSetName();
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_OPT_PARTIAL];
    end
end

function c:SavePartialOption(setName, value)
    c:DebugPrint("SavePartialOption", setName, value);
    if setName and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName] then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName][FIELD_OPT_PARTIAL] = value;
    end
end

local function GetStoredSet(setName)
    if setName and setName ~= c.KEYWORD_PREVIOUSEQUIPMENT then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_SETS][setName];
    end
end

function c:LoadActionBarsOption(setName)
    local set = GetStoredSet(setName);
    return set ~= nil and set[FIELD_OPT_ACTIONBARS] == true;
end

function c:SaveActionBarsOption(setName, value)
    c:DebugPrint("SaveActionBarsOption", setName, value);
    local set = GetStoredSet(setName);
    if set then
        set[FIELD_OPT_ACTIONBARS] = value and true or nil;
    end
end

-- slot -> saved action, or nil when the set never saved its action bars (kept when the option is turned off)
function c:LoadActionBars(setName)
    local set = GetStoredSet(setName);
    return set and set[FIELD_ACTIONBARS];
end

function c:SaveActionBar(setName, slot, action)
    local set = GetStoredSet(setName);
    if set then
        set[FIELD_ACTIONBARS] = set[FIELD_ACTIONBARS] or {};
        set[FIELD_ACTIONBARS][slot] = action;
    end
end

function c:SaveLastBagLocation(itemString, bagId, slotId)
    c:DebugPrint("SaveLastBagLocation", itemString, bagId, slotId);
    if itemString and bagId and slotId then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY][itemString] = {
            [c.ITEM_BAG_ID] = bagId,
            [c.ITEM_SLOT_ID] = slotId
        };
    end
end

function c:LoadLastBagLocation(itemString)
    if itemString and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY][itemString] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY][itemString][c.ITEM_BAG_ID],
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY][itemString][c.ITEM_SLOT_ID];
    end
end

function c:SaveLastBankLocation(itemString, bagId, slotId)
    c:DebugPrint("SaveLastBankLocation", itemString, bagId, slotId);
    if itemString and bagId and slotId then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK][itemString] = {
            [c.ITEM_BAG_ID] = bagId,
            [c.ITEM_SLOT_ID] = slotId
        };
    end
end

function c:LoadLastBankLocation(itemString)
    if itemString and GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK][itemString] then
        return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK][itemString][c.ITEM_BAG_ID],
            GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK][itemString][c.ITEM_SLOT_ID];
    end
end

function c:ResetBagLocationIndex(characterName)
    if characterName then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_INVENTORY] = {};
        return;
    end
    for characterName, _ in pairs(GQ_DATA[c:GetRealmName()]) do
        GQ_DATA[c:GetRealmName()][characterName][FIELD_INVENTORY] = {};
    end
end

function c:ResetBankLocationIndex(characterName)
    if characterName then
        GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_BANK] = {};
        return;
    end
    for characterName, _ in pairs(GQ_DATA[c:GetRealmName()]) do
        GQ_DATA[c:GetRealmName()][characterName][FIELD_BANK] = {};
    end
end

function c:AddIgnoredSlot(slotId)
    c:DebugPrint("AddIgnoredSlot", slotId);
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS][slotId] = not c:IsSetItemOnSlot(slotId);
end

function c:GetIgnoredItems()
    return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS];
end

function c:IsIgnoredItem(slotId)
    return GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS][slotId];
end

function c:ResetIgnoredSlots()
    c:DebugPrint("ResetIgnoredSlots");
    GQ_DATA[c:GetRealmName()][c:GetCharName()][FIELD_IGNOREDSLOTS] = {};
end
