-- (ag) Saved data per character on Forever: names are first name + surname (UnitName returns both, GetRealmName() is
-- ""), and GearQuipper 1.2.0 keyed its data by the first name, so every character sharing a first name shared one
-- entry. Each character now has its own entry under its full name. At login it takes the sets of the old shared entry
-- whose items it mostly carries (worn or in the bags; a partial set counts its ticked slots) with their event bindings;
-- its first claim also takes the sets without items and the bindings to no set. Sets nobody carries stay: opening the
-- bank counts the bank too, closing it counts what was taken out; the old entry goes once it has no set left. An alt
-- carrying none of the items starts with its own Default set, and the old entry stays. Kept: a set the character
-- already has under that name, its own binding for the same event, and the key of a character without a surname.
-- The name may also come as "First Surname" in one string (Blizzard's NameUtil splits it).
local OLD, MAIN, ALT = "Testchar", "Testchar Main", "Testchar Alt";
local CLAIM_LINE = "^%[GearQuipper%] Sets saved for every character named Testchar now belong to this character: ";

-- item strings as GearQuipper stores them (c:NormalizeItemString: fields 2..9, then the bonus ids)
local function stored(H, key)
    local def = H.items[key];
    local s = "item:" .. def.id .. ":::::::";
    if def.bonus and #def.bonus > 0 then
        s = s .. ":::::" .. #def.bonus .. ":" .. table.concat(def.bonus, ":");
    end
    return s;
end

local function set(H, map, extra)
    local slots = {};
    for slot = 1, 19 do
        slots[slot] = map[slot] and stored(H, map[slot]) or "VALUE_NONE";
    end
    local s = {FIELD_SLOTS = slots, FIELD_SLOTSTATES = {}, FIELD_OPT_PARTIAL = false};
    for k, v in pairs(extra or {}) do
        s[k] = v;
    end
    return s;
end

local function binding(eventType, setName)
    return {FIELD_TYPE = eventType, FIELD_NAME = setName, FIELD_PVE = true, FIELD_PVP = true, FIELD_ENABLED = true};
end

-- the entry 1.2.0 shared between every "Testchar ..." character: the main's Tank (worn) and DPS (B pieces in the
-- bags), a Dual set nobody carries, an item-less Naked set; one binding per set plus [Previous set] and
-- [Previous equipment]
local function sharedEntry(H)
    return {
        FIELD_SETS = {
            Tank = set(H, H.SET_A, {FIELD_COLOR = "66b3ff"}),
            DPS = set(H, H.SET_B),
            Dual = set(H, {[16] = "mainhand", [17] = "offhandBlade"}),
            Naked = set(H, {}),
            ["$PREVIOUSEQUIPMENT"] = set(H, H.SET_A),
        },
        FIELD_EVENTS = {binding("EVENT_MOUNT", "Tank"), binding("EVENT_PARTY_JOIN", "Dual"),
            binding("EVENT_DISMOUNT", "$PREVIOUS"), binding("EVENT_RAID_JOIN", "$PREVIOUSEQUIPMENT"),
            binding("EVENT_PARTY_LEAVE", "DPS")},
        FIELD_EVENTS_ENABLED = true,
        FIELD_CURRENTSET = "Tank",
        FIELD_LASTSET = "DPS",
        FIELD_INVENTORY = {}, FIELD_BANK = {}, FIELD_IGNOREDSLOTS = {},
    };
end

local function otherEntry(H)
    return {FIELD_SETS = {Default = set(H, {[5] = "chestB"})}, FIELD_EVENTS = {}, FIELD_CURRENTSET = "Default"};
end

-- SavedVariables of a 1.2.0 account on Forever (realm key ""); the client loads them before ADDON_LOADED
local function forever(H, surname, extra)
    H.player.realm = "";
    H.player.surname = surname;
    GQ_DATA = {[""] = {[OLD] = sharedEntry(H), Otherchar = otherEntry(H)}};
    GQ_OPTIONS = {OPT_VERSION = 56};
    for name, entry in pairs(extra or {}) do
        GQ_DATA[""][name] = entry;
    end
end

local function realm()
    return GQ_DATA[""];
end

