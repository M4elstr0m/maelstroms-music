require "MMHarnessConfig"

local MENU_DELAY_MS = 16000
local MENU_PHASE_MS = { from = 5000, to = 13000 }
local START_LOCATION = { x = 10745, y = 9432, z = 0 }

local config = MMHarnessConfig
local steps = {}
local stepIndex, stepStartedAt, menuSince, launched = 0, nil, nil, false
local menuPhase = 0

-- Writes a line the driver reads from the console.
local function report(message)
    print("MMH " .. message)
end

-- Runs a harness action and reports a failure instead of stopping the run.
local function try(label, action)
    local ok, err = pcall(action)
    if not ok then
        report("error " .. label .. ": " .. tostring(err))
    end
    return ok
end

-- Describes what the mod believes about every radio it plays.
local function describeEntries(label)
    local entries = MaelstromMusic.Playback.Cache.entries
    if #entries == 0 then
        report("state " .. label .. " no entry")
    end
    for _, entry in ipairs(entries) do
        local sound = entry.sound
        report("state " .. label .. " mode=" .. tostring(entry.mode) .. " volume=" .. tostring(sound.volume * sound.volumeModifier * sound.fader.level)
            .. " other=" .. tostring(entry.companion and entry.companion.volume) .. " 3d=" .. tostring(sound.sound3D)
            .. " playing=" .. tostring(sound:isPlaying()) .. " at=" .. tostring(sound.x) .. "," .. tostring(sound.y))
    end
    local player = getPlayer()
    report("state " .. label .. " player=" .. tostring(player:getX()) .. "," .. tostring(player:getY())
        .. " inVehicle=" .. tostring(player:getVehicle() ~= nil)
        .. " view=" .. tostring(Viewpoint and Viewpoint.View and Viewpoint.View.next() or "no viewpoint"))
end

-- Adds a step that runs an action once and then waits.
local function step(seconds, action)
    table.insert(steps, { milliseconds = seconds * 1000, action = action })
end

-- Adds a measured phase: the driver analyses the audio between its two markers.
local function phase(name, seconds)
    step(seconds, function() report("phase " .. name) end)
    step(0.5, function()
        describeEntries(name)
        report("end " .. name)
    end)
end

local vehicle, walkie

-- Switches a radio device on, powered, at full volume and on the test station.
local function powerOn(deviceData)
    deviceData:setHasBattery(true)
    deviceData:setPower(1.0)
    deviceData:setDeviceVolume(1.0)
    deviceData:setChannel(config.frequency)
    deviceData:setTurnedOnRaw(true)
end

-- Spawns a car with a charged battery and a radio next to the player.
local function spawnCar()
    local player = getPlayer()
    player:setGodMod(true)
    player:setInvisible(true)
    local square = getCell():getGridSquare(player:getX() + 3, player:getY(), 0)
    vehicle = addVehicleDebug("Base.CarNormal", IsoDirections.S, nil, square)
    vehicle:repair()
    local battery = vehicle:getPartById("Battery")
    try("battery", function() battery:getInventoryItem():setCurrentUsesFloat(1.0) end)
end

-- Seats the player in the driver seat.
local function enterCar()
    local player = getPlayer()
    vehicle:enter(0, player)
    vehicle:setCharacterPosition(player, 0, "inside")
    triggerEvent("OnEnterVehicle", player)
end

-- Gets the player out and a few tiles away from the car.
local function leaveCar()
    local player = getPlayer()
    vehicle:exit(player)
    player:setX(vehicle:getX() - 3)
    player:setY(vehicle:getY())
    triggerEvent("OnExitVehicle", player)
end

-- Turns the car radio on or off.
local function carRadio(on)
    local deviceData = vehicle:getPartById("Radio"):getDeviceData()
    if on then
        powerOn(deviceData)
    else
        deviceData:setTurnedOnRaw(false)
    end
end

