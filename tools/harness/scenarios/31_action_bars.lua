-- (ae) Action bars per set (v54's action slots, opt-in per set). Off by default: sets never touch the bars. Ticking
-- "Action bars" in a set's menu saves the bars into the set (macros by name: the bar reports a macro's spell); a switch
-- puts the set's bars back after the gear, writing only the slots that differ. The player's own edits are saved into
-- the current set ("Save action bars when:", default Always); a mass change (Forever's dual-spec wipe) and the switch's
-- own placements never are. Spells saved at their highest rank follow training, a lower rank stays; an action the game
-- cannot pick up is named in chat once per set and its slot left alone; an action GearQuipper could not put back (pet
-- spell, companion) is never cleared or overwritten. An edited macro still matches. v54's action slot data never opts a
-- set in. Relog: the saved bars stay, bars the game changes around the loading screen are not saved.
local function writtenSlots(H)
    local slots, n = {}, 0;
    for _, write in ipairs(H.actionWrites) do
        if not slots[write.slot] then
            slots[write.slot] = true;
            n = n + 1;
        end
    end
    return slots, n;
end

local function tickActionBars(H, panel, setName)
    panel.openMenu(panel.setRow(setName));
    H.clickMenuEntry("Action bars");
    H.advance(0.2);
end

return {
    setup = function(H)
        local B = H.include("helpers/gq_bars.lua");
        B.setupWorld();
        B.setBars(B.LAYOUT_A);
    end,
    -- a set GearQuipper v54 saved with its action slots (opted in by default there)
    savedVariables = {
        GQ_DATA = {Testrealm = {Testchar = {FIELD_SETS = {Old = {FIELD_SLOTS = {}, FIELD_SLOTSTATES = {},
            FIELD_OPT_ACTIONSLOTS = true, FIELD_ACTIONSLOTS = {[1] = {FIELD_TYPE = "spell", FIELD_ID = 133}}}}}}},
        GQ_OPTIONS = {OPT_SAVECHANGES_ACTIONSLOTS = "OPTVALUE_SAVECHANGES_ALWAYS"}
    },
    run = function(H, gq)
        local B = H.include("helpers/gq_bars.lua");
        local panel = H.include("helpers/gq_panel.lua");
        H.advance(6); -- past the loading screen's quiet time

        -- v54's data is dropped and never opts its set in
        H.assertFalse(gq:LoadActionBarsOption("Old"), "v54's action slots do not opt a set in");
        H.assertEq(gq:LoadActionBars("Old"), nil, "v54's action slots dropped");
        H.assertEq(GQ_OPTIONS.OPT_SAVECHANGES_ACTIONSLOTS, nil, "v54's option dropped");
        H.assertEq(GQ_OPTIONS[gq.OPT_SAVECHANGES_ACTIONBARS], gq.OPTVALUE_SAVECHANGES_ALWAYS, "default: Always");
        gq:RemoveSet("Old");

        gq:SaveSet("Tank", false);
        H.wearSetBPieces();
        gq:SaveSet("DPS", false);
        H.switchTo(gq, "Tank");

        -- off by default: switching never writes a slot
        H.assertFalse(gq:LoadActionBarsOption("Tank"), "off by default");
        H.assertEq(gq:LoadActionBars("Tank"), nil, "nothing saved");
        H.switchTo(gq, "DPS");
        H.switchTo(gq, "Tank");
        H.assertEq(#H.actionWrites, 0, "sets without action bars never write a slot");
        B.assertBars(B.LAYOUT_A, "bars untouched");

        -- ticking "Action bars" saves the bars into the set
        panel.open();
        local entry = panel.menuEntry(panel.openMenu(panel.setRow("Tank")), "Action bars");
        H.assertTrue(entry and entry.checkbox, "Action bars is a checkbox in the set menu");
        H.assertTrue(entry.enabled, "enabled");
        H.assertFalse(entry.selected, "unticked");
        H.clickMenuEntry("Action bars");
        H.advance(0.2);
        H.assertTrue(gq:LoadActionBarsOption("Tank"), "option on");
        local saved = gq:LoadActionBars("Tank");
        H.assertTrue(saved, "bars saved on ticking");
        H.assertEq(saved[1].t, "spell");
        H.assertEq(saved[1].id, B.FIREBALL2);
        H.assertEq(saved[1].name, "Fireball");
        H.assertTrue(saved[1].max, "rank 2 is the highest known rank");
        H.assertEq(saved[3].t, "macro", "the bar reports the macro's spell; the macro is saved");
        H.assertEq(saved[3].name, "Burst");
        H.assertEq(saved[3].body, B.BURST_BODY);
        H.assertEq(saved[4], "VALUE_NONE", "empty slot");
        H.assertEq(saved[13].t, "mount");
        H.assertEq(saved[13].id, B.HORSE);
        H.assertEq(saved[25].t, "flyout");
        H.assertEq(saved[80].id, B.BLINK, "stance pages are managed");
        H.assertEq(saved[145].t, "item");
        H.assertEq(saved[145].id, B.RING, "MultiBar5-7 are managed");
        H.assertEq(saved[180].t, "pet");
        H.assertEq(saved[130], nil, "121-144 belong to the game");
        H.assertChat("<Tank> Saved action bars%.");
        H.assertEq(#H.actionWrites, 0, "saving writes no slot");
        H.assertTrue(panel.setRow("Tank").ActionBars:IsShown(), "action bars tag on the row");
        H.assertFalse(panel.setRow("DPS").ActionBars:IsShown(), "no tag on DPS");
        H.assertTrue(panel.menuEntry(panel.openMenu(panel.setRow("Tank")), "Action bars").selected, "ticked");
        H.closeMenus();
        H.assertFalse(gq:IsWeaponsOnlySet("Tank"), "a set with action bars is never weapons-only");

        -- DPS has no action bars: switching leaves the bars alone; edits go into the current set only
        H.switchTo(gq, "DPS");
        H.assertEq(#H.actionWrites, 0, "DPS without action bars");
        B.setBars(B.LAYOUT_B); -- the player builds DPS's bars
        H.playerPlaceSpell(5, B.FIREBALL1);
        H.advance(1);
        H.assertEq(gq:LoadActionBars("Tank")[5], "VALUE_NONE", "an edit while DPS is current does not reach Tank");
        H.playerClearSlot(5);
        H.advance(1);

        tickActionBars(H, panel, "DPS");
        H.assertTrue(gq:LoadActionBarsOption("DPS"), "DPS ticked");
        H.assertEq(gq:LoadActionBars("DPS")[3].name, "Food", "character macro");
        H.assertEq(gq:LoadActionBars("DPS")[3].body, "/use Bread");
        H.assertEq(gq:LoadActionBars("DPS")[37].t, "equipmentset");
        H.assertEq(gq:LoadActionBars("DPS")[37].name, "PvP");
        H.assertEq(#H.popups, 0, "no dialog for a set without saved bars");

        -- a switch puts the set's bars back after the gear, writing only the slots that differ
        H.actionWrites = {};
        H.switchTo(gq, "Tank");
        H.assertWearing(H.SET_A, "gear switched");
        B.assertBars(B.LAYOUT_A, "Tank's bars");
        H.assertEq(H.actionCursor(), nil, "no action left on the cursor");
        H.assertCursorEmpty();
        local slots, n = writtenSlots(H);
        H.assertEq(n, 10, "the 10 slots that differ, nothing else");
        H.assertTrue(slots[4] and slots[37], "slots Tank keeps empty are cleared");
        H.assertEq(gq:LoadCurrentSetName(), "Tank");
        H.advance(2);
        H.assertEq(gq:LoadActionBars("DPS")[1].id, B.FROSTBOLT, "the switch's own placements are not saved");
        H.assertEq(gq:LoadActionBars("Tank")[4], "VALUE_NONE");

        H.switchTo(gq, "DPS");
        B.assertBars(B.LAYOUT_B, "DPS's bars");
        H.actionWrites = {};
        H.switchTo(gq, "DPS");
        H.assertEq(#H.actionWrites, 0, "bars already in place: nothing written");

        -- the player's own edits are saved into the current set
        H.clearChat();
        H.playerPlaceSpell(5, B.FIREBALL1);
        H.advance(1);
        saved = gq:LoadActionBars("DPS")[5];
        H.assertEq(saved.id, B.FIREBALL1, "edit saved into DPS");
        H.assertFalse(saved.max, "rank 1 is not the highest rank");
        H.assertChat("<DPS> Saved action slot 5: Fireball");
        H.assertEq(gq:LoadActionBars("Tank")[5], "VALUE_NONE", "Tank untouched");
        H.playerMoveAction(4, 6); -- a drag: two slots change
        H.advance(1);
        H.assertEq(gq:LoadActionBars("DPS")[4], "VALUE_NONE", "drag saved (source)");
        H.assertEq(gq:LoadActionBars("DPS")[6].id, B.ARCANE, "drag saved (target)");

        -- "Save action bars when:" in the options, next to the gear group
        local always = _G["GqUiOptionElement_OPT_SAVECHANGES_ACTIONBARS_OPTVALUE_SAVECHANGES_ALWAYS"];
        local never = _G["GqUiOptionElement_OPT_SAVECHANGES_ACTIONBARS_OPTVALUE_SAVECHANGES_NEVER"];
        local gearGqMenu = _G["GqUiOptionElement_OPT_SAVECHANGES_OPTVALUE_SAVECHANGES_GQMENU"];
        H.assertTrue(always and never and gearGqMenu, "both groups built");
        H.assertTrue(always:GetChecked(), "Always ticked");
        H.assertTrue(gearGqMenu:GetChecked(), "gear group unchanged (GearQuipper menu open)");
        never:Click("LeftButton");
        H.assertEq(GQ_OPTIONS[gq.OPT_SAVECHANGES_ACTIONBARS], gq.OPTVALUE_SAVECHANGES_NEVER, "Never chosen");
        H.assertFalse(always:GetChecked(), "radio: Always unticked");
        H.assertEq(GQ_OPTIONS[gq.OPT_SAVECHANGES], gq.OPTVALUE_SAVECHANGES_GQMENU, "gear option untouched");
        H.playerPlaceSpell(7, B.BLINK);
        H.advance(1);
        H.assertEq(gq:LoadActionBars("DPS")[7], "VALUE_NONE", "Never: not saved");
        always:Click("LeftButton");
        H.playerClearSlot(7);
        H.advance(1);

        -- a mass change (Forever's dual-spec bar wipe, another add-on's profile) is never saved; a switch repairs it
        H.wipeBars();
        H.advance(2);
        H.assertEq(gq:LoadActionBars("DPS")[1].id, B.FROSTBOLT, "the wipe was not saved");
        H.switchTo(gq, "Tank");
        B.assertBars(B.LAYOUT_A, "Tank after the wipe");
        H.switchTo(gq, "DPS");
        local dpsNow = {[5] = B.spell(B.FIREBALL1), [4] = false, [6] = B.spell(B.ARCANE)};
        B.assertBars(B.LAYOUT_B, "DPS back after the wipe", dpsNow);

        -- ranks: a spell saved at its highest rank follows training, a lower rank saved on purpose stays
        H.learnSpell(B.FIREBALL3, "Fireball", 3);
        H.switchTo(gq, "Tank");
        B.assertBars(B.LAYOUT_A, "Tank: Fireball at the new highest rank", {[1] = B.spell(B.FIREBALL3)});
        H.switchTo(gq, "DPS");
        H.assertEq(H.barSlot(5).id, B.FIREBALL1, "rank 1 stays rank 1");

        -- the game cannot pick it up (spell not known, macro deleted): named in chat, slot left as it is
        H.clearChat();
        H.unlearnSpell(B.BLINK);
        local burst = H.macros[1];
        H.macros[1] = nil;
        H.switchTo(gq, "Tank");
        H.assertChat("Action bars of \"Tank\": could not place Macro \"Burst\", Blink%.");
        H.assertEq(H.barSlot(3).id, 121, "slot 3 keeps DPS's macro");
        H.assertEq(H.barSlot(80), nil, "slot 80 stays empty");
        H.assertEq(gq:LoadActionBars("Tank")[3].name, "Burst", "Tank keeps the saved macro");
        H.assertEq(gq:LoadActionBars("Tank")[80].id, B.BLINK, "Tank keeps the saved spell");
        H.assertEq(gq:LoadCurrentSetName(), "Tank", "the switch still completes");
        -- named once, and not counted as a difference (it never holds an in-combat weapon swap back)
        H.assertTrue(gq:ActionBarsMatch("Tank", true), "what cannot be placed is not a difference");
        H.clearChat();
        H.switchTo(gq, "DPS");
        H.assertChat("Action bars of \"DPS\": could not place Blink%.", "each set names its own once");
        H.clearChat();
        H.switchTo(gq, "Tank");
        H.switchTo(gq, "DPS");
        H.switchTo(gq, "Tank");
        H.assertNoChat("could not place", "named only once");

        -- an edited macro is still found by its (unique) name; a mount the journal's filters hide by its spell
        H.learnSpell(B.BLINK, "Blink", 1);
        burst.body = "/cast [mod:shift] Fireball";
        H.macros[1] = burst;
        H.hiddenMounts[B.HORSE] = true;
        H.switchTo(gq, "DPS");
        H.switchTo(gq, "Tank");
        H.assertEq(H.barSlot(3).id, 1, "edited macro placed");
        H.assertEq(H.barSlot(80).id, B.BLINK, "relearned spell placed");
        H.assertEq(H.barSlot(13).id, B.HORSE, "hidden mount placed through its spell");
        H.hiddenMounts[B.HORSE] = nil;
        H.assertTrue(gq:ActionBarsMatch("Tank", true), "the edited macro matches");
        H.actionWrites = {};
        H.switchTo(gq, "Tank");
        gq:ApplyActionBars("Tank");
        H.assertEq(#H.actionWrites, 0, "the edited macro is not rewritten");

        -- action types GearQuipper cannot place (pet spells, companions, outfits) are never placed, and never removed
        -- or overwritten either: GearQuipper could not put them back
        H.playerPlaceAction(8, {type = "companion", id = 5});
        H.advance(1);
        H.assertEq(gq:LoadActionBars("Tank")[8].t, "other", "saved as kept");
        H.actionWrites = {};
        H.switchTo(gq, "DPS");
        H.assertEq(H.barSlot(8) and H.barSlot(8).type, "companion", "DPS (slot 8 empty) keeps the companion");
        H.playerPlaceAction(30, {type = "spell", id = 3716, subType = "pet"});
        H.advance(1);
        H.switchTo(gq, "Tank");
        H.assertFalse(writtenSlots(H)[8], "never written");
        H.assertEq(H.barSlot(30) and H.barSlot(30).subType, "pet", "Tank (slot 30 empty) keeps the pet spell");
        H.assertTrue(gq:ActionBarsMatch("Tank", true), "kept actions are no difference");
        H.actionBars[H.barGroup][8] = B.spell(B.FROSTBOLT); -- changed without an event
        H.assertTrue(gq:ActionBarsMatch("Tank", true), "a saved kept action is no difference either");
        H.actionBars[H.barGroup][8] = {type = "companion", id = 5};
        H.playerClearSlot(30);
        H.advance(1);

        -- an edit right before a switch still goes into the set that was worn
        H.playerPlaceSpell(9, B.ARCANE);
        gq:QueueSwitch("DPS");
        H.advance(3);
        H.assertEq(gq:LoadActionBars("Tank")[9].id, B.ARCANE, "saved into Tank before the switch");
        H.assertEq(gq:LoadActionBars("DPS")[9], "VALUE_NONE", "not into DPS");
        H.assertEq(H.barSlot(9), nil, "DPS keeps slot 9 empty");

        -- saving the set (menu "Save worn gear into this set", /gq save) saves its bars too
        H.actionBars[H.barGroup][10] = B.spell(B.FROSTBOLT); -- changed without an event
        gq:SaveSet("DPS", false);
        H.assertEq(gq:LoadActionBars("DPS")[10].id, B.FROSTBOLT, "saving the set saved its bars");
        H.assertEq(gq:LoadActionBars("Tank")[10], "VALUE_NONE", "Tank untouched");

        -- unticking keeps the saved bars but stops using them
        tickActionBars(H, panel, "DPS");
        H.assertFalse(gq:LoadActionBarsOption("DPS"), "DPS unticked");
        H.assertTrue(gq:LoadActionBars("DPS"), "its bars stay saved");
        H.assertFalse(panel.setRow("DPS").ActionBars:IsShown(), "tag gone");
        H.actionWrites = {};
        H.switchTo(gq, "DPS");
        H.assertEq(#H.actionWrites, 0, "unticked DPS leaves the bars alone");
        H.switchTo(gq, "Tank");
        B.assertBars(B.LAYOUT_A, "session ends in Tank", {[1] = B.spell(B.FIREBALL3),
            [8] = {type = "companion", id = 5}, [9] = B.spell(B.ARCANE)});
        H.assertEq(#H.blocked, 0, "nothing blocked");
        panel.close();
    end,
    relogSetup = function(H)
        local B = H.include("helpers/gq_bars.lua");
        B.setupWorld();
        H.learnSpell(B.FIREBALL3, "Fireball", 3);
        B.setBars(B.LAYOUT_A);
    end,
    relog = function(H, gq)
        local B = H.include("helpers/gq_bars.lua");
        H.advance(1);
        -- the game reloads the bars around the loading screen (here it empties three of them)
        H.playerClearSlot(1);
        H.playerClearSlot(2);
        H.playerClearSlot(3);
        H.advance(6);
        H.assertTrue(gq:LoadActionBarsOption("Tank"), "option kept");
        H.assertEq(gq:LoadActionBars("Tank")[2].id, B.FROSTBOLT, "bars changed during the loading screen not saved");
        H.assertTrue(gq:LoadActionBars("DPS"), "DPS's saved bars kept");
        H.switchTo(gq, "DPS");
        H.switchTo(gq, "Tank");
        B.assertBars(B.LAYOUT_A, "Tank's bars after relog", {[1] = B.spell(B.FIREBALL3), [9] = B.spell(B.ARCANE)});
    end
};
