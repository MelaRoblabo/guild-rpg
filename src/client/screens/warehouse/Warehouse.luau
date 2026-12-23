--!strict
-- S-50 倉庫（D-119・D-120・D-167・D-207・D-217・D-218・D-231 ①⑮）。問い＝「どれを売る（守る）？」
--   - 上の並んだタブ＝武器・防具・補助・アイテム。左に格子（倉庫の品だけ。装備中は出さない）、右に幅320の要約、右下に Sell。
--   - マスを押すと選ぶ／外す（1つずつ。複数は選べない：D-303）。選んだマスは白い外の縁。要約は品の中身と保護のピン。
--   - Sell＝右下の金（語あり＋合計額）。要約と合計額が確認を兼ねる（D-231 ①）。保護中の品は売らない。
--   - サブ（茶）＝Bulk Sell（まとめて売るのはここだけ：D-303）：戦力の線のスライドバー1本（D-468。自動売却と同じ部品、
--     割合は別に保存）で、線以下の品の数と合計を見て Sell。
--   - 並べ替えの面（D-119）：並べ方と向き。前回の並べ方はサーバーに保存（D-117、SetListPrefs）。
--   - 容量は止まりそうなときだけ右上に倉庫＋⚠＋棒の札（D-218 ⑥）。自動売却の設定 S-51 は宝箱の一覧から開く（D-303）。
--   - 1つ選んだ装備は、要約の大きな枠に装備の絵（D-268 ⑥）。茶の Equip で付けられる人の顔と差（▲▼）が並び、
--     選ぶと装備がその人の顔へ飛ぶ（D-265 ⑤）。付けられる人がいなければ灰色で、押すと理由を出す（D-264 ②）。

