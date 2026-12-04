-- scope stuff
gearquipper = gearquipper or {};
local c = gearquipper;

-- Action bars per set (v54's action slots), opt-in per set. A set with the option saves what is on the action bars
-- and puts it back when it is equipped, also after a spec change. A saved action, or VALUE_NONE for an empty slot:
--   {t = "spell", id = base spell id, name = spell name, max = true when it was the highest rank the player knew}
--   {t = "item", id = item id}
--   {t = "macro", name = macro name, body = macro text (nil when several macros had that name)}
--   {t = "mount", id = mount id}, {t = "pet", id = pet GUID}, {t = "flyout", id = flyout id}
--   {t = "equipmentset", name = equipment set name}
--   {t = "other", kind = action type}: never placed; a slot that holds one is never cleared or overwritten either
--   (pet spells, companions, outfits: GearQuipper could not put them back)
-- A spell saved at its highest rank follows the player's training (the highest known rank is placed).

-- Auto-save: the player's own changes to the current set's bars are saved after a short pause. Changes to many slots at
-- once (spec swap, the game reloading the bars, another add-on's profile) and the bars around a spec change or a
-- loading screen are never saved.
local SAVE_DELAY, SAVE_MAX_WAIT = 0.5, 3;
local MASS_CHANGE_SLOTS = 6;
local SPEC_CHANGE_QUIET, SPEC_CHANGE_LEAD = 3, 1;
local LOGIN_QUIET = 5;
-- After a spec change the server swaps in the new spec's bars; a set's bars go on once that has settled.
local SETTLE_AFTER_SPEC_CHANGE, SETTLE_QUIET, SETTLE_MAX_WAIT, SETTLE_POLL = 1, 0.5, 5, 0.1;
local SPEC_CHANGE_RECENT = 10;

local placing = false;
local batch, batchToken = nil, 0;
local lastSpecChange, lastBarEvent, quietUntil = -math.huge, -math.huge, -math.huge;
local reapplyAfterCombat;
-- saved actions the game could not pick up this session (an unlearned spell, a deleted macro): named in chat once,
-- ignored when matching so they never hold a switch back in combat; placed again whenever the set is put on
local unplaceable = setmetatable({}, {__mode = "k"});

----- [ reading ] -----

-- Per operation caches: the spell book and the macros by name.
local function NewContext()
    return {};
end

local function GetBook(ctx)
    ctx.book = ctx.book or c:ReadSpellBook();
    return ctx.book;
end

-- name -> {{index, body}, ...}
local function GetMacros(ctx)
    if not ctx.macros then
        ctx.macros = {};
        for index = 1, c:GetMacroIndexRange() do
            local name, body = c:GetMacroInfo(index);
            if name then
                ctx.macros[name] = ctx.macros[name] or {};
                table.insert(ctx.macros[name], {index = index, body = body});
            end
        end
    end
    return ctx.macros;
end

-- What the slot holds as a saved action (VALUE_NONE: empty), or nil when it cannot be read.
local function ReadSlot(slot, ctx)
    local known, actionType, id, subType = c:GetActionInfo(slot);
    if not known then
        return nil;
    end
    if actionType == nil then
        return c.VALUE_NONE;
    end
    if actionType == "spell" and type(id) == "number" and subType ~= "pet" and subType ~= "assistedcombat" then
        local base = c:GetBaseSpell(id);
        return {t = "spell", id = base, name = c:GetSpellName(base), max = c:IsHighestSpellRank(base) or nil};
    elseif actionType == "item" and type(id) == "number" then
        return {t = "item", id = id};
    elseif actionType == "macro" then
        local name = c:GetActionText(slot);
        if name then
            local macros = GetMacros(ctx)[name];
            return {t = "macro", name = name, body = (macros and #macros == 1 and macros[1].body) or nil};
        end
    elseif actionType == "summonmount" and id then
        return {t = "mount", id = id};
    elseif actionType == "summonpet" and id then
        return {t = "pet", id = id};
    elseif actionType == "flyout" and id then
        return {t = "flyout", id = id};
    elseif actionType == "equipmentset" and id then
        return {t = "equipmentset", name = id};
    end
    return {t = "other", kind = tostring(actionType)};
end

-- the spell id a saved spell stands for now: a highest-rank spell is the highest rank known today
local function SpellTarget(saved, ctx)
    if saved.max and saved.name then
        return GetBook(ctx).highest[saved.name] or saved.id;
    end
    return saved.id;
end

-- true when the live action already is the saved one, or when the slot is left alone ("other" on either side)
local function IsPlaced(live, saved, ctx)
    if (live ~= c.VALUE_NONE and live.t == "other") or (saved ~= c.VALUE_NONE and saved.t == "other") then
        return true;
    end
    if live == c.VALUE_NONE or saved == c.VALUE_NONE then
        return live == saved;
    end
    if live.t ~= saved.t then
        return false;
    end
    if saved.t == "spell" then
        return live.id == SpellTarget(saved, ctx) or
                   (saved.max and live.max and live.name ~= nil and live.name == saved.name);
    elseif saved.t == "macro" then
        -- the bar cannot tell two macros of one name apart, and an edited macro is still the same macro
        return live.name == saved.name;
    elseif saved.t == "equipmentset" then
        return live.name == saved.name;
    end
    return live.id == saved.id;
end

local function FindMacroIndex(saved, ctx)
    local macros = GetMacros(ctx)[saved.name];
    if not macros then
        return nil;
    end
    if saved.body then
        for _, macro in ipairs(macros) do
            if macro.body == saved.body then
                return macro.index;
            end
        end
    end
    -- the body was edited, or was not saved: only an unambiguous name
    if #macros == 1 then
        return macros[1].index;
    end
end

-- Puts the saved action on the cursor; false when the game has nothing to pick up (unknown spell, deleted macro).
local function PickupSaved(saved, ctx)
    if saved.t == "spell" then
        c:PickupSpell(SpellTarget(saved, ctx));
    elseif saved.t == "item" then
        c:PickupItem(saved.id);
    elseif saved.t == "macro" then
        local index = FindMacroIndex(saved, ctx);
        if index then
            c:PickupMacro(index);
        end
    elseif saved.t == "mount" then
        c:PickupMount(saved.id);
    elseif saved.t == "pet" then
        c:PickupPet(saved.id);
    elseif saved.t == "flyout" then
        local index = GetBook(ctx).flyouts[saved.id];
        if index then
            c:PickupSpellBookItem(index);
        end
    elseif saved.t == "equipmentset" then
        c:PickupEquipmentSet(saved.name);
    end
    return c:GetCursorType() ~= nil;
end

local function Describe(saved)
    if saved == c.VALUE_NONE then
        return EMPTY or c:GetText("empty");
    elseif saved.t == "spell" then
        return saved.name or c:GetSpellName(saved.id) or ("spell " .. tostring(saved.id));
    elseif saved.t == "item" then
        return c:GetItemNameById(saved.id) or ("item " .. tostring(saved.id));
    elseif saved.t == "macro" then
        return c:GetText("Macro \"%s\"", saved.name);
    elseif saved.t == "mount" then
        return c:GetMountName(saved.id) or c:GetText("mount");
    elseif saved.t == "pet" then
        return c:GetText("pet");
    elseif saved.t == "flyout" then
        return c:GetText("flyout");
    elseif saved.t == "equipmentset" then
        return saved.name;
    end
    return tostring(saved.kind);
end

----- [ saving ] -----

-- stores the live action of the slot when it differs; true when it did
local function StoreSlot(setName, slot, live)
    local bars = c:LoadActionBars(setName);
    if bars and c:Equals(bars[slot], live) then
        return false;
    end
    c:SaveActionBar(setName, slot, live);
    return true;
end

-- Saves every action slot into the set; returns the number of slots that changed.
function c:SaveActionBars(setName, notifyInChat)
    c:DebugPrint("SaveActionBars", setName);
    if not setName then
        return 0;
    end
    local ctx, changed = NewContext(), 0;
    for _, slot in ipairs(c:GetActionSlots()) do
        local live = ReadSlot(slot, ctx);
        if live ~= nil and StoreSlot(setName, slot, live) then
            changed = changed + 1;
        end
    end
    if changed > 0 and notifyInChat ~= false then
        c:NotifyInChat(c:GetText("<%s> Saved action bars.", setName));
    end
    return changed;
end

-- True when the bars show the set's saved actions. strict: a slot that cannot be read counts as different.
function c:ActionBarsMatch(setName, strict)
    local bars = c:LoadActionBars(setName);
    if not bars then
        return true;
    end
    local ctx = NewContext();
    for _, slot in ipairs(c:GetActionSlots()) do
        local saved = bars[slot];
        if saved ~= nil and not unplaceable[saved] then
            local live = ReadSlot(slot, ctx);
            if live == nil then
                if strict then
                    return false;
                end
            elseif not IsPlaced(live, saved, ctx) then
                return false;
            end
        end
    end
    return true;
end

function c:SetHasActionBars(setName)
    return c:LoadActionBarsOption(setName) and c:LoadActionBars(setName) ~= nil;
end

----- [ placing ] -----

-- returns the newly unplaceable actions
local function PlaceAll(bars)
    local ctx, failed = NewContext(), {};
    for _, slot in ipairs(c:GetActionSlots()) do
        local saved = bars[slot];
        if saved ~= nil then
            local live = ReadSlot(slot, ctx);
            if live ~= nil and not IsPlaced(live, saved, ctx) then
                if saved == c.VALUE_NONE then
                    c:PickupAction(slot);
                elseif PickupSaved(saved, ctx) then
                    c:PlaceAction(slot);
                    unplaceable[saved] = nil;
                elseif not unplaceable[saved] then
                    -- leave the slot as it is
                    unplaceable[saved] = true;
                    table.insert(failed, Describe(saved));
                end
                ClearCursor();
            end
        end
    end
    return failed;
end

-- Puts the set's saved actions on the bars (only the slots that differ). Returns false when combat stopped it (in
-- combat only bars that already match count as done), else true; actions the game could not pick up are named in chat
-- once and their slots left as they are.
function c:ApplyActionBars(setName)
    local bars = c:SetHasActionBars(setName) and c:LoadActionBars(setName);
    if not bars then
        return true;
    end
    if c:IsInCombat() then
        return c:ActionBarsMatch(setName, true);
    end
    ClearCursor();
    placing = true;
    local ok, failed = pcall(PlaceAll, bars);
    placing = false;
    if not ok then
        error(failed, 0);
    end
    if #failed > 0 then
        c:Println(c:GetText("Action bars of \"%s\": could not place %s.", setName, table.concat(failed, ", ")));
    end
    return true;
end

-- Runs callback once the bars have settled after a recent spec change (at once otherwise).
function c:WhenActionBarsSettled(callback)
    if GetTime() - lastSpecChange > SPEC_CHANGE_RECENT then
        callback();
        return;
    end
    local deadline = GetTime() + SETTLE_MAX_WAIT;
    local function Check()
        local now = GetTime();
        if now >= deadline or (now - lastSpecChange >= SETTLE_AFTER_SPEC_CHANGE and now - lastBarEvent >= SETTLE_QUIET) then
            callback();
        else
            C_Timer.After(SETTLE_POLL, Check);
        end
    end
    Check();
end

local REAPPLY_SWITCH_WAIT, REAPPLY_SWITCH_TRIES = 0.5, 10;
local reapplyPending = false;

local function ReapplyCurrent(triesLeft)
    local setName = c:LoadCurrentSetName();
    if not c:SetHasActionBars(setName) then
        return;
    end
    if c:IsSwitching() or c:IsSwitchQueued() or c:IsTalentChangePending() or c:GetCursorType() ~= nil then
        -- A switch decides the bars (e.g. the spec's own set, also one still waiting for a cast to end); the set it
        -- leaves current gets its bars after it. Whatever the player holds on the cursor is never dropped.
        if triesLeft > 0 then
            C_Timer.After(REAPPLY_SWITCH_WAIT, function()
                ReapplyCurrent(triesLeft - 1);
            end);
        end
        return;
    end
    if not c:ApplyActionBars(setName) then
        reapplyAfterCombat = true;
    end
end

-- The current set's bars after a spec change (they follow the set, not the spec): once the game's bar swap has settled.
function c:ReapplyActionBars()
    if reapplyPending or not c:SetHasActionBars(c:LoadCurrentSetName()) then
        return;
    end
    reapplyPending = true;
    c:WhenActionBarsSettled(function()
        reapplyPending = false;
        ReapplyCurrent(REAPPLY_SWITCH_TRIES);
    end);
end

----- [ the set option ] -----

-- Ticking the option saves the current bars into a set that has none; the worn set with different saved bars asks
-- whether to save or load them, and the option goes on with the answer.
function c:SetActionBarsEnabled(setName, enabled)
    if not setName or setName == c.KEYWORD_PREVIOUSEQUIPMENT then
        return;
    end
    if enabled and c:LoadActionBars(setName) and setName == c:LoadCurrentSetName() and
        not c:ActionBarsMatch(setName) then
        c:ShowActionBarsDialog(setName);
        return;
    end
    c:SaveActionBarsOption(setName, enabled);
    if enabled and not c:LoadActionBars(setName) then
        c:SaveActionBars(setName);
    end
    c:RefreshSetList(true);
end

-- The dialog's Save (keep the bars as they are) or Load (put the set's bars on). A set that is no longer worn (the
-- player switched while the dialog was open) only gets the option: its saved bars come with its next switch.
function c:AnswerActionBarsDialog(setName, load)
    if not c:LoadActionBars(setName) then
        return; -- the set was removed
    end
    c:SaveActionBarsOption(setName, true);
    if setName == c:LoadCurrentSetName() and not c:IsSwitching() then
        if not load then
            c:SaveActionBars(setName);
        elseif not c:ApplyActionBars(setName) then
            reapplyAfterCombat = true;
            c:Println(c:GetText("Action bars of \"%s\" are loaded once combat is over.", setName));
        end
    end
    c:RefreshSetList(true);
end

----- [ auto-save ] -----

local function FlushBatch()
    local pending = batch;
    batch = nil;
    if not pending or pending.mass or lastSpecChange >= pending.first - SPEC_CHANGE_LEAD or c:IsSwitching() then
        return;
    end
    local setName = c:LoadCurrentSetName();
    if not c:SetHasActionBars(setName) or c:IsSetQueued(setName) or
        not c:SaveConditionsMet(c.OPT_SAVECHANGES_ACTIONBARS) then
        return;
    end
    local ctx = NewContext();
    for _, slot in ipairs(c:GetActionSlots()) do
        if pending.slots[slot] then
            local live = ReadSlot(slot, ctx);
            if live ~= nil and StoreSlot(setName, slot, live) then
                c:NotifyInChat(c:GetText("<%s> Saved action slot %s: %s", setName, slot, Describe(live)));
            end
        end
    end
end

-- Changes made before a switch belong to the set that was current.
function c:FlushActionBarChanges()
    batchToken = batchToken + 1;
    FlushBatch();
end

local function ScheduleFlush(token)
    C_Timer.After(SAVE_DELAY, function()
        if token ~= batchToken or not batch then
            return;
        end
        local now = GetTime();
        if now - batch.last >= SAVE_DELAY or now - batch.first >= SAVE_MAX_WAIT then
            FlushBatch();
        else
            ScheduleFlush(token);
        end
    end);
end

local function SlotChanged(slot)
    if placing then
        return;
    end
    lastBarEvent = GetTime();
    if GetTime() - lastSpecChange <= SPEC_CHANGE_QUIET then
        -- the server's bar swap, possibly later than the settle wait: the worn set's bars go back on after it
        c:ReapplyActionBars();
        return;
    end
    if c:IsSwitching() or GetTime() < quietUntil then
        return;
    end
    slot = not c:IsSecret(slot) and tonumber(slot);
    if not batch then
        batchToken = batchToken + 1;
        batch = {slots = {}, count = 0, first = GetTime()};
        ScheduleFlush(batchToken);
    end
    batch.last = GetTime();
    if not slot or slot == 0 then
        -- "every slot changed"
        batch.mass = true;
    elseif c:IsActionSlot(slot) and not batch.slots[slot] then
        batch.slots[slot] = true;
        batch.count = batch.count + 1;
        batch.mass = batch.mass or batch.count > MASS_CHANGE_SLOTS;
    end
end

-- ACTIVE_TALENT_GROUP_CHANGED: the server swaps the bars now
function c:NoteSpecGroupChange()
    lastSpecChange = GetTime();
    quietUntil = math.max(quietUntil, lastSpecChange + SPEC_CHANGE_QUIET);
    batch = nil;
end

local eventFrame = CreateFrame("Frame");
eventFrame:RegisterEvent("ACTIONBAR_SLOT_CHANGED");
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD");
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED");
eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if not c.initFinished then
        return;
    end
    if event == "ACTIONBAR_SLOT_CHANGED" then
        SlotChanged(arg1);
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- the game (re)loads the bars around a loading screen
        quietUntil = math.max(quietUntil, GetTime() + LOGIN_QUIET);
        batch = nil;
    elseif event == "PLAYER_REGEN_ENABLED" and reapplyAfterCombat then
        reapplyAfterCombat = nil;
        c:ReapplyActionBars();
    end
end);
