--!strict
-- S-21b 求人票（D-220・D-283）。候補の数だけ求人票が机に乗っている（伏せた票はない：D-283）。
--   - 票は絵（いちばん大きく）・名前・性別・職業・ギフトだけ。伸びやすさ（Growth）は職業を押したときだけ小さな札で出す。
--   - 票を押すと真ん中に大きく出る（他の票の上、暗幕の上）。Hire 以外のどこを押しても並びに戻る。
--   - 右下の判子（Hire）で、大きく出した票の人を採用＝面接へ。選ばなかった候補は破棄される。
--   - Hire は最初から押せない色で出し、票を選ぶと金。押せない色でも押すと理由を出す（D-250 ⑥・D-264 ②）。
--     選ぶまでは票が少し揺れる（D-250 ⑥）。
--   - 特別な訪問者（ユニーク）は金の票で、能力は最初から決まっている。採用すると面接を飛ばして S-21e へ。
--   - 役割（D-495）：絵の下の縁に役割の1行（Heals allies など）をいつも出す。雇った人が入るパーティにいない職業系統の票には
--     緑の札「Party needs this」。左下に、そのパーティの4つの役割（いる人の顔・いない役割は空き）を並べる。選ぶのは自由のまま。
--   - ギフトの名前を押すと、効果を1行の吹き出しで出す（D-315。文言は Gifts.descEn）。
--   - 右下の並び（D-310）：Cancel（茶）・Reroll（金、費用は雇用費と同じ hireCost：D-311）・Hire。
--     Reroll はゴールドを払って候補を全員引き直す（面接の前だけ）。足りなければ押せない色で、押すと理由。
--     Cancel は雇用をやめて閉じる（雇用費は戻らない）。右上の × も Cancel と同じ。
--     雇う前のチュートリアル中は Cancel と、ゴールドが足りない Reroll を隠し（D-496）、× は雇用を残して閉じるだけ（D-435 ①）。

local TweenService = game:GetService("TweenService")

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Formation = require("@game/ReplicatedStorage/Core/Formation")
local Tutorial = require("@game/ReplicatedStorage/Core/Tutorial")
local HireCommon = require("./HireCommon")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 票の大きさ（基準の単位）。並びに入りきらない枚数（候補枠の拡張）は UIScale で縮める
local SHEET_W = 300
local SHEET_H = 400
local GAP = 28
local ROW_W = 1200 -- 並べてよい幅（左右 40 ずつ空ける）
local BIG = 1.2 -- 真ん中に出したときの大きさ
local ART_H = 236 -- 絵の高さ（票の中でいちばん大きい）
local MOVE = 0.3 -- 並び ⇔ 真ん中の動き（D-269 ⑤：0.3〜0.6 秒）

type Sheet = {
	button: TextButton,
	ring: UIStroke,
	zoom: UIScale,
	job: TextButton,
	growth: Frame,
}

