-- FUNCTIONS --


function RunTurtle(arg)
    if not arg then
        LoadProject()
        LoadState()
        local actualFacing = ReadFacing()
        local startStep = 0
        if ActivePhase.name == Phase.working.name then
            startStep = LayerProgress or 0
        end
        CompletedSteps = Resume(ActivePhase.generateSteps(PhaseArgs), startStep, StartFacing, actualFacing)
        Facing = actualFacing
        Resuming = true
    else
        local serverId = tonumber(arg)
        if not serverId then
            return false
        end
        if not HasCompassBlock() then
            error("Put a " .. CompassBlock .. " in slot " .. CompassSlot .. " (used as a compass).")
        end
        FetchProject(serverId)
        PersistProject()
        RequestLayer()
        Refuel(RefuelPosition.spawn)

        -- At the spawn the turtle faces outbound: calibrate the compass.
        OutboundReading = ReadCompass()
        Facing = RelativeFacing.outbound
        Epoch = 0
        InitPhase(Phase.outbound, { from = -1 })
    end

    while true do
        local steps = ActivePhase.generateSteps(PhaseArgs)
        local nSteps = #steps

        if Resuming then
            Resuming = false
        elseif ActivePhase.name == Phase.working.name then
            CompletedSteps = LayerProgress or 0
        else
            CompletedSteps = 0
        end
        

        while CompletedSteps < nSteps do
            local newPhase, newPhaseArgs = steps[CompletedSteps + 1]()

            if newPhase then
                InitPhase(newPhase, newPhaseArgs)
                print(newPhase.name)
                break
            end

            CompletedSteps = CompletedSteps + 1
        end
    end
end

function ClearTurtle()
    DeleteFileSafe(Filenames.project)
    DeleteFileSafe(Filenames.turnFile)
    ClearStateFiles()
end
