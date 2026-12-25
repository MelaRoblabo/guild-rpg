--!strict
-- S-41 冒険者の詳細（D-024・D-217・D-218・D-220・D-231 ①⑪・D-232 ⑦）。問い＝「この人をどう強くする？」
--   雇用 S-21c/d/e と同じ配置：左に肖像、右に能力の面（題の札＝名前）。
--   - 能力の列（アイコン＋STR などの表記＋伸びやすさ▲＋棒＋数字）。攻撃に使う能力と HP は太い棒。上に XP の細い棒。
--     下の暗いくぼみ＝攻撃力・物理防御・魔法防御。右の列＝装備3枠（押すと S-42。もっと良い品があれば緑の▲）とギフト（空きは点線）。
--   - 肖像の右上＝保護のピン（D-217）。肖像の下の段＝転職ポーション（個数）・解雇（改名・見た目変更は D-324 で廃止）。
--   - メイン（金）＝トレーニング1回（費用つき。Training のページ S-23 への近道：D-326 ③）。押し続けると約0.5秒で連続に入り、
--     ゴールド・上限・指を離すまで続く。押せないときは理由を1行（Training のページと同じ語）。
--     Lv が上がっても止めない（D-231 ⑪・D-232 ⑦）。上限 Lv なら Rebirth（語あり）→ S-43a。
--   - 探索中は装備・転職・解雇・メインを押せない色にし、メインの左に理由の札（パーティのリーダーの顔と状態：D-288）。
--   - 確認は解雇だけ（D-231 ①）。転職は押したらすぐ。

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Growth = require("@game/ReplicatedStorage/Core/Growth")
local JobChange = require("@game/ReplicatedStorage/Core/JobChange")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Training = require("@game/ReplicatedStorage/Core/Training")
local AdvCommon = require("./AdvCommon")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local HireCommon = require("../hire/HireCommon")
local HubState = require("../../hub/HubState")
local JobChangeCommon = require("../jobchange/JobChangeCommon")
local Motion = require("../../ui/Motion")
local PowerUp = require("../../ui/PowerUp")
local Nav = require("../../ui/Nav")
local RebirthCommon = require("../rebirth/RebirthCommon")
local Rich = require("../../ui/Rich")
local Root = require("../../ui/Root")
local Roster = require("../../adventurers/Roster")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local Offer = require("../../shop/Offer")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local I = AdvCommon.icon
local new = Create.new
local CHILDREN = Create.Children

-- 長押しの時間（仮。D-232 ⑦：値は M8-FX でマスターデータへ移す）
local HOLD_START = 0.5
local HOLD_STEP = 0.15

-- 札は質感の部品の丸札（D-395。既定は押せない札の tag、数字の下地は well）。2つ目の戻り値は中身を並べる列
local function pill(
	icon: string,
	text: string | { string },
	size: number,
	iconColor: Color3?,
	material: string?
): (Frame, Frame)
	return WarehouseCommon.pill(icon, text, size, iconColor, material or "tag")
end

local function vlist(parent: GuiObject, gap: number)
	new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder, Parent = parent })
end

-- 重ねる面（羊皮紙。右上の ×）
local function sheet(parent: Frame, name: string, size: UDim2, onClose: () -> ()): Frame
	local scrim: TextButton = new("TextButton", {
		Name = name .. "Scrim",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.scrim,
		BackgroundTransparency = Tokens.transparency.scrim,
		ZIndex = 30,
		Parent = parent,
	})
	local panel, content = Components.panel({
		size = size,
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
	})
	panel.Name = name
	panel.Parent = scrim
	local close = Components.closeButton(onClose)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 40
	close.Parent = panel
	return content
end

local jobAbility = JobChangeCommon.ability
local keepText = JobChangeCommon.keepText

