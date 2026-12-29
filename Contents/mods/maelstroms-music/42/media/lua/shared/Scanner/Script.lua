require "Namespace"

MaelstromMusic.Scanner.Script = {}

local WORLD_DISTANCE_MIN = 2
local WORLD_DISTANCE_MAX = 75
local FLAT_DISTANCE_MAX = 75

-- Name of the sound that plays one track of a station.
function MaelstromMusic.Scanner.Script.soundName(stationId, index)
    -- Not "BroadcastTrack_": installs older than 42.23 still load a leftover generated script with those names.
    return "MaelstromTrack_" .. stationId .. "_" .. index
end

-- Whether the tracks of a kind of station come out of a device in the world.
local function isDevice(kind)
    return kind == "radio" or kind == "television"
end

-- Sound category of a kind of station.
local function category(kind)
    -- No "music" in it for devices: mods such as KnoxInventory mute every foreign sound whose category
    -- says music while their own car radio is on, which silenced the radios inside vehicles.
    if isDevice(kind) then
        return "Maelstrom Radio"
    end
    return "Maelstrom Music"
end

-- Only radios and TVs play in the world, a 3D sound ticking without a player crashes the menu.
local function spatialProperties(kind)
    if isDevice(kind) then
        return "true", "\t\tdistanceMin = " .. WORLD_DISTANCE_MIN .. ",\n\t\tdistanceMax = " .. WORLD_DISTANCE_MAX .. ",\n"
    end
    return "false", "\t\tdistanceMax = " .. FLAT_DISTANCE_MAX .. ",\n"
end

-- Path of a track inside its mod, pooled tracks may come from a folder of their own.
local function trackPath(station, index)
    local folder = station.trackDirs and station.trackDirs[index] or station.rawName
    if folder == "" then
        return station.rawDir .. "/" .. station.trackFiles[index]
    end
    return station.rawDir .. "/" .. folder .. "/" .. station.trackFiles[index]
end

-- Builds the sound of one track, written as a sound script block.
local function block(soundName, station, index)
    local is3D, distances = spatialProperties(station.kind)
    return "sound " .. soundName .. "\n" ..
        "{\n" ..
        "\tcategory = " .. category(station.kind) .. ",\n" ..
        "\tmaster = Ambient,\n" ..
        "\tis3D = " .. is3D .. ",\n" ..
        "\tclip\n" ..
        "\t{\n" ..
        "\t\tfile = " .. trackPath(station, index) .. ",\n" ..
        distances ..
        "\t}\n" ..
        "}\n"
end

-- Builds the name and block of every track of every station.
function MaelstromMusic.Scanner.Script.definitions(stations, stationIds)
    local definitions = {}
    for _, stationId in ipairs(stationIds) do
        local station = stations[stationId]
        for index = 1, #station.trackFiles do
            local soundName = MaelstromMusic.Scanner.Script.soundName(stationId, index)
            table.insert(definitions, { name = soundName, block = block(soundName, station, index) })
        end
    end
    return definitions
end
