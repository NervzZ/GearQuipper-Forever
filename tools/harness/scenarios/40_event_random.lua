-- (af) Random orders of paired events with fights, deaths, casts, a spell cursor and spec changes in between, compared with
-- a plain stack of the open events: once everything has settled, the last opened event's set is worn (else the spec's).
-- Each set changes one armour piece, so nothing overtakes in combat. The seed is fixed: a failure repeats.
-- "gear": the closing events are bound to [Previous equipment], and the player changes the necklace by hand, which no
-- set knows: it must come back with the gear of before each event.
local PIECES = {Head = {"headB", 1}, Chest = {"chestB", 5}, Legs = {"legsB", 7}, Feet = {"feetB", 8},
    Hands = {"handsB", 10}, Back = {"backB", 15}, Ring = {"ringC", 11}, Trinket = {"trinketC", 13}};
local ROUNDS, STEPS = 120, 8;

local function run(H, gq, exact)
    if exact then
        H.defineItem({key = "neckHand", name = "Necklace by Hand", equipLoc = "INVTYPE_NECK"});
        H.give("neckHand");
    end
    H.advance(1);
    gq:SaveSet("World", false);
    for name, piece in pairs(PIECES) do
        H.playerEquip(piece[1], piece[2]);
        H.advance(0.5);
        gq:SaveSet(name, false);
        H.switchTo(gq, "World");
    end
    gq:SetEventsEnabled(true);

    local openedSet, opener = {}, {}; -- opening event -> set; closing event -> its opening event
    local function pair(enterEvent, leaveEvent, setName, subType)
        for eventType, target in pairs({[enterEvent] = setName, [leaveEvent] = exact and gq.KEYWORD_PREVIOUSEQUIPMENT or
            gq.KEYWORD_PREVIOUS}) do
            gq:SaveEventBinding({[gq.FIELD_TYPE] = eventType, [gq.FIELD_NAME] = target, [gq.FIELD_SUBTYPE] = subType,
                [gq.FIELD_PVE] = true, [gq.FIELD_PVP] = true, [gq.FIELD_BATTLEGROUND] = true});
        end
        openedSet[enterEvent], opener[leaveEvent] = setName, enterEvent;
    end
    pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Head");
    pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Chest");
    pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Legs");
    pair(gq.EVENT_DUNGEON_ENTER, gq.EVENT_DUNGEON_LEAVE, "Feet");
    pair(gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Hands");
    pair(gq.EVENT_ZONE_ENTER, gq.EVENT_ZONE_LEAVE, "Back", gq:GetZoneInfo(1429));
    pair(gq.EVENT_PVP_ENABLE, gq.EVENT_PVP_DISABLE, "Ring");
    for group, setName in ipairs({"World", "Trinket"}) do
        gq:SaveEventBinding({[gq.FIELD_TYPE] = gq.EVENT_TALENTS_CHANGED, [gq.FIELD_NAME] = setName,
            [gq.FIELD_SUBTYPE] = {name = gq:GetTalentSpecializations()[group], spellId = group},
            [gq.FIELD_PVE] = true, [gq.FIELD_PVP] = true, [gq.FIELD_BATTLEGROUND] = true});
    end

    -- the model follows the events GearQuipper has noticed
    local open, base, trace = {}, "World", {};
    -- neck: worn once all is settled; open[i].neck: worn before that event, nil: outdated by a spec change
    local neck, necksByHand = "neckA", 0;
    local runEventBinding = gq.RunEventBinding;
    gq.RunEventBinding = function(self, eventType, eventSubType, binding, ...)
        if binding then
            trace[#trace + 1] = "<" .. eventType:gsub("EVENT_", "") .. ">";
            if eventType == gq.EVENT_TALENTS_CHANGED then
                base = binding[gq.FIELD_NAME];
                neck = "neckA";
                for _, entry in ipairs(open) do
                    entry.setName, entry.neck = base, nil;
                end
            else
                local key = opener[eventType] or eventType;
                for i = #open, 1, -1 do
                    if open[i].key == key then
                        local closed = table.remove(open, i);
                        if open[i] then
                            open[i].neck = closed.neck;
                        elseif closed.neck or closed.setName ~= base then
                            neck = closed.neck or "neckA";
                        end -- else the spec's set is on already: nothing to go back to
                    end
                end
                if openedSet[eventType] then
                    open[#open + 1] = {key = key, setName = openedSet[eventType], neck = neck};
                    neck = "neckA";
                end
            end
        end
        return runEventBinding(self, eventType, eventSubType, binding, ...);
    end;

    local seed = 1;
    local function random(n)
        seed = (seed * 1103 + 12345) % 1048573;
        return math.floor(seed / 7) % n + 1;
    end
    local player, zones, waits = H.player, {"stormwind", "elwynn", "deadmines", "wsg"}, {0, 0.05, 0.15, 0.3, 0.6, 1.5, 4};
    local steps = {
        function() H.setSwimming(not player.swimming); return "swim"; end,
        function() H.setMounted(not player.mounted); return "mount"; end,
        function() H.setGroup(not player.inGroup, false); return "party"; end,
        function() H.setPvP(not player.pvp); return "pvp"; end,
        function()
            local zone = zones[random(#zones)];
            if not H.combat and H.zone ~= H.zones[zone] then
                H.setZone(zone);
                return zone;
            end
        end,
        function()
            if not player.dead then
                H.setCombat(not H.combat);
                return "combat";
            end
        end,
        function()
            if not player.casting and not player.dead then
                H.cast(8690, 1.5);
                return "cast";
            end
        end,
        function()
            if player.dead then
                player.dead = false;
                H.fire("PLAYER_UNGHOST");
                return "alive";
            elseif not player.casting then
                H.setDead(true);
                H.setCombat(false);
                H.fire("PLAYER_ALIVE");
                return "dead";
            end
        end,
        function()
            H.spellTargeting = not H.spellTargeting and "Disenchant" or nil;
            return "cursor";
        end,
        function()
            if not H.combat and not player.dead and not player.casting then
                H.setSpecGroup(3 - player.specGroup);
                return "spec";
            end
        end,
        exact and function()
            if not H.combat and not player.dead and not player.casting and not H.spellTargeting and
                not gq:IsSwitching() and not gq:IsSwitchQueued() then
                neck = neck == "neckA" and "neckHand" or "neckA";
                necksByHand = necksByHand + 1;
                H.playerEquip(neck, 2);
                return "neck";
            end
        end or nil
    };

    for round = 1, ROUNDS do
        seed = 9991 + round * 7919;
        trace = {};
        for _ = 1, STEPS do
            local wait = waits[random(#waits)];
            local step = tostring((steps[random(#steps)]()));
            trace[#trace + 1] = step .. "+" .. wait;
            H.advance(wait);
        end
        H.spellTargeting = nil;
        H.setCombat(false);
        if player.dead then
            player.dead = false;
            H.fire("PLAYER_UNGHOST");
        end
        H.advance(15);
        local expected, msg = open[#open] and open[#open].setName or base, "round " .. round .. ": " ..
            table.concat(trace, " ");
        H.assertEq(gq:LoadCurrentSetName(), expected, msg);
        if exact then
            local worn = {};
            for slot, itemKey in pairs(H.SET_A) do
                worn[slot] = itemKey;
            end
            worn[2] = neck;
            if PIECES[expected] then
                worn[PIECES[expected][2]] = PIECES[expected][1];
            end
            H.assertWearing(worn, "items: " .. msg);
        else
            H.assertTrue(gq:IsSetComplete(expected), "items: " .. msg);
        end
        H.assertFalse(gq:IsSwitching() or gq:IsSwitchQueued(), "settled: " .. msg);
    end
    H.assertEq(#H.spellTargets, 0, "items hit by the spell cursor");
    H.assertTrue(not exact or necksByHand > ROUNDS / 4, "necklace changed by hand often enough: " .. necksByHand);
end

local function runExact(H, gq)
    run(H, gq, true);
end

-- Weapon sets, which change in combat and overtake others, partial sets and one set for two events, all bound to
-- [Previous equipment]. Each round starts in World with a necklace by hand; once every event has ended, exactly that is
-- worn again.
local MIXED_ROUNDS = 300;
local function runMixed(H, gq)
    H.defineItem({key = "neckHand", name = "Necklace by Hand", equipLoc = "INVTYPE_NECK"});
    H.give("neckHand");
    H.advance(1);
    gq:SaveSet("World", false);
    local function save(name, items, partial)
        for slot, itemKey in pairs(items) do
            H.playerEquip(itemKey, slot);
        end
        H.advance(0.5);
        gq:SaveSet(name, false);
        if partial then
            gq:SavePartialOption(name, true);
            for slot = 0, 19 do
                gq:SaveSlotState(slot, items[slot] ~= nil, false, name);
            end
        end
        H.switchTo(gq, "World");
    end
    save("Mace", {[16] = "mace"});
    save("Cloak", {[15] = "backB"});
    save("Ride", {[8] = "feetB", [10] = "handsB"}, true);
    save("Orb", {[17] = "orb"}, true);
    save("DPS", H.SET_B_PIECES);

    local function pair(enterEvent, leaveEvent, setName, subType)
        for eventType, target in pairs({[enterEvent] = setName, [leaveEvent] = gq.KEYWORD_PREVIOUSEQUIPMENT}) do
            gq:SaveEventBinding({[gq.FIELD_TYPE] = eventType, [gq.FIELD_NAME] = target, [gq.FIELD_SUBTYPE] = subType,
                [gq.FIELD_PVE] = true, [gq.FIELD_PVP] = true, [gq.FIELD_BATTLEGROUND] = true});
        end
    end
    pair(gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Ride");
    pair(gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    pair(gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Orb");
    pair(gq.EVENT_AFK_ENABLE, gq.EVENT_AFK_DISABLE, "Mace");
    pair(gq.EVENT_ZONE_ENTER, gq.EVENT_ZONE_LEAVE, "DPS", gq:GetZoneInfo(1429));
    pair(gq.EVENT_DUNGEON_ENTER, gq.EVENT_DUNGEON_LEAVE, "Cloak");

    local start = {};
    for slot, itemKey in pairs(H.SET_A) do
        start[slot] = itemKey;
    end
    start[2] = "neckHand";
    local seed = 1;
    local function random(n)
        seed = (seed * 1103 + 12345) % 1048573;
        return math.floor(seed / 7) % n + 1;
    end
    local player, zones, waits = H.player, {"stormwind", "elwynn", "deadmines"}, {0, 0.05, 0.15, 0.3, 0.6, 1.5, 4};
    local ends = {
        function() H.setSwimming(false); return "emerge"; end,
        function() H.setMounted(false); return "dismount"; end,
        function() H.setGroup(false, false); return "leave party"; end,
        function() H.setAFK(false); return "back"; end,
        function()
            if H.zone ~= H.zones.stormwind then
                H.setZone("stormwind");
            end
            return "stormwind";
        end
    };
    local steps = {
        function() H.setSwimming(not player.swimming); return "swim"; end,
        function() H.setMounted(not player.mounted); return "mount"; end,
        function() H.setGroup(not player.inGroup, false); return "party"; end,
        function() H.setAFK(not player.afk); return "afk"; end,
        function()
            local zone = zones[random(#zones)];
            if not H.combat and H.zone ~= H.zones[zone] then
                H.setZone(zone);
                return zone;
            end
        end,
        function() H.setCombat(not H.combat); return "combat"; end,
        function()
            if not player.casting then
                H.cast(8690, 1.5);
                return "cast";
            end
        end
    };
    for round = 1, MIXED_ROUNDS do
        seed = 777 + round * 7919;
        gq:SetEventsEnabled(false);
        H.switchTo(gq, "World");
        H.playerEquip("neckHand", 2);
        H.advance(0.5);
        gq:SetEventsEnabled(true);
        local trace = {};
        for _ = 1, 3 + round % 5 do
            local wait = waits[random(#waits)];
            local step = tostring((steps[random(#steps)]()));
            trace[#trace + 1] = step .. "+" .. wait;
            H.advance(wait);
        end
        H.setCombat(false);
        H.advance(12);
        local first = random(#ends);
        for i = 0, #ends - 1 do
            trace[#trace + 1] = ends[(first + i - 1) % #ends + 1]();
            H.advance(6);
        end
        local msg = "round " .. round .. ": " .. table.concat(trace, " ");
        H.assertEq(gq:LoadCurrentSetName(), "World", msg);
        H.assertWearing(start, msg);
        H.assertFalse(gq:IsSwitching() or gq:IsSwitchQueued(), "settled: " .. msg);
    end
end

return {
    variants = {{name = "no latency", latency = 0, run = run}, {name = "latency", latency = 0.3, run = run},
        {name = "gear, no latency", latency = 0, run = runExact}, {name = "gear, latency", latency = 0.3, run = runExact},
        {name = "mixed sets, no latency", latency = 0, run = runMixed}, {name = "mixed sets, latency", latency = 0.3, run = runMixed}}
};
