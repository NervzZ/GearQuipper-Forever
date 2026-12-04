-- (af) Action bars per set around spec changes, combat and the Save / Load dialog. Each spec group has its own bars on
-- the server, which swaps them on a spec change (variants: after the event, before it, or slowly with an "every
-- slot" event). Without a binding the worn set's bars come back once the swap has settled (bars follow the set, not
-- the spec); with "on talents change" bindings the spec's set brings its bars. The swap is never saved into a set.
-- Combat: a set whose bars differ waits for the end of combat, also when combat starts while its switch waits for the
-- swap; a weapon swap whose bars match finishes in combat; nothing is ever blocked. A spec change whose set is still
-- waiting (a cast) never gets the worn set's bars first, and an action held on the cursor is never dropped. Ticking a
-- worn set whose saved bars differ asks: Load, Save or Cancel; the option goes on with the answer, for the worn set.
local function bindTalents(gq, specGroup, setName)
    gq:SaveEventBinding({
        [gq.FIELD_TYPE] = gq.EVENT_TALENTS_CHANGED,
        [gq.FIELD_SUBTYPE] = {name = gq:GetTalentSpecializations()[specGroup], spellId = specGroup},
        [gq.FIELD_NAME] = setName,
        [gq.FIELD_PVE] = true,
        [gq.FIELD_PVP] = true,
    });
end

-- spec 2's own bars on the server before GearQuipper touches them
local function spec2Layout(B)
    return {[1] = B.spell(B.ARCANE), [2] = B.spell(B.ARCANE), [9] = B.spell(B.BLINK)};
end

