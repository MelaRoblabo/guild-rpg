--!strict
-- S-23 Training（D-326 ③。新しいページ）。ギルドの分かれ道（S-20）から開く。問い＝「誰をゴールドで育てる？」
--   1つの情報は1か所だけに出す（費用は Train のボタン、上げられる上限は練習場の帯、Lv と XP は選んだ人の面）。
--   - 左＝ギルドの冒険者の一覧。行は肖像・名前・職業（系統の印＋語）・Lv。右端の札は上限（Max）と冒険中（Away）のときだけ。
--     冒険中の人は薄く。並びはトレーニングできる人（Lv の高い順）→ 上限 → 冒険中。
--   - 左下＝練習場の帯（段の点・Max Lv・XP each・茶の Upgrade。トレーニング場の拡張はここで買う）。
--     踏破やお金が足りなければ押せない色で、押すと理由を1行（D-264 ②）。
--   - 右＝選んだ人：左半分に大きなバストアップ。名前・職業・「Lv N ▶ N+1」・次の Lv までの XP の棒（今の XP／必要な XP・1回の XP）・
--     能力（HP を1段目、STR・MAG・AGI・DEX を2列×2段）。値の右は、Lv が上がった直後なら実際に増えた分（緑の +N。
--     別の人を選ぶまで残す。長押しなら合計）、まだなら職業の伸びやすさ（▲）。今よりどれだけ強くなったかを見せる。
--   - 右下のメイン＝金の Train（1回の費用つき）。押し続けると約0.5秒で連続に入り、ゴールド・上限・指を離すまで続く（D-232 ⑦）。
--     押したら XP の棒が伸び、「+N XP」が浮かび、Lv が上がれば Lv の数字が弾んで数え上がる（共通の動きの部品：D-269）。
--     押せない理由：On an adventure. Train after return／Max Lv N. Upgrade Training Grounds／Max Lv N. Rebirth to go higher／
--     Not enough gold。上に「Hold to repeat」。ゴールドは帯の右端（D-327）。閉じるのは右上の ×（D-460。D-326 ⑤ の Back から変えた）。
--     トレーニングチケットがあれば、チケットの Train とゴールドの Train を並べて選ぶ（ゴールドが足りなければチケットだけ：D-458 ④）。
--   冒険者の詳細（S-41）の Train は近道として残る（同じ語の理由）。

local TweenService = game:GetService("TweenService")

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Training = require("@game/ReplicatedStorage/Core/Training")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ExpandInfo = require("../../guild/ExpandInfo")
local TrainHold = require("../../guild/TrainHold")
local HireCommon = require("../hire/HireCommon")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local StatHelp = require("../../ui/StatHelp")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Offer = require("../../shop/Offer")
local Art = require("../../ui/Art")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 長押しの時間（冒険者の詳細と同じ仮の値。D-232 ⑦：値は M8-FX でマスターデータへ移す）
local DIM = 0.55 -- 背景の絵の上の暗い膜（札を読みやすく）
local HOLD_START = 0.5
local HOLD_STEP = 0.15

-- 並べ方（画面の大きさ。ゲームの数値ではない）
local EDGE = 40 -- 画面の左右の余白
local GAP = 20 -- 左右の列の間
local RIGHT_W = 660 -- 右の選んだ人の面の幅
local TOP = 98 -- 帯の下から面の上まで（タイトルの下）
local GROUNDS_H = 112 -- 練習場の帯の高さ
local ACTION_GAP = 32 -- 右下のボタン同士の間（D-460）
local ROW_H = 84 -- 一覧の行の高さ
local ROW_PIC = 64 -- 一覧の肖像
local HERO_PIC_MIN = 160 -- 選んだ人のバストアップ（正方形。絵も正方形なので顔が切れない）。面の高さに合わせてこの間で決める
local HERO_PIC_MAX = 220
local HERO_PAD_V = 52 -- 面の中身の上下の余白の合計（枠 14＋面の標準の余白）
local ACTIONS_H = 85 -- 右下のボタンの列（Screen.actionRow）
local HINT_GAP = 34 -- 選んだ人の面とボタンの間（「Hold to repeat」が入る。面の中身が縁にかからないよう 40 → 34）
local STAT_H = 40 -- 能力の札の高さ（窓の縁との間をあけるため 50 → 42 → 40）

-- 能力の色（冒険者の詳細の能力の行と同じ：Components.statRow）
local STAT_COLOR: { [string]: Color3 } = {
	str = C.statStr,
	mag = C.statMag,
	agi = C.statAgi,
	dex = C.statDex,
	hp = C.statHp,
}

