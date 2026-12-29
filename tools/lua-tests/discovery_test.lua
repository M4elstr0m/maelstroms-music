-- Run from the repository root: lua5.1 tools/lua-tests/discovery_test.lua
local Support = dofile("tools/lua-tests/support.lua")
Support.installEvents()

instanceof = function(object, class) return object.class == class end

local function device(class) return { class = class, getDeviceData = function() return {} end } end
local radio, television, chair = device("IsoRadio"), device("IsoTelevision"), device("IsoObject")

local function javaList(items)
    return { size = function() return #items end, get = function(_, index) return items[index + 1] end }
end
local objects = javaList({ radio, television, chair })
getCell = function()
    return { getGridSquare = function(_, x, y)
        if x == 0 and y == 0 then return { getObjects = function() return objects end } end
    end }
end
getPlayer = function()
    return {
        getPrimaryHandItem = function() return nil end,
        getSecondaryHandItem = function() return nil end,
        getVehicle = function() return nil end,
        getSquare = function() return {} end,
        getX = function() return 0 end,
        getY = function() return 0 end,
        getZ = function() return 0 end,
    }
end

require "Namespace"
MaelstromMusic.Playback.Device = { ensurePlaying = function(object) object.ensured = true end }
package.loaded["Playback/Device"] = true
require "Playback/Discovery"

MaelstromMusic.Playback.Discovery.scan()
Support.check("a placed radio is picked up by the scan", radio.ensured == true)
Support.check("a television is picked up by the scan", television.ensured == true)
Support.check("other objects are left alone", chair.ensured == nil)

Support.finish()
