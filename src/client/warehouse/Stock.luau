--!strict
-- 倉庫の一覧（S-50、D-119・D-120・D-167・D-231 ⑮）。純粋な関数（Lune でテストする）。
--   - 一覧は倉庫の品だけ（装備中の品は出さない）。枠（武器・防具・補助）ごと。
--   - 並べ替え：rarity（レアリティ→グレード→性能）・power（戦力：D-500）・sell（売却額）・new（新しい順）。
--     desc＝高い順（新しい順）。同じなら新しい品を先に。
--   - 一括売却（Bulk Sell）：今の枠の、戦力が線以下の品（D-504：自動売却と同じ判定 AutoSell.wants を呼び出し側から渡す）。
--     保護中・装備中・商人で買った品・特産品・レリックは売らない（D-120・D-231 ⑮・D-468）。
--   - core の関数は呼び出し側から deps で受け取る（Roblox と Lune で require の道が違うため）。

export type Deps = {
	value: (item: any, master: any) -> number?, -- 画面では Power.item（D-500）
	price: (item: any, master: any) -> number, -- Inventory.equipmentSellPrice
}

local Stock = {}

Stock.SLOTS = { "weapon", "armor", "sub" }

local function serial(uid: string): number
	return tonumber(string.match(uid, "(%d+)$")) or 0
end

local function slotOf(item: any, master: any): string?
	local base = master.equipmentBases[item.baseId]
	return if base then base.slot else nil
end

-- 並べる値（大きいほど「高い」）
local function keys(item: any, sort: string, master: any, deps: Deps): { number }
	if sort == "power" then
		return { deps.value(item, master) or deps.price(item, master), item.rarity, item.grade }
	elseif sort == "sell" then
		return { deps.price(item, master), item.rarity }
	elseif sort == "new" then
		return {}
	end
	return { item.rarity, item.grade, deps.value(item, master) or deps.price(item, master) }
end

-- 倉庫の品（その枠、装備中を除く）を並べた uid の列
function Stock.list(state: any, slot: string, prefs: any, master: any, deps: Deps): { string }
	local rows = {}
	for uid, item in state.equipment do
		if item.equippedBy == nil and slotOf(item, master) == slot then
			table.insert(rows, { uid = uid, n = serial(uid), k = keys(item, prefs.whSort, master, deps) })
		end
	end
	local desc = prefs.whDesc ~= false
	table.sort(rows, function(a, b)
		for i = 1, math.max(#a.k, #b.k) do
			local x, y = a.k[i] or 0, b.k[i] or 0
			if x ~= y then
				if desc then
					return x > y
				end
				return x < y
			end
		end
		if a.n ~= b.n then
			-- 新しい順の並べ替えでは向きに従う。それ以外は同じ値なら新しい品を先に
			if prefs.whSort == "new" and not desc then
				return a.n < b.n
			end
			return a.n > b.n
		end
		return a.uid < b.uid
	end)
	local out = {}
	for _, r in rows do
		table.insert(out, r.uid)
	end
	return out
end

-- 一括売却の対象（今の枠で sells が真の品。装備中は倉庫の一覧に出ないので除く）と合計額（D-468）。
-- sells は AutoSell.wants（戦力が線以下で、保護中・商人で買った品・特産品・レリックでない）
function Stock.bulkPlan(
	state: any,
	slot: string,
	sells: (item: any) -> boolean,
	master: any,
	deps: Deps
): ({ string }, number)
	local out, total = {}, 0
	for uid, item in state.equipment do
		if item.equippedBy == nil and slotOf(item, master) == slot and sells(item) then
			table.insert(out, uid)
			total += deps.price(item, master)
		end
	end
	table.sort(out, function(a, b)
		return serial(a) < serial(b)
	end)
	return out, total
end

-- 選んだ品の売却の合計額
function Stock.total(state: any, uids: { string }, master: any, deps: Deps): number
	local sum = 0
	for _, uid in uids do
		local item = state.equipment[uid]
		if item then
			sum += deps.price(item, master)
		end
	end
	return sum
end

-- アイテムのタブ：持っているチケット・ポーション（売却用アイテムは手に入れたときに売るので出さない：D-167）。データの順
function Stock.items(state: any, master: any): { { itemId: string, count: number } }
	local out = {}
	local sold = {}
	for _, p in master.raw.Products.products do
		for id in p.items do
			sold[id] = true
		end
	end
	for _, row in master.raw.Items do
		local n = (state.items or {})[row.id] or 0
		-- 店で買える品は0個でも並べる（詳細に入手先を出す：D-513）
		if (n > 0 or sold[row.id]) and row.kind ~= "sellable" then
			table.insert(out, { itemId = row.id, count = n })
		end
	end
	return out
end

return Stock
