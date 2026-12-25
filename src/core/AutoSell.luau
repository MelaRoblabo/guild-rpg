--!strict
-- 自動売却（06章 §17、D-167・D-351・D-468）。宝箱を開けたときに売る品を決め、今回開けた品を開封の束に記録する。
-- 開封の画面で自動売却した品を押して Keep すると、その品だけ倉庫へ戻す。状態を持たない関数の集まり。
-- 倉庫の Bulk Sell（D-468）も同じ線で決める（割合は別に保存：ListPrefs.bulkSellRatio）。
--
-- 線（D-504）  ：線 = 割合 × 枠ごとの平均。戦力（D-500）が線以下の品を売る。割合 0 は売らない
--   平均       ：全パーティに入っている冒険者（待機中の人は除く）が今付けている、その枠の装備の戦力の幾何平均
--   割合       ：設定 settings.autoSell = { ratio }。0〜autoSellMaxRatio、初期値 autoSellDefaultRatio（Constants）
-- 売らない品   ：保護中・装備中・商人で買った品・特産品（D-411）・レリック（D-444）
--
-- 開封の束 state.chestBatch = { entries = { Entry } }（結果の画面を閉じるか、次の束を開け始めるまで）
--   Entry = { uid, item（品の写し。売った品を戻すのに使う）, price, sold }

local ChestFx = require("./ChestFx")
local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Power = require("./Power")

local AutoSell = {}

export type Settings = { ratio: number }

local EPS = 1e-9

-- 鍛冶で下がった品は今のグレードのまま
local function unforged(item: any): any
	local up = math.max(0, item.forged or 0)
	if up == 0 then
		return item
	end
	local copy = table.clone(item)
	copy.grade = math.max(0, item.grade - up)
	return copy
end

-- 売る線の分かれ方（D-504）：武器・防具・補助は戦力（D-500）で比べる。
-- 戦力に入らない補助（風の指輪・修練の護符）は utility とし、レアリティとグレードの倍率で比べる
AutoSell.LANES = { "weapon", "armor", "sub", "utility" }

export type Lines = { [string]: number }

local function quality(item: any, master: any): number
	return Formulas.equipMult(item.rarity, item.grade or 0, 1, master.K)
end

-- 品の比べる値と、どの線で比べるか
function AutoSell.rating(state: any, item: any, master: any): (number, string)
	local power = Power.item(state, item, master)
	if power > 0 then
		return power, master.equipmentBases[item.baseId].slot
	end
	return quality(item, master), "utility"
end

-- 枠ごとの平均：パーティに入っている人が今付けている装備の戦力の幾何平均（鍛冶で上げたグレードは除く：D-487）。
-- 付けている品がない枠は、最低の品（コモン+0・アイテムレベル1）の値。utility は付けている補助の倍率の平均
function AutoSell.averages(state: any, master: any): Lines
	local sum: Lines, n: Lines = {}, {}
	local function add(lane: string, v: number)
		sum[lane] = (sum[lane] or 0) + math.log(v)
		n[lane] = (n[lane] or 0) + 1
	end
	for _, adv in ChestFx.members(state) do
		for _, slot in Inventory.SLOTS do
			local uid = adv.equipment and adv.equipment[slot]
			local item = if uid then state.equipment[uid] else nil
			if item then
				local bare = unforged(item)
				local v, lane = AutoSell.rating(state, bare, master)
				if lane ~= "utility" then
					add(lane, v)
				end
				if slot == "sub" then
					add("utility", quality(bare, master))
				end
			end
		end
	end
	local out: Lines = {}
	for _, lane in AutoSell.LANES do
		if n[lane] then
			out[lane] = math.exp(sum[lane] / n[lane])
		elseif lane == "utility" then
			out[lane] = 1
		else
			local low = math.huge
			for _, base in master.equipmentBases do
				if base.slot == lane then
					local v, l =
						AutoSell.rating(state, { baseId = base.id, rarity = 1, grade = 0, itemLevel = 1 }, master)
					if l == lane then
						low = math.min(low, v)
					end
				end
			end
			out[lane] = if low < math.huge then low else 0
		end
	end
	return out
end

-- 線 = 割合 × 枠ごとの平均（割合 0 以下は、全部 0 ＝ 売らない）
function AutoSell.lines(state: any, ratio: number, master: any): Lines
	local out = AutoSell.averages(state, master)
	for lane, v in out do
		out[lane] = if ratio > 0 then v * ratio else 0
	end
	return out
end

-- 線にかかわらず売らない品：保護中・装備中・商人で買った品・特産品（D-411：珍しく固有の効果がある）・レリック（D-444：1つしかない）
function AutoSell.protected(item: any): boolean
	return item.locked == true
		or item.equippedBy ~= nil
		or item.fromMerchant == true
		or item.signatureId ~= nil
		or item.relicId ~= nil
end

-- その品を売るか（線は AutoSell.lines）
function AutoSell.wants(state: any, item: any, lines: Lines, master: any): boolean
	if AutoSell.protected(item) then
		return false
	end
	local v, lane = AutoSell.rating(state, item, master)
	local line = lines[lane] or 0
	return line > 0 and v <= line + EPS
