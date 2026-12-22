--!strict
-- S-43b 加算分のチャージ（D-224・D-322 ⑤）。雇用の面接 S-21c と同じ形：全自動、ボタンなし（触ると速まる）。
--   - 始めに「Rebirth Bonus!」の札を弾ませて出し、加算分をここで初めて知らせる（D-370 ⑦。引き直しのあとは出さない）。
--   - 上から順（STR → MAG → AGI → DEX → HP）に加算分の棒が伸びて止まる（雇用と同じ。最後が HP：D-312）。
--   - Total（HP を含む5項目の合計：D-404）は引き継ぐ分の合計から始め、各行が決まるたびにカウントアップ。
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
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")

local C = Tokens.color
local new = Create.new

local STEP = 0.3 -- 1行あたりの秒（仮。本番の値は M8-FX で決めてマスターデータへ）
local BANNER_IN = 0.35 -- Rebirth Bonus! の札が弾んで出る秒（画面の動きの値）
local BANNER_HOLD = 0.9 -- 札を見せておく秒
local BANNER_OUT = 0.25 -- 札が消える秒
local BURST_SIDE = 250 -- 光を飛ばす位置：札の中心から左右へ（札の幅 460 の端の少し外）
local BURST_SIZE = 70 -- 光の飛ぶ距離の目安（語に届かない長さ）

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
	local stopRoll: (() -> ())? = nil -- 数字が回る音（ループ。雇用の面接と同じ音）
	local function endRoll()
		if stopRoll then
			stopRoll()
			stopRoll = nil
		end
	end
	-- 加算分をここで初めて知らせる札（D-370 ⑦）。引き直しのあと（前回の結果がある）は出さない
	local function bonusBanner()
		-- 札は金の題の札の部品（D-395）。部品ごとまとめて消すため CanvasGroup にする
		local banner: CanvasGroup = new("CanvasGroup", {
			Name = "RebirthBonus",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(460, 96),
			BackgroundColor3 = Color3.new(1, 1, 1),
			ZIndex = 30,
			Parent = panel.frame,
		})
		Components.corner(16).Parent = banner
		Components.gradient(C.ctaGold, C.ctaGoldLow).Parent = banner
		Components.stroke(C.ctaGoldRim, 4).Parent = banner
		Components.backdrop(banner, "plate", { material = "on" })
		local t =
			Components.text({ text = Words.rebirthBonus, size = 40, color = C.inkDark, font = Tokens.font.display })
		t.AutomaticSize = Enum.AutomaticSize.None
		t.Size = UDim2.fromScale(1, 1)
		t.ZIndex = 31
		t.Parent = banner
		local s = new("UIScale", { Scale = 0.2, Parent = banner })
		Sfx.play("rebirth_bonus")
		TweenService
			:Create(s, TweenInfo.new(BANNER_IN / speed, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		task.wait(BANNER_IN / speed)
		-- 光は札の両端から飛ばす（真ん中に飛ばすと筋が語の上に重なって読めない）
		local c = Motion.center(banner)
		Motion.burst(c - Vector2.new(BURST_SIDE, 0), C.rewardGlow, BURST_SIZE)
		Motion.burst(c + Vector2.new(BURST_SIDE, 0), C.rewardGlow, BURST_SIZE)
		task.wait(BANNER_HOLD / speed)
		TweenService
			:Create(
				s,
				TweenInfo.new(BANNER_OUT / speed, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Scale = 0.6 }
			)
			:Play()
		TweenService:Create(banner, TweenInfo.new(BANNER_OUT / speed), { GroupTransparency = 1 }):Play()
		task.wait(BANNER_OUT / speed)
		banner:Destroy()
	end
	task.spawn(function()
		task.wait(0.3)
		if r.previousBonus == nil and alive then
			bonusBanner()
		end
		if not alive then
			return
		end
		stopRoll = Sfx.loop("hire_stat_roll")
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
			Sfx.play("hire_stat_lock")
			if key == "hp" then
				endRoll() -- 最後の数字が決まったら回る音を止める
			end
			if panel.totalValue then -- HP も Total に入る（D-404）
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
				Sfx.play(if q == "great" then "rebirth_high" else "hire_stat_good") -- 上限の9割以上は特別な音
				-- 行の地は質感の部品なので、面の色は setMaterial で替える（D-395。特別＝金、良い＝縁だけ）
				if q == "great" then
					Components.setMaterial(row.frame, "on")
				end
				if row.frame:FindFirstChildOfClass("UICorner") == nil then
					Components.corner(6).Parent = row.frame -- 縁の線を部品の角に沿わせる
				end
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
				Sfx.play(if tier == "amazing" then "rebirth_high" else "hire_total_great")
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
			endRoll()
		end,
	}
end

Nav.register("RebirthCharge", build)

return {}
