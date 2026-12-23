--!strict
-- 倉庫の画面（S-50・S-51）で共有するもの：アイコン、品の性能の札、マス、重ねる面、スイッチ、線のスライドバー（D-468）。

local UserInputService = game:GetService("UserInputService")

local AutoSell = require("@game/ReplicatedStorage/Core/AutoSell")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local HubState = require("../../hub/HubState")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local WarehouseCommon = {}

WarehouseCommon.deps = { value = Formulas.bulkSellValue, price = Inventory.equipmentSellPrice }

-- 仮のアイコン（文字）。素材ができたら画像に差し替える（D-227 ②）
WarehouseCommon.icon = {
	weapon = "@slot_weapon",
	armor = "@slot_armor",
	sub = "@slot_sub",
	items = "@ticket",
	sort = "▦",
	recycle = "@gold",
	bulk = "@gold",
	pin = "@pin",
	modifier = "◉",
	warehouse = "@warehouse",
	warn = "⚠",
	potion = "◈",
	desc = "@down",
	asc = "@up",
}

-- 並べ替えの種類のアイコン（レアリティ＝形、性能＝剣、売却額＝コイン、新しい順＝＋）
WarehouseCommon.sortIcon = { rarity = "@special", power = "@attack", sell = "@gold", new = "✚" }

-- 品の性能の札：{ icon, text }（武器＝攻撃、防具・盾＝物理防御と魔法防御を別の札、指輪＝能力、護符＝XP の倍率。D-231 ⑭）
function WarehouseCommon.values(item: any): { { icon: string, text: string } }
	local base = master.equipmentBases[item.baseId]
	if base == nil then
		return {}
	end
	local mult = Formulas.equipMult(item.rarity, item.grade, item.itemLevel or 1, master.K)
	local out = {}
	if base.atk then
		-- レリックは攻撃力の倍率も掛ける（D-444 ③。冒険者の実効値と同じ）
		table.insert(
			out,
			{ icon = "@attack", text = tostring(math.floor(base.atk * mult * Formulas.relicAtkMult(item, master))) }
		)
	end
	-- 物理防御と魔法防御は足さずに別の札にする（合計の行の pdef・mdef とそろえる）
	if base.pdef then
		table.insert(out, { icon = "@pdef", text = tostring(math.floor(base.pdef * mult)) })
	end
	if base.mdef then
		table.insert(out, { icon = "@mdef", text = tostring(math.floor(base.mdef * mult)) })
	end
	for stat, v in base.stats or {} do
		table.insert(out, { icon = "", text = string.upper(stat) .. " " .. math.floor(v * mult) })
	end
	-- 割合の指輪（D-345）：レアリティ・グレードだけ掛かる（アイテムレベルでは伸びない）
	for stat, v in Formulas.equipStatPct(item, master) do
		table.insert(
			out,
			{ icon = "", text = string.format("%s +%d%%", string.upper(stat), math.floor(v * 100 + 0.5)) }
		)
	end
	if base.expPct then
		local x = 1 + Formulas.equipExpPct(item, master)
		table.insert(out, { icon = "", text = Loc.key("UI.Common.xpMult", "XP ×{1}", { string.format("%.2f", x) }) })
	end
	local sig = if item.signatureId then master.signatures[item.signatureId] else nil
	if sig then
		-- 特産品の固有の効果（D-411）。エンチャントの前に1行
		table.insert(out, { icon = WarehouseCommon.icon.modifier, text = Loc.signatureDesc(sig) })
	end
	local relic = if item.relicId then master.relics[item.relicId] else nil
	if relic and relic.descEn then
		-- レリックの固有の効果（D-444）
		table.insert(out, { icon = WarehouseCommon.icon.modifier, text = Loc.relicDesc(relic) })
	end
	for _, id in Inventory.modifierIds(item) do
		local mod = master.modifiers[id]
		if mod then
			-- エンチャント（D-303）。効果の1行（D-315）。複数あれば1つずつ（D-410）。倉庫の詳細では品名の下に別に出すので、この札は使わない
			table.insert(out, { icon = WarehouseCommon.icon.modifier, text = Loc.modifierDesc(mod) })
		end
	end
	return out
end

