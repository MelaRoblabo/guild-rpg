--!strict
-- 帰還のレベルアップの演出（D-337）。レベルは、パーティがギルドに帰ってきたとき（core の帰還の処理）に上がる。
--   その瞬間に、画面の上の真ん中（Roblox の帯のすぐ下）へ「Level Up!」の札を落とし、上がった人の顔を1人ずつ
--   はじけさせて Lv を数え上げる（D-269 の CountUp）。約3秒で上へ消える。押す必要はない（画面の操作を止めない）。
--   同じパーティの何人かが同時に上がったら1枚にまとめる。ログインで留守の間に上がった分は、帰還のトーストの
--   「Lv▲ N」（D-246 ④）で見せるので、ここでは出さない。
--   チュートリアルで受付嬢が話している間は待ち、話し終えてから出す（割り込みの窓口 "levelUp"：D-378）。

local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Interrupts = require("../tutorial/Interrupts")
local Motion = require("../ui/Motion")
local Portrait = require("../ui/Portrait")
local Root = require("../ui/Root")
local Session = require("../Session")
local Sfx = require("../audio/Sfx")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children

local LevelUpCelebration = {}

-- 画面の動きの秒（ゲームの数値ではない）
local TIME = { gather = 0.3, drop = 0.45, each = 0.25, stay = 2.6, leave = 0.35, afterTalk = 0.4 }
local FACE = 72
local MAX_FACES = 4

type Up = { uid: string, from: number, level: number }

local queue: { { Up } } = {}
local playing = false

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function burst(parent: GuiObject, key: string, color: Color3, from: number, to: number, dur: number)
	local img = Art.fx(key)
	if img == nil then
		return
	end
	local g: ImageLabel = new("ImageLabel", {
		Image = img,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(from, from),
		Rotation = math.random(0, 359),
		ZIndex = 806,
		Parent = parent,
	})
	tween(g, dur, { Size = UDim2.fromOffset(to, to), ImageTransparency = 1 }).Completed:Once(function()
		g:Destroy()
	end)
end

