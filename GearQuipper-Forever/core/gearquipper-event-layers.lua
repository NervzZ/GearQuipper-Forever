-- What "[Previous set]" and "[Previous equipment]" on an event go back to.
--
-- Most events come in pairs (mount / dismount, entering / leaving a dungeon, into / out of the water). A pair's first
-- event that puts a set on opens a layer that remembers the set worn until then; the second event closes it and goes
-- back to exactly that set, whatever other events put on and took off in between. The last worn set alone cannot tell:
-- after open world > dungeon > swimming > dungeon it is the swimming set. "[Previous equipment]" goes back to the items
-- worn when the layer was opened, which may differ from the set's items (put on by hand).
gearquipper = gearquipper or {};
local c = gearquipper;

local EVENT_PAIRS = {{c.EVENT_MOUNT, c.EVENT_DISMOUNT}, {c.EVENT_STEALTH, c.EVENT_UNSTEALTH},
                     {c.EVENT_PARTY_JOIN, c.EVENT_PARTY_LEAVE}, {c.EVENT_RAID_JOIN, c.EVENT_RAID_LEAVE},
                     {c.EVENT_BG_ENTER, c.EVENT_BG_LEAVE}, {c.EVENT_DUNGEON_ENTER, c.EVENT_DUNGEON_LEAVE},
                     {c.EVENT_RAIDINSTANCE_ENTER, c.EVENT_RAIDINSTANCE_LEAVE},
                     {c.EVENT_ZONE_ENTER, c.EVENT_ZONE_LEAVE}, {c.EVENT_PVP_ENABLE, c.EVENT_PVP_DISABLE},
                     {c.EVENT_AFK_ENABLE, c.EVENT_AFK_DISABLE}, {c.EVENT_SUBMERGE, c.EVENT_EMERGE},
                     {c.EVENT_COMBAT_ENTER, c.EVENT_COMBAT_LEAVE}, {c.EVENT_SHAPESHIFT_IN, c.EVENT_SHAPESHIFT_OUT},
                     {c.EVENT_PROFESSION_OPEN, c.EVENT_PROFESSION_CLOSE}};

local counterparts, firstEvents = {}, {};
for _, pair in ipairs(EVENT_PAIRS) do
    counterparts[pair[1]], counterparts[pair[2]] = pair[2], pair[1];
    firstEvents[pair[1]], firstEvents[pair[2]] = pair[1], pair[1];
end

-- In the order their sets are put on:
--   key, event, set    the pair, the event that opened the layer and the set it puts on
--   back, last         the set to go back to, and what the previous set was then (false: none, nil: leave it alone)
--   gear               the items to go back to: the SWITCHARG_BEFORE of a request, without slots until that one has
--                      started; false: outdated, back's own items count
--   switchArgs         the request for the set, to take it back while it still waits
--   ended              the closing event came but its ticks kept it from running: the set is only still on
local layers = {};
-- key -> event whose binding did not run because of its PvE / PvP / battleground ticks: nothing to go back from
local skipped = {};
-- {back, last, gear, exact}: what to go back to, waits for the next event (see c:RunEventBinding)
local held;

function c:ResetEventLayers()
    wipe(layers);
    wipe(skipped);
    held = nil;
end

-- zones and druid forms: one pair per zone / form. Only one profession window is open at a time.
local function GetLayerKey(eventType, eventSubType)
    local key = firstEvents[eventType];
    if key == c.EVENT_ZONE_ENTER or key == c.EVENT_SHAPESHIFT_IN then
        return key .. ":" .. tostring(eventSubType);
    end
    return key;
end

local function FindLayer(field, value)
    for index, layer in ipairs(layers) do
        if layer[field] == value then
            return index;
        end
    end
end

-- takes the layer out and its request back if that still waits (combat, dead, a cast): then its set was never worn
local function RemoveLayer(index)
    local layer = table.remove(layers, index);
    c:DropQueuedSwitch(layer.switchArgs);
    return layer;
end

local function HasOpenLayerAbove(index)
    for i = index + 1, #layers do
        if not layers[i].ended then
            return true;
        end
    end
    return false;
end

-- exact: "[Previous equipment]", to the very items instead of the set's
local function SwitchBack(back, last, gear, exact)
    if exact and gear and gear.slots then
        c:QueueSwitch({
            [c.SWITCHARG_SETNAME] = c.KEYWORD_PREVIOUSEQUIPMENT,
            [c.SWITCHARG_GEAR] = {
                slots = gear.slots,
                set = gear.set
            },
            [c.SWITCHARG_LASTSET] = last
        });
    elseif back and back ~= c:GetPlannedSets() and c:TableContains(c:LoadSetNames(), back) then
        c:QueueSwitch({
            [c.SWITCHARG_SETNAME] = back,
            [c.SWITCHARG_LASTSET] = last
        });
    end
end

