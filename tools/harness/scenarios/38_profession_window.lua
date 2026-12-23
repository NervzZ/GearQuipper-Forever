-- (ad) Opening and closing a profession window: any profession or a chosen one, changing the profession inside the open
-- window, someone else's profession, combat, crafting, and a Disenchant cursor that must never hit a set item.
local COOKING, ENCHANTING = {name = "Cooking", skillLineId = 185}, {name = "Enchanting", skillLineId = 333};
local ANY = {name = "Any profession", skillLineId = 0};

local variants = {};
local function variant(name, run, extra)
    local entry = {
        name = name,
        setup = function(H)
            H.learnProfession("enchanting");
            H.learnProfession("herbalism");
            H.learnProfession("cooking");
        end,
        run = function(H, gq)
            local ev = H.include("helpers/gq_events.lua");
            ev.prepare(gq);
            ev.pair = function(setName, profession)
                ev.bindPair(gq, gq.EVENT_PROFESSION_OPEN, gq.EVENT_PROFESSION_CLOSE, setName, profession);
            end;
            run(H, gq, ev);
        end
    };
    for key, value in pairs(extra or {}) do
        entry[key] = value;
    end
    variants[#variants + 1] = entry;
end

variant("any profession", function(H, gq, ev)
    ev.pair("Swim", ANY);
    H.openProfession("cooking");
    H.advance(3);
    ev.assertSet(gq, "Swim", "cooking");
    H.openProfession("enchanting", {closeFirst = true});
    H.advance(3);
    ev.assertSet(gq, "Swim", "enchanting");
    ev.assertSwitches("Swim", "the same binding for both");
    H.closeProfession();
    H.advance(3);
    ev.assertSet(gq, "World", "closed");
    H.openProfession("cooking", {linked = true});
    H.advance(3);
    H.closeProfession();
    H.advance(3);
    ev.assertSwitches("World", "someone else's profession does not count");
end);

for _, closeFirst in ipairs({true, false}) do
    variant("chosen professions" .. (closeFirst and ", close and show" or ", show only"), function(H, gq, ev)
        ev.pair("Swim", COOKING);
        ev.pair("DPS", ENCHANTING);
        H.openProfession("cooking");
        H.advance(3);
        ev.assertSet(gq, "Swim", "cooking");
        H.openProfession("enchanting", {closeFirst = closeFirst, lag = 0.3});
        H.advance(4);
        ev.assertSet(gq, "DPS", "enchanting");
        ev.assertSwitches("Swim, DPS", "straight from one to the other");
        H.closeProfession();
        H.advance(3);
        ev.assertSet(gq, "World", "closed: the set of before both");
        H.assertEq(gq:LoadPreviousSetName(), "DPS", "the previous set of before");
    end);
end

variant("one profession bound", function(H, gq, ev)
    ev.pair("Swim", COOKING);
    H.openProfession("enchanting");
    H.advance(3);
    ev.assertSwitches("", "not bound");
    H.openProfession("cooking");
    H.advance(3);
    ev.assertSet(gq, "Swim", "cooking");
    H.openProfession("enchanting");
    H.advance(3);
    ev.assertSet(gq, "World", "from cooking to a profession without a binding");
    H.closeProfession();
    H.advance(3);
    ev.assertSwitches("Swim, World", "all");
end);

variant("chosen one before any", function(H, gq, ev)
    ev.pair("Swim", ANY);
    ev.pair("Arena", ENCHANTING);
    H.openProfession("enchanting");
    H.advance(3);
    ev.assertSet(gq, "Arena", "enchanting");
    H.openProfession("cooking");
    H.advance(3);
    ev.assertSet(gq, "Swim", "cooking: any");
    H.closeProfession();
    H.advance(3);
    ev.assertSet(gq, "World", "closed");
    ev.assertSwitches("Arena, Swim, World", "all");
end);

variant("quick and in combat", function(H, gq, ev)
    ev.pair("DPS", ANY);
    H.openProfession("cooking");
    H.closeProfession();
    H.advance(2);
    ev.assertSwitches("", "opened and closed at once");
    H.openProfession("cooking", {lag = 0.6});
    H.advance(0.3);
    H.closeProfession();
    H.advance(2);
    ev.assertSwitches("", "closed before the profession was known");
    H.setCombat(true);
    H.openProfession("cooking");
    H.advance(1);
    H.assertTrue(gq:IsSwitchQueued(), "waits for the end of the fight");
    H.closeProfession();
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "World", "after the fight");
    ev.assertSwitches("", "opened and closed in one fight");
end);

variant("closed while crafting", function(H, gq, ev)
    ev.pair("Swim", COOKING);
    H.openProfession("cooking");
    H.advance(3);
    H.cast(2538, 3);
    H.advance(1);
    H.closeProfession();
    H.advance(1);
    H.assertEquipped(16, "mace", "the cast goes on");
    H.advance(4);
    ev.assertSet(gq, "World", "after the cast");
end);

