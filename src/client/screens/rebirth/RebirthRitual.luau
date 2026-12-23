--!strict
-- S-43a 転生の確認（D-322 ②・D-370）。AdvDetail の Rebirth から開く、取り消せない操作の前の1枚。
--   顔が変わることを主役にする（D-370）。
--   - 左の面（暗い木）：題の札は名前、右上の札は職業と転生回数（2つの顔の上に1つ＝変わらないことは位置で伝える）。
--     今の顔（Now）▶ 新しい顔（After rebirth）。新しい顔は顔の形のシルエットに光が走り、きらめきと脈打つ金の札
--     「New Face!」。「?」やいろいろな顔を流す見せ方はしない。
--   - その下に Keep Face の切り替え（面の幅いっぱい・ロケットの水色・個数つき）。ロケットを持っていてオフのあいだは
--     縁が脈打つ。オンで右の枠が今の顔と「Same Face」に変わる。0個は押せない色で、押すと理由（D-331 ②）。
--     ユニークは見た目が固定なので切り替えを出さず、右の枠は今の顔のまま。
--   - 右の面（羊皮紙）：「Stats are halved.」と能力5行（前の長さを薄く残し、半分の棒を重ねる。尺度は5行で共通）と
--     「24 ▶ 12」。加算分の幅・「+?」は出さない（能力の段の Rebirth Bonus! で初めて見せる：D-370 ⑦）。
--     下に下がるもの（Lv、暗い札）と上がるもの（Max Lv・XP・ギフトが増える回は +1 Gift、緑の札）。
--   - 右下：金の Rebirth（費用つき）。転生できないとき（探索中・上限レベル未満・ゴールド不足）は押せない色と理由の札。
--     ロケット0個のときは、その左にウィークリーの進み ▶ ロケットと Robux の Buy（D-331 ②。購入は M9）。
--   - ロケットを持っていて Keep Face がオフのまま Rebirth を押したら、確認「Your face will change」を1枚はさむ
--     （Keep Face＝ロケットを1個使って始める、金の New Face＝新しい顔で始める、×＝戻る：D-370 ④）。