local function build(params: any?, api: Nav.Api): Nav.Built
	local uid = (params :: any).uid
	local band = Root.bandBottom()
	local frame, showBelow = Screen.mapScene("AdvDetail") -- 背景は一覧と同じ、ギルドの街を映した 3D マップ（D-365）
	Screen.closeTopRight(frame, api.close)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local overlay: "job" | "dismiss" | nil = nil
	local busy = false
	local holding = false
	local held = false
	-- トレーニングの前の能力（次に描くとき、上がった数字をカウントアップして「+4」を浮かべる：D-269 ③）
	local trainedFrom: { [string]: number }? = nil
	local function markTrain()
		local v = Session.view
		local a = v and v.adventurers[uid]
		if trainedFrom == nil and a then
			trainedFrom = table.clone(a.baseStats)
		end
	end
	local shownPower: number? = nil -- 前に描いた戦力（D-500）
	local shownGear: { [string]: string }? = nil -- 前に描いた装備（付け替わった枠だけ、はまる動きを見せる）
	local stale = false -- 上に別の画面が開いた（戻ったら描き直す）
	local entered = false -- 開く動きは1回だけ（操作のたびに作り直すため）
	local trainedLive = false -- 長押しで上げた（数字は上げ終わっているので、数え直さず「+4」だけを浮かべる）
	local actor: Rich.Actor? = nil -- 人物のカード
	local render: () -> ()
	-- 長押し中の書き換え（render が作り、作り直すたびに替わる）：部品を作り直さず、今の状態の数字だけを入れる
	local live: (() -> ())? = nil

	local function send(cmd: any): any?
		busy = true
		local r = Session.sendAndWait(cmd)
		busy = false
		return r
	end

	render = function()
		if actor then
			actor.detach() -- 人物のカードは作り直さず、新しい窓へ付け替える
		end
		body:ClearAllChildren()
		live = nil
		local trainButtons: { { button: GuiObject, ticket: boolean } } = {}
		local view = Session.view
		if view == nil then
			return
		end
		local adv = view.adventurers[uid]
		if adv == nil then
			api.close() -- 解雇したあと
			return
		end
		local job = master.jobs[adv.jobId]
		local exploring = Party.isAdventurerBusy(view, uid)
		local snap = Game.query.snapshot(view, uid, master)

		-- 左：肖像（仮）と保護のピン、下の段の道具
		local portrait = HireCommon.portrait(body, adv)
		local lineColor = JobChangeCommon.LINE_COLORS[if job then job.line else "warrior"]
		-- カードの格：転生の回数。ユニークはいつも虹の箔が付く
		actor = Rich.card(
			portrait,
			adv.appearanceId,
			if lineColor then lineColor.tint else C.bronzeHi,
			{ grade = adv.rebirthCount or 0, foil = adv.uniqueId ~= nil },
			actor
		)
		-- 保護のピン（D-217）。語を添える（D-245）
		-- 押せる丸札の部品（保護中は金：D-395）。語は子の文字（ボタン自身の文字は下地に隠れるため）
		local pin: TextButton = new("TextButton", {
			Name = "Pin",
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 12),
			Size = UDim2.fromOffset(0, 66),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 9,
			[CHILDREN] = { Components.padding(0, 18, 0, 16) },
			Parent = portrait,
		})
		local pinText = Components.text({
			text = "",
			size = 21,
			color = if adv.locked then C.inkDark else C.inkLight,
			font = Tokens.font.display,
		})
		pinText.Size = UDim2.fromOffset(0, 66)
		pinText.ZIndex = 2
		pinText.Parent = pin
		Components.setParts(pinText, { I.pin, if adv.locked then Words.locked else Words.lock })
		Components.backdrop(pin, "pill", { material = if adv.locked then "on" else "tab" })
		pin.Activated:Connect(function()
			if not busy then
				send({ type = "SetLock", uid = uid, locked = not adv.locked })
				render()
			end
		end)
		-- 道具：アイコン＋語の2列（D-245。アイコンだけの小さな丸から大きさを変えた）
		-- 肖像の絵にかからないよう、肖像の枠の下に1列で並べる（D-269 ②）
		local tools: Frame = new("Frame", {
			Name = "Tools",
			Position = UDim2.fromOffset(
				40,
				Root.bandBottom() + 16 + Screen.fitAboveActions(Root.bandBottom() + 16, 486) + 8
			), -- 肖像の枠の高さ（HireCommon.portrait）の下
			Size = UDim2.fromOffset(460, 70),
			BackgroundTransparency = 1,
			ZIndex = 9,
			[CHILDREN] = {
				new("UIGridLayout", {
					CellSize = UDim2.new(0.5, -4, 0, 66), -- 転職・解雇の2つ（改名・見た目変更は D-324 で廃止）
					CellPadding = UDim2.fromOffset(8, 0),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = body,
		})
		local function tool(
			order: number,
			name: string,
			icon: string,
			word: string,
			count: number?,
			enabled: boolean,
			onClick: () -> ()
		)
			-- 押せる茶の丸札の部品（押せないときは押せない札の色：D-395）。語は子の文字
			local b: TextButton = new("TextButton", {
				Name = name,
				LayoutOrder = order,
				Text = "",
				AutoButtonColor = false,
				Active = enabled,
				BackgroundTransparency = 1,
				ZIndex = 10,
				Parent = tools,
			})
			Components.backdrop(b, "pill", { material = if enabled then "tab" else "tag", height = 66 })
			local bt = Components.text({ text = "", size = 21, color = C.inkLight, font = Tokens.font.display })
			bt.AutomaticSize = Enum.AutomaticSize.None
			bt.Size = UDim2.fromScale(1, 1)
			bt.TextTransparency = if enabled then 0 else 0.5
			bt.ZIndex = 2
			bt.Parent = b
			Components.setParts(bt, { icon, word })
			if count then
				local c = pill("", tostring(count), 21)
				c.AnchorPoint = Vector2.new(1, 1)
				c.Position = UDim2.new(1, 8, 1, 8)
				c.ZIndex = 11
				c.Parent = b
			end
			if enabled then
				b.Activated:Connect(onClick)
			end
		end
		local items = view.items or {}
		local jobPotions = 0
		for _, row in master.raw.Items do
			if row.kind == "potion_job" then
				jobPotions += items[row.id] or 0
			end
		end
		tool(1, "JobPotion", I.jobPotion, Words.jobChange, jobPotions, not exploring and jobPotions > 0, function()
			overlay = "job"
			render()
		end)
		tool(2, "Dismiss", I.dismiss, Words.dismiss, nil, not exploring and not adv.locked, function()
			overlay = "dismiss"
			render()
		end)

		-- 右：能力の面（題の札＝名前、右に職業・転生・Lv の札）
		local panel, content = Components.panel({
			size = UDim2.fromOffset(700, Screen.fitAboveActions(band + 44, 448)),
			position = UDim2.new(1, -40, 0, band + 44),
			anchor = Vector2.new(1, 0),
			title = adv.name,
		})
		panel.Name = "Stats"
		panel.Parent = body
		Rich.rim(panel)
		-- 札は1枚：職業・転生・Lv・戦力（D-500）。戦力が変わった分は札の上に浮かべる
		local tags: Frame
		local function putTags(level: number, now: any, float: boolean)
			local value = Power.member(now, master.K)
			local parts = { if job then Loc.jobName(job) else adv.jobId }
			if (adv.rebirthCount or 0) > 0 then
				table.insert(parts, I.rebirth)
				table.insert(parts, tostring(adv.rebirthCount))
			end
			table.insert(parts, Loc.lv(level))
			table.insert(parts, Words.power)
			table.insert(parts, HubState.formatNumber(value))
			tags = Components.chip(
				if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
				parts,
				C.inkLight
			)
			tags.Name = "Tags"
			tags.AnchorPoint = Vector2.new(1, 0.5)
			tags.Position = UDim2.new(1, -76, 0, 0) -- 閉じる×にくっつかないよう
			tags.ZIndex = 8
			tags.Parent = panel
			-- 名前の札に重なるときだけ、入る大きさまで縮める（長い職業名・大きい Lv・ほかの言語）
			local plaque = panel:FindFirstChild("TitlePlaque", true) :: GuiObject?
			local scale = new("UIScale", { Parent = tags }) :: UIScale
			local chip = tags
			local function fit()
				if plaque == nil or chip.Parent == nil or chip.AbsoluteSize.X <= 0 then
					return
				end
				local natural = chip.AbsoluteSize.X / scale.Scale
				local right = chip.AbsolutePosition.X + chip.AbsoluteSize.X
				local room = right - (plaque.AbsolutePosition.X + plaque.AbsoluteSize.X) - 10
				local want = math.clamp(room / natural, 0.7, 1)
				if math.abs(want - scale.Scale) > 0.005 then
					scale.Scale = want
				end
			end
			chip:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			task.defer(fit)
			local from = shownPower
			shownPower = value
			if float and from and from ~= value then
				local at = tags
				task.defer(function()
					if at.Parent then
						PowerUp.float(at, value - from)
						if value > from then
							-- 札の戦力の数字が駆け上がる
							local goal = HubState.formatNumber(value)
							for _, d in at:GetDescendants() do
								if d:IsA("TextLabel") and d.Text == goal then
									Motion.countUp(d, from, value, { float = false, format = HubState.formatNumber })
									break
								end
							end
						end
					end
				end)
			end
		end
		local powerBefore = shownPower
		putTags(adv.level, snap, true)
		local leftCol: Frame = new("Frame", {
			Name = "Left",
			Size = UDim2.new(0, 360, 1, 0),
			BackgroundTransparency = 1,
			Parent = content,
		})
		vlist(leftCol, 6)
		-- XP の細い棒
		local need = Game.query.expToNext(adv.level, master, adv.rebirthCount, adv.jobId)
		local xpRow: Frame = new("Frame", {
			Name = "XP",
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			Parent = leftCol,
		})
		local xpLabel = Components.text({ text = "XP", size = 21, color = C.inkDark, font = Tokens.font.number })
		xpLabel.Parent = xpRow
		local track: Frame = new("Frame", {
			Name = "Track",
			Position = UDim2.fromOffset(44, 4),
			Size = UDim2.new(1, -48, 0, 18),
			BackgroundColor3 = C.barTrack,
			[CHILDREN] = { Components.corner(9) },
			Parent = xpRow,
		})
		local xpFill: Frame = new("Frame", {
			Name = "Fill",
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(
				if adv.level >= adv.levelCap then 1 else math.clamp((adv.exp or 0) / math.max(1, need), 0, 1),
				-4,
				1,
				-4
			),
			BackgroundColor3 = C.barFill,
			[CHILDREN] = { Components.corner(7) },
			Parent = track,
		})
		-- 能力の列（素の能力。雇用・転生と同じ並び）
		local marks = HireCommon.growthMarks(adv.jobId)
		local attack = HireCommon.attackStat(adv.jobId)
		-- ▲ の列の見出し（D-288：▲ だけでは伸びやすさと分からなかった）。XP の棒の下・能力の行の上
		local growthHead = Components.statHeader(Words.growth)
		growthHead.LayoutOrder = 2
		growthHead.Parent = leftCol
		local statLabels: { [string]: { num: TextLabel, row: Frame } } = {}
		for i, s in HireCommon.STATS do
			local r = Components.statRow({
				stat = s.key,
				label = s.label,
				value = adv.baseStats[s.key],
				min = 0,
				max = Roster.statMax(adv, s.key, master),
				big = s.key == attack or s.key == "hp",
				marks = marks[s.key],
			})
			r.LayoutOrder = 2 + i
			r.Size = UDim2.new(1, 0, 0, 46) -- Growth の見出しが入るように 50 → 46（D-288）
			r.Parent = leftCol
			-- トレーニングで上がった数字はカウントアップ（D-269 ③）
			local from = trainedFrom and trainedFrom[s.key]
			local to = adv.baseStats[s.key]
			for _, d in r:GetDescendants() do
				if d:IsA("TextLabel") and d.Text == tostring(to) and d.ZIndex == 4 then
					statLabels[s.key] = { num = d, row = r }
					if from and from ~= to then
						if trainedLive then
							Motion.floatText(d, "+" .. (to - from), C.up)
						else
							Motion.countUp(d, from, to)
						end
					end
					break
				end
			end
		end
		trainedFrom, trainedLive = nil, false
		-- 攻撃力・物理防御・魔法防御（実効）
		local wells: Frame = new("Frame", {
			Name = "Wells",
			LayoutOrder = 10,
			Size = UDim2.new(1, 0, 0, 56),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = leftCol,
		})
		-- 数字の下地はくぼみの部品（D-395）
		local wellPills: { Frame } = {}
		local function putWells(now: any)
			for _, w in wellPills do
				w:Destroy()
			end
			local a = pill(I.attack, tostring(now.atk), 30, C.statStrDark, "well")
			local p = pill(I.pdef, tostring(now.pdef), 25, nil, "well")
			local m = pill(I.mdef, tostring(now.mdef), 25, C.statMagDark, "well")
			wellPills = { a, p, m }
			for i, w in wellPills do
				w.LayoutOrder = i
				w.Parent = wells
			end
		end
		putWells(snap)
		-- 長押し中：1回ごとに、Lv・XP・能力・攻撃力など・費用をその場で書き換える
		local shownLevel = adv.level
		live = function()
			local now = Session.view
			local a = now and now.adventurers[uid]
			if now == nil or a == nil or not panel.Parent then
				return
			end
			local needNow = Game.query.expToNext(a.level, master, a.rebirthCount, a.jobId)
			local r = if a.level >= a.levelCap then 1 else math.clamp((a.exp or 0) / math.max(1, needNow), 0, 1)
			xpFill.Size = UDim2.new(r, -4, 1, -4)
			for _, b in trainButtons do
				Components.setCost(
					b.button,
					if b.ticket
						then tostring(Offer.tickets(now))
						else HubState.formatNumber(Training.sessionCost(a.level, master.K))
				)
			end
			if a.level == shownLevel then
				return
			end
			shownLevel = a.level
			tags:Destroy()
			local snapNow = Game.query.snapshot(now, uid, master)
			putTags(a.level, snapNow, false)
			putWells(snapNow)
			for key, l in statLabels do
				local v = a.baseStats[key]
				l.num.Text = tostring(v)
				local track2 = l.row:FindFirstChild("Bar")
				local f = track2 and track2:FindFirstChild("Fill") :: Frame?
				if f then
					f.Size = UDim2.new(math.clamp(v / math.max(1, Roster.statMax(a, key, master)), 0, 1), -4, 1, -4)
				end
			end
		end
		-- 上位ジョブの特殊能力の札。肖像の枠の左下（能力の面は攻撃力の数字で幅が埋まるため）。押すと説明の1行（D-452・D-264）
		local abName, abDesc = jobAbility(job)
		if abName and abDesc then
			local ac = pill("@special", abName, 23, C.upDark)
			keepText(ac, abName)
			ac.Name = "Ability"
			ac.AnchorPoint = Vector2.new(0, 1)
			ac.Position = UDim2.new(0, 14, 1, -14)
			ac.ZIndex = 9
			ac.Parent = portrait
			local hit: TextButton = new("TextButton", {
				Name = "Hit",
				Text = "",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 20,
				Parent = ac,
			})
			local why = abDesc
			hit.Activated:Connect(function()
				Motion.reason(ac, why)
			end)
		end

		-- 右の列：装備3枠とギフト
		local rightCol: Frame = new("Frame", {
			Name = "Right",
			Position = UDim2.fromOffset(374, 0),
			Size = UDim2.new(1, -374, 1, 0),
			BackgroundTransparency = 1,
			Parent = content,
		})
		vlist(rightCol, 12) -- 装備の行どうしがくっついて見えないよう 8 → 12
		-- もっと良い装備（自動装備と同じ計算：D-501）
		local better = AutoEquip.choose(view, adv, AutoEquip.stock(view, master), {}, master)
		local wellsOf: { GuiObject } = {}
		local gearNow: { [string]: string } = {}
		for i, slot in { "weapon", "armor", "sub" } do
			local itemUid = adv.equipment and adv.equipment[slot]
			local item = if itemUid then view.equipment[itemUid] else nil
			-- 装備の枠の行はカードの部品（探索中は面を薄く）、品の絵はくぼみの部品（D-395）。
			-- エンチャントのランクは面の色（D-316）、レアリティは細い輪で残す
			local b = Components.skin("card", {
				name = "Slot_" .. slot,
				button = true,
				size = UDim2.new(1, 0, 0, 78),
				material = "card",
				grain = 0.55,
				fillTransparency = if exploring then 0.4 else 0,
			}) :: TextButton
			b.LayoutOrder = i
			b.Active = not exploring
			b.Parent = rightCol
			local well, wellFill = ChestCommon.equipWell(item, {
				name = "Icon",
				position = UDim2.fromOffset(6, 6),
				size = UDim2.fromOffset(66, 66),
			})
			well.ZIndex = 3
			well.Parent = b
			table.insert(wellsOf, well)
			gearNow[slot] = itemUid or ""
			if entered and itemUid and shownGear and shownGear[slot] ~= itemUid then
				Rich.seat(well, 0.05 * i, true) -- 付け替わった装備がはまる
			end
			local ic = Components.text({
				text = I[slot],
				size = 34,
				color = if item then C.inkLight else C.ch45,
				font = Tokens.font.number,
			})
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.ZIndex = 3
			ic.Parent = well
			if Art.put(wellFill, Art.equip(item), { inset = 4 }) then
				ic.Visible = false -- 付けている品の絵（D-254）
			end
			if item then
				if item.grade > 0 then
					local g = Components.text({
						text = "+" .. item.grade,
						size = 21,
						color = C.numHi,
						font = Tokens.font.number,
						stroke = true,
					})
					g.AnchorPoint = Vector2.new(1, 1)
					g.Position = UDim2.new(1, -2, 1, 0)
					g.ZIndex = 4
					g.Parent = well
				end
				local vals: Frame = new("Frame", {
					Name = "Values",
					Position = UDim2.fromOffset(84, 0),
					Size = UDim2.new(1, -92, 1, 0),
					BackgroundTransparency = 1,
					ZIndex = 3,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							Padding = UDim.new(0, 8),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = b,
				})
				for k, v in WarehouseCommon.values(item) do
					if v.icon ~= WarehouseCommon.icon.modifier then
						local pv = pill(v.icon, v.text, 23)
						pv.LayoutOrder = k
						pv.Parent = vals
					end
				end
			end
			if better[slot] then
				local up = Components.text({ text = I.up, size = 21, color = C.inkDark, font = Tokens.font.number })
				up.Name = "Better"
				up.AnchorPoint = Vector2.new(0.5, 0.5)
				up.Position = UDim2.new(1, -4, 0, 4)
				up.Size = UDim2.fromOffset(32, 32)
				up.AutomaticSize = Enum.AutomaticSize.None
				up.BackgroundTransparency = 0
				up.BackgroundColor3 = C.okGreen
				up.ZIndex = 5
				new("UICorner", { CornerRadius = UDim.new(0, 16), Parent = up })
				up.Parent = b
			end
			if not exploring then
				b.Activated:Connect(function()
					api.open("EquipSelect", { uid = uid, slot = slot })
				end)
			end
		end
		-- ギフト（最大 giftMax。空きは点線＝転生で増える：D-024）。押すと効果を1行の吹き出しで出す（D-315）
		-- 台はくぼみの部品（D-395）。並べる枠には下地を敷けないので、外の枠（下地）と中の格子（Grid）に分ける
		local giftsBox = Components.skin("well", {
			name = "Gifts",
			size = UDim2.new(1, 0, 0, 96), -- 装備の行の間を広げたぶん 108 → 96
			material = "well",
		})
		giftsBox.LayoutOrder = 4
		giftsBox.Parent = rightCol
		local gifts: Frame = new("Frame", {
			Name = "Grid",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			[CHILDREN] = {
				Components.padding(6, 8, 6, 8),
				new("UIGridLayout", {
					CellSize = UDim2.new(0.5, -3, 0, 39),
					CellPadding = UDim2.fromOffset(6, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = giftsBox,
		})
		for k = 1, master.K.giftMax do
			local g = adv.giftIds[k]
			if g then
				local gift = master.gifts[g]
				local cell: TextButton = new("TextButton", {
					Name = "Gift" .. k,
					Text = "",
					AutoButtonColor = false,
					LayoutOrder = k,
					BackgroundTransparency = 1,
					Parent = gifts,
				})
				local t = pill("", if gift then gift.nameEn else g, 21) -- 名前の文字だけ（メダルの絵は出さない：D-316）
				t.Parent = cell
				cell.Activated:Connect(function()
					if gift and gift.descEn then
						Motion.reason(cell, gift.descEn) -- 効果の1行（D-315。文言は Gifts.descEn）
					end
				end)
			else
				-- 空き（転生で増える）は点線の枠のまま（くぼみの台の上の空きの印：D-024）
				new("Frame", {
					Name = "Empty" .. k,
					LayoutOrder = k,
					BackgroundTransparency = 1,
					[CHILDREN] = { Components.corner(22), Components.stroke(C.ch45, 2) },
					Parent = gifts,
				})
			end
		end

		-- 右下：メイン（トレーニング／Rebirth）と、探索中なら理由の札
		local actions = Screen.actionRow(body)
		if exploring then
			local why, whyRow = pill("", AdvCommon.partyBadge(view, uid) or "", 25)
			-- 札の左にパーティのリーダーの顔（番号ではなく顔：D-288）。札の中の列に入れる（D-395）
			local leaderFace = AdvCommon.partyIcon(view, uid, 34)
			if leaderFace then
				leaderFace.LayoutOrder = 0
				leaderFace.Parent = whyRow
			end
			why.LayoutOrder = 1
			why.Parent = actions
		end
		-- 自動装備（D-501）：戦力が一番上がる装備をまとめて付ける。上がる品がなくても押せて理由を出す
		if not exploring then
			local can = next(better) ~= nil
			local auto = Components.button({
				kind = if can then "brown" else "disabled",
				width = 200,
				height = 66,
				icon = "@auto_equip",
				label = Words.autoEquip,
				name = "AutoEquip",
				glyph = "X",
				rich = true,
				reason = Words.reason.noBetterGear,
				onClick = function()
					if can and not busy then
						local before = Power.adventurer(view, adv, master)
						local r = send({ type = "AutoEquip", adventurerUid = uid })
						if r and r.ok then
							PowerUp.sound(
								Power.adventurer(Session.view, Session.view.adventurers[uid], master) - before
							)
						end
						render()
					end
				end,
			})
			auto.LayoutOrder = 0
			auto.Parent = actions
		end
		-- 控えの人（どのパーティにもいない）には Add to Party（D-265 ⑤）。空き枠があれば先に入れ（D-283 と同じ）、なければ編成の面がその人を控えの先頭で光らせて開く。
		-- 全員が冒険中なら灰色で、押すと理由を出す（D-265 ②）
		if Party.find(view, uid) == nil then
			local target: number? = nil
			for _, pt in view.parties do
				if not Party.isBusy(view, pt.index) then
					target = pt.index
					break
				end
			end
			local addBtn = Components.button({
				kind = if target then "brown" else "disabled",
				width = 240,
				height = 66,
				icon = I.party,
				label = Words.addToParty,
				name = "AddToParty",
				glyph = "X",
				rich = true,
				reason = Words.reason.partyOut,
				onClick = function()
					if target == nil then
						return
					end
					-- 雇用と同じく、待機中のパーティの空き枠に先に入れる（D-283）。入れたら Auto Equip してその編成の面へ
					local into, slot = HireCommon.openSlot(Session.view)
					if into and slot then
						local r = Session.sendAndWait({
							type = "SetPartySlot",
							partyIndex = into,
							slot = slot,
							adventurerUid = uid,
						})
						if r and r.ok then
							local v2 = Session.view
							if v2 and #AutoEquip.plan(v2, into, master, uid) > 0 then
								local before = Power.party(v2, into, master)
								local e = Session.sendAndWait({
									type = "AutoEquip",
									partyIndex = into,
									adventurerUid = uid,
								})
								if e and e.ok then
									PowerUp.sound(Power.party(Session.view, into, master) - before)
								end
							end
							api.open("PartyMenu", { partyIndex = into })
							return
						end
					end
					-- 空き枠がない：編成の面でその人を控えの先頭で光らせる（D-265 ⑤）
					api.open("PartyMenu", { partyIndex = target, newcomer = uid })
				end,
			})
			addBtn.LayoutOrder = 1
			addBtn.Parent = actions
		end
		local atCap = adv.level >= adv.levelCap
		if atCap then
			local cost = RebirthCommon.cost(adv)
			local main = Components.button({
				kind = if exploring then "disabled" else "gold",
				width = 320,
				icon = RebirthCommon.icon.rebirth, -- 転生の面と同じ（D-245：アイコン＋語）
				label = "Rebirth",
				cost = HubState.formatNumber(cost),
				name = "Rebirth",
				glyph = "A",
				rich = true,
				onClick = function()
					local id, prm = RebirthCommon.entry(view, uid)
					api.open(id, prm)
				end,
			})
			main.LayoutOrder = 2
			main.Parent = actions
			-- 転生できる「!」（一覧と同じ赤い印）
			new("TextLabel", {
				Name = "Notice",
				Text = "!",
				TextSize = 23,
				FontFace = Tokens.font.number,
				TextColor3 = C.inkWhite,
				BackgroundColor3 = C.notice,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -6, 0, 6),
				Size = UDim2.fromOffset(32, 32),
				ZIndex = 5,
				[CHILDREN] = { Components.corner(16) },
				Parent = main,
			})
		else
			local cost = Training.sessionCost(adv.level, master.K)
			local cap = Training.levelCap(adv, view, master)
			local tickets = Offer.tickets(view)
			local goldShort = view.gold < cost
			-- 押せない理由（Training のページと同じ語：D-326 ③・D-264 ②）
			local why = if exploring
				then Words.reason.trainAway
				elseif adv.level >= cap then Loc.fmt(
					if adv.levelCap <= Training.facility(view, master).levelCap
						then Words.reason.trainCap
						else Words.reason.trainMax,
					cap
				)
				elseif goldShort and tickets <= 0 then Words.reason.notEnoughGold
				else nil
			-- トレーニングチケットがあれば、ゴールドの Train とチケットの Train を並べて選べる。
			-- ゴールドが足りないときはチケットの Train だけ（D-458 ④）
			local showTicket = tickets > 0
			local showGold = not (showTicket and goldShort)
			local both = showTicket and showGold

			-- Train のボタン1つ（押すと1回、長押しで連続。useTicket ならチケットで払う）
			local function trainButton(useTicket: boolean, width: number, order: number)
				local can = why == nil and (useTicket or not goldShort)
				local btn = Components.button({
					kind = if can then "gold" else "disabled",
					width = width,
					icon = I.train,
					label = Words.train,
					cost = if useTicket then tostring(tickets) else HubState.formatNumber(cost),
					costIcon = if useTicket then Art.item(Training.TICKET) else nil,
					name = if useTicket then "TrainTicket" else "Train",
					glyph = if useTicket then "Y" else "A",
					rich = true,
					reason = why,
					onClick = function()
						if held then
							held = false -- 長押しのあとの指離れは1回に数えない
							return
						end
						if not busy and can then
							markTrain()
							local r = send({ type = "Train", adventurerUid = uid, sessions = 1, useTicket = useTicket })
							if r and r.ok then
								Sfx.play("gold_spend") -- D-393
							end
							render()
						end
					end,
				})
				btn.LayoutOrder = order
				btn.Parent = actions
				table.insert(trainButtons, { button = btn, ticket = useTicket })
				-- 長押し：約0.5秒で連続に入り、1回ずつ送る（ゴールドかチケット・上限・指を離すまで。Lv では止めない）
				local face = btn:FindFirstChild("Face") :: TextButton?
				if face and can then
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
							while holding do
								markTrain()
								local r = send({
									type = "Train",
									adventurerUid = uid,
									sessions = 1,
									useTicket = useTicket,
								})
								if not (r and r.ok) then
									holding = false
									break
								end
								trainedLive = true
								local levelWas = shownLevel
								if live then
									live()
								end
								Rich.embers(btn, 3)
								if shownLevel > levelWas then
									Rich.surge(panel, portrait, 0.4) -- Lv が上がった
								end
								Sfx.play("gold_spend") -- D-393（続けて鳴るときは Sounds の gap で間引く）
								task.wait(HOLD_STEP)
							end
							render()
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

			if showTicket then
				trainButton(true, if both then 250 else 320, 2)
			end
			if showGold then
				trainButton(false, if both then 270 else 320, 3)
			end
			if why == Words.reason.notEnoughGold then
				-- ゴールドが足りない瞬間の入口：トレーニングチケット（D-458 ③⑥）
				local offer = Offer.button(Training.TICKET, "train")
				if offer then
					offer.LayoutOrder = 2
					offer.Parent = actions
				end
			end
		end

		-- 開く動き（最初の1回）と、強くなった瞬間（戦力が前より上がったとき）
		shownGear = gearNow
		if not entered then
			entered = true
			local bars: { GuiObject } = { xpFill }
			for _, s in HireCommon.STATS do
				local row = leftCol:FindFirstChild("Stat_" .. s.key)
				local fill = row and row:FindFirstChild("Bar") and (row :: any).Bar:FindFirstChild("Fill")
				if fill then
					table.insert(bars, fill)
				end
			end
			local main: GuiObject? = nil
			for _, b in actions:GetChildren() do
				if (b.Name == "Train" or b.Name == "Rebirth") and b:FindFirstChild("Lip") then -- 押せるときだけ光らせる
					main = b :: GuiObject
				end
			end
			Rich.enter({
				left = portrait,
				right = panel,
				rows = { tools, actions },
				bars = bars,
				wells = wellsOf,
				main = main,
			})
		elseif powerBefore and shownPower and shownPower > powerBefore then
			Rich.surge(panel, portrait, 1)
		end

		-- 重ねる面
		if overlay == "job" then
			local sheetContent = sheet(body, "JobSheet", UDim2.fromOffset(680, 380), function()
				overlay = nil
				render()
			end)
			-- 指南書が多いと行が面からはみ出すので、面の中でスクロールする（4行で面がいっぱい）
			local sc: ScrollingFrame = new("ScrollingFrame", {
				Name = "List",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 6,
				ScrollBarImageColor3 = C.bronze,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ZIndex = 33,
				[CHILDREN] = { Components.padding(0, 10, 0, 0) },
				Parent = sheetContent,
			})
			vlist(sc, 8)
			local n = 0
			for _, row in master.raw.Items do
				local count = items[row.id] or 0
				if row.kind == "potion_job" and count > 0 and row.jobId ~= adv.jobId then
					n += 1
					local target = master.jobs[row.jobId]
					local err = JobChange.check(adv, row.jobId, master)
					local ok = err == nil
					local lost = #JobChange.unequippableSlots(view, adv, row.jobId, master)
					local rowAbName, rowAbDesc = jobAbility(target)
					-- 行は2段（上：職名と上限レベル、下：伸びやすさ）。上位ジョブは3段目に特殊能力（D-452）
					local lineH = 34
					local lines = if rowAbName then 3 else 2
					-- 行はカードの部品（押せないときは面を薄く：D-395）。並べる枠には下地を敷けないので、
					-- 押す枠（下地）と中の列（Row）に分け、札は列に入れる
					local btn = Components.skin("card", {
						name = "Job_" .. row.jobId,
						button = true,
						size = UDim2.new(1, 0, 0, lines * lineH + (lines - 1) * 4 + 20),
						material = "card",
						grain = 0.55,
						fillTransparency = if ok then 0 else 0.4,
					}) :: TextButton
					btn.LayoutOrder = n
					btn.Active = true -- 押せない行も押せて、理由の吹き出しを出す（D-264）
					btn.ZIndex = 33
					btn.Parent = sc
					local b: Frame = new("Frame", {
						Name = "Row",
						Size = UDim2.fromScale(1, 1),
						BackgroundTransparency = 1,
						ZIndex = 3,
						[CHILDREN] = {
							Components.padding(10, 14, 10, 14),
							new("UIListLayout", {
								Padding = UDim.new(0, 4),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
						},
						Parent = btn,
					})
					local function line(order: number): Frame
						return new("Frame", {
							Name = "Line" .. order,
							LayoutOrder = order,
							Size = UDim2.new(1, 0, 0, lineH),
							BackgroundTransparency = 1,
							ZIndex = 3,
							[CHILDREN] = {
								new("UIListLayout", {
									FillDirection = Enum.FillDirection.Horizontal,
									VerticalAlignment = Enum.VerticalAlignment.Center,
									Padding = UDim.new(0, 10),
									SortOrder = Enum.SortOrder.LayoutOrder,
								}),
							},
							Parent = b,
						})
					end
					-- 上の段：職名・その職の上限レベル（D-450）・習得の印
					local top = line(1)
					local nm = pill(
						if target and target.attackType == "magic" then "@job_magic" else "@job_physical",
						if target then Loc.jobName(target) else row.jobId,
						23
					)
					nm.LayoutOrder = 1
					nm.Parent = top
					-- 上限が今の職より上がるなら▲（基本職80・レア職90・上位ジョブ100）
					local capThis = Growth.jobLevelCap({ uniqueId = adv.uniqueId, jobId = row.jobId }, master)
					local capCur = Growth.jobLevelCap(adv, master)
					local higher = capThis > capCur
					local cp = pill(
						if higher then I.up else "",
						Loc.words("jobMaxLv", capThis),
						21,
						if higher then C.upDark else nil
					)
					keepText(cp, Loc.words("jobMaxLv", capThis))
					cp.LayoutOrder = 2
					cp.Parent = top
					-- 習得した職の印（その職の上限レベルに届いた：D-449・D-450）
					if adv.mastered and adv.mastered[row.jobId] then
						local mp = pill(Components.icon.check, Words.mastered, 21, C.upDark)
						mp.LayoutOrder = 3
						mp.Parent = top
					end
					-- 下の段：伸びやすさ。▲ の札の前に Growth の語（D-288）。暗いカードの上で読める明るい字（D-452）
					local mid = line(2)
					local gm = HireCommon.growthMarks(row.jobId)
					local gw = Components.text({
						text = Words.growth,
						size = 21,
						color = C.ch75,
						font = Tokens.font.bodyStrong,
					})
					gw.LayoutOrder = 1
					gw.ZIndex = 34
					gw.Parent = mid
					local k = 2
					for _, s in HireCommon.STATS do
						if gm[s.key] then
							local g = pill(I.up, s.label, 21, C.upDark)
							g.LayoutOrder = k
							g.Parent = mid
							k += 1
						end
					end
					-- 3段目：上位ジョブの特殊能力（D-452）
					if rowAbName and rowAbDesc then
						local third = line(3)
						local ap = pill("@special", rowAbName, 21, C.upDark)
						keepText(ap, rowAbName)
						ap.LayoutOrder = 1
						ap.Parent = third
						local ad = Components.text({
							text = rowAbDesc,
							size = 20,
							color = C.ch75,
							font = Tokens.font.bodyStrong,
						})
						keepText(ad, rowAbDesc)
						ad.LayoutOrder = 2
						ad.ZIndex = 34
						ad.Parent = third
					end
					if ok then
						btn.Activated:Connect(function()
							-- 押したらすぐ転職（確認なし：D-231 ①）
							if not busy then
								local fromJobId = adv.jobId
								local r = send({ type = "ChangeJob", adventurerUid = uid, jobId = row.jobId })
								overlay = nil
								render()
								if r and r.ok then
									-- 倉庫へ移った装備の数だけ、メイン画面の倉庫のボタンを点滅させる（D-452）
									HubState.warehouseBlinks += lost
									-- 転生のような演出 → 結果の1枚（D-453）。上限レベルは行と同じ（その職の上限）
									Nav.open("JobChangeTransform", {
										uid = uid,
										fromJobId = fromJobId,
										toJobId = row.jobId,
										fromCap = capCur,
										toCap = capThis,
									})
								end
							end
						end)
					else
						-- なれない理由を1行で（D-264）。上位ジョブは同じ系統のレア職を習得してから（D-449）
						local why = if err == "JOB_NOT_MASTERED"
								and target
								and target.requiresMastery
							then Loc.key(
								"UI.AdvDetail.needMastery",
								"Master {1} first",
								{ Loc.jobName(master.jobs[target.requiresMastery]) }
							)
							else Loc.key("UI.AdvDetail.jobLocked", "Can't take this job")
						btn.Activated:Connect(function()
							Motion.reason(btn, why)
						end)
					end
				end
			end
		elseif overlay == "dismiss" then
			-- 取り返しのつかない操作の確認（D-231 ①）。NPC の台詞の扱いで1文だけ文字を出す
			local sc = sheet(body, "DismissSheet", UDim2.fromOffset(500, 300), function()
				overlay = nil
				render()
			end)
			new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = sc,
			})
			local q = Components.text({
				text = Loc.key("UI.AdvDetail.dismissConfirm", "Dismiss {1}?", { Loc.name(adv.name) }),
				size = 25,
				color = C.inkDark,
				font = Tokens.font.display,
			})
			q.LayoutOrder = 1
			q.Parent = sc
			local back = pill("", { I.weapon, I.armor, I.sub, "→", WarehouseCommon.icon.warehouse }, 25)
			back.LayoutOrder = 2
			back.Parent = sc
			local yes = Components.button({
				kind = "brown",
				width = 260,
				height = 66,
				label = "Dismiss",
				name = "DismissYes",
				glyph = "A",
				onClick = function()
					if not busy then
						send({ type = "Dismiss", adventurerUid = uid })
						overlay = nil
						render()
					end
				end,
			})
			yes.LayoutOrder = 3
			yes.Parent = sc
		end
	end

	render()
	local conn = Session.changed:connect(function()
		-- 装備を選ぶ画面が上にある間は描かず、戻ったときに描く（強くなった瞬間を、見えないうちに終わらせない）
		if not busy and not holding and Nav.topId() == "AdvDetail" then
			render()
		end
	end)
	local back = Nav.changed:connect(function(id)
		if id == "AdvDetail" and stale and not busy then
			stale = false
			render()
		elseif id ~= "AdvDetail" then
			stale = true
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			holding = false
			conn.disconnect()
			back.disconnect()
			if actor then
				actor.destroy()
			end
			showBelow()
		end,
	}
end

Nav.register("AdvDetail", build)

return {}