local function sheet(candidate: any, index: number, needed: boolean): Sheet
	local unique = candidate.kind == "unique"
	-- 票：カードの部品（D-395）。ふつうは羊皮紙、特別な訪問者は金。選んだ票の金の縁（ring）は部品の外側に沿わせる
	local ring = Components.stroke(C.selAmber, 4, 1)
	local b = Components.skin("card", {
		name = "Sheet" .. index,
		size = UDim2.fromOffset(SHEET_W, SHEET_H),
		anchor = Vector2.new(0.5, 0.5),
		button = true,
		material = if unique then "on" else "parchment",
		grain = if unique then nil else 0.85,
	}) :: TextButton
	b.ZIndex = 2
	Components.corner(9).Parent = b
	ring.Parent = b
	local zoom = new("UIScale", { Name = "Zoom", Parent = b })
	local job = master.jobs[candidate.jobId]

	-- 絵（バストアップ。票の中でいちばん大きい）。くぼんだ溝の部品の面の中に入れる（D-395）
	local art, artFill = Components.skin("well", {
		name = "Art",
		position = UDim2.fromOffset(12, 12),
		size = UDim2.new(1, -24, 0, ART_H),
		material = "well",
	})
	art.ZIndex = 3
	art.Parent = b
	if not Portrait.fill(artFill, candidate.appearanceId) then
		local ph = Components.text({ text = "Bust-up (placeholder)", size = 21, color = C.inkLight })
		ph.AutomaticSize = Enum.AutomaticSize.None
		ph.Size = UDim2.fromScale(1, 1)
		ph.ZIndex = 3
		ph.Parent = art
	end
	-- 黄色い票（特別な訪問者）には「Unique」の帯（D-269 ④。色だけでは分からなかった）
	if unique then
		local band: Frame = new("Frame", {
			Name = "UniqueBand",
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.new(1, -24, 0, 34),
			BackgroundColor3 = C.ctaGoldRim,
			ZIndex = 5,
			[CHILDREN] = { Components.corner(6) },
			Parent = b,
		})
		Components.backdrop(band, "plate", { material = "on" }) -- 金の四角い札の部品（D-395）
		local w =
			Components.text({ text = "", size = 21, color = C.inkWhite, font = Tokens.font.display, stroke = true })
		w.AnchorPoint = Vector2.new(0.5, 0.5)
		w.Position = UDim2.fromScale(0.5, 0.5)
		w.ZIndex = 6
		w.Parent = band
		Components.setParts(w, { Components.icon.star, "Unique" })
	end

	-- 役割の1行（D-495）。顔だけで選んでも目に入るよう、絵の下の縁に重ねる
	local function artBand(bandName: string, y: number, color: Color3, transparency: number, ink: Color3, words: string)
		local band: Frame = new("Frame", {
			Name = bandName,
			Position = UDim2.fromOffset(12, y),
			Size = UDim2.new(1, -24, 0, 34),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			ZIndex = 5,
			[CHILDREN] = { Components.corner(6) },
			Parent = b,
		})
		local w = Components.text({ text = "", size = 21, color = ink, font = Tokens.font.bodyStrong })
		w.AutomaticSize = Enum.AutomaticSize.None
		w.Size = UDim2.fromScale(1, 1)
		w.TextTruncate = Enum.TextTruncate.AtEnd
		w.ZIndex = 6
		w.Parent = band
		Loc.set(w, words)
	end
	if job then
		artBand("Role", 12 + ART_H - 34, C.ch13, 0.2, C.inkWhite, Loc.words("lineRole." .. job.line))
	end
	if needed then
		-- 票の上の縁から上へ出す（顔にかからないように。特別な訪問者の帯とも重ならない）
		artBand("Needed", -22, C.okGreen, 0, C.inkDark, Loc.words("partyNeeds"))
	end

	-- 名前と性別
	local name = Components.text({
		text = Loc.name(candidate.name) .. " " .. (if candidate.gender == "f" then "♀" else "♂"),
		size = Tokens.text.body,
		color = C.inkDark,
		font = Tokens.font.bodyStrong,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.Name = "Name"
	name.Position = UDim2.fromOffset(14, ART_H + 20)
	name.ZIndex = 3
	name.Parent = b

	-- 職業（押せる札。押すと Growth の札を開く・閉じる）。押せる茶の丸札の部品（D-222・D-395）
	local jobButton: TextButton = new("TextButton", {
		Name = "Job",
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(12, ART_H + 58),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch28,
		ZIndex = 3,
		[CHILDREN] = {
			Components.corner(22),
			Components.stroke(C.bronze, 2),
			Components.padding(0, 14, 0, 14),
		},
		Parent = b,
	})
	Components.backdrop(jobButton, "pill", { material = "tab" })
	local jobText = Components.text({ text = "", size = 23, color = C.inkLight, font = Tokens.font.bodyStrong })
	jobText.Size = UDim2.fromOffset(0, 44)
	jobText.ZIndex = 4
	jobText.Parent = jobButton
	Components.setParts(jobText, {
		if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
		if job then Loc.jobName(job) else candidate.jobId,
		Components.icon.up, -- ▲＝伸びやすさ（押すと Growth が出る）
	})

	-- ギフト
	local gifts: Frame = new("Frame", {
		Name = "Gifts",
		Position = UDim2.fromOffset(14, ART_H + 112),
		Size = UDim2.new(1, -28, 0, 34),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
			}),
		},
		Parent = b,
	})
	for _, g in candidate.giftIds or {} do
		local gift = master.gifts[g]
		-- 名前の文字だけ（メダルの絵は出さない：D-316）
		local t = Components.text({
			text = if gift then gift.nameEn else g,
			size = 21,
			color = C.inkDark,
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		t.ZIndex = 4
		-- ギフトの名前を押すと効果を1行の吹き出しで出す（D-315。職業を押すと Growth が出るのと同じ形）
		local tap: TextButton = new("TextButton", {
			Name = "Gift_" .. g,
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 4,
			Parent = gifts,
		})
		t.Parent = tap
		tap.Activated:Connect(function()
			if gift and gift.descEn then
				Motion.reason(tap, gift.descEn)
			end
		end)
	end

	-- Growth の札（職業を押したときだけ。職業の札のすぐ上、絵の下の方に重ねる）。上位2つの ▲（D-046・Guild UI）
	local growth: Frame = new("Frame", {
		Name = "Growth",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromOffset(12, ART_H + 52),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = C.ch13,
		Visible = false,
		ZIndex = 10,
		[CHILDREN] = {
			Components.corner(8),
			Components.stroke(C.bronze, 2),
			Components.padding(8, 14, 8, 14),
			new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
		},
		Parent = b,
	})
	local header = Components.text({
		text = "",
		size = 21,
		color = C.inkLight,
		font = Tokens.font.display,
		xAlign = Enum.TextXAlignment.Left,
	})
	header.LayoutOrder = 0
	header.ZIndex = 11
	header.Parent = growth
	Components.setParts(header, { Components.icon.up, Words.growth })
	local marks = HireCommon.growthMarks(candidate.jobId)
	for i, s in HireCommon.STATS do
		local m = marks[s.key]
		if m then
			local line = Components.text({
				text = "",
				size = 23,
				color = C.inkLight,
				font = Tokens.font.number,
				xAlign = Enum.TextXAlignment.Left,
			})
			line.LayoutOrder = i
			line.ZIndex = 11
			line.Parent = growth
			Components.setParts(line, {
				"@stat_" .. s.key,
				s.label,
				string.rep(Components.plain(Components.icon.up), m),
			})
		end
	end
	return { button = b, ring = ring, zoom = zoom, job = jobButton, growth = growth }
end

-- 左下：雇った人が入るパーティの役割のそろい具合（D-495）。いる役割はその人の顔、いない役割は空きの枠
local LINES = { "warrior", "scout", "mage", "support" }
local CELL_W = 122
local function partyRoles(parent: Frame, view: any, partyIndex: number)
	local members = Formation.lineMembers(view, partyIndex, master)
	local box: Frame = new("Frame", {
		Name = "PartyRoles",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 40, 1, -24),
		Size = UDim2.fromOffset(CELL_W * #LINES, 110),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	})
	local title = Components.text({
		text = "",
		size = 21,
		color = C.inkLight,
		font = Tokens.font.bodyStrong,
		xAlign = Enum.TextXAlignment.Left,
	})
	title.ZIndex = 4
	title.Parent = box
	Loc.set(title, Loc.words("yourParty"))
	for i, line in LINES do
		local uids = members[line]
		local well, fill = Components.skin("well", {
			name = "Role_" .. line,
			position = UDim2.fromOffset((i - 1) * CELL_W + (CELL_W - 52) / 2, 28),
			size = UDim2.fromOffset(52, 52),
			material = "well",
		})
		well.ZIndex = 4
		well.Parent = box
		if uids then
			Portrait.fill(fill, view.adventurers[uids[1]].appearanceId)
			if #uids > 1 then
				local count =
					Components.text({ text = "×" .. #uids, size = 21, color = C.inkLight, font = Tokens.font.number })
				count.AnchorPoint = Vector2.new(0, 1)
				count.Position = UDim2.new(1, 4, 1, 0)
				count.ZIndex = 6
				count.Parent = well
			end
		else
			Components.stroke(C.okGreen, 3).Parent = well
		end
		local w = Components.text({
			text = "",
			size = 21,
			color = if uids then C.inkLight else C.okGreen,
			font = Tokens.font.bodyStrong,
		})
		w.AutomaticSize = Enum.AutomaticSize.None
		w.Position = UDim2.fromOffset((i - 1) * CELL_W, 84)
		w.Size = UDim2.fromOffset(CELL_W, 26)
		w.TextTruncate = Enum.TextTruncate.AtEnd
		w.ZIndex = 4
		w.Parent = box
		Loc.set(w, Loc.words("lineShort." .. line))
	end
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local h = view and view.hireSession
	local band = Root.bandBottom()
	local frame = HireCommon.scene("HirePostings")
	-- 机（仮）
	new("Frame", {
		Name = "Desk",
		Position = UDim2.fromOffset(0, band),
		Size = UDim2.new(1, 0, 1, -band),
		BackgroundColor3 = Color3.new(1, 1, 1),
		[CHILDREN] = { Components.gradient(C.ch28, C.ch13) },
		Parent = frame,
	})
	-- 雇用をやめて閉じる（D-310：Cancel と右上の × で同じ。雇用費は戻らない）
	local leaving = false
	local function cancelHire()
		if leaving then
			return
		end
		leaving = true
		if Session.view and Session.view.hireSession then
			local r = Session.sendAndWait({ type = "HireCancel" })
			if not (r and r.ok) then
				leaving = false
				return
			end
		end
		api.close()
	end
	-- 雇う前のチュートリアル中は雇用をやめられない（D-435 ①）。× は雇用を残したまま閉じ、ギルドの Hire から続きに戻る
	local cancelLocked = Session.view ~= nil and Tutorial.hireCancelLocked(Session.view)
	HireCommon.closeTopRight(frame, if cancelLocked then api.close else cancelHire)
	if not h then
		return { frame = frame, scrim = 1 }
	end

	local n = #h.candidates
	-- 並びに入りきらない枚数は縮める（候補枠の拡張で 4〜6 枚：Expansions）
	local fit = math.min(1, (ROW_W - (n - 1) * GAP) / (n * SHEET_W))
	local rowW = n * SHEET_W * fit + (n - 1) * GAP
	local rowY = band + 40 + SHEET_H * fit / 2
	local bigY = band + 12 + SHEET_H * BIG / 2 -- 真ん中に出した票（帯のすぐ下から）

	local selected: number? = nil
	local growthOpen: number? = nil
	local sheets: { Sheet } = {}
	local stamp: Frame
	local sways: { Tween } = {}

	-- 暗幕：票を真ん中に出している間だけ。押すと並びに戻る（Hire 以外のどこでも：D-283）
	local scrim: TextButton = new("TextButton", {
		Name = "Scrim",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.scrim,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 35,
		Parent = frame,
	})

	local function slotPos(i: number): UDim2
		local x = -rowW / 2 + (i - 1) * (SHEET_W * fit + GAP) + SHEET_W * fit / 2
		return UDim2.new(0.5, x, 0, rowY)
	end

	local first = true -- 開いたときは、票が上から順に机へ落ちてくる
	local function refresh()
		for i, s in sheets do
			local on = selected == i
			s.ring.Transparency = if on then 0 else 1
			s.button.ZIndex = if on then 40 else 2
			s.growth.Visible = growthOpen == i
			local delay = if first then 0.05 + (i - 1) * 0.08 else 0
			local info = TweenInfo.new(MOVE, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay)
			TweenService:Create(s.button, info, { Position = if on then UDim2.new(0.5, 0, 0, bigY) else slotPos(i) })
				:Play()
			TweenService:Create(s.zoom, info, { Scale = if on then BIG else fit }):Play()
		end
		first = false
		scrim.Visible = selected ~= nil
		if selected ~= nil then
			scrim.BackgroundTransparency = 1
			TweenService:Create(scrim, TweenInfo.new(0.2), { BackgroundTransparency = 0.5 }):Play() -- 暗幕 50%（D-225）
		end
		-- Hire は最初から押せない色で出し、票を選ぶと金（D-250 ⑥）。押せない色でも押せて理由を出す（D-264 ②）
		Components.setButtonKind(stamp, if selected ~= nil then "gold" else "disabled")
		local face = stamp:FindFirstChild("Face") :: TextButton?
		if face then
			face.Active = true
		end
		-- 選ぶまでは票が少し浮いて揺れる（触れる物だと分かるように）
		for _, tw in sways do
			tw:Cancel()
		end
		table.clear(sways)
		for i, s in sheets do
			s.button.Rotation = 0
			if selected == nil then
				s.button.Rotation = -1.5
				local tw = TweenService:Create(
					s.button,
					TweenInfo.new(0.9 + i * 0.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Rotation = 1.5 }
				)
				tw:Play()
				table.insert(sways, tw)
			end
		end
	end

	local function backToRow()
		if selected == nil and growthOpen == nil then
			return
		end
		selected = nil
		growthOpen = nil
		refresh()
	end
	scrim.Activated:Connect(backToRow)

	local hiring = false
	local function hire()
		if selected == nil then
			Motion.reason(stamp, Words.reason.pickPosting)
			return
		end
		if hiring then
			return
		end
		hiring = true
		local idx = selected
		local r = Session.sendAndWait({ type = "HirePick", candidateIndex = idx })
		if not (r and r.ok) then
			hiring = false
			return
		end
		if h.candidates[idx].kind == "unique" then
			-- 特別な訪問者は面接を飛ばす（D-220）
			local r2 = Session.sendAndWait({ type = "HireChoose", which = "current" })
			if r2 and r2.ok then
				local uid = nil
				for _, e in r2.events or {} do
					if e.type == "Hired" then
						uid = e.uid
					end
				end
				api.replace("HireDone", { uid = uid })
			else
				hiring = false
			end
		else
			api.replace("HireInterview")
		end
	end

	local joinIndex = HireCommon.openSlot(view) or HireCommon.idleParty(view) or 1
	partyRoles(frame, view, joinIndex)
	for i, c in h.candidates do
		local s = sheet(c, i, Formation.fillsLine(view, joinIndex, c.jobId, master))
		s.button.Position = slotPos(i)
		s.zoom.Scale = fit
		if not Motion.reduced() then
			s.button.Position -= UDim2.fromOffset(0, 620)
			s.zoom.Scale = fit * 1.25
		end
		s.button.Parent = frame
		sheets[i] = s
		s.button.Activated:Connect(function()
			if selected == nil then
				selected = i -- 押した票を真ん中に大きく
				growthOpen = nil
				refresh()
				Sfx.play("hire_card_zoom")
			else
				backToRow() -- 大きく出した票をもう一度押しても並びに戻る（採用は Hire だけ：D-283）
			end
		end)
		s.job.Activated:Connect(function()
			-- 職業を押すと Growth の札（もう一度で閉じる）。並び・真ん中のどちらでも、票の選び方は変えない
			growthOpen = if growthOpen == i then nil else i
			for j, o in sheets do
				o.growth.Visible = growthOpen == j
			end
		end)
	end

	local actions = HireCommon.actionRow(frame)
	actions.ZIndex = 45 -- 暗幕の上（Hire だけは並びに戻さない：D-283）
	stamp = Components.button({
		kind = "gold",
		width = 200,
		icon = Components.icon.stamp,
		label = Words.hire,
		name = "Stamp",
		glyph = "A",
		onClick = hire,
	})
	stamp.LayoutOrder = 3
	stamp.Parent = actions
	-- 求人票の引き直し（D-310）：ゴールドを払って候補を全員引き直す
	local rerollCost = master.K.hireCost
	local canReroll = view ~= nil and view.gold >= rerollCost
	local reroll: Frame
	reroll = Components.button({
		kind = if canReroll then "gold" else "disabled",
		width = 240,
		icon = Components.icon.reroll,
		label = Words.reroll,
		name = "Reroll",
		cost = HubState.formatNumber(rerollCost),
		glyph = "X",
		onClick = function()
			if leaving or hiring then
				return
			end
			if not (Session.view and Session.view.gold >= rerollCost) then
				Motion.reason(reroll, Words.reason.notEnoughGold)
				Track.blocked("gold", "hire") -- 計測（D-390）
				return
			end
			leaving = true
			local r = Session.sendAndWait({ type = "HireRerollCandidates" })
			if r and r.ok then
				Sfx.play("gold_spend") -- 引き直しの費用を払った
				Sfx.play("hire_reroll")
				api.replace("HirePostings")
			else
				leaving = false
			end
		end,
	})
	local rerollFace = reroll:FindFirstChild("Face") :: TextButton?
	if rerollFace then
		rerollFace.Active = true -- 押せない色でも押せて理由を出す（D-264 ②）
	end
	reroll.LayoutOrder = 2
	reroll.Visible = canReroll or not cancelLocked
	reroll.Parent = actions
	local cancel = Components.button({
		kind = "brown",
		width = 180,
		label = Words.cancel,
		name = "Cancel",
		glyph = "B",
		onClick = cancelHire,
	})
	cancel.LayoutOrder = 1
	cancel.Visible = not cancelLocked
	cancel.Parent = actions
	-- 所持金が変わったら Reroll の色を合わせる（足りなければ押せない色）
	local goldConn = Session.changed:connect(function(v: any)
		Components.setButtonKind(reroll, if v and v.gold >= rerollCost then "gold" else "disabled")
		if rerollFace then
			rerollFace.Active = true
		end
	end)
	refresh()
	-- 特別な訪問者（金の票）が机に乗っていたら鈴の和音
	for _, c in h.candidates do
		if c.kind == "unique" then
			Sfx.play("hire_unique")
			break
		end
	end
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			goldConn.disconnect()
		end,
	}
end

Nav.register("HirePostings", build)

return {}