local AutoSell = require("@game/ReplicatedStorage/Core/AutoSell")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local EquipChoice = require("../../adventurers/EquipChoice")
local Motion = require("../../ui/Motion")
local Portrait = require("../../ui/Portrait")
local ChestCommon = require("../chest/ChestCommon")
local AdOffer = require("../../shop/AdOffer")
local FreeSources = require("../../shop/FreeSources")
local Offer = require("../../shop/Offer")
local Store = require("../../shop/Store")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local HubState = require("../../hub/HubState")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Stock = require("../../warehouse/Stock")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("./WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
local I = WarehouseCommon.icon
local new = Create.new
local CHILDREN = Create.Children
-- 並べ替えの「性能」は戦力で比べる（D-500）
local deps = {
	value = function(item: any, m: any): number?
		return Power.item(Session.view, item, m)
	end,
	price = WarehouseCommon.deps.price,
}
-- 付けたときの差（装備の選択 S-42 と同じ計算：EquipChoice.delta）
local equipDeps = {
	value = Formulas.bulkSellValue,
	canEquip = Inventory.canEquip,
	fitsJob = Inventory.fitsJob,
	busy = Party.isAdventurerBusy,
	power = Power.member,
	equipMult = Formulas.equipMult,
	expPct = Formulas.equipExpPct,
	memberDef = Party.memberDef,
	snapshot = Formulas.memberSnapshot,
}

-- 差の数字に添える語（意味の決まらない数字に語：D-264 ②）
local function deltaWord(item: any): string
	local base = master.equipmentBases[item.baseId]
	if base == nil then
		return ""
	end
	if base.slot == "weapon" then
		return "ATK "
	elseif base.statsPct or base.stats then
		local stat = EquipChoice.ringStatKey(base)
		return string.upper(tostring(stat)) .. " "
	end
	return "DEF "
end

local TABS = { "weapon", "armor", "sub", "items" }
local SUMMARY_W = 320
local JOB_PILLS = 4 -- 装備できる職業の札の数の上限（2行に収まる数。超える分は「+N more」に）

-- 格子の入れ物（スクロールできる）
local function grid(parent: Frame): ScrollingFrame
	return new("ScrollingFrame", {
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
				CellSize = UDim2.fromOffset(106, 104),
				CellPadding = UDim2.fromOffset(12, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Components.padding(16, 12, 16, 16),
		},
		Parent = parent,
	})
end

-- 重ねる面（羊皮紙。右上の ×）。後ろは暗幕
local function sheet(parent: Frame, name: string, size: UDim2, onClose: () -> ()): (Frame, Frame)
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
	panel.ZIndex = 31
	panel.Parent = scrim
	local close = Components.closeButton(onClose)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 40
	close.Parent = panel
	return scrim, content
end

local BULK_PREVIEW = 40 -- まとめ売りの面に並べる品の数（多いときは戦力の高い方から）

local function build(params: any?, api: Nav.Api): Nav.Built
	local band = Root.bandBottom()
	local frame, showBelow = Screen.mapScene("Warehouse") -- 背景はギルドの街を映した 3D マップ
	Screen.closeTopRight(frame, api.close)

	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local tab = if params and table.find(TABS, (params :: any).tab) then (params :: any).tab else "weapon"
	local selected: { [string]: boolean } = {}
	local itemPick: string? = nil
	local overlay: "sort" | "bulk" | "equip" | nil = nil
	local equipItem: string? = nil -- Equip の面で付ける品
	local busy = false
	local render: () -> ()
	-- 左の格子のスクロール位置（作り直しても保つ。タブを替えたときだけ一番上へ）
	local gridY = 0
	local gridTab: string? = nil

	local function send(cmd: any): any?
		busy = true
		local r = Session.sendAndWait(cmd)
		busy = false
		return r
	end

	local function sellUids(uids: { string })
		if busy or #uids == 0 then
			return
		end
		local r = send({ type = "Sell", equipmentUids = uids })
		if r and r.ok then
			Sfx.play("sell") -- D-393
			selected = {}
			overlay = nil
		end
		render()
	end

	render = function()
		local oldGrid = body:FindFirstChild("Grid", true) :: ScrollingFrame?
		gridY = if oldGrid and gridTab == tab then oldGrid.CanvasPosition.Y else 0
		gridTab = tab
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local prefs = Game.query.listPrefs(view, master)

		-- 選んだ品のうち、もう倉庫にないもの（売った・装備した）を外す
		for uid in selected do
			local it = view.equipment[uid]
			if it == nil or it.equippedBy ~= nil then
				selected[uid] = nil
			end
		end

		-- 左上の列：題（D-264 ②）→ タブ（武器・防具・補助・アイテム。選んだ方が琥珀）→ 並べ替え
		local header = Screen.header(body, I.warehouse, Words.warehouse)
		-- タブの台はくぼみ、タブは押せる丸札（選んだ方が金：D-395）
		local _, tabs = WarehouseCommon.tray("Tabs", 1, UDim2.fromOffset(0, 74), true, 10, header)
		for i, id in TABS do
			local on = tab == id
			local b = WarehouseCommon.pillButton({
				name = "Tab_" .. id,
				order = i,
				size = UDim2.fromOffset(Words.slotWidth[id], 66),
				parts = { I[id], Words.slot[id] }, -- アイコン＋語（D-245・D-256）
				font = Tokens.font.display,
				on = on,
				z = 11,
				parent = tabs,
			})
			b.Activated:Connect(function()
				if tab ~= id then
					tab = id
					selected = {}
					itemPick = nil
					render()
				end
			end)
		end
		local isGear = tab ~= "items"

		-- 並べ替えの面を開くボタン（今の並べ方の印と向き）
		if isGear then
			local sortBtn = WarehouseCommon.tool(
				"Sort",
				{ Words.sort, WarehouseCommon.sortIcon[prefs.whSort], if prefs.whDesc then I.desc else I.asc },
				150,
				function()
					overlay = "sort"
					render()
				end
			)
			sortBtn.LayoutOrder = 2
			sortBtn.Parent = header
		end
		-- 容量：止まりそうなときだけ（宝箱 v3 と同じ札。D-218 ⑥）
		if ChestCommon.warehouseBlocked(view) then
			-- 数字（使用数／上限）は出さず、棒で見せる（D-218 ③⑥）
			local used, size = ChestCommon.warehouse(view)
			local chip, chipRow = WarehouseCommon.pill(I.warehouse, I.warn, 25, C.inkLight, "tag") -- 丸札の部品（D-395）
			chip.AnchorPoint = Vector2.new(1, 0)
			chip.Position = UDim2.new(1, -120, 0, band + 23)
			chip.ZIndex = 12
			chip.Parent = body
			local track: Frame = new("Frame", {
				Name = "Fill",
				LayoutOrder = 3,
				Size = UDim2.fromOffset(120, 20),
				BackgroundColor3 = C.barTrack,
				ZIndex = 13,
				[CHILDREN] = { Components.corner(6) },
				Parent = chipRow,
			})
			new("Frame", {
				Name = "Bar",
				Position = UDim2.fromOffset(2, 2),
				Size = UDim2.new(math.clamp(used / math.max(1, size), 0, 1), -4, 1, -4),
				BackgroundColor3 = C.warnDark,
				ZIndex = 14,
				[CHILDREN] = { Components.corner(4) },
				Parent = track,
			})
		end

		-- 左の格子（暗い木）と右の要約（羊皮紙）
		local left, leftContent = Components.panel({
			size = UDim2.new(1, -(40 + 24 + SUMMARY_W + 40), 0, 396),
			position = UDim2.fromOffset(40, band + 98),
			dark = true,
		})
		left.Name = "Stock"
		left.Parent = body
		local right, rightPanel = Components.panel({
			size = UDim2.fromOffset(SUMMARY_W, 396),
			position = UDim2.new(1, -40, 0, band + 98),
			anchor = Vector2.new(1, 0),
		})
		right.Name = "Summary"
		right.Parent = body
		-- 中身はスクロールできる枠に入れる（エンチャントが3つ・職業の札が2段だと面の高さを超える：D-410）
		local rightContent: ScrollingFrame = new("ScrollingFrame", {
			Name = "Scroll",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = C.inkMid,
			VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
			Parent = rightPanel,
		})
		local cells = grid(leftContent)
		-- 品を選ぶたびに一覧を作り直すので、前のスクロール位置に戻す（格子の高さが決まってから）
		local keepY = gridY
		if keepY > 0 then
			task.defer(function()
				if cells.Parent then
					cells.CanvasPosition = Vector2.new(0, keepY)
				end
			end)
		end
		local actions = Screen.actionRow(body)
		local showingDetail = false -- 右の面に品の詳細を出したか（出していなければ案内の1行）

		if isGear then
			local uids = Stock.list(view, tab, prefs, master, deps)
			for i, uid in uids do
				local item = view.equipment[uid]
				local base = master.equipmentBases[item.baseId]
				WarehouseCommon.tile({
					name = "Item_" .. uid,
					icon = I[if base then base.slot else "weapon"] or I.weapon,
					image = Art.equip(item),
					rarity = item.rarity,
					grade = item.grade,
					item = item,
					pinned = item.locked == true,
					selected = selected[uid] == true,
					order = i,
					onClick = function()
						-- 1つずつ選ぶ（D-303）：同じ品なら外す、別の品ならそれだけを選ぶ
						selected = if selected[uid] then {} else { [uid] = true }
						render()
					end,
				}).Parent =
					cells
			end

			-- 要約
			local picked = {}
			for _, uid in uids do
				if selected[uid] then
					table.insert(picked, uid)
				end
			end
			local list = new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = rightContent,
			})
			local _ = list
			if #picked == 1 then
				showingDetail = true
				local item = view.equipment[picked[1]]
				local band2: Frame = new("Frame", {
					Name = "RarityBand",
					LayoutOrder = 1,
					Size = UDim2.new(1, 0, 0, 44),
					BackgroundColor3 = ChestCommon.rarityColor(item.rarity),
					[CHILDREN] = { Components.corner(6) },
					Parent = rightContent,
				})
				local shape = Components.text({
					text = ChestCommon.rarityLabel(item.rarity), -- 形＋名前（D-288）
					size = 30,
					color = C.inkLight,
					font = Tokens.font.number,
				})
				shape.AnchorPoint = Vector2.new(0.5, 0.5)
				shape.Position = UDim2.fromScale(0.5, 0.5)
				shape.Parent = band2
				-- 絵と保護のピン（押すと SetLock：D-217）
				-- 絵の下地はくぼみの部品（D-395）。エンチャントのランクは面の色（D-316）。レアリティは上の帯で見せるので輪は出さない
				-- エンチャントの行が2段以上になる品は、その分だけ絵を低くして面に収める（D-410）
				local enchantText = ChestCommon.enchantText(item)
				local pic, picFill = ChestCommon.equipWell(item, {
					name = "Picture",
					size = UDim2.new(
						1,
						0,
						0,
						if enchantText and (utf8.len(enchantText) or #enchantText) > 36 then 70 else 110
					),
					ring = 0,
				})
				pic.LayoutOrder = 2
				pic.Parent = rightContent
				local base = master.equipmentBases[item.baseId]
				-- 装備の絵（D-268 ⑥）。絵がなければ枠の記号
				if not Art.put(picFill, Art.equip(item), { inset = 6 }) then
					local big = Components.text({
						text = I[if base then base.slot else "weapon"] or I.weapon,
						size = 64,
						color = C.inkLight,
						font = Tokens.font.number,
					})
					big.AnchorPoint = Vector2.new(0.5, 0.5)
					big.Position = UDim2.fromScale(0.5, 0.5)
					big.ZIndex = 3
					big.Parent = pic
				end
				-- 保護のピン：押せる広さ（66）はそのまま、見える丸は小さく（D-303）
				local pin: TextButton = new("TextButton", {
					Name = "Pin",
					Text = "",
					AutoButtonColor = false,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.fromScale(1, 0),
					Size = UDim2.fromOffset(66, 66),
					BackgroundTransparency = 1,
					ZIndex = 4,
					Parent = pic,
				})
				-- 見える丸は押せる丸札の部品（保護中は金：D-395）。記号は子の文字
				local dot: Frame = new("Frame", {
					Name = "Dot",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(40, 40),
					BackgroundTransparency = 1,
					Parent = pin,
				})
				Components.backdrop(dot, "pill", { material = if item.locked then "on" else "tab" })
				new("TextLabel", {
					Name = "Glyph",
					Text = Components.plain(I.pin),
					TextSize = 20,
					FontFace = Tokens.font.number,
					TextColor3 = if item.locked then C.inkDark else C.inkLight,
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 2,
					Parent = dot,
				})
				pin.Activated:Connect(function()
					if busy then
						return
					end
					send({ type = "SetLock", uid = item.uid, locked = not item.locked })
					render()
				end)
				local name = Components.text({
					text = WarehouseCommon.fullName(item),
					size = 23,
					color = C.inkDark,
					font = Tokens.font.display,
				})
				name.LayoutOrder = 3
				name.AutomaticSize = Enum.AutomaticSize.Y
				name.Size = UDim2.fromScale(1, 0)
				name.TextWrapped = true
				name.Parent = rightContent
				-- エンチャントの効果（品名の下：D-315）
				local enchant = ChestCommon.enchantLabel(item, 19)
				if enchant then
					enchant.LayoutOrder = 4
					enchant.Parent = rightContent
				end
				local vals: Frame = new("Frame", {
					Name = "Values",
					LayoutOrder = 5,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							HorizontalAlignment = Enum.HorizontalAlignment.Center,
							Wraps = true,
							Padding = UDim.new(0, 8),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = rightContent,
				})
				-- 戦力（D-500）。0 は戦力に入らない品（風の指輪・護符）なので出さない
				local itemPower = Power.item(view, item, master)
				if itemPower > 0 then
					WarehouseCommon.powerPill(itemPower, 25).Parent = vals
				end
				for i, v in WarehouseCommon.values(item) do
					if v.icon ~= I.modifier then -- エンチャントは品名の下の行に出す（D-315）
						local pill = WarehouseCommon.pill(v.icon, v.text, 25, nil, "tag")
						pill.LayoutOrder = i
						pill.Parent = vals
					end
				end
				local jobs: Frame = new("Frame", {
					Name = "Jobs",
					LayoutOrder = 6,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							HorizontalAlignment = Enum.HorizontalAlignment.Center,
							Wraps = true,
							Padding = UDim.new(0, 6),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = rightContent,
				})
				-- 装備できる職業：全部なら1つの札、そうでなければ少ない側だけを並べ、
				-- 多すぎる分は「+N more」にまとめる（押すと残りの職業を吹き出しで出す）
				local jv = WarehouseCommon.jobView(item)
				if jv.kind == "all" then
					WarehouseCommon.pill("", Words.gearJobs.all, 21, nil, "tag").Parent = jobs
				else
					local order = 0
					if jv.kind == "notFor" then
						local head = Components.text({
							text = Words.gearJobs.notFor,
							size = 21,
							color = C.warn,
							font = Tokens.font.bodyStrong,
						})
						head.Size = UDim2.fromOffset(0, 36)
						head.AutomaticSize = Enum.AutomaticSize.X
						head.Parent = jobs
					end
					local shown = if #jv.names > JOB_PILLS then JOB_PILLS - 1 else #jv.names
					for i = 1, shown do
						order += 1
						local pill = WarehouseCommon.pill("", jv.names[i], 21, nil, "tag")
						pill.LayoutOrder = order
						pill.Parent = jobs
					end
					if #jv.names > shown then
						local rest = {}
						for i = shown + 1, #jv.names do
							table.insert(rest, jv.names[i])
						end
						-- 札（中に並べ方を持つ）を押せる外枠に入れる（札の中に押す面を入れると並びに入ってしまう）
						local more: TextButton = new("TextButton", {
							Name = "MoreJobs",
							Text = "",
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Size = UDim2.fromOffset(0, 0),
							AutomaticSize = Enum.AutomaticSize.XY,
							LayoutOrder = order + 1,
							Parent = jobs,
						})
						WarehouseCommon.pill("", Loc.fmt(Words.gearJobs.more, #rest), 21, nil, "tag").Parent = more
						more.Activated:Connect(function()
							Motion.reason(more, table.concat(rest, ", "))
						end)
					end
				end
			end

			-- 右下：条件で一括売却（茶）と Sell（金・語あり＋合計額）。保護中の品は売らない
			local sellable = {}
			for _, uid in picked do
				if not view.equipment[uid].locked then
					table.insert(sellable, uid)
				end
			end
			local bulk = Components.button({
				kind = "brown",
				width = 190,
				height = 66,
				icon = I.bulk,
				label = Words.bulkSell,
				name = "SellByRule",
				glyph = "X",
				onClick = function()
					overlay = "bulk"
					render()
				end,
			})
			bulk.LayoutOrder = 1
			bulk.Parent = actions
			-- 1つ選んだ装備：Equip（茶）。付けられる人の顔と差の面を開く（D-265 ⑤）
			if #picked == 1 then
				local item = view.equipment[picked[1]]
				local can = #EquipChoice.wearers(view, item, master, equipDeps) > 0
				local eq = Components.button({
					kind = if can then "brown" else "disabled",
					width = 170,
					height = 66,
					icon = "@slot_weapon", -- Equip＝武器の枠（D-256）
					label = Words.equip,
					name = "Equip",
					glyph = "Y",
					reason = Words.reason.noneCanEquip,
					onClick = function()
						if can then
							overlay = "equip"
							equipItem = item.uid
							render()
						end
					end,
				})
				eq.LayoutOrder = 2
				eq.Parent = actions
			end
			-- 売れる品がないときは「Sell 0」を出さず、押すと理由の吹き出し（D-264：灰色でも押せて1行の理由）
			local sell = Components.button({
				kind = if #sellable > 0 then "gold" else "disabled",
				width = 320,
				label = "Sell",
				cost = if #sellable > 0 then HubState.formatNumber(Stock.total(view, sellable, master, deps)) else nil,
				name = "Sell",
				glyph = "A",
				reason = if #picked == 0 then Words.reason.pickToSell else Words.reason.keepLocked,
				onClick = function()
					sellUids(sellable)
				end,
			})
			sell.LayoutOrder = 3
			sell.Parent = actions
		else
			-- アイテムのタブ：チケット・ポーションの数だけ（売却額0なので Sell なし）
			local rows = Stock.items(view, master)
			for i, r in rows do
				local def = master.items[r.itemId]
				WarehouseCommon.tile({
					name = "Item_" .. r.itemId,
					icon = if def and def.kind == "ticket" then I.items else I.potion,
					image = Art.item(r.itemId),
					count = r.count,
					selected = itemPick == r.itemId,
					order = i,
					onClick = function()
						itemPick = r.itemId
						render()
					end,
				}).Parent =
					cells
			end
			if itemPick and master.items[itemPick] then
				showingDetail = true
				local def = master.items[itemPick]
				new("UIListLayout", {
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
					Parent = rightContent,
				})
				-- 品の絵を大きく（装備の詳細と同じ枠）。数はその右下の札
				-- 絵の下地はくぼみの部品（D-395）
				local pic, picFill = Components.skin("well", {
					name = "Picture",
					size = UDim2.new(1, 0, 0, 120),
					material = "well",
				})
				pic.LayoutOrder = 1
				pic.Parent = rightContent
				if not Art.put(picFill, Art.item(itemPick), { inset = 8 }) then
					local big = Components.text({
						text = if def.kind == "ticket" then I.items else I.potion,
						size = 64,
						color = C.inkLight,
						font = Tokens.font.number,
					})
					big.AnchorPoint = Vector2.new(0.5, 0.5)
					big.Position = UDim2.fromScale(0.5, 0.5)
					big.ZIndex = 3
					big.Parent = pic
				end
				local n = WarehouseCommon.pill("", "×" .. ((view.items or {})[itemPick] or 0), 21, nil, "tag")
				n.AnchorPoint = Vector2.new(1, 1)
				n.Position = UDim2.new(1, -6, 1, -6)
				n.ZIndex = 5
				n.Parent = pic
				local name =
					Components.text({ text = def.nameEn, size = 23, color = C.inkDark, font = Tokens.font.display })
				name.LayoutOrder = 2
				name.AutomaticSize = Enum.AutomaticSize.Y
				name.Size = UDim2.fromScale(1, 0)
				name.TextWrapped = true
				name.Parent = rightContent
				-- 何に使うか（文で）と、使う場所
				local desc = Components.text({
					text = def.descEn or "",
					size = 21,
					color = C.inkDark,
					font = Tokens.font.body,
				})
				desc.LayoutOrder = 3
				desc.AutomaticSize = Enum.AutomaticSize.Y
				desc.Size = UDim2.fromScale(1, 0)
				desc.TextWrapped = true
				desc.Parent = rightContent
				if def.useEn then
					local use: Frame = new("Frame", {
						Name = "UseAt",
						LayoutOrder = 5,
						Size = UDim2.fromScale(1, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundColor3 = C.ch13,
						[CHILDREN] = {
							Components.corner(8),
							Components.padding(8, 12, 8, 12),
							new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
						},
						Parent = rightContent,
					})
					local head = Components.text({
						text = Words.itemInfo.useAt,
						size = 21,
						color = C.numHi,
						font = Tokens.font.bodyStrong,
						xAlign = Enum.TextXAlignment.Left,
					})
					head.LayoutOrder = 1
					head.Parent = use
					local where = Components.text({
						text = def.useEn,
						size = 21,
						color = C.inkLight,
						font = Tokens.font.bodyStrong,
						xAlign = Enum.TextXAlignment.Left,
					})
					where.LayoutOrder = 2
					where.AutomaticSize = Enum.AutomaticSize.Y
					where.Size = UDim2.fromScale(1, 0)
					where.TextWrapped = true
					where.Parent = use
				end
				-- 入手先：無料の道を先に、その下に買う・広告のボタン
				local offer = Store.offerFor(itemPick)
				local sources = FreeSources.of(itemPick, view, Game.query.quests(view, master), master)
				if #sources > 0 then
					local get: Frame = new("Frame", {
						Name = "GetFree",
						LayoutOrder = if ((view.items or {})[itemPick] or 0) > 0 then 6 else 4, -- 0個なら入手先を先に
						Size = UDim2.fromScale(1, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundColor3 = C.ch13,
						[CHILDREN] = {
							Components.corner(8),
							Components.padding(8, 12, 8, 12),
							new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
						},
						Parent = rightContent,
					})
					local title = Components.text({
						text = Words.itemInfo.getAt,
						size = 21,
						color = C.numHi,
						font = Tokens.font.bodyStrong,
						xAlign = Enum.TextXAlignment.Left,
					})
					title.Parent = get
					for i, src in sources do
						local word = (Words.source :: any)[src.kind] or Words.merchant
						local line = Components.text({
							text = if src.total
								then Loc.fmt(word, src.done, src.total)
								elseif src.minutes then Loc.fmt(word, src.minutes)
								else word,
							size = 21,
							color = C.inkLight,
							font = Tokens.font.bodyStrong,
							xAlign = Enum.TextXAlignment.Left,
						})
						line.TextTransparency = if src.left then 0 else Tokens.transparency.disabledInk -- 今はもう済んだ道
						line.LayoutOrder = i
						line.AutomaticSize = Enum.AutomaticSize.Y
						line.Size = UDim2.fromScale(1, 0)
						line.TextWrapped = true
						line.Parent = get
					end
				end
				AdOffer.attach(
					actions,
					itemPick,
					{ width = 340, picture = true },
					function(b) -- 広告を見て1個（1日1回）
						b.LayoutOrder = 1
					end
				)
				if offer then
					local buy: GuiObject?
					if offer.random then
						-- 抽選に使う品は確率を見てから買えるよう、確率のあるショップへ（D-458 ⑤）
						buy = Components.button({
							kind = "gold",
							width = 260,
							height = 66,
							image = Art.item(itemPick),
							label = Words.shop.open,
							name = "OpenShop",
							onClick = function()
								Nav.open("Shop")
							end,
						})
					else
						buy = Offer.button(itemPick, "warehouse", { width = 220 })
					end
					if buy then
						buy.LayoutOrder = 2
						buy.Parent = actions
					end
				end
			end
		end
		-- 何も選んでいないとき：右の面を空の羊皮紙のままにせず、案内の1行（D-264）
		if not showingDetail then
			local box: Frame = new("Frame", {
				Name = "Empty",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Parent = rightContent,
			})
			local hint = Components.text({
				text = Words.tapForDetails,
				size = 21,
				color = C.inkMid,
				font = Tokens.font.bodyStrong,
			})
			hint.AnchorPoint = Vector2.new(0.5, 0.5)
			hint.Position = UDim2.fromScale(0.5, 0.5)
			hint.Size = UDim2.new(1, -16, 0, 0)
			hint.AutomaticSize = Enum.AutomaticSize.Y
			hint.TextWrapped = true
			hint.Parent = box
		end

		-- Equip の面：付けられる人の顔と差（▲▼）。選ぶと装備がその人の顔へ飛ぶ（D-265 ⑤）
		local eItem = if overlay == "equip" and equipItem then view.equipment[equipItem] else nil
		if overlay == "equip" and (eItem == nil or eItem.equippedBy ~= nil) then
			overlay, equipItem = nil, nil
			eItem = nil
		end
		if eItem then
			local item = eItem
			local cands = EquipChoice.wearers(view, item, master, equipDeps)
			local _, content = sheet(body, "EquipSheet", UDim2.fromOffset(640, 440), function()
				overlay, equipItem = nil, nil
				render()
			end)
			local title = Components.text({
				text = Fmt.src(Words.equip) .. " · " .. WarehouseCommon.fullName(item),
				size = 25,
				color = C.inkDark,
				font = Tokens.font.display,
				xAlign = Enum.TextXAlignment.Left,
			})
			title.ZIndex = 33
			title.Parent = content
			local scroll: ScrollingFrame = new("ScrollingFrame", {
				Name = "List",
				Position = UDim2.fromOffset(0, 44),
				Size = UDim2.new(1, 0, 1, -44),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 4,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ZIndex = 33,
				[CHILDREN] = {
					new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
				},
				Parent = content,
			})
			local word = deltaWord(item)
			local unit = EquipChoice.unit(item, master) -- 割合の指輪は %（D-345）
			for i, c in cands do
				-- 行はカードの部品、顔はくぼみの部品（D-395）。暗いカードの上なので字は明るい色
				local row = Components.skin("card", {
					name = "Adv_" .. c.uid,
					button = true,
					size = UDim2.new(1, -8, 0, 80),
					material = "card",
					grain = 0.55,
				}) :: TextButton
				row.LayoutOrder = i
				row.ZIndex = 34
				row.Parent = scroll
				local face, faceFill = Components.skin("well", {
					name = "Face",
					position = UDim2.fromOffset(7, 7),
					size = UDim2.fromOffset(66, 66),
					material = "well",
				})
				face.ZIndex = 35
				face.Parent = row
				Portrait.fill(faceFill, c.adv.appearanceId)
				local nm = Components.text({
					text = c.adv.name,
					size = 23,
					color = C.inkLight,
					font = Tokens.font.display,
					xAlign = Enum.TextXAlignment.Left,
				})
				nm.Position = UDim2.fromOffset(88, 10)
				nm.ZIndex = 35
				nm.Parent = row
				local lv = Components.text({
					text = "",
					size = 21,
					color = C.inkLight,
					font = Tokens.font.number,
					xAlign = Enum.TextXAlignment.Left,
				})
				local job = master.jobs[c.adv.jobId]
				Components.setParts(lv, {
					if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
					if job then Loc.jobName(job) else "",
					Loc.lv(c.adv.level, "tight"),
				})
				lv.Position = UDim2.fromOffset(88, 44)
				lv.ZIndex = 35
				lv.Parent = row
				local txt, col
				-- 暗いカードの上の色（upDark・warnDark：D-395）
				if c.ratio then
					txt = Loc.key("UI.Common.xpMult", "XP ×{1}", { string.format("%.2f", c.ratio) })
					col = if c.ratio >= 1 then C.upDark else C.warnDark
				elseif c.delta > 0 then
					txt, col = word .. "▲" .. c.delta .. unit, C.upDark
				elseif c.delta < 0 then
					txt, col = word .. "▼" .. -c.delta .. unit, C.warnDark
				else
					txt, col = word .. "±0", C.ch45
				end
				WarehouseCommon.wearInfo(row, c.power, c.gain, txt, col, 35)
				row.Activated:Connect(function()
					if busy then
						return
					end
					local fromPic = body:FindFirstChild("Picture", true) :: GuiObject?
					local fromAt = if fromPic then Motion.center(fromPic) else Vector2.new(1100, 300)
					local toAt = Motion.center(face)
					local r = send({ type = "Equip", adventurerUid = c.uid, equipmentUid = item.uid })
					if not (r and r.ok) then
						render()
						return
					end
					-- 装備の絵がその人の顔へ飛ぶ（D-265 ⑤）
					local vis: Frame = new("Frame", {
						BackgroundColor3 = C.secondary,
						[CHILDREN] = {
							Components.corner(14),
							Components.stroke(ChestCommon.rarityColor(item.rarity), 3),
						},
					})
					Art.put(vis, Art.equip(item), { inset = 6 })
					Motion.fly({
						from = fromAt,
						to = toAt,
						visual = vis,
						size = 96,
						endSize = 56,
						onArrive = function()
							Sfx.play("equip_change") -- 装備の金具の音（D-393）
							overlay, equipItem = nil, nil
							selected = {}
							render()
						end,
					})
				end)
			end
		end

		-- 並べ替えの面（D-119・D-117）
		if overlay == "sort" then
			local _, content = sheet(body, "SortSheet", UDim2.fromOffset(640, 230), function()
				overlay = nil
				render()
			end)
			new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })
			local function row(
				order: number,
				opts: { { id: string, text: string, on: boolean } },
				onPick: (string) -> ()
			)
				-- 台はくぼみ、選ぶ札は押せる丸札（選んだ方が金：D-395。AdvList の並べ方の面と同じ）
				local _, r = WarehouseCommon.tray("Row" .. order, order, UDim2.new(1, 0, 0, 74), false, 32, content)
				for i, o in opts do
					local b = WarehouseCommon.pillButton({
						name = "Opt_" .. o.id,
						order = i,
						size = UDim2.new(1 / #opts, -math.ceil(8 * (#opts - 1) / #opts), 0, 66),
						text = o.text, -- アイコンなら絵に
						textSize = 28,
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
			for _, id in { "rarity", "power", "sell", "new" } do
				table.insert(sorts, { id = id, text = WarehouseCommon.sortIcon[id], on = prefs.whSort == id })
			end
			row(1, sorts, function(id)
				if not busy then
					send({ type = "SetListPrefs", whSort = id })
					render()
				end
			end)
			row(2, {
				{ id = "desc", text = I.desc, on = prefs.whDesc },
				{ id = "asc", text = I.asc, on = not prefs.whDesc },
			}, function(id)
				if not busy then
					send({ type = "SetListPrefs", whDesc = id == "desc" })
					render()
				end
			end)
		end

		-- Bulk Sell の面（D-120・D-231 ①⑮・D-468）：線のスライドバー1本（自動売却 S-51 と同じ部品）。
		--   今の枠の、戦力（D-504）が線以下の品（保護中・装備中・商人で買った品・特産品・レリックは除く）の数と合計を見て Sell。
		--   線の割合は自動売却とは別に保存（SetListPrefs の bulkSellRatio。触るたびに保存）
		if overlay == "bulk" and isGear then
			local ratio = prefs.bulkSellRatio
			local lines = AutoSell.lines(view, ratio, master)
			local uids, total = Stock.bulkPlan(view, tab, function(item: any): boolean
				return AutoSell.wants(view, item, lines, master)
			end, master, deps)
			local _, content = sheet(body, "BulkSheet", UDim2.fromOffset(760, 500), function()
				overlay = nil
				render()
			end)
			new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = content,
			})
			local lo, hi = AutoSell.sliderRange(master)
			local slider = WarehouseCommon.lineSlider({
				name = "Line",
				width = 640,
				ratio = ratio,
				lo = lo,
				hi = hi,
				caption = function(r: number): string
					local at = AutoSell.lines(view, r, master)[tab] or 0
					return Loc.fmt(Words.sellPower, HubState.formatNumber(at))
				end,
				onPick = function(r: number)
					if busy then
						return
					end
					send({ type = "SetListPrefs", bulkSellRatio = r })
					render()
				end,
			})
			slider.LayoutOrder = 1
			slider.Parent = content
			-- 売られる品を並べて見せる（D-504）。線に近い（戦力の高い）品から。それぞれの下に戦力
			local rows = {}
			for _, u in uids do
				table.insert(rows, { uid = u, power = Power.item(view, view.equipment[u], master) })
			end
			table.sort(rows, function(a, b)
				if a.power ~= b.power then
					return a.power > b.power
				end
				return a.uid < b.uid
			end)
			local strip: ScrollingFrame = new("ScrollingFrame", {
				Name = "ToSell",
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 122),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 6,
				ScrollBarImageColor3 = C.bronze,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.X,
				ScrollingDirection = Enum.ScrollingDirection.X,
				ZIndex = 33,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Components.padding(4, 4, 4, 4),
				},
				Parent = content,
			})
			for i = 1, math.min(#rows, BULK_PREVIEW) do
				local it = view.equipment[rows[i].uid]
				local cell: Frame = new("Frame", {
					Name = "Item" .. i,
					LayoutOrder = i,
					Size = UDim2.fromOffset(80, 108),
					BackgroundTransparency = 1,
					ZIndex = 33,
					Parent = strip,
				})
				local well, wellFill = ChestCommon.equipWell(it, { name = "Icon", size = UDim2.fromOffset(80, 80) })
				well.ZIndex = 33
				well.Parent = cell
				Art.put(wellFill, Art.equip(it), { inset = 6 })
				local num = Components.text({
					text = if rows[i].power > 0 then HubState.formatNumber(rows[i].power) else "—",
					size = 21,
					color = C.inkDark,
					font = Tokens.font.number,
				})
				num.AnchorPoint = Vector2.new(0.5, 1)
				num.Position = UDim2.fromScale(0.5, 1)
				num.ZIndex = 34
				num.Parent = cell
			end
			-- 保護中・装備中は売らない（固定の札）
			local keep = WarehouseCommon.pill(I.pin, Words.reason.keepLocked, 21, nil, "tag")
			keep.LayoutOrder = 3
			keep.ZIndex = 33
			keep.Parent = content
			-- 対象の数と Sell
			local count = WarehouseCommon.pill(I[tab], "×" .. #uids, 30, nil, "tag")
			count.LayoutOrder = 4
			count.ZIndex = 33
			count.Parent = content
			local sell = Components.button({
				kind = if #uids > 0 then "gold" else "disabled",
				width = 320,
				label = "Sell",
				cost = HubState.formatNumber(total),
				name = "SellRule",
				glyph = "A",
				onClick = function()
					sellUids(uids)
				end,
			})
			sell.LayoutOrder = 5
			sell.Parent = content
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

Nav.register("Warehouse", build)

return {}
