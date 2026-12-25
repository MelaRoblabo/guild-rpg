--!strict
-- S-42 装備の選択（D-130・D-218 ③・D-231 ⑤⑭・D-232 ⑥）。問い＝「どれを着ける？」。宝箱の明かす画面の右の面と同じ形。
--   - 上の並んだタブ＝枠（武器・防具・補助）。左＝付けられる倉庫の品だけの一覧（他の人が付けている品は出さない）。
--     一覧の先頭は今の装備の行：能力・エンチャントと「外す」のボタン（押すとすぐ外れ、上に外すと下がる戦力）。初期の選択は差が一番大きい品。
--   - 差は戦力（D-500）で、大きい順。補助も同じ数字で比べる（D-501）。護符は XP の倍率。
--   - 右＝その人の面：変わる値の行だけ。新しい値の棒、白い目盛り＝今の値、右に▲▼（前と今を2枚並べない）。
--   - Equip＝右下の金（人＋剣）。「外す」の行を選んだときはアイコンが「外す」に変わる（D-232 ⑥）。外した品は倉庫へ。

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local AdvCommon = require("./AdvCommon")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local HubState = require("../../hub/HubState")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local EquipChoice = require("../../adventurers/EquipChoice")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local I = AdvCommon.icon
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
	power = Power.member,
}

local SLOTS = { "weapon", "armor", "sub" }
local RIGHT_W = 456
local KEY_LABEL = {
	atk = { icon = I.attack, text = "" },
	pdef = { icon = I.pdef, text = "" },
	mdef = { icon = I.mdef, text = "" },
	maxHp = { icon = "", text = "HP" },
	mag = { icon = "", text = "MAG" },
	agi = { icon = "", text = "AGI" },
	dex = { icon = "", text = "DEX" },
	expRate = { icon = "", text = "XP" },
}

