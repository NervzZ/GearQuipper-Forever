-- (ag) "[Previous equipment]" / $PREVIOUSEQUIPMENT: exactly the gear worn before the last switch, on an event the gear worn
-- before that event's counterpart. Items put on by hand count, and nothing else changes. Up to 1.4.0 it put on the item
-- last equipped by hand in every slot (reported on CurseForge: dismounting mixed the items of several sets).
local variants = {};
local function variant(name, run, extra)
    local entry = {
        name = name,
        setup = function(H)
            H.defineItem({key = "hat", name = "Fishing Hat", equipLoc = "INVTYPE_HEAD", quality = 2});
            H.defineItem({key = "pole", name = "Fishing Pole", equipLoc = "INVTYPE_2HWEAPON", quality = 2});
            H.defineItem({key = "waders", name = "Waders", equipLoc = "INVTYPE_FEET", quality = 2});
            H.give("hat");
            H.give("pole");
            H.give("waders");
            H.learnProfession("enchanting");
            H.learnProfession("herbalism");
            H.learnProfession("cooking");
        end,
        run = function(H, gq)
            local ev = H.include("helpers/gq_events.lua");
            ev.prepare(gq);
            ev.previous = gq.KEYWORD_PREVIOUSEQUIPMENT;
            -- both events of a pair, the second one with [Previous equipment]
            ev.pair = function(enterEvent, leaveEvent, setName, subType, ticks)
                ev.bind(gq, enterEvent, setName, subType, ticks);
                ev.bind(gq, leaveEvent, ev.previous, subType, ticks);
            end;
            run(H, gq, ev);
            H.assertCursorEmpty();
            H.assertNoUiErrors();
        end
    };
    for key, value in pairs(extra or {}) do
        entry[key] = value;
    end
    variants[#variants + 1] = entry;
end

-- the World set's items with some slots changed (false: empty)
local function gear(H, changes)
    local result = {};
    for slot, itemKey in pairs(H.SET_A) do
        result[slot] = itemKey;
    end
    for slot, itemKey in pairs(changes or {}) do
        result[slot] = itemKey or nil;
    end
    return result;
end

-- fishing gear by hand: the pole is a two-hander, so the shield goes into the bags
local FISHING = {[1] = "hat", [8] = "waders", [16] = "pole", [17] = false};
local function goFishing(H)
    H.playerEquip("hat", 1);
    H.playerEquip("waders", 8);
    H.playerEquip("pole", 16);
    H.advance(0.5);
    H.assertWearing(gear(H, FISHING), "fishing gear by hand");
end

-- a partial set of some slots, built from DPS items
local function savePartial(H, gq, name, items)
    for slot, itemKey in pairs(items) do
        H.playerEquip(itemKey, slot);
    end
    H.advance(0.5);
    gq:SaveSet(name, false);
    gq:SavePartialOption(name, true);
    for slot = 0, 19 do
        gq:SaveSlotState(slot, items[slot] ~= nil, false, name);
    end
    H.switchTo(gq, "DPS");
    H.switchTo(gq, "World");
    H.assertWearing(H.SET_A, name .. " saved");
end

local function assertNames(H, gq, current, previous, msg)
    H.assertEq(tostring(gq:LoadCurrentSetName()) .. "/" .. tostring(gq:LoadPreviousSetName()), current .. "/" .. previous,
        msg .. ": current / previous set");
    H.assertFalse(gq:IsSwitching() or gq:IsSwitchQueued(), msg .. ": nothing left to do");
end

-- the report: a partial riding set, fishing gear put on by hand over the current set
variant("mounted over hand-worn gear", function(H, gq, ev)
    savePartial(H, gq, "Ride", {[8] = "feetB", [10] = "handsB", [13] = "trinketC"});
    ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
    goFishing(H);
    local total = H.totalItems();
    for round = 1, 2 do
        H.setMounted(true);
        H.advance(3);
        H.assertWearing(gear(H, {[1] = "hat", [8] = "feetB", [10] = "handsB", [13] = "trinketC", [16] = "pole",
            [17] = false}), "mounted " .. round);
        H.setMounted(false);
        H.advance(3);
        H.assertWearing(gear(H, FISHING), "dismounted " .. round);
        assertNames(H, gq, "World", "DPS", "dismounted " .. round);
    end
    -- nothing by hand: the set
    H.switchTo(gq, "World");
    H.setMounted(true);
    H.advance(3);
    H.setMounted(false);
    H.advance(3);
    H.assertWearing(H.SET_A, "without gear by hand");
    H.assertTotalItems(total);
    -- by hand while mounted: not what was worn before mounting
    H.setMounted(true);
    H.advance(3);
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setMounted(false);
    H.advance(3);
    H.assertWearing(H.SET_A, "changed by hand while mounted");
end);

-- /gq switch $PREVIOUSEQUIPMENT: back and forth, and which set the gear belongs to
variant("by command", function(H, gq, ev)
    local function goBack()
        H.slash("/gq switch $PREVIOUSEQUIPMENT");
        H.advance(3);
    end
    goFishing(H);
    H.switchTo(gq, "DPS");
    H.assertWearing(H.SET_B, "DPS");
    goBack();
    H.assertWearing(gear(H, FISHING), "back to the gear by hand");
    assertNames(H, gq, "World", "DPS", "back");
    goBack();
    H.assertWearing(H.SET_B, "and forth");
    assertNames(H, gq, "DPS", "World", "forth");
    -- by hand after the switch does not count, and a switch that changes nothing is none
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.playerEquip("headB", 1);
    H.advance(0.5);
    H.switchTo(gq, "DPS");
    goBack();
    H.assertWearing(gear(H, FISHING), "the last switch that changed something");
    -- the worn set put on again over gear by hand: the gear belongs to the same set
    H.switchTo(gq, "World");
    H.assertWearing(H.SET_A, "World again");
    goBack();
    H.assertWearing(gear(H, FISHING), "gear by hand over the same set");
    assertNames(H, gq, "World", "DPS", "same set");
end);

for _, inner in ipairs({"$PREVIOUS", "$PREVIOUSEQUIPMENT"}) do
    -- riding > into the water > out of it > on foot
    variant("nested, inner " .. inner, function(H, gq, ev)
        savePartial(H, gq, "Ride", {[8] = "feetB", [13] = "trinketC"});
        ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
        ev.bind(gq, gq.EVENT_SUBMERGE, "DPS");
        ev.bind(gq, gq.EVENT_EMERGE, inner);
        goFishing(H);
        H.setMounted(true);
        H.advance(3);
        H.setSwimming(true);
        H.advance(3);
        H.assertWearing(H.SET_B, "swimming");
        H.setSwimming(false);
        H.advance(3);
        H.assertEq(gq:LoadCurrentSetName(), "Ride", "out of the water");
        H.assertEquipped(8, "feetB", "riding boots");
        H.assertEquipped(1, inner == "$PREVIOUS" and "headB" or "hat", "a partial set leaves the head alone");
        H.setMounted(false);
        H.advance(3);
        H.assertWearing(gear(H, FISHING), "on foot");
        assertNames(H, gq, "World", "DPS", "on foot");
    end);

    -- the outer event ends first: the inner one goes back past it
    variant("overlapping, inner " .. inner, function(H, gq, ev)
        ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Swim");
        ev.bind(gq, gq.EVENT_PARTY_JOIN, "DPS");
        ev.bind(gq, gq.EVENT_PARTY_LEAVE, inner);
        goFishing(H);
        H.setMounted(true);
        H.advance(3);
        H.setGroup(true, false);
        H.advance(3);
        H.setMounted(false);
        H.advance(3);
        H.assertWearing(H.SET_B, "dismounted: the party's set stays");
        H.setGroup(false, false);
        H.advance(3);
        H.assertWearing(gear(H, inner == "$PREVIOUSEQUIPMENT" and FISHING or nil), "left the party");
        assertNames(H, gq, "World", "DPS", "left the party");
    end);
end

-- into the water and out again in one fight: nothing was put on, nothing changes
variant("both ends in combat", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    goFishing(H);
    H.setCombat(true);
    H.setSwimming(true);
    H.advance(1);
    H.setSwimming(false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSwitches("", "nothing was put on");
    H.assertWearing(gear(H, FISHING), "after the fight");
end);

-- two events end in the same fight: back past both
variant("two ends in one fight", function(H, gq, ev)
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Swim");
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    goFishing(H);
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    H.assertWearing(H.SET_B, "swimming in a party");
    H.setCombat(true);
    H.setSwimming(false);
    H.advance(1);
    H.setGroup(false, false);
    H.advance(1);
    H.assertWearing(H.SET_B, "nothing changes in the fight");
    H.setCombat(false);
    H.advance(6);
    H.assertWearing(gear(H, FISHING), "after the fight");
    assertNames(H, gq, "World", "DPS", "after the fight");
end);

-- a cast in the middle of a switch (from the two-hander to two weapons takes two passes): what was worn before the
-- first item moved
variant("interrupted", function(H, gq, ev)
    local swimGear = gear(H, {[16] = "mace"});
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    local function interrupt(msg)
        H.advance(0.05);
        H.assertTrue(gq:IsSwitching(), msg .. ": on its way");
        H.cast(8690, 3);
        H.advance(2);
        H.assertTrue(gq:IsSwitchQueued(), msg .. ": waits for the end of the cast");
        H.advance(6);
    end
    goFishing(H);
    H.setSwimming(true);
    interrupt("into the water");
    H.assertWearing(swimGear, "swimming");
    H.assertEq(gq:LoadSlot(16, ev.previous), gq:GetItemString("item:" .. H.items.pole.id), "not the half-way gear");
    H.setSwimming(false);
    H.advance(4);
    H.assertWearing(gear(H, FISHING), "out of the water");
    assertNames(H, gq, "World", "DPS", "out of the water");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    interrupt("by command");
    H.assertWearing(swimGear, "by command");
    assertNames(H, gq, "Swim", "World", "by command");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(4);
    H.assertWearing(gear(H, FISHING), "the gear before the interrupted switch");
end, {latency = 0.3});

-- the event's set did not come on (its ticks): there is nothing to go back from
variant("counterpart ticked off", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_SUBMERGE, "DPS", nil, {true, false, false}); -- PvE only
    ev.bind(gq, gq.EVENT_EMERGE, ev.previous, nil, {true, true, true});
    H.setPvP(true);
    goFishing(H);
    H.setSwimming(true);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSwitches("", "flagged");
    H.assertWearing(gear(H, FISHING), "flagged");
end);

-- out of the water where that event is ticked off: the set stays on, the next event still knows what was worn before
variant("leaving ticked off", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS", nil, {true, false, false});
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    for _, nextEvent in ipairs({"swim", "party"}) do
        goFishing(H);
        H.setSwimming(true);
        H.advance(3);
        H.setPvP(true);
        H.setSwimming(false);
        H.advance(3);
        H.assertWearing(H.SET_B, "flagged: stays on");
        H.setPvP(false);
        if nextEvent == "swim" then
            H.setSwimming(true);
            H.advance(3);
            H.setSwimming(false);
        else
            H.setGroup(true, false);
            H.advance(3);
            H.assertEq(gq:LoadCurrentSetName(), "Arena", "in a party");
            H.setGroup(false, false);
        end
        H.advance(3);
        H.assertWearing(gear(H, FISHING), "back after " .. nextEvent);
        assertNames(H, gq, "World", "DPS", "back after " .. nextEvent);
    end
end);

-- a spec change meanwhile: the new spec's set, not the old spec's gear
variant("spec change", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    ev.bind(gq, gq.EVENT_TALENTS_CHANGED, "DPS", {name = gq:GetTalentSpecializations()[2], spellId = 2});
    goFishing(H);
    H.setSwimming(true);
    H.advance(3);
    H.setSpecGroup(2);
    H.advance(4);
    H.assertWearing(H.SET_B, "the other spec's set");
    H.setSwimming(false);
    H.advance(3);
    H.assertWearing(H.SET_B, "out of the water");
end);

-- the outer event ends with a set of its own: the inner one goes back to that set
variant("explicit set on leaving", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_PARTY_JOIN, "Arena");
    ev.bind(gq, gq.EVENT_PARTY_LEAVE, "DPS");
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    goFishing(H);
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    H.setGroup(false, false);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    H.assertWearing(H.SET_B, "out of the water, no longer in the party");
end);

