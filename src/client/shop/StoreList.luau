--!strict
-- ショップに並べる品の一覧（D-458）。Roblox の API を使わない（Lune でテストする：tests/ClientShop.spec.luau）
--   - 初回限定は、まだ買っていないものだけ。同じ中身の通常の品の値段を「通常の値段」として添える
--   - 抽選の品（random）は、PolicyService で買えない人（restricted）には出さない（D-458 ⑤）
--   - ゲームパスは持っていれば owned。VIP は持っていて今日まだ受け取っていなければ vipReady
--   - robloxId が 0 の品はまだ Roblox で作っていない：並べるが買えない（ready = false）

local StoreList = {}

-- 品ごとの絵（ui のアイコン）。アイテムの ID で引く
StoreList.ICON = {
	itm_potion_appearance_keep = "@look_keep",
	itm_potion_appearance_change = "@look_change",
	itm_slot_ticket = "@ticket",
	itm_training_ticket = "@train",
	pass_speed2x = "@cart",
	pass_vip = "@special",
}

export type Entry = {
	id: string, -- prd_… / pass_…
	kind: "product" | "pass",
	robloxId: number,
	price: number,
	regularPrice: number?, -- 初回限定のときの通常の値段
	firstTime: boolean,
	random: boolean,
	itemId: string?, -- 商品の中身（1種類）
	count: number?,
	effects: { [string]: boolean }?,
	icon: string,
	owned: boolean, -- ゲームパスを持っている
	vipReady: boolean, -- VIP の今日の分を受け取れる
	ready: boolean, -- Roblox の商品がある（買える）
}

local function only(items: { [string]: number }): (string, number)
	local id, n = next(items)
	return id :: string, n :: number
end

-- view：端末の要約（shop・firstRebirth など）。today：今日（Calendar の日）。restricted：有料の抽選を買えない人
function StoreList.entries(view: any, master: any, today: number, restricted: boolean): { Entry }
	local shop = view.shop or { firstTime = {}, passes = {} }
	local out: { Entry } = {}
	-- 広告のお礼の品（ロケット1個）は、Roblox の商品ができてから並べる（通常の品より後ろ）
	local rows = table.clone(master.raw.Products.products)
	if master.raw.Products.ad.robloxId > 0 then
		table.insert(rows, master.raw.Products.ad)
	end
	for _, p in rows do
		local skip = (p.random and restricted) or (p.firstTime and shop.firstTime[p.id] == true)
		if not skip then
			local itemId, count = only(p.items)
			local regular = if p.regularId then master.products[p.regularId] else nil
			table.insert(out, {
				id = p.id,
				kind = "product",
				robloxId = p.robloxId,
				price = p.price,
				regularPrice = if regular then regular.price else nil,
				firstTime = p.firstTime == true,
				random = p.random == true,
				itemId = itemId,
				count = count,
				icon = StoreList.ICON[itemId] or "@shop",
				owned = false,
				vipReady = false,
				ready = p.robloxId > 0,
			})
		end
	end
	for _, p in master.raw.Products.passes do
		local owned = shop.passes[p.id] == true
		table.insert(out, {
			id = p.id,
			kind = "pass",
			robloxId = p.robloxId,
			price = p.price,
			firstTime = false,
			random = false,
			effects = p.effects,
			icon = StoreList.ICON[p.id] or "@shop",
			owned = owned,
			vipReady = owned and p.effects.vipDaily == true and shop.vipDay ~= today,
			ready = p.robloxId > 0,
		})
	end
	return out
end

-- その品の初回限定（まだ買える・抽選の制限に当たらないもの）。なければ nil。足りない瞬間の入口で使う（D-458）
function StoreList.starterFor(itemId: string, view: any, master: any, today: number, restricted: boolean): Entry?
	for _, e in StoreList.entries(view, master, today, restricted) do
		if e.firstTime and e.itemId == itemId then
			return e
		end
	end
	return nil
end

-- その品の通常の商品（抽選の制限に当たれば nil）
function StoreList.regularFor(itemId: string, view: any, master: any, today: number, restricted: boolean): Entry?
	for _, e in StoreList.entries(view, master, today, restricted) do
		if e.kind == "product" and not e.firstTime and e.itemId == itemId then
			return e
		end
	end
	return nil
end

-- 足りない瞬間の入口に出す品：初回限定があればそれ、なければ通常の品
function StoreList.offerFor(itemId: string, view: any, master: any, today: number, restricted: boolean): Entry?
	return StoreList.starterFor(itemId, view, master, today, restricted)
		or StoreList.regularFor(itemId, view, master, today, restricted)
end

return StoreList
