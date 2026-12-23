--!strict
-- 宝箱の画面（S-30・S-31、D-223）で共有するもの。
--   - 宝箱の山の見せ方（普通はダンジョン名、特別な宝箱はアイコン：D-166）
--   - レアリティの色と形（色だけで分けない。開けるまで見せない：D-087）
--   - 開封の実行（山ごとに OpenChests を送り、結果を1つの束にまとめる）
--   - 「誰が強くなるか」（chest/Upgrades に core の関数を渡す）

local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Chest = require("@game/ReplicatedStorage/Core/Chest")
local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Portrait = require("../../ui/Portrait")
local ResultSummary = require("../../chest/ResultSummary")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Upgrades = require("../../chest/Upgrades")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local ChestCommon = {}

ChestCommon.deps = {
	fits = Inventory.fitsJob,
	current = Power.adventurer,
	wearing = Power.wearing,
	busy = Party.isAdventurerBusy,
}

-- 仮のアイコン（文字）。素材ができたら画像に差し替える（D-227 ②）
ChestCommon.icon = {
	chest = "@chest",
	all = "@chest_open",
	chestOpen = "@chest_open", -- 開いた宝箱（一覧の段：D-363）
	inbox = "@inbox",
	claim = "✓",
	sword = "@slot_weapon",
	armor = "@slot_armor",
	recycle = "@gold",
	warehouse = "@warehouse",
	pin = "@pin", -- 保護＝ピン（D-217）
	equip = "@slot_weapon",
	next = "▶",
	warn = "⚠",
	gold = "@gold",
	ticket = "@ticket",
	unique = "@special",
}

-- 特別な宝箱の山のアイコン（D-166）
local SPECIAL_ICON = {
	["special:quest"] = "@quest",
	["special:login"] = "@login",
	["special:playtime"] = "@time",
	["special:friend"] = "@friend", -- フレンドの宝箱（D-430）
	["special:raid"] = "@raid",
	["special:rare"] = "@rare_dungeon",
}

-- 受け取り箱の出どころのアイコン（D-164）
ChestCommon.sourceIcon = {
	quest = "@quest",
	login = "@login",
	playtime = "@time",
	raid = "@raid",
	referral = "@friend",
	expedition = "@chest", -- 開けないまま次の冒険へ出たパーティの宝箱（D-302）
}
-- 受け取り箱の行の記号に添える語（D-251 ①）
ChestCommon.sourceWord = {
	quest = "Quest",
	login = "Login",
	playtime = "Playtime",
	raid = "Raid",
	referral = "Friend",
	expedition = "Adventure", -- D-302
}

export type PileInfo = { pileKey: string, special: boolean, icon: string, name: string }

-- 山の見せ方：普通の山はダンジョン名、特別な宝箱はアイコン（レアダンジョンは相当するダンジョン名も：D-171）
function ChestCommon.pileInfo(pileKey: string): PileInfo
	local d = master.dungeons[pileKey]
	if d then
		return { pileKey = pileKey, special = false, icon = ChestCommon.icon.chest, name = d.nameEn }
	end
	local rareOf = string.match(pileKey, "^special:rare:(.+)$")
	if rareOf then
		local rd = master.dungeons[rareOf]
		return {
			pileKey = pileKey,
			special = true,
			icon = SPECIAL_ICON["special:rare"],
			name = if rd then rd.nameEn else "",
		}
	end
	return { pileKey = pileKey, special = true, icon = SPECIAL_ICON[pileKey] or ChestCommon.icon.chest, name = "" }
end

-- レアリティの色と形（形は Guild UI の6つ。仮の記号）。7・8段目（D-407）は仮の色と、Roblox で出る記号（◈・❖）
local RARITY_COLOR =
	{ C.rarCommon, C.rarUncommon, C.rarRare, C.rarEpic, C.rarLegend, C.rarMythic, C.rarAncient, C.rarDivine }
local RARITY_SHAPE = { "◎", "●", "◆", "▲", "★", "✚", "◈", "❖" } -- コモンは封をした箱（▣）と分ける

