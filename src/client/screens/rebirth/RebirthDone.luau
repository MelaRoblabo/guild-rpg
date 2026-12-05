--!strict
-- S-43d 転生完了（D-224・D-322 ⑥）。顔は顔の段で決め済みなので、ここでは選ばない。
--   - 左に新しい顔の肖像と「REBORN」のハンコ（雇用の HIRED と同じ動き：D-269）。
--   - 右に転生後の能力（比べた画面と同じ尺度。Total つき）。ギフトが増えた回は +1 の札。
--   - 右下の金は Done（チェックの印）。押すと冒険者の詳細へ戻る。

local Components = require("../../ui/Components")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local RebirthCommon = require("./RebirthCommon")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color

local function build(params: any?, api: Nav.Api): Nav.Built
	local p = (params or {}) :: any
	local view = Session.view
	local adv = view and p.uid and view.adventurers[p.uid]
	local frame = Screen.scene("RebirthDone")
	Screen.closeTopRight(frame, api.close)
	if not adv then
		return { frame = frame, scrim = 1 }
	end
	local portrait = RebirthCommon.portrait(
		frame,
		{ kind = if adv.uniqueId then "unique" else "general", appearanceId = adv.appearanceId }
	)
	local panel
	if p.scale then
		-- 比べた画面と同じ尺度（引き継ぐ分＋加算分／上限）
		panel = RebirthCommon.statPanel(frame, adv, p.scale, p.scale.bonus, nil)
	else
		-- 途中から開いた（尺度が残っていない）：今の値だけ
		local zero = { str = 0, mag = 0, agi = 0, dex = 0, hp = 0 }
		panel = RebirthCommon.statPanel(frame, adv, { inherited = adv.baseStats, bonusMax = zero }, zero, nil)
	end
	if p.gift then
		local gift = master.gifts[p.gift]
		local chip = Components.chip("◆", { "+1", if gift then gift.nameEn else p.gift }, C.numHi)
		chip.Name = "GiftAdded"
		chip.AnchorPoint = Vector2.new(0.5, 0.5)
		chip.Position = UDim2.fromScale(0.5, 0.5)
		chip.Parent = panel.footer -- 面の下の段（右上の札と重ならない）
	end
	Motion.stamp(portrait, Words.reborn, C.warn, 320) -- 雇用の HIRED と同じ色
	Sfx.play("rebirth_done") -- 転生の完了（ハンコの音は Motion.stamp が鳴らす）

	local actions = Screen.actionRow(frame)
	local done = Components.button({
		kind = "gold",
		width = 300,
		icon = Components.icon.check,
		label = Words.done,
		name = "Done",
		glyph = "A",
		onClick = function()
			api.close() -- 冒険者の詳細へ戻る
		end,
	})
	done.LayoutOrder = 2
	done.Parent = actions
	return { frame = frame, scrim = 1 }
end

Nav.register("RebirthDone", build)

return {}
