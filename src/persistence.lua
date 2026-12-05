-- SAFE FILE WRITES --


-- fs.open(path, "w") empties the file before anything is written. If the
-- program is stopped in between (a crash, or CC:Tweaked force-stopping a
-- running program at shutdown) the file is left empty. So write a temporary
-- file first, then swap it in.
function WriteFileSafe(path, content)
    local tmpPath = path .. ".tmp"
    local handle = fs.open(tmpPath, "w")
    handle.write(content)
    handle.close()

    if fs.exists(path) then
        fs.delete(path)
    end
    fs.move(tmpPath, path)
end

-- Reads a file written by WriteFileSafe and unserializes it. A complete
-- temporary file means the swap was interrupted: it is the newest version, so
-- finish the swap. A partial one does not unserialize and is thrown away.
function ReadFileSafe(path)
    local tmpPath = path .. ".tmp"

    if fs.exists(tmpPath) then
        local handle = fs.open(tmpPath, "r")
        local value = textutils.unserialize(handle.readAll())
        handle.close()

        if type(value) == "table" then
            if fs.exists(path) then
                fs.delete(path)
            end
            fs.move(tmpPath, path)
            return value
        end
        fs.delete(tmpPath)
    end

    if not fs.exists(path) then
        return nil
    end
    local handle = fs.open(path, "r")
    local value = textutils.unserialize(handle.readAll())
    handle.close()
    return value
end

function DeleteFileSafe(path)
    for _, p in ipairs({ path, path .. ".tmp" }) do
        if fs.exists(p) then
            fs.delete(p)
        end
    end
end



-- PROJECT --


function PersistProject()
    WriteFileSafe(Filenames.project, textutils.serialize(Project))
end

function LoadProject()
    local project = ReadFileSafe(Filenames.project)
    if type(project) ~= "table" then
        BroadcastFatalError("Cannot load project file.")
    end
    Project = project
end



-- STATE --


-- Every phase gets its own state file, numbered by Epoch, and the label holds
-- the Epoch too. The label is saved with the world (in the turtle's block
-- data), while files are written immediately. After a crash the world can
-- roll back to an earlier phase; the label then names the state that matches
-- the world, and that one is loaded.

function StateFilename(epoch)
    return Filenames.state .. "_" .. epoch
end

function SetEpochLabel()
    os.setComputerLabel(os.getComputerID() .. "@" .. Project.serverAddress .. "#" .. Epoch)
end

function EpochFromLabel()
    local label = os.getComputerLabel()
    return label and tonumber(string.match(label, "#(%d+)$"))
end

-- Epochs of all state files on disk, highest first.
function ListStateEpochs()
    local epochs = {}
    local seen = {}
    local pattern = "^" .. Filenames.state .. "_(%d+)"
    for _, name in ipairs(fs.list("")) do
        local epoch = tonumber(string.match(name, pattern))
        if epoch and not seen[epoch] then
            seen[epoch] = true
            table.insert(epochs, epoch)
        end
    end
    table.sort(epochs, function (a, b) return a > b end)
    return epochs
end

function PersistState()
    local state = {
        epoch = Epoch,
        assignedLayer = AssignedLayer,
        initialFuel = InitialFuel,
        activePhase = ActivePhase.name,
        phaseArgs = PhaseArgs,
        layerProgress = LayerProgress,
        startFacing = StartFacing,
        outboundReading = OutboundReading,
    }

    -- The file must exist before the label points at it.
    WriteFileSafe(StateFilename(Epoch), textutils.serialize(state))
    SetEpochLabel()

    DeleteFileSafe(StateFilename(Epoch - StateHistoryLength))
end

function LoadState()
    local state = nil
    local epoch = EpochFromLabel()

    if epoch then
        state = ReadFileSafe(StateFilename(epoch))
        if type(state) ~= "table" then
            BroadcastFatalError("No state for epoch " .. epoch .. " (from the label).")
        end
    else
        -- Someone changed the label. Best guess: the newest state.
        print("Label has no epoch, using the newest state.")
        for _, e in ipairs(ListStateEpochs()) do
            state = ReadFileSafe(StateFilename(e))
            if type(state) == "table" then
                break
            end
        end
        if type(state) ~= "table" then
            BroadcastFatalError("Cannot load state.")
        end
    end

    Epoch = state.epoch
    AssignedLayer = state.assignedLayer
    InitialFuel = state.initialFuel
    ActivePhase = Phase[state.activePhase]
    PhaseArgs = state.phaseArgs
    LayerProgress = state.layerProgress
    StartFacing = state.startFacing
    OutboundReading = state.outboundReading

    if StartFacing == nil or OutboundReading == nil then
        BroadcastFatalError("State is from an older version. Clear the turtle and rejoin the project.")
    end
end

function ClearStateFiles()
    for _, epoch in ipairs(ListStateEpochs()) do
        DeleteFileSafe(StateFilename(epoch))
    end
    DeleteFileSafe(Filenames.state) -- Older versions used a single file
end



-- FILTERS --


function LoadFilters()
    local filters = {}
    if not fs.exists(Filenames.filter) then
        return filters
    end
    local handle = fs.open(Filenames.filter, "r")
    local line = nil
    repeat
        line = handle.readLine()
        if line then
            table.insert(filters, line)
        end
    until not line
    handle.close()
    return filters
end