-- the other way round: the second event puts a set on, the first one goes back
variant("reversed pair", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_DISMOUNT, "DPS");
    ev.bind(gq, gq.EVENT_MOUNT, ev.previous);
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.setMounted(true);
    H.advance(3);
    H.switchTo(gq, "World");
    goFishing(H);
    H.setMounted(false);
    H.advance(3);
    H.assertWearing(H.SET_B, "on foot");
    H.setGroup(true, false);
    H.advance(3);
    H.setGroup(false, false);
    H.advance(3);
    H.assertWearing(H.SET_B, "left the party");
    H.setMounted(true);
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "riding again");
end);

-- from one profession to the next in the open window, then to one without a binding, then closed
variant("profession window", function(H, gq, ev)
    ev.pair(gq.EVENT_PROFESSION_OPEN, gq.EVENT_PROFESSION_CLOSE, "Swim", {name = "Cooking", skillLineId = 185});
    ev.pair(gq.EVENT_PROFESSION_OPEN, gq.EVENT_PROFESSION_CLOSE, "DPS", {name = "Enchanting", skillLineId = 333});
    goFishing(H);
    H.openProfession("cooking");
    H.advance(3);
    H.assertEq(gq:LoadCurrentSetName(), "Swim", "cooking");
    H.openProfession("enchanting", {closeFirst = true});
    H.advance(3);
    H.assertWearing(H.SET_B, "enchanting");
    H.closeProfession();
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "closed");
    ev.assertSwitches("Swim, DPS, $PREVIOUSEQUIPMENT", "straight from one to the other");
    H.openProfession("cooking");
    H.advance(3);
    H.openProfession("herbalism", {closeFirst = true});
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "a profession without a binding");
    assertNames(H, gq, "World", "DPS", "a profession without a binding");
