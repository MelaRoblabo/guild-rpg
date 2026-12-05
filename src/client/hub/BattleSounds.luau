--!strict
-- 戦っている所の物から鳴らす音（D-393。表の map_battle）。
--   ふつうのダンジョン・レアダンジョンを探索している間、レイドボスと戦っている間、その物（地図の模型）から 3D の音をループで鳴らす。
--   カメラが近くに来たときだけ聞こえる（範囲は表の minDistance・maxDistance）。パーティの面を開いている間は消す。
--   BattleSounds.update(targets)  いま戦っている物の集合を渡す（World3D の refresh から。0.1 秒ごと）

local Nav = require("../ui/Nav")
local Sfx = require("../audio/Sfx")

local BattleSounds = {}

type Playing = { stop: () -> (), mute: (boolean) -> () }
local active: { [Instance]: Playing } = {}

function BattleSounds.update(targets: { [Instance]: boolean })
	for inst in targets do
		if active[inst] == nil and inst.Parent ~= nil then
			local stop, mute = Sfx.attach("map_battle", inst)
			active[inst] = { stop = stop, mute = mute }
		end
	end
	local muted = Nav.has("PartyPanel")
	for inst, p in active do
		if not targets[inst] or inst.Parent == nil then
			p.stop()
			active[inst] = nil
		else
			p.mute(muted)
		end
	end
end

return BattleSounds
