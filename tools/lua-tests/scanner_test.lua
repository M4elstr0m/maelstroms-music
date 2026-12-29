-- Run from the repository root: lua5.1 tools/lua-tests/scanner_test.lua
local Support = dofile("tools/lua-tests/support.lua")
Support.installEvents()
local World = dofile("tools/lua-tests/scanner_world.lua")
require "Namespace"
require "Scanner/Scanner"

local Scanner = MaelstromMusic.Scanner
Scanner.run()

local broadcasts, backgrounds = MaelstromMusic.Broadcasts, MaelstromMusic.Backgrounds
local count = 0
for _ in pairs(broadcasts) do count = count + 1 end
Support.equal("radios and TVs of the base mod and the addon are registered", count, 4)
Support.check("the scan runs on game boot and when mods change", #Support.handlers.OnGameBoot == 1 and #Support.handlers.OnModsModified == 1)
Support.equal("the scan is flagged complete", MaelstromMusic.ScanComplete, true)

local example = broadcasts.radio_example
Support.check("a radio keeps its title, kind and flags", example.title == "Example Radio" and example.kind == "radio" and example.shuffle and example.fade)
Support.equal("only playable tracks are listed, sorted", table.concat(example.trackFiles, ","), "one.mp3,two.ogg")
Support.equal("the sound names follow the station id", example.tracks[2], "MaelstromTrack_radio_example_2")
Support.equal("an automatic frequency is hashed from the id", example.frequency, 88600)
Support.equal("presets are on by default", example.autoPreset, true)

local tv = broadcasts.tv_tvnews
Support.check("a television is a television", tv.kind == "television" and tv.autoPreset == false)

local night = broadcasts.radio_night
Support.equal("a station of an addon with the same title and mergeTracks is merged in", table.concat(night.trackFiles, ","), "a.mp3,b.mp3,x.mp3,z.mp3")
Support.check("sequences chain a hand off", night.forcedNext[1] == 2 and night.forcedNext[3] == 1 and night.forcedNext[4] == 1)
Support.check("the targets of a sequence are gated", night.gated[1] == true and night.gated[2] == true and night.gated[3] == nil)
Support.equal("invalid sequences are dropped", (function() local n = 0 for _ in pairs(night.forcedNext) do n = n + 1 end return n end)(), 3)
Support.equal("a fixed frequency taken by another station is lost", night.frequency, 104200)
Support.equal("addon stations are namespaced by their mod", broadcasts.radio_fallout_galaxy.frequency, 95400)
Support.equal("an addon station without mergeTracks stays separate", broadcasts.radio_fallout_nightfo, nil)

Support.check("a station without a title, tracks or valid JSON is skipped",
    broadcasts.radio_bad == nil and broadcasts.radio_empty == nil and broadcasts.radio_broken == nil)

Support.check("only the first mod's backgrounds are used", backgrounds.bg_calm ~= nil and backgrounds.bg_tense ~= nil and backgrounds.bg_ignored == nil)
Support.check("a background needs a drama value", backgrounds.bg_nodrama == nil)
Support.check("a background keeps its drama and shuffle", backgrounds.bg_calm.drama == 1 and backgrounds.bg_calm.shuffle == true and backgrounds.bg_tense.drama == 6)

local menu = MaelstromMusic.MainMenuStation
Support.equal("main menu tracks of all sources are pooled", table.concat(menu.trackFiles, ","), "theme1.mp3,theme2.flac,fallout.mp3")
Support.check("a pooled station shuffles", menu.shuffle == true and menu.tracks[3] == "MaelstromTrack_mainmenu_3")
local death = MaelstromMusic.DeathStation
Support.equal("game over tracks are pooled", table.concat(death.trackFiles, ","), "d1.mp3,d2.ogg")

local sounds = 0
for _ in pairs(World.sounds) do sounds = sounds + 1 end
Support.equal("one sound is registered per track, without any file being written", sounds, 16)
Support.equal("a radio track is a 3D sound with a distance range", World.sounds.MaelstromTrack_radio_example_1,
    "sound MaelstromTrack_radio_example_1\n{\n\tcategory = Maelstrom Radio,\n\tmaster = Ambient,\n\tis3D = true,\n\tclip\n\t{\n\t\tfile = media/radios/example/one.mp3,\n\t\tdistanceMin = 2,\n\t\tdistanceMax = 75,\n\t}\n}\n")
local calm = World.sounds.MaelstromTrack_bg_calm_1
Support.check("a background track is a flat sound", calm:find("is3D = false,", 1, true) ~= nil and calm:find("distanceMin", 1, true) == nil)
Support.check("no radio or TV sound can be mistaken for a soundtrack by another mod", (function()
    for name, block in pairs(World.sounds) do
        local device = name:find("^MaelstromTrack_radio_") or name:find("^MaelstromTrack_tv_")
        if device and (block:lower():find("category = [^\n]*music") or block:find("master = Music", 1, true)) then return false end
    end
    return true
end)())
Support.check("a background keeps the music category", World.sounds.MaelstromTrack_bg_calm_1:find("category = Maelstrom Music,", 1, true) ~= nil)
Support.check("a merged track points into its own addon folder", World.sounds.MaelstromTrack_radio_night_4:find("file = media/radios/nightfo/z.mp3,", 1, true) ~= nil)
Support.check("pooled tracks live in their pool folder", World.sounds.MaelstromTrack_mainmenu_1:find("file = media/mainmenu/theme1.mp3,", 1, true) ~= nil
    and World.sounds.MaelstromTrack_death_1:find("file = media/deaths/dead/d1.mp3,", 1, true) ~= nil)

for name, block in pairs(World.sounds) do Support.trace(name, (block:gsub("\n", " "))) end

Scanner.run()
Support.equal("a second scan registers every sound again", World.registrations, 32)
Support.equal("the same scan assigns the same frequencies", MaelstromMusic.Broadcasts.radio_example.frequency, 88600)

Support.finish()
