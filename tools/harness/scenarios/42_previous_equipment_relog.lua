-- (ah) $PREVIOUSEQUIPMENT across a logout: dismounting after a /reload still brings back the gear worn before mounting, and
-- the mix of items that 1.4.0 left in the saved data is never put on. (The mock starts session 2 with the default
-- character: it is dressed as session 1 ended.)
local function previousSet(gq)
    return GQ_DATA[gq:GetRealmName()][gq:GetCharName()].FIELD_SETS[gq.KEYWORD_PREVIOUSEQUIPMENT];
end

return {
    run = function(H, gq)
        local ev = H.include("helpers/gq_events.lua");
        ev.prepare(gq);
        ev.bind(gq, gq.EVENT_MOUNT, "DPS");
        ev.bind(gq, gq.EVENT_DISMOUNT, gq.KEYWORD_PREVIOUSEQUIPMENT);
        H.playerEquip("trinketC", 14);
        H.advance(0.5);
        H.setMounted(true);
        H.advance(3);
        H.assertEq(gq:LoadCurrentSetName(), "DPS", "session 1 ends mounted");
    end,
    relogSetup = function(H)
        H.player.mounted = true;
        for slot, itemKey in pairs(H.SET_B_PIECES) do
            H.removeFromBags(itemKey);
            H.give(H.SET_A[slot]);
            H.equip(itemKey, slot);
        end
        H.inv[17] = nil;
        H.give("shield");
    end,
    relog = function(H, gq)
        H.advance(3);
        H.assertWearing(H.SET_B, "nothing happens at login");
        for slot, inst in pairs(H.bags[0].slots) do
            if inst.key == "headA" then
                H.cast(7418, 1.5, function()
                    inst.enchant = 2504; -- enchanted in the bags: still comes back on
                    H.queueEvent("BAG_UPDATE_DELAYED");
                end);
            end
        end
        H.advance(4);
        H.setMounted(false);
        H.advance(3);
        local expected = {};
        for slot, itemKey in pairs(H.SET_A) do
            expected[slot] = itemKey;
        end
        expected[14] = "trinketC";
        H.assertWearing(expected, "dismounted after the relog");
        H.assertEq(gq:LoadCurrentSetName(), "World", "dismounted after the relog");

        -- saved by 1.4.0: items of several sets, and not which set they belong to
        local slots = {};
        for slot = 1, 19 do
            slots[slot] = gq:LoadSlot(slot, slot % 2 == 0 and "DPS" or "World");
        end
        GQ_DATA[gq:GetRealmName()][gq:GetCharName()].FIELD_SETS[gq.KEYWORD_PREVIOUSEQUIPMENT] =
            {FIELD_SLOTS = slots, FIELD_SLOTSTATES = {}, FIELD_OPT_PARTIAL = false};
        gq:CreatePreviousEquipmentSet(); -- as at every login
        H.slash("/gq switch $PREVIOUSEQUIPMENT");
        H.advance(3);
        H.assertWearing(expected, "nothing to go back to yet");
        H.assertEq(gq:LoadCurrentSetName(), "World", "nothing to go back to yet");
        H.switchTo(gq, "DPS");
        local saved = previousSet(gq);
        gq:CreatePreviousEquipmentSet();
        H.assertTrue(previousSet(gq) == saved, "saved by this version: kept");
        H.assertNoUiErrors();
    end
};