-- 品の名前（修飾語＋装備名＋グレード）
function WarehouseCommon.fullName(item: any): string
	return ChestCommon.itemName(item) .. (if item.grade > 0 then " +" .. item.grade else "")
end

-- 装備できる職業（英語名）
function WarehouseCommon.jobs(item: any): { string }
	local out = {}
	for _, job in master.raw.Jobs do
		if Inventory.canEquip(job.id, item.baseId, master) then
			table.insert(out, Loc.jobName(job))
		end
	end
	return out
end

-- 装備できる職業の見せ方。職業が増えても枠からはみ出さないよう、少ない側だけを並べる
--   全部の職業 → kind "all"（1つの札）
--   付けられない職業のほうが少ない → kind "notFor"（付けられない職業を並べる）
--   それ以外 → kind "only"（付けられる職業を並べる）
function WarehouseCommon.jobView(item: any): { kind: string, names: { string } }
	local can, cannot = {}, {}
	for _, job in master.raw.Jobs do
		if Inventory.canEquip(job.id, item.baseId, master) then
			table.insert(can, Loc.jobName(job))
		else
			table.insert(cannot, Loc.jobName(job))
		end
	end
	if #cannot == 0 then
		return { kind = "all", names = {} }
	end
	if #cannot < #can then
		return { kind = "notFor", names = cannot }
	end
	return { kind = "only", names = can }
end

-- 暗い凹みの札（アイコンと文字）
-- text は文字か、アイコンと語の並び（Components.setParts）
-- material を渡すと質感の部品の丸札（D-395。"tag"＝押せない札、"well"＝数字の下地のくぼみ）。
--   そのときは外の枠（下地）と中の列（Row：並べ方と余白）に分かれる。札に後から物を足すときは2つ目の戻り値（列）に入れる。
--   material なし（今までの単色の札）では2つ目の戻り値も札そのもの（外の画面の呼び出しが札の中を探しているため既定は変えない）
function WarehouseCommon.pill(
	icon: string,
	text: string | { string },
	size: number?,
	iconColor: Color3?,
	material: string?
): (Frame, Frame)
	local h = if size and size < 25 then 36 else 44
	local pill: Frame
	local row: Frame
	if material then
		pill = new("Frame", {
			Name = "Pill",
			Size = UDim2.fromOffset(0, h),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
		})
		row = new("Frame", {
			Name = "Row",
			Size = UDim2.fromOffset(0, h),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 2,
			[CHILDREN] = {
				Components.padding(0, 14, 0, 10),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = pill,
		})
	else
		pill = new("Frame", {
			Name = "Pill",
			Size = UDim2.fromOffset(0, h),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch13,
			[CHILDREN] = {
				Components.corner(h / 2),
				Components.padding(0, 14, 0, 10),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
		})
		row = pill
	end
	if icon ~= "" then
		local ic = Components.text({
			text = icon,
			size = size or 25,
			color = iconColor or C.bronzeHi,
			font = Tokens.font.number,
		})
		ic.LayoutOrder = 1
		ic.Parent = row
	end
	local t = Components.text({
		text = if type(text) == "string" then text else "",
		size = size or 25,
		color = C.inkLight,
		font = Tokens.font.number,
	})
	if type(text) == "table" then
		Components.setParts(t, text)
	end
	t.LayoutOrder = 2
	t.Parent = row
	if material then
		Components.backdrop(pill, "pill", { material = material })
	end
	return pill, row
end

-- 戦力の札（D-500）「Power 2,292」。delta を渡すと増減を ▲▼ で添える（上がる分は緑・下がる分は赤で、一回り大きく）
function WarehouseCommon.powerPill(value: number, size: number?, word: string?, delta: number?): (Frame, TextLabel)
	local parts = { word or Words.power, HubState.formatNumber(value) }
	local pill, row = WarehouseCommon.pill("", parts, size, nil, "well")
	pill.Name = "Power"
	local text = row:FindFirstChildWhichIsA("TextLabel") :: TextLabel
	text.TextColor3 = C.numHi
	if delta and delta ~= 0 then
		local d = Components.text({
			text = (if delta > 0 then "▲" else "▼") .. HubState.formatNumber(math.abs(delta)),
			size = (size or 25) + 3,
			color = if delta > 0 then C.upDark else C.warnDark,
			font = Tokens.font.number,
		})
		d.Name = "Delta"
		d.LayoutOrder = 3
		d.Parent = row
	end
	return pill, text
end

-- 「だれに付けるか」の行の右側（D-505）：付けたあとの戦力と増減の札。下に小さく、変わる値（ATK など）
function WarehouseCommon.wearInfo(
	row: GuiObject,
	power: number,
	gain: number,
	note: string,
	noteColor: Color3,
	z: number
)
	local pill = WarehouseCommon.powerPill(power, 25, nil, gain)
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.Position = UDim2.new(1, -14, 0, 8)
	pill.ZIndex = z
	pill.Parent = row
	local t = Components.text({ text = note, size = 19, color = noteColor, font = Tokens.font.number })
	t.Name = "Change"
	t.AnchorPoint = Vector2.new(1, 1)
	t.Position = UDim2.new(1, -18, 1, -8)
	t.ZIndex = z
	t.Parent = row
end

-- 押せる丸札（タブ・並べ替え・切り替え）。選ばれているものは金（D-395。AdvList の pillButton と同じ作り）。
-- 語は子の文字に置く（ボタン自身の文字は下地の部品に隠れるため）
export type PillButtonProps = {
	name: string,
	order: number?,
	size: UDim2,
	text: string?,
	parts: { string }?,
	textSize: number?,
	font: Font?,
	color: Color3?, -- 文字の色（既定：選ばれていれば暗い字、そうでなければ明るい字）
	textTransparency: number?,
	on: boolean,
	z: number,
	parent: GuiObject?,
}
function WarehouseCommon.pillButton(p: PillButtonProps): (TextButton, TextLabel)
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
		color = p.color or (if p.on then C.inkDark else C.inkLight),
		font = p.font or Tokens.font.number,
	})
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.ZIndex = 2
	t.TextTransparency = p.textTransparency or 0
	t.Parent = b
	if p.parts then
		Components.setParts(t, p.parts)
	else
		Components.setText(t, p.text or "")
	end
	return b, t
