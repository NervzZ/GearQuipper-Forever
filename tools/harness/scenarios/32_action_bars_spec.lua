-- (af) Action bars per set around spec changes, combat and the Save / Load dialog. Each spec group has its own bars on
-- the server, which swaps them on a spec change (variants: after the event, before it, or slowly with an "every
-- slot" event). Without a binding the worn set's bars come back once the swap has settled (bars follow the set, not
-- the spec); with "on talents change" bindings the spec's set brings its bars. The swap is never saved into a set.
-- Combat: a set whose bars differ waits for the end of combat, also when combat starts while its switch waits for the
-- swap; nothing is ever blocked. Ticking a worn set whose saved bars differ asks: Load, Save or Cancel (unticks).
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

    -- combat starts while the spec's switch waits for the swap: the bars wait for the end of combat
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
    -- Cancel leaves the set without action bars
    gq:SetActionBarsEnabled("Twin", false);
    B.setBars(B.LAYOUT_B);
    gq:SetActionBarsEnabled("Twin", true);
    H.cancelPopup();
    H.assertFalse(gq:LoadActionBarsOption("Twin"), "Cancel unticks");
    H.assertEq(gq:LoadActionBars("Twin")[1].id, B.FIREBALL2, "saved bars unchanged");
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