local function run(H, gq)
    local B = H.include("helpers/gq_bars.lua");
    H.advance(6);
    gq:SaveSet("Tank", false);
    H.wearSetBPieces();
    gq:SaveSet("DPS", false);
    H.switchTo(gq, "Tank");
    gq:SetActionBarsEnabled("Tank", true);
    B.setBars(B.LAYOUT_B); -- set up silently, like a fresh login
    gq:SetActionBarsEnabled("DPS", true);
    H.assertEq(H.popups[#H.popups] and H.popups[#H.popups].which, nil, "DPS is not worn: no dialog");
    H.assertEq(gq:LoadActionBars("DPS")[1].id, B.FROSTBOLT, "DPS saved the bars as they are");
    H.switchTo(gq, "Tank");
    B.assertBars(B.LAYOUT_A, "Tank worn in spec 1");
    B.setBars(spec2Layout(B), 2);

    -- no binding: after the spec change the worn set's bars come back, the swap is not saved
    H.setSpecGroup(2);
    H.advance(5);
    H.assertEq(H.barGroup, 2, "the server swapped in spec 2's bars");
    B.assertBars(B.LAYOUT_A, "spec 2 shows Tank's bars");
    H.assertEq(gq:LoadActionBars("Tank")[1].id, B.FIREBALL2, "Tank's saved bars untouched by the swap");
    H.assertEq(gq:LoadActionBars("Tank")[9], "VALUE_NONE");
    B.assertBars(B.LAYOUT_A, "spec 1's bars untouched", nil, 1);
    H.assertEq(H.actionCursor(), nil, "cursor empty");

    -- bindings: each spec's set brings its bars
    gq:SetEventsEnabled(true);
    bindTalents(gq, 1, "Tank");
    bindTalents(gq, 2, "DPS");
    H.setSpecGroup(1);
    H.advance(5);
    H.assertEq(gq:LoadCurrentSetName(), "Tank", "spec 1 -> Tank");
    B.assertBars(B.LAYOUT_A, "spec 1: Tank's bars");
    H.setSpecGroup(2, {cast = true});
    H.advance(2);
    B.assertBars(B.LAYOUT_A, "nothing changes during the spec cast", nil, 2);
    H.advance(8);
    H.assertEq(gq:LoadCurrentSetName(), "DPS", "spec 2 -> DPS");
    H.assertWearing(H.SET_B);
    B.assertBars(B.LAYOUT_B, "spec 2: DPS's bars");
    H.assertEq(gq:LoadActionBars("DPS")[1].id, B.FROSTBOLT, "DPS's saved bars untouched");
    H.assertEq(gq:LoadActionBars("Tank")[1].id, B.FIREBALL2, "Tank's saved bars untouched");
    H.setSpecGroup(1);
    H.advance(5);
    B.assertBars(B.LAYOUT_A, "back in spec 1: Tank's bars");

    -- combat starts while the spec's switch waits for the swap: bars that differ wait for the end of combat
    B.setBars(spec2Layout(B), 2);
    H.setSpecGroup(2);
    H.advance(0.4);
    H.setCombat(true);
    H.advance(4);
    H.assertEq(#H.blocked, 0, "nothing blocked in combat");
    H.assertTrue(gq:IsSetQueued("DPS") or gq:LoadCurrentSetName() ~= "DPS", "DPS not finished in combat");
    H.setCombat(false);
    H.advance(5);
    H.assertEq(gq:LoadCurrentSetName(), "DPS", "DPS after combat");
    B.assertBars(B.LAYOUT_B, "DPS's bars after combat");
    gq:SetEventsEnabled(false);

    -- combat: a set whose gear is the same but whose bars differ is not weapons-only, so it waits
    gq:SaveSet("Twin", false); -- DPS's gear and, ticked, DPS's bars
    gq:SetActionBarsEnabled("Twin", true);
    H.switchTo(gq, "DPS");
    H.setCombat(true);
    H.assertTrue(gq:AffectsOnlyWeapons("Twin"), "same gear, same bars");
    B.setBars(B.LAYOUT_A); -- the bars change silently
    H.assertFalse(gq:AffectsOnlyWeapons("Twin"), "bars differ: not weapons-only");
    H.actionWrites = {};
    gq:QueueSwitch("Twin");
    H.advance(2);
    H.assertEq(#H.actionWrites, 0, "no slot written in combat");
    H.assertEq(#H.blocked, 0, "nothing blocked");
    H.setCombat(false);
    H.advance(4);
    H.assertEq(gq:LoadCurrentSetName(), "Twin");
    B.assertBars(B.LAYOUT_B, "Twin's bars after combat");

    -- combat: a weapon swap whose bars already match finishes in combat; back and forth ends in the last choice
    H.switchTo(gq, "Tank");
    H.playerEquip("greatsword", 16);
    H.advance(0.5);
    gq:SaveSet("Big", false); -- Tank's gear with a greatsword
    gq:SetActionBarsEnabled("Big", true); -- Tank's bars
    H.switchTo(gq, "Tank");
    H.actionWrites = {};
    H.setCombat(true);
    gq:QueueSwitch("Big");
    H.advance(2);
    H.assertEq(gq:LoadCurrentSetName(), "Big", "matching bars: the weapon swap finishes in combat");
    H.assertEquipped(16, "greatsword");
    gq:QueueSwitch("Tank");
    H.advance(2);
    H.assertEq(gq:LoadCurrentSetName(), "Tank", "and back in combat");
    -- $PREVIOUSEQUIPMENT brings the previous set's (Big's) bars, so they count too
    gq:SaveSet(gq.KEYWORD_PREVIOUSEQUIPMENT, false); -- the worn gear: only the bars can differ
    H.assertTrue(gq:AffectsOnlyWeapons(gq.KEYWORD_PREVIOUSEQUIPMENT), "previous equipment, same bars");
    local slot2 = H.barSlot(2);
    H.actionBars[H.barGroup][2] = nil; -- changed without an event
    H.assertFalse(gq:AffectsOnlyWeapons(gq.KEYWORD_PREVIOUSEQUIPMENT), "previous set's bars differ");
    H.actionBars[H.barGroup][2] = slot2;
    H.setCombat(false);
    H.advance(6);
    H.assertEq(gq:LoadCurrentSetName(), "Tank", "after combat: still the last choice");
    H.assertEquipped(16, "sword");
    H.assertEquipped(17, "shield");
    H.assertEq(#H.actionWrites, 0, "no slot written");
    H.switchTo(gq, "Twin");

    -- ticking a worn set whose saved bars differ asks: Load puts them back
    gq:SetActionBarsEnabled("Twin", false);
    B.setBars(B.LAYOUT_A);
    gq:SetActionBarsEnabled("Twin", true);
    H.assertEq(H.popups[#H.popups].which, "GQ_DIALOG_ACTIONBARS", "dialog");
    H.assertTrue(H.popups[#H.popups].text:find("\"Twin\"", 1, true), "names the set");
    H.altPopup();
    B.assertBars(B.LAYOUT_B, "Load: the set's bars");
    H.assertTrue(gq:LoadActionBarsOption("Twin"));
    -- Save keeps the current bars in the set
    gq:SetActionBarsEnabled("Twin", false);
    B.setBars(B.LAYOUT_A);
    gq:SetActionBarsEnabled("Twin", true);
    H.acceptPopup();
    H.assertEq(gq:LoadActionBars("Twin")[1].id, B.FIREBALL2, "Save: the current bars");
    B.assertBars(B.LAYOUT_A, "Save writes no slot");
    -- Cancel leaves the set without action bars; the option is only on once answered
    gq:SetActionBarsEnabled("Twin", false);
    B.setBars(B.LAYOUT_B);
    gq:SetActionBarsEnabled("Twin", true);
    H.assertFalse(gq:LoadActionBarsOption("Twin"), "not on while the dialog asks");
    H.cancelPopup();
    H.assertFalse(gq:LoadActionBarsOption("Twin"), "Cancel leaves it off");
    H.assertEq(gq:LoadActionBars("Twin")[1].id, B.FIREBALL2, "saved bars unchanged");
    -- a set switched away from while the dialog was open: Save only turns the option on (no other set's bars)
    gq:SetActionBarsEnabled("Twin", true);
    H.switchTo(gq, "Tank");
    H.actionBars[H.barGroup][4] = B.spell(B.BLINK); -- Tank's bars now differ from Twin's saved ones
    H.acceptPopup();
    H.assertTrue(gq:LoadActionBarsOption("Twin"), "on");
    H.assertEq(gq:LoadActionBars("Twin")[4], "VALUE_NONE", "Tank's bars not saved into Twin");
    H.actionBars[H.barGroup][4] = nil;
    -- Load in combat comes after combat
    H.switchTo(gq, "Twin");
    gq:SetActionBarsEnabled("Twin", false);
    B.setBars(B.LAYOUT_B);
    gq:SetActionBarsEnabled("Twin", true);
    H.setCombat(true);
    H.clearChat();
    H.altPopup();
    H.assertChat("Action bars of \"Twin\" are loaded once combat is over%.");
    B.assertBars(B.LAYOUT_B, "nothing placed in combat");
    H.setCombat(false);
    H.advance(2);
    B.assertBars(B.LAYOUT_A, "Load: Twin's bars after combat");

    -- the spec's set has no action bars and the player casts right after the spec change (the switch waits for the
    -- cast, then for its end in the queue): the worn set's bars never land on the new spec first
    gq:SetActionBarsEnabled("DPS", false);
    gq:SetEventsEnabled(true);
    H.setSpecGroup(1);
    H.advance(5);
    H.assertEq(gq:LoadCurrentSetName(), "Tank", "spec 1 -> Tank");
    B.setBars(spec2Layout(B), 2);
    H.actionWrites = {};
    H.setSpecGroup(2);
    H.advance(0.05);
    H.cast(8690, 10); -- a hearthstone
    H.advance(14);
    H.assertEq(gq:LoadCurrentSetName(), "DPS", "spec 2 -> DPS after the cast");
    B.assertBars(spec2Layout(B), "spec 2 keeps its own bars", nil, 2);
    H.assertEq(#H.actionWrites, 0, "no slot written");
    gq:SetEventsEnabled(false);

    -- an action the player holds on the cursor when the worn set's bars come back is never dropped
    H.switchTo(gq, "Tank");
    B.setBars(spec2Layout(B), 1);
    H.setSpecGroup(1);
    H.advance(0.5);
    H.secureCall = true;
    PickupAction(1); -- the player drags an action off the bar (before or after the swap, by variant)
    H.secureCall = false;
    H.advance(2);
    H.assertTrue(H.actionCursor(), "still held after the bars settled");
    H.secureCall = true;
    ClearCursor(); -- dropped by the player
    H.secureCall = false;
    H.advance(2);
    B.assertBars(B.LAYOUT_A, "then the set's bars come back", nil, 1);
    H.assertEq(#H.blocked, 0, "nothing blocked");
end

return {
    setup = function(H)
        local B = H.include("helpers/gq_bars.lua");
        B.setupWorld();
        B.setBars(B.LAYOUT_A);
    end,
    run = run,
    variants = {
        {name = "server swaps the bars after the spec event"},
        {name = "server swaps the bars before the spec event", setup = function(H)
            local B = H.include("helpers/gq_bars.lua");
            B.setupWorld();
            B.setBars(B.LAYOUT_A);
            H.barSwap = {when = "before"};
        end},
        {name = "slow swap (1.5 s) with an every-slot event", setup = function(H)
            local B = H.include("helpers/gq_bars.lua");
            B.setupWorld();
            B.setBars(B.LAYOUT_A);
            H.barSwap = {when = "after", delay = 1.5, allSlotsEvent = true};
        end}
    }
};
