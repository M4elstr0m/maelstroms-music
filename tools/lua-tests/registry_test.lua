-- Run from the repository root: lua5.1 tools/lua-tests/registry_test.lua
local Support = dofile("tools/lua-tests/support.lua")

local known, broken = {}, {}
GameSoundScript = { new = function()
    local script = {}
    function script:Load(name, block)
        if broken[name] then error("cannot parse " .. name) end
        script.name, script.block = name, block
    end
    return script
end }
GameSounds = {
    OnReloadSound = function(script) known[script.name] = script.block end,
    isKnownSound = function(name) return known[name] ~= nil end,
}

local logged = {}
local print_ = print
print = function(line) logged[#logged + 1] = tostring(line) print_(line) end
local function loggedWith(part)
    for _, line in ipairs(logged) do
        if line:find(part, 1, true) then return true end
    end
    return false
end

require "Namespace"
require "SoundRegistry"
local Registry = MaelstromMusic.SoundRegistry

Support.equal("every definition is registered", Registry.register({ { name = "a", block = "block a" }, { name = "b", block = "block b" } }), 2)
Support.equal("the game received the block", known.a, "block a")
Support.check("the count is logged", loggedWith("registered 2 of 2 sound(s)."))
Support.check("a registered sound is usable", Registry.ensure("a"))

known = {}
Support.check("a sound dropped by the game is registered again", Registry.ensure("a") and known.a == "block a")
Support.check("only the asked sound is registered again", known.b == nil)
Support.check("an unknown name stays unusable", not Registry.ensure("never"))

logged, known, broken = {}, {}, { b = true }
Support.equal("a failing sound does not stop the others", Registry.register({ { name = "a", block = "a2" }, { name = "b", block = "b2" }, { name = "c", block = "c2" } }), 2)
Support.check("the others are usable", known.a == "a2" and known.c == "c2")
Support.check("the failure is reported once with its reason", loggedWith("could not register every sound, first error:") and loggedWith("cannot parse b"))
Support.check("a sound that fails again is not usable", not Registry.ensure("b"))

known, broken = {}, {}
Registry.register({ { name = "c", block = "c3" } })
Support.check("a new registration forgets removed tracks", not Registry.ensure("a"))

Support.finish()
