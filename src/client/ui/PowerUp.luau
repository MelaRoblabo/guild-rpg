--!strict
-- 自動装備で戦力（D-500）が上がったときの見せ方。自動装備のある画面で共通に使う（画面ごとに作り分けない）。
--   音：装備の金具の音に続けて、強くなった音（上がらなかったときは金具の音だけ）
--   数字：増えた分を緑で大きく浮かべる（減ったら赤）

local Motion = require("./Motion")
local Sfx = require("../audio/Sfx")
local Tokens = require("./Tokens")
local HubState = require("../hub/HubState")

local C = Tokens.color

local PowerUp = {}

-- 金具の音から、強くなった音までの間（画面の動きの秒。ゲームの数値ではない）
local RISE_DELAY = 0.12
local FLOAT_SIZE = 44

-- gain：付け替えで変わった戦力
function PowerUp.sound(gain: number)
	Sfx.play("equip_change")
	if gain > 0 then
		task.delay(RISE_DELAY, function()
			Sfx.play("equip_power_up")
		end)
	end
end

function PowerUp.float(at: GuiObject, gain: number)
	if gain == 0 then
		return
	end
	Motion.floatText(
		at,
		(if gain > 0 then "▲" else "▼") .. HubState.formatNumber(math.abs(gain)),
		if gain > 0 then C.upDark else C.warnDark,
		FLOAT_SIZE
	)
end

return PowerUp
