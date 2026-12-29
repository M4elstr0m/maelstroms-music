require "Namespace"
require "Log"
require "Safe"

MaelstromMusic.SoundRegistry = {}

local blocks = {}

-- Creates the sound of a definition and hands it to the game, without any file on disk.
local function add(name)
    local script = GameSoundScript.new()
    script:Load(name, blocks[name])
    GameSounds.OnReloadSound(script)
end

-- Keeps the definitions and registers every sound with the game, returns how many were registered.
function MaelstromMusic.SoundRegistry.register(definitions)
    blocks = {}
    local registered, firstError = 0, nil
    for _, definition in ipairs(definitions) do
        blocks[definition.name] = definition.block
        local ok, err = pcall(add, definition.name)
        if ok then
            registered = registered + 1
        else
            firstError = firstError or err
        end
    end
    MaelstromMusic.Log.write("registered " .. registered .. " of " .. #definitions .. " sound(s).")
    if firstError then
        MaelstromMusic.Log.write("could not register every sound, first error: " .. tostring(firstError))
    end
    return registered
end

-- Returns whether a sound can be played, registering it again when the game has dropped it.
function MaelstromMusic.SoundRegistry.ensure(name)
    if GameSounds.isKnownSound(name) then
        return true
    end
    if not blocks[name] then
        return false
    end
    MaelstromMusic.Safe.call("could not register sound '" .. name .. "'", function()
        add(name)
    end)
    return GameSounds.isKnownSound(name)
end