end);

-- an item enchanted meanwhile (it is in the bags) still comes back on
variant("enchanted meanwhile", function(H, gq, ev)
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "DPS");
    goFishing(H);
    local hat = H.inv[1];
    local function enchant(id)
        H.cast(7418, 1.5, function()
            hat.enchant = id;
            H.queueEvent("BAG_UPDATE_DELAYED");
        end);
        H.advance(4);
    end
    H.setGroup(true, false);
    H.advance(3);
    enchant(2504);
    H.setGroup(false, false);
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "left the party");
    H.switchTo(gq, "DPS");
    enchant(2505);
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "by command");
end);

-- the event's set moves nothing (its item is missing): the gear stays, also when leaving
variant("nothing to put on", function(H, gq, ev)
    savePartial(H, gq, "Ride", {[13] = "trinketC"});
    ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
    H.removeFromBags("trinketC");
    goFishing(H);
    H.setMounted(true);
    H.advance(3);
    H.assertEq(gq:LoadCurrentSetName(), "Ride", "mounted");
    H.setMounted(false);
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "dismounted");
    assertNames(H, gq, "World", "DPS", "dismounted");
end);

-- the event's set is worn already, with and without an item put on by hand over it: that is the gear of before
variant("set on already", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    H.switchTo(gq, "DPS");
    for _, head in ipairs({"headB", "hat"}) do
        H.playerEquip(head, 1);
        H.advance(0.5);
        H.setSwimming(true);
        H.advance(3);
        H.assertWearing(H.SET_B, "swimming");
        H.setSwimming(false);
        H.advance(3);
        H.assertEquipped(1, head, "out of the water");
        H.assertEquipped(5, "chestB", "out of the water");
        assertNames(H, gq, "DPS", "World", "out of the water");
    end
end);

