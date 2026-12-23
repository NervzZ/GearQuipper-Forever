-- (ae) The battleground tick of an event binding: inside a battleground only this tick counts, outside only PvE / PvP.
-- Bindings from before 1.4.0 have none and follow their PvP tick. The ticks can be changed on the binding's row.
local variants = {};
local function variant(name, run)
    variants[#variants + 1] = {
        name = name,
        run = function(H, gq)
            local ev = H.include("helpers/gq_events.lua");
            ev.prepare(gq);
            run(H, gq, ev);
        end
    };
end

local function swimOnce(H)
    H.setSwimming(true);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
end

-- ticks {pve, pvp, battleground} -> where the swim set is put on: open world, open world flagged for PvP, battleground
for _, case in ipairs({
    {ticks = {true, true, true}, world = true, flagged = true, battleground = true},
    {ticks = {true, true, false}, world = true, flagged = true, battleground = false},
    {ticks = {false, false, true}, world = false, flagged = false, battleground = true},
    {ticks = {true, false, true}, world = true, flagged = false, battleground = true},
    {ticks = {true, true}, world = true, flagged = true, battleground = true}, -- before 1.4.0
    {ticks = {true, false}, world = true, flagged = false, battleground = false},
    {ticks = {false, true}, world = false, flagged = true, battleground = true}}) do
    variant("ticks " .. tostring(case.ticks[1]) .. " " .. tostring(case.ticks[2]) .. " " .. tostring(case.ticks[3]),
        function(H, gq, ev)
            ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, case.ticks);
            swimOnce(H);
            ev.assertSwitches(case.world and "Swim, World" or "", "open world");
            H.setPvP(true);
            swimOnce(H);
            ev.assertSwitches(case.flagged and "Swim, World" or "", "flagged for PvP");
            H.setPvP(false);
            H.setZone("ab");
            H.advance(1);
            swimOnce(H);
            ev.assertSwitches(case.battleground and "Swim, World" or "", "battleground");
            ev.assertSet(gq, "World", "end");
        end);
end

-- the queue pops in the water: the battleground's set comes on, and leaving it does not bring the swim set back
variant("queue pops while swimming", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, {true, true, false});
    -- the events of the battleground itself have no such tick
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena", nil, {true, true, false});
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "swimming");
    H.setZone("ab");
    H.advance(3);
    ev.assertSet(gq, "Arena", "in the battleground");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "Arena", "out of the water in there");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "back in the open world");
end);

-- the same, but the other end comes first: the loading screen ends the riding before the battleground is noticed
variant("queue pops while riding", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Swim", nil, {true, true, false});
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena");
    H.setMounted(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "riding");
    H.player.mounted = false;
    H.setZone("ab");
    H.advance(3);
    ev.assertSet(gq, "Arena", "in the battleground");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "back in the open world, on foot");
    -- mounted up in the battleground's zone before it: the riding set is still on when the battleground ends
    H.setZone("ab");
    H.advance(3);
    gq:LoadEventBindings()[1][gq.FIELD_BATTLEGROUND] = true; -- mounting counts there, dismounting does not
    H.setMounted(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "riding in the battleground");
    H.setMounted(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "dismounting is ticked off");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the battleground");
end);

