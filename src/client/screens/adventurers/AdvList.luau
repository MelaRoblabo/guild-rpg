--!strict
-- S-40 冒険者一覧（D-117・D-119・D-130・D-217・D-218・§5.1）。問い＝「誰を見る？」。カードを押すと S-41。
--   - 6列のカード（肖像・名前・♂♀・転生の★・職業の札・Lv）。顔の下にパーティのリーダーの顔（D-288。番号ではなく顔）と状態の印（パーティなしは何も付けない）。
--   - ティッカー：転生できる人＝赤い「!」、倉庫にもっと良い装備がある人＝緑の▲。保護中＝ピン（D-217）。
--   - 在籍数（14/16）は出さず、上限までの残りを点線の空き枠で見せる。満杯のときだけ右上に警告の札（D-218）。
--   - 上の並んだタブ＝職業系統（全員・Warrior・Scout・Mage・Support）。その右に並べ方のボタン（面で並べ方・向き・状態）。
--     並べ方と向きはサーバーに保存（D-117、SetListPrefs）。

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local Game = require("@game/ReplicatedStorage/Core/Game")
local AdvCommon = require("./AdvCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Portrait = require("../../ui/Portrait")
local LevelUpMarks = require("../../hub/LevelUpMarks")
local Nav = require("../../ui/Nav")
local Rich = require("../../ui/Rich")
local Root = require("../../ui/Root")
local Roster = require("../../adventurers/Roster")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local I = AdvCommon.icon
local new = Create.new
local CHILDREN = Create.Children
local deps = AdvCommon.deps

local SORT_GLYPH =
	{ level = "Lv", power = Words.power, attack = I.attack, maxHp = I.hp, hired = I.bell, rebirths = I.rebirth }
local STATE_GLYPH = { all = I.all, wait = "@cart_waiting", exploring = "@cart_exploring", none = "○" }

local function smallText(text: string, size: number, color: Color3, parent: GuiObject, z: number): TextLabel
	local t = Components.text({ text = text, size = size, color = color, font = Tokens.font.number })
	t.ZIndex = z
	t.Parent = parent
	return t
end

-- 角の丸い印
local function dot(parent: GuiObject, text: string, fill: Color3, ink: Color3, pos: UDim2): TextLabel
	local d: TextLabel = new("TextLabel", {
		Name = "Ticker",
		Text = "",
		TextSize = 21,
		FontFace = Tokens.font.number,
		TextColor3 = ink,
		BackgroundColor3 = fill,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(32, 32),
		ZIndex = 12,
		[CHILDREN] = { Components.corner(16), Components.stroke(C.ch13, 2) },
		Parent = parent,
	})
	Components.setText(d, text) -- 「@キー」なら絵（D-256）
	return d
end

-- 押せる丸札（タブ・並べ替え）。選ばれているものは金（D-395）。語は子の文字に置く（下地の部品より上に出すため）
local function pillButton(p: {
	name: string,
	order: number?,
	size: UDim2,
	text: string?,
	parts: { string }?,
	textSize: number?,
	on: boolean,
	z: number,
	parent: GuiObject,
}): TextButton
	local b: TextButton = new("TextButton", {
		Name = p.name,
		LayoutOrder = p.order or 0,
		Text = "",
		AutoButtonColor = false,
		Size = p.size,
		BackgroundTransparency = 1,
		ZIndex = p.z,
		Parent = p.parent,
	})
	Components.backdrop(b, "pill", { material = if p.on then "on" else "tab", height = p.size.Y.Offset })
	local t = Components.text({
		text = "",
		size = p.textSize or 21,
		color = if p.on then C.inkDark else C.inkLight,
		font = Tokens.font.number,
	})
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.ZIndex = 2
	t.Parent = b
	if p.parts then
		Components.setParts(t, p.parts)
	else
		Components.setText(t, p.text or "")
	end
	return b
end

-- 丸札を並べるくぼんだ台（D-395）。戻り値：台と、丸札を入れる列
local function tray(
	name: string,
	order: number,
	size: UDim2,
	auto: boolean,
	z: number,
	parent: GuiObject
): (Frame, Frame)
	local outer: Frame = new("Frame", {
		Name = name,
		LayoutOrder = order,
		Size = size,
		AutomaticSize = if auto then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = parent,
	})
	Components.backdrop(outer, "tray", { material = "well" })
	local row: Frame = new("Frame", {
		Name = "Row",
		Size = if auto then UDim2.fromOffset(0, size.Y.Offset) else UDim2.fromScale(1, 1),
		AutomaticSize = if auto then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		BackgroundTransparency = 1,
		ZIndex = 1,
		[CHILDREN] = {
			Components.padding(4, 6, 4, 6),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8), -- 丸札どうしがくっつかないよう（スマホで 4px 程度あける）
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = outer,
	})
	return outer, row
end

local function card(view: any, adv: any, order: number, better: boolean, onClick: () -> ()): TextButton
	local job = master.jobs[adv.jobId]
	-- カード：細い真鍮の縁と一段明るい木（D-395）
	local b =
		Components.skin("card", { name = "Adv_" .. adv.uid, button = true, material = "card", grain = 0.55 }) :: TextButton
	b.LayoutOrder = order
	b.ZIndex = 8
	-- 肖像はくぼんだ溝の中（溝の内側の影が肖像の上にかかる）
	local pic, picFill = Components.skin("well", {
		name = "Portrait",
		position = UDim2.fromOffset(7, 7),
		size = UDim2.new(1, -14, 0, 112),
		material = "well",
	})
	pic.ZIndex = 9
	pic.Parent = b
	local face = smallText(I.party, 56, C.ch45, picFill, 3)
	face.AnchorPoint = Vector2.new(0.5, 0.55)
	face.Position = UDim2.fromScale(0.5, 0.55)
	if Portrait.fill(picFill, adv.appearanceId) then
		face.Visible = false
	end
	-- 顔の下の帯：パーティのリーダーの顔と状態（顔にかからないように：D-269 ②。番号ではなく顔：D-288）
	local badge = AdvCommon.partyBadge(view, adv.uid)
	if badge then
		local tag: Frame = new("Frame", {
			Name = "Party",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch10,
			BackgroundTransparency = 0.15,
			ZIndex = 11,
			[CHILDREN] = {
				Components.corner(6),
				Components.padding(0, 10, 0, 4),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = pic,
		})
		local leaderFace = AdvCommon.partyIcon(view, adv.uid, 28)
		if leaderFace then
			leaderFace.LayoutOrder = 1
			leaderFace.ZIndex = 12
			leaderFace.Parent = tag
		end
		local bt = smallText("", 21, C.inkLight, tag, 12)
		bt.Size = UDim2.fromOffset(0, 34)
		bt.LayoutOrder = 2
		Components.setParts(bt, badge)
	end
	-- 右上：転生できる「!」、もっと良い装備の ▲
	if adv.level >= adv.levelCap then
		dot(b, "!", C.notice, C.inkWhite, UDim2.new(1, -4, 0, 4))
	elseif better then
		dot(b, I.up, C.okGreen, C.inkDark, UDim2.new(1, -4, 0, 4))
	end
	if adv.locked then
		dot(b, I.pin, C.ch10, C.inkLight, UDim2.new(1, -24, 0, 98))
	end
	-- 名前・性別・転生の★
	local name = Components.text({
		text = Loc.name(adv.name) .. " " .. (if adv.gender == "f" then I.female else I.male),
		size = 23,
		color = C.inkLight,
		font = Tokens.font.display,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Position = UDim2.fromOffset(10, 124)
	name.Size = UDim2.new(1, -60, 0, 32)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 10
	name.Parent = b
	if (adv.rebirthCount or 0) > 0 then
		local rb = smallText(string.rep(Components.plain(I.rebirth), math.min(adv.rebirthCount, 3)), 21, C.numHi, b, 10)
		rb.AnchorPoint = Vector2.new(1, 0)
		rb.Position = UDim2.new(1, -8, 0, 128)
	end
	-- 職業の札と Lv
	local jobTag: Frame = new("Frame", {
		Name = "Job",
		Position = UDim2.fromOffset(8, 162),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch13,
		ZIndex = 10,
		[CHILDREN] = { Components.corner(17), Components.padding(0, 8, 0, 8) },
		Parent = b,
	})
	Components.backdrop(jobTag, "pill", { material = "tag" })
	local jt = smallText("", 21, C.inkLight, jobTag, 11)
	jt.Size = UDim2.fromOffset(0, 34)
	Components.setParts(jt, {
		if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
		if job then Loc.jobName(job) else adv.jobId,
	})
	local lv: Frame = new("Frame", {
		Name = "Level",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 162),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch13,
		ZIndex = 10,
		[CHILDREN] = { Components.corner(17), Components.padding(0, 8, 0, 8) },
		Parent = b,
	})
	Components.backdrop(lv, "pill", { material = "tag" })
	smallText(Loc.lv(adv.level), 21, C.lvOrange, lv, 11).Size = UDim2.fromOffset(0, 34)
	b.Activated:Connect(onClick)
	return b
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	LevelUpMarks.seenAll() -- Adventurers のボタンの ▲ の札を消す（D-269 ③）
	local band = Root.bandBottom()
	local frame, showBelow = Screen.mapScene("AdvList") -- 背景はギルドの街を映した 3D マップ
	Screen.closeTopRight(frame, api.close)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local line = "all"
	local stateFilter = "all"
	local sheetOpen = false
	local busy = false
	local render: () -> ()

	local function send(cmd: any)
		busy = true
		Session.sendAndWait(cmd)
		busy = false
		render()
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local prefs = Game.query.listPrefs(view, master)

		-- 左上の列：題（D-264 ②）→ 職業系統のタブ → 並べ方
		local header = Screen.header(body, "@roster", Words.adventurers)
		local _, tabs = tray("Lines", 1, UDim2.fromOffset(0, 74), true, 10, header)
		for i, id in Roster.LINES do
			local b = pillButton({
				name = "Line_" .. id,
				order = i,
				size = UDim2.fromOffset(96, 66),
				text = if id == "all" then Words.all else AdvCommon.lineWord[id], -- 語にする（D-245）
				on = line == id,
				z = 11,
				parent = tabs,
			})
			b.Activated:Connect(function()
				line = id
				render()
			end)
		end
		-- 並べ方のボタン（今の並べ方と向き）
		local sortBtn = pillButton({
			name = "Sort",
			order = 2,
			size = UDim2.fromOffset(150, 66),
			parts = {
				Words.sort,
				SORT_GLYPH[prefs.advSort],
				if prefs.advDesc then Components.icon.down else Components.icon.up,
			},
			on = sheetOpen,
			z = 10,
			parent = header,
		})
		sortBtn.Activated:Connect(function()
			sheetOpen = not sheetOpen
			render()
		end)

		-- 満杯のときだけ右上に警告の札（拡張 S-22 は M8-6 のギルドの画面で作る）
		local count = 0
		for _ in view.adventurers do
			count += 1
		end
		local cap = view.expansions.rosterSize
		if count >= cap then
			local chip = Components.chip(I.party, I.warn, C.warnDark)
			chip.Name = "RosterFull"
			chip.AnchorPoint = Vector2.new(1, 0)
			chip.Position = UDim2.new(1, -120, 0, band + 19)
			chip.ZIndex = 12
			chip.Parent = body
		end

		-- カードの並び（暗い木の面）
		local panel, content = Components.panel({
			size = UDim2.new(1, -80, 0, 492),
			position = UDim2.fromOffset(40, band + 98),
			dark = true,
			skinned = true,
		})
		panel.Name = "Adventurers"
		panel.Parent = body
		local scroll: ScrollingFrame = new("ScrollingFrame", {
			Name = "Grid",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = C.bronze,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 7,
			[CHILDREN] = {
				new("UIGridLayout", {
					CellSize = UDim2.fromOffset(186, 206),
					CellPadding = UDim2.fromOffset(10, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Components.padding(12, 8, 12, 8),
			},
			Parent = content,
		})
		-- カードの幅は面の幅いっぱいに割る（固定の幅だと右に余りが出て、札どうしが狭くなる）。最小 186
		local grid = scroll:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
		local function fitCells()
			local w = scroll.AbsoluteSize.X / math.max(0.01, Root.frame.scale) - 16 - scroll.ScrollBarThickness
			local cols = math.max(1, math.floor((w + 10) / (186 + 10)))
			grid.CellSize = UDim2.fromOffset(math.max(186, math.floor((w - 10 * (cols - 1)) / cols)), 206)
		end
		fitCells()
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCells)
		local uids = Roster.list(view, line, stateFilter, prefs, master, deps)
		local faces = {}
		for _, id in uids do
			table.insert(faces, view.adventurers[id].appearanceId)
		end
		Rich.warmCards(faces) -- 詳細のカードの絵を先に読む
		local stock = AutoEquip.stock(view, master) -- もっと良い装備の ▲（自動装備と同じ計算：D-501）
		for i, uid in uids do
			local adv = view.adventurers[uid]
			local better = next((AutoEquip.choose(view, adv, stock, {}, master))) ~= nil
			card(view, adv, i, better, function()
				api.open("AdvDetail", { uid = uid })
			end).Parent = scroll
		end
		-- 上限までの残りを点線の空き枠で（絞り込んでいないときだけ）
		if line == "all" and stateFilter == "all" then
			for k = 1, math.max(0, cap - count) do
				-- 空き枠はくぼんだ溝（D-395）
				local empty =
					Components.skin("well", { name = "Empty" .. k, material = "well", fillTransparency = 0.45 })
				empty.LayoutOrder = #uids + k
				empty.ZIndex = 8
				empty.Parent = scroll
			end
		end

		-- 並べ方・状態の面
		if sheetOpen then
			local sheet, sc = Components.panel({
				size = UDim2.fromOffset(620, 250),
				position = UDim2.fromOffset(40 + 8 + 74 + 4 * 96 + 4 * 4 + 28, band + 92),
				skinned = true,
			})
			sheet.Name = "SortSheet"
			sheet.ZIndex = 30
			sheet.Parent = body
			new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sc })
			local function row(
				order: number,
				opts: { { id: string, text: string, on: boolean } },
				onPick: (string) -> ()
			)
				local _, r = tray("Row" .. order, order, UDim2.new(1, 0, 0, 74), false, 32, sc)
				for i, o in opts do
					local b = pillButton({
						name = "Opt_" .. o.id,
						order = i,
						size = UDim2.new(1 / #opts, -math.ceil(8 * (#opts - 1) / #opts), 0, 66),
						text = o.text, -- アイコンなら絵に
						textSize = 25,
						on = o.on,
						z = 33,
						parent = r,
					})
					b.Activated:Connect(function()
						onPick(o.id)
					end)
				end
			end
			local sorts = {}
			for _, id in { "level", "power", "attack", "maxHp", "hired", "rebirths" } do
				table.insert(sorts, { id = id, text = SORT_GLYPH[id], on = prefs.advSort == id })
			end
			table.insert(sorts, { id = "dir", text = if prefs.advDesc then "▼" else "▲", on = false })
			row(1, sorts, function(id)
				if busy then
					return
				end
				if id == "dir" then
					send({ type = "SetListPrefs", advDesc = not prefs.advDesc })
				else
					send({ type = "SetListPrefs", advSort = id })
				end
			end)
			local states = {}
			for _, id in Roster.STATES do
				table.insert(states, { id = id, text = STATE_GLYPH[id], on = stateFilter == id })
			end
			row(2, states, function(id)
				stateFilter = id
				render()
			end)
		end
	end

	render()
	local conn = Session.changed:connect(function()
		if not busy then
			render()
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
			showBelow()
		end,
	}
end

Nav.register("AdvList", build)

return {}
