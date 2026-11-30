--!strict
-- S-43b 加算分のチャージ（D-224・D-322 ⑤）。雇用の面接 S-21c と同じ形：全自動、ボタンなし（触ると速まる）。
--   - 上から順（STR → MAG → AGI → DEX → HP）に加算分の棒が伸びて止まる（雇用と同じ。最後が HP：D-312）。
--   - Total（HP を除く4項目の合計：Q-006）は引き継ぐ分の合計から始め、STR〜DEX が決まるたびにカウントアップ。
--     最後に段（加算分の合計÷最大の合計：D-322 ⑤）で光る。
--   - 上限の statGoodRatio 以上は行が光り、rebirthGreatRatio 以上は金の光（仮の短い動き。本番は M8-FX）。
--   - 終わったら S-43c（比較・引き直し）へ。引き直しのあとも、ここを通って新しい値を見せる。

local TweenService = game:GetService("TweenService")

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HireCommon = require("../hire/HireCommon")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local RebirthCommon = require("./RebirthCommon")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")

local C = Tokens.color
local new = Create.new

local STEP = 0.3 -- 1行あたりの秒（仮。本番の値は M8-FX で決めてマスターデータへ）

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local r = view and view.rebirthSession
	local frame = Screen.scene("RebirthCharge")
	if not r then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local adv = view.adventurers[r.adventurerUid]
	RebirthCommon.portrait(
		frame,
		{ kind = if adv.uniqueId then "unique" else "general", appearanceId = RebirthCommon.face(r, adv) }
	)
	local panel = RebirthCommon.statPanel(frame, adv, r, r.currentBonus, nil, adv.rebirthCount + 1)
	-- 右上の × は出さない（転生は完了まで抜けられない：D-323）

	-- 加算分を空にしてから、決まる順に伸ばす
	for key, row in panel.rows do
		row.bonusFill:SetAttribute("Target", row.bonusFill.Size.X.Scale)
		row.bonusFill.Size = UDim2.new(0, 0, 1, -4)
		row.number.Text = tostring(r.inherited[key])
		row.delta.Text = "" -- 加算分は決まったときに出す
	end
	local bonusSum = 0
	if panel.totalDelta then
		panel.totalDelta.Text = ""
	end
	local totalNow = RebirthCommon.total(r.inherited)
	if panel.total then
		HireCommon.paintTotal(panel.total, nil)
	end
	if panel.totalValue then
		panel.totalValue.Text = tostring(totalNow)
	end
	local speed = 1
	local tap: TextButton = new("TextButton", {
		Name = "SpeedUp",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = frame,
	})
	tap.Activated:Connect(function()
		speed = 4
	end)
	local alive = true
	task.spawn(function()
		task.wait(0.3)
		for _, key in RebirthCommon.chargeOrder() do
			if not alive then
				return
			end
			local row = panel.rows[key]
			local target = row.bonusFill:GetAttribute("Target") :: number
			TweenService:Create(
				row.bonusFill,
				TweenInfo.new(STEP / speed, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = UDim2.new(target, 0, 1, -4) }
			):Play()
			task.wait(STEP / speed)
			row.number.Text = tostring(r.inherited[key] + r.currentBonus[key])
			row.delta.Text = RebirthCommon.plus(r.currentBonus[key])
			if key ~= "hp" and panel.totalValue then
				local from = totalNow
				totalNow += r.currentBonus[key]
				bonusSum += r.currentBonus[key]
				Motion.countUp(panel.totalValue, from, totalNow)
				if panel.totalDelta then
					panel.totalDelta.Text = RebirthCommon.plus(bonusSum)
				end
			end
			local q = RebirthCommon.quality(r.currentBonus[key], r.bonusMax[key])
			if q then
				row.frame.BackgroundColor3 = if q == "great" then C.rewardGlow else C.ch52
				Components.stroke(if q == "great" then C.ctaGoldLow else C.bronzeHi, 3).Parent = row.frame
				task.wait((if q == "great" then 0.5 else 0.2) / speed)
			end
		end
		-- 最後の HP で Total の段を確定（雇用の D-312 と同じ）
		if panel.total then
			local total = RebirthCommon.total(RebirthCommon.finalStats(r.inherited, r.currentBonus))
			local tier = RebirthCommon.totalTier(r.currentBonus, r.bonusMax)
			HireCommon.paintTotal(panel.total, total, tier)
			if tier then
				Motion.bump(panel.total)
			end
			task.wait((if tier then 0.8 else 0.3) / speed)
		end
		task.wait(0.4 / speed)
		if alive then
			api.replace("RebirthCompare")
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		locked = true,
		destroy = function()
			alive = false
		end,
	}
end

Nav.register("RebirthCharge", build)

return {}
