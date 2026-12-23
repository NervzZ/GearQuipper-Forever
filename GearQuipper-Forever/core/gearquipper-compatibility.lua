-- GearQuipper Forever: client compatibility and secret-value safety layer.
-- WoW Forever (game type "camelot") runs the modern client: C_* namespaces only, tabbed bank,
-- modern item links, and "secret values" that error when addon code compares or tests them.
-- Every other file goes through these helpers instead of touching those APIs directly.
local addonName = ...;
gearquipper = gearquipper or {};
local c = gearquipper;

c.addonName = addonName or "GearQuipper-Forever";

---------------------------------------------------------------------------
-- secret values
---------------------------------------------------------------------------
local issecretvalue = issecretvalue or function()
    return false;
end

function c:IsSecret(value)
    return issecretvalue(value);
end

-- Calls fn(...) and returns its first result, or nil when the API is missing, errors, or returns a secret.
function c:SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil;
    end
    local ok, value = pcall(fn, ...);
    if not ok or issecretvalue(value) then
        return nil;
    end
    return value;
end

-- Reads a boolean-ish state. Returns true/false, or nil when unknown (API missing, error, secret).
-- Legacy APIs that return 1/nil are mapped to true/false.
function c:ReadState(fn, ...)
    if type(fn) ~= "function" then
        return nil;
    end
    local ok, value = pcall(fn, ...);
    if not ok or issecretvalue(value) then
        return nil;
    end
    if value then
        return true;
    end
    return false;
end

-- Tri-state edge detector for event bindings.
-- c:UpdateState(key, state): state is true/false/nil (nil = unknown, keeps the last known state).
-- Returns true on a false->true edge, false on a true->false edge, nil when nothing changed or nothing is known.
-- The first known reading only initialises the state and never reports an edge.
local knownStates = {};

function c:InitState(key, state)
    knownStates[key] = state;
end

function c:GetState(key)
    return knownStates[key];
end

function c:UpdateState(key, state)
    if state == nil then
        return nil;
    end
    local old = knownStates[key];
    knownStates[key] = state;
    if old == nil or old == state then
        return nil;
    end
    return state;
end

---------------------------------------------------------------------------
-- flavor
---------------------------------------------------------------------------
function c:IsForever()
    return WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT;
end

---------------------------------------------------------------------------
-- character
---------------------------------------------------------------------------
-- Forever names are regional unique names: UnitName returns the first name and the surname (retail: name, realm),
-- and many players give all their characters one first name. Only the full name tells them apart.
-- Returns fullName, firstName; nil when the name cannot be read. Unmodified: the identity Blizzard's NameUtil.IsPlayerMe
-- checks.
function c:GetPlayerNames()
    local ok, name, surname = pcall(UnitNameUnmodified or UnitName, "player");
    if not ok or issecretvalue(name) or type(name) ~= "string" or name == "" then
        return nil;
    end
    if issecretvalue(surname) then
        surname = nil; -- keyed by the first name as up to 1.2.0 rather than failing
    end
    local consts = Constants and Constants.CharacterNameSeparatorConsts;
    local separator = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR or " ";
    if type(surname) == "string" and surname ~= "" then
        return name .. separator .. surname, name;
    end
    -- Blizzard's NameUtil: the name may also come as "First Surname" in one string
    local at = name:find(separator, 1, true);
    return name, at and at > 1 and name:sub(1, at - 1) or name;
end

