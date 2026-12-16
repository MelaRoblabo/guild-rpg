--!strict
-- ジョブチェンジの演出（D-453）。転生の 3D の舞台（RebirthStage）を、顔の替わらない「光だけ」の短い流れで再生する。
--   - 光の色は新しい職の系統の色（JobChangeCommon.LINE_COLORS）。光が弾ける瞬間に新しい職の名前をハンコで押し、ジングルを鳴らす。
--   - 3D の地図がなければ 2D の仮の動き（肖像が光って職名のハンコ）。
--   - 触ると速まる。右上の × は出さず、途中で抜けられない。終わったら結果の1枚（JobChangeResult）へ。
--   params：{ uid, fromJobId, toJobId, fromCap, toCap }

local TweenService = game:GetService("TweenService")

local Create = require("../../ui/Create")
local JobChangeCommon = require("./JobChangeCommon")
local Loc = require("../../ui/Loc")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local RebirthStage = require("../../rebirth/RebirthStage")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Components = require("../../ui/Components")
local master = require("../../Master")

local new = Create.new

-- 2D の仮の動きの拍の秒（見た目の長さ。ゲームの数値ではない）
local BEAT = { hold = 0.5, glow = 0.8, reveal = 0.9 }
local STAMP_SIZE = 300

local function play2D(
	frame: Frame,
	appearanceId: string,
	tint: Color3,
	speed: () -> number,
	alive: () -> boolean,
	onReveal: () -> (),
	done: () -> ()
)
	local pic, fill = Components.skin("well", {
		name = "Portrait",
		size = UDim2.fromOffset(300, 330),
		material = "well",
	})
	pic.AnchorPoint = Vector2.new(0.5, 0.5)
	pic.Position = UDim2.fromScale(0.5, 0.5)
	pic.Parent = frame
	Portrait.fill(fill, appearanceId)
	local glow: Frame = new("Frame", {
		Name = "Glow",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = tint,
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = pic,
	})
	task.spawn(function()
		task.wait(BEAT.hold / speed())
		if not alive() then
			return
		end
		TweenService:Create(glow, TweenInfo.new(BEAT.glow / speed(), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 0,
		}):Play()
		task.wait(BEAT.glow / speed())
		if not alive() then
			return
		end
		onReveal()
		TweenService:Create(glow, TweenInfo.new(BEAT.reveal / speed()), { BackgroundTransparency = 1 }):Play()
		task.wait(BEAT.reveal / speed())
		if alive() then
			done()
		end
	end)
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local p = params or {}
	local view = Session.view
	local frame = Screen.scene("JobChangeTransform")
	local adv = view and view.adventurers[p.uid]
	local job = master.jobs[p.toJobId]
	if adv == nil or job == nil then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local colors = JobChangeCommon.LINE_COLORS[job.line] or JobChangeCommon.LINE_COLORS.warrior
	local speedValue = if Motion.reduced() then 2 else 1
	local alive = true
	local use3D = RebirthStage.available()
	local tap: TextButton = new("TextButton", {
		Name = "SpeedUp",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = frame,
	})
	tap.Activated:Connect(function()
		speedValue = 4
	end)
	local function speed(): number
		return speedValue
	end
	local function isAlive(): boolean
		return alive
	end
	-- 光が弾ける瞬間：新しい職の名前のハンコ
	local function onReveal()
		if alive then
			Sfx.play("job_change") -- 転職のジングル（D-453）
			Motion.stamp(frame, Loc.jobName(job), colors.tint, STAMP_SIZE)
		end
	end
	local function finish()
		api.replace("JobChangeResult", p)
	end
	local showBelow: (() -> ())? = nil
	if use3D then
		-- 3D の舞台を透かして見せる（転生の演出と同じ）
		frame.BackgroundTransparency = 1
		local g = frame:FindFirstChildOfClass("UIGradient")
		if g then
			g:Destroy()
		end
		showBelow = Screen.hideBelow(frame)
		task.spawn(RebirthStage.play, {
			holder = frame,
			from = adv.appearanceId,
			to = adv.appearanceId, -- 顔は替わらない（光だけ）
			speed = speed,
			alive = isAlive,
			tint = colors.tint,
			tintHi = colors.hi,
			short = true,
			onReveal = onReveal,
		}, finish)
	else
		play2D(frame, adv.appearanceId, colors.tint, speed, isAlive, onReveal, finish)
	end
	return {
		frame = frame,
		scrim = 1,
		noGold = true,
		locked = true,
		destroy = function()
			alive = false
			if showBelow then
				showBelow()
			end
			if use3D then
				RebirthStage.release()
			end
		end,
	}
end

Nav.register("JobChangeTransform", build)

return {}
