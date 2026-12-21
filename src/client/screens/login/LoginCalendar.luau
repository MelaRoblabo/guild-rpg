--!strict
-- ログインボーナスの画面（D-155・D-332・D-334・D-335）。その日の最初のログインで1回出す（D-208・D-289）。
--   - 左（幅420）：7日目の札。ログイン用のユニーク（D-334）のバストアップを札いっぱいに。後ろにご褒美の光の筋が回り、
--     鎧に光が走る。左上に「Day 7 Reward」、足元に名前・職業・Unique・残りの日数。いなければレアな宝箱（fallback）。
--   - 右上：題の札「Login Bonus」と「Day N of 7」。その下に7日の道（報酬の画像、受け取った日はハンコ、今日は脈打つ、
--     7日目はユニークの顔のメダル。道の塗りは今日まで）。
--   - 今日のカード（羊皮紙）：画像を大きく、名前と数を暗いくぼみに。明日のカード（暗い木）：画像と量と次の日までのタイマー。
--     6日目の明日はユニークの顔、7日目は左の札を今日として光らせ、右は職業とギフトの札と「最終日」。
--   - 右下の金の Claim だけ（× はない：D-232。押すとその場で受け取る：D-250）。
--   動き（D-269 の部品）：開くと 幕 → 主役 → 題 → ハンコ → 道の塗り → 今日 → 明日 → Claim の順に出す（触ると飛ばす）。
--   Claim で今日の絵が右上へ飛び、数がカウントアップし、CLAIMED のハンコ、道が明日へ伸びて閉じる。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Inbox = require("@game/ReplicatedStorage/Core/Inbox")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local LoginFlow = require("../../login/LoginFlow")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.login

local DAYS = 7
local HERO_W = 420 -- T4 の主役の列（Guild UI layout）
local SIDE_W = 320 -- 右の列（明日のカード・メインのボタン）
local GAP = 24
local FALLBACK_RANK = 3 -- fallback の宝箱の絵（レア：D-155。データの rank と同じ）
local TRACK_H = 138 -- 7日の道の枠の高さ（大きいマス84と下の語が、窓の縁（14）にかからないよう 126 → 138）
local NODE_Y = 60 -- マスの中心の高さ（枠の上から。大きいマスの上に18の余白＝縁14＋4）
local TMR_PIC_Y = 88 -- 明日のカードの絵の中心（札の下 50 と数の帯の上 126 の真ん中）

-- 画面の動きの秒（ゲームの数値ではない）
local TIME = {
	hero = 0.5,
	title = 0.4,
	stampEach = 0.11,
	fill = 0.5,
	card = 0.45,
	closeAfter = 1.2,
}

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

-- 面。外の枠は質感の部品の窓（D-395。material＝wood・parchment）、中身は CanvasGroup（回る光などを角丸の中で切り抜くため）。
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

-- くぼんだ数字の下地（D-395：well）。戻り値：下地と、中身を横に並べる列（並べる枠には下地を敷けないため分ける）
local function wellRow(
	name: string,
	pos: UDim2,
	size: UDim2,
	gap: number,
	z: number,
	parent: GuiObject
): (GuiObject, Frame)
	local holder = Components.skin("well", {
		name = name,
		anchor = Vector2.new(0.5, 1),
		position = pos,
		size = size,
		material = "well",
	})
	holder.ZIndex = z
	holder.Parent = parent
	local r: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = holder,
	})
	return holder, r
end

-- 横に並べる枠
local function row(gap: number, align: Enum.HorizontalAlignment?): Frame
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

-- 札（アイコンと語）。下地は質感の部品の丸札（D-395）。material＝tag（押せない札）・tab（題の札）・on（今日＝金）。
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

-- ユニークの顔を丸く切り抜く（バストアップ 512 の上の方）
local FACE_RECT = { offset = Vector2.new(130, 40), size = Vector2.new(220, 220) } -- 見せ方の値
local function face(img: string?, size: number, rim: Color3): Frame
	local f: Frame = new("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = C.ch10,
		[CHILDREN] = { Components.corner(size / 2), Components.stroke(rim, 4) },
	})
	new("ImageLabel", {
		Name = "Pic",
		Image = img or "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ImageRectOffset = FACE_RECT.offset,
		ImageRectSize = FACE_RECT.size,
		[CHILDREN] = { Components.corner(size / 2) },
		Parent = f,
	})
	return f
