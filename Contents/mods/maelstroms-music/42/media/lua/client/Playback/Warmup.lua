require "Namespace"
require "Log"
require "SoundRegistry"

MaelstromMusic.Playback.Warmup = {}

local PHASE_MENU = 1
local PHASE_LOADING = 2
local PHASE_INGAME = 3

local warmed = {}
local queue = {}
local queuedNames = {}
local phase = PHASE_MENU

-- Decodes a track by playing it silently for an instant, which fills the sound cache of the engine.
local function warmTrack(soundName)
    if not MaelstromMusic.SoundRegistry.ensure(soundName) then
        return false
    end
    local gameSound = GameSounds.getSound(soundName)
    local emitter = IsoWorld.instance:getFreeEmitter()
    local id = emitter:playClip(gameSound:getRandomClip(), nil)
    if id then
        emitter:setVolume(id, 0)
        emitter:stopSound(id)
    end
    return true
end

-- Whether a track was already pre-decoded.
function MaelstromMusic.Playback.Warmup.isWarmed(soundName)
    return soundName ~= nil and warmed[soundName] == true
end

-- Queues a track for pre-decoding.
function MaelstromMusic.Playback.Warmup.request(soundName)
    if not soundName or warmed[soundName] or queuedNames[soundName] then
        return
    end
    queuedNames[soundName] = true
    table.insert(queue, soundName)
end

-- Warms one queued track per frame, once the loading screen has started.
local function onRenderTick()
    if #queue == 0 or phase == PHASE_MENU then
        return
    end

    local soundName = table.remove(queue, 1)
    queuedNames[soundName] = nil
    local ok, warmedNow = pcall(warmTrack, soundName)
    if ok and warmedNow then
        warmed[soundName] = true
    end
end

Events.OnRenderTick.Add(onRenderTick)

Events.OnMainMenuEnter.Add(function()
    phase = PHASE_MENU
end)

Events.OnPreMapLoad.Add(function()
    phase = PHASE_LOADING
end)

Events.OnGameStart.Add(function()
    phase = PHASE_INGAME
end)
