--!strict
-- Robux の購入の記録と付与（D-458。ゲーム仕様書10章）。状態を持たない関数の集まり。
--   state.shop = {
--     receipts = { [購入の番号] = true },  -- 受け取り済みの購入（同じ購入を二度渡さない）
--     receiptOrder = { 購入の番号 },       -- 古い順。receiptMemory を超えたら古いものから忘れる
--     firstTime = { [商品ID] = true },     -- 買った初回限定（二度と勧めない）
--     passes = { [パスID] = true },        -- 持っているゲームパス（サーバーが Roblox に確かめて書く）
--     vipDay = number?,                     -- VIP の毎日の受け取りをした日（Calendar の日）
--     offerDay = number?,                   -- 勧めの窓を最後に出した日（1日1回まで：D-458）
--     adDay = number?,                      -- 広告のお礼を最後に受け取った日（1日1回まで：D-512）
--   }
--   購入もゲームの中の入手も「所持数を足す」で同じに扱う（10章 §2）。

local Calendar = require("./Calendar")
local Inventory = require("./Inventory")

local Shop = {}

function Shop.newState(): any
	return { receipts = {}, receiptOrder = {}, firstTime = {}, passes = {}, vipDay = nil, adDay = nil }
end

-- 古いセーブ（shop がない）でも読めるようにする
function Shop.of(state: any): any
	state.shop = state.shop or Shop.newState()
	return state.shop
end

-- 持っているパスのどれかに効果があるか
function Shop.hasEffect(state: any, effect: string, master: any): boolean
	local s = state.shop
	if s == nil then
		return false
	end
	for passId, owned in s.passes do
		local pass = master.passes[passId]
		if owned and pass and pass.effects[effect] then
			return true
		end
	end
	return false
end

-- ダンジョンへの行き帰りの移動の倍率（速度2倍：D-458 ⑥）。持っていなければ nil
function Shop.travelMult(state: any, master: any): number?
	if Shop.hasEffect(state, "speed2x", master) then
		return master.shop.travelMult
	end
	return nil
end

-- 初回限定をもう買ったか
function Shop.boughtFirstTime(state: any, productId: string): boolean
	local s = state.shop
	return s ~= nil and s.firstTime[productId] == true
end

local function addItems(state: any, items: { [string]: number }, master: any)
	local ids = {}
	for id in items do
		table.insert(ids, id)
	end
	table.sort(ids) -- 順は結果に関係しないが、決まった順で足す
	for _, id in ids do
		Inventory.gainItem(state, id, items[id], master)
	end
end

-- 購入を渡す（サーバー専用：Roblox の ProcessReceipt から）。同じ購入の番号は二度渡さない
-- 戻り値：(出来事, エラー)。すでに渡した購入は ALREADY_GRANTED（呼ぶ側は「渡し済み」として完了を返す）
-- ad：広告を見たお礼として届いた（Robux は払っていない）。見終わった人には必ず渡し、今日の分を使ったことにする
function Shop.grant(
	state: any,
	productId: string,
	purchaseId: string,
	now: number,
	master: any,
	ad: boolean?
): (any?, string?)
	local product = master.products[productId]
	if product == nil then
		return nil, "PRODUCT_NOT_FOUND"
	end
	if type(purchaseId) ~= "string" or purchaseId == "" then
		return nil, "INVALID_PURCHASE"
	end
	local s = Shop.of(state)
	if s.receipts[purchaseId] then
		return nil, "ALREADY_GRANTED"
	end
	-- 初回限定を二度買った（画面は二度勧めないが、同時に押したなど）：払ったので、そのまま渡す
	addItems(state, product.items, master)
	if product.firstTime then
		s.firstTime[productId] = true
	end
	s.receipts[purchaseId] = true
	table.insert(s.receiptOrder, purchaseId)
	while #s.receiptOrder > master.shop.receiptMemory do
		local old = table.remove(s.receiptOrder, 1)
		s.receipts[old] = nil
	end
	if ad then
		s.adDay = Calendar.dayIndex(now)
		return { type = "AdRewarded", at = now, productId = productId, items = table.clone(product.items) }, nil
	end
	state.stats.robuxSpent = (state.stats.robuxSpent or 0) + product.price
	state.stats.purchases = (state.stats.purchases or 0) + 1
	return { type = "PurchaseGranted", at = now, productId = productId, items = table.clone(product.items) }, nil
end

-- 広告を今見られるか（D-512。持っている数が0のときだけ・1日1回）。端末のボタンと、サーバーが広告を出す前の両方で使う
function Shop.adReady(state: any, now: number, master: any): boolean
	local ad = master.shop.ad
	if ad.robloxId <= 0 then
		return false
	end
	for itemId in ad.items do
		if ((state.items or {})[itemId] or 0) > 0 then
			return false
		end
	end
	local s = state.shop
	return s == nil or s.adDay ~= Calendar.dayIndex(now)
end

-- ゲームパスを持っているか書く（サーバー専用：入ったとき・買った直後に Roblox に確かめて）
function Shop.setPass(state: any, passId: string, owned: boolean, now: number, master: any): (any?, string?)
	if master.passes[passId] == nil then
		return nil, "PASS_NOT_FOUND"
	end
	local s = Shop.of(state)
	local was = s.passes[passId] == true
	s.passes[passId] = if owned then true else nil
	if owned and not was then
		return { type = "PassOwned", at = now, passId = passId }, nil
	end
	return nil, nil
end

-- 勧めの窓を今出してよいか（D-458：1日1回まで。最初の接続では出さない）。
-- 最初の接続かは、ログインの記録（loginTimes。サーバーが読み込みのたびに足す）が1回以下かで見る
function Shop.offerAllowed(state: any, now: number): boolean
	if #(state.loginTimes or {}) <= 1 then
		return false
	end
	local s = state.shop
	return s == nil or s.offerDay ~= Calendar.dayIndex(now)
end

-- 勧めの窓を出した記録（端末が出したあとに送る）
function Shop.markOffer(state: any, now: number): (any?, string?)
	if not Shop.offerAllowed(state, now) then
		return nil, "NOT_DUE"
	end
	Shop.of(state).offerDay = Calendar.dayIndex(now)
	return { type = "OfferShown", at = now }, nil
end

-- VIP の毎日の受け取りができるか
function Shop.vipReady(state: any, now: number, master: any): boolean
	if not Shop.hasEffect(state, "vipDaily", master) then
		return false
	end
	local s = state.shop
	return s.vipDay ~= Calendar.dayIndex(now)
end

-- VIP の毎日の受け取り（その日にゲームに来て押す：D-458 ①）
function Shop.claimVip(state: any, now: number, master: any): (any?, string?)
	if not Shop.hasEffect(state, "vipDaily", master) then
		return nil, "NOT_VIP"
	end
	local s = Shop.of(state)
	local day = Calendar.dayIndex(now)
	if s.vipDay == day then
		return nil, "ALREADY_CLAIMED"
	end
	s.vipDay = day
	addItems(state, master.shop.vipDaily, master)
	return { type = "VipClaimed", at = now, items = table.clone(master.shop.vipDaily) }, nil
end

return Shop
