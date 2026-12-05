WorkingSide = {
    left = "left",
    right = "right"
}

Direction = {
    facingCorridor = "the corridor",
    awayFromCorridor = "away from the corridor",
    outbound = "outbound",
    inbound = "inbound"
}

Communication = {}

Communication.protocol = {
    request = "EVB_TeamTurtles_Request",
    response = "EVB_TeamTurtles_Response"
}
Communication.messages = {
    requestLayer = "requestLayer",
    getProject = "getProject"
}

Filenames = {
    project = "tt_project",
    state = "tt_state", -- One file per phase: "tt_state_<epoch>"
    turnFile = "tt_turns", -- No longer used, only cleaned up
    filter = "tt_filter",
    serverState = "tt_server_state"
}

-- How many old phase states to keep. After a server crash the world can roll
-- back several phases (to the last autosave) and the matching state is needed.
StateHistoryLength = 50

TurtleBlockTag = "computercraft:turtle"

RefuelPosition = {
    home = 1,
    spawn = 2
}

MinimumNeededFuel = 400

-- Inventory: the compass block lives in its own slot, the rest is storage.
CompassSlot = 16
LastStorageSlot = 15
CompassBlock = "minecraft:furnace"

-- Facing relative to the corridor, as tracked by the turtle.
RelativeFacing = {
    outbound = 0,
    right = 1,
    inbound = 2,
    left = 3
}

-- Clockwise, so turning right adds 1 like it does for RelativeFacing.
CompassFacings = {
    north = 0,
    east = 1,
    south = 2,
    west = 3
}

ProjectIdLength = 10
