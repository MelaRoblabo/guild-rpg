--!strict
-- ダンジョンの中の探索の面（S-11 の作り直し：D-336）。パーティの面（PartyPanel）が、フロアにいる間だけこの面に切り替える。
--   - 幅の広い羊皮紙の面（一覧の右から、右下の Chests の手前まで）。上にダンジョンの背景（レアダンジョン・レイドは専用の背景）と敵を大きく。
--   - 背景の上：左上に帰るまでの残り、上の真ん中にフロアの印、右上に確保した宝箱の数、右に敵の名前と HP の棒（数字なし：D-236 ①）、
--     左下にメンバーの顔・名前・HP の棒。
--   - 宝箱は上から宝箱の絵が落ちてきて弾み、右上の数へ飛ぶ（共通の絵。レアリティは見せない：D-087）。
--     罠・回復の泉は床に馴染む絵（Images.events）、道具はその絵。
--   - 背景の下にテキストのログ（新しい行が下、古い行は薄く）。
--   - 下の右に小さな Auto Repeat のスイッチだけ（使えない Edit Party は出さない）。
--   - 演出（D-336 ⑦）：攻撃した人の顔が踏み込む／敵は揺れて赤く光り衝撃の絵と「−数字」（D-249 ③）／会心は大きな黄色と画面の揺れ／
--     敵の攻撃は敵が踏み込み、狙われた人の顔が揺れて赤く光る／回復は緑の数字と光／敵を倒したら光って消える。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Portrait = require("../../ui/Portrait")
local Replay = require("../../party/Replay")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.explore

local ExploreView = {}

local PANEL_W = 712 -- 一覧の右（196）から、右下の Chests（x 920）の手前まで
local SCENE_H = 300
local LOG_LINES = 4
local CARD_W = 96
local MONSTER = 250

-- 演出の秒（画面の動きの値。ゲームの数値ではない）
local FX = {
	step = 0.16, -- 1ターンの中の行動の間
	monsterAt = 0.5, -- 敵の攻撃の始まり（1ターン 1 秒の中）
	shake = 0.25,
	fall = 0.55,
}

export type Info = { names: { string }, slots: { number }, maxHp: { number }, uids: { string } }

local function tween(
	o: Instance,
	t: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local tw =
		TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function label(text: string, size: number, color: Color3, font: Font?, stroke: boolean?): TextLabel
	return Components.text({ text = text, size = size, color = color, font = font, stroke = stroke })
end

-- 揺らす：元の位置を覚えておき、小刻みに動かしてから戻す
local function shake(g: GuiObject, amp: number, dur: number)
	if Motion.reduced() then
		amp *= 0.4
	end
	local base = g:GetAttribute("BasePos") :: UDim2?
	if base == nil then
		base = g.Position
		g:SetAttribute("BasePos", base)
	end
	local b = base :: UDim2
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t >= dur or g.Parent == nil then
			conn:Disconnect()
			g.Position = b
			return
		end
		local k = amp * (1 - t / dur)
		g.Position = b + UDim2.fromOffset(math.random(-100, 100) / 100 * k, math.random(-100, 100) / 100 * k)
	end)
end

-- 踏み込む：dx・dy だけ出て戻る
local function lunge(g: GuiObject, dx: number, dy: number)
	local base = g:GetAttribute("BasePos") :: UDim2?
	if base == nil then
		base = g.Position
		g:SetAttribute("BasePos", base)
	end
	local b = base :: UDim2
	local out = tween(g, 0.1, { Position = b + UDim2.fromOffset(dx, dy) })
	out.Completed:Once(function()
		tween(g, 0.18, { Position = b }, Enum.EasingStyle.Back)
	end)
end

