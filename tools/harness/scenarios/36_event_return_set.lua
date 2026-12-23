-- (ab) "[Previous set]" on an event goes back to the set worn before that event's counterpart (layers in
-- gearquipper-event-layers.lua): also when other events came and went in between, when both ends fall into one fight,
-- and when a set was changed by hand or by a spec change meanwhile. A switch asked for while dead runs once alive.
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

-- battleground > swimming (twice) > back out: leaving the battleground returns to World, not to the swim set
variant("nested", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena");
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.setZone("wsg");
    H.advance(3);
    ev.assertSet(gq, "Arena", "in the battleground");
    for round = 1, 2 do
        H.setSwimming(true);
        H.advance(3);
        ev.assertSet(gq, "Swim", "swimming " .. round);
        H.setSwimming(false);
        H.advance(3);
        ev.assertSet(gq, "Arena", "out of the water " .. round);
        H.assertEq(gq:LoadPreviousSetName(), "World", "the swim leaves no trace in the previous set " .. round);
    end
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the battleground");
    H.assertEq(gq:LoadPreviousSetName(), "DPS", "the previous set of before");
end);

-- the outer condition ends first: the inner set stays on until its own end, then straight to World
variant("overlapping", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "Swim");
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.setMounted(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "mounted");
    H.setGroup(true, false);
    H.advance(3);
    ev.assertSet(gq, "Arena", "in a party");
    H.setMounted(false);
    H.advance(3);
    ev.assertSet(gq, "Arena", "dismounted: the party set stays");
    ev.assertSwitches("Swim, Arena", "until here");
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "World", "left the party: not back to the riding set");
end);

-- into the water and out again in one fight: the swim set was never worn, so nothing changes after the fight
variant("both ends in combat", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    H.switchTo(gq, "Arena");
    H.switchTo(gq, "World");
    ev.switches = {};
    H.setCombat(true);
    H.setSwimming(true);
    H.advance(1);
    H.assertTrue(gq:IsSwitchQueued(), "waits for the end of the fight");
    H.setSwimming(false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "World", "after the fight");
    ev.assertSwitches("", "nothing was put on");
    H.assertEq(gq:LoadPreviousSetName(), "Arena", "the previous set is untouched");
end);

-- the counterpart comes while the switch still runs: it is finished, then undone
variant("both ends within one switch", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    H.setSwimming(true);
    H.advance(0.05);
    H.assertTrue(gq:IsSwitching(), "on its way");
    H.setSwimming(false);
    H.advance(6);
    ev.assertSet(gq, "World", "back again");
    ev.assertSwitches("DPS, World", "there and back");
end, {latency = 0.3});

-- a set chosen by hand meanwhile: leaving still goes back to the set of before
variant("changed by hand", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena");
    H.setZone("wsg");
    H.advance(3);
    H.switchTo(gq, "Swim");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the battleground");
end);

-- a spec change meanwhile: the new spec's set is what the open events go back to
variant("spec change", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    ev.bind(gq, gq.EVENT_TALENTS_CHANGED, "DPS", {name = gq:GetTalentSpecializations()[2], spellId = 2});
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "swimming");
    H.setSpecGroup(2);
    H.advance(4);
    ev.assertSet(gq, "DPS", "the other spec's set");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "out of the water: still the spec's set");
end);

-- a set of its own on leaving wins, and events that are still open go back to it
variant("explicit set on leaving", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_PARTY_JOIN, "Arena");
    ev.bind(gq, gq.EVENT_PARTY_LEAVE, "DPS");
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "swimming in a party");
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "left the party");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "out of the water");
    -- and once more from the start: no left-overs
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "swimming again");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "out of the water again");
end);

-- the same, then the counterpart comes again but may not run: the set put on last stays
variant("explicit set, then ticked off", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_PARTY_JOIN, "Arena", nil, {true, false, false}); -- PvE only
    ev.bind(gq, gq.EVENT_PARTY_LEAVE, "DPS");
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "left the party");
    H.setPvP(true);
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "out of the water");
end);

-- out of the water where that event is ticked off: the set stays on, but it is not forgotten what came before
variant("leaving ticked off", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, {true, false, false}); -- PvE only
    H.setSwimming(true);
    H.advance(3);
    H.setPvP(true);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "flagged meanwhile");
    H.setSwimming(true); -- ticked off as well
    H.advance(1);
    H.setSwimming(false);
    H.advance(1);
    H.setPvP(false);
    ev.assertSwitches("Swim", "nothing more while flagged");
    H.setSwimming(true);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "World", "the next time it goes back");
end);