function ChestCommon.rarityColor(rank: number): Color3
	return RARITY_COLOR[rank] or C.rarCommon
end

function ChestCommon.rarityShape(rank: number): string
	return RARITY_SHAPE[rank] or RARITY_SHAPE[1]
end

-- 形＋レアリティの名前（「◆ Epic」。形だけでは格が分からなかった：D-288。ChestResults の札と同じ並び）
function ChestCommon.rarityLabel(rank: number): string
	local rr = master.raw.Rarities[rank]
	return ChestCommon.rarityShape(rank) .. (if rr then " " .. Loc.src(rr.nameEn) else "") -- D-438
end

-- 品の名前（修飾語＋装備名。グレードは別に出す）。修飾語は一番ランクの高いエンチャント（D-410）
--   語順と語は今の言語の表から（品名の型 UI.Loc.itemNameWithEnchant：D-437）
function ChestCommon.itemName(item: any): string
	return Loc.itemName(item) -- 段とレアリティの名前（D-254）
end

-- 一番ランクの高いエンチャントの行（D-410）。なければ nil
function ChestCommon.topModifier(item: any): any?
	return if item then Inventory.topModifier(item, master) else nil
end

-- エンチャントのランク（1〜3：D-313）。複数あれば一番上（D-410）。エンチャントがなければ 0
function ChestCommon.enchantTier(item: any): number
	return if item then Inventory.enchantTier(item, master) else 0
end

local ENCHANT_BG = { "enchantLow", "enchantMid", "enchantHigh" }

-- 装備の絵の背景の色（D-316）：エンチャント装備はランクごとの紫の明るさ、なければ default
function ChestCommon.equipBg(item: any, default: Color3): Color3
	local key = ENCHANT_BG[ChestCommon.enchantTier(item)]
	return if key then (Tokens.color :: any)[key] else default
end

-- 部品の上に置く色の細い輪（D-395）。レアリティ・選んだ印など、色に意味のある縁を部品にしても消さないため。
-- 縁の金具の上に重ねる（ZIndex 3。中身の文字や絵は 3 以上に置く）
function ChestCommon.ring(parent: GuiObject, color: Color3, thickness: number?, inset: number?, radius: number?): Frame
	local i = inset or 5
	return new("Frame", {
		Name = "Ring",
		Position = UDim2.fromOffset(i, i),
		Size = UDim2.new(1, -i * 2, 1, -i * 2),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(radius or 6), Components.stroke(color, thickness or 3) },
		Parent = parent,
	})
end

export type EquipWellProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	kind: string?, -- "well"（既定：絵の下地のくぼみ）か "card"（押せる品のマス）
	button: boolean?,
	ring: number?, -- レアリティの輪の太さ（0 で出さない。既定 3）
	fillTransparency: number?,
}

-- 装備の絵の下地（D-395）：くぼんだ溝（well）か品のマス（card）の部品。
-- エンチャント装備は面をランクの紫にし（D-316）、レアリティの色は縁の細い輪で残す（色の意味を消さない）。
-- 戻り値：外側の枠（中身は ZIndex 3 以上で入れる）と、下に敷いた面（絵を入れると溝の影が絵にかかる）
function ChestCommon.equipWell(item: any?, p: EquipWellProps): (GuiObject, Frame)
	local kind = p.kind or "well"
	local props: any = {
		name = p.name,
		size = p.size,
		position = p.position,
		button = p.button,
		fillTransparency = p.fillTransparency,
	}
	if ChestCommon.enchantTier(item) > 0 then
		props.fill = ChestCommon.equipBg(item, C.ch13)
	else
		props.material = kind
		if kind == "card" then
			props.grain = 0.55
		end
	end
	local holder, fill = Components.skin(kind, props)
	if item and p.ring ~= 0 then
		ChestCommon.ring(holder, ChestCommon.rarityColor(item.rarity), p.ring)
	end
	return holder, fill
end