end

local function build(params: any?, _api: Nav.Api): Nav.Built
	local bonus = (params :: any).loginBonus :: any
	local onNext = (params :: any).onNext :: () -> ()
	local view = Session.view
	local today = bonus.day :: number
	local cal = if view then Game.query.loginCalendar(view, Session.now(), master) else nil
	local unique = if bonus.uniqueId then master.uniques[bonus.uniqueId] else nil
	if unique == nil and cal and cal.uniqueId then
		unique = master.uniques[cal.uniqueId]
	end
	if unique == nil and master.loginUniques[1] and today < DAYS then
		unique = master.loginUniques[1] -- 6日目までは配る予定のユニークを見せる
	end
	local uniqueImg = if unique then Portrait.image(unique.appearanceId) else nil
	local base = if view then Chest.baseDungeon(view, master) else nil
	local function goldOf(mult: number): number
		return if base then Formulas.rewardGold(base, mult, master.K) else 0
	end
	-- その日の主な中身（D-332：1日に1種類）
	local function mainLine(day: number): LoginFlow.RewardLine?
		local spec = if day < DAYS then master.loginBonus.days[day] else master.loginBonus.fallback
		return LoginFlow.dayRewards(Inbox.preview(spec, master), goldOf)[1] -- 宝箱は届く箱の数（D-479）
	end
	local function pictureOf(l: LoginFlow.RewardLine?): string?
		if l == nil then
			return nil
		end
		local key = LoginFlow.pictureKey(l)
		if key == "gold" then
			return Art.reward("gold")
		elseif key == "chest" then
			return Art.chest(FALLBACK_RANK, false)
		end
		return Art.item(key)
	end
	local function nameOf(l: LoginFlow.RewardLine): string
		if l.kind == "gold" then
			return W.gold
		elseif l.kind == "chest" then
			return "Rare Chest"
		end
		local it = master.items[l.id or ""]
		return if it then (it.nameEn or it.name) else (l.id or "")
	end
	local day7Pic = uniqueImg or Art.chest(FALLBACK_RANK, false)

	local top = Root.bandBottom() + 10
	local frame: Frame = new("Frame", {
		Name = "LoginCalendar",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 1,
		Active = true,
	})

	-------------------------------------------------------------------------
	-- 左：7日目の札
	local heroOuter, hero = card("Hero", "wood")
	heroOuter.Position = UDim2.fromOffset(40 - 80, top + 6)
	heroOuter.Size = UDim2.new(0, HERO_W, 1, -(top + 6) - 24)
	heroOuter.Parent = frame
	-- 地の色の帯（CanvasGroup に UIGradient を付けると中身全体が染まるので、地の板に付ける）
	new("Frame", {
		Name = "Back",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		[CHILDREN] = { Components.gradient(C.ch28, C.ch10) },
		Parent = hero,
	})
	local rays: ImageLabel = new("ImageLabel", {
		Name = "Rays",
		Image = Art.fx("rays") or "",
		ImageColor3 = C.rewardGlow,
		ImageTransparency = 0.72,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(900, 900),
		Parent = hero,
	})
	local halo: ImageLabel = new("ImageLabel", {
		Name = "Halo",
		Image = Art.fx("orb") or "",
		ImageColor3 = C.rewardGlow,
		ImageTransparency = 0.55,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(420, 420),
		Parent = hero,
	})
	local portrait: ImageLabel = new("ImageLabel", {
		Name = "Portrait",
		Image = day7Pic or "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -94),
		Size = UDim2.fromOffset(if uniqueImg then 470 else 300, if uniqueImg then 470 else 300),
		ScaleType = Enum.ScaleType.Fit,
		Parent = hero,
	})
	-- 鎧に光が走る（白い帯が斜めに横切る）
	local sheen: Frame = new("Frame", {
		Name = "Sheen",
		BackgroundColor3 = C.inkWhite,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 20,
				Offset = Vector2.new(-1, 0),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.42, 1),
					NumberSequenceKeypoint.new(0.5, 0.82),
					NumberSequenceKeypoint.new(0.58, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		},
		Parent = hero,
	})
	-- 足元：名前・職業・Unique・残りの日数
	new("Frame", {
		Name = "Foot",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 176),
		BackgroundColor3 = C.ch10,
		ZIndex = 4,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.38, 0.1),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		},
		Parent = hero,
	})
	local footList: Frame = new("Frame", {
		Name = "Lines",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 22, 1, -18),
		Size = UDim2.new(1, -44, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 5,
		[CHILDREN] = {
			new("UIListLayout", {
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = hero,
	})
	local left = LoginFlow.daysLeft(today, DAYS)
	if unique then
		local nm = label(unique.nameEn or unique.name, T.title, C.inkLight, Tokens.font.display, true)
		nm.LayoutOrder = 1
		nm.Parent = footList
		local job = master.jobs[unique.jobId]
		local r1 = row(10)
		r1.LayoutOrder = 2
		r1.Parent = footList
		local jobIcon = if job and job.attackType == "magic" then "@job_magic" else "@job_physical"
		pill({ jobIcon, if job then Loc.jobName(job) else "" }, "tag", C.inkLight, 38).Parent = r1
		pill({ "@special", W.unique }, "tag", C.inkLight, 38).Parent = r1
	else
		local nm = label("Rare Chest", T.title, C.inkLight, Tokens.font.display, true)
		nm.LayoutOrder = 1
		nm.Parent = footList
	end
	local r2 = row(12)
	r2.LayoutOrder = 3
	r2.Parent = footList
	if left > 0 then
		pill({ "@time", if left == 1 then W.oneDayLeft else Loc.fmt(W.daysLeft, left) }, "tag", C.inkLight, 38).Parent =
			r2
		label(W.joinsOnDay7, T.label, C.bronzeHi).Parent = r2
	else
		pill({ "@special", W.today }, "tag", C.numHi, 38).Parent = r2
		label(W.joinsToday, T.label, C.bronzeHi).Parent = r2
		-- 7日目は札そのものが今日。外の枠は質感の部品なので、琥珀の縁は中身の枠に付ける（D-395）
		Components.stroke(C.selAmber, 4).Parent = hero
	end
	if unique == nil then
		r2.Visible = left > 0
	end
	-- 左上の札「★ Day 7 Reward」
	local plaque = pill({ "@special", W.day7Reward }, "tab", C.inkLight, 52)
	plaque.Position = UDim2.fromOffset(14, 14)
	plaque.ZIndex = 6
	plaque.Parent = hero

	-------------------------------------------------------------------------
	-- 右
	local right: Frame = new("Frame", {
		Name = "Right",
		Position = UDim2.fromOffset(40 + HERO_W + GAP, top),
		Size = UDim2.new(1, -(40 + HERO_W + GAP + 40), 1, -top - 24),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	-- 題の札
	local title: CanvasGroup = new("CanvasGroup", {
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 84),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = right,
	})
	local titleScale = new("UIScale", { Scale = 1.25, Parent = title })
	-- 「Day N of 7」の札（D-395：質感の部品の丸札）
	local dayChip = pill({ Loc.fmt(W.dayOf, today) }, "tag", C.inkLight, 44)
	dayChip.Name = "DayOf"
	dayChip.AnchorPoint = Vector2.new(0, 0.5)
	dayChip.Position = UDim2.fromScale(0, 0.5)
	dayChip.Parent = title
	local ribbon: Frame = new("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 60, 0.5, 0),
		Size = UDim2.fromOffset(400, 76),
		BackgroundColor3 = Color3.new(1, 1, 1), -- 色は UIGradient（地の色と掛け合わせないため白）
		ClipsDescendants = true,
		[CHILDREN] = {
			Components.corner(6),
			Components.gradient(C.ch28, C.ch13),
			Components.stroke(C.bronze, 3),
		},
		Parent = title,
	})
	Components.backdrop(ribbon, "plate", { material = "tab" }) -- 題の札（D-395）
	local titleText = label(W.title, T.display, C.inkLight, Tokens.font.display, true)
	titleText.AnchorPoint = Vector2.new(0.5, 0.5)
	titleText.Position = UDim2.fromScale(0.5, 0.5)
	titleText.ZIndex = 2
	titleText.Parent = ribbon
	-- 題に光が走る（開いたときに1回）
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

	-- 7日の道
	local track: CanvasGroup = new("CanvasGroup", {
		Name = "Track",
		Position = UDim2.fromOffset(0, 96),
		Size = UDim2.new(1, 0, 0, TRACK_H),
		BackgroundColor3 = C.ch13,
		GroupTransparency = 1,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.ch16, 2) },
		Parent = right,
	})
	Components.backdrop(track, "frame", { material = "wood", grain = 0.45 }) -- 7日の道の台（D-395）
	local path: Frame = new("Frame", {
		Name = "Path",
		Position = UDim2.fromOffset(66, NODE_Y - 5),
		Size = UDim2.new(1, -132, 0, 10),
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
	local function fillTo(d: number): UDim2
		return UDim2.fromScale(math.clamp((d - 1) / (DAYS - 1), 0, 1), 1)
	end
	local nodes: { [number]: Frame } = {}
	local checks: { [number]: TextLabel } = {}
	local nodePics: { [number]: GuiObject } = {}
	for d = 1, DAYS do
		local f = (d - 1) / (DAYS - 1)
		local state = LoginFlow.dayState(d, today)
		local big = state == "today" or d == DAYS
		local size = if big then 84 else 64
		local node: Frame = new("Frame", {
			Name = "Day" .. d,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(f, 66 - 132 * f, 0, NODE_Y),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = if state == "today" then C.ch28 else C.ch16,
			ZIndex = 2,
			[CHILDREN] = {
				Components.corner(size / 2),
				Components.stroke(
					if state == "today" then C.selAmber elseif d == DAYS then C.ctaGoldLow else C.bronze,
					if big then 4 else 3
				),
			},
			Parent = track,
		})
		-- 日のマスはカードの部品（D-395）。今日は金（on）、ほかはカードの木
		Components.backdrop(node, "card", {
			material = if state == "today" then "on" else "card",
			grain = if state == "today" then nil else 0.55,
		})
		nodes[d] = node
		if d == DAYS and uniqueImg then
			local fc = face(uniqueImg, size - 8, C.ctaGoldLow)
			fc.ZIndex = 3
			fc.Parent = node
			nodePics[d] = fc
			local badge = label("@special", T.caption, C.inkDark, Tokens.font.number)
			badge.AnchorPoint = Vector2.new(0.5, 0.5)
			badge.Position = UDim2.new(1, -14, 0, 16) -- 道の枠（CanvasGroup）で上が切れないよう内側に
			badge.ZIndex = 5
			new("Frame", {
				Name = "Badge",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -14, 0, 16),
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = C.ctaGoldLow,
				ZIndex = 4,
				[CHILDREN] = { Components.corner(15), Components.stroke(C.ctaGoldRim, 2) },
				Parent = node,
			})
			badge.Parent = node
		else
			local pic = image(pictureOf(mainLine(d)), if big then 64 else 50)
			pic.ZIndex = 3
			pic.ImageTransparency = if state == "past" then 0.62 else 0
			pic.Parent = node
			nodePics[d] = pic
		end
		local ck = label(Components.icon.check, T.display, C.bronzeHi, Tokens.font.number, true)
		ck.AnchorPoint = Vector2.new(0.5, 0.5)
		ck.Position = UDim2.fromScale(0.5, 0.5)
		ck.Rotation = -14
		ck.ZIndex = 6
		ck.TextTransparency = 1
		ck.Visible = false -- 文字のふち（UIStroke）は透明度に付いてこないので、出すまで隠す
		new("UIScale", { Name = "S", Scale = 2, Parent = ck })
		ck.Parent = node
		checks[d] = ck
		local lbl = label(
			LoginFlow.dayLabel(d, today, W),
			T.caption,
			if state == "today" then C.numHi elseif state == "tomorrow" then C.inkLight else C.ch50,
			if state == "today" then Tokens.font.number else Tokens.font.body
		)
		lbl.Name = "Label"
		lbl.AnchorPoint = Vector2.new(0.5, 0)
		lbl.Position = UDim2.new(0.5, 0, 1, 2)
		lbl.ZIndex = 3
		lbl.Parent = node
	end

	-- 今日のカード（羊皮紙）
	local cardsTop = 96 + TRACK_H + 14
	local todayOuter, todayInner = card("Today", "parchment")
	todayOuter.Position = UDim2.fromOffset(0, cardsTop + 40)
	todayOuter.Size = UDim2.new(1, -(SIDE_W + GAP), 1, -cardsTop)
	todayOuter.Parent = right
	local tag = pill({ Loc.fmt(W.todayDay, today) }, "on", C.inkDark, 40)
	tag.Position = UDim2.fromOffset(14, 12)
	tag.ZIndex = 5
	tag.Parent = todayInner
	local todayPic: GuiObject? = nil
	local countLabel: TextLabel? = nil
	local todayLine = if today < DAYS then mainLine(today) else nil
	if today < DAYS and todayLine then
		local glow: ImageLabel = new("ImageLabel", {
			Name = "Glow",
			Image = Art.fx("orb") or "",
			ImageColor3 = C.rewardGlow,
			ImageTransparency = 0.35,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(330, 330),
			Parent = todayInner,
		})
		tween(
			glow,
			1.2,
			{ ImageTransparency = 0.6, Size = UDim2.fromOffset(350, 350) },
			Enum.EasingStyle.Sine,
			Enum.EasingDirection.InOut
		)
		local pic = image(pictureOf(todayLine), 190)
		pic.Position = UDim2.fromScale(0.5, 0.42)
		pic.ZIndex = 2
		pic.Parent = todayInner
		todayPic = pic
		local _, well = wellRow("Well", UDim2.new(0.5, 0, 1, -16), UDim2.new(1, -32, 0, 64), 12, 3, todayInner)
		if todayLine.kind == "gold" then
			local coin = label(Components.icon.coin, T.body, C.coinGold, Tokens.font.number)
			coin.LayoutOrder = 1
			coin.ZIndex = 4
			coin.Parent = well
			local n = label(HubState.formatNumber(todayLine.n), T.title, C.numHi, Tokens.font.display)
			n.LayoutOrder = 2
			n.ZIndex = 4
			n.Parent = well
			countLabel = n
			local g = label(W.gold, T.label, C.inkLight)
			g.LayoutOrder = 3
			g.ZIndex = 4
			g.Parent = well
		else
			local nm = label(nameOf(todayLine), T.label, C.inkLight)
			nm.LayoutOrder = 1
			nm.ZIndex = 4
			nm.Parent = well
			local n = label("×" .. HubState.formatNumber(todayLine.n), T.title, C.numHi, Tokens.font.display)
			n.LayoutOrder = 2
			n.ZIndex = 4
			n.Parent = well
		end
	elseif unique then
		-- 7日目：仲間になる人の職業とギフト（ユニークの絵は左の札だけに出す）
		local list: Frame = new("Frame", {
			Name = "Ally",
			Position = UDim2.fromOffset(24, 72),
			Size = UDim2.new(1, -48, 1, -88),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 16), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = todayInner,
		})
		local h = label(W.newAlly, T.title, C.inkDark, Tokens.font.display)
		h.LayoutOrder = 1
		h.Parent = list
		local job = master.jobs[unique.jobId]
		local jp = pill({
			if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
			if job then Loc.jobName(job) else "",
		}, "tag", C.inkLight, 52)
		jp.LayoutOrder = 2
		jp.Parent = list
		local gift = master.gifts[(unique.giftIds or {})[1] or ""]
		if gift then
			local gp = pill({ "@special", gift.nameEn or gift.name }, "tag", C.inkLight, 52)
			gp.LayoutOrder = 3
			gp.Parent = list
			local d = label(gift.descEn or "", T.label, C.inkDark)
			d.LayoutOrder = 4
			d.Parent = list
		end
		todayPic = portrait
	else
		-- 7日目にユニークがいない（fallback）
		local pic = image(day7Pic, 190)
		pic.Position = UDim2.fromScale(0.5, 0.45)
		pic.Parent = todayInner
		todayPic = pic
	end

	-- 明日のカード（暗い木）
	local tmrOuter, tmrInner = card("Tomorrow", "wood")
	tmrOuter.AnchorPoint = Vector2.new(1, 0)
	tmrOuter.Position = UDim2.new(1, 40, 0, cardsTop)
	tmrOuter.Size = UDim2.fromOffset(SIDE_W, 246) -- 下の Claim と 12 以上あける（Guild UI の余白）
	tmrOuter.Parent = right
	local clockLabel: TextLabel? = nil
	if today < DAYS then
		local tt = pill({ W.tomorrow }, "tab", C.inkLight, 40)
		tt.Position = UDim2.fromOffset(12, 10)
		tt.ZIndex = 5
		tt.Parent = tmrInner
		local _, well = wellRow("Well", UDim2.new(0.5, 0, 1, -54), UDim2.new(1, -24, 0, 46), 8, 1, tmrInner)
		if today + 1 == DAYS and uniqueImg and unique then
			local fc = face(uniqueImg, 72, C.ctaGoldLow)
			fc.Position = UDim2.new(0.5, 0, 0, TMR_PIC_Y)
			fc.Parent = tmrInner
			label(
				Loc.fmt(W.joinsTomorrow, Loc.name(unique.name or unique.nameEn)),
				T.label,
				C.numHi,
				Tokens.font.number
			).Parent =
				well
		else
			local l = mainLine(today + 1)
			local pic = image(pictureOf(l), 80)
			pic.Position = UDim2.new(0.5, 0, 0, TMR_PIC_Y)
			pic.Parent = tmrInner
			if l then
				if l.kind == "gold" then
					label(Components.icon.coin, T.label, C.coinGold, Tokens.font.number).Parent = well
					label(HubState.formatNumber(l.n), T.body, C.numHi, Tokens.font.number).Parent = well
					label(W.gold, T.caption, C.inkLight).Parent = well
				else
					label(nameOf(l), T.caption, C.inkLight).Parent = well
					label("×" .. HubState.formatNumber(l.n), T.body, C.numHi, Tokens.font.number).Parent = well
				end
			end
		end
		local timer = row(8, Enum.HorizontalAlignment.Center)
		timer.AnchorPoint = Vector2.new(0.5, 1)
		timer.Position = UDim2.new(0.5, 0, 1, -12)
		timer.Parent = tmrInner
		label("@time", T.caption, C.inkLight, Tokens.font.number).Parent = timer
		label(W.nextIn, T.caption, C.inkLight).Parent = timer
		local ck = label("0:00:00", T.label, C.numHi, Tokens.font.number)
		ck.LayoutOrder = 3
		ck.Parent = timer
		clockLabel = ck
	else
		local tt = pill({ W.finalDay }, "tab", C.inkLight, 40)
		tt.Position = UDim2.fromOffset(12, 10)
		tt.Parent = tmrInner
		local endList: Frame = new("Frame", {
			Name = "End",
			Position = UDim2.fromOffset(0, 60),
			Size = UDim2.new(1, 0, 1, -70),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = tmrInner,
		})
		local big = label(Components.icon.check, T.display, C.bronzeHi, Tokens.font.number)
		big.LayoutOrder = 1
		big.Parent = endList
		local tx = label(W.endsToday, T.label, C.inkLight)
		tx.LayoutOrder = 2
		tx.Parent = endList
	end

	-- Claim（金）と後ろの光
	local claimGlow: Frame = new("Frame", {
		Name = "ClaimGlow",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -36, 1, -20),
		Size = UDim2.fromOffset(SIDE_W + 8, 88),
		BackgroundTransparency = 1,
		[CHILDREN] = { Components.corner(22), Components.stroke(C.rewardGlow, 6, 1) },
		Parent = frame,
	})
	local claiming = false
	local claimBtn: Frame
	local claimScale: UIScale

	-- 受け取った物の札（右上。増えた瞬間だけ：D-218 ⑥）
	-- 外の枠に丸札の下地（D-395）、中の列に絵と数を並べる（Components.chip と同じ作り）
	local res: Frame = new("Frame", {
		Name = "Received",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -40, 0, top + 8),
		Size = UDim2.fromOffset(0, 52),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		Visible = false,
		ZIndex = 20,
		[CHILDREN] = {
			Components.corner(26),
			Components.stroke(C.ch16, 2),
		},
		Parent = frame,
	})
	local resRow: Frame = new("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 52),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 2,
		[CHILDREN] = {
			Components.padding(0, 18, 0, 8),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = res,
	})
	Components.backdrop(res, "pill", { material = "tag" })
	local resPic = image(nil, 44)
	resPic.LayoutOrder = 1
	resPic.ZIndex = 21
	resPic.AnchorPoint = Vector2.new()
	resPic.Parent = resRow
	local resN = label("+0", T.body, C.numHi, Tokens.font.number)
	resN.LayoutOrder = 2
	resN.ZIndex = 21
	resN.Parent = resRow

	-------------------------------------------------------------------------
	-- ずっと続く小さな動き（光の筋が回る・光が走る・主役が息をする・タイマー）
	local alive = true
	local elapsed = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		if not alive then
			return
		end
		elapsed += dt
		rays.Rotation = (elapsed * 9) % 360
		halo.ImageTransparency = 0.55 + 0.1 * math.sin(elapsed * 1.6)
		portrait.Position = UDim2.new(0.5, 0, 1, -94 - 4 * (0.5 + 0.5 * math.sin(elapsed * 1.25)))
		local g = sheen:FindFirstChildOfClass("UIGradient")
		if g then
			local cyc = (elapsed % 5) / 1.8 -- 5秒ごとに1.8秒かけて横切る
			g.Offset = Vector2.new(-1 + 2 * math.clamp(cyc, 0, 1), 0)
		end
		if clockLabel and cal then
			clockLabel.Text = LoginFlow.clock(cal.nextAt - Session.now())
		end
	end)
	frame.Destroying:Connect(function()
		alive = false
		conn:Disconnect()
	end)

	-------------------------------------------------------------------------
	-- 開くときの動き（触ると飛ばす）
	local stopPulse: (() -> ())? = nil
	local stopNextPulse: (() -> ())? = nil
	local glowTween: Tween? = nil
	local introDone = false
	local function showCheck(d: number, animate: boolean)
		local ck = checks[d]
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
		if glowTween == nil then
			local st = claimGlow:FindFirstChildOfClass("UIStroke") :: UIStroke
			glowTween = TweenService:Create(
				st,
				TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Transparency = 0.45 }
			);
			(glowTween :: Tween):Play()
		end
		if stopPulse == nil then
			stopPulse = Motion.pulse(nodes[today])
		end
	end
	local function finishIntro()
		if introDone then
			return
		end
		introDone = true
		frame.BackgroundTransparency = Tokens.transparency.scrim
		heroOuter.Position = UDim2.fromOffset(40, top + 6)
		heroOuter.GroupTransparency = 0
		title.GroupTransparency = 0
		titleScale.Scale = 1
		track.GroupTransparency = 0
		for d = 1, today - 1 do
			showCheck(d, false)
		end
		fill.Size = fillTo(today)
		todayOuter.Position = UDim2.fromOffset(0, cardsTop)
		todayOuter.GroupTransparency = 0
		tmrOuter.Position = UDim2.new(1, 0, 0, cardsTop)
		tmrOuter.GroupTransparency = 0
		if countLabel and todayLine then
			countLabel.Text = HubState.formatNumber(todayLine.n)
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
	tween(frame, 0.3, { BackgroundTransparency = Tokens.transparency.scrim })
	at(0.05, function()
		tween(
			heroOuter,
			TIME.hero,
			{ Position = UDim2.fromOffset(40, top + 6), GroupTransparency = 0 },
			Enum.EasingStyle.Quint
		)
	end)
	at(0.35, function()
		tween(title, TIME.title, { GroupTransparency = 0 })
		tween(titleScale, TIME.title, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	at(0.75, function()
		local g = shine:FindFirstChildOfClass("UIGradient")
		if g then
			tween(g, 1.0, { Offset = Vector2.new(1.2, 0) }, Enum.EasingStyle.Sine)
		end
	end)
	at(0.6, function()
		tween(track, 0.3, { GroupTransparency = 0 })
	end)
	local t0 = 0.8
	for d = 1, today - 1 do
		at(t0 + d * TIME.stampEach, function()
			showCheck(d, true)
		end)
	end
	local tFill = t0 + today * TIME.stampEach
	at(tFill, function()
		tween(fill, TIME.fill, { Size = fillTo(today) })
	end)
	at(tFill + TIME.fill, function()
		stopPulse = Motion.pulse(nodes[today])
		tween(
			todayOuter,
			TIME.card,
			{ Position = UDim2.fromOffset(0, cardsTop), GroupTransparency = 0 },
			Enum.EasingStyle.Back
		)
		if countLabel and todayLine then
			Motion.countUp(countLabel, 0, todayLine.n, { float = false, format = HubState.formatNumber })
		end
	end)
	at(tFill + TIME.fill + 0.25, function()
		tween(tmrOuter, 0.4, { Position = UDim2.new(1, 0, 0, cardsTop), GroupTransparency = 0 })
	end)
	at(tFill + TIME.fill + 0.55, function()
		claimBtn.Visible = true
		tween(claimScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	at(tFill + TIME.fill + 0.9, function()
		introDone = true
		readyClaim()
	end)

	-------------------------------------------------------------------------
	-- Claim：その場で受け取る（D-250 ①）。今日の絵が右上へ飛び、数が増え、ハンコを押して閉じる
	local function claim()
		if claiming then
			return
		end
		claiming = true
		finishIntro()
		if stopPulse then
			stopPulse()
		end
		if glowTween then
			glowTween:Cancel()
		end
		local isUnique = today == DAYS and unique ~= nil
		local flyImg = if isUnique then uniqueImg elseif todayLine then pictureOf(todayLine) else day7Pic
		local amount = if todayLine then todayLine.n else 1
		local done = false
		task.spawn(function()
			Session.sendAndWait({ type = "ClaimLogin" }) -- その場で所持品へ（D-356）
			done = true
		end)
		if todayPic then
			Motion.fly({
				from = todayPic,
				to = res,
				visual = image(flyImg, 150),
				size = 150,
				endSize = 48,
				arc = 160,
				onArrive = function()
					resPic.Image = flyImg or ""
					res.Visible = true
					Motion.bump(res)
					if isUnique then
						resN.Text = Loc.src(W.joined)
					else
						Motion.countUp(resN, 0, amount, {
							prefix = "+",
							float = false,
							format = HubState.formatNumber,
						})
					end
				end,
			})
		end
		task.delay(0.25, function()
			if isUnique then
				Motion.stamp(hero, W.joined, C.selOrangeLow, 240)
			else
				Motion.stamp(todayInner, W.claimed, C.selOrangeLow, 230)
			end
		end)
		task.delay(0.45, function()
			if today < DAYS then
				showCheck(today, true)
				local pic = nodePics[today]
				if pic and pic:IsA("ImageLabel") then
					tween(pic, 0.3, { ImageTransparency = 0.62 })
				end
				tween(fill, TIME.fill, { Size = fillTo(today + 0.5) })
				stopNextPulse = Motion.pulse(nodes[today + 1])
			end
		end)
		task.delay(TIME.closeAfter + 0.4, function()
			while not done do
				task.wait(0.1)
			end
			-- 7日目に所属枠がいっぱいなら、ユニークは受け取り箱に残る（D-176）
			if isUnique and unique then
				local latest = Session.view
				for _, e in (latest and latest.inbox or {}) :: { any } do
					if e.uniqueId == unique.id or (e.rewards and e.rewards.uniqueId == unique.id) then
						Motion.alert(Loc.fmt(Words.reason.rosterFullInbox, Loc.name(unique.name or unique.nameEn)))
						task.wait(Motion.T.bubble)
						break
					end
				end
			end
			if stopNextPulse then
				stopNextPulse()
			end
			onNext()
		end)
	end
	claimBtn = Components.button({
		kind = "gold",
		width = SIDE_W,
		icon = "✓",
		label = Words.claim,
		name = "Next",
		glyph = "A",
		onClick = claim,
	})
	claimBtn.AnchorPoint = Vector2.new(1, 1)
	claimBtn.Position = UDim2.new(1, -40, 1, -24)
	claimBtn.Visible = false
	claimScale = new("UIScale", { Scale = 0.6, Parent = claimBtn })
	claimBtn.Parent = frame
	return { frame = frame }
end

Nav.register("LoginCalendar", build)

return {}