-- the first event did not run (its ticks): there is nothing to go back from
variant("counterpart ticked off", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_SUBMERGE, "Swim", nil, {true, false, false}); -- PvE only
    ev.bind(gq, gq.EVENT_EMERGE, gq.KEYWORD_PREVIOUS, nil, {true, true, true});
    H.setPvP(true);
    H.setSwimming(true);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "World", "flagged for PvP");
    ev.assertSwitches("", "nothing happened");
    H.setPvP(false);
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "PvE");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "World", "and back");
end);

-- only the leaving event is bound (or the entering one was before a /reload): the previous set, as ever
variant("no counterpart", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_EMERGE, gq.KEYWORD_PREVIOUS);
    H.setSwimming(true);
    H.advance(1);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "DPS", "the previous set");
end);

-- the set to go back to was deleted, or events were switched off meanwhile
variant("deleted and disabled", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.switchTo(gq, "Arena");
    H.setSwimming(true);
    H.advance(3);
    gq:RemoveSet("Arena");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "nothing to go back to");
    H.switchTo(gq, "DPS");
    H.setSwimming(true);
    H.advance(3);
    gq:RemoveSet("DPS");
    H.setCombat(true);
    H.setSwimming(false);
    H.advance(1);
    H.assertFalse(gq:IsSwitchQueued(), "no switch to a deleted set");
    H.setCombat(false);
    H.advance(2);
    ev.assertSet(gq, "Swim", "nothing to go back to, in combat");
    H.switchTo(gq, "World");
    H.setSwimming(true);
    H.advance(3);
    gq:SetEventsEnabled(false);
    H.setSwimming(false);
    H.advance(2);
    ev.assertSet(gq, "Swim", "events off");
end);

-- events switched off and on again: what was open before is no longer known, a leaving event uses the plain previous set
variant("events off and on", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim");
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    gq:SetEventsEnabled(false);
    H.setSwimming(false);
    H.advance(1);
    H.switchTo(gq, "World");
    H.switchTo(gq, "DPS");
    gq:SetEventsEnabled(true);
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "World", "the plain previous set");
    H.setSwimming(true);
    H.advance(3);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "World", "and a new pair works");
end);

-- /gq switch $PREVIOUS keeps toggling between two sets, also while the first switch is still queued
variant("manual previous set", function(H, gq, ev)
    H.slash("/gq switch $PREVIOUS");
    H.advance(3);
    ev.assertSet(gq, "DPS", "toggled");
    H.slash("/gq switch $PREVIOUS");
    H.advance(3);
    ev.assertSet(gq, "World", "toggled back");
    H.setCombat(true);
    H.slash("/gq switch $PREVIOUS");
    H.slash("/gq switch $PREVIOUS");
    H.advance(1);
    H.setCombat(false);
    H.advance(6);
    ev.assertSet(gq, "World", "twice in one fight");
end);

-- a switch asked for while dead runs once alive again, without waiting for a cast or a fight
variant("dead", function(H, gq, ev)
    H.setDead(true);
    gq:QueueSwitch("DPS");
    H.advance(3);
    H.assertWearing(H.SET_A, "nothing changes while dead");
    H.fire("PLAYER_ALIVE"); -- the spirit is released: still dead
    H.advance(3);
    H.assertWearing(H.SET_A, "nor as a ghost");
    H.player.dead = false;
    H.fire("PLAYER_UNGHOST");
    H.advance(3);
    ev.assertSet(gq, "DPS", "alive again");
    -- revived into a fight: after it
    H.setDead(true);
    gq:QueueSwitch("World");
    H.setCombat(true);
    H.setDead(false);
    H.advance(2);
    H.assertWearing(H.SET_B, "waits for the end of the fight");
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "World", "after the fight");
end);

-- the event's set is on already when the event comes, and what was before it is not known any more (a relog, events off
-- and on): the stored previous set
variant("set on already", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_AFK_ENABLE, gq.EVENT_AFK_DISABLE, "Swim");
    H.setAFK(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "AFK");
    gq:SetEventsEnabled(false);
    H.setAFK(false);
    H.advance(1);
    gq:SetEventsEnabled(true);
    H.setAFK(true);
    H.advance(3);
    H.setAFK(false);
    H.advance(3);
    ev.assertSet(gq, "World", "back");
    -- but a set another open event has put on is where the inner event goes back to
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Swim");
    H.setGroup(true, false);
    H.advance(3);
    H.setAFK(true);
    H.advance(3);
    H.setAFK(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "still in the party");
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "World", "left the party");
end);

