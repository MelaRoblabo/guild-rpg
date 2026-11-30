--!strict
-- 転生の演出（D-322 ③）。前の顔が光に包まれ、新しい顔に変わる。終わったら顔とギフト（RebirthFace）へ。
--   - 顔の引き直しのあとも、ここを通って新しい顔を見せる（params.from＝引き直す前の顔）。
--   - 顔を残したとき・ユニークは顔は変わらず、光だけ。
--   - 3D の地図があれば、宝箱と同じ台座の舞台で見せる（RebirthStage）。なければ 2D の仮の動き（光って替わる）。
--   - 触ると速まる。右上の × は出さず、B・Esc でも閉じない（転生は完了まで抜けられない：D-323）。

local TweenService = game:GetService("TweenService")

local Create = require("../../ui/Create")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local RebirthCommon = require("./RebirthCommon")
local RebirthStage = require("../../rebirth/RebirthStage")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")

local C = Tokens.color
local new = Create.new

-- 2D の仮の動きの拍の秒（見た目の長さ。ゲームの数値ではない）
local BEAT = { hold = 0.6, glow = 0.9, swap = 0.35, reveal = 0.8 }

-- 2D の仮の動き：肖像が光に包まれ、顔が替わる
local function play2D(
	frame: Frame,
	adv: any,
	from: string,
	to: string,
	speed: () -> number,
	alive: () -> boolean,
	done: () -> ()
)
	local portrait =
		RebirthCommon.portrait(frame, { kind = if adv.uniqueId then "unique" else "general", appearanceId = from })
	portrait.AnchorPoint = Vector2.new(0.5, 0)
	portrait.Position = UDim2.new(0.5, 0, portrait.Position.Y.Scale, portrait.Position.Y.Offset)
	local glow: Frame = new("Frame", {
		Name = "Glow",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.rewardGlow,
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = portrait,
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
		local bust = portrait:FindFirstChild("Bust", true)
		local holder = if bust and bust.Parent and bust.Parent:IsA("GuiObject") then bust.Parent else nil
		if holder then
			Portrait.fill(holder, to)
		end
		task.wait(BEAT.swap / speed())
		TweenService:Create(glow, TweenInfo.new(BEAT.reveal / speed()), { BackgroundTransparency = 1 }):Play()
		task.wait(BEAT.reveal / speed())
		if alive() then
			done()
		end
	end)
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local r = view and view.rebirthSession
	local frame = Screen.scene("RebirthTransform")
	if not r or not r.appearance then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local adv = view.adventurers[r.adventurerUid]
	local from = (params and (params :: any).from) or r.appearance.originalId
	local to = r.appearance.currentId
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
	local function finish()
		api.replace("RebirthFace")
	end
	local hidden: { GuiObject } = {}
	if use3D then
		-- 3D の舞台を透かして見せる（宝箱の明かす画面と同じ：D-321）
		frame.BackgroundTransparency = 1
		local g = frame:FindFirstChildOfClass("UIGradient")
		if g then
			g:Destroy()
		end
		-- 下に重なった画面（冒険者の詳細など）とメインの帯を隠す。閉じるときに戻す
		task.defer(function()
			local holder = frame.Parent
			local canvas = holder and holder.Parent
			if not (holder and canvas and alive) then
				return
			end
			for _, c in canvas:GetChildren() do
				if c ~= holder and c:IsA("GuiObject") and c.Visible then
					c.Visible = false
					table.insert(hidden, c)
				end
			end
		end)
		task.spawn(RebirthStage.play, {
			holder = frame,
			from = from,
			to = to,
			speed = speed,
			alive = isAlive,
		}, finish)
	else
		play2D(frame, adv, from, to, speed, isAlive, finish)
	end
	return {
		frame = frame,
		scrim = 1,
		locked = true,
		destroy = function()
			alive = false
			for _, c in hidden do
				if c.Parent then
					c.Visible = true
				end
			end
			if use3D then
				RebirthStage.release()
			end
		end,
	}
end

Nav.register("RebirthTransform", build)

return {}