-- Puts a switched on portable radio in the hand of the player.
local function holdRadio()
    local player = getPlayer()
    walkie = walkie or player:getInventory():AddItem("Base.RadioRed")
    player:setPrimaryHandItem(walkie)
    powerOn(walkie:getDeviceData())
end

-- Puts the portable radio away, switched off.
local function dropRadio()
    walkie:getDeviceData():setTurnedOnRaw(false)
    getPlayer():setPrimaryHandItem(nil)
end

-- Sets the stereo safe positioning option.
local function stereoSafe(value)
    PZAPI.ModOptions:getOptions("maelstromsmusic"):getOption("stereoSafePositioning"):setValue(value)
end

-- Direction the listener faces: the look angle in a Viewpoint first or third person view, else up the screen.
local function facing()
    local nextView = Viewpoint and Viewpoint.View and Viewpoint.View.next()
    if nextView == "third" or nextView == "isometric" then
        return getPlayer():getLookAngleRadians()
    end
    return math.atan2(-1, -1)
end

-- Places a switched off radio or television, as a moveable object, 45 degrees off the facing direction.
-- A source dead ahead or behind is silent on PulseAudio without stereo safe positioning (ADR 0009).
local function place(class, sprite, itemType, distance)
    local player = getPlayer()
    local angle = facing() + math.pi / 4
    local square = getCell():getGridSquare(player:getX() + distance * math.cos(angle), player:getY() + distance * math.sin(angle), 0)
    report("state placed " .. itemType .. " at " .. tostring(square:getX()) .. "," .. tostring(square:getY())
        .. " facing=" .. tostring(facing()) .. " player=" .. tostring(player:getX()) .. "," .. tostring(player:getY()))
    local object = class.new(getCell(), square, getSprite(sprite))
    object:setDeviceData(object:cloneDeviceDataFromItem(itemType))
    square:AddSpecialObject(object)
    -- Test only: there is no mains power outdoors, so every device runs on a battery.
    local deviceData = object:getDeviceData()
    deviceData:setIsBatteryPowered(true)
    deviceData:setHasBattery(true)
    deviceData:setPower(1.0)
    deviceData:setDeviceVolume(1.0)
    return object
end

-- Runs one action of the vanilla radio window on a device, as a click would.
local function radioAction(device, mode, value)
    local action = ISRadioAction:new(mode, getPlayer(), device, value)
    action["perform" .. mode](action)
end

