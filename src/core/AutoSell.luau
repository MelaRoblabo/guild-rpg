--!strict
-- 自動売却（06章 §6、D-167・D-350・D-351）。宝箱を開けたときに売る品を決め、今回開けた品を開封の束に記録する。
-- 開封の画面で自動売却した品を押して Keep すると、その品だけ倉庫へ戻す。状態を持たない関数の集まり。
--
-- 設定 settings.autoSell = { enabled, maxRarity, keepModified, sellWeaker }
--   enabled・maxRarity：売るレアリティの線（maxRarity 以下を売る。enabled = false なら線は一番左＝売らない）
--   keepModified      ：エンチャント装備は中ランク以上なら残す（D-313 ③：autoSellKeepEnchantMinTier）。弱い品でも残す
--   sellWeaker        ：線より上でも、付けられる冒険者全員の今の装備より弱い品は売る（D-175 の「弱い」。D-350）
--
-- 開封の束 state.chestBatch = { entries = { Entry } }（結果の画面を閉じるか、次の束を開け始めるまで）
--   Entry = { uid, item（品の写し。売った品を戻すのに使う）, price, sold }

local Inventory = require("./Inventory")

local AutoSell = {}

export type Settings = { enabled: boolean, maxRarity: number, keepModified: boolean, sellWeaker: boolean }

-- その品を売るか。保護中・装備中・商人で買った品は売らない
function AutoSell.wants(state: any, item: any, auto: Settings, master: any): boolean
	if item.locked or item.equippedBy ~= nil or item.fromMerchant then
		return false
	end
	-- 特産品（D-411）は自動では売らない（珍しく、レアリティが低くても固有の効果がある）
	if item.signatureId then
		return false
	end
	-- レリック（D-444）も売らない（1つしか手に入らない）
	if item.relicId then
		return false
	end
	-- エンチャントが複数あれば一番上のランクで見る（D-410）
	if auto.keepModified and Inventory.enchantTier(item, master) >= master.K.autoSellKeepEnchantMinTier then
		return false
	end
	if auto.enabled and item.rarity <= auto.maxRarity then
		return true
	end
	if auto.sellWeaker and Inventory.isWeakForBulkSell(state, item, master) then
		return true
	end
	return false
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
	state.chestBatch = state.chestBatch or { entries = {} }
	local kept, sold, gold = {}, {}, 0
	for _, uid in uids do
		local item = state.equipment[uid]
		if item then
			local entry =
				{ uid = uid, item = snapshot(item), price = Inventory.equipmentSellPrice(item, master), sold = false }
			if AutoSell.wants(state, item, auto, master) then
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
