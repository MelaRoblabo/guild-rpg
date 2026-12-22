--!strict
-- 伝説の鍛冶屋（D-484・D-485）。位置と大きさは旅の商人の面とそろえる（左に鍛冶屋の絵、右に羊皮紙の面）。
--   - 左：Equipped（パーティの順）と Inventory のタブ、装備の格子。
--   - 右：打つ品、グレード（+2 ▶ +3）、能力値と増える分、Great・Success・Fail・Big Fail の割合。
--   - 下：残りの回数（金床の印）か着くまでの時計、手持ちの強化石、金の Forge（ゴールドと強化石）。
--   - Forge は確認なしで打つ：槌を3回 → ハンコ。残り0回になると鍛冶屋は去り、面も閉じる。
--   - 着いたあとの×は、鍛冶を終える確認の窓（商人の D-457 と同じ形）。向かっている間は面を閉じるだけ。
--   面は一度だけ作り、変わった部分（格子・品・下）だけを作り直す（品を選んでもスクロールの位置が戻らない）。

local TweenService = game:GetService("TweenService")

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Art = require("../../ui/Art")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local SmithView = require("../../event/SmithView")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Fmt = require("../../ui/Fmt")
local Hints = require("../../tutorial/Hints")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children
local S = master.K.smith

local NPC_W = 300 -- 鍛冶屋の絵の枠の幅（商人と同じ）
local RIGHT_W = 444 -- 右の列（打つ品・Forge のボタン）の幅
local FOOT_H = 82
local TAB_H = 66
local TILE = 82
local HITS = { 0.32, 0.43, 0.32 } -- 槌を打つ間（最後の一打の前に一拍おく）
local RESULT_HOLD = 1.1 -- 結果のハンコを見せる長さ
local EMBER = Color3.fromRGB(255, 138, 42) -- 火花

local deps = {
	equipMult = Formulas.equipMult,
	relicAtkMult = Formulas.relicAtkMult,
	statPct = Formulas.equipStatPct,
	expPct = Formulas.equipExpPct,
}

local REASON: { [string]: string } = {
	onTheWay = Words.reason.partyOnTheWay,
	leaving = Words.reason.smithLeaving,
	noItem = Words.reason.nothingToForge,
	gradeMax = Words.reason.gradeMax,
	stones = Words.reason.noForgeStones,
	gold = Words.reason.notEnoughGold,
}
-- サーバーが断ったとき（表示と行き違ったとき）の理由
local ERROR: { [string]: string } = {
	SMITH_NOT_ARRIVED = REASON.onTheWay,
	SMITH_NO_PARTY = REASON.leaving,
	GRADE_MAX = REASON.gradeMax,
	NOT_ENOUGH_STONES = REASON.stones,
	NOT_ENOUGH_GOLD = REASON.gold,
}
local RESULT = {
	great = { word = Words.smith.great, color = C.rewardGlow, sound = "smith_great" },
	success = { word = Words.smith.success, color = C.coinGold, sound = "smith_success" },
	fail = { word = Words.smith.fail, color = C.inkLight, sound = "smith_fail" },
	down = { word = Words.smith.bigFail, color = C.warnDark, sound = "smith_down" },
}

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function hrow(parent: GuiObject, gap: number): Frame
	return new("Frame", {
		Name = "Line",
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
		Parent = parent,
	})
end

local function put(parent: GuiObject, order: number, text: string, size: number, color: Color3): TextLabel
	local l = Components.text({ text = text, size = size, color = color, font = Tokens.font.number })
	l.LayoutOrder = order
	l.ZIndex = 3
	l.Parent = parent
	return l
end

-- 強化石の絵（読めないときは印）
local function stone(parent: GuiObject, order: number, size: number)
	local art = Art.icon(Art.item(S.stoneItemId), size, order, nil, 3)
	if art then
		art.Parent = parent
	else
		put(parent, order, "@forge_stone", math.floor(size * 0.75), C.bronzeHi)
	end
end