-- Opens the vanilla radio window on a device, reports its presets and closes it.
local function readPresets(device, label)
    ISRadioWindow.activate(getPlayer(), device)
    local presets = device:getDeviceData():getDevicePresets():getPresets()
    local names = {}
    for index = 0, presets:size() - 1 do
        names[#names + 1] = presets:get(index):getName()
    end
    report("state presets " .. label .. ": " .. table.concat(names, " / "))
    for _, window in pairs(ISRadioWindow.instances or {}) do
        window:close()
    end
end

local placedRadio, television

-- Plans a placed radio and a television, driven only through the vanilla actions.
local function planDevices(staged, suffix)
    step(1, function() stereoSafe(staged) end)
    step(2, function()
        placedRadio = placedRadio or place(IsoRadio, "appliances_radio_01_0", "Base.RadioRed", 3)
        placedRadio:getDeviceData():setChannel(config.frequency)
        readPresets(placedRadio, "radio")
    end)
    step(5, function() radioAction(placedRadio, "ToggleOnOff") end)
    phase("radio_on" .. suffix, 8)
    step(2, function() radioAction(placedRadio, "SetChannel", 88600) end)
    step(3, function() radioAction(placedRadio, "SetChannel", config.frequency) end)
    phase("radio_tuned" .. suffix, 8)
    step(3, function() radioAction(placedRadio, "ToggleOnOff") end)
    step(2, function()
        television = television or place(IsoTelevision, "appliances_television_01_0", "Base.TvBlack", 4)
        television:getDeviceData():setChannel(config.tvFrequency)
        readPresets(television, "television")
    end)
    step(6, function() radioAction(television, "ToggleOnOff") end)
    phase("tv_on" .. suffix, 8)
    step(3, function() radioAction(television, "SetChannel", config.tvFrequency) end)
    phase("tv_tuned" .. suffix, 8)
    step(3, function() radioAction(television, "ToggleOnOff") end)
end

-- Cycles the Viewpoint view until it is the wanted one.
local function selectView(nextWhenWanted)
    for _ = 1, 3 do
        step(2.5, function()
            if Viewpoint and Viewpoint.View and Viewpoint.View.next() ~= nextWhenWanted then
                Viewpoint.View.cycle()
            end
        end)
    end
    step(2, function() report("view ready next=" .. tostring(Viewpoint and Viewpoint.View and Viewpoint.View.next())) end)
end

-- Plans the whole run.
local function plan()
    step(8, function() report("game ready") end)
    if config.viewpointNext then
        selectView(config.viewpointNext)
    end
    step(3, spawnCar)
    step(8, function() end)
    phase("background", 8)
    for _, staged in ipairs(config.stereo) do
        local suffix = staged and "_stereo" or ""
        step(1, function() stereoSafe(staged) end)
        step(1, enterCar)
        step(5, function() carRadio(true) end)
        phase("car_inside" .. suffix, 8)
        step(3, leaveCar)
        phase("car_outside" .. suffix, 8)
        step(3, enterCar)
        phase("car_again" .. suffix, 8)
        step(3, function() carRadio(false) leaveCar() end)
        step(5, holdRadio)
        phase("held" .. suffix, 8)
        step(3, dropRadio)
    end
    for _, staged in ipairs(config.stereo) do
        planDevices(staged, staged and "_stereo" or "")
    end
    step(3, function()
        local player = getPlayer()
        player:setGodMod(false)
        player:setInvisible(false)
        player:Kill(nil)
    end)
    phase("death", 8)
    step(1, function() report("done") end)
end

-- Runs the planned steps one after the other.
local function onTick()
    -- Some mods pause a new game to show a popup, which would stop the scenario.
    if isGamePaused() then
        setGameSpeed(1)
    end
    local now = getTimestampMs()
    if stepStartedAt and now - stepStartedAt < steps[stepIndex].milliseconds then
        return
    end
    if stepIndex >= #steps then
        return
    end
    stepIndex = stepIndex + 1
    stepStartedAt = now
    try("step " .. stepIndex, steps[stepIndex].action)
end

-- Starts a new sandbox world without zombies, as a debug scenario does.
local function launch()
    selectedDebugScenario = { name = "mmharness", startLoc = START_LOCATION }
    try("sandbox", function() SandboxVars.Zombies = 6 end)
    getWorld():setGameMode("Sandbox")
    getWorld():setMap("Muldraugh, KY")
    createWorld("mmharness" .. tostring(ZombRand(1000000)))
    GameWindow.doRenderEvent(false)
    forceChangeState(LoadingQueueState.new())
end

-- Waits for the main menu to settle, measures its theme, then starts the world once.
local function onRenderTick()
    if launched or not menuSince then
        return
    end
    local elapsed = getTimestampMs() - menuSince
    if menuPhase == 0 and elapsed >= MENU_PHASE_MS.from then
        menuPhase = 1
        report("phase menu")
    elseif menuPhase == 1 and elapsed >= MENU_PHASE_MS.to then
        menuPhase = 2
        report("end menu")
    end
    if elapsed < MENU_DELAY_MS then
        return
    end
    launched = true
    report("launching")
    try("launch", launch)
end

Events.OnMainMenuEnter.Add(function() menuSince = menuSince or getTimestampMs() end)
Events.OnRenderTick.Add(onRenderTick)
Events.OnGameStart.Add(function()
    plan()
    report("game started steps=" .. #steps)
    Events.OnTickEvenPaused.Add(onTick)
end)