-- エンチャントの効果の1行（「Enchant: STR +2%」：D-315）。複数あれば「, 」でつなぐ（D-410）。エンチャントがなければ nil
function ChestCommon.enchantText(item: any): string?
	local parts = {}
	for _, id in Inventory.modifierIds(item) do
		local mod = master.modifiers[id]
		if mod then
			table.insert(parts, Loc.modifierDesc(mod)) -- 効果の行は表から（D-437）
		end
	end
	-- 特産品の固有の効果（D-411）は前に置く（エンチャントの外）
	local sig = if item and item.signatureId then master.signatures[item.signatureId] else nil
	local relic = if item and item.relicId then master.relics[item.relicId] else nil
	local head = if sig then Loc.signatureDesc(sig) elseif relic and relic.descEn then Loc.relicDesc(relic) else nil
	if #parts == 0 then
		return head
	end
	local text = Fmt.src(Words.enchant) .. ": " .. table.concat(parts, ", ")
	return if head then head .. " · " .. text else text
end

-- 品名の下に置くエンチャントの効果の行（D-315）。幅いっぱいで折り返す。エンチャントがなければ nil
-- onDark：暗い地に乗せるときは明るい紫（羊皮紙の上は濃い紫）
function ChestCommon.enchantLabel(item: any, size: number?, onDark: boolean?): TextLabel?
	local text = ChestCommon.enchantText(item)
	if text == nil then
		return nil
	end
	local label = Components.text({
		text = text,
		size = size or 21,
		color = if onDark then Tokens.color.specialPurpleLight else Tokens.color.specialPurple,
		font = Tokens.font.bodyStrong,
	})
	label.Name = "Enchant"
	-- エンチャントは最大3つ＋特産品の効果で1行に収まらないので、幅いっぱいで折り返す（D-410・D-411）
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Size = UDim2.fromScale(1, 0)
	label.TextWrapped = true
	return label
end

function ChestCommon.isBusy(view: any, advUid: string): boolean
	return Party.isAdventurerBusy(view, advUid)
end

-- 倉庫がいっぱいで、次の宝箱を開けられない（1箱で増えうる装備の最大数より空きが少ない：Game.OpenChests と同じ判定）
function ChestCommon.warehouseBlocked(view: any): boolean
	return Inventory.warehouseFree(view) < Chest.maxEquipmentPerChest(master)
end

function ChestCommon.warehouse(view: any): (number, number)
	return Inventory.warehouseUsage(view), view.expansions.warehouseSize
end

function ChestCommon.pileCount(view: any, pileKey: string): number
	for _, c in view.chests or {} do
		if c.pileKey == pileKey then
			return c.count
		end
	end
	return 0
end

-- 開封の束（S-31 の画面が受け渡す）
export type Batch = {
	piles: { string }, -- 開けた山（続けて開けるときに使う）
	all: boolean, -- All で開けたか
	normal: { any }, -- 演出なし（Chest.open の結果に effect・fxLevel・order・autoSold などが付いたもの。
	--                fxLevel が一覧の段（ChestFx.LIST）の箱は、開封の画面でそのマスが光って開く：D-363）
	special: { any }, -- 演出あり（段の低い順。最後が一番派手：D-317。fxLevel・fxMargin・fxUid を持つ）
	opened: number,
	gold: number, -- 宝箱のゴールド＋素材の売却＋自動売却
	autoSold: number, -- 自動売却した装備の数
	itemUids: { string }, -- 倉庫に入った装備
	stoppedBy: string?, -- "WAREHOUSE_FULL"
	plan: { Upgrades.Upgrade }, -- 開けた直後に計算した「誰が強くなるか」（装備する前の比べる値で見せる）
	upgradeItems: number, -- 誰かが強くなる品の数
	first: boolean?, -- 初めての開封（演出はフル：D-267 ④）
	summary: ResultSummary.Summary, -- 結果の画面の内訳（D-339）
	title: string?, -- 結果の画面の題（パーティの持ち帰りは「<名前>'s Party」：D-339 ①）
	goldBefore: number?, -- 開ける前の所持金（開封の画面の下の数字は Done まで止める：D-351）
	warehouseBefore: number?, -- 開ける前の倉庫の使用数（同上）
	haulGold: number?, -- パーティが持ち帰ったゴールド（獲得物の一覧の Gold に含める：D-351）
	haulItems: { [string]: number }?, -- パーティが持ち帰った道具（同上）
}

