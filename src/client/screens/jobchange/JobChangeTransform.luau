--!strict
-- ジョブチェンジの演出（D-453 → D-454「紋章の門」）。転生の舞台の台座とカードを借り、前の職の紋が砕けて空の門になり、
--   職の武器が降りて新しい紋になる流れ（jobchange/CrestGate）を再生する。
--   - 色は職の系統の色（JobChangeCommon.LINE_COLORS）。紋が砕ける瞬間にジングル、新しい紋ができた瞬間に職名のハンコ。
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
local CrestGate = require("../../jobchange/CrestGate")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Components = require("../../ui/Components")
local master = require("../../Master")

local new = Create.new

-- 2D の仮の動きの拍の秒（見た目の長さ。ゲームの数値ではない）
local BEAT = { hold = 0.5, glow = 0.8, reveal = 0.9 }
local STAMP_SIZE = 280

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
	local fromJob = master.jobs[p.fromJobId]
	local fromLine = if fromJob then fromJob.line else job.line
	local fromColors = JobChangeCommon.LINE_COLORS[fromLine] or colors
	local speedValue = if Motion.reduced() then 2 else 1
	local alive = true
	local use3D = CrestGate.available()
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
	-- 紋が砕ける瞬間：転職のジングル（D-453）
	local function onJingle()
		if alive then
			Sfx.play("job_change")
		end
	end
	-- 新しい紋ができた瞬間：新しい職の名前のハンコ
	local stamp: Frame? = nil
	local function onReveal()
		if alive then
			-- 明るい色で押す（系統の色の光の中で溶け込まないように）
			local st = Motion.stamp(frame, Loc.jobName(job), colors.hi, STAMP_SIZE)
			if use3D then
				st.Position = UDim2.fromScale(0.5, 0.74) -- 台座の暗い所（明るい紋に重ねると読めないため）
			end
			stamp = st
		end
	end
	-- 引きに戻る直前：ハンコを消す（空の門の画に残らないように）
	local function onOutro()
		local st = stamp
		stamp = nil
		if st then
			st:Destroy()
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
		task.spawn(CrestGate.play, {
			holder = frame,
			appearanceId = adv.appearanceId,
			fromLine = fromLine,
			toLine = job.line,
			from = fromColors,
			to = colors,
			upper = job.isUpper == true,
			speed = speed,
			alive = isAlive,
			onJingle = onJingle,
			onReveal = onReveal,
			onOutro = onOutro,
		}, finish)
	else
		play2D(frame, adv.appearanceId, colors.tint, speed, isAlive, function()
			onJingle()
			onReveal()
		end, finish)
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
				CrestGate.release()
			end
		end,
	}
end

Nav.register("JobChangeTransform", build)

return {}
