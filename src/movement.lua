-- MOVEMENT --


function Forward()
    YieldForTurtle(TurtleInfront)
    while not turtle.forward() do
        turtle.attack()
        turtle.dig()
    end
    ResetTurnFile()
end

function Up()
    YieldForTurtle(TurtleAbove)
    while not turtle.up() do
        turtle.attackUp()
        turtle.digUp()
    end
    ResetTurnFile()
end

function Down()
    YieldForTurtle(TurtleBelow)
    while not turtle.down() do
        turtle.attackDown()
        turtle.digDown()
    end
    ResetTurnFile()
end

function Right()
    StartTurn()
    turtle.turnRight()
    EndTurn()
end

function Left()
    StartTurn()
    turtle.turnLeft()
    EndTurn()
end



-- RECORD-KEEPING --


function ResetTurnFile()
    if TurnFile then
        TurnFile.close()
        TurnFile = nil
    end
    if fs.exists(Filenames.turnFile) then
        fs.delete(Filenames.turnFile)
    end
end

-- The turn file holds every turn since the last move. It must be appended to,
-- never truncated, when it is reopened after a restart: the turns recorded
-- before the restart still count.
function OpenTurnFile()
    if not TurnFile then
        TurnFile = fs.open(Filenames.turnFile, "a")
    end
end

function StartTurn()
    local any, data = turtle.inspect()
    OpenTurnFile()
    TurnFile.writeLine(textutils.serialize({
        step = CompletedSteps + 1,
        blockInfront = any and data.name or nil
    }, {
        compact = true
    }))
    TurnFile.flush()
end

function EndTurn()
    OpenTurnFile()
    TurnFile.writeLine("ok")
    TurnFile.flush()
end


-- ANTI-COLLISION --


function TurtleInfront()
    local any, data = turtle.inspect()
    return any and data.tags[TurtleBlockTag]
end

function TurtleAbove()
    local any, data = turtle.inspectUp()
    return any and data.tags[TurtleBlockTag]
end

function TurtleBelow()
    local any, data = turtle.inspectDown()
    return any and data.tags[TurtleBlockTag]
end


function YieldForTurtle(checkFunction)
    Ensure(checkFunction, false, "Blocked by other turtle.", "Unblocked.")
end