-- 宝箱を開けない束（パーティがゴールド・道具だけ持ち帰ったとき。開封の画面に獲得物だけ並べる：D-351）
function ChestCommon.emptyBatch(): Batch
	local v = Session.view
	return {
		piles = {},
		all = false,
		normal = {},
		special = {},
		opened = 0,
		gold = 0,
		autoSold = 0,
		itemUids = {},
		stoppedBy = nil,
		plan = {},
		upgradeItems = 0,
		summary = ResultSummary.new(),
		goldBefore = if v then v.gold else nil,
		warehouseBefore = if v then Inventory.warehouseUsage(v) else nil,
	}
end

-- 山ごとに OpenChests を送り、1つの束にまとめる。1つも開けられなければ nil
-- counts を渡すと、その山はその数まで（帰還で持ち帰った宝箱だけを開ける：D-287）
function ChestCommon.open(piles: { string }, all: boolean, counts: { [string]: number }?): Batch?
	local batch: Batch = {
		piles = piles,
		all = all,
		normal = {},
		special = {},
		opened = 0,
		gold = 0,
		autoSold = 0,
		itemUids = {},
		stoppedBy = nil,
		plan = {},
		upgradeItems = 0,
		summary = ResultSummary.new(),
	}
	local v0 = Session.view
	if v0 then
		batch.goldBefore = v0.gold
		batch.warehouseBefore = Inventory.warehouseUsage(v0)
	end
	for i, pileKey in piles do
		local send = if i == #piles then Session.sendAndWait else Session.send
		local n = master.K.chestBatchOpen
		if counts and counts[pileKey] then
			n = math.clamp(counts[pileKey], 1, n)
		end
		-- 1回の開封の最初の山で開封の束を始める（結果の画面の自動売却の線が振り分け直す品：D-350）
		local r = send({ type = "OpenChests", pileKey = pileKey, count = n, newBatch = i == 1 })
		if r and r.ok then
			for _, e in r.events or {} do
				if e.type == "ChestsOpened" then
					batch.opened += e.opened
					batch.stoppedBy = batch.stoppedBy or e.stoppedBy
					for _, list in { e.normal, e.special } do
						for _, res in list do
							res.pileKey = res.pileKey or pileKey -- どの山の行を光らせるか（一覧の段：D-363）
							batch.gold += (res.gold or 0) + (res.soldItemsGold or 0) + (res.autoSoldGold or 0)
							batch.autoSold += if res.autoSold then #res.autoSold else 0
							ResultSummary.add(batch.summary, res)
							for _, uid in res.equipmentUids do
								table.insert(batch.itemUids, uid)
							end
						end
					end
					for _, res in e.normal do
						table.insert(batch.normal, res)
					end
					for _, res in e.special do
						table.insert(batch.special, res)
					end
				end
			end
		elseif r and r.error == "WAREHOUSE_FULL" then
			batch.stoppedBy = "WAREHOUSE_FULL"
			break
		end
	end
	if batch.opened == 0 then
		return nil
	end
	-- 複数の山を開けたときも、演出つきは段の低い順・同じ段は珍しくない順（D-317。core と同じ並べ方）
	table.sort(batch.special, ChestFx.revealOrder)
	-- 山をまたいでも、レア演出は全体で最大 chestFxMaxReveal 回（D-340）
	ChestFx.capReveal(batch.special, batch.normal, master.K.chestFxMaxReveal)
	-- 最後の山の結果の後で、届いた状態から計算する（sendAndWait で状態が届いている）
	local view = Session.view
	batch.plan, batch.upgradeItems = Upgrades.plan(view, batch.itemUids, master, ChestCommon.deps)
	return batch
end

-- 開けられる山の一覧（All：山ごとに最大 chestBatchOpen 個：D-129）
function ChestCommon.allPiles(view: any): { string }
	local out = {}
	for _, c in view.chests or {} do
		if c.count > 0 then
			table.insert(out, c.pileKey)
		end
	end
	return out