-- weapons change in combat, also over armour put on by hand, which the saved sets do not know
variant("weapons in combat", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setCombat(true);
    gq:QueueSwitch("Arms");
    H.advance(2);
    H.assertEquipped(17, "orb", "in the fight");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(2);
    H.assertWearing(gear(H, {[1] = "hat"}), "and back in the fight");
    assertNames(H, gq, "World", "Arms", "and back");
    H.setCombat(false);
end);

-- a weapon set overtakes an armour set that waits for the end of the fight
variant("weapons overtake armour", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    ev.pair(gq.EVENT_PVP_ENABLE, gq.EVENT_PVP_DISABLE, "DPS");
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arms");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setCombat(true);
    H.setPvP(true);
    H.advance(1);
    H.setGroup(true, false);
    H.advance(2);
    H.assertEquipped(17, "orb", "the party's weapons are on in the fight");
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(H.SET_B, "the waiting set after the fight");
    H.setPvP(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat", [17] = "orb"}), "no longer flagged, still in the party");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "left the party");
    assertNames(H, gq, "World", "DPS", "left the party");
end);

-- interrupted by a cast, then a weapon switch in combat goes first: still the gear that was asked for
variant("overtaken after an interruption", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[16] = "greatsword"});
    H.playerEquip("hat", 1);
    H.advance(1);
    H.switchTo(gq, "DPS");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(0.05);
    H.cast(8690, 1.5);
    H.advance(1);
    H.setCombat(true);
    H.advance(2);
    H.assertTrue(gq:IsSwitchQueued(), "the interrupted switch still waits");
    ev.switches = {};
    gq:QueueSwitch("Arms");
    H.advance(4);
    ev.assertSwitches("Arms, $PREVIOUSEQUIPMENT", "the weapons first");
    H.setCombat(false);
    H.advance(3);
    H.assertWearing(gear(H, {[1] = "hat"}), "after the fight");
    H.assertEq(gq:LoadCurrentSetName(), "World", "after the fight");