-- 押せない理由（nil＝押せる）
local function blockReason(view: any, adv: any): string?
	if Party.isAdventurerBusy(view, adv.uid) then
		return Words.reason.trainAway
	end
	local cap = Training.levelCap(adv, view, master)
	if adv.level >= cap then
		if adv.levelCap <= Training.facility(view, master).levelCap then
			return Loc.fmt(Words.reason.trainCap, cap)
		end
		return Loc.fmt(Words.reason.trainMax, cap)
	end
	if view.gold < Training.sessionCost(adv.level, master.K) and Offer.tickets(view) <= 0 then
		return Words.reason.notEnoughGold
	end
	return nil
end

local function jobParts(adv: any): { string }
	local job = master.jobs[adv.jobId]
	local mark = if HireCommon.attackStat(adv.jobId) == "mag" then "@job_magic" else "@job_physical"
	return { mark, if job then Loc.jobName(job) else adv.jobId }
end

local function label(text: string, size: number, color: Color3, font: Font?): TextLabel
	return Components.text({ text = text, size = size, color = color, font = font or Tokens.font.bodyStrong })
end

-- 肖像の枠（画像がなければ人の印）。くぼんだ溝の部品の面の中に肖像を入れる（溝の内側の影が肖像にかかる：D-395）。
-- 戻り値：外側の枠と、肖像を入れた面
local function portraitBox(size: UDim2, glyphSize: number, adv: any): (GuiObject, Frame)
	local box, pic = Components.skin("well", { name = "Portrait", size = size, material = "well" })
	box.ZIndex = 8
	pic.ClipsDescendants = true
	local face = label(Components.icon.party, glyphSize, C.ch45, Tokens.font.number)
	face.AutomaticSize = Enum.AutomaticSize.None
	face.Size = UDim2.fromScale(1, 1)
	face.ZIndex = 3
	face.Parent = pic
	if Portrait.fill(pic, adv.appearanceId) then
		face.Visible = false
		local bust = pic:FindFirstChild("Bust") :: ImageLabel?
		if bust then
			bust.ScaleType = Enum.ScaleType.Crop -- 枠いっぱいに（縦長の枠でも下が空かない）
		end
	end
	return box, pic
end

-- 棒（戻り値の Fill を動かす）
local function bar(parent: GuiObject, order: number, ratio: number, h: number): Frame
	local track: Frame = new("Frame", {
		Name = "XpBar",
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, h),
		BackgroundColor3 = C.barTrack,
		ZIndex = 7,
		[CHILDREN] = { Components.corner(h // 2) },
		Parent = parent,
	})
	return new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(math.clamp(ratio, 0, 1), -6, 1, -6),
		BackgroundColor3 = C.barFill,
		ZIndex = 8,
		[CHILDREN] = { Components.corner(math.max(1, h // 2 - 3)) },
		Parent = track,
	})
end

-- 左右に語と値を置く1行（左＝語、右＝値の部品）
local function splitRow(parent: GuiObject, order: number, h: number, bg: Color3?): (Frame, Frame)
	local row: Frame = new("Frame", {
		Name = "Row" .. order,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, h),
		BackgroundColor3 = bg or C.ch10,
		BackgroundTransparency = if bg then 0 else 1,
		ZIndex = 7,
		[CHILDREN] = {
			Components.corner(10),
			Components.padding(0, if bg then 16 else 0, 0, if bg then 18 else 0),
		},
		Parent = parent,
	})
	local right: Frame = new("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, h),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 8,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = row,
	})
	return row, right
end

local function leftText(row: Frame, text: string, size: number, color: Color3): TextLabel
	local t = label(text, size, color)
	t.AnchorPoint = Vector2.new(0, 0.5)
	t.Position = UDim2.fromScale(0, 0.5)
	t.ZIndex = 8
	t.Parent = row
	return t
end

-- 押したあとの動き（render に渡す）：前の Lv と棒の割合
type Anim = { level: number, ratio: number, gain: number, stats: { [string]: number } }

