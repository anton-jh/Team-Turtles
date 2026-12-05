-- Persisted
Project = {
    serverAddress = nil, -- integer
    projectId = nil, -- string
    width = nil, -- integer
    height = nil, -- integer
    workingSide = nil, -- WorkingSide,
    filters = nil, -- table
}

-- Persisted

AssignedLayer = nil
InitialFuel = nil
ActivePhase = nil
PhaseArgs = nil
LayerProgress = nil
Epoch = 0 -- Increments every phase, also stored in the label (saved with the world)
StartFacing = nil -- RelativeFacing when the active phase started
OutboundReading = nil -- Compass reading when facing outbound (calibrated at spawn)

-- Not persisted

CompletedSteps = 0
Facing = nil -- Current RelativeFacing
Resuming = false