end, {latency = 0.3});

-- the game refuses the weapon change in combat: after the fight
variant("refused in combat", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.switchTo(gq, "Arms");
    GQ_OPTIONS[gq.OPT_NOTIFYQUEUES] = true;
    H.setCombat(true);
    H.blockCombatPickups = true;
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(2);
    H.assertTrue(#H.blocked > 0, "refused");
    H.assertEquipped(17, "orb", "refused");
    H.blockCombatPickups = false;
    H.clearChat();
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "after the fight");
    H.assertChat("complete", "told that it is done");
    H.assertEq(gq:LoadCurrentSetName(), "World", "after the fight");
end);

-- an event's gear in combat: only weapons differ from what is worn, whatever the last switch changed
variant("event's weapons in combat", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arms");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setGroup(true, false);
    H.advance(3);
    H.switchTo(gq, "DPS");
    H.switchTo(gq, "Arena");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.ammo = nil; -- used up: must not hold the weapons back
    H.setCombat(true);
    H.setGroup(false, false);
    H.advance(2);
    H.assertWearing(gear(H, {[1] = "hat"}), "left the party in the fight");
    H.setCombat(false);
end);

-- two events ask for the same set, and a cast interrupts it half-way
variant("same set for two events", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Swim");
    goFishing(H);
    H.advance(1);
    H.setSwimming(true);
    H.setGroup(true, false);
    H.advance(0.05);
    H.cast(8690, 2);
    H.advance(6);
    ev.assertSet(gq, "Swim", "both");
    H.assertEq(gq:LoadSlot(16, ev.previous), gq:GetItemString("item:" .. H.items.pole.id), "not the half-way gear");
    H.setSwimming(false);
    H.advance(4);
    ev.assertSet(gq, "Swim", "still in the party");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(gear(H, FISHING), "left the party");
end, {latency = 0.3});