end

-- 丸札を並べるくぼんだ台（D-395。AdvList の tray と同じ作り）。戻り値：台と、丸札を入れる列
function WarehouseCommon.tray(
	name: string,
	order: number,
	size: UDim2,
	auto: boolean,
	z: number,
	parent: GuiObject?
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

-- 角の小さな丸（レアリティの形・ピン・選んだ印）
local function badge(parent: GuiObject, text: string, fill: Color3, ink: Color3, pos: UDim2, z: number): TextLabel
	local b: TextLabel = new("TextLabel", {
		Name = "Badge",
		Text = "",
		TextSize = 17,
		FontFace = Tokens.font.number,
		TextColor3 = ink,
		BackgroundColor3 = fill,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(30, 30),
		ZIndex = z,
		[CHILDREN] = { Components.corner(15), Components.stroke(C.ch13, 2) },
		Parent = parent,
	})
	Components.setText(b, text) -- 「@キー」なら絵（D-256）
	return b
end

export type TileProps = {
	name: string,
	icon: string,
	image: string?, -- 品の絵（あれば記号の代わりに出す：15章 §4）
	rarity: number?,
	grade: number?,
	count: number?,
	item: any?, -- 装備の品。エンチャントのランクでマスの背景の色を変える（D-303・D-316）
	pinned: boolean?,
	selected: boolean?, -- 選んだ品。枠の色は変えず、白い外の縁で示す（D-303）
	order: number,
	onClick: () -> (),
}

-- 格子のマス（106×104）：品の絵＋レアリティの色の枠＋グレード（右下）＋保護のピン（右上・小さく）。
-- レアリティの形の印は出さない（枠の色で分かる）。エンチャント装備は背景の色、選んだ品は白い外の縁（D-303）
function WarehouseCommon.tile(p: TileProps): TextButton
	-- 品のマスはカードの部品（D-395）。エンチャントは面の紫、レアリティは縁の細い輪で残す（ChestCommon.equipWell）
	local b = ChestCommon.equipWell(p.item, { name = p.name, kind = "card", button = true, ring = 0 }) :: TextButton
	b.LayoutOrder = p.order
	b.ZIndex = if p.selected then 9 else 8 -- 選んだマスの縁が隣のマスの下にならないように
	if p.rarity then
		ChestCommon.ring(b, ChestCommon.rarityColor(p.rarity), 3)
	end
	if p.selected then
		new("Frame", {
			Name = "Selected",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 10, 1, 10),
			BackgroundTransparency = 1,
			ZIndex = 9,
			[CHILDREN] = { Components.corner(14), Components.stroke(C.inkWhite, 3) },
			Parent = b,
		})
	end
	local ic = Components.text({ text = p.icon, size = 42, color = C.inkLight, font = Tokens.font.number })
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 9
	ic.Parent = b
	if Art.put(b, p.image, { inset = 10, zIndex = 9 }) then
		ic.Visible = false
	end
	if p.grade and p.grade > 0 then
		local g = Components.text({
			text = "+" .. p.grade,
			size = 23,
			color = C.numHi,
			font = Tokens.font.number,
			stroke = true,
		})
		g.AnchorPoint = Vector2.new(1, 1)
		g.Position = UDim2.new(1, -6, 1, -2)
		g.ZIndex = 10
		g.Parent = b
	end
	if p.count then
		local c = WarehouseCommon.pill("", "×" .. p.count, 21, nil, "tag")
		c.AnchorPoint = Vector2.new(1, 1)
		c.Position = UDim2.new(1, -4, 1, -4)
		c.ZIndex = 10
		c.Parent = b
	end
	if p.pinned then
		local pin = badge(b, WarehouseCommon.icon.pin, C.ch10, C.inkLight, UDim2.new(1, -6, 0, 6), 11)
		pin.Size = UDim2.fromOffset(22, 22)
		pin.TextSize = 13
		local corner = pin:FindFirstChildOfClass("UICorner")
		if corner then
			corner.CornerRadius = UDim.new(0, 11)
		end
	end
	b.Activated:Connect(p.onClick)
	return b