local function deltaText(c: EquipChoice.Candidate): (string, Color3)
	if c.ratio and c.power == 0 then
		if c.ratio >= 1 then
			return Loc.key("UI.EquipSelect.xpUp", "XP ▲×{1}", { string.format("%.2f", c.ratio) }), C.up
		end
		return Loc.key("UI.EquipSelect.xpDown", "XP ▼×{1}", { string.format("%.2f", c.ratio) }), C.warn
	end
	local p = c.power or 0 -- 戦力の差（D-500）
	if p > 0 then
		return "▲" .. HubState.formatNumber(p), C.up
	elseif p < 0 then
		return "▼" .. HubState.formatNumber(-p), C.warn
	end
	return "", C.inkMid
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local uid = (params :: any).uid
	local tab = (params :: any).slot or "weapon"
	local band = Root.bandBottom()
	local frame = Screen.scene("EquipSelect")
	Screen.closeTopRight(frame, api.close)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local pick: string? = nil -- 選んだ品の uid（"" は外す）
	local busy = false
	local render: () -> ()
	-- 付け替える・外す（id が "" なら外す）
	local function apply(id: string)
		if busy then
			return
		end
		busy = true
		local r = if id == ""
			then Session.sendAndWait({ type = "Unequip", adventurerUid = uid, slot = tab })
			else Session.sendAndWait({ type = "Equip", adventurerUid = uid, equipmentUid = id })
		busy = false
		if r and r.ok then
			Sfx.play("equip_change") -- 装備の金具の音（D-393）
			api.close()
		else
			render()
		end
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local adv = view.adventurers[uid]
		if adv == nil then
			api.close()
			return
		end
		local curUid = adv.equipment and adv.equipment[tab]
		local list = EquipChoice.candidates(view, adv, tab, master, deps)
		if pick == nil or (pick ~= "" and view.equipment[pick] == nil) then
			pick = if list[1] then list[1].uid elseif curUid then "" else nil
		end

		-- 枠のタブ
		-- 台はくぼみ、タブは押せる丸札（選んだ方が金：D-395）
		local tray, tabs = WarehouseCommon.tray("Slots", 0, UDim2.fromOffset(0, 74), true, 10, body)
		tray.Position = UDim2.fromOffset(40, band + 12)
		for i, id in SLOTS do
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
					pick = nil
					render()
				end
			end)
		end

		-- 左：候補の一覧（暗い木）
		local left, leftContent = Components.panel({
			size = UDim2.new(1, -(40 + 24 + RIGHT_W + 40), 0, 392),
			position = UDim2.fromOffset(40, band + 98),
			dark = true,
		})
		left.Name = "Candidates"
		left.Parent = body
		local scroll: ScrollingFrame = new("ScrollingFrame", {
			Name = "List",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = C.bronze,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
				Components.padding(4, 10, 4, 4),
			},
			Parent = leftContent,
		})
		local function row(order: number, id: string, selected: boolean, height: number?): TextButton
			-- 行はカードの部品。選んだ行は琥珀の細い輪（D-395）
			local r = Components.skin("card", {
				name = "Row_" .. (if id == "" then "Unequip" else id),
				button = true,
				size = UDim2.new(1, 0, 0, height or 86), -- 品の絵（66）が行の縁にくっつかないよう 80 → 86
				material = "card",
				grain = 0.55,
			}) :: TextButton
			r.LayoutOrder = order
			r.Parent = scroll
			if selected then
				ChestCommon.ring(r, C.selAmber, 3)
			end
			r.Activated:Connect(function()
				pick = id
				render()
			end)
			return r
		end
		local function well(
			parent: GuiObject,
			icon: string,
			rarity: number?,
			grade: number?,
			image: string?,
			item: any?
		)
			-- 品の絵はくぼみの部品（D-395）。エンチャントのランクは面の色（D-316）、レアリティは細い輪
			local w, wFill = ChestCommon.equipWell(item, {
				name = "Icon",
				position = UDim2.fromOffset(10, 10),
				size = UDim2.fromOffset(66, 66),
				ring = 0,
			})
			w.ZIndex = 3
			w.Parent = parent
			if rarity then
				ChestCommon.ring(w, ChestCommon.rarityColor(rarity), 3)
			end
			local t = Components.text({
				text = icon,
				size = 34,
				color = C.inkLight,
				font = Tokens.font.number,
			})
			t.AnchorPoint = Vector2.new(0.5, 0.5)
			t.Position = UDim2.fromScale(0.5, 0.5)
			t.ZIndex = 3
			t.Parent = w
			if Art.put(wFill, image, { inset = 4 }) then
				t.Visible = false -- 品の絵（D-254）
			end
			if grade and grade > 0 then
				local g = Components.text({
					text = "+" .. grade,
					size = 21,
					color = C.numHi,
					font = Tokens.font.number,
					stroke = true,
				})
				g.AnchorPoint = Vector2.new(1, 1)
				g.Position = UDim2.new(1, -2, 1, 0)
				g.ZIndex = 4
				g.Parent = w
			end
		end
		local function delta(parent: GuiObject, text: string, color: Color3)
			if text == "" then
				return
			end
			local d =
				Components.text({ text = text, size = 25, color = color, font = Tokens.font.number, stroke = false })
			d.AnchorPoint = Vector2.new(1, 0.5)
			d.Position = UDim2.new(1, -14, 0.5, 0)
			d.TextColor3 = if color == C.up then C.upDark else C.warnDark
			d.ZIndex = 3
			d.Parent = parent
		end
		-- 性能の札とエンチャントの行。right は右の数字・ボタンのために空ける幅
		local function values(r: GuiObject, item: any, enchant: TextLabel?, right: number): Frame
			local vals: Frame = new("Frame", {
				Name = "Values",
				Position = UDim2.fromOffset(86, 0),
				Size = UDim2.new(1, -86 - right, 1, 0),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = {
					new("UIListLayout", {
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = r,
			})
			local pills: Frame = new("Frame", {
				Name = "Pills",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 36),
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
				Parent = vals,
			})
			for k, v in WarehouseCommon.values(item) do
				if v.icon ~= WarehouseCommon.icon.modifier then
					local p = WarehouseCommon.pill(v.icon, v.text, 23, nil, "tag")
					p.LayoutOrder = k
					p.Parent = pills
				end
			end
			if enchant then
				enchant.TextXAlignment = Enum.TextXAlignment.Left
				enchant.LayoutOrder = 2
				enchant.ZIndex = 3
				enchant.Parent = vals
			end
			return vals
		end
		-- 先頭：今の装備。能力を確かめる行で、右のボタンを押すと外れる（上の▼は外すと下がる戦力）
		local cur = if curUid then view.equipment[curUid] else nil
		if cur then
			local h = 132
			local r = row(1, "", pick == "", h)
			well(r, I[tab], cur.rarity, cur.grade, Art.equip(cur), cur)
			local icon = r:FindFirstChild("Icon") :: GuiObject?
			if icon then
				icon.Position = UDim2.fromOffset(10, (h - 66) // 2)
			end
			local vals = values(r, cur, ChestCommon.enchantLabel(cur, 17, true), 176)
			local head =
				Components.text({ text = Words.smith.equipped, size = 21, color = C.numHi, font = Tokens.font.display })
			head.Name = "Equipped"
			head.LayoutOrder = 0
			head.ZIndex = 3
			head.Parent = vals
			local off = Components.button({
				kind = "brown",
				width = 148,
				height = 66,
				label = Words.unequip,
				name = "UnequipNow",
				onClick = function()
					apply("")
				end,
			})
			off.AnchorPoint = Vector2.new(1, 1)
			off.Position = UDim2.new(1, -12, 1, -10)
			off.ZIndex = 4
			off.Parent = r
			local loss = -EquipChoice.powerDelta(view, adv, tab, nil, master, deps)
			if loss > 0 then
				local d = Components.text({
					text = "▼" .. HubState.formatNumber(loss),
					size = 23,
					color = C.warnDark,
					font = Tokens.font.number,
				})
				d.Name = "Loss"
				d.AnchorPoint = Vector2.new(0.5, 0)
				d.Position = UDim2.new(1, -86, 0, 12)
				d.ZIndex = 4
				d.Parent = r
			end
		end
		for i, c in list do
			local item = view.equipment[c.uid]
			-- エンチャント（最大3つ＋特産品の効果）は札に並べると行からはみ出すので、値の札の下に折り返す行で出す（D-410）。
			-- 2行になる品の行だけ高くする
			local enchant = ChestCommon.enchantLabel(item, 17, true)
			local long = enchant ~= nil and #enchant.Text > 50 -- 1行（約50字）に収まらないときだけ高くする
			local h = if long then 124 else 86
			local r = row(1 + i, c.uid, pick == c.uid, h)
			well(r, I[tab], item.rarity, item.grade, Art.equip(item), item)
			local icon = r:FindFirstChild("Icon") :: GuiObject?
			if icon then
				icon.Position = UDim2.fromOffset(10, (h - 66) // 2)
			end
			values(r, item, enchant, 150)
			local txt, col = deltaText(c)
			delta(r, txt, col)
		end

		-- 右：その人の面（変わる値の行だけ。棒＝新しい値、白い目盛り＝今の値、▲▼）
		local right, rc = Components.panel({
			size = UDim2.fromOffset(RIGHT_W, 392),
			position = UDim2.new(1, -40, 0, band + 98),
			anchor = Vector2.new(1, 0),
			title = adv.name,
		})
		right.Name = "Compare"
		right.Parent = body
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = rc })
		if pick ~= nil then
			-- 一番上に戦力（D-500）。右の ▲▼ は一覧と同じ数
			local gain = EquipChoice.powerDelta(view, adv, tab, if pick == "" then nil else pick, master, deps)
			local pp = WarehouseCommon.powerPill(Power.adventurer(view, adv, master) + gain, 25, nil, gain)
			pp.LayoutOrder = 0
			pp.Parent = rc
			local rows = EquipChoice.compare(view, adv, tab, if pick == "" then nil else pick, master, deps)
			for i, rr in rows do
				local lab = KEY_LABEL[rr.key]
				local isXp = rr.key == "expRate"
				local before = if isXp then 1 + rr.before else rr.before
				local after = if isXp then 1 + rr.after else rr.after
				-- 値の行はカードの部品（D-395）。余白は中の枠（Inner）に置く
				local lineBox = Components.skin("card", {
					name = "Row_" .. rr.key,
					size = UDim2.new(1, 0, 0, 56),
					material = "card",
					grain = 0.55,
				})
				lineBox.LayoutOrder = i
				lineBox.Parent = rc
				local line: Frame = new("Frame", {
					Name = "Inner",
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					ZIndex = 3,
					[CHILDREN] = { Components.padding(0, 12, 0, 12) },
					Parent = lineBox,
				})
				local l = Components.text({
					text = (lab.icon ~= "" and lab.icon or lab.text),
					size = 25,
					color = C.inkLight, -- 暗いカードの上なので明るい字
					font = Tokens.font.number,
				})
				l.AnchorPoint = Vector2.new(0, 0.5)
				l.Position = UDim2.fromScale(0, 0.5)
				l.Parent = line
				-- 棒の尺度：大きい方が 3/4（宝箱 v3 と同じ表示用の倍率）
				local top = math.max(before, after) / 0.75
				local track: Frame = new("Frame", {
					Name = "Bar",
					Position = UDim2.new(0, 64, 0.5, -14),
					Size = UDim2.new(1, -64 - 110, 0, 28),
					BackgroundColor3 = C.barTrack,
					[CHILDREN] = { Components.corner(8) },
					Parent = line,
				})
				Components.backdrop(track, "well", { material = "well" }) -- 棒の溝はくぼみの部品（D-395。色の棒は触らない）
				new("Frame", {
					Name = "Fill",
					Position = UDim2.fromOffset(2, 2),
					Size = UDim2.new(math.clamp(after / math.max(1e-6, top), 0, 1), -4, 1, -4),
					BackgroundColor3 = C.barFill,
					[CHILDREN] = { Components.corner(6) },
					Parent = track,
				})
				new("Frame", {
					Name = "Now",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(math.clamp(before / math.max(1e-6, top), 0, 1), 0, 0, -3),
					Size = UDim2.new(0, 4, 1, 6),
					BackgroundColor3 = C.inkWhite,
					Parent = track,
				})
				local num = Components.text({
					text = if isXp then string.format("×%.2f", after) else tostring(after),
					size = 23,
					color = C.inkWhite,
					font = Tokens.font.number,
					stroke = true,
				})
				num.AnchorPoint = Vector2.new(0.5, 0.5)
				num.Position = UDim2.fromScale(0.5, 0.5)
				num.Parent = track
				local up = after > before
				local diff = if isXp
					then string.format("×%.2f", after / before)
					else tostring(math.abs(after - before))
				local d = Components.text({
					text = (if up then "▲" else "▼") .. diff,
					size = 25,
					color = if up then C.upDark else C.warnDark, -- 暗いカードの上の色（D-395）
					font = Tokens.font.number,
				})
				d.AnchorPoint = Vector2.new(1, 0.5)
				d.Position = UDim2.fromScale(1, 0.5)
				d.Parent = line
			end
		end

		-- 右下：Equip（金）。外すの行なら外すのアイコン
		local actions = Screen.actionRow(body)
		local unequip = pick == ""
		local main = Components.button({
			kind = if pick ~= nil then "gold" else "disabled",
			width = 320,
			icon = if unequip then Components.plain(I[tab]) .. "→" else I[tab], -- 付ける枠のアイコン（Equip＝枠：D-256）。外す＝枠＋外への矢印（D-232 ⑥）
			label = if unequip then Words.unequip else Words.equip,
			name = if unequip then "Unequip" else "Equip",
			glyph = "A",
			onClick = function()
				if pick ~= nil then
					apply(pick)
				end
			end,
		})
		main.LayoutOrder = 2
		main.Parent = actions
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
		end,
	}
end

Nav.register("EquipSelect", build)

return {}
