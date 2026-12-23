-- (ac) Entering and leaving a dungeon or a raid instance. Joining a group does nothing by itself, a corpse run is no
-- visit, and the instance decides over its zone.
local variants = {};
local function variant(name, run, extra)
    local entry = {
        name = name,
        run = function(H, gq)
            local ev = H.include("helpers/gq_events.lua");
            ev.prepare(gq);
            run(H, gq, ev);
        end
    };
    for key, value in pairs(extra or {}) do
        entry[key] = value;
    end
    variants[#variants + 1] = entry;
end

variant("dungeon and raid", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_DUNGEON_ENTER, gq.EVENT_DUNGEON_LEAVE, "DPS");
    ev.bindPair(gq, gq.EVENT_RAIDINSTANCE_ENTER, gq.EVENT_RAIDINSTANCE_LEAVE, "Arena");
    H.setGroup(true, false);
    H.setZone("elwynn");
    H.advance(3);
    ev.assertSwitches("", "a party in the open world");
    H.setZone("deadmines");
    H.advance(3);
    ev.assertSet(gq, "DPS", "in the dungeon");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "out of the dungeon");
    ev.assertSwitches("DPS, World", "dungeon");
    H.setGroup(true, true);
    H.setZone("onyxia");
    H.advance(3);
    ev.assertSet(gq, "Arena", "in the raid (an instance without a map)");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "out of the raid");
    H.setZone("wsg");
    H.advance(3);
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSwitches("Arena, World", "raid; a battleground is neither");
    -- straight from a dungeon into a raid
    H.setZone("deadmines");
    H.advance(3);
    H.setZone("onyxia");
    H.advance(6);
    ev.assertSet(gq, "Arena", "dungeon to raid");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "back in the open world");
end);

-- released outside, ran back in: the dungeon set stays on without a single switch
variant("corpse run", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_DUNGEON_ENTER, gq.EVENT_DUNGEON_LEAVE, "DPS");
    ev.bindPair(gq, gq.EVENT_ZONE_ENTER, gq.EVENT_ZONE_LEAVE, "Arena", gq:GetZoneInfo(1429));
    H.setZone("deadmines");
    H.advance(3);
    ev.assertSwitches("DPS", "in");
    H.setDead(true);
    H.advance(1);
    H.fire("PLAYER_ALIVE"); -- the spirit is released
    H.setZone("elwynn");
    H.advance(3);
    H.assertFalse(gq:IsSwitchQueued(), "nothing waits for the revival");
    H.setZone("deadmines");
    H.player.dead = false;
    H.fire("PLAYER_UNGHOST");
    H.advance(3);
    ev.assertSet(gq, "DPS", "back in the dungeon");
    ev.assertSwitches("", "corpse run");
    -- revived at the spirit healer: outside, in the zone's set
    H.setDead(true);
    H.setZone("elwynn");
    H.advance(1);
    H.player.dead = false;
    H.fire("PLAYER_UNGHOST");
    H.advance(4);
    ev.assertSet(gq, "Arena", "alive outside");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the zone too");
end);

-- a zone and the instance in it both have bindings
variant("zone and instance", function(H, gq, ev)
    H.setZone("elwynn");
    H.advance(1);
    ev.bind(gq, gq.EVENT_ZONE_ENTER, "Arena", gq:GetZoneInfo(1453));
    ev.bind(gq, gq.EVENT_ZONE_LEAVE, "Swim", gq:GetZoneInfo(1453));
    ev.bind(gq, gq.EVENT_DUNGEON_ENTER, "DPS");
    ev.bind(gq, gq.EVENT_DUNGEON_LEAVE, "World");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "Arena", "in the zone");
    H.setZone("deadmines");
    H.advance(6);
    ev.assertSet(gq, "DPS", "entering: the dungeon's set, not the zone's leaving set");
    H.setZone("stormwind");
    H.advance(6);
    ev.assertSet(gq, "Arena", "leaving: the set of the zone outside");
end);

-- logging in inside a dungeon is no entering; leaving it counts
variant("login inside", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_DUNGEON_ENTER, "Arena");
    ev.bind(gq, gq.EVENT_DUNGEON_LEAVE, "DPS");
    H.assertWearing(H.SET_A, "nothing at login");
    ev.assertSwitches("", "login");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "DPS", "left");
end, {
    setup = function(H)
        H.zone = H.zones.deadmines;
    end
});

-- the instance type cannot be read for a moment: no event, and none is lost
variant("unknown instance", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_DUNGEON_ENTER, gq.EVENT_DUNGEON_LEAVE, "DPS");
    H.setZone("deadmines");
    H.advance(3);
    ev.assertSet(gq, "DPS", "in");
    local isInInstance = IsInInstance;
    IsInInstance = function()
        error("not now");
    end;
    H.fire("ZONE_CHANGED");
    H.advance(1);
    ev.assertSet(gq, "DPS", "unknown is not outside");
    IsInInstance = isInInstance;
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "out");
end);

return {variants = variants};