local function show(ups: { Up }, done: () -> ())
	local view = Session.view
	local band = Root.bandBottom()
	local n = math.min(#ups, MAX_FACES)
	local width = math.max(300, n * (FACE + 40) + 48)
	-- 入れ物（動かす）の中に、後ろの光 → 札 の順に重ねる（子は親より手前に描かれるので、光を札の子にしない）
	local card: Frame = new("Frame", {
		Name = "LevelUp",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, band - 160),
		Size = UDim2.fromOffset(width, 176),
		BackgroundTransparency = 1,
		ZIndex = 800,
		Active = false,
		Parent = Root.canvas,
	})
	local face0: Frame = new("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch10,
		ZIndex = 801,
		[CHILDREN] = {
			Components.corner(14),
			Components.stroke(C.bronze, 3),
		},
		Parent = card,
	})
	-- 札の後ろの光
	local glow = Art.fx("rays")
	if glow then
		local r: ImageLabel = new("ImageLabel", {
			Image = glow,
			ImageColor3 = C.rewardGlow,
			ImageTransparency = 0.7,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(width + 160, width + 160),
			ZIndex = 800,
			Parent = card,
		})
		tween(r, TIME.stay + TIME.drop, { Rotation = 40 }, Enum.EasingStyle.Linear)
	end
	local title = Components.text({
		text = Words.levelUp,
		size = T.title,
		color = C.numHi,
		font = Tokens.font.display,
		stroke = true,
	})
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 8)
	title.ZIndex = 805
	title.Parent = face0
	local row: Frame = new("Frame", {
		Name = "Faces",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(0, FACE + 52),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 802,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 40),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = face0,
	})
	local slots = {}
	for i = 1, n do
		local u = ups[i]
		local adv = view and view.adventurers[u.uid]
		local cell: Frame = new("Frame", {
			LayoutOrder = i,
			Size = UDim2.fromOffset(FACE, FACE + 52),
			BackgroundTransparency = 1,
			ZIndex = 801,
			Parent = row,
		})
		local face: Frame = new("Frame", {
			Name = "Face",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(FACE, FACE),
			BackgroundColor3 = C.ch50,
			ZIndex = 802,
			[CHILDREN] = { Components.corner(FACE / 2), Components.stroke(C.ctaGoldLow, 3) },
			Parent = cell,
		})
		if adv then
			Portrait.fill(face, adv.appearanceId)
		end
		local scale = new("UIScale", { Scale = 0, Parent = face })
		local lv = Components.text({
			text = "Lv " .. u.from,
			size = T.label,
			color = C.inkLight,
			font = Tokens.font.number,
			stroke = true,
		})
		lv.AnchorPoint = Vector2.new(0.5, 0)
		lv.Position = UDim2.new(0.5, 0, 0, FACE + 6)
		lv.ZIndex = 803
		lv.Parent = cell
		table.insert(slots, { face = face, scale = scale, lv = lv, up = u })
	end
	if #ups > n then
		local more = Components.text({
			text = "+" .. (#ups - n),
			size = T.label,
			color = C.inkLight,
			font = Tokens.font.number,
		})
		more.LayoutOrder = n + 1
		more.ZIndex = 803
		more.Parent = row
	end
	-- 落ちてくる → 1人ずつはじける（顔が膨らみ、光が散り、Lv を数え上げて ▲）
	tween(card, TIME.drop, { Position = UDim2.new(0.5, 0, 0, band + 12) }, Enum.EasingStyle.Back)
	Sfx.play("party_levelup") -- 「Level Up!」の札が落ちてくる（何人上がっても1回）
	for i, s in slots do
		task.delay(TIME.drop + (i - 1) * TIME.each, function()
			if card.Parent == nil then
				return
			end
			tween(s.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			burst(s.face, "sparkle", C.rewardGlow, 40, 180, 0.6)
			burst(s.face, "ring", C.ctaGoldLow, 60, 150, 0.4)
			Motion.countUp(s.lv, s.up.from, s.up.level, { prefix = "Lv ", float = false })
			task.delay(Motion.T.count, function()
				if s.lv.Parent then
					s.lv.Text = "Lv▲ " .. s.up.level
					s.lv.TextColor3 = C.okGreen
				end
			end)
		end)
	end
	task.delay(TIME.drop + n * TIME.each + TIME.stay, function()
		if card.Parent == nil then
			done()
			return
		end
		tween(card, TIME.leave, { Position = UDim2.new(0.5, 0, 0, band - 180) }).Completed:Once(function()
			card:Destroy()
			done()
		end)
	end)
end

local function playNext()
	if playing then
		return
	end
	local ups = table.remove(queue, 1)
	if ups == nil then
		return
	end
	playing = true
	task.spawn(function()
		-- 受付嬢が話している間は待つ（話し終えたら少し間を置く）
		if not Interrupts.allowed("levelUp") then
			repeat
				task.wait(0.2)
			until Interrupts.allowed("levelUp")
			task.wait(TIME.afterTalk)
		end
		show(ups, function()
			playing = false
			playNext()
		end)
	end)
end

-- 帰還（オンライン）の LevelUp の出来事を受け取って、少しだけ待ってからまとめて出す
function LevelUpCelebration.mount()
	local pending: { Up } = {}
	Session.events:connect(function(reason: string, events: { any })
		if reason == "load" then
			return -- 留守の間に上がった分は帰還のトーストの Lv▲ で見せる
		end
		local got = false
		for _, e in events do
			if e.type == "LevelUp" and e.uid and e.level then
				table.insert(pending, { uid = e.uid, from = e.from or (e.level - 1), level = e.level })
				got = true
			end
		end
		if got then
			task.delay(TIME.gather, function()
				if #pending > 0 then
					table.insert(queue, pending)
					pending = {}
					playNext()
				end
			end)
		end
	end)
end

-- 確かめ用：出来事なしで演出を出す（Studio の確認だけで使う）
function LevelUpCelebration.preview(ups: { Up })
	table.insert(queue, ups)
	playNext()
end

return LevelUpCelebration