end

-- 押せる丸角の道具ボタン（茶。66×66 以上）
-- icon はアイコン1つ（語なし）か、アイコンと語の並び（{ "@gold", "Auto Sell" }：Components.setParts）
function WarehouseCommon.tool(name: string, icon: string | { string }, width: number, onClick: () -> ()): TextButton
	local b: TextButton = new("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(width, 66),
		BackgroundTransparency = 1,
		ZIndex = 10,
	})
	-- 押せる茶の丸札の部品（D-395。AdvList の並べ方のボタンと同じ）。語は下の子の文字
	Components.backdrop(b, "pill", { material = "tab" })
	-- 語を含むときは語の大きさ（D-245）
	local parts = if type(icon) == "table" then icon else nil
	local hasWord = parts ~= nil or (utf8.len(icon :: string) ~= nil and (utf8.len(icon :: string) :: number) > 3)
	local t = Components.text({
		text = if parts then "" else icon :: string,
		size = if hasWord then 21 else 30,
		color = C.inkLight,
		font = if hasWord then Tokens.font.display else Tokens.font.number,
	})
	if parts then
		Components.setParts(t, parts)
	end
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.5)
	t.ZIndex = 11
	t.Parent = b
	b.Activated:Connect(onClick)
	return b
end

-- オン／オフのスイッチ（120×66）
function WarehouseCommon.switch(name: string, on: boolean, onToggle: () -> ()): TextButton
	local b: TextButton = new("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(120, 66),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	-- 溝は丸札の部品（入＝金、切＝茶：D-395）、つまみは丸いボタンの部品（真鍮の輪と羊皮紙の面）
	local track = Components.skin("pill", {
		name = "Track",
		position = UDim2.fromOffset(6, 11),
		size = UDim2.fromOffset(108, 44),
		material = if on then "on" else "tab",
	})
	track.ZIndex = 12
	track.Parent = b
	local knob = Components.skin("round", {
		name = "Knob",
		position = UDim2.fromOffset(if on then 60 else 4, 5),
		size = UDim2.fromOffset(56, 56),
		material = "parchment",
	})
	knob.ZIndex = 13
	knob.Parent = b
	b.Activated:Connect(onToggle)
	return b
end

-- 線のスライドバー（D-468）：自動売却（S-51）と倉庫の Bulk Sell の同じ部品。戦力が線以下の品を売る。
--   左端 = 0（売らない）、右端 = 右端の割合（autoSellMaxRatio）。間は桁（log）で等間隔（AutoSell.ratioAt・posOf）。
--   左端のすぐ右（SLIDER_OFF_ZONE の位置）が lo（最低値の品に当たる割合）。
--   棒の上に「Sell up to」と線の 1/N（開封の画面の 1/N と同じ書き方）、0 のときは Off。
--   触った位置・引いた位置でつまみと数字が動き、指を離したら onPick（保存ボタンなし）
WarehouseCommon.SLIDER_OFF_ZONE = 0.06

export type LineSliderProps = {
	name: string,
	width: number,
	ratio: number,
	lo: number,
	hi: number,
	caption: (ratio: number) -> string, -- バーの上の1行（割合が 0 のときは Off）
	onPick: (ratio: number) -> (),
}

function WarehouseCommon.lineSlider(p: LineSliderProps): Frame
	local OFF = WarehouseCommon.SLIDER_OFF_ZONE
	local frame: Frame = new("Frame", {
		Name = p.name,
		Size = UDim2.fromOffset(p.width, 112),
		BackgroundTransparency = 1,
	})
	-- 今の線を1行で（0 のときは Off）
	local caption = Components.text({ text = "", size = 25, color = C.inkDark, font = Tokens.font.display })
	caption.Name = "Caption"
	caption.AutomaticSize = Enum.AutomaticSize.None
	caption.Size = UDim2.new(1, 0, 0, 40)
	caption.Parent = frame
	-- 棒（設定の音量の棒と同じ形：溝はくぼみの部品、中身は金の棒、つまみは丸）
	local bar: TextButton = new("TextButton", {
		Name = "Slider",
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 66),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local track, trackFill = Components.skin("well", {
		name = "Track",
		position = UDim2.fromOffset(0, 20),
		size = UDim2.new(1, 0, 0, 26),
		material = "well",
	})
	track.Parent = bar
	local level: Frame = new("Frame", {
		Name = "Level",
		Position = UDim2.fromOffset(3, 3),
		BackgroundColor3 = C.barFill,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(6) },
		Parent = trackFill,
	})
	local knob: Frame = new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = C.ch75,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(24), Components.stroke(C.bronze, 3) },
		Parent = bar,
	})
	local function show(ratio: number)
		local pos = AutoSell.posOf(ratio, p.lo, p.hi, OFF)
		level.Size = UDim2.new(pos, -6 * pos, 1, -6)
		level.Visible = pos > 0
		knob.Position = UDim2.new(pos, 24 - 48 * pos, 0.5, 0) -- つまみは棒の両端からはみ出さない
		caption.Text = if ratio <= 0 then Loc.src(Words.sellOff) else p.caption(ratio)
		caption.TextColor3 = if ratio <= 0 then C.ch45 else C.inkDark
	end
	local cur = p.ratio
	show(cur)
	local dragging = false
	local function ratioFrom(input: InputObject): number
		local x = (input.Position.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X)
		local r = AutoSell.ratioAt(math.clamp(x, 0, 1), p.lo, p.hi, OFF)
		return math.min(math.floor(r * 10000 + 0.5) / 10000, p.hi) -- 送る値は小数4桁まで
	end
	local function isPress(input: InputObject): boolean
		local t = input.UserInputType
		return t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
	end
	bar.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			cur = ratioFrom(input)
			show(cur)
		end
	end)
	local moveConn = UserInputService.InputChanged:Connect(function(input)
		local t = input.UserInputType
		if dragging and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
			cur = ratioFrom(input)
			show(cur)
		end
	end)
	local upConn = UserInputService.InputEnded:Connect(function(input)
		if dragging and isPress(input) then
			dragging = false
			if math.abs(cur - p.ratio) > 1e-9 then
				p.onPick(cur)
			end
		end
	end)
	frame.Destroying:Connect(function()
		moveConn:Disconnect()
		upConn:Disconnect()
	end)
	return frame
end

return WarehouseCommon
