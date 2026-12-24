--!strict
-- 別の世界の開封演出の絵と音を、見た演出と、もうすぐ初出しの演出だけ、遊んでいる裏で読んでおく（最初の読み込み画面には足さない）

local ContentProvider = game:GetService("ContentProvider")

local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Clockwork = require("./worlds/Clockwork")
local Meadow = require("./worlds/Meadow")
local Pillar = require("./worlds/Pillar")
local Session = require("../Session")
local Starforge = require("./worlds/Starforge")
local DragonHoard = require("./worlds/DragonHoard")
local Warp = require("./worlds/Warp")
local Ocean = require("./worlds/Ocean")
local WorldTree = require("./worlds/WorldTree")
local master = require("../Master")

local FxWarm = {}

local WORLDS: { [string]: { images: () -> { string }, sounds: () -> () } } = {
	meadow = { images = Meadow.images, sounds = Meadow.prepareSounds },
	clockwork = { images = Clockwork.images, sounds = Clockwork.prepareSounds },
	ocean = { images = Ocean.images, sounds = Ocean.prepareSounds },
	pillar = { images = Pillar.images, sounds = Pillar.prepareSounds },
	starforge = { images = Starforge.images, sounds = Starforge.prepareSounds },
	dragon = { images = DragonHoard.images, sounds = DragonHoard.prepareSounds },
	warp = { images = Warp.images, sounds = Warp.prepareSounds },
	worldtree = { images = WorldTree.images, sounds = WorldTree.prepareSounds },
}

local done: { [string]: boolean } = {}

local function check()
	local view = Session.view
	if view == nil then
		return
	end
	for _, w in ChestFx.warmWorlds(view, master) do
		local row = WORLDS[w.id]
		if row and not done[w.id] then
			done[w.id] = true
			task.spawn(function()
				row.sounds()
				pcall(function()
					ContentProvider:PreloadAsync(row.images())
				end)
			end)
		end
	end
end

function FxWarm.start()
	Session.changed:connect(check)
	check()
end

return FxWarm