local function build(params: any?, api: Nav.Api): Nav.Built
	local band = Root.bandBottom()
	local frame = Screen.scene("GuildTraining")
	Screen.backdrop(frame, "guild_hall", DIM)
	Screen.title(frame, "@train", Words.training)
	-- 閉じるのは右上の ×（2026-12-17 ユーザーの判断で Back から変えた：D-460）
	Screen.closeTopRight(frame, function()
		api.close()
	end)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local selected: string? = params and (params :: any).uid or nil
	local busy, holding, held = false, false, false
	local scrollY = 0 -- 作り直しても一覧の位置を保つ
	-- 直前のレベルアップで増えた能力（別の人を選ぶまで残す）
	local gained: { uid: string, stats: { [string]: number } }? = nil
	local render: (anim: Anim?) -> ()
	-- 長押し中の書き換え（render が作り、作り直すたびに替わる）：部品を作り直さず、今の状態の数字だけを入れる
	local live: ((start: Anim, prevLevel: number) -> ())? = nil
	local function send(cmd: any): any?
		busy = true
		local r = Session.sendAndWait(cmd)
		busy = false
		return r
	end
	local function xpRatio(adv: any, cap: number): number
		if adv.level >= cap then
			return 1
		end
		return adv.exp
			/ math.max(
				1,
				Formulas.expToNext(adv.level, master.K, adv.rebirthCount, Formulas.jobExpMult(adv.jobId, master))
			)
	end
	-- 押す前の様子（押したあとの動きの始まり）
	local function snapshot(adv: any): Anim
		local view = Session.view
		local cap = if view then Training.levelCap(adv, view, master) else adv.level
		return {
			level = adv.level,
			ratio = xpRatio(adv, cap),
			gain = if view then Training.gain(adv, view, master) else 0,
			stats = table.clone(adv.baseStats),
		}
	end

	render = function(anim: Anim?)
		local oldScroll = body:FindFirstChild("List", true) :: ScrollingFrame?
		if oldScroll then
			scrollY = oldScroll.CanvasPosition.Y
		end
		body:ClearAllChildren()
		live = nil
		local selectedRowLv: TextLabel? = nil -- 一覧の、選んだ人の Lv
		local trainButtons: { { button: GuiObject, ticket: boolean } } = {}
		local view = Session.view
		if view == nil then
			return
		end
		local W = math.max(Root.frame.width, Tokens.base.width)
		local H = math.max(Root.frame.height, Tokens.base.height)
		local top = band + TOP
		local leftW = W - EDGE * 2 - GAP - RIGHT_W
		local bottom = H - 24 -- 右下のボタンの列の下端と同じ

		-- 並び：トレーニングできる人（Lv の高い順）→ 上限 → 冒険中
		local list = {}
		for uid, a in view.adventurers do
			local reason = blockReason(view, a)
			local rank = if reason == nil or reason == Words.reason.notEnoughGold
				then 0
				elseif Party.isAdventurerBusy(view, uid) then 2
				else 1
			table.insert(list, { a = a, rank = rank })
		end
		table.sort(list, function(x, y)
			if x.rank ~= y.rank then
				return x.rank < y.rank
			end
			if x.a.level ~= y.a.level then
				return x.a.level > y.a.level
			end
			return x.a.uid < y.a.uid
		end)
		if selected == nil or view.adventurers[selected] == nil then
			selected = if list[1] then list[1].a.uid else nil
		end

		-------------------------------------------------------------------------
		-- 左：一覧
		local left, content = Components.panel({
			size = UDim2.fromOffset(leftW, bottom - GROUNDS_H - 16 - top),
			position = UDim2.fromOffset(EDGE, top),
			dark = true,
		})
		left.Name = "Adventurers"
		left.Parent = body
		local scroll: ScrollingFrame = new("ScrollingFrame", {
			Name = "List",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 8,
			ScrollBarImageColor3 = C.ch28,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
				Components.padding(3, 16, 3, 3),
			},
			Parent = content,
		})
		for i, e in list do
			local a = e.a
			local busyNow = Party.isAdventurerBusy(view, a.uid)
			local cap = Training.levelCap(a, view, master)
			local atCap = a.level >= cap
			local isSel = a.uid == selected
			-- 行：カードの部品（D-395）。選んだ行は一段明るい木と金の縁
			local row = Components.skin("card", {
				name = "Row_" .. a.uid,
				size = UDim2.new(1, 0, 0, ROW_H),
				button = true,
				material = if isSel then "tab" else "card",
				grain = 0.55,
			}) :: TextButton
			row.LayoutOrder = i
			row.ZIndex = 7
			if isSel then
				Components.corner(9).Parent = row
				Components.stroke(C.selAmber, 3).Parent = row
			end
			row.Parent = scroll
			row.Activated:Connect(function()
				if selected ~= a.uid then
					selected = a.uid
					gained = nil
					render()
				end
			end)
			local pic, picFill = portraitBox(UDim2.fromOffset(ROW_PIC, ROW_PIC), 40, a)
			pic.AnchorPoint = Vector2.new(0, 0.5)
			pic.Position = UDim2.new(0, 10, 0.5, 0)
			pic.Parent = row
			if busyNow then
				-- 冒険中は薄く（押せる。選ぶと右の面とボタンの理由で分かる）
				picFill.BackgroundTransparency = 0.5
				local bust = picFill:FindFirstChild("Bust") :: ImageLabel?
				if bust then
					bust.ImageTransparency = 0.5
				end
			end
			local nameX = 10 + ROW_PIC + 16
			local rightW = if busyNow or atCap then 250 else 110 -- 右の Lv（と札）の幅
			local textColor = if busyNow then C.ch45 else C.inkLight
			local name = label(a.name, 24, textColor, Tokens.font.display)
			name.AutomaticSize = Enum.AutomaticSize.None
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.Position = UDim2.fromOffset(nameX, 12)
			name.Size = UDim2.new(1, -(nameX + rightW), 0, 32)
			name.ZIndex = 8
			name.Parent = row
			local job = label("", 19, if busyNow then C.ch45 else C.bronzeHi)
			job.AutomaticSize = Enum.AutomaticSize.None
			job.TextXAlignment = Enum.TextXAlignment.Left
			job.Position = UDim2.fromOffset(nameX, 46)
			job.Size = UDim2.new(1, -(nameX + rightW), 0, 26)
			job.ZIndex = 8
			Components.setParts(job, jobParts(a))
			job.Parent = row
			-- 右：Lv（いちばん右）と、上限・冒険中のときだけの札
			local rightSide: Frame = new("Frame", {
				Name = "Right",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -18, 0.5, 0),
				Size = UDim2.fromOffset(0, ROW_H),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				ZIndex = 8,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 14),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = row,
			})
			local tag = if busyNow
				then Components.chip("@cart_moving", Words.away, C.ch45)
				elseif atCap then Components.chip(Components.icon.check, Words.max, C.okGreen)
				else nil
			if tag then
				tag.LayoutOrder = 1
				tag.Parent = rightSide
			end
			local lv = label(Loc.lv(a.level), 26, if busyNow or atCap then C.ch45 else C.lvOrange, Tokens.font.number)
			lv.LayoutOrder = 2
			lv.ZIndex = 8
			lv.Parent = rightSide
			if isSel then
				selectedRowLv = lv
			end
		end
		task.defer(function()
			if scroll.Parent then
				scroll.CanvasPosition = Vector2.new(0, scrollY)
			end
		end)

		-------------------------------------------------------------------------
		-- 左下：練習場（トレーニング場）の帯。上げられる上限を書くのはここだけ
		local facRow = ExpandInfo.rows(view, master, { "trainingLevel" })[1]
		local fac = Training.facility(view, master)
		local strip, stripContent = Components.panel({
			size = UDim2.fromOffset(leftW, GROUNDS_H),
			position = UDim2.fromOffset(EDGE, bottom - GROUNDS_H),
			dark = true,
		})
		strip.Name = "TrainingGrounds"
		strip.Parent = body
		local pad = stripContent:FindFirstChildOfClass("UIPadding")
		if pad then
			pad.PaddingTop = UDim.new(0, 0)
			pad.PaddingBottom = UDim.new(0, 0)
			pad.PaddingLeft = UDim.new(0, 24) -- 枠（14）の内から 10（面の標準と同じ）
			pad.PaddingRight = UDim.new(0, 34) -- 四隅の鋲にボタンをかけない（枠との間を空ける）
		end
		-- 幅が狭い（1280 の画面で左の列 540）ので、印は付けず語と値の2行＋右に Upgrade（印なし）。
		-- 語は1つずつの札にする（つなげた文は自動翻訳で半分だけ訳されて崩れた：2026-12-17）
		local UP_W = 210
		local textW = math.max(leftW - 58 - UP_W - 24, 120)
		local lines: Frame = new("Frame", {
			Name = "Lines",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(textW, 64),
			BackgroundTransparency = 1,
			ZIndex = 8,
			[CHILDREN] = {
				new("UIListLayout", {
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = stripContent,
		})
		local function lineRow(order: number): Frame
			return new("Frame", {
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundTransparency = 1,
				LayoutOrder = order,
				ZIndex = 8,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = lines,
			})
		end
		local function piece(row: Frame, order: number, text: string, size: number, color: Color3, font: Font?)
			local t = label(text, size, color, font)
			t.LayoutOrder = order
			t.ZIndex = 8
			t.Parent = row
		end
		local row1 = lineRow(1)
		piece(row1, 1, Words.trainingGrounds, 22, C.inkLight, Tokens.font.display)
		piece(
			row1,
			2,
			string.rep("●", facRow.bought) .. string.rep("○", facRow.total - facRow.bought),
			18,
			C.bronzeHi,
			Tokens.font.number
		)
		local row2 = lineRow(2)
		piece(row2, 1, Words.maxLv .. " " .. fac.levelCap, 20, C.bronzeHi)
		piece(row2, 2, "·", 20, C.bronzeHi)
		piece(row2, 3, Loc.fmt(Words.xpEachGain, HubState.formatNumber(fac.expPerSession)) .. " XP", 20, C.bronzeHi)
		local up = Components.button({
			kind = if facRow.canBuy then "brown" else "disabled",
			width = UP_W,
			height = 52,
			label = Words.upgrade,
			cost = if facRow.step then HubState.formatNumber(facRow.step.gold) else nil,
			name = "UpgradeTraining",
			glyph = "X",
			reason = if facRow.canBuy then nil else ExpandInfo.blockReason(facRow, master),
			blocked = if facRow.canBuy
				then nil
				else { reason = Track.reasonOf(ExpandInfo.blockReason(facRow, master)), target = "expansion" }, -- 計測（D-390）
			onClick = function()
				if busy or not facRow.canBuy then
					return
				end
				local r = send({ type = "BuyExpansion", expansionId = facRow.id })
				if r and r.ok then
					Sfx.play("gold_spend") -- D-393
					Sfx.play("expand_buy")
				end
				render()
			end,
		})
		up.AnchorPoint = Vector2.new(1, 0.5)
		up.Position = UDim2.fromScale(1, 0.5)
		up.Parent = stripContent

		-------------------------------------------------------------------------
		-- 右：選んだ人（大きなバストアップ・Lv・XP の棒・能力と増えた分）
		local adv = if selected then view.adventurers[selected] else nil
		local heroH = bottom - ACTIONS_H - HINT_GAP - top
		local hero, heroContent = Components.panel({
			size = UDim2.fromOffset(RIGHT_W, heroH),
			position = UDim2.new(1, -EDGE, 0, top),
			anchor = Vector2.new(1, 0),
			dark = true,
		})
		hero.Name = "Selected"
		hero.Parent = body
		-- 余白は面の標準のまま（前は 16 に詰めていて、文字や札が枠にかかっていた）
		local reason: string? = nil
		if adv then
			local cap = Training.levelCap(adv, view, master)
			local atCap = adv.level >= cap
			-- 上の段：左に正方形のバストアップ、右に名前・職業・Lv・XP。下の段：能力（横いっぱい）。
			-- 低い画面（iPhone など）では面が低いので、バストアップの大きさを残りの高さで決める
			local statsH = STAT_H * 3 + 16
			local heroPic = math.clamp(heroH - HERO_PAD_V - 12 - statsH, HERO_PIC_MIN, HERO_PIC_MAX)
			local pic = portraitBox(UDim2.fromOffset(heroPic, heroPic), 100, adv)
			pic.Parent = heroContent
			local info: Frame = new("Frame", {
				Name = "Info",
				Position = UDim2.fromOffset(heroPic + 20, 0),
				Size = UDim2.new(1, -(heroPic + 20), 0, heroPic),
				BackgroundTransparency = 1,
				ZIndex = 7,
				[CHILDREN] = {
					new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
				},
				Parent = heroContent,
			})
			local nm = label(adv.name, 32, C.inkLight, Tokens.font.display)
			nm.AutomaticSize = Enum.AutomaticSize.None
			nm.Size = UDim2.new(1, 0, 0, 34)
			nm.TextXAlignment = Enum.TextXAlignment.Left
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.LayoutOrder = 1
			nm.ZIndex = 8
			nm.Parent = info
			local job = label("", 20, C.bronzeHi)
			Components.setParts(job, jobParts(adv))
			job.LayoutOrder = 2
			job.ZIndex = 8
			job.Parent = info
			-- Lv N ▶ N+1（上限なら Max の札）
			local lvLine: Frame = new("Frame", {
				Name = "Level",
				LayoutOrder = 4,
				Size = UDim2.new(1, 0, 0, 42),
				BackgroundTransparency = 1,
				ZIndex = 7,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Bottom,
						Padding = UDim.new(0, 14),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = info,
			})
			local lvText = label(Loc.lv(adv.level), 36, C.lvOrange, Tokens.font.number)
			lvText.LayoutOrder = 1
			lvText.ZIndex = 8
			lvText.Parent = lvLine
			local nextLv: TextLabel? = nil
			if atCap then
				local maxChip = Components.chip(Components.icon.check, Words.max, C.okGreen)
				maxChip.LayoutOrder = 2
				maxChip.Parent = lvLine
			else
				local n = label("▶ " .. (adv.level + 1), 28, C.okGreen, Tokens.font.number)
				n.LayoutOrder = 2
				n.ZIndex = 8
				n.Parent = lvLine
				nextLv = n
			end
			-- 次の Lv までの XP の棒と、その下に今の XP／必要な XP・1回の XP
			local need =
				Formulas.expToNext(adv.level, master.K, adv.rebirthCount, Formulas.jobExpMult(adv.jobId, master))
			local ratio = xpRatio(adv, cap)
			local fill = bar(info, 5, if anim then anim.ratio else ratio, 20)
			local xpRow, xpRight = splitRow(info, 6, 28)
			local xpText: TextLabel? = nil
			if not atCap then
				xpText = leftText(
					xpRow,
					Loc.fmt(Words.xpOf, HubState.formatNumber(adv.exp), HubState.formatNumber(need)),
					19,
					C.bronzeHi
				)
			end
			local each =
				label(Loc.fmt(Words.xpEachGain, HubState.formatNumber(Training.gain(adv, view, master))), 19, C.okGreen)
			each.ZIndex = 8
			each.Parent = xpRight
			-- 能力：HP を横いっぱいの1段目、STR・MAG・AGI・DEX を2列×2段（5つを3列にすると穴が空いて崩れて見える）。
			-- 値の右は、直前のレベルアップで増えた分（緑の +N。増えなければ暗い +0）。まだなら職業の伸びやすさ（▲：D-288）。
			-- 1レベルで増える量は「職業の基準値 ±」の抽選なので、上がる前に増える量は出さない（D-039・D-043）
			if anim and adv.level > anim.level then
				local d = TrainHold.gains(anim.level, anim.stats, adv.level, adv.baseStats)
				gained = if d then { uid = adv.uid, stats = d } else gained
			end
			local delta = if gained and gained.uid == adv.uid then gained.stats else nil
			local marks = HireCommon.growthMarks(adv.jobId)
			local statLabels: { [string]: { value: TextLabel, side: TextLabel } } = {}
			-- 能力の札：数字の下地はくぼんだ溝の部品（D-395）
			local function statCell(key: string, word: string): GuiObject
				local cell = Components.skin("well", { name = "Stat_" .. key, material = "well" })
				cell.ZIndex = 7
				local icon = label("@stat_" .. key, 22, STAT_COLOR[key] or C.inkLight, Tokens.font.number)
				icon.AnchorPoint = Vector2.new(0, 0.5)
				icon.Position = UDim2.new(0, 10, 0.5, 0)
				icon.ZIndex = 8
				icon.Parent = cell
				local w = label(word, 17, C.bronzeHi)
				w.AnchorPoint = Vector2.new(0, 0.5)
				w.Position = UDim2.new(0, 40, 0.5, 0)
				w.ZIndex = 8
				w.Parent = cell
				local to = adv.baseStats[key] or 0
				local value = label(tostring(to), 23, C.inkLight, Tokens.font.number)
				value.AnchorPoint = Vector2.new(0, 0.5)
				value.Position = UDim2.new(0, 84, 0.5, 0)
				value.ZIndex = 8
				value.Parent = cell
				local side: TextLabel
				if delta then
					local n = delta[key] or 0
					side = label("+" .. n, 19, if n > 0 then C.okGreen else C.ch45, Tokens.font.number)
					if anim and adv.level > anim.level and n > 0 then
						Motion.countUp(value, to - n, to, { float = false })
					end
				else
					side = label(
						string.rep(Components.plain(Components.icon.up), marks[key] or 0),
						13,
						C.bronzeHi,
						Tokens.font.number
					)
				end
				side.AnchorPoint = Vector2.new(1, 0.5)
				side.Position = UDim2.new(1, -10, 0.5, 0)
				side.ZIndex = 8
				side.Parent = cell
				statLabels[key] = { value = value, side = side }
				return cell
			end
			local words: { [string]: string } = {}
			for _, st in HireCommon.STATS do
				words[st.key] = st.label
			end
			local statsBlock: Frame = new("Frame", {
				Name = "StatsBlock",
				Position = UDim2.fromOffset(0, heroPic + 12),
				Size = UDim2.new(1, 0, 0, statsH),
				BackgroundTransparency = 1,
				ZIndex = 7,
				[CHILDREN] = {
					new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
				},
				Parent = heroContent,
			})
			-- 1段目：HP（横長）と、その右に能力の説明の入口（?）
			local hpRow: Frame = new("Frame", {
				Name = "HpRow",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, STAT_H),
				BackgroundTransparency = 1,
				ZIndex = 7,
				Parent = statsBlock,
			})
			local hp = statCell("hp", words.hp)
			hp.Size = UDim2.new(1, -52, 1, 0)
			hp.Parent = hpRow
			local help = StatHelp.button()
			help.AnchorPoint = Vector2.new(1, 0.5)
			help.Position = UDim2.new(1, 13, 0.5, 0) -- 見える丸（40）の右端を札の右端にそろえる（押せる広さ 66）
			help.Parent = hpRow
			local grid: Frame = new("Frame", {
				Name = "Stats",
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, STAT_H * 2 + 8),
				BackgroundTransparency = 1,
				[CHILDREN] = {
					new("UIGridLayout", {
						CellSize = UDim2.new(0.5, -4, 0, STAT_H),
						CellPadding = UDim2.fromOffset(8, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = statsBlock,
			})
			for i, key in { "str", "mag", "agi", "dex" } do
				local c = statCell(key, words[key])
				c.LayoutOrder = i
				c.Parent = grid
			end
			reason = blockReason(view, adv)

			-- 長押し中：1回ごとに、Lv・XP・能力・一覧の Lv・費用をその場で書き換える
			local uid = adv.uid
			live = function(start: Anim, prevLevel: number)
				local now = Session.view
				local a = now and now.adventurers[uid]
				if now == nil or a == nil or not fill.Parent then
					return
				end
				local nowCap = Training.levelCap(a, now, master)
				local r = xpRatio(a, nowCap)
				local leveled = a.level > prevLevel
				lvText.Text = Loc.lv(a.level)
				if selectedRowLv then
					selectedRowLv.Text = Loc.lv(a.level)
				end
				if nextLv then
					nextLv.Text = "▶ " .. (a.level + 1)
					nextLv.Visible = a.level < nowCap
				end
				if xpText then
					local needNow =
						Formulas.expToNext(a.level, master.K, a.rebirthCount, Formulas.jobExpMult(a.jobId, master))
					xpText.Text = Loc.fmt(Words.xpOf, HubState.formatNumber(a.exp), HubState.formatNumber(needNow))
					xpText.Visible = a.level < nowCap
				end
				if leveled then
					fill.Size = UDim2.new(0, 0, 1, -6) -- 次の Lv の棒は空から伸ばす
					Motion.bump(lvText, 0.25)
				end
				TweenService
					:Create(fill, TweenInfo.new(HOLD_STEP), { Size = UDim2.new(math.clamp(r, 0, 1), -6, 1, -6) })
					:Play()
				local d = TrainHold.gains(start.level, start.stats, a.level, a.baseStats)
				if d then
					gained = { uid = uid, stats = d }
					for key, l in statLabels do
						local n = d[key] or 0
						l.value.Text = tostring(a.baseStats[key] or 0)
						l.side.Text = "+" .. n
						l.side.TextSize = 19
						l.side.TextColor3 = if n > 0 then C.okGreen else C.ch45
					end
				end
				for _, b in trainButtons do
					Components.setCost(
						b.button,
						if b.ticket
							then tostring(Offer.tickets(now))
							else HubState.formatNumber(Training.sessionCost(a.level, master.K))
					)
				end
			end

			-- 押したあとの動き：棒が伸びる・「+N XP」・Lv が上がれば弾んで数え上がる（D-269）
			if anim then
				local function grow(to: number, t: number)
					TweenService:Create(
						fill,
						TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Size = UDim2.new(math.clamp(to, 0, 1), -6, 1, -6) }
					):Play()
				end
				task.defer(function()
					if not fill.Parent then
						return
					end
					if anim.gain > 0 then
						Motion.floatText(fill, Loc.fmt(Words.xpGain, HubState.formatNumber(anim.gain)), C.okGreen)
					end
					if adv.level > anim.level then
						grow(1, 0.2)
						task.delay(0.22, function()
							if fill.Parent then
								fill.Size = UDim2.new(0, 0, 1, -6)
								grow(ratio, 0.3)
							end
						end)
						Motion.countUp(lvText, anim.level, adv.level, { prefix = Loc.lvPrefix(), float = false })
						Motion.bump(lvText, 0.25)
					else
						grow(ratio, 0.3)
					end
				end)
			end
		end

		-------------------------------------------------------------------------
		-- 右下：Back と Train（1回の費用を出すのはここだけ）
		-- トレーニングチケットがあれば、ゴールドの Train とチケットの Train の2つを並べて選べる。
		-- ゴールドが足りないときはチケットの Train だけ（D-458 ④）
		local actions = Screen.actionRow(body)
		-- ボタン同士の間はしっかり空ける（D-460）
		local actionsLayout = actions:FindFirstChildOfClass("UIListLayout")
		if actionsLayout then
			actionsLayout.Padding = UDim.new(0, ACTION_GAP)
		end
		local cost = if adv then Training.sessionCost(adv.level, master.K) else 0
		local tickets = Offer.tickets(view)
		local goldShort = view.gold < cost
		local showTicket = adv ~= nil and tickets > 0
		local showGold = not (showTicket and goldShort)

		-- Train のボタン1つ（押すと1回、長押しで連続。useTicket ならチケットで払う）
		local function trainButton(useTicket: boolean, width: number, order: number)
			local can = adv ~= nil and reason == nil and (useTicket or not goldShort)
			local btn = Components.button({
				kind = if can then "gold" else "disabled",
				width = width,
				icon = "@train",
				label = Words.train,
				cost = if useTicket then tostring(tickets) else HubState.formatNumber(cost),
				costIcon = if useTicket then Art.item(Training.TICKET) else nil,
				name = if useTicket then "TrainTicket" else "Train",
				glyph = if useTicket then "Y" else "A",
				reason = reason,
				blocked = if reason then { reason = Track.reasonOf(reason), target = "train" } else nil, -- 計測（D-390）
				onClick = function()
					if held then
						held = false -- 長押しのあとの指離れは1回に数えない
						return
					end
					if not busy and can and adv then
						local before = snapshot(adv)
						local r = send({ type = "Train", adventurerUid = adv.uid, sessions = 1, useTicket = useTicket })
						if r and r.ok then
							Sfx.play("gold_spend") -- D-393
						end
						render(if r and r.ok then before else nil)
					end
				end,
			})
			btn.LayoutOrder = order
			btn.Parent = actions
			table.insert(trainButtons, { button = btn, ticket = useTicket })
			-- 長押し：約0.5秒で連続に入り、1回ずつ送る（ゴールドかチケット・上限・指を離すまで。Lv では止めない）
			local face = btn:FindFirstChild("Face") :: TextButton?
			if face and can and adv then
				local uid = adv.uid
				face.InputBegan:Connect(function(input)
					local t = input.UserInputType
					if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
						return
					end
					holding = true
					task.delay(HOLD_START, function()
						if not holding then
							return
						end
						held = true
						local before = snapshot(adv)
						local sent = 0
						local level = before.level
						while holding do
							local r = send({ type = "Train", adventurerUid = uid, sessions = 1, useTicket = useTicket })
							if not (r and r.ok) then
								holding = false
								break
							end
							sent += 1
							local v = Session.view
							local a = v and v.adventurers[uid]
							if live then
								live(before, level)
							end
							level = if a then a.level else level
							Sfx.play("gold_spend") -- D-393（続けて鳴るときは Sounds の gap で間引く）
							task.wait(HOLD_STEP)
						end
						-- 数字は長押し中に上げ終わっているので、合計の「+N XP」だけを浮かべる（はじめから数え直さない）
						local v = Session.view
						local a = v and v.adventurers[uid]
						if sent > 0 and a then
							local after = snapshot(a)
							after.gain = before.gain * sent
							render(after)
						else
							render()
						end
					end)
				end)
				face.InputEnded:Connect(function(input)
					local t = input.UserInputType
					if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
						holding = false
					end
				end)
			end
		end

		local both = showTicket and showGold
		if showTicket then
			trainButton(true, if both then 290 else 340, 2)
		end
		if showGold then
			trainButton(false, if both then 310 else 340, 3)
		end
		if reason == Words.reason.notEnoughGold then
			-- ゴールドが足りない瞬間の入口：トレーニングチケット（D-458 ③⑥）
			local offer = Offer.button(Training.TICKET)
			if offer then
				offer.LayoutOrder = 1
				offer.Parent = actions
				Offer.window(Training.TICKET)
			end
		end
		-- 「Hold to repeat」は Train の真上に、面とボタンの間の余白に置く
		local hint = label(Words.holdToRepeat, 19, C.bronzeHi)
		hint.AnchorPoint = Vector2.new(0.5, 0.5)
		hint.Position = UDim2.new(1, -EDGE - (if both then 155 else 170), 0, bottom - ACTIONS_H - HINT_GAP / 2)
		hint.Parent = body
	end

	render()
	local conn = Session.changed:connect(function()
		if not busy and not holding then
			render()
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
			holding = false
		end,
	}
end

Nav.register("GuildTraining", build)

return {}
