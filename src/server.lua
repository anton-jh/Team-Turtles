



-- STATE --


ServerState = nil



-- FUNCTIONS --


function RunServer(args)
    local loadedState = nil

    loadedState = ReadFileSafe(Filenames.serverState)

    if args then
        local width = tonumber(args[1])
        local height = tonumber(args[2])
        local side = args[3]

        if not width or width <= 0 or not height or height <= 0 or (side ~= WorkingSide.right and side ~= WorkingSide.left) then
            error("Usage: <width> <height> <right|left>")
            return false
        end
        if height % 3 ~= 0 then
            error("Height must be divisible by 3!")
            return false
        end

        ServerState = {
            layers = {},
            turtles = {},
            project = {}
        }

        ServerState.project.serverAddress = os.getComputerID()
        ServerState.project.projectId = os.epoch()
        ServerState.project.width = width
        ServerState.project.height = height
        ServerState.project.workingSide = side
    elseif loadedState then
        ServerState = loadedState
    else
        print("No server session to resume.")
        return false
    end

    
    ServerState.project.filters = LoadFilters()
    SaveServerState()

    while true do
        local id, msg = rednet.receive(Communication.protocol.request)

        local payload = textutils.unserialize(msg)
        local response = MessageHandlers[payload.message](payload, id)

        sleep(0.1)
        rednet.send(id, textutils.serialize(response), Communication.protocol.response)
    end
end

function ClearServer()
    DeleteFileSafe(Filenames.serverState)
end

function SaveServerState()
    WriteFileSafe(Filenames.serverState, textutils.serialize(ServerState))
end



-- MESSAGE HANDLERS --


MessageHandlers = {
    [Communication.messages.getProject] = function (payload, id)
        return ServerState.project
    end,

    [Communication.messages.requestLayer] = function (payload, id)
        if payload.projectId ~= ServerState.project.projectId then
            return {
                layer = nil
            }
        end

        local current = ServerState.turtles[id]

        -- Every layer given to each turtle, in order.
        ServerState.history = ServerState.history or {}
        local history = ServerState.history[id]
        if not history then
            history = { current } -- Empty if current is nil
            ServerState.history[id] = history
        end

        if not payload.previousLayer then
            -- (Re)joining: continue the current layer, if any.
            if current then
                return {
                    layer = current
                }
            end
        elseif payload.previousLayer ~= current then
            -- The turtle is behind. Either it restarted before it could save
            -- the answer, or a crash rolled its world back past one or more
            -- answers (the server's files do not roll back). Replay what it was
            -- given after that layer, so that no layer is skipped.
            for i = 1, #history - 1 do
                if history[i] == payload.previousLayer then
                    return {
                        layer = history[i + 1]
                    }
                end
            end
            return {
                layer = current
            }
        end

        local newLayer = #ServerState.layers + 1
        ServerState.layers[newLayer] = id
        if payload.previousLayer then
            ServerState.layers[payload.previousLayer] = false
        end
        ServerState.turtles[id] = newLayer
        table.insert(history, newLayer)
        SaveServerState()

        return {
            layer = newLayer
        }
    end
}
