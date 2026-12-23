--!strict
-- 旅の商人（BuyFromMerchant。D-152・D-179・D-189・D-202・D-204・D-231 ⑭）。マップの印を触ると開く羊皮紙の面。
--   - 品のカード（触って選ぶ＝琥珀の輪）：レアリティの帯と形、品の絵、名前（2行まで）、戦力（D-508）、性能、一番強くなる差の▲、値段。
--   - 手持ちのゴールドは右上にずっと出す。値段が足りない品は警告の色。
--   - 面の中の下：残り時間（176×56）と、右の金＝買う（手提げ袋＋費用）。倉庫がいっぱい／ゴールドが足りないときは押せない色と理由の札。
--   - 買った品は判子＋暗く。商人で買った装備は自動売却しない（D-152）。
--   - D-274：買えるのはパーティが商人のところにいる間だけ。向かっている間は「Arrives in」と灰色の Buy（押すと理由）。
--     着いたあとは、×か、買ったあとの確認の窓（D-457）で取引を終える。終えると帰り始め、商人は去り、面も閉じる。
--   - D-457：取引を終える確認の窓「End Trade」（The merchant will leave.／Keep Shopping・End Trade）。
--     着いたあとに×を押したとき、品を買ったあとに出す。Leave のボタンはない。向かっている間の×は面を閉じるだけ。
--   - D-325・D-328：装備のあとに数量限定の品（チケット）のカードを並べる。帯は「Limited」。在庫制で、残りの在庫（8 in stock）を出し、
--     在庫があるかぎり1枚ずつ何度でも買える。在庫がなくなると「Sold out」の判子＋暗く。手鏡・ロケットは売らない（D-328）。

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Art = require("../../ui/Art")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local EquipChoice = require("../../adventurers/EquipChoice")
local HubState = require("../../hub/HubState")
local MerchantView = require("../../event/MerchantView")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
-- 数量限定の品の絵が読めないときのアイコン（D-325）
local SUPPLY_ICON = {
	itm_slot_ticket = Components.icon.ticket,
	itm_potion_appearance_change = "@look_change",
	itm_potion_appearance_keep = "@look_keep",
	itm_forge_stone = "@forge_stone", -- 強化石（D-486）
}
local new = Create.new
local CHILDREN = Create.Children

local deps = {
	value = Formulas.bulkSellValue,
	canEquip = Inventory.canEquip,
	fitsJob = Inventory.fitsJob,
	equipMult = Formulas.equipMult,
	expPct = Formulas.equipExpPct,
	memberDef = Party.memberDef,
	snapshot = Formulas.memberSnapshot,
}

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local NPC_W = 300 -- 商人の絵の枠の幅
local PANEL_H = 504 -- 面の高さの上限
local PANEL_BASE = 484 -- 基準の画面（1280×720）での面の高さ。ここより低いと中身を縮める