---------------------------------------------------------------------------
-- items
---------------------------------------------------------------------------
-- Canonical item string used for storage and every comparison:
--   item:itemID:enchantID:gem1:gem2:gem3:gem4:suffixID:uniqueID[:::::numBonusIDs:bonusID...]
-- Drops linkLevel, specializationID (changes on every spec swap), modifiers and context, so the same
-- physical item keeps the same key across level-ups and spec swaps. "0" fields are written as "".
-- Bonus ids stay at their link positions, so normalising a normalised string returns it unchanged (stored
-- strings are normalised again before every comparison).
local function SplitItemString(itemString)
    local fields = {};
    for field in (itemString .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = field;
    end
    return fields;
end

function c:NormalizeItemString(linkOrString)
    if type(linkOrString) ~= "string" or issecretvalue(linkOrString) then
        return nil;
    end
    local itemString = linkOrString:match("item[%-?%d:]+");
    if not itemString then
        return nil;
    end

    local fields = SplitItemString(itemString); -- fields[1] == "item"
    if not tonumber(fields[2]) then
        return nil;
    end

    local parts = {"item"};
    for i = 2, 9 do
        local field = fields[i];
        if not field or field == "0" then
            field = "";
        end
        parts[#parts + 1] = field;
    end

    -- fields[14] = numBonusIDs, followed by that many bonus ids
    local numBonusIds = tonumber(fields[14]);
    if numBonusIds and numBonusIds > 0 then
        local bonusIds = {};
        for i = 15, 14 + numBonusIds do
            if fields[i] and fields[i] ~= "" then
                bonusIds[#bonusIds + 1] = fields[i];
            end
        end
        if #bonusIds > 0 then
            -- fields 10..13 (linkLevel, specID, modifiers mask, context) stay empty
            parts[#parts + 1] = "";
            parts[#parts + 1] = "";
            parts[#parts + 1] = "";
            parts[#parts + 1] = "";
            parts[#parts + 1] = tostring(#bonusIds);
            for _, bonusId in ipairs(bonusIds) do
                parts[#parts + 1] = bonusId;
            end
        end
    end

    return table.concat(parts, ":");
end

function c:GetItemInfo(item)
    if item == nil then
        return nil;
    end
    return C_Item.GetItemInfo(item);
end

function c:GetItemInfoInstant(item)
    if item == nil then
        return nil;
    end
    return C_Item.GetItemInfoInstant(item);
end

function c:GetItemQualityColor(quality)
    return C_Item.GetItemQualityColor(quality);
end

function c:EquipItemByName(item, slotId)
    return C_Item.EquipItemByName(item, slotId);
end

-- Requests item data so a later GetItemInfo call returns it (GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT fire).
function c:RequestItemData(item)
    local itemId = type(item) == "number" and item or (type(item) == "string" and tonumber(item:match("item:(%-?%d+)")));
    if itemId and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemId);
    end
end

---------------------------------------------------------------------------
-- spells
---------------------------------------------------------------------------
function c:GetSpellName(spellId)
    if not spellId then
        return nil;
    end
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellId);
    end
    return GetSpellInfo and (GetSpellInfo(spellId)) or nil;
end

function c:GetSpellTexture(spellId)
    if not spellId then
        return nil;
    end
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellId);
    end
    return GetSpellTexture and GetSpellTexture(spellId) or nil;
end

-- Base spell of a talent/form override (the action bar may report the override).
function c:GetBaseSpell(spellId)
    return (C_Spell and c:SafeCall(C_Spell.GetBaseSpell, spellId)) or spellId;
end

-- Forever keeps spell ranks: true when spellId is the highest rank the player knows, nil when unknown.
function c:IsHighestSpellRank(spellId)
    if C_ActionBar and C_ActionBar.IsHighestSpellRank then
        return c:ReadState(C_ActionBar.IsHighestSpellRank, spellId);
    end
end

---------------------------------------------------------------------------
-- action bars (out of combat only: placing actions is blocked in combat)
---------------------------------------------------------------------------
-- The slots a set manages: both pages of the main bar, the four classic multibars and the stance/form pages (1-120)
-- and MultiBar5-7 (145-180). 121-144 (possess page, totem bar) and the vehicle/override pages belong to the game.
local ACTION_SLOTS, IS_ACTION_SLOT = {}, {};
for _, range in ipairs({{1, 120}, {145, 180}}) do
    for slot = range[1], range[2] do
        ACTION_SLOTS[#ACTION_SLOTS + 1] = slot;
        IS_ACTION_SLOT[slot] = true;
    end
end

function c:GetActionSlots()
    return ACTION_SLOTS;
end

function c:IsActionSlot(slot)
    return IS_ACTION_SLOT[slot] == true;
end

-- Returns true, actionType, id, subType (actionType nil: empty slot), or false when the slot cannot be read.
-- On this client a macro reports the spell or item it shows, not the macro (see c:GetActionText).
function c:GetActionInfo(slot)
    local ok, actionType, id, subType = pcall(GetActionInfo, slot);
    if not ok or issecretvalue(actionType) or issecretvalue(id) or issecretvalue(subType) then
        return false;
    end
    return true, actionType, id, subType;
end

-- The macro name of a macro slot.
function c:GetActionText(slot)
    local text = C_ActionBar and c:SafeCall(C_ActionBar.GetActionText, slot);
    if type(text) == "string" and text ~= "" then
        return text;
    end
end

-- Empties the slot (its action goes to the cursor; ClearCursor drops it).
function c:PickupAction(slot)
    PickupAction(slot);
end

-- Puts the cursor's action into the slot (the slot's old action goes to the cursor).
function c:PlaceAction(slot)
    PlaceAction(slot);
end

-- "spell", "item", "macro", ... for whatever the cursor holds, nil when it is empty.
function c:GetCursorType()
    local ok, kind = pcall(GetCursorInfo);
    if ok and not issecretvalue(kind) then
        return kind;
    end
end

function c:PickupSpell(spellId)
    pcall(C_Spell.PickupSpell, spellId);
end

function c:PickupItem(itemId)
    pcall(C_Item.PickupItem, itemId);
end

function c:GetItemNameById(itemId)
    return C_Item.GetItemNameByID and c:SafeCall(C_Item.GetItemNameByID, itemId);
end

-- Account macros 1..MAX_ACCOUNT_MACROS, then the character's.
function c:GetMacroIndexRange()
    return (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 30);
end

-- name, body of a macro, or nil for an unused index
function c:GetMacroInfo(index)
    local ok, name, _, body = pcall(GetMacroInfo, index);
    if ok and type(name) == "string" and not issecretvalue(name) then
        return name, (not issecretvalue(body) and body) or nil;
    end
end

function c:PickupMacro(index)
    pcall(PickupMacro, index);
end

-- The action bar's id for the "summon random favourite mount" button.
local RANDOM_FAVORITE_MOUNT = 268435455;

-- The mount journal picks up by its displayed (filtered) list; a mount the filters hide falls back to its spell.
function c:PickupMount(mountId)
    local journal = C_MountJournal;
    if not journal then
        return;
    end
    if mountId == RANDOM_FAVORITE_MOUNT then
        pcall(journal.Pickup, 0);
        return;
    end
    for index = 1, c:SafeCall(journal.GetNumDisplayedMounts) or 0 do
        if c:SafeCall(journal.GetDisplayedMountID, index) == mountId then
            pcall(journal.Pickup, index);
            return;
        end
    end
    local ok, _, spellId = pcall(journal.GetMountInfoByID, mountId);
    if ok and type(spellId) == "number" and not issecretvalue(spellId) then
        c:PickupSpell(spellId);
    end
end

function c:GetMountName(mountId)
    return C_MountJournal and c:SafeCall(C_MountJournal.GetMountInfoByID, mountId);
end

function c:PickupPet(petGUID)
    if C_PetJournal and C_PetJournal.PickupPet then
        pcall(C_PetJournal.PickupPet, petGUID);
    end
end

function c:PickupEquipmentSet(name)
    if C_EquipmentSet then
        local setId = c:SafeCall(C_EquipmentSet.GetEquipmentSetID, name);
        if setId then
            pcall(C_EquipmentSet.PickupEquipmentSet, setId);
        end
    end
end

-- The player's spell book: highest[name] = spell id of the highest known rank, flyouts[flyoutId] = book index.
function c:ReadSpellBook()
    local book = {highest = {}, flyouts = {}};
    local spellBook, itemTypes = C_SpellBook, Enum and Enum.SpellBookItemType;
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player;
    if not spellBook or not itemTypes or not bank then
        return book;
    end
    for line = 1, c:SafeCall(spellBook.GetNumSpellBookSkillLines) or 0 do
        local lineInfo = c:SafeCall(spellBook.GetSpellBookSkillLineInfo, line);
        if type(lineInfo) == "table" then
            local first = (lineInfo.itemIndexOffset or 0) + 1;
            for index = first, first + (lineInfo.numSpellBookItems or 0) - 1 do
                local info = c:SafeCall(spellBook.GetSpellBookItemInfo, index, bank);
                if type(info) == "table" then
                    if info.itemType == itemTypes.Flyout then
                        book.flyouts[info.actionID] = index;
                    elseif info.itemType == itemTypes.Spell and info.name and c:IsHighestSpellRank(info.actionID) then
                        book.highest[info.name] = info.actionID;
                    end
                end
            end
        end
    end
    return book;
end

function c:PickupSpellBookItem(index)
    pcall(C_SpellBook.PickupSpellBookItem, index, Enum.SpellBookSpellBank.Player);
end

---------------------------------------------------------------------------
-- shapeshift forms / stances / paladin auras (stance bar; no aura or combat-log reading)
---------------------------------------------------------------------------
-- Returns the spell id of the active stance-bar entry, or nil (no form, unknown, or secret).
function c:GetActiveShapeshiftSpellId()
    local index = c:SafeCall(GetShapeshiftForm);
    if not index or index == 0 then
        return nil;
    end
    local ok, _, active, _, spellId = pcall(GetShapeshiftFormInfo, index);
    if not ok or issecretvalue(spellId) then
        return nil;
    end
    return spellId;
end

---------------------------------------------------------------------------
-- specs (Forever has two spec groups, like WotLK dual spec)
---------------------------------------------------------------------------
function c:GetActiveSpecGroup()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        return c:SafeCall(C_SpecializationInfo.GetActiveSpecGroup);
    end
    return c:SafeCall(GetActiveTalentGroup);
end

function c:GetNumSpecGroups()
    return c:SafeCall(GetNumSpecGroups) or c:SafeCall(GetNumTalentGroups) or 1;
end

---------------------------------------------------------------------------
-- instances
---------------------------------------------------------------------------
-- "party" (dungeon), "raid", "pvp" (battleground), ... or "none" outside; nil when unknown.
function c:GetInstanceType()
    return c:SafeCall(function()
        return (select(2, IsInInstance()));
    end);
end

---------------------------------------------------------------------------
-- professions
---------------------------------------------------------------------------
-- Skill line id of the profession in the open profession window; false for someone else's (a linked or guild
-- profession), nil when not known (yet).
function c:GetOpenProfession()
    local api = C_TradeSkillUI;
    if not api then
        return nil;
    end
    if c:ReadState(api.IsTradeSkillLinked) or c:ReadState(api.IsTradeSkillGuild) or
        c:ReadState(api.IsTradeSkillGuildMember) then
        return false;
    end
    -- as Blizzard's Professions.GetEffectiveSkillLineID: 0 while there is none
    local function ReadSkillLine(fn, field)
        return c:SafeCall(function()
            local skillLineId = fn()[field];
            return type(skillLineId) == "number" and skillLineId ~= 0 and skillLineId or nil;
        end);
    end
    return ReadSkillLine(api.GetChildProfessionInfo, "parentProfessionID") or
               ReadSkillLine(api.GetBaseProfessionInfo, "professionID") or
               ReadSkillLine(api.GetChildProfessionInfo, "professionID");
end

local function CollectCraftingProfessions(...)
    local professions = {};
    for i = 1, select("#", ...) do
        local index = select(i, ...);
        local ok, name, _, _, _, _, spellOffset, skillLineId = pcall(GetProfessionInfo, index);
        if index and ok and name and skillLineId and not issecretvalue(name) and not issecretvalue(skillLineId) then
            -- gathering professions have no window (Blizzard's profession tabs ask the same way)
            local spell = c:SafeCall(C_SpellBook.GetSpellBookItemInfo, (spellOffset or 0) + 1,
                Enum.SpellBookSpellBank.Player);
            local spellId = spell and spell.spellID;
            if spellId and c:ReadState(C_TradeSkillUI.CanTradeSkillShowCraftingUI, spellId) ~= false then
                table.insert(professions, {
                    name = name,
                    skillLineId = skillLineId
                });
            end
        end
    end
    return professions;
end

-- The character's professions that have a window: a list of {name, skillLineId}.
function c:GetCraftingProfessions()
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" or not C_TradeSkillUI then
        return {};
    end
    return CollectCraftingProfessions(GetProfessions());
end

---------------------------------------------------------------------------
-- containers
---------------------------------------------------------------------------
c.BACKPACK_CONTAINER = (Enum and Enum.BagIndex and Enum.BagIndex.Backpack) or 0;

-- Returns the same values as the legacy global GetContainerItemInfo, or nothing for an empty slot.
function c:GetContainerItemInfo(bagId, slotId)
    local info = C_Container.GetContainerItemInfo(bagId, slotId);
    if not info then
        return nil;
    end
    return info.iconFileID, info.stackCount, info.isLocked, info.quality, info.isReadable, info.hasLoot,
        info.hyperlink, info.isFiltered, info.hasNoValue, info.itemID, info.isBound;
end

function c:GetContainerItemLink(bagId, slotId)
    return C_Container.GetContainerItemLink(bagId, slotId);
end

function c:GetContainerNumSlots(bagId)
    return C_Container.GetContainerNumSlots(bagId) or 0;
end

-- Returns numFree, bagFamily (0 = generic bag that may hold gear).
function c:GetContainerNumFreeSlots(bagId)
    return C_Container.GetContainerNumFreeSlots(bagId);
end

function c:PickupContainerItem(bagId, slotId)
    return C_Container.PickupContainerItem(bagId, slotId);
end

function c:ContainerIDToInventoryID(bagId)
    return C_Container.ContainerIDToInventoryID(bagId);
end

-- True when the bag accepts any item (excludes quivers, ammo pouches, soul bags, reagent bag, keyring).
function c:IsGenericBag(bagId)
    local _, bagFamily = C_Container.GetContainerNumFreeSlots(bagId);
    return bagFamily == 0;
end

-- Player bags that may hold gear: backpack plus the equipped bags. Keyring and reagent bag are excluded.
function c:GetBagIds()
    local ids = {c.BACKPACK_CONTAINER};
    for bagId = 1, NUM_BAG_SLOTS or 4 do
        ids[#ids + 1] = bagId;
    end
    return ids;
end

-- Bank state is tracked from BANKFRAME_OPENED / BANKFRAME_CLOSED (see main).
function c:SetBankOpen(value)
    c.bankOpen = value and true or false;
end

function c:IsAtBank()
    if not c.bankOpen then
        return false;
    end
    if C_Bank and C_Bank.CanUseBank and Enum and Enum.BankType then
        local canUse = c:SafeCall(C_Bank.CanUseBank, Enum.BankType.Character);
        if canUse == false then
            return false;
        end
    end
    return true;
end

-- Character bank tab container ids (purchased tabs), only while the bank is open. Account (warband) tabs are not used.
function c:GetBankBagIds()
    local ids = {};
    if not c:IsAtBank() then
        return ids;
    end
    if C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType then
        local tabIds = c:SafeCall(C_Bank.FetchPurchasedBankTabIDs, Enum.BankType.Character);
        if type(tabIds) == "table" then
            for _, bagId in ipairs(tabIds) do
                ids[#ids + 1] = bagId;
            end
        end
    end
    return ids;
end

-- First free slot in the given containers that may hold gear. Returns bagId, slotId or nil.
function c:FindFreeContainerSlot(bagIds, preferredBagId)
    local function FreeSlotIn(bagId)
        if not c:IsGenericBag(bagId) then
            return nil;
        end
        local freeSlots = C_Container.GetContainerFreeSlots(bagId);
        if freeSlots and freeSlots[1] then
            return freeSlots[1];
        end
        return nil;
    end

    if preferredBagId then
        for _, bagId in ipairs(bagIds) do
            if bagId == preferredBagId then
                local slotId = FreeSlotIn(bagId);
                if slotId then
                    return bagId, slotId;
                end
            end
        end
    end
    for _, bagId in ipairs(bagIds) do
        local slotId = FreeSlotIn(bagId);
        if slotId then
            return bagId, slotId;
        end
    end
    return nil;
end

---------------------------------------------------------------------------
-- merchant (sell guard)
---------------------------------------------------------------------------
-- The buyback list has no C_ API on Forever; Blizzard's MerchantFrame uses these globals. Index 1 is the oldest entry,
-- GetNumBuybackItems() the newest.
function c:GetNumBuybackItems()
    return c:SafeCall(GetNumBuybackItems) or 0;
end

function c:GetBuybackItemLink(index)
    return c:SafeCall(GetBuybackItemLink, index);
end

function c:BuybackItem(index)
    return BuybackItem(index);
end

-- Sells a bag item, only meant while a merchant is open (anywhere else UseContainerItem uses, equips or banks it).
function c:SellContainerItem(bagId, slotId)
    return C_Container.UseContainerItem(bagId, slotId);
end

-- True when a right-click at a merchant offers a refund for the bag item instead of selling it
-- (ContainerFrame_GetExtendedPriceString).
function c:IsRefundableContainerItem(bagId, slotId)
    local info = C_Container.GetContainerItemPurchaseInfo and
        c:SafeCall(C_Container.GetContainerItemPurchaseInfo, bagId, slotId, false);
    if type(info) ~= "table" then
        return false;
    end
    local ok, refundable = pcall(function()
        return info.refundSeconds ~= nil and
            ((info.money or 0) > 0 or (info.itemCount or 0) > 0 or (info.currencyCount or 0) > 0);
    end);
    return ok and refundable == true;
end

---------------------------------------------------------------------------
-- cursor and item GUIDs (delete guard)
---------------------------------------------------------------------------
-- True while a spell waits for the item it is cast on (Disenchant, an enchant, a sharpening stone): picking an item up
-- then casts the spell on it.
function c:IsSpellTargetingItem()
    return c:ReadState(SpellCanTargetItem) == true or c:ReadState(SpellCanTargetItemID) == true;
end

function c:GetItemLinkByGUID(itemGUID)
    if not itemGUID or not C_Item.GetItemLinkByGUID then
        return nil;
    end
    return c:SafeCall(C_Item.GetItemLinkByGUID, itemGUID);
end

-- Link of the item on the cursor, or nil.
function c:GetCursorItemLink()
    local location = C_Cursor and C_Cursor.GetCursorItem and c:SafeCall(C_Cursor.GetCursorItem);
    if location and c:ReadState(C_Item.DoesItemExist, location) then
        local link = c:SafeCall(C_Item.GetItemLink, location);
        if link then
            return link;
        end
    end
    local ok, kind, _, link = pcall(GetCursorInfo);
    if ok and kind == "item" and not issecretvalue(link) then
        return link;
    end
    return nil;
end

---------------------------------------------------------------------------
-- add-ons, settings, tooltips
---------------------------------------------------------------------------
function c:GetAddOnInfo(nameOrIndex)
    return C_AddOns.GetAddOnInfo(nameOrIndex);
end

function c:IsAddOnLoaded(name)
    return C_AddOns.IsAddOnLoaded(name);
end

function c:GetAddOnMetadata(field)
    return C_AddOns.GetAddOnMetadata(c.addonName, field);
end

-- Registers a canvas panel in the game's Settings window. Returns the category.
function c:RegisterSettingsPanel(frame, title)
    local category = Settings.RegisterCanvasLayoutCategory(frame, title);
    Settings.RegisterAddOnCategory(category);
    c.settingsCategory = category;
    return category;
end

function c:OpenSettingsPanel()
    if InCombatLockdown() then
        return false;
    end
    if c.settingsCategory then
        Settings.OpenToCategory(c.settingsCategory:GetID());
        return true;
    end
    return false;
end

-- Calls fn(tooltip, data) after an item tooltip is built (replaces OnTooltipSetItem).
function c:AddItemTooltipPostCall(fn)
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn);
        return true;
    end
    return false;
end

local function GetItemGUIDAt(itemLocation)
    if itemLocation and C_Item and c:SafeCall(C_Item.DoesItemExist, itemLocation) then
        return c:SafeCall(C_Item.GetItemGUID, itemLocation);
    end
end

-- Blizzard's stat-change lines ("If you replace this item ...") for putting an item into slotId instead of the one
-- worn there. The item is an ItemLocation (bag or equipment slot), else its link. pairedSlotId: a second worn item
-- that is lost too (the off hand under a two-hander), as Blizzard's WithBothHands comparison. nil: nothing to list.
function c:GetItemComparisonDelta(slotId, itemLocation, itemLink, pairedSlotId)
    local api = C_TooltipComparison and C_TooltipComparison.GetItemComparisonDelta;
    if not api or not ItemLocation then
        return nil;
    end
    local equippedGUID = GetItemGUIDAt(ItemLocation:CreateFromEquipmentSlot(slotId));
    local itemGUID = GetItemGUIDAt(itemLocation);
    local item = (itemGUID and {guid = itemGUID}) or (itemLink and {hyperlink = itemLink});
    if not equippedGUID or not item then
        return nil;
    end
    local pairedGUID = pairedSlotId and GetItemGUIDAt(ItemLocation:CreateFromEquipmentSlot(pairedSlotId));
    local delta;
    if pairedGUID then
        delta = c:SafeCall(api, item, {guid = equippedGUID}, {guid = pairedGUID}, false);
    else
        delta = c:SafeCall(api, item, {guid = equippedGUID});
    end
    if type(delta) == "table" and #delta > 0 then
        return delta;
    end
end

---------------------------------------------------------------------------
-- frames
---------------------------------------------------------------------------
function c:ClearPushedTexture(frame)
    if frame.ClearPushedTexture then
        frame:ClearPushedTexture();
    else
        frame:SetPushedTexture(nil);
    end
end