variant("form and rows", function(H, gq, ev)
    local panel = H.include("helpers/gq_panel.lua");
    panel.open();
    panel.tab("Events");
    GqAddEventBinding:Click("LeftButton");
    local pve, pvp, bg = GqUiFrameBindingForm_CbPVE, GqUiFrameBindingForm_CbPVP, GqUiFrameBindingForm_CbBattleground;
    H.assertTrue(bg:IsShown() and bg:GetChecked(), "ticked by default");
    H.assertEq(bg.Text:GetText(), "in battlegrounds");
    -- the battleground events have no such tick, and it alone is not enough for them
    H.pickDropdown(GqUiFrameBindingForm_EventPicker, "on entering battleground");
    H.pickDropdown(GqUiFrameBindingForm_SetPicker, "Arena");
    H.assertFalse(bg:IsShown(), "no tick for the battleground itself");
    pve:Click("LeftButton");
    pvp:Click("LeftButton");
    H.assertFalse(GqUiFrameBindingForm_BtnAdd:IsEnabled(), "needs PvE or PvP");
    pve:Click("LeftButton");
    pvp:Click("LeftButton");
    GqUiFrameBindingForm_BtnAdd:Click("LeftButton");
    -- battlegrounds only
    GqAddEventBinding:Click("LeftButton");
    H.pickDropdown(GqUiFrameBindingForm_EventPicker, "on submerge (water)");
    H.assertTrue(bg:IsShown() and pve:GetChecked() and pvp:GetChecked(), "a fresh form");
    H.pickDropdown(GqUiFrameBindingForm_SetPicker, "Swim");
    pve:Click("LeftButton");
    pvp:Click("LeftButton");
    H.assertTrue(GqUiFrameBindingForm_BtnAdd:IsEnabled(), "battlegrounds alone are enough");
    bg:Click("LeftButton");
    H.assertFalse(GqUiFrameBindingForm_BtnAdd:IsEnabled(), "nothing ticked");
    bg:Click("LeftButton");
    GqUiFrameBindingForm_BtnAdd:Click("LeftButton");
    local bindings = gq:LoadEventBindings();
    H.assertTrue(bindings[2][gq.FIELD_BATTLEGROUND] and not bindings[2][gq.FIELD_PVE] and
        not bindings[2][gq.FIELD_PVP], "saved");

    -- the rows
    local function picker(index)
        return panel.bindingRow(index).SituationPicker;
    end
    local function ticks(index)
        local list = {};
        for _, entry in ipairs(H.dropdownEntries(picker(index))) do
            H.assertTrue(entry.checkbox, "a tick box: " .. entry.text);
            list[#list + 1] = entry.text .. "=" .. tostring(entry.selected);
        end
        return table.concat(list, ", ");
    end
    H.assertEq(H.dropdownText(picker(1)), "Everywhere", "both of its ticks");
    H.assertEq(ticks(1), "in PvE situations=true, in PvP situations=true");
    H.assertEq(H.dropdownText(picker(2)), "BG");
    H.assertEq(ticks(2), "in PvE situations=false, in PvP situations=false, in battlegrounds=true");
    local lines = #H.chat;
    H.pickDropdown(picker(2), "in PvE situations");
    H.assertEq(H.dropdownText(picker(2)), "PvE + BG", "the text follows");
    H.assertEq(#H.chat, lines + 1, "one chat line");
    H.assertTrue(H.chat[#H.chat]:find("Saved event: on submerge (water)", 1, true), "told in chat like the set picker");
    H.pickDropdown(picker(2), "in PvP situations");
    H.assertEq(H.dropdownText(picker(2)), "Everywhere");
    H.pickDropdown(picker(2), "in battlegrounds");
    H.assertEq(H.dropdownText(picker(2)), "PvE + PvP");
    H.assertEq(gq:LoadEventBindings()[2][gq.FIELD_BATTLEGROUND], false, "saved in the binding");
    H.pickDropdown(picker(2), "in PvE situations");
    H.pickDropdown(picker(2), "in PvP situations");
    H.assertEq(H.dropdownText(picker(2)), "Never");
    H.closeMenus();

    -- a binding from before 1.4.0: shows what it does today; changing PvP leaves the battleground as it was
    gq:SaveEventBinding({[gq.FIELD_TYPE] = gq.EVENT_MOUNT, [gq.FIELD_NAME] = "Swim", [gq.FIELD_PVE] = true,
        [gq.FIELD_PVP] = true});
    gq:RefreshEventEntries();
    H.assertEq(H.dropdownText(picker(3)), "Everywhere");
    H.pickDropdown(picker(3), "in PvP situations");
    H.assertEq(H.dropdownText(picker(3)), "PvE + BG", "the battleground tick stays");
    H.closeMenus();

    -- locked with the other controls
    GqUiFrame_CbEnableEvents:Click("LeftButton");
    H.assertFalse(picker(3):IsEnabled(), "disabled with events off");
    GqUiFrame_CbEnableEvents:Click("LeftButton");
    H.assertTrue(picker(3):IsEnabled(), "enabled again");
    H.assertNoUiErrors();
end);

return {variants = variants};