-- 横に並べた中身を、枠の幅に入るまで縮める（品が5〜6個でカードが細いとき）
local function fitWidth(inner: Frame, outer: Frame)
	local scale: UIScale = new("UIScale", { Parent = inner })
	local function fit()
		local natural = inner.AbsoluteSize.X / scale.Scale
		if natural <= 0 or outer.AbsoluteSize.X <= 0 then
			return
		end
		local want = math.min(1, outer.AbsoluteSize.X / natural)
		if math.abs(want - scale.Scale) > 0.01 then
			scale.Scale = want
		end
	end
	inner:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	outer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local slot = (params :: any).slot :: number
	local band = Root.bandBottom()
	-- 面の高さ。画面の低い端末（iPhone など）では、下にも左右と同じ余白（40）を残すまで縮める
	local panelH = math.min(PANEL_H, Root.frame.height - (band + 90) - 40)
	-- 縮めた分は、品の絵と行の間・札の字で吸収する（値段がカードの下からはみ出さないように）
	local short = math.max(0, PANEL_BASE - panelH)
	local picSize = math.clamp(math.floor(88 - short), 44, 88)
	local rowGap = if short > 10 then 3 else 6
	local pillSize = if short > 10 then 20 else 23
	local frame: Frame = new("Frame", {
		Name = "Merchant",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local pick = 1
	local busy = false
	local leaving = false
	-- 品はサーバーで作る（seed は要約で隠している：Session.query）。開いたときと買ったあとに取り直す
	local goods: any = Session.query({ kind = "merchant", eventSlot = slot })
	local alive = true
	local render: () -> ()
	local asking: Frame? = nil -- 取引を終える確認の窓（D-457）

	-- 帰り始める（LeaveMerchant）。買う処理（busy）とは別の印。買う処理の返事が遅れても帰れるようにする
	local function leaveNow(partyIndex: number)
		if leaving then
			return
		end
		leaving = true
		local ok, r = pcall(Session.sendAndWait, { type = "LeaveMerchant", partyIndex = partyIndex })
		leaving = false
		r = if ok then r else nil
		if r and r.ok then
			api.close()
		elseif alive then
			render()
		end
	end

	-- 取引を終える確認の窓（D-457）：×・買ったあとに出す。End Trade で帰り始め、Keep Shopping で窓だけ閉じる
	local function askEnd(partyIndex: number)
		if asking or not alive then
			return
		end
		local scrim: Frame = new("Frame", {
			Name = "EndTrade",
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
			title = { "@merchant", Words.endTrade },
		})
		win.Name = "Panel"
		win.ZIndex = 51
		win.Parent = scrim
		local close = Components.closeButton(dismiss)
		close.AnchorPoint = Vector2.new(0.5, 0.5)
		close.Position = UDim2.new(1, -12, 0, 12)
		close.ZIndex = 20
		close.Parent = win
		local line = Components.text({ text = Words.merchantWillLeave, size = Tokens.text.body, color = C.inkDark })
		line.Name = "Line"
		line.AnchorPoint = Vector2.new(0.5, 0)
		line.Position = UDim2.new(0.5, 0, 0, 28)
		line.Parent = content
		local keep = Components.button({
			kind = "brown",
			width = 230,
			label = Words.keepShopping,
			name = "KeepShopping",
			glyph = "B",
			onClick = dismiss,
		})
		keep.AnchorPoint = Vector2.new(1, 1)
		keep.Position = UDim2.new(0.5, -8, 1, -14)
		keep.Parent = content
		local done = Components.button({
			kind = "gold",
			width = 230,
			icon = "@merchant",
			label = Words.endTrade,
			name = "EndTrade",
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

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local now = Session.now()
		local q = goods
		-- 向かっている・着いている商人（D-274）。いなくなったら閉じる
		local here: any = nil
		for _, p in Game.query.merchantPresence(view, now, master) do
			if p.eventSlot == slot and p.phase ~= "open" then
				here = p
			end
		end
		if q == nil or here == nil then
			api.close()
			return
		end
		local arrived = here.phase == "here"
		-- 装備のあとに数量限定の品（D-325）。並びの番号＝買うときの itemIndex（装備のあとに続く）
		-- idx＝買うときの itemIndex（装備は並びの番号、数量限定の品はクエリの itemIndex）
		local items = {}
		for i, it in q.items do
			local row = table.clone(it)
			row.idx = i
			table.insert(items, row)
		end
		for _, sup in q.supplies or {} do
			table.insert(items, {
				supply = true,
				idx = sup.itemIndex,
				itemId = sup.itemId,
				count = sup.count,
				price = sup.price,
				stock = sup.stock,
				bought = sup.bought, -- 売り切れ（D-328）
			})
		end
		if items[pick] == nil or items[pick].bought then
			pick = 1
			for i, it in items do
				if not it.bought then
					pick = i
					break
				end
			end
		end
		-- 右上の手持ちのゴールドは、全画面で共有の札（ui/GoldBand：D-365）
		local cur = items[pick]
		local poor = cur ~= nil and view.gold < cur.price
		-- 旅の商人の絵（D-239。受付嬢と同じ暗い枠：S-20）。絵がなければ品の面を全幅に
		local left = 40
		local npc = Art.npc("npc_merchant")
		if npc then
			local stall, stallContent = Components.panel({
				size = UDim2.fromOffset(NPC_W, panelH),
				position = UDim2.fromOffset(40, band + 90),
				dark = true,
			})
			stall.Name = "MerchantNpc"
			stall.Parent = body
			Art.put(stallContent, npc, { scaleType = Enum.ScaleType.Crop })
			left = 40 + NPC_W + 16
		end
		local panel, content = Components.panel({
			size = UDim2.new(1, -(left + 40), 0, panelH),
			position = UDim2.fromOffset(left, band + 90),
			title = { "@merchant", Words.merchant }, -- 画面の題はアイコン＋語（D-264）
		})
		panel.Name = "Panel"
		panel.Parent = body
		-- ×：着いたあとは取引を終える確認を出す。向かっている間は面を閉じるだけ（D-457）
		local close = Components.closeButton(function()
			if arrived then
				askEnd(here.partyIndex)
			else
				api.close()
			end
		end)
		close.AnchorPoint = Vector2.new(0.5, 0.5)
		close.Position = UDim2.new(1, -12, 0, 12)
		close.ZIndex = 20
		close.Parent = panel
		-- 品のカード
		-- 品を並べる台はくぼんだ溝の部品（D-395）。外の枠に下地、中の列（Row）に品のカードを並べる
		local gridHolder = Components.skin("well", {
			name = "Goods",
			size = UDim2.new(1, 0, 1, -92),
			material = "well",
		})
		gridHolder.Parent = content
		local grid: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			[CHILDREN] = {
				Components.padding(10, 10, 10, 10),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 12),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = gridHolder,
		})
		for i, it in items do
			local sel = i == pick
			local base = if it.supply then nil else master.equipmentBases[it.baseId]
			-- 品のカード：羊皮紙のカードの部品（D-395）。中身は中の列（Column）に縦に並べる
			local cardBtn = Components.skin("card", {
				name = "Good" .. i,
				size = UDim2.new(1 / #items, -12 * (#items - 1) / #items, 1, 0),
				button = true,
				material = "parchment",
				grain = 0.85,
			}) :: TextButton
			cardBtn.LayoutOrder = i
			cardBtn.Active = not it.bought
			cardBtn.Parent = grid
			-- 選んだ品は琥珀、ほかはレアリティの色の縁（部品の縁の上に重ねる）
			new("Frame", {
				Name = "RarityRim",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 4,
				[CHILDREN] = {
					Components.corner(10),
					Components.stroke(
						if sel then C.selAmber elseif it.supply then C.bronze else ChestCommon.rarityColor(it.rarity),
						if sel then 4 else 3
					),
				},
				Parent = cardBtn,
			})
			local card: Frame = new("Frame", {
				Name = "Column",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = {
					Components.padding(12, 10, 10, 10),
					new("UIListLayout", {
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						Padding = UDim.new(0, rowGap),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = cardBtn,
			})
			cardBtn.Activated:Connect(function()
				if not it.bought then
					pick = i
					render()
				end
			end)
			local function txt(order: number, t: string, size: number, color: Color3, wrap: boolean?): TextLabel
				local l = Components.text({ text = t, size = size, color = color, font = Tokens.font.number })
				l.LayoutOrder = order
				if wrap then
					l.AutomaticSize = Enum.AutomaticSize.Y
					l.Size = UDim2.fromScale(1, 0)
					l.TextWrapped = true
				end
				l.TextTransparency = if it.bought then 0.55 else 0
				l.Parent = card
				return l
			end
			-- 品の絵（または絵の代わりのアイコン）。買った✓・売り切れはこの上に重ねる
			local pic: GuiObject
			if it.supply then
				-- 数量限定の品（D-325）：帯は Limited、アイテムのアイコンと名前×数
				local def = master.items[it.itemId]
				txt(1, Words.limited, 21, C.bronze)
				-- 道具の絵（倉庫・宝箱と同じ画像）。絵がなければアイコン
				local art = Art.icon(Art.item(it.itemId), picSize, 2)
				if art then
					art.ImageTransparency = if it.bought then 0.55 else 0
					art.Parent = card
					pic = art
				else
					pic = txt(2, SUPPLY_ICON[it.itemId] or Components.icon.ticket, 44, C.inkDark)
				end
				txt(
					3,
					Loc.src(if def then def.nameEn or def.name else it.itemId) .. " ×" .. it.count,
					21,
					C.inkDark,
					true
				)
			else
				txt(1, ChestCommon.rarityLabel(it.rarity), 21, ChestCommon.rarityColor(it.rarity)) -- 形＋名前（D-288）
				-- 装備の絵（見た目の段：D-254）。絵がなければ枠のアイコン
				local art = Art.icon(Art.equip(it), picSize, 2)
				if art then
					art.ImageTransparency = if it.bought then 0.55 else 0
					art.Parent = card
					pic = art
				else
					pic = txt(2, WarehouseCommon.icon[if base then base.slot else "weapon"] or "?", 44, C.inkDark)
				end
			end
			if not it.supply then
				txt(3, WarehouseCommon.fullName(it), 21, C.inkDark, true)
			end
			if it.supply and not it.bought and it.stock then
				-- 残りの在庫（D-328）
				txt(4, Loc.fmt(Words.inStock, it.stock), 21, C.ch28)
			end
			-- 戦力（D-500）。倉庫と同じ札。0 は戦力に入らない品（風の指輪・護符）なので出さない
			local power = if it.supply then 0 else Power.item(view, it, master)
			if power > 0 then
				local pp = WarehouseCommon.powerPill(power, pillSize)
				pp.LayoutOrder = 4
				pp.Parent = card
			end
			-- 性能と▲は横に並べる（戦力の行を足しても、値段がカードの下からはみ出さないように）
			local vals = if it.supply then {} else WarehouseCommon.values(it)
			local best = if it.bought or it.supply then nil else MerchantView.best(view, it, master, deps)
			if vals[1] or best then
				local line: Frame = new("Frame", {
					Name = "Values",
					LayoutOrder = 5,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					Parent = card,
				})
				local row: Frame = new("Frame", {
					Name = "Row",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(0.5, 0),
					AutomaticSize = Enum.AutomaticSize.XY,
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							Padding = UDim.new(0, 8),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = line,
				})
				fitWidth(row, line)
				if vals[1] then
					local p = WarehouseCommon.pill(vals[1].icon, vals[1].text, pillSize, nil, "tag") -- 質感の部品の札（D-395）
					p.LayoutOrder = 1
					p.Parent = row
				end
				if best then
					local up = txt(
						2,
						if best.ratio
							then string.format("▲×%.2f", best.ratio)
							else "▲" .. best.delta .. EquipChoice.unit(it, master),
						25,
						C.up
					)
					up.Parent = row
				end
			end
			-- 値段は数字の下地のくぼみ（D-395）
			local price =
				WarehouseCommon.pill(Components.icon.coin, HubState.formatNumber(it.price), pillSize, nil, "well")
			price.LayoutOrder = 6
			if view.gold < it.price and not it.bought then
				for _, c in price:GetDescendants() do
					if c:IsA("TextLabel") then
						c.TextColor3 = C.warnDark
					end
				end
			end
			price.Parent = card
			if it.bought then
				-- 装備は買った✓、数量限定の品は売り切れ（D-328）。カードの縦の並び（UIListLayout）に入れると
				-- 品が下へずれて枠をはみ出すので、品の絵の上に重ねる
				local stamp = Components.text({
					text = if it.supply then Words.soldOut else "✓",
					size = if it.supply then 30 else 64,
					color = C.inkDark, -- 押せない印なので彩度を上げない（D-222）。暗い字＋明るい縁で絵の上でも読む
					font = Tokens.font.number,
				})
				stamp.Name = "Stamp"
				stamp.AnchorPoint = Vector2.new(0.5, 0.5)
				stamp.Position = UDim2.fromScale(0.5, 0.5)
				stamp.Rotation = -14
				stamp.ZIndex = pic.ZIndex + 1
				-- 品の絵（銅色の指輪など）の上でも読めるよう、カードの地の色で縁取る
				new("UIStroke", { Color = C.ch75, Thickness = 3, Parent = stamp })
				stamp.Parent = pic
			end
		end
		-- 下：残り時間と買う
		local foot: Frame = new("Frame", {
			Name = "Footer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 82),
			BackgroundTransparency = 1,
			Parent = content,
		})
		if not arrived then
			-- 向かっている：着くまでの時計（D-274）
			local timer =
				WarehouseCommon.pill("@time", Fmt.src(Words.arrivesIn) .. " " .. clock(here.arriveIn or 0), 30)
			timer.AnchorPoint = Vector2.new(0, 0.5)
			timer.Position = UDim2.fromScale(0, 0.5)
			timer.Parent = foot
		end
		local full = Inventory.warehouseFree(view) < 1 and not (cur and cur.supply) -- 数量限定の品は倉庫の枠を使わない
		local can = arrived and cur ~= nil and not cur.bought and not full and not poor
		if arrived and (full or poor) then
			local why =
				WarehouseCommon.pill(if full then WarehouseCommon.icon.warehouse else Components.icon.coin, "⚠", 25)
			why.AnchorPoint = Vector2.new(1, 0.5)
			why.Position = UDim2.new(1, -340, 0.5, 0)
			why.Parent = foot
		end
		local buy = Components.button({
			kind = if can then "gold" else "disabled",
			width = 320,
			icon = "@merchant",
			label = Words.buy,
			cost = if cur then HubState.formatNumber(cur.price) else nil,
			name = "Buy",
			reason = if not arrived then Words.reason.partyOnTheWay else nil, -- 着くまで買えない（D-274）
			blocked = { reason = "busy", target = "merchant" }, -- 計測（D-390）
			glyph = "A",
			onClick = function()
				if busy or not can then
					return
				end
				busy = true
				-- 返事を待つ間のエラーで busy が残ると買えなくなる。必ず戻す
				local bought, r = pcall(
					Session.sendAndWait,
					{ type = "BuyFromMerchant", eventSlot = slot, itemIndex = (cur :: any).idx }
				)
				busy = false
				local partyIndex = here.partyIndex
				if bought and r and r.ok then
					Sfx.play("merchant_buy") -- 布袋の受け渡し（D-393）
					askEnd(partyIndex) -- 買ったあとに取引を終えるか聞く（D-457）
				end
				render()
				-- 品の取り直しは待たない（返事が遅れても画面と確認の窓を止めない）
				task.spawn(function()
					local ok, g = pcall(Session.query, { kind = "merchant", eventSlot = slot })
					if ok and g and alive then
						goods = g
						render()
					end
				end)
			end,
		})
		buy.AnchorPoint = Vector2.new(1, 0.5)
		buy.Position = UDim2.fromScale(1, 0.5)
		buy.Parent = foot
	end

	render()
	-- 1秒ごとに見直すが、作り直すのは見えるものが変わったときだけ（作り直しの間に押した品・ボタンが消えないように）
	local function shownKey(): string
		local view = Session.view
		if view == nil then
			return ""
		end
		local k = tostring(view.gold) .. ":" .. tostring(pick)
		for _, p in Game.query.merchantPresence(view, Session.now(), master) do
			if p.eventSlot == slot then
				k ..= ":" .. tostring(p.phase) .. ":" .. (if p.phase == "here" then "" else tostring(p.arriveIn))
			end
		end
		return k
	end
	local lastKey = shownKey()
	task.spawn(function()
		while alive do
			task.wait(1)
			if alive and not busy then
				local k = shownKey()
				if k ~= lastKey then
					lastKey = k
					render()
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

Nav.register("Merchant", build)

return {}
