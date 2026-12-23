-- (af) Random orders of paired events with fights, deaths, casts, a spell cursor and spec changes in between, compared with
-- a plain stack of the open events: once everything has settled, the last opened event's set is worn (else the spec's).
-- Each set changes one armour piece, so nothing overtakes in combat. The seed is fixed: a failure repeats.
local PIECES = {Head = {"headB", 1}, Chest = {"chestB", 5}, Legs = {"legsB", 7}, Feet = {"feetB", 8},
    Hands = {"handsB", 10}, Back = {"backB", 15}, Ring = {"ringC", 11}, Trinket = {"trinketC", 13}};
local ROUNDS, STEPS = 120, 8;

local function run(H, gq)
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
        for eventType, target in pairs({[enterEvent] = setName, [leaveEvent] = gq.KEYWORD_PREVIOUS}) do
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
    local runEventBinding = gq.RunEventBinding;
    gq.RunEventBinding = function(self, eventType, eventSubType, binding, ...)
        if binding then
            trace[#trace + 1] = "<" .. eventType:gsub("EVENT_", "") .. ">";
            if eventType == gq.EVENT_TALENTS_CHANGED then
                base = binding[gq.FIELD_NAME];
                for _, entry in ipairs(open) do
                    entry.setName = base;
                end
            else
                local key = opener[eventType] or eventType;
                for i = #open, 1, -1 do
                    if open[i].key == key then
                        table.remove(open, i);
                    end
                end
                if openedSet[eventType] then
                    open[#open + 1] = {key = key, setName = openedSet[eventType]};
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
        end
    };

    for round = 1, ROUNDS do
        seed = 9991 + round * 7919;
        trace = {};
        for _ = 1, STEPS do
            local wait = waits[random(#waits)];
            trace[#trace + 1] = tostring((steps[random(#steps)]())) .. "+" .. wait;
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
        H.assertTrue(gq:IsSetComplete(expected), "items: " .. msg);
        H.assertFalse(gq:IsSwitching() or gq:IsSwitchQueued(), "settled: " .. msg);
    end
    H.assertEq(#H.spellTargets, 0, "items hit by the spell cursor");
end

return {
    variants = {{name = "no latency", latency = 0, run = run}, {name = "latency", latency = 0.3, run = run}}
};
