-- gq_events.lua: helpers for scenarios about event bindings. Usage inside run (H.include runs it with H):
--     local ev = H.include("helpers/gq_events.lua");
--     ev.prepare(gq);  ev.bind(gq, gq.EVENT_MOUNT, "Swim");
local H = ...;
local E = {};

-- Sets: World (Tank gear), Arena (World with the orb), Swim (World with the mace), DPS (other armour and weapons).
-- World is worn, its previous set is DPS, events are on.
function E.prepare(gq)
    H.advance(1);
    gq:SaveSet("World", false);
    H.playerEquip("orb", 17);
    H.advance(0.5);
    gq:SaveSet("Arena", false);
    H.switchTo(gq, "World");
    H.playerEquip("mace", 16);
    H.advance(0.5);
    gq:SaveSet("Swim", false);
    H.wearSetBPieces();
    gq:SaveSet("DPS", false);
    H.switchTo(gq, "World");
    H.assertEq(gq:LoadPreviousSetName(), "DPS", "previous set at the start");
    gq:SetEventsEnabled(true);

    -- E.switches: the sets GearQuipper starts to put on from now on
    E.switches = {};
    local switchToSet = gq.SwitchToSet;
    gq.SwitchToSet = function(self, args)
        E.switches[#E.switches + 1] = args[gq.SWITCHARG_SETNAME];
        return switchToSet(self, args);
    end;
end

-- ticks: {pve, pvp, battleground}, default PvE + PvP without the battleground field (a binding from before 1.4.0)
function E.bind(gq, eventType, setName, subType, ticks)
    ticks = ticks or {true, true};
    gq:SaveEventBinding({[gq.FIELD_TYPE] = eventType, [gq.FIELD_NAME] = setName, [gq.FIELD_SUBTYPE] = subType,
        [gq.FIELD_PVE] = ticks[1], [gq.FIELD_PVP] = ticks[2], [gq.FIELD_BATTLEGROUND] = ticks[3]});
    local bindings = gq:LoadEventBindings();
    return bindings[#bindings];
end

-- both events of a pair: the first puts the set on, the second goes back
function E.bindPair(gq, enterEvent, leaveEvent, setName, subType, ticks)
    E.bind(gq, enterEvent, setName, subType, ticks);
    E.bind(gq, leaveEvent, gq.KEYWORD_PREVIOUS, subType, ticks);
end

function E.assertSet(gq, setName, msg)
    H.assertEq(gq:LoadCurrentSetName(), setName, msg);
    H.assertTrue(gq:IsSetComplete(setName), msg .. ": items worn");
    H.assertFalse(gq:IsSwitching() or gq:IsSwitchQueued(), msg .. ": nothing left to do");
    H.assertCursorEmpty(msg);
end

-- the sets put on since the last call, in order ("Arena, World")
function E.assertSwitches(expected, msg)
    H.assertEq(table.concat(E.switches, ", "), expected, msg .. ": switches");
    E.switches = {};
end

return E;