-- the first of two waiting events ends before its set was ever on: the second one still knows the gear
variant("first request taken back", function(H, gq, ev)
    H.wearSetBPieces();
    H.playerEquip("headA", 1);
    H.advance(0.5);
    gq:SaveSet("Fury", false);
    H.switchTo(gq, "DPS");
    H.switchTo(gq, "World");
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Fury");
    goFishing(H);
    H.setCombat(true);
    H.setSwimming(true);
    H.advance(1);
    H.setGroup(true, false);
    H.advance(1);
    H.setSwimming(false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "Fury", "in the party after the fight");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(gear(H, FISHING), "left the party");
    assertNames(H, gq, "World", "DPS", "left the party");
end);

-- a weapon set overtakes a waiting set that took over the gear of an event which was ticked off when it ended
variant("overtaken after ticked off", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, {true, false, false});
    ev.pair(gq.EVENT_AFK_ENABLE, gq.EVENT_AFK_DISABLE, "DPS");
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arms");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setSwimming(true);
    H.advance(3);
    H.setPvP(true);
    H.setSwimming(false);
    H.advance(1);
    H.setPvP(false);
    H.assertEq(gq:LoadCurrentSetName(), "Swim", "still on");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setCombat(true);
    H.setAFK(true);
    H.advance(1);
    H.setGroup(true, false);
    H.advance(2);
    H.assertEquipped(17, "orb", "the party's weapons are on in the fight");
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(H.SET_B, "the waiting set after the fight");
    H.setAFK(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat", [16] = "mace", [17] = "orb"}), "still in the party");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "left the party");
end);

-- [Previous set] asked for while $PREVIOUSEQUIPMENT still waits: the set before that one
variant("previous set after it", function(H, gq, ev)
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.switchTo(gq, "World"); -- the gear before belongs to World as well
    H.setCombat(true);
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.slash("/gq switch $PREVIOUS");
    H.advance(1);
    H.setCombat(false);
    H.advance(6);
    ev.assertSet(gq, "DPS", "by command");
    ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Swim");
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "DPS");
    H.switchTo(gq, "World");
    H.setMounted(true);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    H.setCombat(true);
    H.setSwimming(false);
    H.advance(0.5);
    H.setMounted(false);
    H.advance(0.5);
    H.setGroup(true, false);
    H.advance(0.5);
    H.setCombat(false);
    H.advance(8);
    ev.assertSet(gq, "DPS", "in a party after the fight");
    H.setGroup(false, false);
    H.advance(4);
    ev.assertSet(gq, "World", "left the party");
end);

-- a set that starts with its weapons in the fight and ends before its armour: only the weapons go back
variant("begun and ended in one fight", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setCombat(true);
    H.setSwimming(true);
    H.advance(1);
    H.assertEquipped(16, "mace", "the weapon at once");
    H.setSwimming(false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "after the fight");
    assertNames(H, gq, "World", "DPS", "after the fight");
end);

-- weapons put on in combat while a set to go back to, or one chosen by hand, still waits for the end of the fight:
-- leaving goes back to that set, not to what was worn in the fight
variant("weapons before a waiting set", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    savePartial(H, gq, "Ride", {[8] = "feetB", [10] = "handsB"});
    ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
    ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arms");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setMounted(true);
    H.advance(3);
    H.setCombat(true);
    H.setMounted(false);
    H.advance(1);
    H.setGroup(true, false);
    H.advance(1);
    H.assertEquipped(17, "orb", "in the fight");
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "dismounted, after the fight");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "left the party");
    H.setCombat(true);
    gq:QueueSwitch("DPS");
    H.setGroup(true, false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(H.SET_B, "chosen by hand");
    H.setGroup(false, false);
    H.advance(4);
    H.assertWearing(H.SET_B, "left the party: still the player's choice");
    H.assertEq(gq:LoadCurrentSetName(), "DPS");
end);

