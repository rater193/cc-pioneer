-- Pioneer link 1.1 | Command Computer or turtle
-- Config ---------------------------------------------------------------------
local serverUrl = "ws://127.0.0.1:18473/turtle"
local movementLimit = 8 -- Total successful moves per run, including vertical.
local idleLimit = 600 -- Stop after ten minutes without a command.

-- Connection and safety state ------------------------------------------------
local socket, pairingCode, paired
local movesRemaining = movementLimit
local enabled = false
local lastAction = "Waiting for pairing"
local idleTimer
local stationary = not turtle
local actions = turtle and {
    forward = turtle.forward, back = turtle.back, up = turtle.up, down = turtle.down,
    left = turtle.turnLeft, right = turtle.turnRight
} or {}

-- Functions / local controls -------------------------------------------------
local function draw()
    term.clear()
    term.setCursorPos(1, 1)
    print("Pioneer link / #" .. os.getComputerID())
    print(paired and "Connected" or ("Pair code " .. (pairingCode or "...")))
    print(enabled and "Movement enabled" or "Inspection only")
    if stationary then
        print("Command Computer")
    else
        print("Moves left " .. movesRemaining)
        print("Fuel " .. turtle.getFuelLevel())
    end
    print(lastAction)
    print("")
    print(stationary and "Q stop" or "M toggle movement / Q stop")
end

local function refreshTimer()
    if idleTimer then os.cancelTimer(idleTimer) end
    idleTimer = os.startTimer(idleLimit)
end

-- Functions / report only basic game data. Never read files or run code. ------
local function itemName(item)
    return item and item.name or "empty"
end

local function status()
    if stationary then
        local x,y,z = commands.getBlockPosition()
        return {device = "command_computer", x = x, y = y, z = z, movement = false}
    end
    local slots = {}
    for slot = 1, 16 do
        local item = turtle.getItemDetail(slot)
        if item then slots[tostring(slot)] = { name = item.name, count = item.count } end
    end
    return {
        fuel = turtle.getFuelLevel(), selected = turtle.getSelectedSlot(),
        left = itemName(turtle.getEquippedLeft()), right = itemName(turtle.getEquippedRight()),
        inventory = slots, movement = enabled, movesRemaining = movesRemaining
    }
end

local function block(inspect)
    local found, detail = inspect()
    if found then return {name = detail.name, state = detail.state} end
    return "empty"
end

-- Only query fixed adjacent coordinates. Do not forward block entity data.
local function neighbors()
    local x,y,z = commands.getBlockPosition()
    local function readBlock(dx,dy,dz)
        local ok, info = pcall(commands.getBlockInfo, x+dx, y+dy, z+dz)
        if not ok or not info then return "unavailable" end
        return {name = info.name, state = info.state}
    end
    return {
        north = readBlock(0,0,-1), south = readBlock(0,0,1),
        west = readBlock(-1,0,0), east = readBlock(1,0,0),
        above = readBlock(0,1,0), below = readBlock(0,-1,0)
    }
end

local function perform(action)
    if action == "status" then return status() end
    if stationary then
        if action == "look" then return neighbors() end
        error("Command Computer is read-only", 0)
    end
    if action == "look" then
        return {front = block(turtle.inspect), above = block(turtle.inspectUp),
            below = block(turtle.inspectDown)}
    end
    local move = actions[action]
    if not move or not enabled then error("Movement locked", 0) end
    local turning = action == "left" or action == "right"
    if not turning and movesRemaining <= 0 then error("Movement limit reached", 0) end
    local ok, reason = move()
    if not ok then error(reason or "Blocked", 0) end
    if not turning then movesRemaining = movesRemaining - 1 end
    return status()
end

-- Functions / protocol -------------------------------------------------------
local function send(message)
    socket.send(textutils.serializeJSON(message))
end

local function receive(raw)
    if #raw > 512 then return end
    local message = textutils.unserializeJSON(raw)
    if type(message) ~= "table" then return end
    if not paired and message.type == "code" then
        pairingCode = tostring(message.code)
    elseif pairingCode and message.type == "paired" then
        paired, lastAction = true, "Ready"
        refreshTimer()
    elseif paired and message.type == "request" and type(message.action) == "string" then
        refreshTimer()
        local ok, result = pcall(perform, message.action)
        lastAction = message.action .. (ok and " OK" or " failed")
        send({type = "result", id = message.id, ok = ok, result = result})
    end
    draw()
end

-- Main loop / one session only. Disconnects always clear permission. ----------
local function run()
    if stationary then
        assert(commands and commands.getBlockPosition and commands.getBlockInfo,
            "Use a Command Computer or turtle")
    else
        assert(turtle.getEquippedLeft, "Use a modern CC:Tweaked turtle")
    end
    assert(http and http.websocket, "Enable HTTP and WebSockets")
    print("Connecting to " .. serverUrl)
    local reason
    socket, reason = http.websocket(serverUrl)
    assert(socket, reason or "Connection failed")
    send({type = "hello", turtle = os.getComputerID()})
    draw()
    refreshTimer()
    while true do
        local event, value, payload, binary = os.pullEvent()
        if event == "key" and value == keys.q then break
        elseif not stationary and event == "key" and value == keys.m and paired and not payload then
            enabled = not enabled
            draw()
        elseif event == "timer" and value == idleTimer then break
        elseif event == "websocket_closed" and value == serverUrl then break
        elseif event == "websocket_message" and value == serverUrl and not binary then
            receive(payload)
        end
    end
end

local ok, reason = pcall(run)
if socket then pcall(socket.close) end
if not ok then printError(reason) else print("Disconnected") end