local function sorted(t)
    local list = {};
    for k in pairs(t or {}) do
        list[#list + 1] = k;
    end
    table.sort(list);
    return table.concat(list, ",");
end

local function bindingTargets(list)
    local names = {};
    for _, b in ipairs(list or {}) do
        names[#names + 1] = b.FIELD_NAME;
    end
    return table.concat(names, ",");
end

local function assertOtherUntouched(H)
    H.assertEq(sorted(realm().Otherchar.FIELD_SETS), "Default", "another character's entry untouched");
    H.assertEq(realm().Otherchar.FIELD_CURRENTSET, "Default");
end

return {
    variants = {
        {
            name = "main takes its sets",
            setup = function(H)
                forever(H, "Main");
            end,
            run = function(H, gq)
                local panel = H.include("helpers/gq_panel.lua");
                H.advance(1);
                H.assertEq(gq:GetCharName(), MAIN, "keyed by the full name");
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Naked,Tank",
                    "carried sets + the item-less one, no Default");
                H.assertTrue(realm()[MAIN].FIELD_SETS["$PREVIOUSEQUIPMENT"], "its own previous equipment");
                H.assertEq(gq:LoadCurrentSetName(), "Tank", "current set carried over");
                H.assertEq(gq:LoadPreviousSetName(), "DPS", "previous set carried over");
                H.assertEq(GQ_PaperDollLabel.name:GetText(), "Tank", "label shows the current set");
                H.assertTrue(gq:IsSetComplete("Tank"), "the stored items match the worn gear");
                H.assertEq(gq:LoadSetColor("Tank"), "66b3ff", "the set keeps its fields");
                H.assertEq(bindingTargets(gq:LoadEventBindings()), "Tank,$PREVIOUS,$PREVIOUSEQUIPMENT,DPS",
                    "bindings of its sets and to no set, in order");
                H.assertTrue(gq:IsEventsEnabled(), "event bindings stay on");
                H.assertChat(CLAIM_LINE .. "DPS, Naked, Tank%.$", "chat names the sets");

                local old = realm()[OLD];
                H.assertEq(sorted(old.FIELD_SETS), "$PREVIOUSEQUIPMENT,Dual", "the uncarried set stays");
                H.assertEq(bindingTargets(old.FIELD_EVENTS), "Dual", "with its binding");
                assertOtherUntouched(H);

                panel.open();
                H.assertEq(table.concat(panel.setNames(), ","), "DPS,Naked,Tank", "panel lists its sets");
                panel.close();

                -- a later login carrying the Dual items (e.g. taken from the bank) takes the last set
                H.give("mainhand");
                H.give("offhandBlade");
                H.clearChat();
                gq:ClaimSharedSets();
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Dual,Naked,Tank", "Dual taken from the bags");
                H.assertEq(bindingTargets(gq:LoadEventBindings()), "Tank,$PREVIOUS,$PREVIOUSEQUIPMENT,DPS,Dual",
                    "with its binding");
                H.assertEq(realm()[OLD], nil, "old entry gone once no set is left");
                H.assertChat(CLAIM_LINE .. "Dual%.$");
                H.clearChat();
                gq:ClaimSharedSets();
                H.assertNoChat("now belong", "nothing left to take");

                gq:SaveSet("New", false);
                H.assertTrue(realm()[MAIN].FIELD_SETS.New, "new sets go to the full name");
                H.assertNoUiErrors();
            end
        },
        {
            name = "alt carries none of the items",
            noDefaultCharacter = true,
            setup = function(H)
                forever(H, "Alt");
                H.equip("shirt", 4); -- the main's sets have this shirt too: 1 item of 19 claims nothing
                H.equip("gun", 18);
                H.give("thrown");
            end,
            run = function(H, gq)
                local panel = H.include("helpers/gq_panel.lua");
                H.advance(1);
                H.assertEq(gq:GetCharName(), ALT);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "Default", "own Default set only");
                H.assertEq(gq:LoadCurrentSetName(), "Default");
                H.assertEq(#gq:LoadEventBindings(), 0, "none of the main's bindings");
                H.assertFalse(gq:IsEventsEnabled(), "event bindings off (default)");
                H.assertNoChat("now belong");
                local old = realm()[OLD];
                H.assertEq(sorted(old.FIELD_SETS), "$PREVIOUSEQUIPMENT,DPS,Dual,Naked,Tank", "old entry untouched");
                H.assertEq(bindingTargets(old.FIELD_EVENTS), "Tank,Dual,$PREVIOUS,$PREVIOUSEQUIPMENT,DPS");
                H.assertEq(old.FIELD_CURRENTSET, "Tank");
                assertOtherUntouched(H);
                panel.open();
                H.assertEq(table.concat(panel.setNames(), ","), "Default", "panel lists only the alt's set");
                panel.close();
                H.assertNoUiErrors();
            end
        },
        {
            name = "a set of the same name stays the character's own",
            setup = function(H)
                forever(H, "Main", {[MAIN] = {FIELD_SETS = {Tank = set(H, {[1] = "headB"})}, FIELD_EVENTS = {},
                    FIELD_CURRENTSET = "Tank"}});
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Naked,Tank");
                H.assertEq(gq:LoadSlot(1, "Tank"), stored(H, "headB"), "own Tank kept");
                H.assertEq(gq:LoadSlot(2, "Tank"), "VALUE_NONE", "not replaced by the old Tank");
                H.assertEq(gq:LoadCurrentSetName(), "Tank", "own current set kept");
                H.assertEq(bindingTargets(gq:LoadEventBindings()), "$PREVIOUS,$PREVIOUSEQUIPMENT,DPS",
                    "the old Tank binding stays");
                H.assertChat(CLAIM_LINE .. "DPS, Naked%.$");
                local old = realm()[OLD];
                H.assertEq(sorted(old.FIELD_SETS), "$PREVIOUSEQUIPMENT,Dual,Tank");
                H.assertEq(bindingTargets(old.FIELD_EVENTS), "Tank,Dual");
                H.assertNoUiErrors();
            end
        },
        {
            name = "character without a surname keeps its entry",
            setup = function(H)
                forever(H, nil);
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(gq:GetCharName(), OLD, "the first name is the full name");
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Dual,Naked,Tank", "its sets as before");
                H.assertEq(bindingTargets(gq:LoadEventBindings()), "Tank,Dual,$PREVIOUS,$PREVIOUSEQUIPMENT,DPS");
                H.assertNoChat("now belong");
                assertOtherUntouched(H);
                H.assertNoUiErrors();
            end
        },
        {
            name = "full name in one string",
            setup = function(H)
                forever(H, nil);
                H.player.name = MAIN;
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(gq:GetCharName(), MAIN);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Naked,Tank", "takes the sets by the first name");
                H.assertChat(CLAIM_LINE .. "DPS, Naked, Tank%.$");
                H.assertNoUiErrors();
            end
        },
        {
            name = "partial sets count their ticked slots",
            setup = function(H)
                forever(H, "Main");
                local sets = realm()[OLD].FIELD_SETS;
                -- weapons only (in the bags); untouched slots keep armour the character no longer has
                sets.Weapons = set(H, {[16] = "mace", [17] = "orb", [11] = "twinRing", [12] = "uniqueRing",
                    [18] = "gun"}, {FIELD_OPT_PARTIAL = true, FIELD_SLOTSTATES = {[16] = true, [17] = true}});
                -- a ticked blade nobody carries; the untouched slots hold the worn set A
                local stale = {};
                for slot, key in pairs(H.SET_A) do
                    stale[slot] = key;
                end
                stale[16] = "twinBlade";
                sets.Stale = set(H, stale, {FIELD_OPT_PARTIAL = true, FIELD_SLOTSTATES = {[16] = true}});
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Naked,Tank,Weapons",
                    "the weapons set by its ticked slots, not the stale one");
                H.assertEq(sorted(realm()[OLD].FIELD_SETS), "$PREVIOUSEQUIPMENT,Dual,Stale");
                H.assertNoUiErrors();
            end
        },
        {
            name = "its own binding for the same event wins",
            setup = function(H)
                forever(H, "Main", {[MAIN] = {FIELD_SETS = {Mine = set(H, {[1] = "headB"})},
                    FIELD_EVENTS = {binding("EVENT_MOUNT", "Mine")}, FIELD_CURRENTSET = "Mine"}});
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Mine,Naked,Tank");
                H.assertEq(bindingTargets(gq:LoadEventBindings()), "Mine,$PREVIOUS,$PREVIOUSEQUIPMENT,DPS",
                    "the old mount binding is dropped, not a second one for the same event");
                H.assertEq(gq:LoadCurrentSetName(), "Mine", "own current set kept");
                H.assertEq(bindingTargets(realm()[OLD].FIELD_EVENTS), "Dual");
                H.assertNoUiErrors();
            end
        },
        {
            name = "sets in the bank come over at the bank",
            setup = function(H)
                forever(H, "Main");
                H.give("mainhand", {bag = H.bank.tabs[1]});
                H.give("offhandBlade", {bag = H.bank.tabs[1]});
                realm()[OLD].FIELD_SETS.Gun = set(H, {[18] = "gun"});
                table.insert(realm()[OLD].FIELD_EVENTS, binding("EVENT_STEALTH", "Gun"));
            end,
            run = function(H, gq)
                local panel = H.include("helpers/gq_panel.lua");
                H.advance(1);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Naked,Tank", "bank closed at login");
                panel.open();
                H.clearChat();
                H.openBank();
                H.assertEq(table.concat(panel.setNames(), ","), "DPS,Dual,Naked,Tank",
                    "the open panel lists the set right away");
                H.assertChat(CLAIM_LINE .. "Dual%.$");

                panel.tab("Events");
                H.advance(0.2);
                local rows = #panel.bindingRows();
                H.give("gun"); -- taken out of the bank
                H.closeBank();
                H.assertEq(#panel.bindingRows(), rows + 1, "the open Events tab lists the taken binding");
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Dual,Gun,Naked,Tank");
                H.assertEq(realm()[OLD], nil, "old entry gone");
                panel.close();
                H.assertNoUiErrors();
            end
        },
        {
            name = "unreadable (secret) surname: the first name, as before",
            setup = function(H)
                forever(H, nil);
                H.player.surname = H.SECRET;
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(gq:GetCharName(), OLD);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "DPS,Dual,Naked,Tank");
                H.assertNoUiErrors();
            end
        },
        {
            name = "new character, no saved data",
            setup = function(H)
                H.player.realm = "";
                H.player.surname = "Main";
            end,
            run = function(H, gq)
                H.advance(1);
                H.assertEq(gq:GetCharName(), MAIN);
                H.assertEq(table.concat(gq:LoadSetNames(), ","), "Default");
                H.assertEq(sorted(GQ_DATA[""]), MAIN, "one entry, under the full name");
                H.assertNoUiErrors();
            end
        },
    },
};
