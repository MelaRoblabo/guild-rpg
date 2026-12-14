--!strict
-- S-31a 開封（D-351）。宝箱を開けてから受け取り終えるまでを、この1画面で行う（獲得の画面・結果の画面はなくした）。
--   左：獲得物の一覧（スクロール）。先頭に Gold（パーティが持ち帰った分を含む）と道具、続いて宝箱をレアリティごとに閉じた絵で並べる
--       （開ける前からレアリティを見せる：D-087 を変更）。
--   開く順：レアリティの低い宝箱から。中身が自動売却だけの宝箱は速く開き、右の詳細に品の名前だけ流す（絵は読まない）。
--       倉庫へ行く品が出た宝箱は遅くし、右に絵つきで出し、マスもその装備の絵に変わる。1箱の中身の数だけマスが分かれる。
--       演出つき（D-317 の門を通った品）の宝箱は最後に回し、レア演出（ChestReveal）を1つずつ見せてから戻る。ここでは Equip を出さない。
--       演出つきが2つ以上なら、その前に当たりのマスを1つずつ金に光らせ、真ん中に「2 Rare Chests!」を出して数を知らせる。
--       一覧の段（D-363）の品が出た宝箱は、開く番にそのマスが光って揺れながら大きくなり、開いた絵に変わって画面が揺れる（chest/ListGlint）。
--   開き終わったら：自動売却の品はその場でゴールドのマス（上に売値）になり、空の宝箱は消える。ゴールドのマスを押すと
--       右にその装備の詳細と Keep。Keep でマスがその装備の絵に戻る（倉庫へ）。ゴールドに変わるのは Done を押したとき。
--       付けると強くなる装備のマスには ▲ の印。装備のマスを押すと右に詳細と Equip。Equip で「だれに付けるか」（ChestEquip）。
--   右下の Done：下の Warehouse と Gold の数字を数え上げてから閉じる（ゴールドはサーバーで先に入っているが、ここまで見せない）。
--   触ると速まる・長押しで飛ばす（D-218 ④）。開いている間の × は残りを一気に開ける。

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local ChestCommon = require("./ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local ListGlint = require("../../chest/ListGlint")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Guide = require("../../hub/Guide")
local Upgrades = require("../../chest/Upgrades")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
local T = Tokens.text
local I = ChestCommon.icon
local W = Words.chestOpen
local new = Create.new
local CHILDREN = Create.Children

-- 画面の動きの秒（ゲームの数値ではない）
local FAST = 0.06 -- 自動売却だけの宝箱1つ
local FAST_TOTAL = 3 -- 速い宝箱を全部開ける秒の上限
local SLOW = 0.5 -- 倉庫へ行く品が出た宝箱1つ
local HOLD_SKIP = 0.6 -- 長押しで飛ばすまで
local CELL = 76
local DETAIL_W = 400
local CARD_PIC = 120 -- 右の詳細の装備の絵（面の低い端末でも、下の比べる棒と Equip まで収まる大きさ）
local CARD_H = CARD_PIC + 10
local COMPARE_H = 40 -- 詳細の比べる棒の行（棒 32 が入る高さ）
local STRONGER_H = 22 -- その上の「Stronger for 名前」の1行（文字の余白は上の行の間に入る）
local ODDS_H = 40 -- 札の下の凄さの数字「1/N」の行（D-400）
local FEED_LINES = 8
local GOLD_FLY_COINS = 5 -- Done で Gold のマスから所持金へ飛ばす金貨の数
local SOLD_FLY_MAX = 40 -- Done で見えている売却のマスから飛ばす金貨の上限（それより多いマスは飛ばさずに空にする）
local SLOT_WORD = { weapon = "Weapon", armor = "Armor", sub = "Accessory" }
-- 演出つきの宝箱が2つ以上のときの知らせ（レア演出の前）
local RARE_STEP = 0.28 -- 当たりのマスが1つずつ光る間隔
local RARE_HOLD = 1.1 -- 「2 Rare Chests!」を見せておく秒
local RARE_BANNER_H = 120
local RARE_NUMBER = 72 -- 数の文字の大きさ

type Cell = {
	frame: Frame,
	kind: string, -- gold / item / chest / equip / sold / temp / full
	count: TextLabel,
	top: TextLabel,
	uid: string?,
	itemId: string?,
}

local function build(params: any?, api: Nav.Api): Nav.Built
	local batch: ChestCommon.Batch = (params :: any).batch
	local band = Root.bandBottom()
	local frame = Screen.scene("ChestOpening")
	local alive = true
	local finished = false
	local closing = false
	local top = band + 76 -- 右上の × の下から（× が右の詳細の題に重ならない）
	local height = Screen.fitAboveActions(top, 720 - top - 112) -- 右下の Done の上に隙間を残す（iPhone などの低い画面）

	-- 左：獲得物の一覧 -------------------------------------------------------
	local gridPanel, gridContent = Components.panel({
		size = UDim2.new(1, -(40 + 24 + DETAIL_W + 40), 0, height),
		position = UDim2.fromOffset(40, top),
		dark = true,
	})
	gridPanel.Name = "Grid"
	gridPanel.Parent = frame
	local scroll: ScrollingFrame = new("ScrollingFrame", {
		Name = "Cells",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		[CHILDREN] = {
			new("UIGridLayout", {
				CellSize = UDim2.fromOffset(CELL, CELL),
				CellPadding = UDim2.fromOffset(8, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Components.padding(12, 12, 4, 4), -- 上と右は ▲ の印がはみ出す分
		},
		Parent = gridContent,
	})

	-- 右：詳細 ---------------------------------------------------------------
	local detailPanel, detail = Components.panel({
		size = UDim2.fromOffset(DETAIL_W, height),
		position = UDim2.new(1, -40, 0, top),
		anchor = Vector2.new(1, 0),
		dark = true,
	})
	detailPanel.Name = "Detail"
	detailPanel.Parent = frame

	-- 下：倉庫と所持金（Done まで開ける前の数字のまま） ------------------------
	local view0 = Session.view
	local cap = if view0 then view0.expansions.warehouseSize else 0
	local whBefore = batch.warehouseBefore or (if view0 then Inventory.warehouseUsage(view0) else 0)
	local goldBefore = batch.goldBefore or (if view0 then view0.gold else 0)
	local tray: Frame = new("Frame", {
		Name = "Tray",
		Position = UDim2.fromOffset(40, top + height + 16), -- 一覧の面のすぐ下（右の Done と同じ段）
		Size = UDim2.fromOffset(560, 72),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = frame,
	})
	local function trayChip(order: number, icon: string, text: string, color: Color3): (Frame, TextLabel)
		local chip = Components.chip(icon, text, color)
		chip.LayoutOrder = order
		chip.Parent = tray
		local label: TextLabel? = nil
		for _, d in chip:GetDescendants() do
			if d:IsA("TextLabel") and (d.Text == text or d.Text == Loc.src(text)) then
				label = d
			end
		end
		return chip, label :: TextLabel
	end
	local function whText(n: number): string
		return string.format("%s %d / %d", Loc.src(W.warehouse), n, cap)
	end
	local whChip, whLabel = trayChip(1, I.warehouse, whText(whBefore), C.bronzeHi)
	local goldChip, goldLabel = trayChip(2, I.gold, HubState.formatNumber(goldBefore), C.coinGold)
	goldLabel.TextColor3 = C.numHi
	local actions = Screen.actionRow(frame)

	-- マス -------------------------------------------------------------------
	local cells: { Cell } = {}
	local function cellImage(cell: Cell, image: string?, inset: number?)
		for _, d in cell.frame:GetChildren() do
			if d:IsA("ImageLabel") or d.Name == "Glyph" then
				d:Destroy()
			end
		end
		if image then
			Art.put(cell.frame, image, { inset = inset or 6 })
		end
	end
	local function cellGlyph(cell: Cell, glyph: string, color: Color3)
		cellImage(cell, nil)
		local g = Components.text({ text = glyph, size = 40, color = color, font = Tokens.font.number })
		g.Name = "Glyph"
		g.AutomaticSize = Enum.AutomaticSize.None
		g.Size = UDim2.fromScale(1, 1)
		g.Parent = cell.frame
	end
	local onTap: (Cell) -> () = function(_c: Cell) end
	local function newCell(order: number, kind: string, rarity: number?): Cell
		local f: Frame = new("Frame", {
			Name = kind,
			LayoutOrder = order,
			BackgroundColor3 = C.ch16,
			[CHILDREN] = {
				Components.corner(10),
				Components.stroke(if rarity then ChestCommon.rarityColor(rarity) else C.ch28, 2),
			},
			Parent = scroll,
		})
		local count = Components.text({ text = "", size = 21, color = C.inkLight, font = Tokens.font.number })
		count.Name = "Count"
		count.AnchorPoint = Vector2.new(1, 1)
		count.Position = UDim2.new(1, -4, 1, -2)
		count.ZIndex = 4
		count.TextStrokeTransparency = 0.3
		count.Parent = f
		local topText = Components.text({ text = "", size = 21, color = C.numHi, font = Tokens.font.number })
		topText.Name = "Top"
		topText.AnchorPoint = Vector2.new(0.5, 0)
		topText.Position = UDim2.new(0.5, 0, 0, 2)
		topText.ZIndex = 4
		topText.TextStrokeTransparency = 0.3
		topText.Parent = f
		-- 数字はふだん 21（文字の最小）。マスに入らない長い数（+12,345 など）のときだけ縮めて収める
		for _, t in { count, topText } do
			t.AutomaticSize = Enum.AutomaticSize.None
			t.Size = UDim2.new(1, -6, 0, 24)
			t.TextScaled = true
			new("UITextSizeConstraint", { MaxTextSize = 21, MinTextSize = 12, Parent = t })
		end
		count.TextXAlignment = Enum.TextXAlignment.Right
		local cell: Cell = { frame = f, kind = kind, count = count, top = topText }
		local hit: TextButton = new("TextButton", {
			Name = "Hit",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 6,
			Parent = f,
		})
		hit.Activated:Connect(function()
			if finished then
				onTap(cell)
			end
		end)
		table.insert(cells, cell)
		return cell
	end
	local function removeCell(cell: Cell)
		local i = table.find(cells, cell)
		if i then
			table.remove(cells, i)
		end
		cell.frame:Destroy()
	end
	local selectedFrame: Frame? = nil
	local function markSelected(cell: Cell?)
		if selectedFrame then
			local s = selectedFrame:FindFirstChild("Selected")
			if s then
				s:Destroy()
			end
		end
		selectedFrame = if cell then cell.frame else nil
		if cell then
			local st = Components.stroke(C.inkWhite, 4)
			st.Name = "Selected"
			st.Parent = cell.frame
		end
	end

	-- 先頭：Gold と道具 -------------------------------------------------------
	local goldCash = batch.haulGold or 0
	local goldCell = newCell(1, "gold")
	cellImage(goldCell, Art.reward("gold"), 8)
	if Art.reward("gold") == nil then
		cellGlyph(goldCell, I.gold, C.coinGold)
	end
	local function setGold()
		goldCell.count.Text = "+" .. HubState.formatShort(goldCash) -- マスは狭いので長い数は 12.3K の形
	end
	setGold()
	local itemCells: { [string]: Cell } = {}
	local itemCounts: { [string]: number } = {}
	local function addItem(id: string, n: number)
		itemCounts[id] = (itemCounts[id] or 0) + n
		local c = itemCells[id]
		if c == nil then
			c = newCell(20 + #cells, "item")
			c.itemId = id
			cellImage(c, Art.item(id), 6)
			itemCells[id] = c
		end
		c.count.Text = "×" .. HubState.formatShort(itemCounts[id])
	end
	for id, n in batch.haulItems or {} do
		if n > 0 then
			addItem(id, n)
		end
	end

	-- 宝箱：レアリティの低い順に閉じた絵で -------------------------------------
	local all = {}
	for _, r in batch.normal do
		table.insert(all, r)
	end
	for _, r in batch.special do
		table.insert(all, r)
	end
	table.sort(all, function(a, b)
		if (a.rank or 0) ~= (b.rank or 0) then
			return (a.rank or 0) < (b.rank or 0)
		end
		return (a.order or 0) < (b.order or 0)
	end)
	local chestCell: { [any]: Cell } = {}
	local baseOrder: { [any]: number } = {}
	for i, r in all do
		local order = 1000 + i * 10
		baseOrder[r] = order
		local c = newCell(order, "chest", r.rank)
		cellImage(c, Art.chest(r.rank, false), 4)
		chestCell[r] = c
	end
	if batch.stoppedBy == "WAREHOUSE_FULL" then
		local c = newCell(1000000, "full")
		cellGlyph(c, "⚠", C.warn)
	end
	-- 開ける順：演出なしをレアリティの低い順、演出つきは最後（D-317・D-340 の並びのまま）
	local sequence = {}
	for _, r in all do
		if not r.effect then
			table.insert(sequence, r)
		end
	end
	for _, r in batch.special do
		table.insert(sequence, r)
	end

	-- 右の詳細：開いている間は名前を流す -----------------------------------------
	-- 中身だけを消す（面の余白 UIPadding は残す。消すと名前・文字が面の縁にくっついてはみ出す）
	local function clearDetail()
		for _, c in detail:GetChildren() do
			if not c:IsA("UIPadding") then
				c:Destroy()
			end
		end
	end
	local feedLines: { TextLabel } = {}
	local feedHead: TextLabel? = nil
	local feedCard: Frame? = nil
	local feedList: Frame? = nil
	local function startFeed()
		clearDetail()
		feedHead = Components.text({ text = "", size = T.label, color = C.inkLight, font = Tokens.font.number });
		(feedHead :: TextLabel).Position = UDim2.fromOffset(4, 0);
		(feedHead :: TextLabel).Parent = detail
		feedCard = new("Frame", {
			Name = "Card",
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(1, 0, 0, CARD_H + ODDS_H),
			BackgroundTransparency = 1,
			Parent = detail,
		})
		feedList = new("Frame", {
			Name = "Lines",
			Position = UDim2.fromOffset(0, 40 + CARD_H + ODDS_H + 10),
			Size = UDim2.new(1, 0, 1, -(40 + CARD_H + ODDS_H + 10)),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = detail,
		})
	end
	local lineOrder = 0
	local function feedLine(text: string, color: Color3)
		if feedList == nil then
			return
		end
		lineOrder -= 1
		local l = Components.text({ text = text, size = 21, color = color, font = Tokens.font.bodyStrong })
		l.LayoutOrder = lineOrder
		l.Parent = feedList
		table.insert(feedLines, 1, l)
		while #feedLines > FEED_LINES do
			local old = table.remove(feedLines)
			if old then
				old:Destroy()
			end
		end
	end
	-- 凄さの数字「1/N」（D-400）：品の中身だけで決まる。開封の画面では動きも音もなしで出す
	local function oddsLine(parent: Instance, y: number, item: any): boolean
		local n = ChestFx.odds(item, master)
		local label = Components.text({
			text = "",
			size = 32, -- 詳細の高さが足りない端末でもエンチャントの行と比べる棒を入れるため 38 → 32
			color = C.rewardGlow,
			font = Tokens.font.number,
			xAlign = Enum.TextXAlignment.Left,
		})
		label.Name = "Odds"
		label.Position = UDim2.fromOffset(4, y)
		label.Parent = parent
		label.Text = "1/" .. HubState.formatNumber(n) -- この画面では数え上げず音も鳴らさない（品を押すたびに鳴ると煩わしい。2026-12-06）
		return true
	end
	-- 装備の大きな札（開いている間の倉庫行きの品・押したときの詳細）
	local function bigCard(parent: Instance, item: any, y: number): Frame
		local card: Frame = new("Frame", {
			Name = "ItemCard",
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, CARD_H),
			BackgroundTransparency = 1,
			Parent = parent,
		})
		-- 絵の下地はくぼみの部品（D-395）。エンチャントのランクは面の色（D-316）、レアリティは縁の輪で残す
		local pic, picFill = ChestCommon.equipWell(item, {
			name = "Picture",
			size = UDim2.fromOffset(CARD_PIC, CARD_PIC),
			ring = 4,
		})
		pic.Parent = card
		Art.put(picFill, Art.equip(item), { inset = 10 })
		local nm = Components.text({
			text = WarehouseCommon.fullName(item),
			size = T.label,
			color = C.inkLight,
			font = Tokens.font.display,
			xAlign = Enum.TextXAlignment.Left,
		})
		nm.AutomaticSize = Enum.AutomaticSize.Y
		nm.Position = UDim2.fromOffset(CARD_PIC + 12, 0)
		nm.Size = UDim2.new(1, -(CARD_PIC + 12), 0, 0)
		nm.TextWrapped = true
		nm.Parent = card
		local base = master.equipmentBases[item.baseId]
		local rr = master.raw.Rarities[item.rarity]
		local tag = Components.text({
			text = ChestCommon.rarityShape(item.rarity)
				.. " "
				.. (if rr then rr.nameEn else "")
				.. "  ·  "
				.. (if base then SLOT_WORD[base.slot] or "" else ""),
			size = T.caption,
			color = ChestCommon.rarityColor(item.rarity),
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		tag.Position = UDim2.fromOffset(CARD_PIC + 12, 56)
		tag.Parent = card
		local vals = WarehouseCommon.values(item)
		local row: Frame = new("Frame", {
			Position = UDim2.fromOffset(CARD_PIC + 12, 84),
			Size = UDim2.new(1, -(CARD_PIC + 12), 0, 40),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = card,
		})
		for k, v in vals do
			if k <= 2 and v.icon ~= WarehouseCommon.icon.modifier then
				local pill = WarehouseCommon.pill(v.icon, v.text, 21, nil, "tag")
				pill.LayoutOrder = k
				pill.Parent = row
			end
		end
		return card
	end

	-- 開く --------------------------------------------------------------------
	local speed = 1
	local skip = false
	local holding = false
	local revealSkipAll = false
	local soldTemps: { Cell } = {}
	local equipCells: { [string]: Cell } = {}
	local function equipCell(uid: string, order: number): Cell?
		local v = Session.view
		local item = v and v.equipment[uid]
		if item == nil then
			return nil
		end
		local c = newCell(order, "equip", item.rarity)
		c.uid = uid
		c.frame.BackgroundColor3 = ChestCommon.equipBg(item, C.ch13)
		cellImage(c, Art.equip(item), 6)
		equipCells[uid] = c
		return c
	end

	-- 開いているマスが見えるように、一覧を送る（多いとき：D-351）
	local function scrollTo(cell: Cell)
		local abs = cell.frame.AbsoluteSize.X
		if abs <= 0 then
			return
		end
		local scale = abs / CELL
		local y = (cell.frame.AbsolutePosition.Y - scroll.AbsolutePosition.Y) / scale + scroll.CanvasPosition.Y
		local view = scroll.AbsoluteSize.Y / scale
		if y < scroll.CanvasPosition.Y or y + CELL > scroll.CanvasPosition.Y + view then
			scroll.CanvasPosition = Vector2.new(0, math.max(0, y - view / 2))
		end
	end

	local function openOne(r: any, k: number, total: number)
		local c = chestCell[r]
		local order = baseOrder[r] or (1000 + k * 10)
		local v = Session.view
		local keptN = #(r.equipmentUids or {})
		local slow = keptN > 0 and not skip
		if feedHead then
			(feedHead :: TextLabel).Text = Loc.fmt(W.opening, k, total)
		end
		-- 一覧の段（D-363）：門を通ったが 3D の舞台へ行かない品が出た宝箱は、マスが光って開いてから中身に分かれる
		if c and r.fxLevel == ChestFx.LIST and not skip then
			scrollTo(c)
			ListGlint.play(c.frame, function()
				cellImage(c, Art.chest(r.rank, true), 4)
			end, frame)
		end
		if c then
			removeCell(c)
			if not skip and r.fxLevel ~= ChestFx.LIST then
				Sfx.play("chest_open_small") -- 演出なしで1つ開く（一覧の段は ListGlint の見せ方）
			end
		end
		local sub = 0
		for _, uid in r.equipmentUids or {} do
			sub += 1
			local ec = equipCell(uid, order + sub)
			if ec and slow then
				Motion.bump(ec.frame, 0.15)
			end
			local item = v and v.equipment[uid]
			if item and feedCard and not skip then
				(feedCard :: Frame):ClearAllChildren()
				bigCard(feedCard :: Frame, item, 0)
				oddsLine(feedCard :: Frame, CARD_H + 4, item)
			end
		end
		for _, e in r.autoSold or {} do
			sub += 1
			local t = newCell(order + sub, "temp", e.rarity)
			t.uid = e.uid -- 開き終わったらゴールドのマスになる（D-351）
			t.frame.BackgroundColor3 = C.ch13
			cellImage(t, Art.chest(r.rank, true), 8)
			table.insert(soldTemps, t)
			if not skip then
				feedLine(ChestCommon.itemName(e), ChestCommon.rarityColor(e.rarity))
			end
		end
		if sub == 0 then
			local t = newCell(order + 1, "temp", r.rank)
			cellImage(t, Art.chest(r.rank, true), 8)
			table.insert(soldTemps, t)
		end
		local last = cells[#cells]
		if last and not skip then
			task.defer(scrollTo, last)
		end
		goldCash += (r.gold or 0) + (r.soldItemsGold or 0)
		setGold()
		for id, n in r.items or {} do
			if n > 0 then
				addItem(id, n)
			end
		end
		if not skip then
			task.wait((if slow then SLOW else math.min(FAST, FAST_TOTAL / math.max(1, total))) / speed)
		end
	end

	-- 演出つきの宝箱：レア演出の画面を開き、閉じたら戻る
	local function revealOne(r: any, k: number, total: number)
		local index = table.find(batch.special, r) or 1
		if revealSkipAll then
			openOne(r, k, total)
			return
		end
		local done = false
		Nav.open("ChestReveal", {
			batch = batch,
			index = index,
			onDone = function(skipRest: boolean)
				if skipRest then
					revealSkipAll = true
				end
				done = true
			end,
		})
		while alive and not done do
			task.wait()
		end
		local wasSkip = skip
		skip = true -- 明かした品は絵つきでマスに出すだけ（右の札は出さない）
		openOne(r, k, total)
		skip = wasSkip
	end

	-- 演出つきの宝箱が2つ以上：レア演出の前に「いくつ当たったか」を見せる。
	-- 当たりのマスが1つずつ金に光って弾み（光ったまま順番を待つ）→ 真ん中に「2 Rare Chests!」。
	-- 同じ演出が2回流れて「繰り返した？」と見えないように、先に数を知らせる
	local function announceRares()
		local rares = {}
		for _, r in batch.special do
			if r.effect then
				table.insert(rares, r)
			end
		end
		local n = #rares
		if n < 2 or revealSkipAll or not alive then
			return
		end
		local reduced = Motion.reduced()
		for _, r in rares do
			local c = chestCell[r]
			if c then
				scrollTo(c)
				local stroke = c.frame:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = C.rewardGlow
					stroke.Thickness = 4
				end
				c.frame.BackgroundColor3 = C.ch16:Lerp(C.rewardGlow, 0.25)
				Motion.bump(c.frame, 0.25)
				Motion.burst(c.frame, C.rewardGlow, CELL * 1.2)
				Sfx.play("chest_hold_up")
			end
			if not reduced and not skip then
				task.wait(RARE_STEP / speed)
			end
			if not alive then
				return
			end
		end
		local banner: Frame = new("Frame", {
			Name = "RareCount",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, RARE_BANNER_H),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch10,
			ZIndex = 40,
			[CHILDREN] = {
				Components.corner(RARE_BANNER_H / 2),
				Components.stroke(C.rewardGlow, 3),
				Components.padding(0, 48, 0, 44),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 18),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = frame,
		})
		local number = Components.text({
			text = tostring(n),
			size = RARE_NUMBER,
			color = C.rewardGlow,
			font = Tokens.font.number,
			stroke = true,
		})
		number.LayoutOrder = 1
		number.ZIndex = 41
		number.Parent = banner
		local word =
			Components.text({ text = W.rareChests, size = T.display, color = C.inkLight, font = Tokens.font.display })
		word.LayoutOrder = 2
		word.ZIndex = 41
		word.Parent = banner
		local grow: UIScale = new("UIScale", { Scale = if reduced then 1 else 0.6, Parent = banner })
		if not reduced then
			TweenService
				:Create(grow, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
				:Play()
		end
		Sfx.play("chest_swarm")
		Sfx.play("fx_count_end")
		task.delay(0.2, function()
			if number.Parent then
				Motion.bump(number, 0.4)
				Motion.burst(number, C.rewardGlow, 160)
			end
		end)
		task.wait((if skip then 0.4 else RARE_HOLD) / speed)
		if not reduced and banner.Parent then
			TweenService
				:Create(grow, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
				:Play()
			task.wait(0.15)
		end
		banner:Destroy()
	end

	-- 開き終わった：自動売却の品はその場でゴールドのマス（上に売値）になる。空の宝箱は消す。強くなる品に ▲ ----
	-- ゴールドに変わるのは Done を押したとき（D-351）。それまでは Keep で装備に戻せる
	local soldCells: { Cell } = {}
	local function entryOf(uid: string?): any?
		local v = Session.view
		local b = v and v.chestBatch
		for _, e in (b and b.entries) or {} do
			if e.uid == uid then
				return e
			end
		end
		return nil
	end
	local function toGoldCell(c: Cell)
		local e = entryOf(c.uid)
		c.kind = "soldItem"
		c.frame.Name = "soldItem"
		c.frame.BackgroundColor3 = C.ch28
		cellImage(c, Art.reward("gold"), 12)
		c.top.Text = if e then "+" .. HubState.formatShort(e.price) else ""
		table.insert(soldCells, c)
	end
	local function refreshBadges()
		local v = Session.view
		if v == nil then
			return
		end
		for uid, c in equipCells do
			for _, n in { "Badge", "Worn" } do
				local b = c.frame:FindFirstChild(n)
				if b then
					b:Destroy()
				end
			end
			local item = v.equipment[uid]
			if item and item.equippedBy then
				local mark = Components.text({ text = "✓", size = 21, color = C.okGreen, font = Tokens.font.number })
				mark.Name = "Worn"
				mark.AnchorPoint = Vector2.new(0, 0)
				mark.Position = UDim2.fromOffset(4, 2)
				mark.ZIndex = 5
				mark.TextStrokeTransparency = 0.2
				mark.Parent = c.frame
			elseif item and #Upgrades.forItem(v, uid, master, ChestCommon.deps) > 0 then
				-- 付けると強くなる：右上の ▲（D-351）
				local b: Frame = new("Frame", {
					Name = "Badge",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(1, -6, 0, 6),
					Size = UDim2.fromOffset(26, 26),
					BackgroundColor3 = C.okGreen,
					ZIndex = 5,
					[CHILDREN] = { Components.corner(13), Components.stroke(C.ch13, 2) },
					Parent = c.frame,
				})
				local t = Components.text({ text = "▲", size = 15, color = C.inkDark, font = Tokens.font.number })
				t.AutomaticSize = Enum.AutomaticSize.None
				t.Size = UDim2.fromScale(1, 1)
				t.ZIndex = 6
				t.Parent = b
			end
		end
	end

	-- 詳細（押したマス） ----------------------------------------------------------
	local showDetail: (Cell?) -> ()
	local function hint()
		clearDetail()
		local t = Components.text({ text = W.tapHint, size = T.label, color = C.inkMid, font = Tokens.font.bodyStrong })
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Parent = detail
	end
	local function lineText(parent: Instance, y: number, text: string, color: Color3, size: number?): TextLabel
		local l = Components.text({
			text = text,
			size = size or 19,
			color = color,
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Position = UDim2.fromOffset(4, y)
		l.Size = UDim2.new(1, -8, 0, 0)
		l.TextWrapped = true
		l.Parent = parent
		return l
	end
	-- 札の下の行を上から順に積む枠（エンチャントの行は数で高さが変わるので、決まった y に置かない：D-410）。
	-- 下の Equip・Keep（高さ 66）と重ならないよう、下に reserve だけ空ける。低い画面で入りきらない分はスクロールで見せる
	local function stackAt(y: number, reserve: number): (ScrollingFrame, (GuiObject) -> ())
		local box: ScrollingFrame = new("ScrollingFrame", {
			Name = "Lines",
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 1, -(y + reserve)),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.inkMid,
			VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = detail,
		})
		local order = 0
		return box, function(g: GuiObject)
			order += 1
			g.LayoutOrder = order
			g.Parent = box
		end
	end
	local function placeEnchant(push: (GuiObject) -> (), item: any)
		local enchant = ChestCommon.enchantLabel(item, 17, true)
		if enchant then
			enchant.TextXAlignment = Enum.TextXAlignment.Left
			enchant.Size = UDim2.new(1, -8, 0, 0)
			push(enchant)
		end
	end
	showDetail = function(cell: Cell?)
		markSelected(cell)
		if cell == nil then
			hint()
			return
		end
		clearDetail()
		local v = Session.view
		if v == nil then
			return
		end
		if cell.kind == "equip" and cell.uid then
			local item = v.equipment[cell.uid]
			if item == nil then
				hint()
				return
			end
			bigCard(detail, item, 0)
			local y = CARD_H + 10
			if oddsLine(detail, y - 6, item) then
				y += ODDS_H - 6
			end
			if item.equippedBy then
				local box, push = stackAt(y, 0)
				placeEnchant(push, item)
				local who = v.adventurers[item.equippedBy]
				push(lineText(box, 0, Loc.fmt(W.equippedBy, if who then Loc.name(who.name) else ""), C.okGreen, 21))
				return
			end
			-- 比べる棒は Equip のすぐ上に固定する（エンチャントの行が長くても切れない。入りきらないのは上の行のスクロールで見せる）
			local best = Upgrades.forItem(v, item.uid, master, ChestCommon.deps)[1]
			local reserve = if best then 78 else 74 -- 棒は Equip から 4 離す
			if best then
				local row = ChestCommon.compareRow(best.slot, best.value, best.current)
				row.AnchorPoint = Vector2.new(0, 1)
				row.Position = UDim2.new(0, 0, 1, -reserve)
				row.Size = UDim2.new(1, 0, 0, COMPARE_H)
				row.Parent = detail
				reserve += COMPARE_H + 4
				-- 「誰が強くなるか」の1行も棒のすぐ上に（棒と1組で読む）
				local adv = v.adventurers[best.advUid]
				local who = lineText(detail, 0, Loc.fmt(W.stronger, if adv then Loc.name(adv.name) else ""), C.up, 21)
				who.AnchorPoint = Vector2.new(0, 1)
				who.Position = UDim2.new(0, 4, 1, -reserve)
				reserve += STRONGER_H
			end
			local _, push = stackAt(y, reserve)
			placeEnchant(push, item)
			local equip = Components.button({
				kind = if best then "gold" else "brown",
				width = DETAIL_W - 60,
				height = 66,
				icon = "@slot_" .. (master.equipmentBases[item.baseId].slot or "weapon"),
				label = Words.equip,
				name = "Equip",
				onClick = function()
					Nav.open("ChestEquip", {
						itemUid = item.uid,
						onDone = function()
							refreshBadges()
							showDetail(cell)
						end,
					})
				end,
			})
			equip.AnchorPoint = Vector2.new(0.5, 1)
			equip.Position = UDim2.new(0.5, 0, 1, -4)
			equip.Parent = detail
			if best and Guide.is("equip") then
				Guide.mark(equip, true, 18, true) -- 初回の誘導：Equip（D-244 ①・D-246 ①）
			end
		elseif cell.kind == "soldItem" and cell.uid then
			-- 自動売却の品：装備の詳細と売値、Keep で装備に戻す（D-351）
			local e = entryOf(cell.uid)
			if e == nil then
				hint()
				return
			end
			bigCard(detail, e.item, 0)
			local y = CARD_H + 10
			if oddsLine(detail, y - 6, e.item) then
				y += ODDS_H - 6
			end
			local box, push = stackAt(y, 74)
			placeEnchant(push, e.item)
			push(lineText(box, 0, Loc.fmt(W.sellsFor, HubState.formatNumber(e.price)), C.numHi, 21))
			push(lineText(box, 0, W.autoSoldNote, C.inkMid, 17))
			local keep = Components.button({
				kind = "gold",
				width = DETAIL_W - 60,
				height = 66,
				icon = I.warehouse,
				label = W.keep,
				name = "Keep",
			})
			keep.AnchorPoint = Vector2.new(0.5, 1)
			keep.Position = UDim2.new(0.5, 0, 1, -4)
			keep.Parent = detail
			local face = keep:FindFirstChild("Face") :: GuiButton?
			if face then
				face.Activated:Connect(function()
					local res = Session.sendAndWait({ type = "KeepAutoSold", equipmentUid = cell.uid })
					if not (res and res.ok) then
						Motion.reason(keep, if res and res.error == "NOT_ENOUGH_GOLD" then W.noGold else W.noRoom)
						return
					end
					-- マスがゴールドからその装備の絵に変わる
					local i = table.find(soldCells, cell)
					if i then
						table.remove(soldCells, i)
					end
					local vv = Session.view
					local item = vv and vv.equipment[cell.uid :: string]
					cell.kind = "equip"
					cell.frame.Name = "equip"
					cell.top.Text = ""
					if item then
						cell.frame.BackgroundColor3 = ChestCommon.equipBg(item, C.ch13)
						cellImage(cell, Art.equip(item), 6)
					end
					equipCells[cell.uid :: string] = cell
					Motion.bump(cell.frame, 0.2)
					refreshBadges()
					showDetail(cell)
				end)
			end
		elseif cell.kind == "gold" then
			lineText(detail, 0, "+" .. HubState.formatNumber(goldCash) .. " " .. Fmt.src(W.gold), C.numHi, T.title)
			local y = 56
			if (batch.haulGold or 0) > 0 then
				lineText(detail, y, Loc.fmt(W.partyGold, HubState.formatNumber(batch.haulGold or 0)), C.inkLight)
				y += 30
			end
			local s = batch.summary
			if s and s.goldFound > 0 then
				lineText(detail, y, Loc.fmt(Words.chestResult.found, HubState.formatNumber(s.goldFound)), C.inkLight)
				y += 30
			end
			if s and s.goldMaterials > 0 then
				lineText(
					detail,
					y,
					Loc.fmt(Words.chestResult.materials, HubState.formatNumber(s.goldMaterials)),
					C.inkLight
				)
			end
		elseif cell.kind == "item" and cell.itemId then
			local def = master.items[cell.itemId]
			-- 絵の下地はくぼみの部品（D-395）
			local pic, picFill =
				Components.skin("well", { size = UDim2.fromOffset(CARD_PIC, CARD_PIC), material = "well" })
			pic.Parent = detail
			Art.put(picFill, Art.item(cell.itemId), { inset = 10 })
			local nm = lineText(detail, 0, (if def then def.nameEn or def.name else cell.itemId), C.inkLight, T.label)
			nm.Position = UDim2.fromOffset(CARD_PIC + 12, 0)
			nm.Size = UDim2.new(1, -(CARD_PIC + 16), 0, 0)
			local cnt = lineText(detail, 0, "×" .. (itemCounts[cell.itemId] or 0), C.inkMid, T.label)
			cnt.Position = UDim2.fromOffset(CARD_PIC + 12, 70)
			cnt.Size = UDim2.new(1, -(CARD_PIC + 16), 0, 0)
			if def and def.descEn then
				lineText(detail, CARD_H + 4, def.descEn, C.inkLight)
			end
			if def and def.useEn then
				lineText(detail, CARD_H + 90, Fmt.src(Words.itemInfo.useAt) .. ": " .. Fmt.src(def.useEn), C.inkMid, 17)
			end
		elseif cell.kind == "full" then
			lineText(detail, 0, W.warehouseFull, C.warn, T.label)
		else
			hint()
		end
	end
	onTap = function(cell: Cell)
		showDetail(cell)
	end

	local function finish()
		if finished then
			return
		end
		finished = true
		local soldAny = false
		for _, t in soldTemps do
			if t.uid then
				soldAny = true
				toGoldCell(t)
			else
				removeCell(t) -- 空の宝箱
			end
		end
		table.clear(soldTemps)
		if soldAny then
			Sfx.play("chest_autosell") -- 自動売却の品がゴールドのマスに変わった
		end
		refreshBadges()
		-- 最初に見せる詳細：強くなる品があればそれ（初回の誘導の Equip もここ）
		local first: Cell? = nil
		local v = Session.view
		for _, c in cells do
			if c.kind == "equip" and c.uid and v and #Upgrades.forItem(v, c.uid, master, ChestCommon.deps) > 0 then
				if first == nil or c.frame.LayoutOrder < first.frame.LayoutOrder then
					first = c
				end
			end
		end
		if first == nil and Guide.is("equip") then
			Guide.done("equip") -- 強くなる品がなければ、Equip の段は済んだ扱い（D-244 ①）
		end
		showDetail(first)
		-- 右下：Done
		local done = Components.button({
			kind = "gold",
			width = 280,
			label = Words.done,
			name = "Done",
			glyph = "A",
			onClick = function()
				if closing then
					return
				end
				closing = true
				Session.send({ type = "CloseChestBatch" })
				-- 自動売却の品はここで初めてゴールドに変わる：ゴールドのマスから下の所持金へ金貨が飛ぶ（D-351）
				local flyTime = 0
				local shown = 0
				local lead = 0
				-- 金貨を飛ばすのは一覧の見えている範囲のマスだけ（スクロールで隠れたマスから飛ばすと、何もない所から出てくる）
				local viewTop = scroll.AbsolutePosition.Y
				local viewBottom = viewTop + scroll.AbsoluteSize.Y
				local function inView(f: GuiObject): boolean
					local y = f.AbsolutePosition.Y
					return y + f.AbsoluteSize.Y > viewTop and y < viewBottom
				end
				local function emptyCell(c: Cell)
					c.frame.BackgroundTransparency = 0.6
					c.top.Text = ""
					cellImage(c, nil)
				end
				-- ダンジョンで得たゴールド（先頭の Gold のマス）も、所持金へ金貨が飛ぶ
				if goldCash > 0 and goldCell.frame.Parent and inView(goldCell.frame) then
					for j = 1, GOLD_FLY_COINS do
						local vis: ImageLabel = new("ImageLabel", {
							Image = Art.reward("gold") or "",
							BackgroundTransparency = 1,
							ScaleType = Enum.ScaleType.Fit,
						})
						Motion.fly({
							from = goldCell.frame,
							to = goldChip,
							visual = vis,
							size = 56,
							endSize = 28,
							arc = 60,
							delay = (j - 1) * 0.06,
						})
					end
					task.delay((GOLD_FLY_COINS - 1) * 0.06, function()
						if alive and goldCell.frame.Parent then
							goldCell.frame.BackgroundTransparency = 0.6
							goldCell.count.Text = ""
							cellImage(goldCell, nil)
						end
					end)
					lead = GOLD_FLY_COINS * 0.06
					flyTime = lead + 0.4
				elseif goldCash > 0 and goldCell.frame.Parent then
					-- 見えていない Gold のマスは飛ばさずに空にする
					goldCell.frame.BackgroundTransparency = 0.6
					goldCell.count.Text = ""
					cellImage(goldCell, nil)
				end
				-- 見えているマスは順に金貨を飛ばす（多すぎる分は飛ばさずに同じ間隔で空にする）。
				-- 見えていないマスは、見えているマスが飛び終わるまでに少しずつ空にする。どのマスも最後は空になる
				local visible: { Cell } = {}
				local hidden: { Cell } = {}
				for _, c in soldCells do
					if c.frame.Parent then
						table.insert(if inView(c.frame) then visible else hidden, c)
					end
				end
				for k, c in visible do
					local at = lead + (k - 1) * 0.03
					local vis: ImageLabel? = nil
					if shown < SOLD_FLY_MAX then
						shown += 1
						vis = new("ImageLabel", {
							Image = Art.reward("gold") or "",
							BackgroundTransparency = 1,
							ScaleType = Enum.ScaleType.Fit,
						})
					end
					task.delay(at, function()
						if alive and c.frame.Parent then
							if vis then
								Motion.fly({
									from = c.frame,
									to = goldChip,
									visual = vis,
									size = 56,
									endSize = 28,
									arc = 60,
								})
							end
							emptyCell(c)
						end
					end)
					flyTime = math.max(flyTime, at + 0.4)
				end
				local span = math.max(#visible - 1, 0) * 0.03
				for k, c in hidden do
					local at = lead + (if #hidden > 1 then span * (k - 1) / (#hidden - 1) else 0)
					task.delay(at, function()
						if alive and c.frame.Parent then
							emptyCell(c)
						end
					end)
				end
				-- 倉庫と所持金の数字を数え上げてから閉じる（D-351）
				task.delay(flyTime, function()
					if not alive then
						return
					end
					local vv = Session.view
					local whNow = if vv then Inventory.warehouseUsage(vv) else whBefore
					local goldNow = if vv then vv.gold else goldBefore
					Motion.countUp(whLabel, whBefore, whNow, { float = false, format = whText })
					Motion.countUp(goldLabel, goldBefore, goldNow, { float = false, format = HubState.formatNumber })
					Motion.bump(whChip, 0.12)
					Motion.bump(goldChip, 0.12)
					task.delay(1.1, function()
						if alive then
							api.close()
						end
					end)
				end)
			end,
		})
		done.Parent = actions
	end

	-- 触ると速まる・長押しで飛ばす（D-218 ④）
	local gridInput = scroll.InputBegan:Connect(function(input)
		if finished then
			return
		end
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		speed = 4
		holding = true
		local started = os.clock()
		task.spawn(function()
			while holding and not skip and alive do
				if os.clock() - started >= HOLD_SKIP then
					skip = true
				end
				task.wait()
			end
		end)
	end)
	local upConn = UserInputService.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			holding = false
		end
	end)
	local padConn = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonX and not finished then
			skip = true
		end
	end)
	Screen.closeTopRight(frame, function()
		if not finished then
			skip = true -- 残りを一気に開ける（演出つきは見せる）
			return
		end
		if not closing then
			closing = true
			Session.send({ type = "CloseChestBatch" })
			api.close()
		end
	end)

	startFeed()
	task.spawn(function()
		task.wait(0.3)
		local total = #sequence
		local announced = false
		for k, r in sequence do
			if not alive then
				return
			end
			if r.effect then
				if not announced then
					announced = true
					announceRares()
				end
				revealOne(r, k, total)
			else
				openOne(r, k, total)
			end
		end
		if alive then
			finish()
		end
	end)

	return {
		frame = frame,
		scrim = 1,
		noGold = true, -- 自前の所持金（開ける前の数から数え上がる）を下に出す（D-365）
		destroy = function()
			alive = false
			holding = false
			gridInput:Disconnect()
			upConn:Disconnect()
			padConn:Disconnect()
			if not closing then
				Session.send({ type = "CloseChestBatch" })
			end
		end,
	}
end

Nav.register("ChestOpening", build)

return {}