-- Disenchant waits for its item: nothing is picked up until the cursor is gone and the cast is over
variant("spell cursor", function(H, gq, ev)
    ev.pair("DPS", ENCHANTING);
    H.spellTargeting = "Disenchant";
    H.openProfession("enchanting");
    H.advance(3);
    H.assertEq(#H.spellTargets, 0, "no item hit");
    H.assertWearing(H.SET_A, "waits for the cursor");
    H.assertTrue(gq:IsSwitchQueued(), "queued");
    for _, line in ipairs(H.chat) do
        H.assertFalse(line:find("interrupted"), "not even started: " .. line);
    end
    H.spellTargeting = nil; -- cancelled
    H.advance(4);
    ev.assertSet(gq, "DPS", "after the cursor");
    -- an item is chosen: the cast follows
    H.spellTargeting = "Disenchant";
    H.closeProfession();
    H.advance(1);
    H.spellTargeting = nil;
    H.cast(13262, 3);
    H.advance(1);
    H.assertWearing(H.SET_B, "waits for the cast");
    H.advance(5);
    ev.assertSet(gq, "World", "after the cast");
    H.assertEq(#H.spellTargets, 0, "no item hit at all");
end);

-- the cursor comes up while a switch is between two passes
variant("spell cursor during a switch", function(H, gq, ev)
    ev.pair("DPS", ENCHANTING);
    H.openProfession("enchanting");
    H.advance(4);
    ev.assertSet(gq, "DPS", "enchanting");
    -- from the two-hander to sword and shield: the off hand needs a second pass
    H.closeProfession();
    H.advance(0.2);
    H.assertTrue(gq:IsSwitching(), "on its way");
    H.spellTargeting = "Disenchant";
    H.advance(5);
    H.assertEq(#H.spellTargets, 0, "no item hit");
    H.assertFalse(H.inv[17], "the off hand still waits");
    H.spellTargeting = nil;
    H.advance(5);
    ev.assertSet(gq, "World", "done after the cursor");
end, {latency = 0.3});

-- an older waiting request must not come last
variant("two requests behind the cursor", function(H, gq, ev)
    H.spellTargeting = "Disenchant";
    gq:QueueSwitch("DPS");
    H.advance(1);
    H.spellTargeting = nil;
    gq:QueueSwitch("Arena"); -- before the queue has noticed
    H.advance(6);
    ev.assertSet(gq, "Arena", "the last request wins");
end);

-- the Events tab offers the character's own professions
variant("picker", function(H, gq, ev)
    local panel = H.include("helpers/gq_panel.lua");
    panel.open();
    panel.tab("Events");
    GqAddEventBinding:Click("LeftButton");
    H.pickDropdown(GqUiFrameBindingForm_EventPicker, "on opening profession window");
    local detail = GqUiFrameBindingForm_DetailPicker;
    H.assertTrue(detail:IsShown(), "detail");
    H.assertEq(H.dropdownText(detail), "< choose profession >");
    local names = {};
    for _, entry in ipairs(H.dropdownEntries(detail)) do
        names[#names + 1] = entry.text;
    end
    H.assertEq(table.concat(names, ", "), "Any profession, Cooking, Enchanting", "no window for Herbalism");
    H.pickDropdown(GqUiFrameBindingForm_SetPicker, "Swim");
    H.assertFalse(GqUiFrameBindingForm_BtnAdd:IsEnabled(), "needs a profession");
    H.pickDropdown(detail, "Cooking");
    H.assertFalse(GqUiFrameBindingForm_Detail2Picker:IsShown(), "no second detail");
    GqUiFrameBindingForm_BtnAdd:Click("LeftButton");
    H.assertEq(panel.bindingRow(1).Event:GetText(), "On opening profession window: Cooking");
    H.assertTrue(H.chat[#H.chat]:find("on opening profession window (Cooking)", 1, true), "chat names it");
    panel.close();
    H.openProfession("cooking");
    H.advance(3);
    ev.assertSet(gq, "Swim", "the binding works");
    H.assertNoUiErrors();
end);

variant("no professions", function(H, gq, ev)
    local choices = gq:GetProfessionChoices();
    H.assertEq(#choices, 1, "only any profession");
    C_TradeSkillUI = nil; -- the namespace is missing
    H.assertEq(#gq:GetProfessionChoices(), 1);
    H.fire("TRADE_SKILL_SHOW");
    H.advance(1);
    H.fire("TRADE_SKILL_CLOSE");
    H.advance(1);
    ev.assertSwitches("", "nothing");
end, {setup = function() end});

return {variants = variants};
