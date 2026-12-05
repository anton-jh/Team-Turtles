Phase = {
    inbound = { name = "inbound" },
    outbound = { name = "outbound" },
    resuming = { name = "resuming" },
    working = { name = "working" },
    backtracking = { name = "backtracking" },
    emptyAndRefuel = { name = "emptyAndRefuel" }
}


-- GLOBAL FUNCTIONS


-- Works out how far into the active phase the turtle got before a restart.
--
-- Position: every move uses exactly 1 fuel, and fuel is saved together with
-- the turtle's position, so InitialFuel - fuel = moves done in this phase.
-- Facing: only the turns after the last move are unknown. The compass gives
-- the actual facing, which tells how many of them were done.
--
-- startStep: the step the phase started at (LayerProgress for a resumed
-- working phase). startFacing: RelativeFacing at that point.
-- actualFacing: RelativeFacing according to the compass.
function Resume(steps, startStep, startFacing, actualFacing)
    local moves = InitialFuel - turtle.getFuelLevel()

    print(textutils.serialize({
        epoch = Epoch,
        moves = moves,
        startStep = startStep,
        startFacing = startFacing,
        actualFacing = actualFacing
    }))

    if moves < 0 then
        -- Fuel only goes up while refueling. Anywhere else the state does
        -- not match the world.
        if ActivePhase.name ~= Phase.emptyAndRefuel.name then
            BroadcastLost("5")
        end
        moves = 0
    end

    local step = startStep
    local facing = startFacing

    local foundMoves = 0
    while foundMoves < moves do
        step = step + 1
        if steps[step] == nil then
            BroadcastLost("2")
        elseif IsMove(steps[step]) then
            foundMoves = foundMoves + 1
        else
            facing = ApplyTurn(facing, steps[step])
        end
    end
    print("step after moves: " .. step)

    -- Step through the turns before the next move until the facing matches.
    -- (No phase has more than 3 turns in a row, so this is never ambiguous.)
    while facing ~= actualFacing do
        step = step + 1
        if steps[step] == nil or IsMove(steps[step]) then
            BroadcastLost("4")
        end
        facing = ApplyTurn(facing, steps[step])
    end
    print("step after turns: " .. step)

    return step
end

function InitPhase(phase, args)
    ActivePhase = phase
    PhaseArgs = args
    InitialFuel = turtle.getFuelLevel()
    StartFacing = Facing
    Epoch = Epoch + 1

    PersistState()
end



-- HELPERS --


function IsMove(func)
    return (func == Forward) or (func == Up) or (func == Down)
end

function IsTurn(func)
    return (func == Left) or (func == Right)
end



-- OUTBOUND --


function Phase.outbound.generateSteps(args)
    local steps = {}

    if args.from == 0 then
        table.insert(steps, Right)
        table.insert(steps, Right)
        table.insert(steps, Up)
    elseif args.from > 0 then
        table.insert(steps, Up)
        table.insert(steps, Forward)
        table.insert(steps, Project.workingSide == WorkingSide.right and Right or Left)
    end

    FetchProject(Project.serverAddress)

    for _ = args.from + 1, AssignedLayer do
        table.insert(steps, Forward)
    end

    table.insert(steps, Project.workingSide == WorkingSide.right and Right or Left)
    table.insert(steps, Forward)
    table.insert(steps, Down)

    table.insert(steps, function ()
        if LayerProgress and LayerProgress > 0 then
            return Phase.resuming
        else
            return Phase.working
        end
    end)

    return steps
end



-- RESUMING --


function Phase.resuming.generateSteps(args)
    local steps = {}
    local direction = 1 -- 1 = out, 2 = right, 3 = in, 4 = left
    local y = 0
    local x = 0

    for i, step in ipairs(Phase.working.generateSteps()) do
        if i > LayerProgress then
            break
        end

        if step == Down then
            y = y + 1
        elseif step == Right then
            direction = direction == 4 and 1 or (direction + 1)
        elseif step == Left then
            direction = direction == 1 and 4 or (direction - 1)
        elseif step == Forward then
            if direction == 1 then
                x = x + 1
            elseif direction == 3 then
                x = x - 1
            end
        end
    end

    for i = 0, x - 1 do
        table.insert(steps, Forward)
    end

    for i = 0, y - 1 do
        table.insert(steps, Down)
    end

    if direction == 3 then
        table.insert(steps, Right)
        table.insert(steps, Right)
    elseif direction == 2 then
        table.insert(steps, Right)
    elseif direction == 4 then
        table.insert(steps, Left)
    end

    table.insert(steps, function ()
        return Phase.working
    end)

    return steps