end

-- 付ける人の戦力の行（D-505。明かす画面と開封の画面の詳細）：枠のアイコン、棒（今の戦力の位置に目盛り）、数字、▲差（D-130・D-218 ③）
function ChestCommon.compareRow(slot: string, value: number, current: number): Frame
	-- 行はカードの部品（D-395）。並べる枠には下地を敷けないので、外の枠（下地）と中の列（Row）に分ける
	local outer = Components.skin(
		"card",
		{ name = "Compare", size = UDim2.new(1, 0, 0, 52), material = "card", grain = 0.55 }
	) :: Frame
	local row: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = {
			Components.padding(0, 12, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = outer,
	})
	local icon = Components.text({
		text = if slot == "weapon" then ChestCommon.icon.sword else ChestCommon.icon.armor,
		size = 25,
		color = C.inkLight, -- 暗いカードの上なので明るい字（D-395）
		font = Tokens.font.number,
	})
	icon.AutomaticSize = Enum.AutomaticSize.None
	icon.Size = UDim2.fromOffset(32, 32)
	icon.LayoutOrder = 1
	icon.Parent = row
	local track: Frame = new("Frame", {
		Name = "Bar",
		LayoutOrder = 2,
		Size = UDim2.new(1, -(32 + 112 + 24), 0, Tokens.size.barHLg),
		BackgroundColor3 = C.barTrack,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar) },
		Parent = row,
	})
	Components.backdrop(track, "well", { material = "well" }) -- 棒の溝はくぼみの部品（D-395。中身の色の棒は触らない）
	-- 棒の右端は大きい方の値（新しい品が右端に届く。差は目盛りとの間に見える）
	local top = math.max(value, current, 1)
	new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(value / top, -4, 1, -4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar), Components.gradient(C.barFill, C.barFillLow) },
		Parent = track,
	})
	if current > 0 then
		new("Frame", {
			Name = "PrevTick",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(current / top, 0),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = C.inkLight,
			ZIndex = 3,
			Parent = track,
		})
	end
	local num = Components.text({
		text = "",
		size = 23,
		color = C.inkWhite,
		font = Tokens.font.number,
		stroke = true,
	})
	Components.setParts(num, { Words.power, HubState.formatNumber(value) })
	num.AutomaticSize = Enum.AutomaticSize.None
	num.Size = UDim2.fromScale(1, 1)
	num.ZIndex = 4
	num.Parent = track
	local d = value - current
	local delta = Components.text({
		text = if d > 0 then Components.plain(Components.icon.up) .. HubState.formatNumber(d) else "",
		size = 25,
		color = C.upDark, -- 暗いカードの上の緑（D-395）
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	delta.AutomaticSize = Enum.AutomaticSize.None
	delta.Size = UDim2.fromOffset(112, 32)
	delta.LayoutOrder = 3
	delta.Parent = row
	return outer
end

-- バストアップの仮の枠。skinned なら絵の下地のくぼみの部品（D-395。3D の板の中で使う FxDirector は今までの枠のまま）
function ChestCommon.bust(size: Vector2, appearanceId: string?, skinned: boolean?): Frame
	if skinned then
		local holder, fill = Components.skin("well", {
			name = "Bust",
			size = UDim2.fromOffset(size.X, size.Y),
			material = "well",
		})
		local label = Components.text({ text = "Bust-up", size = 21, color = C.ch45 })
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromScale(1, 1)
		label.ZIndex = 3
		label.Parent = holder
		-- 肖像は溝の面の中（溝の内側の影が肖像にかかる。AdvList と同じ）
		if Portrait.fill(fill, appearanceId) then
			label.Visible = false
		end
		return holder :: Frame
	end
	local f: Frame = new("Frame", {
		Name = "Bust",
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = C.ch10,
		[CHILDREN] = { Components.corner(8), Components.stroke(C.ch16, 6) },
	})
	local t = Components.text({ text = "Bust-up", size = 21, color = C.ch45 })
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.Parent = f
	if Portrait.fill(f, appearanceId) then
		t.Visible = false
	end
	return f
end

return ChestCommon
