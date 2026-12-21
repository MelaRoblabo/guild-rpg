--!strict
-- プレイ時間の画面（D-154・D-356）。ホームのプレイ時間の札から開く。プレイ時間の報酬はこの画面の Claim でだけ受け取る。
--   - 左上：題の帯「Playtime」（開いたときに光が走る）と「Up to 2h a day」。右上は ×。
--   - 道：「0分」の点と8つの段を等間隔に並べ、段には報酬の画像（宝箱 → アイテム → ゴールド）。
--     受け取った段はチェック、届いてまだの段は光って脈打つ、まだの段は暗い。今の時間「34:12」を秒まで道の上に出す。
--   - 左下の羊皮紙：受け取れる中身の合計（画像を大きく。後ろで光の筋が回る）。なければ次の段の中身を暗く。
--   - 右下：次の段のカード（画像と残りの時間）と金の Claim。受け取れないときは押せない色（押すと理由：D-264 ②）。
--   動き（D-269 の部品）：題 → 道 → チェック → 塗り → 羊皮紙（数のカウントアップ）→ Claim（触ると飛ばす）。
--   Claim で獲得の演出（ui/RewardBurst）：真ん中に1つずつ大きく並べ、触ると閉じて行き先（所持金・Chests）へ飛ぶ。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Calendar = require("@game/ReplicatedStorage/Core/Calendar")
local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local HubState = require("../../hub/HubState")
local LoginFlow = require("../../login/LoginFlow")
local PlaytimeFlow = require("../../hub/PlaytimeFlow")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Motion = require("../../ui/Motion")
local RewardBurst = require("../../ui/RewardBurst")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local Screen = require("../Screen")
local ChestCommon = require("../chest/ChestCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.playtime

local SIDE_W = 320 -- 右の列（次の段のカード・Claim）。ログインボーナスの画面と同じ
local GAP = 24
local EDGE = 40
local TRACK_H = 196
local NODE_Y = 100 -- 道の高さ（枠の上から。上に今の時間の札が入る）
local PATH_PAD = 70 -- 道の左右の余白（端の段の丸が枠に収まる）
local NODE = 80 -- 段の丸
local NODE_BIG = 96 -- 最後の段の丸

-- 画面の動きの秒（ゲームの数値ではない）
local TIME = {
	title = 0.4,
	stampEach = 0.09,
	fill = 0.6,
	card = 0.45,
}

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function label(text: string, size: number, color: Color3, font: Font?, stroke: boolean?): TextLabel
	return Components.text({ text = text, size = size, color = color, font = font, stroke = stroke })
end

local function image(img: string?, size: number): ImageLabel
	return new("ImageLabel", {
		Name = "Pic",
		Image = img or "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		ScaleType = Enum.ScaleType.Fit,
	})
end

local function glow(size: number, transparency: number): ImageLabel
	return new("ImageLabel", {
		Name = "Glow",
		Image = Art.fx("orb") or "",
		ImageColor3 = C.rewardGlow,
		ImageTransparency = transparency,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
	})
end

-- 面。外の枠は質感の部品の窓（D-395。material＝wood・parchment）、中身は CanvasGroup（回る光を角丸の中で切り抜くため）。
-- 中の地は透明にして、部品の面（木・羊皮紙）を見せる
local function card(name: string, material: string): (CanvasGroup, CanvasGroup)
	local outer: CanvasGroup = new("CanvasGroup", {
		Name = name,
		BackgroundColor3 = C.ch16,
		GroupTransparency = 1,
		[CHILDREN] = { Components.corner(14) },
	})
	Components.backdrop(outer, "frame", {
		material = material,
		grain = if material == "parchment" then 0.85 else 0.45,
	})
	local inner: CanvasGroup = new("CanvasGroup", {
		Name = "Inner",
		Position = UDim2.fromOffset(16, 16), -- 窓の縁（14）と角の鋲にかからないよう 10 → 16
		Size = UDim2.new(1, -32, 1, -32),
		BackgroundTransparency = 1,
		[CHILDREN] = { Components.corner(6) },
		Parent = outer,
	})
	return outer, inner
end

local function hlist(gap: number, align: Enum.HorizontalAlignment?): Frame
	return new("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
end

-- 札（アイコンと語）。下地は質感の部品の丸札（D-395）。material＝tag（押せない札）・tab・on（受け取れる＝金）。
-- 並べる枠には下地を敷けないので、縦の中央寄せは UIListLayout でなく文字の高さで行う
local function pill(parts: { string }, material: string, ink: Color3, height: number?): Frame
	local h = height or 40
	local t = label("", T.label, ink, Tokens.font.bodyStrong)
	Components.setParts(t, parts)
	t.AutomaticSize = Enum.AutomaticSize.X
	t.Size = UDim2.fromOffset(0, h)
	t.ZIndex = 2
	local f: Frame = new("Frame", {
		Name = "Pill",
		BackgroundColor3 = C.ch16,
		Size = UDim2.fromOffset(0, h),
		AutomaticSize = Enum.AutomaticSize.X,
		[CHILDREN] = {
			Components.corner(h / 2),
			Components.padding(0, 16, 0, 14),
			t,
		},
	})
	Components.backdrop(f, "pill", { material = material })
	return f
end

-- chestRank：宝箱の絵のレアリティ（その段で一番出やすいレアリティ：D-356）
local function pictureOfKey(key: string, chestRank: number?): string?
	if key == "gold" then
		return Art.reward("gold")
	elseif key == "chest" then
		return Art.chest(chestRank or 1, false)
	end
	return Art.item(key)
end

local function countText(l: LoginFlow.RewardLine): string
	return if l.kind == "gold" then HubState.formatNumber(l.n) else "×" .. HubState.formatNumber(l.n)
end

local function build(params: any?, _api: Nav.Api): Nav.Built
	local view = Session.view
	local q = if view then Game.query.playtime(view, master) else nil
	local steps = if q then q.steps else master.playtimeRewards -- 宝箱は届く箱の数（D-479）
	local n = #steps
	local claimed = if q then q.claimedSteps else 0
	local reached = if q then q.reachedSteps else 0
	local base = if view then Chest.baseDungeon(view, master) else nil
	local function goldOf(mult: number): number
		return if base then Formulas.rewardGold(base, mult, master.K) else 0
	end
	local ready = reached > claimed
	local lines = if ready
		then PlaytimeFlow.sum(steps, claimed + 1, reached, goldOf)
		else PlaytimeFlow.sum(steps, reached + 1, reached + 1, goldOf)
	local nextStep = steps[reached + 1]
	-- 羊皮紙の宝箱の絵：合わせた段の中で一番レアな段の絵（D-356）
	local cardRank = if ready
		then PlaytimeFlow.chestRank(steps, claimed + 1, reached)
		else PlaytimeFlow.chestRank(steps, reached + 1, reached + 1)
	local function pictureOfLine(l: LoginFlow.RewardLine): string?
		return pictureOfKey(LoginFlow.pictureKey(l), cardRank)
	end
	-- プレイ時間はオンラインの間だけ進む。届いた秒から手元で数える
	local seenSeconds = if q then q.seconds else 0
	local seenAt = os.clock()
	local capSeconds = if q then q.capSeconds else master.K.playtimeDailyCapSeconds
	local function nowSeconds(): number
		return math.min(seenSeconds + (os.clock() - seenAt), capSeconds)
	end

	local top = Root.bandBottom() + 10
	local frame: Frame = new("Frame", {
		Name = "Playtime",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 1,
		Active = true,
	})

	-------------------------------------------------------------------------
	-- 題の帯
	local title: CanvasGroup = new("CanvasGroup", {
		Name = "Title",
		Position = UDim2.fromOffset(EDGE, top),
		Size = UDim2.new(1, -2 * EDGE - 80, 0, 84),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = frame,
	})
	local titleScale = new("UIScale", { Scale = 1.25, Parent = title })
	local ribbon: Frame = new("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(380, 76),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		[CHILDREN] = {
			Components.corner(6),
			Components.gradient(C.ch28, C.ch13),
			Components.stroke(C.bronze, 3),
		},
		Parent = title,
	})
	Components.backdrop(ribbon, "plate", { material = "tab" }) -- 題の札（D-395）
	local titleRow = hlist(14, Enum.HorizontalAlignment.Center)
	titleRow.AnchorPoint = Vector2.new(0.5, 0.5)
	titleRow.Position = UDim2.fromScale(0.5, 0.5)
	titleRow.ZIndex = 2
	titleRow.Parent = ribbon
	local clockIcon = label("@time", T.title, C.bronzeHi, Tokens.font.number)
	clockIcon.LayoutOrder = 1
	clockIcon.Parent = titleRow
	local titleText = label(W.title, T.display, C.inkLight, Tokens.font.display, true)
	titleText.LayoutOrder = 2
	titleText.Parent = titleRow
	local shine: Frame = new("Frame", {
		Name = "Shine",
		BackgroundColor3 = C.inkWhite,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 15,
				Offset = Vector2.new(-1.2, 0),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.4, 1),
					NumberSequenceKeypoint.new(0.5, 0.55),
					NumberSequenceKeypoint.new(0.6, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		},
		Parent = ribbon,
	})
	local maxChip =
		pill({ "@time", Loc.fmt(W.dailyMax, PlaytimeFlow.stepLabel(capSeconds // 60)) }, "tag", C.inkLight, 44)
	maxChip.AnchorPoint = Vector2.new(0, 0.5)
	maxChip.Position = UDim2.new(0, 380 + GAP, 0.5, 0)
	maxChip.Parent = title

	-------------------------------------------------------------------------
	-- 道
	local track: CanvasGroup = new("CanvasGroup", {
		Name = "Track",
		Position = UDim2.fromOffset(EDGE, top + 96),
		Size = UDim2.new(1, -2 * EDGE, 0, TRACK_H),
		BackgroundColor3 = C.ch13,
		GroupTransparency = 1,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.ch16, 2) },
		Parent = frame,
	})
	Components.backdrop(track, "frame", { material = "wood", grain = 0.45 }) -- 道の台（D-395）
	local path: Frame = new("Frame", {
		Name = "Path",
		Position = UDim2.fromOffset(PATH_PAD, NODE_Y - 5),
		Size = UDim2.new(1, -2 * PATH_PAD, 0, 10),
		BackgroundColor3 = C.barTrack,
		[CHILDREN] = { Components.corner(5) },
		Parent = track,
	})
	local fill: Frame = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		[CHILDREN] = { Components.corner(5), Components.gradient(C.barFill, C.barFillLow) },
		Parent = path,
	})
	local function xOf(f: number): UDim2
		return UDim2.new(f, PATH_PAD - 2 * PATH_PAD * f, 0, NODE_Y)
	end
	-- 「0分」の点
	new("Frame", {
		Name = "Start",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = xOf(0),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = C.bronzeHi,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(11) },
		Parent = track,
	})
	local nodes: { [number]: Frame } = {}
	local checks: { [number]: TextLabel } = {}
	local pics: { [number]: ImageLabel } = {}
	for i, step in steps do
		local f = PlaytimeFlow.point(i, n)
		local state = if i <= claimed then "claimed" elseif i <= reached then "ready" else "future"
		local big = i == n
		local size = if big then NODE_BIG else NODE
		local node: Frame = new("Frame", {
			Name = "Step" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = xOf(f),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = if state == "ready" then C.ch28 else C.ch16,
			ZIndex = 2,
			[CHILDREN] = {
				Components.corner(size / 2),
				Components.stroke(
					if state == "ready" then C.selAmber elseif big then C.ctaGoldLow else C.bronze,
					if state == "ready" or big then 4 else 3
				),
			},
			Parent = track,
		})
		-- 段のマスはカードの部品（D-395）。受け取れる段は金（on）、ほかはカードの木
		Components.backdrop(node, "card", {
			material = if state == "ready" then "on" else "card",
			grain = if state == "ready" then nil else 0.55,
		})
		nodes[i] = node
		if state == "ready" then
			local g = glow(size + 60, 0.35)
			g.ZIndex = 1
			g.Parent = node
		end
		local pic =
			image(pictureOfKey(PlaytimeFlow.pictureKey(step.rewards), PlaytimeFlow.chestRank(steps, i, i)), size - 14)
		pic.ZIndex = 3
		pic.ImageTransparency = if state == "claimed" then 0.62 elseif state == "future" then 0.35 else 0
		pic.Parent = node
		pics[i] = pic
		local ck = label(Components.icon.check, T.display, C.bronzeHi, Tokens.font.number, true)
		ck.AnchorPoint = Vector2.new(0.5, 0.5)
		ck.Position = UDim2.fromScale(0.5, 0.5)
		ck.Rotation = -14
		ck.ZIndex = 6
		ck.TextTransparency = 1
		ck.Visible = false -- 文字のふち（UIStroke）は透明度に付いてこないので、出すまで隠す
		new("UIScale", { Name = "S", Scale = 2, Parent = ck })
		ck.Parent = node
		checks[i] = ck
		local lbl = label(
			PlaytimeFlow.stepLabel(step.minutes),
			T.caption,
			if state == "ready" then C.numHi elseif state == "claimed" then C.ch50 else C.inkLight,
			if state == "ready" then Tokens.font.number else Tokens.font.body
		)
		lbl.Name = "Label"
		lbl.AnchorPoint = Vector2.new(0.5, 0)
		lbl.Position = UDim2.new(0.5, 0, 1, 6)
		lbl.ZIndex = 3
		lbl.Parent = node
	end
	-- 今の時間（秒まで）。塗りの先に札と細い線
	local marker: Frame = new("Frame", {
		Name = "Now",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = xOf(0),
		Size = UDim2.fromOffset(4, 50),
		BackgroundColor3 = C.rewardGlow,
		BorderSizePixel = 0,
		ZIndex = 4,
		Visible = nextStep ~= nil,
		Parent = track,
	})
	local nowPill: Frame = new("Frame", {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -2),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		ZIndex = 5,
		[CHILDREN] = {
			Components.corner(17),
			Components.stroke(C.rewardGlow, 2),
			Components.padding(0, 12, 0, 10),
		},
		Parent = marker,
	})
	local nowText = label("0:00", T.label, C.numHi, Tokens.font.number)
	nowText.AutomaticSize = Enum.AutomaticSize.X
	nowText.Size = UDim2.fromOffset(0, 34)
	nowText.ZIndex = 6
	nowText.Parent = nowPill
	Components.backdrop(nowPill, "pill", { material = "tag" }) -- 今の時間の札（D-395）
	local function markerFor(secs: number): UDim2
		local p = xOf(PlaytimeFlow.fill(secs, steps))
		return UDim2.new(p.X.Scale, p.X.Offset, 0, NODE_Y) -- 線は道まで下ろし、札は丸の上に出す
	end

	-------------------------------------------------------------------------
	-- 左下：受け取れる中身（羊皮紙）
	local cardsTop = top + 96 + TRACK_H + 16
	local mainOuter, mainInner = card("Rewards", if ready then "parchment" else "wood")
	mainOuter.Position = UDim2.fromOffset(EDGE, cardsTop + 40)
	mainOuter.Size = UDim2.new(1, -(2 * EDGE + SIDE_W + GAP), 1, -cardsTop - 24)
	mainOuter.Parent = frame
	local rays: ImageLabel? = nil
	if ready then
		rays = new("ImageLabel", {
			Name = "Rays",
			Image = Art.fx("rays") or "",
			ImageColor3 = C.rewardGlow,
			ImageTransparency = 0.6,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromOffset(1000, 1000),
			Parent = mainInner,
		})
	end
	local tag = pill({
		if ready
			then W.ready
			elseif nextStep then Loc.fmt(W.next, PlaytimeFlow.stepLabel(nextStep.minutes))
			else W.allDone,
	}, if ready then "on" else "tab", if ready then C.inkDark else C.inkLight, 40)
	tag.Position = UDim2.fromOffset(14, 12)
	tag.ZIndex = 5
	tag.Parent = mainInner
	local cells = hlist(28, Enum.HorizontalAlignment.Center)
	cells.Name = "Cells"
	cells.AnchorPoint = Vector2.new(0.5, 0.5)
	cells.Position = UDim2.new(0.5, 0, 0.5, 18)
	cells.ZIndex = 2
	cells.Parent = mainInner
	local cellPics: { ImageLabel } = {}
	local counts: { { label: TextLabel, line: LoginFlow.RewardLine } } = {}
	local picSize = if #lines >= 4 then 104 else 128
	for k, l in lines do
		local cell: Frame = new("Frame", {
			Name = "Cell" .. k,
			LayoutOrder = k,
			Size = UDim2.fromOffset(picSize + 36, picSize + 64),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = cells,
		})
		if ready then
			local g = glow(picSize + 70, 0.3)
			g.Position = UDim2.new(0.5, 0, 0, picSize / 2)
			g.ZIndex = 2
			g.Parent = cell
			tween(g, 1.1, { ImageTransparency = 0.55 }, Enum.EasingStyle.Sine)
		end
		local pic = image(pictureOfLine(l), picSize)
		pic.Position = UDim2.new(0.5, 0, 0, picSize / 2)
		pic.ZIndex = 3
		pic.ImageTransparency = if ready then 0 else 0.4
		pic.Parent = cell
		table.insert(cellPics, pic)
		-- 数の下地はくぼんだ溝（D-395）。外の枠に下地、中の列に数を並べる（並べる枠には下地を敷けないため）
		local wellOuter: Frame = new("Frame", {
			Name = "Well",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(0, 50),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch13,
			ZIndex = 4,
			[CHILDREN] = { Components.corner(12) },
			Parent = cell,
		})
		local well: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromOffset(0, 50),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 2,
			[CHILDREN] = {
				Components.padding(0, 14, 0, 14),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = wellOuter,
		})
		Components.backdrop(wellOuter, "well", { material = "well" })
		if l.kind == "gold" then
			local coin = label(Components.icon.coin, T.label, C.coinGold, Tokens.font.number)
			coin.LayoutOrder = 1
			coin.ZIndex = 5
			coin.Parent = well
		end
		local num = label(countText(l), T.title, if ready then C.numHi else C.inkLight, Tokens.font.display)
		num.LayoutOrder = 2
		num.ZIndex = 5
		num.Parent = well
		table.insert(counts, { label = num, line = l })
	end
	if #lines == 0 then
		local done = label(Components.icon.check, T.display, C.bronzeHi, Tokens.font.number)
		done.AnchorPoint = Vector2.new(0.5, 0.5)
		done.Position = UDim2.fromScale(0.5, 0.5)
		done.Parent = mainInner
	end
	-- 日の区切りで消える（D-356）
	if ready then
		local note = label(W.lost, T.caption, C.inkMuted)
		note.AnchorPoint = Vector2.new(1, 0)
		note.Position = UDim2.new(1, -16, 0, 20)
		note.ZIndex = 5
		note.Parent = mainInner
	end

	-------------------------------------------------------------------------
	-- 右：次の段のカード（暗い木）
	local nextOuter, nextInner = card("Next", "wood")
	nextOuter.AnchorPoint = Vector2.new(1, 0)
	nextOuter.Position = UDim2.new(1, -EDGE, 0, cardsTop)
	nextOuter.Size = UDim2.new(0, SIDE_W, 1, -cardsTop - 24 - Tokens.size.btnPrimaryH - 24)
	nextOuter.Parent = frame
	local timerLabel: TextLabel? = nil
	local resetAt = Calendar.nextDayStart(Session.now())
	local nt = pill(
		{ if nextStep then Loc.fmt(W.next, PlaytimeFlow.stepLabel(nextStep.minutes)) else W.allDone },
		"tab",
		C.inkLight,
		40
	)
	nt.Position = UDim2.fromOffset(12, 10)
	nt.ZIndex = 5
	nt.Parent = nextInner
	if nextStep then
		local pic = image(
			pictureOfKey(
				PlaytimeFlow.pictureKey(nextStep.rewards),
				PlaytimeFlow.chestRank(steps, reached + 1, reached + 1)
			),
			72
		)
		pic.Position = UDim2.new(0.5, 0, 0.5, 4)
		pic.Parent = nextInner
	end
	local timer = hlist(8, Enum.HorizontalAlignment.Center)
	timer.AnchorPoint = Vector2.new(0.5, 1)
	timer.Position = UDim2.new(0.5, 0, 1, -12)
	timer.Parent = nextInner
	label("@time", T.caption, C.inkLight, Tokens.font.number).Parent = timer
	local tw = label(if nextStep then W.nextIn else W.resets, T.caption, C.inkLight)
	tw.LayoutOrder = 2
	tw.Parent = timer
	local tl = label("0:00", T.label, C.numHi, Tokens.font.number)
	tl.LayoutOrder = 3
	tl.Parent = timer
	timerLabel = tl

	-------------------------------------------------------------------------
	-- Claim（金）と後ろの光
	local claimGlow: Frame = new("Frame", {
		Name = "ClaimGlow",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -EDGE + 4, 1, -20),
		Size = UDim2.fromOffset(SIDE_W + 8, Tokens.size.btnPrimaryH + 8),
		BackgroundTransparency = 1,
		Visible = ready,
		[CHILDREN] = { Components.corner(22), Components.stroke(C.rewardGlow, 6, 1) },
		Parent = frame,
	})
	local claiming = false
	local claimBtn: Frame
	local claimScale: UIScale

	Screen.closeTopRight(frame, function()
		if not claiming then
			Nav.close()
		end
	end)

	-------------------------------------------------------------------------
	-- ずっと続く小さな動き（光の筋が回る・今の時間・タイマー）
	local alive = true
	local elapsed = 0
	local introDone = false
	local conn = RunService.RenderStepped:Connect(function(dt)
		if not alive then
			return
		end
		elapsed += dt
		if rays then
			rays.Rotation = (elapsed * 10) % 360
		end
		local secs = nowSeconds()
		nowText.Text = PlaytimeFlow.clock(secs)
		if introDone then
			marker.Position = markerFor(secs)
			fill.Size = UDim2.fromScale(PlaytimeFlow.fill(secs, steps), 1)
		end
		if timerLabel then
			timerLabel.Text = if nextStep
				then PlaytimeFlow.clock(nextStep.minutes * 60 - secs)
				else LoginFlow.clock(resetAt - Session.now())
		end
	end)
	-- 開いている間に段に届いたら、開き直して受け取れるようにする
	local changedConn = Session.changed:connect(function(v: any)
		if not alive or claiming or v == nil then
			return
		end
		local q2 = Game.query.playtime(v, master)
		if q2.seconds ~= seenSeconds then
			seenSeconds = q2.seconds
			seenAt = os.clock()
		end
		if q2.reachedSteps ~= reached and Nav.topId() == "Playtime" then
			Nav.replace("Playtime", { quiet = true })
		end
	end)
	frame.Destroying:Connect(function()
		alive = false
		conn:Disconnect()
		changedConn.disconnect()
	end)

	-------------------------------------------------------------------------
	-- 開くときの動き（触ると飛ばす）
	local stopPulses: { () -> () } = {}
	local glowTween: Tween? = nil
	local function showCheck(i: number, animate: boolean)
		local ck = checks[i]
		local s = ck:FindFirstChild("S") :: UIScale
		ck.Visible = true
		if animate then
			tween(ck, 0.18, { TextTransparency = 0 })
			tween(s, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
		else
			ck.TextTransparency = 0
			s.Scale = 1
		end
	end
	local function readyClaim()
		claimBtn.Visible = true
		claimScale.Scale = 1
		if ready and glowTween == nil then
			local st = claimGlow:FindFirstChildOfClass("UIStroke") :: UIStroke
			glowTween = TweenService:Create(
				st,
				TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Transparency = 0.45 }
			);
			(glowTween :: Tween):Play()
		end
		if #stopPulses == 0 then
			for i = claimed + 1, reached do
				table.insert(stopPulses, Motion.pulse(nodes[i]))
			end
		end
	end
	local function finishIntro()
		if introDone then
			return
		end
		introDone = true
		frame.BackgroundTransparency = Tokens.transparency.scrim
		title.GroupTransparency = 0
		titleScale.Scale = 1
		track.GroupTransparency = 0
		for i = 1, claimed do
			showCheck(i, false)
		end
		mainOuter.Position = UDim2.fromOffset(EDGE, cardsTop)
		mainOuter.GroupTransparency = 0
		nextOuter.GroupTransparency = 0
		for _, c in counts do
			c.label.Text = countText(c.line)
		end
		readyClaim()
	end
	local function at(t: number, f: () -> ())
		task.delay(t, function()
			if not introDone and alive then
				f()
			end
		end)
	end
	local skipConn = UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if
			t == Enum.UserInputType.MouseButton1
			or t == Enum.UserInputType.Touch
			or t == Enum.UserInputType.Gamepad1
		then
			finishIntro()
		end
	end)
	frame.Destroying:Connect(function()
		skipConn:Disconnect()
	end)
	local quiet = params and (params :: any).quiet
	if quiet then
		task.defer(finishIntro)
	else
		tween(frame, 0.3, { BackgroundTransparency = Tokens.transparency.scrim })
		at(0.05, function()
			tween(title, TIME.title, { GroupTransparency = 0 })
			tween(titleScale, TIME.title, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		at(0.45, function()
			local g = shine:FindFirstChildOfClass("UIGradient")
			if g then
				tween(g, 1.0, { Offset = Vector2.new(1.2, 0) }, Enum.EasingStyle.Sine)
			end
		end)
		at(0.3, function()
			tween(track, 0.3, { GroupTransparency = 0 })
		end)
		local t0 = 0.5
		for i = 1, claimed do
			at(t0 + i * TIME.stampEach, function()
				showCheck(i, true)
			end)
		end
		local tFill = t0 + (claimed + 1) * TIME.stampEach
		at(tFill, function()
			local secs = nowSeconds()
			tween(fill, TIME.fill, { Size = UDim2.fromScale(PlaytimeFlow.fill(secs, steps), 1) })
			tween(marker, TIME.fill, { Position = markerFor(secs) })
		end)
		at(tFill + TIME.fill, function()
			for i = claimed + 1, reached do
				table.insert(stopPulses, Motion.pulse(nodes[i]))
			end
			tween(
				mainOuter,
				TIME.card,
				{ Position = UDim2.fromOffset(EDGE, cardsTop), GroupTransparency = 0 },
				Enum.EasingStyle.Back
			)
			if ready then
				for _, c in counts do
					Motion.countUp(c.label, 0, c.line.n, {
						float = false,
						format = function(x: number): string
							return countText({ kind = c.line.kind, id = c.line.id, n = x })
						end,
					})
				end
			end
		end)
		at(tFill + TIME.fill + 0.25, function()
			tween(nextOuter, 0.4, { GroupTransparency = 0 })
		end)
		at(tFill + TIME.fill + 0.55, function()
			claimBtn.Visible = true
			tween(claimScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		at(tFill + TIME.fill + 0.9, function()
			introDone = true
			readyClaim()
		end)
	end

	-------------------------------------------------------------------------
	-- Claim：その場で受け取る（D-356）。受け取った物は獲得の演出（ui/RewardBurst）で真ん中に大きく見せ、
	-- 触ると画面を閉じて、ゴールドは右上の所持金へ、宝箱は右下の Chests へ飛ぶ
	local hubPart = RewardBurst.hubTarget
	local function claim()
		if claiming or not ready then
			return
		end
		claiming = true
		finishIntro()
		for _, stop in stopPulses do
			stop()
		end
		if glowTween then
			glowTween:Cancel()
		end
		claimGlow.Visible = false
		-- メイン画面の所持金・宝箱の数は、物が着くまで前の数のまま（D-356）
		local hasGold, hasChest = false, false
		for _, l in lines do
			hasGold = hasGold or l.kind == "gold"
			hasChest = hasChest or l.kind == "chest"
		end
		if hasGold then
			HubState.hold("gold")
		end
		if hasChest then
			HubState.hold("chests")
		end
		task.spawn(function()
			Session.sendAndWait({ type = "ClaimPlaytime" })
		end)
		local items: { RewardBurst.Item } = {}
		for k, l in lines do
			table.insert(items, {
				image = pictureOfLine(l),
				n = l.n,
				prefix = if l.kind == "gold" then "+" else "×",
				coin = l.kind == "gold",
				glow = if l.kind == "chest" and cardRank >= 2 then ChestCommon.rarityColor(cardRank) else nil, -- コモンは報酬の光
				from = cellPics[k],
				to = if l.kind == "gold"
					then hubPart("Gold")
					elseif l.kind == "chest" then hubPart("ChestButton")
					else nil,
				onArrive = if l.kind == "gold"
					then function()
						HubState.release("gold")
					end
					elseif l.kind == "chest" then function()
						HubState.release("chests")
					end
					else nil,
			})
		end
		Sfx.play("reward_get") -- 包みを開ける音（D-393）
		RewardBurst.play({
			items = items,
			onCollect = function()
				if alive and Nav.topId() == "Playtime" then
					Nav.close()
				end
			end,
			onDone = function()
				-- 行き先が見つからず飛ばなかったときも、数は必ず戻す
				HubState.release("gold")
				HubState.release("chests")
			end,
		})
	end
	claimBtn = Components.button({
		kind = if ready then "gold" else "disabled",
		width = SIDE_W,
		icon = "✓",
		label = Words.claim,
		name = "Claim",
		glyph = "A",
		onClick = claim,
		reason = if ready
			then nil
			elseif nextStep then Loc.fmt(Words.reason.keepPlaying, PlaytimeFlow.stepLabel(nextStep.minutes))
			else W.allDone,
	})
	claimBtn.AnchorPoint = Vector2.new(1, 1)
	claimBtn.Position = UDim2.new(1, -EDGE, 1, -24)
	claimBtn.Visible = false
	claimScale = new("UIScale", { Scale = 0.6, Parent = claimBtn })
	claimBtn.Parent = frame
	return { frame = frame }
end

Nav.register("Playtime", build)

return {}