end



-- WORKING --


function Phase.working.generateSteps(_)
    local function backtrackToHome()
        LayerProgress = CompletedSteps

        return Phase.backtracking, {
            nDoneSteps = CompletedSteps,
            goHome = true
        }
    end


    local steps = {}

    for y = 1, Project.height / 3 do
        for _ = 1, Project.width - 3 do
            table.insert(steps, MineAbove(backtrackToHome))
            table.insert(steps, MineBelow(backtrackToHome))
            table.insert(steps, MineInfront(backtrackToHome))
            table.insert(steps, Forward)
        end

        table.insert(steps, MineAbove(backtrackToHome))
        table.insert(steps, MineInfront(backtrackToHome))

        if y < Project.height / 3 then
            for _ = 1, 3 do
                table.insert(steps, MineBelow(backtrackToHome))
                table.insert(steps, Down)
                table.insert(steps, MineInfront(backtrackToHome))
            end
            table.insert(steps, Left)
            table.insert(steps, Left)
        else
            table.insert(steps, MineBelow(backtrackToHome))
        end
    end

    table.insert(steps, function ()
        return Phase.backtracking, {
            nDoneSteps = CompletedSteps,
            goHome = false
        }
    end)

    return steps
end



-- BACKTRACKING --


function Phase.backtracking.generateSteps(args)
    local steps = {}
    local direction = 1 -- 1 = out, 2 = right, 3 = in, 4 = left
    local y = 0
    local x = 0

    for i, step in ipairs(Phase.working.generateSteps()) do
        if i > args.nDoneSteps then
            break
        end

        if step == Down then
            y = y + 1
        elseif step == Right then
            direction = direction == 4 and 1 or (direction + 1)
        elseif step == Left then
            direction = direction == 1 and 4 or (direction - 1)
        elseif step == Forward then
            if direction == 1 then
                x = x + 1
            elseif direction == 3 then
                x = x - 1
            end
        end
    end

    if direction == 1 then
        table.insert(steps, Right)
        table.insert(steps, Right)
    elseif direction == 2 then
        table.insert(steps, Right)
    elseif direction == 4 then
        table.insert(steps, Left)
    end

    for i = 0, y - 1 do
        table.insert(steps, Up)
    end

    for i = 0, x - 1 do
        table.insert(steps, Forward)
    end

    if args.goHome then
        table.insert(steps, function ()
            return Phase.inbound, { from = AssignedLayer }
        end)
    else
        local prevLayer = AssignedLayer

        -- Not persisted here: the next step starts a new phase, which saves
        -- the new layer. If this phase is resumed instead, the request is
        -- repeated and the server answers with the same layer.
        table.insert(steps, function ()
            RequestLayer()
        end)

        table.insert(steps, function ()
            if turtle.getFuelLevel() < CalculateNeededFuel(prevLayer, AssignedLayer) then
                return Phase.inbound, { from = prevLayer }
            else
                return Phase.outbound, { from = prevLayer }
            end
        end)
    end

    return steps
end



-- INBOUND --


function Phase.inbound.generateSteps(args)
    local steps = {}

    table.insert(steps, Forward)
    table.insert(steps, Project.workingSide == WorkingSide.right and Left or Right)

    for i = 1, args.from do
        table.insert(steps, Forward)
    end

    table.insert(steps, function ()
        return Phase.emptyAndRefuel
    end)

    return steps
end



-- EMPTY_AND_REFUEL --


function Phase.emptyAndRefuel.generateSteps(_)
    local refuelStep = function ()
        for i = 1, LastStorageSlot do
            turtle.select(i)
            Ensure(function ()
                return turtle.getItemCount(i) == 0 or turtle.dropDown()
            end, true, "Cannot empty.", "Emptied successfully.")
        end

        Refuel(RefuelPosition.home)

        return Phase.outbound, {
            from = 0
        }
    end

    return { refuelStep }
end