-- 数字（「−12」など）が上へ浮かんで消える
local function pop(parent: GuiObject, text: string, color: Color3, size: number, yScale: number?)
	local t = label(text, size, color, Tokens.font.display, true)
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.new(0.5, math.random(-14, 14), yScale or 0, 10) -- 敵は体の真ん中あたりから（上の縁で切れないよう）
	t.ZIndex = 40
	t.Parent = parent
	local s = new("UIScale", { Scale = 1.6, Parent = t })
	tween(s, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	local tw = tween(t, 0.9, { Position = t.Position - UDim2.fromOffset(0, 44), TextTransparency = 1 })
	local st = t:FindFirstChildOfClass("UIStroke")
	if st then
		tween(st, 0.9, { Transparency = 1 })
	end
	tw.Completed:Once(function()
		t:Destroy()
	end)
end

-- エフェクトの絵がはじけて消える
local function burst(parent: GuiObject, key: string, color: Color3, from: number, to: number, dur: number)
	local img = Art.fx(key)
	if img == nil then
		return
	end
	local g: ImageLabel = new("ImageLabel", {
		Name = "Fx",
		Image = img,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(from, from),
		Rotation = math.random(0, 359),
		ZIndex = 35,
		Parent = parent,
	})
	local tw = tween(g, dur, { Size = UDim2.fromOffset(to, to), ImageTransparency = 1 })
	tw.Completed:Once(function()
		g:Destroy()
	end)
end

-- 赤く光る（敵は絵の色、メンバーは上に重ねた赤い面）
local function redFlash(img: ImageLabel)
	img.ImageColor3 = Color3.fromRGB(255, 90, 90)
	tween(img, 0.3, { ImageColor3 = Color3.new(1, 1, 1) })
end

function ExploreView.new(parent: Frame, args: { band: number, title: string, onClose: () -> (), onRepeat: () -> () })
	local self: any = {}
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, 720 - 24 - (args.band + 24)),
		position = UDim2.fromOffset(196, args.band + 24),
		title = args.title,
	})
	panel.Name = "ExplorePanel"
	panel.Parent = parent
	local close = Components.closeButton(args.onClose)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.fromOffset(196 + PANEL_W - 12, args.band + 24 + 12)
	close.Parent = parent

	-- 背景の枠
	local scene: Frame = new("Frame", {
		Name = "Scene",
		Size = UDim2.new(1, 0, 0, SCENE_H),
		BackgroundColor3 = C.ch05,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(8), Components.stroke(C.ch16, 2) },
		Parent = content,
	})
	-- 揺らすための舞台（背景から下の物を全部載せる）
	local stage: Frame = new("Frame", {
		Name = "Stage",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = scene,
	})
	local bg: ImageLabel = new("ImageLabel", {
		Name = "Bg",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 24, 1, 24), -- 揺れても端が見えないよう少し大きく
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 1,
		Parent = stage,
	})
	-- 下を暗くしてメンバーの札を読めるように
	new("Frame", {
		Name = "Shade",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.55),
		BackgroundColor3 = C.ch05,
		ZIndex = 2,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
		},
		Parent = stage,
	})
	-- 敵（絵は中の Img。揺れ・踏み込みは Img を動かす）
	local monHolder: Frame = new("Frame", {
		Name = "Monster",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -20),
		Size = UDim2.fromOffset(MONSTER, MONSTER),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Visible = false,
		Parent = stage,
	})
	local monImg: ImageLabel = new("ImageLabel", {
		Name = "Img",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 6,
		Parent = monHolder,
	})
	-- 敵の名前と HP の棒（右上、宝箱の数の下）
	local monInfo: Frame = new("Frame", {
		Name = "MonsterInfo",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 62),
		Size = UDim2.fromOffset(230, 52),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Visible = false,
		Parent = scene,
	})
	local monName = label("", T.label, C.inkLight, Tokens.font.display, true)
	monName.AnchorPoint = Vector2.new(1, 0)
	monName.Position = UDim2.fromScale(1, 0)
	monName.ZIndex = 21
	monName.Parent = monInfo
	local monTrack: Frame = new("Frame", {
		Name = "Hp",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.new(1, -40, 0, 14),
		BackgroundColor3 = C.ch05,
		ZIndex = 21,
		[CHILDREN] = { Components.corner(6), Components.stroke(C.ch16, 2) },
		Parent = monInfo,
	})
	local hpWord = label("HP", T.caption, C.inkLight, Tokens.font.number, true)
	hpWord.AnchorPoint = Vector2.new(1, 0.5)
	hpWord.Position = UDim2.new(0, -6, 0.5, 0)
	hpWord.ZIndex = 22
	hpWord.Parent = monTrack
	local monFill: Frame = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.warn,
		ZIndex = 22,
		[CHILDREN] = { Components.corner(6) },
		Parent = monTrack,
	})
	-- イベントの絵（罠・泉・道具）
	local prop: ImageLabel = new("ImageLabel", {
		Name = "Prop",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.8, 0, 1, -24),
		Size = UDim2.fromOffset(190, 190),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Visible = false,
		Parent = stage,
	})
	-- 左上：帰るまでの残り
	local clockChip: Frame = new("Frame", {
		Name = "Clock",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		BackgroundTransparency = 0.15,
		ZIndex = 20,
		[CHILDREN] = {
			Components.corner(20),
			Components.stroke(C.ch16, 2),
			Components.padding(0, 14, 0, 10),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = scene,
	})
	local ci = label("@time", T.caption, C.inkLight, Tokens.font.number)
	ci.LayoutOrder = 1
	ci.ZIndex = 21
	ci.Parent = clockChip
	local clockText = label("", T.caption, C.inkLight, Tokens.font.number)
	clockText.LayoutOrder = 2
	clockText.ZIndex = 21
	clockText.Parent = clockChip
	-- 右上：確保した宝箱
	local chestChip: Frame = new("Frame", {
		Name = "Chests",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		BackgroundTransparency = 0.15,
		ZIndex = 20,
		[CHILDREN] = {
			Components.corner(22),
			Components.stroke(C.ch16, 2),
			Components.padding(0, 14, 0, 6),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = scene,
	})
	local chestPic: ImageLabel = new("ImageLabel", {
		Name = "Pic",
		Image = Art.chest(1, false) or "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(36, 36),
		ScaleType = Enum.ScaleType.Fit,
		LayoutOrder = 1,
		ZIndex = 21,
		Parent = chestChip,
	})
	local chestN = label("0", T.label, C.numHi, Tokens.font.number)
	chestN.LayoutOrder = 2
	chestN.ZIndex = 21
	chestN.Parent = chestChip
	-- 上の真ん中：フロアの印
	local marks: Frame = new("Frame", {
		Name = "Floors",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 22),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 5),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = scene,
	})
	-- 左下：メンバーの札
	local party: Frame = new("Frame", {
		Name = "Party",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -10),
		Size = UDim2.fromOffset(0, 124),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 10,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = stage,
	})

	-- テキストのログ
	local logBox: Frame = new("Frame", {
		Name = "Log",
		Position = UDim2.fromOffset(0, SCENE_H + 10),
		Size = UDim2.new(1, 0, 1, -(SCENE_H + 10) - 64),
		BackgroundColor3 = C.ch13,
		ClipsDescendants = true,
		[CHILDREN] = {
			Components.corner(8),
			Components.padding(8, 16, 8, 16),
			new("UIListLayout", {
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local logOrder = 0
	local function addLog(text: string, color: Color3?)
		logOrder += 1
		local l = label(text, T.caption, color or C.inkLight, Tokens.font.body)
		l.AutomaticSize = Enum.AutomaticSize.None
		l.Size = UDim2.new(1, 0, 0, 24)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.LayoutOrder = logOrder
		l.TextTransparency = 1
		l.Parent = logBox
		tween(l, 0.2, { TextTransparency = 0 })
		local lines = {}
		for _, c in logBox:GetChildren() do
			if c:IsA("TextLabel") then
				table.insert(lines, c)
			end
		end
		table.sort(lines, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		for i, c in lines do
			if i > LOG_LINES then
				c:Destroy()
			elseif i > 1 then
				c.TextTransparency = math.min(0.65, (i - 1) * 0.22) -- 古い行は薄く
			end
		end
	end

	-- 小さな Auto Repeat のスイッチ（D-336 ⑥）
	local repeatHolder: Frame = new("Frame", {
		Name = "RepeatHolder",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(200, 56),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local repeatOn: boolean? = nil
	local function setRepeat(on: boolean)
		if repeatOn == on then
			return
		end
		repeatOn = on
		repeatHolder:ClearAllChildren()
		local sw = Components.switchButton({
			on = on,
			width = 200,
			height = 48,
			label = Words.autoRepeat,
			name = "Repeat",
			onClick = args.onRepeat,
		})
		sw.AnchorPoint = Vector2.new(1, 1)
		sw.Position = UDim2.fromScale(1, 1)
		sw.Parent = repeatHolder
	end

	-- メンバーの札を作る
	local cards: { { root: Frame, body: Frame, face: Frame, red: Frame, fill: Frame, name: TextLabel } } = {}
	local function buildCards(view: any, info: Info)
		party:ClearAllChildren()
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = party,
		})
		table.clear(cards)
		for i, uid in info.uids do
			local adv = view.adventurers[uid]
			local root: Frame = new("Frame", {
				Name = "Member" .. i,
				LayoutOrder = i,
				Size = UDim2.fromOffset(CARD_W, 124),
				BackgroundTransparency = 1,
				ZIndex = 10,
				Parent = party,
			})
			local body: Frame = new("Frame", {
				Name = "Body",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 10,
				Parent = root,
			})
			local face: Frame = new("Frame", {
				Name = "Face",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromOffset(72, 72),
				BackgroundColor3 = C.ch50,
				ZIndex = 11,
				[CHILDREN] = { Components.corner(36), Components.stroke(C.bronze, 3) },
				Parent = body,
			})
			if adv then
				Portrait.fill(face, adv.appearanceId)
			end
			local red: Frame = new("Frame", {
				Name = "Red",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = C.dangerRed,
				BackgroundTransparency = 1,
				ZIndex = 14,
				[CHILDREN] = { Components.corner(36) },
				Parent = face,
			})
			local nm = label(info.names[i] or "", T.caption, C.inkLight, Tokens.font.bodyStrong, true)
			nm.AutomaticSize = Enum.AutomaticSize.None
			nm.Size = UDim2.new(1, 0, 0, 22)
			nm.Position = UDim2.fromOffset(0, 76)
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.ZIndex = 12
			nm.Parent = body
			local track: Frame = new("Frame", {
				Name = "Hp",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 104),
				Size = UDim2.new(1, -8, 0, 12),
				BackgroundColor3 = C.barTrack,
				ZIndex = 12,
				[CHILDREN] = { Components.corner(6), Components.stroke(C.ch05, 2) },
				Parent = body,
			})
			local fill: Frame = new("Frame", {
				Name = "Fill",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = C.statHp,
				ZIndex = 13,
				[CHILDREN] = { Components.corner(6) },
				Parent = track,
			})
			table.insert(cards, { root = root, body = body, face = face, red = red, fill = fill, name = nm })
		end
	end

	local function setHp(i: number, hp: number, maxHp: number, animate: boolean)
		local c = cards[i]
		if c == nil then
			return
		end
		local r = math.clamp(hp / math.max(1, maxHp), 0, 1)
		local size = UDim2.fromScale(r, 1)
		if animate then
			tween(c.fill, 0.3, { Size = size })
		else
			c.fill.Size = size
		end
		c.fill.BackgroundColor3 = if r < 0.3 then C.dangerRed else C.statHp
		local down = hp <= 0
		local bust = c.face:FindFirstChild("Bust") :: ImageLabel?
		if bust then
			bust.ImageTransparency = if down then 0.6 else 0
		end
		c.name.TextTransparency = if down then 0.5 else 0
	end

	-- 宝箱が上から落ちてきて弾み、右上の数へ飛ぶ
	local shownChests = 0
	local function dropChest(delay: number, onLanded: () -> ())
		task.delay(delay, function()
			if scene.Parent == nil then
				return
			end
			local x = 0.8 + math.random(-6, 6) / 100 -- 右の空いた床（敵の立つ所。左はメンバーの札）
			local g: ImageLabel = new("ImageLabel", {
				Name = "FallingChest",
				Image = Art.chest(1, false) or "",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(x, 0, 0, -10),
				Size = UDim2.fromOffset(96, 96),
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 25,
				Parent = stage,
			})
			local fall = tween(
				g,
				FX.fall,
				{ Position = UDim2.fromScale(x, 0.66) },
				Enum.EasingStyle.Bounce,
				Enum.EasingDirection.Out
			)
			fall.Completed:Once(function()
				burst(g, "sparkle", C.rewardGlow, 40, 160, 0.4)
				task.delay(0.35, function()
					if g.Parent == nil then
						return
					end
					Motion.fly({
						from = g,
						to = chestPic,
						visual = g,
						size = 96,
						endSize = 36,
						arc = 60,
						onArrive = onLanded,
					})
				end)
			end)
		end)
	end

	-- 状態の覚え（変わったときだけ演出する）
	local curUid: string? = nil
	local lastFloor: number? = nil
	local lastTurnKey = ""
	local lastHp: { number } = {}
	local defeated = false
	local function floorMarks(total: number, cur: number)
		for _, c in marks:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for f = 1, total do
			local boss = f == total
			new("Frame", {
				Name = "F" .. f,
				LayoutOrder = f,
				Size = UDim2.fromOffset(if boss then 18 else 13, if boss then 18 else 13),
				BackgroundColor3 = if f < cur then C.bronze elseif f == cur then C.numHi else C.ch16,
				ZIndex = 21,
				[CHILDREN] = {
					Components.corner(if f % 2 == 0 and not boss then 3 else 9),
					Components.stroke(C.ch05, 2),
				},
				Parent = marks,
			})
		end
	end

	-- 戦闘の1ターンの演出
	local function playTurn(st: Replay.State, info: Info)
		for i, a in st.actions do
			local idx = table.find(info.slots, a.slot)
			task.delay((i - 1) * FX.step, function()
				if a.kind == "attack" then
					local c = if idx then cards[idx] else nil
					if c then
						lunge(c.body, 0, -16)
					end
					task.delay(0.08, function()
						shake(monImg, if a.crit then 14 else 7, FX.shake)
						redFlash(monImg)
						burst(
							monHolder,
							"impact",
							if a.crit then C.numHi else C.inkWhite,
							60,
							if a.crit then 300 else 200,
							0.35
						)
						pop(
							monHolder,
							"−" .. a.amount,
							if a.crit then C.numHi else C.inkWhite,
							if a.crit then 44 else 32,
							0.45
						)
						if a.crit then
							shake(stage, 8, 0.3)
							pop(monHolder, W.critical, C.numHi, T.title, 0.3)
						end
					end)
				elseif a.kind == "heal" then
					local ti = table.find(info.slots, a.target or a.slot)
					local c = if ti then cards[ti] else nil
					if c then
						burst(c.face, "sparkle", C.okGreen, 40, 160, 0.5)
						pop(c.root, "+" .. a.amount, C.okGreen, 30)
					end
				end
			end)
		end
		if st.hit and st.hit.amount > 0 then
			local hit = st.hit
			task.delay(FX.monsterAt, function()
				lunge(monImg, -36, 6)
				task.delay(0.1, function()
					local c = cards[hit.index]
					if c then
						shake(c.body, 9, FX.shake)
						c.red.BackgroundTransparency = 0.35
						tween(c.red, 0.35, { BackgroundTransparency = 1 })
						burst(c.face, "impact", C.dangerRed, 30, 130, 0.3)
						pop(c.root, "−" .. hit.amount, C.warn, 30)
					end
				end)
			end)
		end
	end

	-- 敵を倒した
	local function playDefeat(name: string)
		if defeated then
			return
		end
		defeated = true
		task.delay(FX.monsterAt, function()
			burst(monHolder, "flare", C.inkWhite, 80, 360, 0.5)
			tween(
				monImg,
				0.5,
				{ ImageTransparency = 1, Size = UDim2.fromScale(0.6, 0.6), Position = UDim2.fromScale(0.2, 0.4) }
			)
			addLog(string.format(W.defeated, name), C.numHi)
		end)
	end

	function self.update(view: any, e: any, st: Replay.State, info: Info, isRepeat: boolean)
		local animate = curUid == e.uid
		if curUid ~= e.uid then
			curUid = e.uid
			lastFloor = nil
			lastTurnKey = ""
			shownChests = st.chests
			chestN.Text = tostring(shownChests)
			buildCards(view, info)
			-- 背景（レアダンジョンは専用、レイドはレイドの絵：D-304・D-309）
			local rare = e.chestPile ~= nil and string.sub(e.chestPile, 1, #Chest.RARE_PREFIX) == Chest.RARE_PREFIX
			bg.Image = (
				if rare
					then (Art.rareDungeonBackground() or Art.background(e.dungeonId))
					elseif e.raid then (Art.eventBackground("raid") or Art.background(e.dungeonId))
					else Art.background(e.dungeonId)
			) or ""
			for i, hp in st.hp do
				setHp(i, hp, info.maxHp[i] or 1, false)
			end
			lastHp = table.clone(st.hp)
		end
		setRepeat(isRepeat)
		clockText.Text = "Back in " .. HubState.clock(st.remaining)
		-- フロアが変わった
		local d = master.dungeons[e.dungeonId]
		if st.floorIndex ~= lastFloor then
			lastFloor = st.floorIndex
			lastTurnKey = ""
			defeated = false
			floorMarks(if d then d.floors else st.floors, st.floor or 0)
			if st.kind == "battle" then
				local mon = if st.monsterId then master.monsters[st.monsterId] else nil
				local name = if mon then (mon.nameEn or mon.name) else "?"
				prop.Visible = false
				monHolder.Visible = true
				monInfo.Visible = true
				monName.Text = name
				monImg.Image = Art.monster(st.monsterId) or ""
				monImg.ImageTransparency = 0
				monImg.Size = UDim2.fromScale(1, 1)
				monImg.ImageColor3 = Color3.new(1, 1, 1)
				monImg:SetAttribute("BasePos", nil)
				monImg.Position = UDim2.fromOffset(if animate then 120 else 0, 0)
				if animate then
					monImg.ImageTransparency = 1
					tween(
						monImg,
						0.4,
						{ Position = UDim2.fromOffset(0, 0), ImageTransparency = 0 },
						Enum.EasingStyle.Quint
					)
				end
				monFill.Size = UDim2.fromScale(st.monsterRatio or 1, 1)
				addLog(string.format(W.appears, name), C.bronzeHi)
			else
				monHolder.Visible = false
				monInfo.Visible = false
				local img = if st.event == "trap"
					then Art.event("trap")
					elseif st.event == "fountain" then Art.event("fountain")
					elseif st.event == "item" then Art.item("itm_slot_ticket")
					else nil
				prop.Visible = img ~= nil
				if img then
					prop.Image = img
					prop.ImageTransparency = if animate then 1 else 0
					prop.Position = UDim2.new(0.8, 0, 1, if animate then -60 else -24)
					if animate then
						tween(
							prop,
							0.35,
							{ ImageTransparency = 0, Position = UDim2.new(0.8, 0, 1, -24) },
							Enum.EasingStyle.Back
						)
					end
				end
				for _, line in Replay.eventLines(st, info.names, W) do
					addLog(
						line,
						if st.event == "trap" then C.warnDark elseif st.event == "fountain" then C.okGreen else nil
					)
				end
				-- 罠・泉：HP の増減を顔の上に
				if animate then
					for _, dl in st.deltas do
						local c = cards[dl.index]
						if c then
							if dl.amount < 0 then
								shake(c.body, 9, FX.shake)
								c.red.BackgroundTransparency = 0.35
								tween(c.red, 0.35, { BackgroundTransparency = 1 })
								pop(c.root, "−" .. -dl.amount, C.warn, 30)
							else
								burst(c.face, "sparkle", C.okGreen, 40, 160, 0.5)
								pop(c.root, "+" .. dl.amount, C.okGreen, 30)
							end
						end
					end
					if st.event == "trap" then
						shake(prop, 6, 0.3)
					elseif st.event == "fountain" then
						burst(prop, "sparkle", C.okGreen, 80, 260, 0.6)
					end
				end
			end
		end
		-- 戦闘のターンが進んだ
		if st.kind == "battle" and st.turn then
			local key = tostring(st.floorIndex) .. ":" .. tostring(st.turn)
			if key ~= lastTurnKey then
				lastTurnKey = key
				if animate then
					playTurn(st, info)
				end
				for _, line in Replay.battleLines(st, info.names, info.slots, monName.Text, W) :: { string } do
					addLog(line, if string.find(line, W.critical, 1, true) then C.numHi else nil)
				end
				tween(monFill, 0.3, { Size = UDim2.fromScale(st.monsterRatio or 0, 1) })
				if (st.monsterRatio or 1) <= 0 then
					playDefeat(monName.Text)
				end
			end
		end
		-- メンバーの HP（演出の後に棒を合わせる）
		for i, hp in st.hp do
			if lastHp[i] ~= hp then
				local wasUp = (lastHp[i] or 1) > 0
				task.delay(if st.kind == "battle" then FX.monsterAt + 0.1 else 0.1, function()
					setHp(i, hp, info.maxHp[i] or 1, true)
				end)
				if wasUp and hp <= 0 then
					addLog(string.format(W.down, info.names[i] or "?"), C.warnDark)
				end
			end
		end
		lastHp = table.clone(st.hp)
		-- 宝箱が増えた：落ちてくる（3つまで絵を落とし、数はまとめて合わせる）
		if st.chests > shownChests then
			local gained = st.chests - shownChests
			local target = st.chests
			shownChests = target
			if animate then
				for k = 1, math.min(gained, 3) do
					dropChest((k - 1) * 0.25 + (if st.kind == "battle" then 0.8 else 0.2), function()
						chestN.Text = tostring(target)
						Motion.bump(chestChip)
					end)
				end
			else
				chestN.Text = tostring(target)
			end
		end
	end

	function self.destroy()
		panel:Destroy()
		close:Destroy()
	end

	return self
end

return ExploreView