-- closes a layer with "[Previous set]" or (exact) "[Previous equipment]"
local function GoBack(index, exact, hold)
    while layers[index + 1] and layers[#layers].ended do
        RemoveLayer(#layers);
    end
    local layer = RemoveLayer(index);
    local above = layers[index];
    if above then
        -- a later event's set is worn: that one goes back past this layer now
        above.back, above.last = layer.back, layer.last;
        if not layer.gear or layer.gear.slots then
            above.gear = layer.gear;
        end
    elseif hold then
        held = {
            back = layer.back,
            last = layer.last,
            gear = layer.gear,
            exact = exact
        };
    else
        SwitchBack(layer.back, layer.last, layer.gear, exact);
    end
end

-- the second event of a pair with a set of its own: puts it on in place of the layer's set
local function PutOnClosing(setName, index, hold)
    if index then
        RemoveLayer(index);
        if layers[index] then
            layers[index].back, layers[index].gear = setName, false;
        end
    end
    if hold then
        held = {
            back = setName,
            last = c:GetPlannedSets() or false,
            gear = false
        };
        return;
    end
    c:QueueSwitch({
        [c.SWITCHARG_SETNAME] = setName
    });
end

local function PutOnOpening(key, eventType, eventSubType, setName, index)
    local reopened = index and RemoveLayer(index);
    local back, last = c:GetPlannedSets();
    last = last or false;
    local before = {};
    local gear = before;
    local top = layers[#layers];
    if held then
        back, last, gear = held.back, held.last, held.gear;
        held = nil;
    elseif reopened and back == setName then
        back, last, gear = reopened.back, reopened.last, reopened.gear;
    elseif top and top.ended and back == top.set then
        RemoveLayer(#layers);
        back, last, gear = top.back, top.last, top.gear;
    elseif back == setName and not FindLayer("set", setName) then
        -- on already, but by no event that is known to be open (a /reload, put on by hand before)
        back, last = last or nil, nil;
    end
    if gear and not gear.slots then
        gear = before; -- the request that would have noted it never started
    end

    local closing = c:FindEventBinding(counterparts[eventType], eventSubType);
    local switchArgs = {
        [c.SWITCHARG_SETNAME] = setName,
        [c.SWITCHARG_BEFORE] = before,
        [c.SWITCHARG_EXACT] = closing ~= nil and closing[c.FIELD_NAME] == c.KEYWORD_PREVIOUSEQUIPMENT
    };
    local waits = c:QueueSwitch(switchArgs);

    local position = #layers + 1;
    if not waits then
        -- Weapons in combat are on at once, the sets requested before them follow after the fight. And no second request
        -- is made for a set that an earlier layer waits for already.
        while position > 1 and c:IsSwitchWaiting(layers[position - 1].switchArgs) do
            position = position - 1;
        end
        if gear == before and before.slots and c:CountOtherRequests(before) > #layers + 1 - position then
            -- it went before requests of no layer (by hand, a set to go back to): they decide what is worn then
            gear = false;
        end
    end
    local above = layers[position];
    if above then
        back, last, above.back, above.last = above.back, above.last, setName, above.back or false;
        local aboveBefore = above.switchArgs[c.SWITCHARG_BEFORE];
        if above.gear ~= aboveBefore then
            gear, above.gear = above.gear, aboveBefore;
        end
    end
    table.insert(layers, position, {
        key = key,
        event = eventType,
        set = setName,
        back = back,
        last = last,
        gear = gear,
        switchArgs = switchArgs
    });
end

local function IsGoingBack(setName)
    return setName == c.KEYWORD_PREVIOUS or setName == c.KEYWORD_PREVIOUSEQUIPMENT;
end

-- Whether the event opens its pair's layer: the first one does, the second one only when it is the first one that goes
-- back ("on dismount" a walking set, "on mount" [Previous set] or [Previous equipment]).
local function IsOpening(eventType, eventSubType)
    if firstEvents[eventType] == eventType then
        return true;
    end
    local binding = c:FindEventBinding(counterparts[eventType], eventSubType);
    return binding ~= nil and IsGoingBack(binding[c.FIELD_NAME]);
end

-- Switches to the set of an event's binding. binding is nil when the event has none; allowed: its ticks let it run now.
-- hold: another event follows at once (from one profession window to the next) and decides what is worn, see
-- c:ReleaseHeldSet. Returns true when the binding ran.
function c:RunEventBinding(eventType, eventSubType, binding, allowed, hold)
    local key = GetLayerKey(eventType, eventSubType);
    local setName = binding and binding[c.FIELD_NAME];

    if not key then
        -- stances, auras and talents have no counterpart
        if not setName or not allowed then
            return false;
        end
        if eventType == c.EVENT_TALENTS_CHANGED and not IsGoingBack(setName) then
            -- the other spec's set is what every open layer goes back to
            for _, layer in ipairs(layers) do
                layer.back, layer.last, layer.gear = setName, nil, false;
            end
        end
        c:QueueSwitch({
            [c.SWITCHARG_SETNAME] = setName
        });
        return true;
    end

    local index = FindLayer("key", key);
    local counterpartSkipped = skipped[key] ~= nil and skipped[key] ~= eventType;
    skipped[key] = nil;

    if not setName then
        -- nothing takes the layer's set off again
        if index then
            table.remove(layers, index);
        end
        return false;
    end

    if IsGoingBack(setName) then
        if counterpartSkipped then
            return false;
        end
        if index and (allowed or HasOpenLayerAbove(index)) then
            GoBack(index, setName == c.KEYWORD_PREVIOUSEQUIPMENT, hold);
            return true;
        end
        if index then
            layers[index].ended = true;
        end
        if index or not allowed then
            return false;
        end
        c:QueueSwitch({
            [c.SWITCHARG_SETNAME] = setName
        });
        return true;
    end

    if not allowed then
        if index then
            layers[index].ended = layers[index].event ~= eventType;
        else
            skipped[key] = eventType;
        end
        return false;
    end

    if IsOpening(eventType, eventSubType) then
        PutOnOpening(key, eventType, eventSubType, setName, index);
    else
        PutOnClosing(setName, index, hold);
    end
    return true;
end

-- the event that followed put nothing on: go back now
function c:ReleaseHeldSet()
    if held then
        local heldBack = held;
        held = nil;
        SwitchBack(heldBack.back, heldBack.last, heldBack.gear, heldBack.exact);
    end
end
