require "Namespace"
require "Playback/Device"

MaelstromMusic.Playback.Discovery = {}

local DISCOVERY_RADIUS = 20

-- Whether a world object is a radio or a television, which the engine keeps as separate classes.
local function isWorldDevice(object)
    return instanceof(object, "IsoRadio") or instanceof(object, "IsoTelevision")
end

-- Starts playback on powered radios and televisions that are held, in the vehicle of the player or within 20 tiles.
function MaelstromMusic.Playback.Discovery.scan()
    local player = getPlayer()
    if not player then
        return
    end

    local primary = player:getPrimaryHandItem()
    local secondary = player:getSecondaryHandItem()
    if primary and instanceof(primary, "Radio") then
        MaelstromMusic.Playback.Device.ensurePlaying(primary)
    end
    if secondary and instanceof(secondary, "Radio") then
        MaelstromMusic.Playback.Device.ensurePlaying(secondary)
    end

    if player:getVehicle() then
        local part = player:getVehicle():getPartById("Radio")
        if part and part:getDeviceData() then
            MaelstromMusic.Playback.Device.ensurePlaying(part)
        end
    end

    local square = player:getSquare()
    if square then
        local playerX, playerY, playerZ = player:getX(), player:getY(), player:getZ()
        local cell = getCell()
        for dx = -DISCOVERY_RADIUS, DISCOVERY_RADIUS do
            for dy = -DISCOVERY_RADIUS, DISCOVERY_RADIUS do
                local sq = cell:getGridSquare(playerX + dx, playerY + dy, playerZ)
                if sq then
                    local objects = sq:getObjects()
                    for i = 0, objects:size() - 1 do
                        local obj = objects:get(i)
                        if isWorldDevice(obj) and obj:getDeviceData() then
                            MaelstromMusic.Playback.Device.ensurePlaying(obj)
                        end
                    end
                end
            end
        end
    end
end