local function build(params: any?, api: Nav.Api): Nav.Built
	Hints.trigger("smithOpened") -- 初めて開いたとき、強化石を使うことを1行（D-484）
	local slot = (params :: any).slot :: number
	local band = Root.bandBottom()
	-- 面の高さ。画面の低い端末では、下にも左右と同じ余白（40）を残すまで縮める（商人と同じ）
	local panelH = math.min(504, Root.frame.height - (band + 90) - 40)
	local frame: Frame = new("Frame", {
		Name = "Smith",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})

	local alive = true
	local busy = false -- 槌を打っている間（作り直しを止める）
	local leaving = false
	local tab = "equipped"
	local pick: string? = nil
	local asking: Frame? = nil
	local renderGrid: () -> ()
	local renderItem: () -> ()
	local renderFoot: () -> ()

	local function presence(): any?
		local view = Session.view
		if view then
			for _, p in Game.query.smithPresence(view, Session.now(), master) do
				if p.eventSlot == slot and p.phase ~= "open" then
					return p
				end
			end
		end
		return nil
	end
	-- 鍛冶屋がいなくなっても、最後の結果を見せている間は残り0回として扱う
	local last: any = presence()
	local function here(): any
		local p = presence()
		if p then
			last = p
			return p
		end
		return { phase = "here", left = 0, partyIndex = if last then last.partyIndex else 1 }
	end
	local function stones(): number
		local view = Session.view
		return (view and view.items and view.items[S.stoneItemId]) or 0
	end
	local function picked(): any?
		local view = Session.view
		return if view and pick then view.equipment[pick] else nil
	end

	local function leaveNow(partyIndex: number)
		if leaving then
			return
		end
		leaving = true
		local ok, r = pcall(Session.sendAndWait, { type = "LeaveSmith", partyIndex = partyIndex })
		leaving = false
		if ok and r and r.ok and alive then
			api.close()
		end
	end

	-- 鍛冶を終える確認の窓（商人の D-457 と同じ形）
	local function askEnd(partyIndex: number)
		if asking or not alive then
			return
		end
		local scrim: Frame = new("Frame", {
			Name = "EndForging",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.ch05,
			BackgroundTransparency = 0.45,
			Active = true,
			ZIndex = 50,
			Parent = frame,
		})
		asking = scrim
		local function dismiss()
			if asking == scrim then
				asking = nil
			end
			scrim:Destroy()
		end
		local win, content = Components.panel({
			size = UDim2.fromOffset(560, 300),
			position = UDim2.fromScale(0.5, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			title = { "@anvil", Words.smith.endForging },
		})
		win.Name = "Panel"
		win.ZIndex = 51
		win.Parent = scrim
		local close = Components.closeButton(dismiss)
		close.AnchorPoint = Vector2.new(0.5, 0.5)
		close.Position = UDim2.new(1, -12, 0, 12)
		close.ZIndex = 20
		close.Parent = win
		local line = Components.text({ text = Words.smith.willLeave, size = Tokens.text.body, color = C.inkDark })
		line.Name = "Line"
		line.AnchorPoint = Vector2.new(0.5, 0)
		line.Position = UDim2.new(0.5, 0, 0, 28)
		line.Parent = content
		local keep = Components.button({
			kind = "brown",
			width = 230,
			label = Words.smith.keepForging,
			name = "KeepForging",
			glyph = "B",
			onClick = dismiss,
		})
		keep.AnchorPoint = Vector2.new(1, 1)
		keep.Position = UDim2.new(0.5, -8, 1, -14)
		keep.Parent = content
		local done = Components.button({
			kind = "gold",
			width = 230,
			icon = "@anvil",
			label = Words.smith.endForging,
			name = "EndForging",
			glyph = "A",
			onClick = function()
				dismiss()
				leaveNow(partyIndex)
			end,
		})
		done.AnchorPoint = Vector2.new(0, 1)
		done.Position = UDim2.new(0.5, 8, 1, -14)
		done.Parent = content
	end

	-- 枠 ----------------------------------------------------------------------
	local left = 40
	local npc = Art.npc("npc_smith")
	if npc then
		local stall, stallContent = Components.panel({
			size = UDim2.fromOffset(NPC_W, panelH),
			position = UDim2.fromOffset(40, band + 90),
			dark = true,
		})
		stall.Name = "SmithNpc"
		stall.Parent = frame
		Art.put(stallContent, npc, { scaleType = Enum.ScaleType.Crop })
		left = 40 + NPC_W + 16
	end
	local panel, content = Components.panel({
		size = UDim2.new(1, -(left + 40), 0, panelH),
		position = UDim2.fromOffset(left, band + 90),
		title = { "@anvil", Words.smith.title },
	})
	panel.Name = "Panel"
	panel.Parent = frame
	local close = Components.closeButton(function()
		if busy then
			return
		end
		local p = presence()
		if p and p.phase == "here" then
			askEnd(p.partyIndex)
		else
			api.close()
		end
	end)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel

	local function area(name: string, position: UDim2, size: UDim2): Frame
		return new("Frame", {
			Name = name,
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
			Parent = content,
		})
	end
	local tabs = area("Tabs", UDim2.new(), UDim2.new(1, -(RIGHT_W + 16), 0, TAB_H))
	local well = Components.skin("well", {
		name = "Gear",
		position = UDim2.fromOffset(0, TAB_H + 8),
		size = UDim2.new(1, -(RIGHT_W + 16), 1, -(TAB_H + 8 + FOOT_H + 10)),
		material = "well",
	})
	well.Parent = content
	local right = area("Item", UDim2.new(1, -RIGHT_W, 0, 0), UDim2.new(0, RIGHT_W, 1, -(FOOT_H + 10)))
	local foot = area("Footer", UDim2.new(0, 0, 1, -FOOT_H), UDim2.new(1, 0, 0, FOOT_H))

	-- 左：タブと格子 ------------------------------------------------------------
	local tiles: { [string]: GuiObject } = {}
	local function mark(uid: string?, on: boolean)
		local tile = if uid then tiles[uid] else nil
		if tile == nil then
			return
		end
		local old = tile:FindFirstChild("Picked")
		if old then
			old:Destroy()
		end
		if on then
			local ring = ChestCommon.ring(tile, C.selAmber, 5, 3, 8) -- 選んだ品は琥珀（商人のカードと同じ）
			ring.Name = "Picked"
			ring.ZIndex = 5
		end
	end
	local function grade(tile: GuiObject, n: number)
		local label = tile:FindFirstChild("Grade")
		if label and label:IsA("TextLabel") then
			label.Text = if n > 0 then "+" .. n else ""
		end
	end

	local function renderTabs()
		tabs:ClearAllChildren()
		local i = 0
		for _, t in
			{
				{ id = "equipped", icon = "@slot_armor", word = Words.smith.equipped },
				{ id = "inventory", icon = "@warehouse", word = Words.warehouse },
			}
		do
			local on = tab == t.id
			local b = WarehouseCommon.pillButton({
				name = t.id,
				size = UDim2.new(0.5, -4, 0, TAB_H),
				parts = { t.icon, t.word },
				on = on,
				z = 2,
				parent = tabs,
			})
			b.Position = UDim2.new(0.5 * i, 4 * i, 0, 0)
			b.Activated:Connect(function()
				if busy or tab == t.id then
					return
				end
				tab, pick = t.id, nil
				renderTabs()
				renderGrid()
				renderItem()
				renderFoot()
			end)
			i += 1
		end
	end

	renderGrid = function()
		local old = well:FindFirstChild("Grid")
		if old then
			old:Destroy()
		end
		table.clear(tiles)
		local view = Session.view
		if view == nil then
			return
		end
		local rows = SmithView.rows(view, tab)
		local found = false
		for _, r in rows do
			found = found or r.uid == pick
		end
		if not found then
			pick = if rows[1] then rows[1].uid else nil
		end
		local grid: ScrollingFrame = new("ScrollingFrame", {
			Name = "Grid",
			Position = UDim2.fromOffset(8, 8),
			Size = UDim2.new(1, -12, 1, -16),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = C.bronze,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 3,
			[CHILDREN] = {
				Components.padding(4, 4, 4, 4),
				new("UIGridLayout", {
					CellSize = UDim2.fromOffset(TILE, TILE),
					CellPadding = UDim2.fromOffset(6, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = well,
		})
		for i, r in rows do
			local tile = ChestCommon.equipWell(r.item, {
				name = "Gear" .. i,
				size = UDim2.fromOffset(TILE, TILE),
				kind = "card",
				button = true,
			}) :: TextButton
			tile.LayoutOrder = i
			tile.Parent = grid
			tiles[r.uid] = tile
			local art = Art.icon(Art.equip(r.item), 58, 0, nil, 3)
			if art then
				art.AnchorPoint = Vector2.new(0.5, 0.5)
				art.Position = UDim2.fromScale(0.5, 0.5)
				art.Parent = tile
			else
				local base = master.equipmentBases[r.item.baseId]
				local l =
					put(tile, 0, WarehouseCommon.icon[if base then base.slot else "weapon"] or "?", 40, C.inkLight)
				l.AnchorPoint = Vector2.new(0.5, 0.5)
				l.Position = UDim2.fromScale(0.5, 0.5)
			end
			if r.adv then
				-- 身につけている人の顔（左上の丸）
				local face: Frame = new("Frame", {
					Name = "Wearer",
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.fromOffset(32, 32),
					BackgroundColor3 = C.ch28,
					ZIndex = 6,
					[CHILDREN] = { Components.corner(16), Components.stroke(C.ch05, 2) },
					Parent = tile,
				})
				Portrait.fill(face, r.adv.appearanceId)
			end
			local g = Components.text({
				text = "",
				size = 23,
				color = C.coinGold,
				font = Tokens.font.number,
				stroke = true,
			})
			g.Name = "Grade"
			g.AnchorPoint = Vector2.new(1, 1)
			g.Position = UDim2.new(1, -8, 1, -5)
			g.ZIndex = 6
			g.Parent = tile
			grade(tile, r.item.grade)
			tile.Activated:Connect(function()
				if busy or pick == r.uid then
					return
				end
				mark(pick, false)
				pick = r.uid
				mark(pick, true)
				renderItem()
				renderFoot()
			end)
		end
		mark(pick, true)
	end

	-- 右：打つ品 ----------------------------------------------------------------
	renderItem = function()
		right:ClearAllChildren()
		local view = Session.view
		local item = picked()
		if view == nil or item == nil then
			local l = put(right, 0, Words.reason.nothingToForge, 23, C.inkMid)
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.Position = UDim2.fromScale(0.5, 0.5)
			return
		end
		local anvil = Components.skin("well", {
			name = "Anvil",
			size = UDim2.fromOffset(180, 196),
			material = "well",
		})
		anvil.Parent = right
		-- 炉の明かり：下から上へ薄くなる
		new("Frame", {
			Name = "Glow",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -16, 0.75, 0),
			BackgroundColor3 = EMBER,
			BorderSizePixel = 0,
			ZIndex = 2,
			[CHILDREN] = {
				Components.corner(6),
				new("UIGradient", {
					Rotation = 90,
					Transparency = NumberSequence.new(1, 0.55),
				}),
			},
			Parent = anvil,
		})
		local pic: GuiObject = Art.icon(Art.equip(item), 144, 0, nil, 4)
			or Components.text({ text = "@slot_weapon", size = 72, color = C.inkLight })
		pic.Name = "Picture"
		pic.AnchorPoint = Vector2.new(0.5, 0.5)
		pic.Position = UDim2.fromScale(0.5, 0.5)
		pic.ZIndex = 4
		pic.Parent = anvil

		local function line(y: number, text: string, size: number, color: Color3): TextLabel
			local l = Components.text({
				text = text,
				size = size,
				color = color,
				font = Tokens.font.number,
				xAlign = Enum.TextXAlignment.Left,
				autoSize = false,
			})
			l.Position = UDim2.fromOffset(196, y)
			l.Size = UDim2.new(1, -196, 0, size + 6)
			l.TextTruncate = Enum.TextTruncate.AtEnd
			l.Parent = right
			return l
		end
		line(0, ChestCommon.itemName(item), 25, C.inkDark)
		local wearer = if item.equippedBy then view.adventurers[item.equippedBy] else nil
		line(
			32,
			ChestCommon.rarityLabel(item.rarity) .. (if wearer then "  ·  " .. Loc.name(wearer.name) else ""),
			21,
			ChestCommon.rarityColor(item.rarity)
		)

		local quote = Game.query.forgeQuote(view, item.uid, master)
		local gradeWell = Components.skin("well", {
			name = "Grade",
			position = UDim2.fromOffset(196, 66),
			size = UDim2.new(1, -196, 0, 66),
			material = "well",
		})
		gradeWell.Parent = right
		local gl = hrow(gradeWell, 14)
		if quote then
			put(gl, 1, "+" .. item.grade, 40, C.inkLight)
			put(gl, 2, "▶", 26, C.bronze)
			put(gl, 3, "+" .. (item.grade + 1), 40, C.coinGold)
		else
			put(gl, 1, "+" .. item.grade, 40, C.coinGold)
			put(gl, 2, Words.max, 30, C.coinGold)
		end

		local v = SmithView.value(item, master, deps)
		local valueWell = Components.skin("well", {
			name = "Value",
			position = UDim2.fromOffset(196, 140),
			size = UDim2.new(1, -196, 0, 56),
			material = "well",
		})
		valueWell.Parent = right
		if v then
			local unit = if v.pct then "%" else ""
			local vl = hrow(valueWell, 10)
			put(vl, 1, v.key, 21, C.ch75)
			put(vl, 2, HubState.formatNumber(v.now) .. unit, 25, C.inkLight)
			if v.next and v.next > v.now then
				put(vl, 3, "▲" .. HubState.formatNumber(v.next - v.now) .. unit, 25, C.okGreen)
			end
		end

		if quote then
			local pc = SmithView.percents(quote)
			local cells = {
				{ word = Words.smith.great, step = "+2", pc = pc.great, color = C.coinGold },
				{ word = Words.smith.success, step = "+1", pc = pc.success, color = C.inkLight },
				{ word = Words.smith.fail, step = "±0", pc = pc.fail, color = C.inkLight },
				{ word = Words.smith.bigFail, step = "−1", pc = pc.down, color = C.warnDark },
			}
			for i, c in cells do
				local cell = Components.skin("well", {
					name = "Odds" .. i,
					position = UDim2.new((i - 1) / 4, if i == 1 then 0 else 2, 0, 208),
					size = UDim2.new(0.25, if i == 1 or i == 4 then -2 else -4, 1, -208),
					material = "well",
				})
				cell.Parent = right
				local dim = if c.pc == 0 then 0.6 else 0 -- 起きないものは薄く
				local function at(y: number, text: string, size: number, color: Color3)
					local l = put(cell, 0, text, size, color)
					l.AnchorPoint = Vector2.new(0.5, 0.5)
					l.Position = UDim2.fromScale(0.5, y)
					l.TextTransparency = dim
				end
				at(0.2, c.word, 21, C.ch75)
				at(0.47, c.step, 30, if c.pc == 0 then C.inkLight else c.color)
				at(0.78, c.pc .. "%", 25, C.inkLight)
			end
		end
	end

	-- 鍛冶の1回分の動き ----------------------------------------------------------
	local function forge(uid: string, partyIndex: number)
		if busy then
			return
		end
		busy = true
		local forged: any = nil
		local conn = Session.events:connect(function(_: string, events: { any })
			for _, ev in events do
				if ev.type == "Forged" and ev.equipmentUid == uid then
					forged = ev
				end
			end
		end)
		local answered, reply = false, nil :: any
		task.spawn(function()
			local ok, r = pcall(Session.sendAndWait, { type = "Forge", partyIndex = partyIndex, equipmentUid = uid })
			reply = if ok then r else nil
			answered = true
		end)
		local anvil = right:FindFirstChild("Anvil") :: GuiObject?
		local pic = if anvil then anvil:FindFirstChild("Picture") :: GuiObject? else nil
		for i, gap in HITS do
			-- 断られたら（表示との行き違い）そこで槌を止める
			if not alive or (answered and not (reply and reply.ok)) then
				break
			end
			Sfx.play(if i == #HITS then "smith_hit_last" else "smith_hit")
			if pic then
				Motion.shake(pic, if i == #HITS then 1.6 else 1)
				Motion.burst(pic, EMBER, if i == #HITS then 90 else 55)
			end
			task.wait(gap)
		end
		while not answered do
			task.wait()
		end
		conn.disconnect()
		if not alive then
			return
		end
		if not (reply and reply.ok and forged) then
			busy = false
			renderItem()
			renderFoot()
			local why = if reply then ERROR[reply.error or ""] else nil
			if why then
				Motion.reason(foot, why)
			end
			if presence() == nil then
				api.close()
			end
			return
		end
		-- 結果：品と残りの回数を新しくして、ハンコを押す
		local tile = tiles[uid]
		if tile then
			grade(tile, forged.to)
		end
		renderItem()
		renderFoot()
		local res = (RESULT :: any)[forged.result]
		Sfx.play(res.sound)
		anvil = right:FindFirstChild("Anvil") :: GuiObject?
		if anvil then
			local rays: ImageLabel? = nil
			if forged.result == "great" or forged.result == "success" then
				local strong = forged.result == "great"
				local newPic = anvil:FindFirstChild("Picture") :: GuiObject?
				if newPic then
					Motion.bump(newPic, if strong then 0.3 else 0.15)
				end
				Motion.burst(anvil, C.rewardGlow, if strong then 170 else 90)
				local src = Art.fx("rays")
				if strong and src and not Motion.reduced() then
					local r: ImageLabel = new("ImageLabel", {
						Name = "Rays",
						Image = src,
						ImageColor3 = C.rewardGlow,
						ImageTransparency = 0.2,
						BackgroundTransparency = 1,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.fromOffset(320, 320),
						ZIndex = 3,
						Parent = anvil,
					})
					rays = r
					TweenService:Create(
						r,
						TweenInfo.new(RESULT_HOLD, Enum.EasingStyle.Linear),
						{ Rotation = 70, ImageTransparency = 1 }
					):Play()
				end
			elseif forged.result == "down" then
				Motion.shake(anvil, 1.5)
			end
			local stamp = Motion.stamp(anvil, res.word, res.color, 168)
			for _, d in stamp:GetDescendants() do
				if d:IsA("TextLabel") then
					d.TextSize = 28 -- 共通の大きさ（枠の 1/8）では小さくて読めない
				end
			end
			-- 絵の上でも読めるよう、ハンコの語の下に暗い丸を敷く
			new("Frame", {
				Name = "Backing",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = C.ch05,
				BackgroundTransparency = 0.3,
				ZIndex = 30,
				[CHILDREN] = { Components.corner(84) },
				Parent = stamp,
			})
			task.wait(RESULT_HOLD)
			stamp:Destroy()
			if rays then
				rays:Destroy()
			end
		else
			task.wait(RESULT_HOLD)
		end
		busy = false
		if alive and forged.left <= 0 then
			api.close() -- 打ち終えた：鍛冶屋は去り、パーティは帰り始めている
		elseif alive then
			renderFoot()
		end
	end

	-- 下：残りの回数・強化石・Forge -----------------------------------------------
	renderFoot = function()
		foot:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local p = here()
		local item = picked()
		local quote = if item then Game.query.forgeQuote(view, item.uid, master) else nil
		local have = stones()
		local info: Frame = new("Frame", {
			Name = "Info",
			Size = UDim2.new(1, -(RIGHT_W + 16), 1, 0),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = foot,
		})
		if p.phase == "coming" then
			local timer, row =
				WarehouseCommon.pill("@time", Fmt.src(Words.arrivesIn) .. " " .. clock(p.arriveIn or 0), 25, nil, "tag")
			timer.Name = "Timer"
			timer.LayoutOrder = 1
			timer.Parent = info
			for _, c in row:GetChildren() do
				if c:IsA("TextLabel") and c.LayoutOrder == 2 then
					c.Name = "Clock"
				end
			end
		else
			local pill, row = WarehouseCommon.pill("", Words.smith.forgesLeft, 21, nil, "tag")
			pill.Name = "Left"
			pill.LayoutOrder = 1
			pill.Parent = info
			for i = 1, S.forgesPerVisit do
				put(row, 2 + i, "@anvil", 21, if i <= p.left then C.coinGold else C.ch28)
			end
		end
		local bag, bagRow = WarehouseCommon.pill("", tostring(have), 25, nil, "tag")
		bag.Name = "Stones"
		bag.LayoutOrder = 2
		bag.Parent = info
		stone(bagRow, 1, 36)
		if have < S.stonesPerForge then
			for _, c in bagRow:GetChildren() do
				if c:IsA("TextLabel") and c.LayoutOrder == 2 then
					c.TextColor3 = C.warnDark
				end
			end
		end

		local why = SmithView.blocked(p, item, quote, view.gold, have)
		local btn = Components.button({
			kind = if why then "disabled" else "gold",
			width = RIGHT_W,
			icon = "@anvil",
			label = Words.smith.forge,
			cost = if quote then HubState.formatNumber(quote.gold) else nil,
			name = "Forge",
			reason = if why then REASON[why] else nil,
			blocked = if why
				then { reason = Track.reasonOf(REASON[why]), target = "smith" } -- 計測（D-390）
				else nil,
			glyph = "A",
			onClick = function()
				if pick and why == nil then
					forge(pick, p.partyIndex)
				end
			end,
		})
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.fromScale(1, 0.5)
		btn.Parent = foot
		-- 費用の札に強化石も並べる
		local cost = btn:FindFirstChild("Cost", true)
		if cost and cost:IsA("GuiObject") and quote then
			if why == "gold" then
				for _, c in cost:GetChildren() do
					if c:IsA("TextLabel") and c.LayoutOrder == 2 then
						c.TextColor3 = C.warnDark
					end
				end
			end
			stone(cost, 3, 28)
			put(cost, 4, tostring(quote.stones), 23, if why == "stones" then C.warnDark else C.inkLight)
		end
	end

	renderTabs()
	renderGrid()
	renderItem()
	renderFoot()

	-- 0.5秒ごとに見直す。作り直すのは見えるものが変わったときだけ。時計は文字だけを書き換える
	local function gearKey(): string
		local view = Session.view
		local parts = {}
		for _, r in if view then SmithView.rows(view, tab) else {} do
			table.insert(parts, r.uid .. ":" .. r.item.grade)
		end
		return table.concat(parts, "|")
	end
	local function footKey(): string
		local view = Session.view
		local p = here()
		return table.concat({ tostring(view and view.gold), tostring(stones()), p.phase, tostring(p.left) }, ":")
	end
	local lastGear, lastFoot = gearKey(), footKey()
	task.spawn(function()
		while alive do
			task.wait(0.5)
			if alive and not busy then
				local p = presence()
				if p == nil then
					api.close() -- 去った
					return
				end
				local g, f = gearKey(), footKey()
				if g ~= lastGear then
					lastGear = g
					-- 鍛冶でグレードだけが変わったときは、格子の文字はもう直してある。並びが変わる倉庫の側も次に開くまで動かさない
					local same = pick ~= nil and tiles[pick] ~= nil
					for _, r in if Session.view then SmithView.rows(Session.view, tab) else {} do
						local tile = tiles[r.uid]
						if tile then
							grade(tile, r.item.grade)
						else
							same = false
						end
					end
					if not same or picked() == nil then
						renderGrid()
						renderItem()
					end
				end
				if f ~= lastFoot then
					lastFoot = f
					renderFoot()
				elseif p.phase == "coming" then
					local label = foot:FindFirstChild("Clock", true)
					if label and label:IsA("TextLabel") then
						label.Text = Fmt.src(Words.arrivesIn) .. " " .. clock(p.arriveIn or 0)
					end
				end
			end
		end
	end)
	return {
		frame = frame,
		destroy = function()
			alive = false
		end,
	}
end

Nav.register("Smith", build)

return {}
