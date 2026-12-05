-- COMPASS --


-- Finds the turtle's facing by placing a furnace above or below and reading
-- which way it faces.
--
-- For placeUp/placeDown, CC:Tweaked always gives the fake player that places
-- the block the turtle's own facing (TurtlePlayer.setPosition), so the reading
-- turns with the turtle. A front placement (turtle.place) is NOT reliable: when
-- nothing is in front, two ahead or below the front space, it places against
-- the turtle itself with the fake player turned around.
--
-- The reading is calibrated once at spawn, where the turtle faces outbound, so
-- it does not matter which way a furnace faces relative to its placer.


function HasCompassBlock()
    local detail = turtle.getItemDetail(CompassSlot)
    return detail ~= nil and detail.name == CompassBlock
end

-- Blocks that must never be dug to make room for the compass.
local function isProtected(data)
    if data.tags and data.tags[TurtleBlockTag] then
        return true
    end
    local name = data.name
    return string.find(name, "chest") ~= nil
        or string.find(name, "barrel") ~= nil
        or string.find(name, "shulker_box") ~= nil
end

local function readPlaced(side)
    local any, data = turtle["inspect" .. side]()
    if any and data.name == CompassBlock and data.state and data.state.facing then
        return CompassFacings[data.state.facing]
    end
    return nil
end

local function pickUp(side)
    turtle.select(CompassSlot)
    turtle["dig" .. side]()
    turtle.select(1)
    if not HasCompassBlock() then
        BroadcastLost("compass block lost")
    end
end

-- Returns the reading, or nil if this side cannot be used.
local function placeAndRead(side)
    for _ = 1, 20 do
        turtle.select(CompassSlot)
        local placed = turtle["place" .. side]()
        turtle.select(1)

        if placed then
            local reading = readPlaced(side)
            pickUp(side)
            if reading == nil then
                BroadcastLost("bad compass reading")
            end
            return reading
        end

        -- Make room. Loops for falling gravel/sand, attacks mobs in the way.
        local any, data = turtle["inspect" .. side]()
        if any then
            if isProtected(data) then
                return nil
            end
            turtle["dig" .. side]()
        else
            turtle["attack" .. side]()
        end
    end
    return nil
end

-- Returns the raw compass reading (a CompassFacings value).
function ReadCompass()
    if not HasCompassBlock() then
        -- Restarted while the compass block was placed. The turtle has not
        -- turned since placing it, so it still gives a valid reading.
        for _, side in ipairs({ "Up", "Down" }) do
            local reading = readPlaced(side)
            if reading then
                pickUp(side)
                return reading
            end
        end
        BroadcastLost("no " .. CompassBlock .. " in slot " .. CompassSlot)
    end

    -- In the inbound lane, the space above is the outbound lane where a
    -- passing turtle would dig up the compass. Below is plain ground (or the
    -- dump chest at home, which isProtected keeps us from digging).
    local sides = { "Up", "Down" }
    if ActivePhase and ActivePhase.name == Phase.inbound.name then
        sides = { "Down", "Up" }
    end

    local announced = false
    while true do
        for _, side in ipairs(sides) do
            local any, data = turtle["inspect" .. side]()
            if not (any and isProtected(data)) then
                local reading = placeAndRead(side)
                if reading then
                    if announced then
                        BroadcastSuccess("Compass read.")
                    end
                    return reading
                end
            end
        end
        if not announced then
            BroadcastError("Cannot read compass, retrying.")
            announced = true
        end
        sleep(5)
    end
end

-- Returns the current RelativeFacing.
function ReadFacing()
    return (ReadCompass() - OutboundReading) % 4
end

function ApplyTurn(facing, step)
    if step == Right then
        return (facing + 1) % 4
    elseif step == Left then
        return (facing + 3) % 4
    end
    return facing
end
