-- (x) Sell guard, one Yes sells one copy: with two identical copies of a set item (two Signets of Twins, both needed),
-- a Yes about one copy never ends the buy-back of the other, never makes GQ sell the other, and a Yes about a copy
-- that was never bought back (a refused buy-back) is settled: GQ neither sells another copy nor sells again a copy
-- the player buys back by hand; one Yes covers one copy when both were sold. A second Yes for a copy whose sale waits for the end of combat changes nothing.

local function settle(H, seconds)
    H.advance((seconds or 1) + 3 * H.latency);
end

local function dialogShown()
    return GqSellGuardDialog ~= nil and GqSellGuardDialog:IsShown();
end

local function dialogText(H)
    return H.stripColors(GqSellGuardDialogText:GetText() or "");
end

local function chatCount(H, text)
    local n = 0;
    for _, line in ipairs(H.chat) do
        if H.stripColors(line):find(text, 1, true) then
            n = n + 1;
        end
    end
    return n;
end

local function answer(yes)
    (yes and GqSellGuardDialogButton1 or GqSellGuardDialogButton2):Click("LeftButton");
end

local function twinsSetup(H)
    H.equip("twinRing", 11);
    H.equip("twinRing", 12);
    H.give("ringA");
    H.give("ringB");
end

-- Tank holds both Signets of Twins; ringA/ringB worn since, both Signets in the bags. Returns their locations.
local function twinsInBags(H, gq, bagsKind)
    H.advance(1);
    gq:SaveSet("Tank", false);
    H.playerEquip("ringA", 11);
    H.playerEquip("ringB", 12);
    H.advance(0.5);
    H.assertInBags("twinRing", 2);
    H.openMerchant();
    if bagsKind then
        H.openBags(bagsKind);
    end
    H.advance(0.2);
    local copies = {};
    for _, loc in ipairs(H.find("twinRing")) do
        if loc.kind == "bag" then
            copies[#copies + 1] = loc;
        end
    end
    return copies[1], copies[2];
end

-- copy B dropped onto the merchant in combat (its buy-back waits), then Yes on the question before the sale of copy A:
-- after combat B is bought back and A sold
local function yesOnAKeepsBuybackOfB(H, gq)
    local a, b = twinsInBags(H, gq, "combined");
    H.setCombat(true);
    H.advance(0.6);
    H.dragToMerchant(b.bag, b.slot);
    settle(H);
    H.assertEq(H.countItem("twinRing"), 1, "copy B sold in combat");
    H.clickBagSlot(a.bag, a.slot, "RightButton");
    H.assertTrue(dialogText(H):find("Are you sure you want to sell", 1, true), "asked before the sale of A");
    answer(true);
    settle(H);
    H.setCombat(false);
    settle(H, 4);
    H.assertEq(#H.buybackCalls, 1, "copy B bought back");
    H.assertTrue(dialogText(H):find("GearQuipper bought back", 1, true), "asked about B");
    answer(false);
    settle(H, 2);
    H.assertInBags("twinRing", 1, "one Yes: one copy sold");
end

-- copy B sold, its buy-back refused, Yes before the retry: B stays sold, A is not sold as well
local function refusedBuybackYes(H, gq)
    local _, b = twinsInBags(H, gq);
    H.failNextBuyback = true;
    H.sellBagItem(b.bag, b.slot);
    H.assertTrue(H.waitFor(function()
        return #H.uiErrors > 0;
    end, 3), "the server refuses the buy-back");
    H.assertTrue(dialogShown(), "asked");
    answer(true);
    settle(H, 4);
    H.assertInBags("twinRing", 1, "one Yes: one copy sold");
    H.assertEq(#H.buybackCalls, 1, "not tried again");
end

-- another add-on sells both copies; Yes while the first buy-back is in flight: one copy back, one sold
local function bothSoldYesInFlight(H, gq)
    local a, b = twinsInBags(H, gq);
    C_Container.UseContainerItem(a.bag, a.slot);
    C_Container.UseContainerItem(b.bag, b.slot);
    H.assertTrue(H.waitFor(dialogShown, 3), "asked");
    H.assertTrue(#H.buybackCalls == 1 and H.countItem("twinRing") == 0, "first buy-back in flight");
    answer(true);
    settle(H, 4);
    H.assertFalse(dialogShown(), "asked once");
    H.assertInBags("twinRing", 1, "one Yes: one copy sold");
end

-- a single copy: refused buy-back, Yes, then the player buys it back by hand from the buyback tab: it stays, and a
-- later sale by accident is bought back as usual
local function manualBuybackAfterYes(H, gq)
    H.advance(1);
    gq:SaveSet("Tank", false);
    H.wearSetBPieces();
    gq:SaveSet("DPS", false);
    H.openMerchant();
    H.advance(0.2);
    H.failNextBuyback = true;
    H.sellBagItem(H.bagSlotOf("headA"));
    H.assertTrue(H.waitFor(function()
        return #H.uiErrors > 0;
    end, 3), "the server refuses the buy-back");
    answer(true);
    settle(H, 4);
    H.assertEq(H.countItem("headA"), 0, "stays sold after Yes");
    local index;
    for i, entry in ipairs(H.buyback) do
        if entry.inst.key == "headA" then
            index = i;
        end
    end
    H.assertTrue(index, "helm in the buyback list");
    H.secureCall = true;
    BuybackItem(index); -- the player's own click on the buyback tab
    H.secureCall = false;
    settle(H, 3);
    H.assertEq(H.countItem("headA"), 1, "the helm bought back by hand stays");
    H.assertEq(#H.sold, 1, "sold once");

    -- the confirmed sale has left the list: a new sale by accident is bought back again
    H.dragToMerchant(H.bagSlotOf("headA"));
    settle(H, 3);
    H.assertInBags("headA", 1, "bought back after an accidental sale");
    H.assertEq(#H.buybackCalls, 3, "one more buy-back by GQ");
    H.assertTrue(dialogText(H):find("GearQuipper bought back", 1, true), "asked");
    answer(false);
end

-- Yes twice on copy A in combat (the first Yes shows nothing until combat ends): only A is sold
local function doubleYesInCombat(H, gq)
    local a = twinsInBags(H, gq, "combined");
    H.setCombat(true);
    H.advance(0.6);
    for _ = 1, 2 do
        H.clickBagSlot(a.bag, a.slot, "RightButton");
        H.assertTrue(dialogShown(), "asked before the sale of A");
        answer(true);
        settle(H);
    end
    H.assertInBags("twinRing", 2, "nothing sold in combat");
    H.setCombat(false);
    settle(H, 4);
    H.assertInBags("twinRing", 1, "only copy A sold");
    H.assertEq(#H.buybackCalls, 0, "nothing bought back");
end

-- another add-on sells both copies, the first buy-back is refused, Yes before the retry: the Yes covers one copy,
-- so the other is still bought back
local function bothSoldRefusedYes(H, gq)
    local a, b = twinsInBags(H, gq);
    H.failNextBuyback = true;
    C_Container.UseContainerItem(a.bag, a.slot);
    C_Container.UseContainerItem(b.bag, b.slot);
    H.assertTrue(H.waitFor(function()
        return #H.uiErrors > 0;
    end, 3), "the server refuses the first buy-back");
    H.assertTrue(dialogShown(), "asked");
    answer(true);
    settle(H, 4);
    H.assertInBags("twinRing", 1, "one Yes: one copy sold, the other bought back");
    H.assertFalse(dialogShown(), "asked once");
end

-- Yes about a copy that was dropped onto the merchant in combat while GQ asked, and the merchant closed at once: GQ
-- does not announce a buy-back at the next merchant, and none happens there
local function yesThenClosedAtOnce(H, gq)
    H.advance(1);
    gq:SaveSet("Tank", false);
    H.wearSetBPieces();
    gq:SaveSet("DPS", false);
    H.openMerchant();
    H.openBags("combined");
    H.advance(0.2);
    H.setCombat(true);
    H.advance(0.6);
    local bag, slot = H.bagSlotOf("headA");
    H.clickBagSlot(bag, slot, "RightButton");
    H.assertTrue(dialogText(H):find("Are you sure you want to sell", 1, true), "asked before the sale");
    H.dragToMerchant(bag, slot);
    settle(H);
    H.assertEq(H.countItem("headA"), 0, "sold in combat while GQ asked");
    answer(true);
    H.closeMerchant();
    H.advance(0.2);
    H.assertEq(chatCount(H, "is still in the merchant's buyback list"), 0, "no buy-back announced");
    H.setCombat(false);
    settle(H);
    H.openMerchant();
    settle(H, 3);
    H.assertEq(#H.buybackCalls, 0, "not bought back at the next merchant");
    H.assertEq(H.countItem("headA"), 0, "stays sold");
end

return {
    variants = {
        {name = "Yes on copy A keeps the buy-back of copy B (combat)", run = yesOnAKeepsBuybackOfB, setup = twinsSetup},
        {name = "refused buy-back, Yes: the other copy is not sold", run = refusedBuybackYes, setup = twinsSetup},
        {name = "both copies sold, Yes while the first buy-back is in flight", run = bothSoldYesInFlight,
            setup = twinsSetup, latency = 0.3},
        {name = "refused buy-back, Yes, then bought back by hand", run = manualBuybackAfterYes},
        {name = "Yes twice on one copy in combat", run = doubleYesInCombat, setup = twinsSetup},
        {name = "both copies sold, first buy-back refused, Yes", run = bothSoldRefusedYes, setup = twinsSetup},
        {name = "Yes about a copy sold meanwhile, merchant closed at once", run = yesThenClosedAtOnce},
    },
};