-- two events with the same full set, asked for in one fight or cast, end in either order
for _, first in ipairs({"swim", "party"}) do
    variant("same set twice, " .. first .. " ends first", function(H, gq, ev)
        ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
        ev.pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "DPS");
        goFishing(H);
        H.setCombat(true);
        H.setSwimming(true);
        H.advance(1);
        H.setGroup(true, false);
        H.advance(1);
        H.setCombat(false);
        H.advance(4);
        for i, event in ipairs({first, first == "swim" and "party" or "swim"}) do
            H.assertWearing(H.SET_B, "one is still open " .. i);
            H.assertEq(gq:LoadCurrentSetName(), "DPS");
            if event == "swim" then
                H.setSwimming(false);
            else
                H.setGroup(false, false);
            end
            H.advance(4);
        end
        H.assertWearing(gear(H, FISHING), "both ended");
        assertNames(H, gq, "World", "DPS", "both ended");
    end);
end

-- the first profession's set never came on (a fight), the next one takes over
variant("profession changed in combat", function(H, gq, ev)
    H.wearSetBPieces();
    H.playerEquip("headA", 1);
    H.advance(0.5);
    gq:SaveSet("Fury", false);
    H.switchTo(gq, "World");
    ev.pair(gq.EVENT_PROFESSION_OPEN, gq.EVENT_PROFESSION_CLOSE, "Fury", {name = "Cooking", skillLineId = 185});
    ev.pair(gq.EVENT_PROFESSION_OPEN, gq.EVENT_PROFESSION_CLOSE, "DPS", {name = "Enchanting", skillLineId = 333});
    goFishing(H);
    H.setCombat(true);
    H.openProfession("cooking");
    H.advance(1);
    H.openProfession("enchanting", {closeFirst = true});
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    H.assertWearing(H.SET_B, "enchanting after the fight");
    H.closeProfession();
    H.advance(4);
    H.assertWearing(gear(H, FISHING), "closed");
end);

-- going back where nothing differs, or with full bags, does not count as the last switch
variant("nothing to go back", function(H, gq, ev)
    savePartial(H, gq, "Ride", {[8] = "feetB"});
    ev.pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.switchTo(gq, "DPS"); -- the same boots
    H.setMounted(true);
    H.advance(3);
    H.setMounted(false);
    H.advance(3);
    assertNames(H, gq, "DPS", "World", "dismounted");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(3);
    H.assertWearing(gear(H, {[1] = "hat"}), "by command");
    assertNames(H, gq, "World", "DPS", "by command");
end);

-- a waiting set that could not be put on (no bag space) before the event's set
variant("set of before failed", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.playerEquip("hat", 1);
    H.advance(0.5);
    gq:SaveSlot(9, "DPS", false, gq.VALUE_NONE); -- takes a free bag slot
    H.fillBags("linen");
    H.cast(8690, 2);
    H.advance(0.2);
    gq:QueueSwitch("DPS");
    H.advance(0.2);
    H.setSwimming(true);
    H.advance(5);
    H.assertChat("Not enough bag space", "DPS failed");
    H.assertEq(gq:LoadCurrentSetName(), "Swim", "swimming");
    H.setSwimming(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat"}), "out of the water");
    H.assertEq(gq:LoadCurrentSetName(), "World", "out of the water");
end);

-- not enough bag space to go back (the wrist slot was empty): said so, and nothing is changed half-way
variant("no bag space to go back", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.secureCall = true;
    PickupInventoryItem(9);
    PutItemInBackpack();
    H.secureCall = false;
    H.advance(0.5);
    H.assertWearing(gear(H, {[9] = false}), "wrist slot empty");
    H.setSwimming(true);
    H.advance(3);
    H.switchTo(gq, "Arena");
    H.fillBags("linen");
    H.setSwimming(false);
    H.advance(4);
    H.assertChat("Not enough bag space. Current space: 0, needed: 1", "told");
    H.assertWearing(gear(H, {[17] = "orb"}), "nothing changed");
    H.assertEq(gq:LoadCurrentSetName(), "Arena", "nothing changed");
end);

-- sets that differ in their ammo only
variant("ammo", function(H, gq, ev)
    local arrows = H.ammo;
    H.give("bullets", {count = 200});
    gq:SaveSet("Bullets", false);
    gq:SaveSlot(INVSLOT_AMMO, "Bullets", false, H.items.bullets.id);
    H.switchTo(gq, "World");
    H.switchTo(gq, "Bullets");
    H.assertEq(H.ammo, H.items.bullets.id, "bullets");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(3);
    H.assertEq(H.ammo, arrows, "arrows again");
    H.assertEq(gq:LoadCurrentSetName(), "World", "arrows again");
end);

-- interrupted, a weapon set goes first, and the game repeats an equip event while the interrupted switch goes on: it
-- still goes back to what was worn before its first attempt
variant("repeated event after an interruption", function(H, gq, ev)
    savePartial(H, gq, "Arms", {[17] = "orb"});
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.playerEquip("pole", 16);
    H.playerEquip("hat", 1);
    H.advance(0.5);
    H.setSwimming(true);
    H.advance(0.05);
    H.cast(8690, 1.5);
    H.advance(1);
    H.setCombat(true);
    H.advance(2);
    H.assertTrue(gq:IsSwitchQueued(), "interrupted");
    ev.switches = {};
    gq:QueueSwitch("Arms");
    for _ = 1, 200 do
        H.advance(0.02);
        if ev.switches[2] then
            H.fire("PLAYER_EQUIPMENT_CHANGED", 17, true);
            break;
        end
    end
    ev.assertSwitches("Arms, Swim", "the weapons first");
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "Swim", "swimming");
    H.setSwimming(false);
    H.advance(4);
    H.assertWearing(gear(H, {[1] = "hat", [16] = "pole", [17] = false}), "out of the water");
end, {latency = 0.3});