end

-- スライドバー（D-504）：左端 = 0（売らない）、その右が autoSellMinRatio、右端 = autoSellMaxRatio。割合は等間隔
function AutoSell.sliderRange(master: any): (number, number)
	return master.K.autoSellMinRatio, master.K.autoSellMaxRatio
end

-- バーの位置（0〜1）→ 割合。offZone より左は 0（売らない）
function AutoSell.ratioAt(pos: number, lo: number, hi: number, offZone: number): number
	if pos < offZone then
		return 0
	end
	local t = math.clamp((pos - offZone) / math.max(EPS, 1 - offZone), 0, 1)
	return lo + (hi - lo) * t
end

-- 割合 → バーの位置（0〜1）。0 は左端。lo より下は offZone、hi より上は右端
function AutoSell.posOf(ratio: number, lo: number, hi: number, offZone: number): number
	if ratio <= 0 then
		return 0
	end
	local t = math.clamp((ratio - lo) / math.max(EPS, hi - lo), 0, 1)
	return offZone + (1 - offZone) * t
end

local function snapshot(item: any): any
	return table.clone(item)
end

-- 開封の束を始める（OpenChests の newBatch）
function AutoSell.beginBatch(state: any)
	state.chestBatch = { entries = {} }
end

-- 開けた品を束に入れ、設定どおりに売る。残した品の uid と、売った品の一覧・合計額を返す
function AutoSell.apply(state: any, uids: { string }, master: any): ({ string }, { any }, number)
	local auto: Settings = state.settings.autoSell
	local lines = AutoSell.lines(state, (auto and auto.ratio) or 0, master) -- 開けた品の山ごとに1回
	state.chestBatch = state.chestBatch or { entries = {} }
	local kept, sold, gold = {}, {}, 0
	for _, uid in uids do
		local item = state.equipment[uid]
		if item then
			local entry =
				{ uid = uid, item = snapshot(item), price = Inventory.equipmentSellPrice(item, master), sold = false }
			if AutoSell.wants(state, item, lines, master) then
				state.gold += entry.price
				gold += entry.price
				state.stats.goldFromSales = (state.stats.goldFromSales or 0) + entry.price
				state.equipment[uid] = nil
				entry.sold = true
				table.insert(sold, { uid = uid, baseId = item.baseId, rarity = item.rarity, grade = item.grade }) -- uid：開封の画面の Keep（D-351）
			else
				table.insert(kept, uid)
			end
			table.insert(state.chestBatch.entries, entry)
		end
	end
	return kept, sold, gold
end

-- 束に入れたあとで品の中身が変わったとき（別の世界の演出のグレードの上乗せ）、束の写しと売値を今の品に合わせる
function AutoSell.refreshEntry(state: any, uid: string, master: any)
	local item = state.equipment[uid]
	local b = state.chestBatch
	if item == nil or b == nil then
		return
	end
	for _, e in b.entries do
		if e.uid == uid and not e.sold then
			e.item = snapshot(item)
			e.price = Inventory.equipmentSellPrice(item, master)
		end
	end
end

export type Totals = {
	items: number, -- 束の品の数
	kept: number, -- 倉庫に残っている品（装備した品を含まない）
	equipped: number, -- 束の品のうち、今だれかが付けている品
	sold: number,
	soldGold: number,
	blocked: number, -- 戻したいのに倉庫の空き（または所持金）が足りず、売ったままの品
}

-- 今の束の数（結果の画面の箱）
function AutoSell.totals(state: any): Totals
	local t: Totals = { items = 0, kept = 0, equipped = 0, sold = 0, soldGold = 0, blocked = 0 }
	local b = state.chestBatch
	if b == nil then
		return t
	end
	for _, e in b.entries do
		t.items += 1
		if e.sold then
			t.sold += 1
			t.soldGold += e.price
		else
			local item = state.equipment[e.uid]
			if item and item.equippedBy ~= nil then
				t.equipped += 1
			elseif item then
				t.kept += 1
			end
		end
	end
	return t
end

-- 自動売却した品を1つだけ倉庫へ戻す（開封の画面の Keep：D-351）。売値ぶんのゴールドを引く。
-- 戻せないときはエラーコード（束にない・売っていない・倉庫の空きがない・ゴールドが足りない）
function AutoSell.keep(state: any, uid: string): string?
	local b = state.chestBatch
	if b == nil then
		return "NO_BATCH"
	end
	for _, e in b.entries do
		if e.uid == uid then
			if not e.sold then
				return "NOT_SOLD"
			end
			if Inventory.warehouseFree(state) < 1 then
				return "WAREHOUSE_FULL"
			end
			if state.gold < e.price then
				return "NOT_ENOUGH_GOLD"
			end
			local back = snapshot(e.item)
			back.equippedBy = nil
			state.gold -= e.price
			if state.stats then
				state.stats.goldFromSales = (state.stats.goldFromSales or 0) - e.price
			end
			state.equipment[uid] = back
			e.sold = false
			return nil
		end
	end
	return "NOT_IN_BATCH"
end
return AutoSell
