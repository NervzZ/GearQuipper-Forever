-- (ah) The 1.2.0 -> 1.2.1 update end to end. Session 1 saves sets and spec bindings the way 1.2.0 did on Forever:
-- under the first name only (no surname seen, realm ""), in an entry every "Testchar ..." character shared. Session 2
-- is the main after the update ("Testchar Main"): it takes the sets (Default too: it carries its gear) and the
-- bindings, the old entry goes, and a spec change still swaps the set.
local function bindTalents(gq, specGroup, setName)
    gq:SaveEventBinding({
        [gq.FIELD_TYPE] = gq.EVENT_TALENTS_CHANGED,
        [gq.FIELD_SUBTYPE] = {name = gq:GetTalentSpecializations()[specGroup], spellId = specGroup},
        [gq.FIELD_NAME] = setName,
        [gq.FIELD_PVE] = true,
        [gq.FIELD_PVP] = true,
    });
end

return {
    setup = function(H)
        H.player.realm = "";
    end,
    run = function(H, gq)
        H.advance(1);
        H.assertEq(gq:GetCharName(), "Testchar");
        gq:SaveSet("Tank", false);
        H.wearSetBPieces();
        gq:SaveSet("DPS", false);
        gq:SetEventsEnabled(true);
        bindTalents(gq, 1, "Tank");
        bindTalents(gq, 2, "DPS");
        H.switchTo(gq, "Tank");
        H.assertWearing(H.SET_A, "session 1 ends in Tank");
    end,
    relogSetup = function(H)
        H.player.realm = "";
        H.player.surname = "Main";
    end,
    relog = function(H, gq)
        H.advance(3);
        H.assertEq(gq:GetCharName(), "Testchar Main");
        H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Default,Tank", "every set taken, no new Default");
        H.assertEq(gq:LoadCurrentSetName(), "Tank");
        H.assertTrue(gq:IsSetComplete("Tank"), "Tank matches the worn gear");
        H.assertEq(#gq:LoadEventBindings(), 2, "both spec bindings taken");
        H.assertTrue(gq:IsEventsEnabled());
        H.assertEq(GQ_DATA[""].Testchar, nil, "the shared entry is gone");
        H.assertChat("now belong to this character: DPS, Default, Tank%.$");
        H.assertWearing(H.SET_A, "nothing switches on login");

        H.setSpecGroup(2);
        H.advance(5);
        H.assertWearing(H.SET_B, "spec 2 -> DPS from the taken binding");
        H.assertEq(gq:LoadCurrentSetName(), "DPS");
        H.setSpecGroup(1);
        H.advance(5);
        H.assertWearing(H.SET_A, "spec 1 -> Tank");
        H.assertNoUiErrors();
        H.assertCursorEmpty();
    end,
};