-- an item put on by hand just before the switch, still on its way when it starts
for _, setName in ipairs({"DPS", "Ride"}) do
    variant("item on its way, " .. setName, function(H, gq, ev)
        savePartial(H, gq, "Ride", {[8] = "feetB"});
        ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, setName);
        H.advance(1);
        C_Timer.After(0.1, function()
            H.setSwimming(true); -- the hat needs 0.3 s
        end);
        H.playerEquip("hat", 1);
        H.advance(4);
        H.assertEquipped(1, setName == "DPS" and "headB" or "hat", "swimming");
        H.setSwimming(false);
        H.advance(4);
        H.assertWearing(gear(H, {[1] = "hat"}), "out of the water");
    end, {latency = 0.3});
end

-- the helmet's visibility follows the set the gear belongs to
variant("helmet visibility", function(H, gq, ev)
    for setName, visible in pairs({World = true, DPS = false}) do
        H.switchTo(gq, setName);
        ShowHelm(visible);
        gq:SetAffectsHelmet(true, setName, false);
        gq:SaveCloakAndHelmet(setName, false);
    end
    H.switchTo(gq, "World");
    H.switchTo(gq, "DPS");
    H.assertFalse(ShowingHelm(), "DPS hides it");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(3);
    H.assertWearing(H.SET_A, "back");
    H.assertTrue(ShowingHelm(), "World shows it");
end);

-- the set worn before was deleted meanwhile: its items come back, under no set
variant("set deleted", function(H, gq, ev)
    ev.pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    goFishing(H);
    H.setSwimming(true);
    H.advance(3);
    gq:RemoveSet("World");
    H.setSwimming(false);
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "out of the water");
    assertNames(H, gq, "nil", "DPS", "out of the water");
end);

-- /gq reset deletes the hidden set too: everything still works afterwards
variant("after a reset", function(H, gq, ev)
    H.slash("/gq reset");
    H.acceptPopup();
    H.advance(1);
    H.slash("/gq switch $PREVIOUS");
    H.advance(1);
    H.assertWearing(H.SET_A, "no previous set yet");
    goFishing(H);
    gq:SaveSet("Fishing", false);
    H.switchTo(gq, "Default");
    H.assertWearing(H.SET_A, "Default");
    H.slash("/gq switch $PREVIOUS");
    H.advance(3);
    H.assertWearing(gear(H, FISHING), "the previous set");
    H.slash("/gq switch $PREVIOUSEQUIPMENT");
    H.advance(3);
    H.assertWearing(H.SET_A, "the previous equipment");
end);

return {variants = variants};