-- two events ask for the same set in one fight: the end of the first one does not take the request of the second back
variant("same set for two events", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    ev.bindPair(gq, gq.EVENT_PVP_ENABLE, gq.EVENT_PVP_DISABLE, "DPS");
    H.setCombat(true);
    H.setSwimming(true);
    H.advance(1);
    H.setPvP(true);
    H.setSwimming(false);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "DPS", "still flagged");
    H.setPvP(false);
    H.advance(4);
    ev.assertSet(gq, "World", "no longer flagged");
end);

-- a pair whose both ends have a set of their own is done after its second end: the outer event goes back as usual
variant("explicit pair inside", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena");
    ev.bind(gq, gq.EVENT_SUBMERGE, "Swim");
    ev.bind(gq, gq.EVENT_EMERGE, "Arena");
    H.setZone("wsg");
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    ev.assertSet(gq, "Swim", "swimming");
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "Arena", "out of the water");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the battleground");
end);

-- the other way round: the second event puts a set on, the first one goes back
variant("reversed pair", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_DISMOUNT, "Swim");
    ev.bind(gq, gq.EVENT_MOUNT, gq.KEYWORD_PREVIOUS);
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.switchTo(gq, "DPS");
    H.setMounted(true);
    H.advance(3);
    H.switchTo(gq, "World");
    H.setMounted(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "on foot");
    H.setGroup(true, false);
    H.advance(3);
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "still on foot");
    H.setMounted(true);
    H.advance(3);
    ev.assertSet(gq, "World", "riding again");
end);

-- died with a request from the fight still waiting: what happens afterwards comes after it
variant("died in the fight", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_ZONE_ENTER, gq.EVENT_ZONE_LEAVE, "Arena", gq:GetZoneInfo(1429));
    H.setCombat(true);
    gq:QueueSwitch("DPS");
    H.advance(1);
    H.setDead(true);
    H.setCombat(false);
    H.setZone("elwynn");
    H.advance(1);
    H.player.dead = false;
    H.fire("PLAYER_UNGHOST");
    H.advance(6);
    ev.assertSet(gq, "Arena", "alive in the zone");
    H.setZone("stormwind");
    H.advance(4);
    ev.assertSet(gq, "DPS", "left it: what was asked for in the fight");
end);

-- [Previous equipment] and the previous set while a switch has not landed yet
variant("previous equipment on its way", function(H, gq, ev)
    H.switchTo(gq, "Swim");
    H.switchTo(gq, "World");
    gq:QueueSwitch(gq.KEYWORD_PREVIOUSEQUIPMENT);
    for _ = 1, 100 do
        H.advance(0.02);
        if gq:LoadCurrentSetName() == "Swim" then
            break;
        end
    end
    H.assertTrue(gq:IsSwitching(), "not landed yet");
    local planned, previous = gq:GetPlannedSets();
    H.assertEq(planned .. "/" .. tostring(previous), "Swim/World");
    H.advance(3);
    planned, previous = gq:GetPlannedSets();
    H.assertEq(planned .. "/" .. tostring(previous), "Swim/World", "landed");
end, {latency = 0.3});

-- fights: weapons change at once although an older request waits (for a cast that has ended meanwhile, for the end of
-- the fight); a spell cursor only holds them up while it is there
variant("weapons in combat", function(H, gq, ev)
    H.cast(8690, 1);
    gq:QueueSwitch("DPS");
    H.setCombat(true);
    H.advance(2);
    gq:QueueSwitch("Arena");
    H.advance(2);
    H.assertEquipped(17, "orb", "weapons right away");
    H.assertEquipped(1, "headA", "armour waits");
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "DPS", "after the fight");
    H.switchTo(gq, "World");
    H.setCombat(true);
    H.spellTargeting = "Poison";
    gq:QueueSwitch("Swim");
    H.advance(1);
    H.assertEquipped(16, "sword", "waits for the cursor");
    H.spellTargeting = nil;
    H.advance(2);
    H.assertEquipped(16, "mace", "still in the fight");
    H.assertEq(#H.spellTargets, 0, "no item hit");
    H.setCombat(false);
    H.advance(2);
    ev.assertSet(gq, "Swim", "after the second fight");
end);

-- a weapon set overtakes an armour set that waits for the end of the fight: each event still goes back correctly
variant("weapons overtake armour", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_PVP_ENABLE, gq.EVENT_PVP_DISABLE, "DPS");
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.setCombat(true);
    H.setPvP(true);
    H.advance(1);
    H.setGroup(true, false);
    H.advance(2);
    H.assertEquipped(17, "orb", "the party's weapons are on in the fight");
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "DPS", "the waiting set after the fight");
    H.setPvP(false);
    H.advance(4);
    ev.assertSet(gq, "Arena", "no longer flagged, still in the party");
    H.setGroup(false, false);
    H.advance(4);
    ev.assertSet(gq, "World", "left the party");