local TweenService = game:GetService("TweenService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local RebirthCommon = require("./RebirthCommon")
local Screen = require("../Screen")
local Session = require("../../Session")
local AdOffer = require("../../shop/AdOffer")
local Offer = require("../../shop/Offer")
local Sfx = require("../../audio/Sfx")
local StatHelp = require("../../ui/StatHelp")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local STAT_COLOR = {
	str = C.statStr,
	mag = C.statMag,
	agi = C.statAgi,
	dex = C.statDex,
	hp = C.statHp,
}

-- 画面の動きの秒（ゲームの数値ではない）
local SWEEP_T = 1.4 -- シルエットの上を光が横切る秒
local SWEEP_GAP = 1.2 -- 次に横切るまでの間
local TWINKLE_T = 0.9 -- きらめきの明滅の半周
local STAMP_T = 0.8 -- New Face! の札が脈打つ半周
local GLOW_T = 0.8 -- Keep Face の縁が脈打つ半周

-- 止めるための入れ物（作り直し・閉じるときに無限の動きを止める）
type Loops = { Tween }

local function loop(loops: Loops, inst: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tw = TweenService:Create(inst, info, goal)
	tw:Play()
	table.insert(loops, tw)
	return tw
end

local function stopAll(loops: Loops)
	for _, tw in loops do
		tw:Cancel()
	end
	table.clear(loops)
end

-- 今の顔の肖像（ユニークで絵がなければ ID を仮に出す）。肖像はくぼんだ溝の中（D-395）。
-- rim を渡すと、溝の縁の上に色の縁を重ねる（Same Face の水色など）
local function portraitCard(appearanceId: string, w: number, h: number, rim: Color3?, rimW: number?): GuiObject
	local card, fill = Components.skin("well", {
		name = "Portrait",
		size = UDim2.fromOffset(w, h),
		material = "well",
	})
	if rim then
		new("Frame", {
			Name = "ColorRim",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 4,
			[CHILDREN] = { Components.corner(10), Components.stroke(rim, rimW or 3) },
			Parent = card,
		})
	end
	if not Portrait.fill(fill, appearanceId) then
		local pl = Components.text({ text = appearanceId, size = 21, color = C.inkLight, font = Tokens.font.number })
		pl.AnchorPoint = Vector2.new(0.5, 0.5)
		pl.Position = UDim2.fromScale(0.5, 0.5)
		pl.ZIndex = 3
		pl.Parent = card
	end
	return card
end

-- 枠の下の札（New Face! ＝金・Same Face ＝水色）
local function faceTag(parent: GuiObject, text: string, top: Color3, bottom: Color3, rim: Color3, ink: Color3): Frame
	local tag: Frame = new("Frame", {
		Name = "FaceTag",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(0.78, 0, 0, 44),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 8,
		[CHILDREN] = {
			Components.corner(8),
			Components.gradient(top, bottom),
			Components.stroke(rim, 3),
		},
		Parent = parent,
	})
	local t = Components.text({ text = text, size = 22, color = ink, font = Tokens.font.display })
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.ZIndex = 9
	t.Parent = tag
	return tag
end

-- 新しい顔（D-370 ②）：顔の形のシルエット、横切る光、きらめき、脈打つ金の札
local function newFaceCard(w: number, h: number, loops: Loops, withTag: boolean): Frame
	local card: Frame = new("Frame", {
		Name = "NewFaceCard",
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		[CHILDREN] = {
			Components.corner(10),
			Components.gradient(C.ch28, C.ch13),
			Components.stroke(C.ctaGold, 4),
		},
	})
	-- シルエット（頭と肩）。今の顔の形は使わない（同じ髪型に見えるため）
	new("Frame", {
		Name = "Head",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.16),
		Size = UDim2.fromScale(0.4, 0.38),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 0.1,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(999) },
		Parent = card,
	})
	new("Frame", {
		Name = "Shoulders",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 40),
		Size = UDim2.fromScale(0.86, 0.5),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 0.1,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(999) },
		Parent = card,
	})
	-- 横切る光
	local sweep: Frame = new("Frame", {
		Name = "Sweep",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(-0.4, 0.5),
		Size = UDim2.new(0, 64, 1.6, 0),
		Rotation = 18,
		BackgroundColor3 = C.rewardGlow,
		ZIndex = 3,
		[CHILDREN] = {
			new("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.45),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		},
		Parent = card,
	})
	if not Motion.reduced() then
		loop(
			loops,
			sweep,
			TweenInfo.new(SWEEP_T, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, SWEEP_GAP),
			{ Position = UDim2.fromScale(1.4, 0.5) }
		)
	end
	-- きらめき（小さな菱形が明滅する）
	for i, at in { Vector2.new(0.14, 0.14), Vector2.new(0.84, 0.26), Vector2.new(0.76, 0.58) } do
		local s = 18 - i * 2
		local spark: Frame = new("Frame", {
			Name = "Sparkle",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(at.X, at.Y),
			Size = UDim2.fromOffset(s, s),
			Rotation = 45,
			BackgroundColor3 = C.rewardGlow,
			BackgroundTransparency = 0.8,
			ZIndex = 4,
			[CHILDREN] = { Components.corner(3) },
			Parent = card,
		})
		if not Motion.reduced() then
			task.delay((i - 1) * 0.3, function()
				if spark.Parent then
					loop(
						loops,
						spark,
						TweenInfo.new(TWINKLE_T, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
						{ BackgroundTransparency = 0 }
					)
				end
			end)
		else
			spark.BackgroundTransparency = 0.2
		end
	end
	if withTag then
		local tag = faceTag(card, Words.newFaceStamp, C.ctaGold, C.ctaGoldLow, C.ctaGoldRim, C.inkDark)
		tag.Rotation = -4
		local scale = new("UIScale", { Parent = tag })
		if not Motion.reduced() then
			loop(
				loops,
				scale,
				TweenInfo.new(STAMP_T, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Scale = 1.08 }
			)
		end
	end
	return card
end

-- 前→後の札（D-370 ⑥）。tone：down＝下がるもの（暗い札）、up＝上がるもの（緑の札）
local function fromTo(label: string, from: string, to: string, tone: "down" | "up"): Frame
	local up = tone == "up"
	-- 外の枠（下地）と中の列（Row）に分ける（並べる枠には下地を敷けないため：D-395）
	local chip: Frame = new("Frame", {
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = if up then C.forecastSafeBg else C.ch10,
		[CHILDREN] = {
			Components.corner(23),
			if up then Components.stroke(C.forecastSafe, 2) else nil,
		},
	})
	local row: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 2,
		[CHILDREN] = {
			Components.padding(0, 16, 0, 16),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = chip,
	})
	if not up then
		-- 下がるもの＝押せない暗い札の部品。上がるもの（緑）は意味の色なので単色のまま
		Components.backdrop(chip, "pill", { material = "tag" })
	end
	local ink = if up then C.forecastSafe else C.inkLight
	local parts: { { any } } = {
		{ label, if up then C.forecastSafe else C.ch68 },
		{ from, ink },
		{ "▶", if up then C.forecastSafe else C.ch45 },
		{ to, if up then C.forecastSafe else C.warnDark },
	}
	if from == "" then
		parts = { { label, ink } }
	end
	for i, t in parts do
		local l = Components.text({ text = t[1], size = 21, color = t[2], font = Tokens.font.number })
		l.LayoutOrder = i
		l.Parent = row
	end
	return chip
end

-- 能力1つ（D-370 ⑤）：前の長さを薄く残し、半分の棒を重ねる。数字は「今 ▶ 半分」
local function halfRow(key: string, label: string, now: number, half: number, scale: number): Frame
	local row: Frame = new("Frame", {
		Name = "Drop_" .. key,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = C.ch75,
		[CHILDREN] = { Components.corner(6) },
	})
	-- 行の地：羊皮紙のカードの部品（D-395。RebirthCommon.row と同じ）
	Components.backdrop(row, "card", { material = "parchment", grain = 0.85 })
	local icon = Components.text({
		text = "@stat_" .. key,
		size = 28,
		color = STAT_COLOR[key] or C.inkMid,
		font = Tokens.font.number,
	})
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Parent = row
	local name = Components.text({
		text = label,
		size = Tokens.text.body,
		color = C.inkDark,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.new(0, 48, 0.5, 0)
	name.Size = UDim2.fromOffset(60, 30)
	name.Parent = row
	local track: Frame = new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 112, 0.5, 0),
		Size = UDim2.new(1, -(112 + 130), 0, Tokens.size.barH),
		BackgroundColor3 = C.barTrack,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar) },
		Parent = row,
	})
	-- 前の長さ（薄く残す）
	new("Frame", {
		Name = "Before",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(math.clamp(now / scale, 0, 1), -4, 1, -4),
		BackgroundColor3 = C.ch45,
		BackgroundTransparency = 0.55,
		[CHILDREN] = { Components.corner(6), Components.stroke(C.ch45, 2) },
		Parent = track,
	})
	-- 半分（転生直後の値）
	new("Frame", {
		Name = "Half",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(math.clamp(half / scale, 0, 1), -2, 1, -4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 2,
		[CHILDREN] = { Components.corner(6), Components.gradient(C.barFill, C.barFillLow) },
		Parent = track,
	})
	local nums: Frame = new("Frame", {
		Name = "Numbers",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(118, 34),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = row,
	})
	for i, t in { { tostring(now), C.inkMid }, { "▶", C.ch45 }, { tostring(half), C.warn } } do
		local l = Components.text({ text = t[1], size = 22, color = t[2], font = Tokens.font.number })
		l.LayoutOrder = i
		l.Parent = nums
	end
	return row
end

-- ギフトが増える回か（D-024。core の Rebirth.rollGift と同じ条件）
local function giftThisTime(adv: any): boolean
	local K = master.K
	return table.find(K.rebirthGiftAddAt, adv.rebirthCount + 1) ~= nil and #adv.giftIds < K.giftMax
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local uid = params and (params :: any).uid
	local adv = view and uid and view.adventurers[uid]
	local frame = Screen.scene("RebirthRitual")
	Screen.closeTopRight(frame, api.close)
	if not adv then
		return { frame = frame, scrim = 1, noGold = true }
	end
	local K = master.K
	local band = Root.bandBottom()
	local loops: Loops = {}
	local potions = (view.items and view.items.itm_potion_appearance_keep) or 0
	local canKeep = not adv.uniqueId
	local keepOn = false

	---------------------------------------------------------------------------
	-- 左の面：今の顔 ▶ 新しい顔
	local facePanel, faceContent = Components.panel({
		size = UDim2.fromOffset(570, 456),
		position = UDim2.fromOffset(40, band + 44),
		dark = true,
		title = adv.name,
	})
	facePanel.Name = "Faces"
	facePanel.Parent = frame
	local job = master.jobs[adv.jobId]
	local tags = Components.chip(if job and job.attackType == "magic" then "@job_magic" else "@job_physical", {
		if job then Loc.jobName(job) else adv.jobId,
		RebirthCommon.icon.rebirth,
		tostring(adv.rebirthCount) .. " ▶ " .. tostring(adv.rebirthCount + 1),
	}, C.inkLight)
	tags.Name = "Tags"
	tags.AnchorPoint = Vector2.new(1, 0.5)
	tags.Position = UDim2.new(1, -20, 0, 0)
	tags.ZIndex = 8
	tags.Parent = facePanel
	new("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = faceContent,
	})
	local faces: Frame = new("Frame", {
		Name = "Row",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 280),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Top,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = faceContent,
	})
	local function column(name: string, order: number, w: number): Frame
		return new("Frame", {
			Name = name,
			LayoutOrder = order,
			Size = UDim2.fromOffset(w, 280),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = faces,
		})
	end
	local function caption(parent: Frame, text: string, color: Color3): TextLabel
		local l = Components.text({ text = text, size = 21, color = color, font = Tokens.font.bodyStrong })
		l.Name = "Caption"
		l.LayoutOrder = 2
		l.Parent = parent
		return l
	end
	local nowCol = column("Now", 1, 220)
	local nowCard = portraitCard(adv.appearanceId, 220, 236)
	nowCard.LayoutOrder = 1
	nowCard.Parent = nowCol
	caption(nowCol, Words.faceNow, C.ch50)
	local arrowHolder: Frame = new("Frame", {
		Name = "Arrow",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(40, 236),
		BackgroundTransparency = 1,
		Parent = faces,
	})
	local arrow = Components.text({ text = "▶", size = 40, color = C.ctaGoldLow, font = Tokens.font.display })
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Parent = arrowHolder
	local afterCol = column("After", 3, 236)

	-- 右の枠を今の状態で描き直す（切り替えのたび）
	local function paintAfter()
		stopAll(loops)
		for _, c in afterCol:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local same = keepOn or not canKeep
		local card: GuiObject
		if same then
			card = portraitCard(adv.appearanceId, 236, 236, C.ctaBlue, 4)
			faceTag(card, Words.sameFace, C.ctaBlue, C.ctaBlueLow, C.ctaBlueRim, C.inkWhite)
		else
			card = newFaceCard(236, 236, loops, true)
		end
		card.LayoutOrder = 1
		card.Parent = afterCol
		caption(afterCol, Words.faceAfter, if same then C.ctaBlue else C.numHi)
	end

	-- Keep Face の切り替え（D-370 ③）
	local keepBtn: TextButton? = nil
	local stopGlow: (() -> ())? = nil
	local function paintKeep()
		local btn = keepBtn
		if not btn then
			return
		end
		if stopGlow then
			stopGlow()
			stopGlow = nil
		end
		local has = potions > 0
		local on = keepOn and has
		btn:SetAttribute("On", on)
		local grad = btn:FindFirstChildOfClass("UIGradient") :: UIGradient
		local stroke = btn:FindFirstChildOfClass("UIStroke") :: UIStroke
		if on then
			grad.Color = ColorSequence.new(C.ctaBlue, C.ctaBlueLow)
			stroke.Color = C.ctaBlueRim
		elseif has then
			grad.Color = ColorSequence.new(C.ch13, C.ch05)
			stroke.Color = C.ctaBlueLow
		else
			grad.Color = ColorSequence.new(C.ch16, C.ch16)
			stroke.Color = C.ch17
		end
		stroke.Thickness = 3
		local ink = if has then C.inkWhite else C.disabledInk
		for _, t in btn:GetDescendants() do
			if t:IsA("TextLabel") and t.Name ~= "Icon" then
				t.TextColor3 = ink
				t.TextTransparency = if has then 0 else Tokens.transparency.disabledInk
			end
		end
		local track = btn:FindFirstChild("Switch") :: Frame
		local knob = track:FindFirstChild("Knob") :: Frame
		track.BackgroundColor3 = if on then C.ctaBlueRim else C.ch05
		local trackStroke = track:FindFirstChildOfClass("UIStroke") :: UIStroke
		trackStroke.Color = if on then C.ctaBlueRim else if has then C.ctaBlueLow else C.ch28
		knob.Position = if on then UDim2.new(1, -37, 0.5, 0) else UDim2.new(0, 5, 0.5, 0)
		-- ロケットを持っていてオフのあいだは縁が脈打つ（気づかせる：D-370 ③）
		if has and not on and not Motion.reduced() then
			local tw = TweenService:Create(
				stroke,
				TweenInfo.new(GLOW_T, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Thickness = 7 }
			)
			tw:Play()
			stopGlow = function()
				tw:Cancel()
			end
		end
	end

	if canKeep then
		local btn: TextButton = new("TextButton", {
			Name = "KeepFace",
			LayoutOrder = 2,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1, -8, 0, 72),
			BackgroundColor3 = Color3.new(1, 1, 1),
			[CHILDREN] = {
				Components.corner(14),
				Components.gradient(C.ch16, C.ch16),
				Components.stroke(C.ch17, 3),
			},
			Parent = faceContent,
		})
		local disc: Frame = new("Frame", {
			Name = "LocketDisc",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			Size = UDim2.fromOffset(50, 50),
			BackgroundColor3 = C.ch05,
			[CHILDREN] = { Components.corner(25), Components.stroke(C.ctaBlue, 2) },
			Parent = btn,
		})
		local li = Components.text({ text = RebirthCommon.icon.keep, size = 34, color = C.inkWhite })
		li.Name = "Icon"
		li.AnchorPoint = Vector2.new(0.5, 0.5)
		li.Position = UDim2.fromScale(0.5, 0.5)
		li.Parent = disc
		local word = Components.text({
			text = Words.keepFace,
			size = 25,
			color = C.inkWhite,
			font = Tokens.font.display,
			xAlign = Enum.TextXAlignment.Left,
		})
		word.Name = "Word"
		word.AnchorPoint = Vector2.new(0, 1)
		word.Position = UDim2.new(0, 80, 0.5, 2)
		word.Parent = btn
		local count = Components.text({
			text = Loc.fmt(Words.locketCount, potions),
			size = 18,
			color = C.inkWhite,
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		count.Name = "Count"
		count.AnchorPoint = Vector2.new(0, 0)
		count.Position = UDim2.new(0, 80, 0.5, 2)
		count.Parent = btn
		new("Frame", {
			Name = "Switch",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -18, 0.5, 0),
			Size = UDim2.fromOffset(76, 42),
			BackgroundColor3 = C.ch05,
			[CHILDREN] = {
				Components.corner(21),
				Components.stroke(C.ch28, 3),
				new("Frame", {
					Name = "Knob",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 5, 0.5, 0),
					Size = UDim2.fromOffset(32, 32),
					BackgroundColor3 = C.inkLight,
					[CHILDREN] = { Components.corner(16) },
				}),
			},
			Parent = btn,
		})
		btn.Activated:Connect(function()
			if potions <= 0 then
				Motion.reason(btn, Words.reason.noLocket) -- D-331 ②
				return
			end
			keepOn = not keepOn
			paintKeep()
			paintAfter()
		end)
		keepBtn = btn
		-- ロケットが0：使えないスイッチの場所に、広告を見て1個もらうボタン（1日1回。出せるときだけ）
		AdOffer.attach(btn, "itm_potion_appearance_keep", { width = 290, picture = false }, function(b)
			(btn:FindFirstChild("Switch") :: Frame).Visible = false
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -6, 0.5, 1)
		end)
	end
	paintAfter()
	paintKeep()

	---------------------------------------------------------------------------
	-- 右の面：能力が半分になる（D-370 ⑤⑥）。右上の × に重ならないよう、右端を × の左で止める
	local statPanel, content = Components.panel({
		size = UDim2.fromOffset(524, 456),
		position = UDim2.new(1, -116, 0, band + 44),
		anchor = Vector2.new(1, 0),
	})
	statPanel.Name = "Stats"
	statPanel.Parent = frame
	new("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = content,
	})
	local head = Components.text({
		text = Words.statsHalved,
		size = 23,
		color = C.inkDark,
		font = Tokens.font.bodyStrong,
		xAlign = Enum.TextXAlignment.Left,
	})
	head.Name = "Info"
	head.AutomaticSize = Enum.AutomaticSize.None
	head.Size = UDim2.new(1, -8, 0, 30)
	head.LayoutOrder = 1
	head.Parent = content
	-- 能力の説明の入口：1行目の右端（能力の行のすぐ上）
	local help = StatHelp.button()
	help.AnchorPoint = Vector2.new(1, 0.5)
	help.Position = UDim2.new(1, 13, 0.5, 0) -- 見える丸（40）の右端を行の右端にそろえる（押せる広さ 66）
	help.Parent = head
	local data = RebirthCommon.preview(adv)
	local scale = 1
	for _, st in RebirthCommon.STATS do
		scale = math.max(scale, adv.baseStats[st.key])
	end
	for i, st in RebirthCommon.STATS do
		local r = halfRow(st.key, st.label, adv.baseStats[st.key], data.inherited[st.key], scale)
		r.LayoutOrder = 10 + i
		r.Parent = content
	end
	local chips: Frame = new("Frame", {
		Name = "Footer",
		LayoutOrder = 30,
		Size = UDim2.new(1, 0, 0, 100),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			-- 札は幅が語で変わるので、折り返す横の並び
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				Wraps = true,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local nextCap = math.min(adv.levelCap + K.levelCapPerRebirth, K.levelCapMax)
	local mult = function(n: number): string
		return string.format("×%.1f", 1 + K.rebirthExpBonusPerCount * n)
	end
	local list = {
		fromTo("Lv", tostring(adv.level), "1", "down"),
		fromTo("Max Lv", tostring(adv.levelCap), tostring(nextCap), "up"),
		fromTo("XP", mult(adv.rebirthCount), mult(adv.rebirthCount + 1), "up"),
	}
	if giftThisTime(adv) then
		table.insert(list, fromTo(Words.giftPlus, "", "", "up"))
	end
	for i, chip in list do
		chip.LayoutOrder = i
		chip.Parent = chips
	end

	---------------------------------------------------------------------------
	-- 右下：Rebirth（と、できない理由・ロケットの入手先）
	local actions = Screen.actionRow(frame)
	local reason = RebirthCommon.blockReason(view, adv)
	if reason then
		-- 理由の札を1つ（表示だけ。直す画面へは飛ばない：v3 の決め事）
		local icon, text, color = "⚠", "", C.warnDark
		if reason == "BUSY" then
			icon, text = "▶", ""
		elseif reason == "LEVEL_NOT_AT_CAP" then
			icon, text = "Lv", tostring(adv.level) .. " ▶ " .. tostring(adv.levelCap)
		elseif reason == "NOT_ENOUGH_GOLD" then
			icon, text = "G", HubState.formatNumber(view.gold)
		elseif reason == "MAX_REBIRTH" then
			icon, text = "Lv", tostring(adv.levelCap)
		elseif reason == "JOB_LEVEL_CAP" then
			-- D-450：職の上限レベルに届いている。転職すると上限が上がる
			icon, text = "Lv", tostring(adv.levelCap) .. " " .. Loc.src(Words.changeJob)
		end
		local warn = Components.chip(icon, text, color)
		-- chip は質感の部品で角が外れているので、赤い縁を札の丸みに沿わせる角を付け直す（D-395）
		if warn:FindFirstChildOfClass("UICorner") == nil then
			Components.corner(Tokens.size.chipH / 2).Parent = warn
		end
		Components.stroke(C.warnDark, 2).Parent = warn
		warn.Name = "Blocked"
		warn.LayoutOrder = 0
		warn.Parent = actions
	end
	if canKeep and potions <= 0 then
		-- ロケットの入手先（D-331 ②）：ウィークリーの進み ▶ ロケット と、Robux の Buy
		local weekly = Game.query.quests(view, master).weekly
		local done = 0
		for _, e in weekly.entries do
			if e.done then
				done += 1
			end
		end
		local free = Components.chip("✔", {
			string.format("%s %d/%d", Fmt.src(Words.weekly), done, #weekly.entries),
			"▶",
			RebirthCommon.icon.keep,
		}, C.bronzeHi)
		free.Name = "WeeklyLocket"
		free.LayoutOrder = 1
		free.Parent = actions
		-- Robux の入口（D-458 ③：いちばん最初の入口は、最初の転生のこの画面の初回限定のロケット×3）
		local robux = Offer.button("itm_potion_appearance_keep", "rebirth_keep", { width = 190 })
		if robux then
			robux.Name = "BuyLocket"
			robux.LayoutOrder = 2
			robux.Parent = actions
			Offer.window("itm_potion_appearance_keep", "rebirth_keep")
		end
	end

	local busy = false
	local function start(keep: boolean)
		if busy then
			return
		end
		busy = true
		local r = Session.sendAndWait({ type = "RebirthStart", adventurerUid = adv.uid, keepAppearance = keep })
		busy = false
		if r and r.ok then
			Sfx.play("gold_spend") -- 転生の費用を払った
			api.replace("RebirthTransform", { from = adv.appearanceId })
		end
	end

	-- ロケットがあるのに顔を残さないときの確認（D-370 ④）
	local askLoops: Loops = {}
	local function askFace()
		local scrim: TextButton = new("TextButton", {
			Name = "FaceAskScrim",
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.scrim,
			BackgroundTransparency = Tokens.transparency.scrim,
			ZIndex = 40,
			Parent = frame,
		})
		local panel, sc = Components.panel({
			size = UDim2.fromOffset(700, 470),
			position = UDim2.fromScale(0.5, 0.5),
			anchor = Vector2.new(0.5, 0.5),
		})
		panel.Name = "FaceAsk"
		panel.Parent = scrim
		local function close()
			stopAll(askLoops)
			scrim:Destroy()
		end
		local x = Components.closeButton(close)
		x.AnchorPoint = Vector2.new(0.5, 0.5)
		x.Position = UDim2.new(1, -18, 0, 18)
		x.ZIndex = 50
		x.Parent = panel
		new("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = sc,
		})
		local q = Components.text({
			text = Words.faceWillChange,
			size = 30,
			color = C.inkDark,
			font = Tokens.font.display,
		})
		q.LayoutOrder = 1
		q.Parent = sc
		local row: Frame = new("Frame", {
			Name = "Faces",
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 156),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 16),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = sc,
		})
		local a = portraitCard(adv.appearanceId, 132, 152)
		a.LayoutOrder = 1
		a.Parent = row
		local ar = Components.text({ text = "▶", size = 30, color = C.ctaGoldLow, font = Tokens.font.display })
		ar.LayoutOrder = 2
		ar.Parent = row
		local b = newFaceCard(132, 152, askLoops, false)
		b.LayoutOrder = 3
		b.Parent = row
		local have = Components.chip(RebirthCommon.icon.keep, Loc.fmt(Words.locketCount, potions), C.ctaBlueLow)
		have.Name = "Lockets"
		have.LayoutOrder = 3
		have.Parent = sc
		local buttons: Frame = new("Frame", {
			Name = "Answers",
			LayoutOrder = 4,
			Size = UDim2.new(1, 0, 0, 92),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 20),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = sc,
		})
		local keepYes = Components.button({
			kind = "blue",
			width = 290,
			icon = RebirthCommon.icon.keep,
			label = Words.keepFace,
			name = "AskKeepFace",
			glyph = "X",
			onClick = function()
				close()
				start(true)
			end,
		})
		keepYes.LayoutOrder = 1
		keepYes.Parent = buttons
		local newYes = Components.button({
			kind = "gold",
			width = 290,
			icon = "★", -- 顔の段の Nice と同じ印（手鏡は使わないので見た目変更ポーションの絵にしない）
			label = Words.newFace,
			name = "AskNewFace",
			glyph = "A",
			onClick = function()
				close()
				start(false)
			end,
		})
		newYes.LayoutOrder = 2
		newYes.Parent = buttons
	end

	local rebirth = Components.button({
		kind = if reason then "disabled" else "gold",
		width = 360,
		icon = RebirthCommon.icon.rebirth,
		label = "Rebirth",
		cost = HubState.formatNumber(RebirthCommon.cost(adv)),
		name = "Rebirth",
		glyph = "A",
		onClick = function()
			if busy or reason then
				return
			end
			if canKeep and potions > 0 and not keepOn then
				askFace()
				return
			end
			start(canKeep and keepOn)
		end,
	})
	rebirth.LayoutOrder = 3
	rebirth.Parent = actions
	return {
		frame = frame,
		scrim = 1,
		noGold = true, -- 演出（D-365）
		refreshOnPurchase = true, -- 顔を残すロケットを買えたら作り直す
		destroy = function()
			stopAll(loops)
			stopAll(askLoops)
			if stopGlow then
				stopGlow()
			end
		end,
	}
end

Nav.register("RebirthRitual", build)

return {}
