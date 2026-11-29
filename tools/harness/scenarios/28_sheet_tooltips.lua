-- (s) One item per tooltip, compared only with what is worn. v54's L-Alt set comparison is gone: no GQ tooltips of a
-- set's items beside bag items, paper-doll slots or hover-bar options, whatever Alt does, and its saved settings are
-- dropped on login. A paper-doll slot shows its own item alone; a bag item gets Blizzard's comparison with the worn
-- items (Shift); a hover-bar option shows itself plus exactly one "Equipped" tooltip: the item worn in the bar's own
-- slot (never the other ring), with Blizzard's stat changes, also when Blizzard would compare it (Shift,
-- alwaysCompareItems).

local TOOLTIPS = {"GameTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "GQ_EquippedTooltip", "GQ_Tooltip_1",
    "GQ_Tooltip_2", "GQ_Tooltip_3"};

local function shownTooltips()
    local names = {};
    for _, name in ipairs(TOOLTIPS) do
        local tooltip = rawget(_G, name);
        if tooltip and tooltip:IsShown() then
            names[#names + 1] = name;
        end
    end
    return table.concat(names, ",");
end

local function tooltipText(tooltip)
    local lines = {};
    for i = 1, tooltip:NumLines() do
        local left = _G[tooltip:GetName() .. "TextLeft" .. i];
        local right = _G[tooltip:GetName() .. "TextRight" .. i];
        lines[#lines + 1] = (left and left:GetText() or "") .. (right and right:GetText() and (" | " .. right:GetText()) or "");
    end
    return table.concat(lines, "\n");
end

local function bagLocation(H, key)
    for bagId = 0, 4 do
        local bag = H.bags[bagId];
        for slot = 1, bag and bag.size or 0 do
            local inst = bag.slots[slot];
            if inst and inst.item.key == key then
                return bagId, slot;
            end
        end
    end
end

local function quickSlotFor(H, slotId, key)
    local index = 1;
    while _G["GQ_QuickSlot_" .. slotId .. "_" .. index] do
        local quick = _G["GQ_QuickSlot_" .. slotId .. "_" .. index];
        if quick:IsShown() and H.itemsById[tonumber(quick.itemString:match("item:(%d+)"))].key == key then
            return quick;
        end
        index = index + 1;
    end
end

local function hideTooltips()
    GameTooltip:Hide();
end

-- hover the paper-doll slot, then move onto the bar's option for key (the bar stays open while the mouse crosses)
local function hoverOption(H, slotButton, slotId, key)
    H.mouseEnter(slotButton);
    H.advance(0.05);
    local quick = quickSlotFor(H, slotId, key);
    H.assertTrue(quick, key .. " on the bar of slot " .. slotId);
    H.mouseLeave(slotButton);
    H.mouseEnter(quick);
    return quick;
end

local function leaveOption(H, quick)
    H.mouseLeave(quick);
    H.advance(0.3);
end

-- delta: {heading, line} of the expected stat changes, false for none
local function assertEquippedTooltip(H, wornName, delta, msg)
    local equipped = GQ_EquippedTooltip;
    H.assertTrue(equipped and equipped:IsShown(), msg .. ": equipped tooltip shown");
    H.assertEq((equipped:GetItem()), wornName, msg .. ": the item worn in the bar's slot");
    H.assertTrue(equipped.CompareHeader:IsShown(), msg .. ": header shown");
    H.assertEq(equipped.CompareHeader.Label:GetText(), EQUIPPED, msg .. ": header text");
    local text = tooltipText(equipped);
    if delta then
        H.assertTrue(text:find(delta[1], 1, true), msg .. ": stat changes heading");
        H.assertTrue(text:find(delta[2], 1, true), msg .. ": stat changes of the option against the worn item");
    else
        H.assertFalse(text:find("following stat changes", 1, true), msg .. ": no stat changes");
    end
    local point, relativeTo, relativePoint = equipped:GetPoint(1);
    H.assertEq(relativeTo, GameTooltip, msg .. ": beside the item tooltip");
    H.assertEq(point .. ">" .. relativePoint, "TOPLEFT>TOPRIGHT", msg .. ": right of it, tops aligned");
end

local function run(H, gq)
    H.advance(1);
    gq:SaveSet("pve", false);
    gq:SaveSet("pvp", false);
    H.openCharacterFrame();
    H.advance(0.5);
    H.assertEquipped(11, "ringA");
    H.assertEquipped(12, "ringB");
    local ringBag, ringSlot = bagLocation(H, "ringC");
    H.assertTrue(ringBag, "ringC in the bags");

    -- a bag item: its tooltip alone, no set comparison or L-Alt hint, also on Alt; Shift compares with the worn rings
    H.hoverBagItem(ringBag, ringSlot);
    H.assertEq(shownTooltips(), "GameTooltip", "bag item: one tooltip");
    H.assertFalse(tooltipText(GameTooltip):find("L-Alt", 1, true), "bag item: no L-Alt hint");
    H.modifiers.alt = true;
    H.fire("MODIFIER_STATE_CHANGED", "LALT", 1);
    H.assertEq(shownTooltips(), "GameTooltip", "bag item + Alt: still one tooltip");
    H.modifiers.alt = false;
    H.fire("MODIFIER_STATE_CHANGED", "LALT", 0);
    hideTooltips();
    H.modifiers.shift = true;
    H.hoverBagItem(ringBag, ringSlot);
    H.assertEq(shownTooltips(), "GameTooltip,ShoppingTooltip1,ShoppingTooltip2", "bag item + Shift: the worn rings");
    H.assertEq((ShoppingTooltip1:GetItem()) .. "+" .. (ShoppingTooltip2:GetItem()), "Band of Stone+Band of Iron");
    hideTooltips();
    H.modifiers.shift = false;
    H.assertEq(shownTooltips(), "", "all hidden with the item tooltip");

    -- a paper-doll slot: its own item only, also after Blizzard's refresh
    H.mouseEnter(CharacterFinger0Slot);
    H.advance(0.05);
    H.assertTrue(GQ_QuickBar_11 and GQ_QuickBar_11:IsVisible(), "ring bar open");
    H.assertEq(shownTooltips(), "GameTooltip", "slot: one tooltip");
    CharacterFinger0Slot:UpdateTooltip();
    H.assertEq(shownTooltips(), "GameTooltip", "slot refresh: one tooltip");
    H.assertTrue(tooltipText(GameTooltip):find("Saved sets?: "), "slot: set line kept");

    -- Alt on the sheet (Blizzard's flyout key)
    H.modifiers.alt = true;
    H.fire("MODIFIER_STATE_CHANGED", "LALT", 1);
    H.assertEq(shownTooltips(), "GameTooltip", "Alt on a slot: still one tooltip");
    H.modifiers.alt = false;
    H.fire("MODIFIER_STATE_CHANGED", "LALT", 0);
    H.mouseLeave(CharacterFinger0Slot);
    H.advance(0.3);
    H.assertEq(shownTooltips(), "", "slot left");

    -- a hover-bar option: itself + the ring worn in THIS slot, never the other ring or the set's rings
    local quick = hoverOption(H, CharacterFinger0Slot, 11, "ringC");
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "option: item + equipped");
    H.assertEq((GameTooltip:GetItem()), "Band of Fury", "option tooltip");
    H.assertFalse(tooltipText(GameTooltip):find("L-Alt", 1, true), "option: no L-Alt hint");
    assertEquippedTooltip(H, "Band of Stone", {ITEM_DELTA_DESCRIPTION, "Band of Fury instead of Band of Stone"},
        "ring 1 bar");
    H.modifiers.alt = true;
    H.fire("MODIFIER_STATE_CHANGED", "LALT", 1);
    H.modifiers.alt = false;
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "Alt on an option: unchanged");
    leaveOption(H, quick);
    H.assertEq(shownTooltips(), "", "option left: both hidden");

    -- Shift (Blizzard's comparison of both rings): still only the bar's own slot
    H.modifiers.shift = true;
    quick = hoverOption(H, CharacterFinger0Slot, 11, "ringC");
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "Shift on an option: no Blizzard comparison");
    ShoppingTooltip1:Show(); -- Blizzard compares again on a data refresh (TOOLTIP_DATA_UPDATE)
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "Shift: a refreshed comparison goes too");
    leaveOption(H, quick);
    H.modifiers.shift = false;

    -- alwaysCompareItems: the same on the bar; the slot keeps Blizzard's suppression; elsewhere Blizzard compares
    H.cvars.alwaysCompareItems = "1";
    quick = hoverOption(H, CharacterFinger0Slot, 11, "ringC");
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "alwaysCompareItems on an option");
    leaveOption(H, quick);
    H.mouseEnter(CharacterFinger0Slot);
    H.advance(0.05);
    H.assertEq(shownTooltips(), "GameTooltip", "alwaysCompareItems on a slot");
    H.mouseLeave(CharacterFinger0Slot);
    H.advance(0.3);
    H.hoverBagItem(ringBag, ringSlot);
    H.assertTrue(ShoppingTooltip1:IsShown() and ShoppingTooltip2:IsShown(), "bag item: Blizzard's comparison untouched");
    hideTooltips();
    H.cvars.alwaysCompareItems = nil;

    -- ring 2 bar: the option worn in ring 1 against the ring worn in ring 2; the click only swaps them (no stat changes)
    quick = hoverOption(H, CharacterFinger1Slot, 12, "ringA");
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "ring 2 bar");
    assertEquippedTooltip(H, "Band of Iron", false, "ring 2 bar, worn option");
    leaveOption(H, quick);

    -- a two-hander on the main-hand bar takes the off hand off too: Blizzard's two-item stat changes
    H.assertEquipped(16, "sword");
    H.assertEquipped(17, "shield");
    quick = hoverOption(H, CharacterMainHandSlot, 16, "greatsword");
    H.assertEq(shownTooltips(), "GameTooltip,GQ_EquippedTooltip", "two-hander");
    assertEquippedTooltip(H, "Blade of Testing", {ITEM_DELTA_MULTIPLE_COMPARISON_DESCRIPTION,
        "Greatsword of Testing instead of Blade of Testing and Wall of Testing"}, "two-hander over sword + shield");
    leaveOption(H, quick);
    quick = hoverOption(H, CharacterMainHandSlot, 16, "mace");
    assertEquippedTooltip(H, "Blade of Testing", {ITEM_DELTA_DESCRIPTION, "Mace of Testing instead of Blade of Testing"},
        "one-hander: the main hand only");
    H.assertFalse(tooltipText(GQ_EquippedTooltip):find("Wall of Testing", 1, true), "one-hander: shield not counted");
    leaveOption(H, quick);

    -- a slot with nothing worn: the option alone, and Blizzard's Shift comparison stays (GQ has nothing to show)
    PickupInventoryItem(12);
    PutItemInBackpack();
    H.advance(0.5);
    H.assertEquipped(12, nil, "ring 2 taken off");
    quick = hoverOption(H, CharacterFinger1Slot, 12, "ringC");
    H.assertEq(shownTooltips(), "GameTooltip", "empty slot: no equipped tooltip");
    leaveOption(H, quick);
    H.modifiers.shift = true;
    quick = hoverOption(H, CharacterFinger1Slot, 12, "ringC");
    H.assertEq(shownTooltips(), "GameTooltip,ShoppingTooltip1", "empty slot + Shift: Blizzard's comparison kept");
    leaveOption(H, quick);
    H.modifiers.shift = false;

    -- bag items afterwards: still one tooltip
    H.hoverBagItem(ringBag, ringSlot);
    H.assertEq(shownTooltips(), "GameTooltip", "bag item afterwards");
    hideTooltips();
    H.closeCharacterFrame();
    H.advance(0.5);

    -- what 1.0.0 saved for the L-Alt comparison (a picked set, the two options)
    GQ_DATA[gq:GetRealmName()][gq:GetCharName()].FIELD_COMPARISON_SETNAME = "pve";
    GQ_OPTIONS.OPT_SET_ITEM_COMPARISON, GQ_OPTIONS.OPT_SET_ITEM_COMPARISON_SHOW_HINT = true, true;
end

local function relog(H, gq)
    H.advance(1);
    H.assertEq(GQ_DATA[gq:GetRealmName()][gq:GetCharName()].FIELD_COMPARISON_SETNAME, nil, "picked set dropped");
    H.assertEq(GQ_OPTIONS.OPT_SET_ITEM_COMPARISON, nil, "option dropped");
    H.assertEq(GQ_OPTIONS.OPT_SET_ITEM_COMPARISON_SHOW_HINT, nil, "hint option dropped");
    H.assertTrue(tContains(gq:LoadSetNames(), "pve") and tContains(gq:LoadSetNames(), "pvp"), "sets kept");
    H.openCharacterFrame();
    H.advance(0.5);
    local ringBag, ringSlot = bagLocation(H, "ringC");
    H.hoverBagItem(ringBag, ringSlot);
    H.assertEq(shownTooltips(), "GameTooltip", "bag item after relog: one tooltip");
    hideTooltips();
    H.assertNoUiErrors();
end

return {
    run = run,
    relog = relog,
};