end);

-- asked for by hand in the fight: comes after what the end of the fight brings back
variant("end of the fight", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_COMBAT_ENTER, gq.EVENT_COMBAT_LEAVE, "Arena");
    H.setCombat(true);
    H.advance(2);
    H.assertEquipped(17, "orb", "fighting weapons");
    gq:QueueSwitch("DPS");
    H.advance(1);
    H.setCombat(false);
    H.advance(6);
    ev.assertSet(gq, "DPS", "the player's choice");
    H.setCombat(true);
    H.advance(1);
    H.setCombat(false);
    H.advance(4);
    ev.assertSet(gq, "DPS", "the next fight");
end);

-- only the second event of a pair is bound, to a set of its own: it does not stand in the way of the outer event
variant("lone second event", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_BG_ENTER, gq.EVENT_BG_LEAVE, "Arena");
    ev.bind(gq, gq.EVENT_EMERGE, "Swim");
    H.setZone("wsg");
    H.advance(3);
    H.setSwimming(true);
    H.advance(1);
    H.setSwimming(false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "out of the water");
    H.setZone("stormwind");
    H.advance(3);
    ev.assertSet(gq, "World", "left the battleground");
end);

-- a reversed pair that overlaps another one
variant("reversed pair, overlapping", function(H, gq, ev)
    ev.bind(gq, gq.EVENT_DISMOUNT, "Swim");
    ev.bind(gq, gq.EVENT_MOUNT, gq.KEYWORD_PREVIOUS);
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.setMounted(true);
    H.advance(3);
    H.switchTo(gq, "World");
    H.setMounted(false);
    H.advance(3);
    H.setGroup(true, false);
    H.advance(3);
    H.setMounted(true);
    H.advance(3);
    ev.assertSet(gq, "Arena", "riding in the party: its set stays");
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "World", "left the party");
end);

-- both ends ticked off where they happen: nothing is switched at all, and the set that is still on is not taken for the
-- one of before
variant("still on, ticked off", function(H, gq, ev)
    local pveOnly = {true, false, false};
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena", nil, pveOnly);
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, pveOnly);
    ev.bindPair(gq, gq.EVENT_MOUNT, gq.EVENT_DISMOUNT, "DPS");
    H.setGroup(true, false);
    H.advance(3);
    H.setSwimming(true);
    H.advance(3);
    ev.assertSwitches("Arena, Swim", "PvE");
    H.setPvP(true);
    H.setSwimming(false);
    H.advance(1);
    H.setGroup(false, false);
    H.advance(1);
    ev.assertSwitches("", "flagged");
    H.setMounted(true);
    H.advance(3);
    H.setMounted(false);
    H.advance(3);
    ev.assertSet(gq, "Arena", "the set of before the swim");
end);

variant("in the water again", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "Swim", nil, {true, false, false});
    ev.bindPair(gq, gq.EVENT_PARTY_JOIN, gq.EVENT_PARTY_LEAVE, "Arena");
    H.setSwimming(true);
    H.advance(3);
    H.setPvP(true);
    H.setSwimming(false);
    H.advance(1);
    H.setSwimming(true); -- the swim set is still on, and right again
    H.advance(1);
    H.setGroup(true, false);
    H.advance(3);
    H.setGroup(false, false);
    H.advance(3);
    ev.assertSet(gq, "Swim", "still in the water");
end);

-- going back is interrupted by a cast: the previous set is still the one of before
variant("interrupted on the way back", function(H, gq, ev)
    ev.bindPair(gq, gq.EVENT_SUBMERGE, gq.EVENT_EMERGE, "DPS");
    H.switchTo(gq, "Arena");
    H.switchTo(gq, "World");
    H.setSwimming(true);
    H.advance(4);
    ev.assertSet(gq, "DPS", "swimming");
    H.setSwimming(false);
    H.advance(0.05);
    H.assertTrue(gq:IsSwitching(), "on its way");
    H.cast(8690, 3);
    H.advance(2);
    H.assertTrue(gq:IsSwitchQueued(), "waits for the end of the cast");
    H.advance(5);
    ev.assertSet(gq, "World", "after the cast");
    H.assertEq(gq:LoadPreviousSetName(), "Arena", "the previous set of before");
end, {latency = 0.3});

return {variants = variants};
