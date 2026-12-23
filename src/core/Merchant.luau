--!strict
-- 旅の商人（D-152, D-167, D-179, D-187, D-189、docs/system/06_formulas.md §12）
--   品ぞろえはプレイヤーごと：Rng.new(Rng.derive(state.seed, eventSlot)) から作る（rngCounter は進めない。保存しない）
--   品は装備（下記）と、数量限定の品（D-325・D-328：チケット。Constants.merchantSupplies。在庫（stock）が残っているかぎり何度でも買える。
--   手鏡・ロケットは売らない：D-329）。
--   装備のアイテムレベル・レアリティは踏破済みの範囲まで：
--     品ごとに、候補のダンジョン（踏破済みのうち深い方から merchantDungeonCount 個＝一番深いダンジョンとその1つ浅いダンジョン：D-202。
--     まだどこも踏破していなければ古い墓地：D-187）から等確率で1つ選び、
--     そのダンジョンの宝箱のレアリティの表からコモンを除き上位を重くした表（Merchant.rarityTable。コモンしかない表ならコモン：D-189, D-204）で
--     レアリティを引き、宝箱の中身と同じ抽選で装備を作る（Chest.rollEquipment）
--   候補のダンジョンは、商人へ派遣したときに探索の記録（dungeonIds）に写す（とどまっている間に
--   新しく踏破しても、品ぞろえと「買った」の並びがずれないように）。「買った」も探索の記録（bought）に持つ（D-274）
-- 商人への派遣（D-274）：買えるのは、その時間帯の商人のところにパーティが着いていて、まだ帰っていない間だけ。
--   派遣は1つの商人に1パーティだけ（DispatchEvent）。片道秒 = ceil(場所の distance × travelSecondsPerDistance)（俊敏は効かない）。
--   着いたパーティは Leave（LeaveMerchant）を押すまでとどまる。ログアウトしたら、ログアウトの時刻（まだ着いていなければ着いた時刻）に帰り始める。
--   保存できる値にするため、とどまれる長さに上限（merchantStayMaxSeconds）を置き、上限で帰り始める。
--   探索の記録（expedition）：merchant = true, eventSlot, placeId, arriveAt, leaveAt（帰り始めた時刻。まだなら nil）, dungeonIds, bought
--   state.merchant = { eventSlot }：最後に派遣した時間帯（同じ商人へ2回目を送らない。帰ってきたあとも）
-- 状態を持たない（関数の集合）。

local Chest = require("./Chest")
local ChestFx = require("./ChestFx")
local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local MapEvent = require("./MapEvent")
local Power = require("./Power")
local Rng = require("./Rng")

local Merchant = {}

-- 場所の行（master.mapEventPlaces）
local function placeOf(placeId: string, master: any): any
	for _, p in master.mapEventPlaces do
		if p.id == placeId then
			return p
		end
	end
	error("unknown map event place: " .. tostring(placeId))
end

-- ギルドの街から商人の場所までの片道秒（D-274）
function Merchant.travelSeconds(placeId: string, master: any): number
	return math.ceil(placeOf(placeId, master).distance * master.K.travelSecondsPerDistance)
end

-- その時間帯の商人へ向かった（向かっている・とどまっている）探索。なければ nil
function Merchant.expeditionFor(state: any, slot: number): any?
	for _, e in state.expeditions do
		if e.merchant and e.eventSlot == slot then
			return e
		end
	end
	return nil
end

-- とどまるのをやめる時刻（Leave を押した時刻。まだなら上限の時刻）
function Merchant.stayEnd(e: any, K: any): number
	return e.leaveAt or (e.arriveAt + K.merchantStayMaxSeconds)
end

-- パーティが商人のところにいるか（着いていて、まだ帰り始めていない）
function Merchant.isHere(e: any, now: number, K: any): boolean
	return e.arriveAt <= now and now < Merchant.stayEnd(e, K)
end

-- 探索の記録を作る（DispatchEvent）。uid は呼び出し側で付ける
function Merchant.planExpedition(
	state: any,
	slot: number,
	partyIndex: number,
	memberUids: { string },
	dungeonId: string,
	now: number,
	master: any
): any
	local K = master.K
	local ev = MapEvent.eventAt(slot, master, state)
	local travel = Merchant.travelSeconds(ev.placeId, master)
	local stay = K.merchantStayMaxSeconds
	return {
		uid = "",
		partyIndex = partyIndex,
		dungeonId = dungeonId, -- 表示用（レイドと同じく踏破済みの一番深いダンジョン）。行き先は placeId
		seed = 0,
		departAt = now,
		arriveAt = now + travel,
		returnAt = now + travel * 2 + stay,
		memberUids = memberUids,
		log = {
			engineVersion = 0,
			seed = 0,
			dungeonId = dungeonId,
			departAt = now,
			result = "merchant",
			reachedFloor = 0,
			travelSeconds = travel,
			replaySeconds = stay, -- とどまっている長さ（Leave で縮める）
			totalSeconds = travel * 2 + stay,
			floors = {},
			rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 },
		},
		eventSlot = slot,
		merchant = true,
		placeId = ev.placeId,
		dungeonIds = table.clone(Merchant.currentDungeonIds(state, master)),
		powerAverages = Merchant.powerAverages(state, master), -- 少し良い品の基準（merchantUpgrade）。派遣したときの値に固定する
		bought = {},
	}
end

-- 帰り始める（Leave・ログアウト）。at が着く前なら着いた時刻、上限より後なら上限の時刻にそろえる
function Merchant.leave(e: any, at: number, K: any)
	local t = math.clamp(at, e.arriveAt, e.arriveAt + K.merchantStayMaxSeconds)
	local log = e.log
	e.leaveAt = t
	log.replaySeconds = t - e.arriveAt
	log.totalSeconds = log.travelSeconds * 2 + log.replaySeconds
	e.returnAt = t + log.travelSeconds
end

-- マップに出ている商人（画面用：D-274）。今の時間帯の商人（まだ誰も向かっていなくて締め切り前）と、
-- パーティが向かっている・とどまっている商人。{ { eventSlot, placeId, phase, closesIn?, arriveIn?, partyIndex? } }
--   phase："open"（向かうパーティを待っている）・"coming"（向かっている）・"here"（着いている）
function Merchant.presence(state: any, now: number, master: any): { any }
	local K = master.K
	local out = {}
	local cur = MapEvent.eventAt(MapEvent.currentSlot(now, master, state), master, state)
	local listed: { [number]: boolean } = {}
	for _, e in state.expeditions do
		if e.merchant and now < Merchant.stayEnd(e, K) then
			listed[e.eventSlot] = true
			table.insert(out, {
				eventSlot = e.eventSlot,
				placeId = e.placeId,
				phase = if now < e.arriveAt then "coming" else "here",
				arriveIn = math.max(0, e.arriveAt - now),
				partyIndex = e.partyIndex,
			})
		elseif e.merchant then
			listed[e.eventSlot] = true -- 帰り道：商人はもういない
		end
	end
	if
		cur.kind == "merchant"
		and now < cur.closeAt
		and not listed[cur.eventSlot]
		and not Merchant.sent(state, cur.eventSlot)
	then
		table.insert(out, {
			eventSlot = cur.eventSlot,
			placeId = cur.placeId,
			phase = "open",
			closesIn = cur.closeAt - now,
		})
	end
	table.sort(out, function(a, b)
		return a.eventSlot < b.eventSlot
	end)
	return out
end

-- 今の候補のダンジョン（D-202）：踏破済みのうち深い方から merchantDungeonCount 個（tier の大きい順。同じ tier は並びの先）。
-- 返す順は並び順。踏破がその数より少なければ踏破済みの全部、なければ並びの先頭（古い墓地：D-187）だけ
function Merchant.currentDungeonIds(state: any, master: any): { string }
	local cleared = {}
	for i, d in master.dungeonList do
		if state.clearedDungeons[d.id] then
			table.insert(cleared, { d = d, i = i })
		end
	end
	if #cleared == 0 then
		return { master.dungeonList[1].id }
	end
	table.sort(cleared, function(a, b)
		if a.d.tier ~= b.d.tier then
			return a.d.tier > b.d.tier
		end
		return a.i < b.i
	end)
	local picked = {}
	for k = 1, math.min(master.K.merchantDungeonCount, #cleared) do
		table.insert(picked, cleared[k])
	end
	table.sort(picked, function(a, b)
		return a.i < b.i
	end)
	local ids = {}
	for _, e in picked do
		table.insert(ids, e.d.id)
	end
	return ids
end

-- その時間帯の候補のダンジョン（派遣したときに写したものがあればそれ）
function Merchant.dungeonIdsFor(state: any, slot: number, master: any): { string }
	local e = Merchant.expeditionFor(state, slot)
	if e and e.dungeonIds then
		return e.dungeonIds
	end
	return Merchant.currentDungeonIds(state, master)
end

-- 少し良い品の基準（merchantUpgrade）：枠ごとに、パーティの人が今付けている装備の素の戦力（Power.base）の幾何平均。
-- 鍛冶で上げた分も含める（D-487）。付けている品がない枠は、最低の品（コモン+0・アイテムレベル1）の値
function Merchant.powerAverages(state: any, master: any): { [string]: number }
	local sum: { [string]: number }, n: { [string]: number } = {}, {}
	for _, adv in ChestFx.members(state) do
		for slot, uid in adv.equipment do
			local item = state.equipment[uid]
			local v = if item then Power.base(item, master) else 0
			if v > 0 then
				sum[slot] = (sum[slot] or 0) + math.log(v)
				n[slot] = (n[slot] or 0) + 1
			end
		end
	end
	local out = {}
	for _, base in master.raw.EquipmentBases do
		if n[base.slot] then
			out[base.slot] = math.exp(sum[base.slot] / n[base.slot])
		else
			local v = Power.base({ baseId = base.id, rarity = 1, grade = 0, itemLevel = 1 }, master)
			if v > 0 then
				out[base.slot] = math.min(out[base.slot] or math.huge, v)
			end
		end
	end
	return out
end

-- その時間帯の少し良い品の基準：派遣したときに写した値。まだ派遣していなければ今の値。
-- 写していない記録（前の版で派遣した分）は nil（品ぞろえを変えない：買った品の並びをずらさない）
function Merchant.powerAveragesFor(state: any, slot: number, master: any): { [string]: number }?
	local e = Merchant.expeditionFor(state, slot)
	if e then
		return e.powerAverages
	end
	return Merchant.powerAverages(state, master)
end

-- その時間帯の商人へもう派遣したか（帰ってきたあとも true）
function Merchant.sent(state: any, slot: number): boolean
	return (state.merchant ~= nil and state.merchant.eventSlot == slot) or Merchant.expeditionFor(state, slot) ~= nil
end

-- 価格（06章 §12）：floor(売却価格 × merchantPriceMult × (1 + merchantGradeCoef × grade)
--   × (1 + エンチャントごとの merchantModifierCoef[ランク] の和：D-410) × (1 − 値切り上手))
-- discount：値切り上手（D-314）の値。省略時 0
function Merchant.price(item: any, master: any, discount: number?): number
	local K = master.K
	local enchant = 1 -- ランクごと（D-313 ③）。複数つけば足す（D-410）
	for _, id in Inventory.modifierIds(item) do
		local mod = master.modifiers[id]
		if mod then
			enchant += K.merchantModifierCoef[mod.tier] or 0
		end
	end
	return math.floor(
		Inventory.equipmentSellPrice(item, master)
			* K.merchantPriceMult
			* (1 + K.merchantGradeCoef * item.grade)
			* enchant
			* (1 - (discount or 0))
	)
end

-- 値切り上手（D-314）：その時間帯の商人へ行ったパーティのメンバーが持つ merchantDiscount の一番大きい値（重ならない）
function Merchant.discount(state: any, slot: number, master: any): number
	local e = Merchant.expeditionFor(state, slot)
	local best = 0
	for _, uid in (e and e.memberUids) or {} do
		local adv = state.adventurers[uid]
		for _, g in (adv and adv.giftIds) or {} do
			local gift = master.gifts[g]
			local eff = gift and gift.effect
			if eff and eff.kind == "merchantDiscount" then
				best = math.max(best, eff.value)
			end
		end
	end
	return best
end

local function uniform(_e: any): number
	return 1
end

local function weightOf(e: any): number
	return e.weight
end

-- 品のレアリティの表（D-189, D-204）：そのダンジョンの宝箱の表（chestRarityTable）からコモン（rank 1）を除き、
-- 重みに merchantRarityBias ^ (rank − 2) を掛けたもの（上位ほど出やすい）。
-- コモンしかない表のときは宝箱の表のまま（コモン）。宝箱の表にない rank は出ない（宝箱で出る範囲は超えない）
function Merchant.rarityTable(dungeon: any, K: any): { any }
	local out = {}
	for _, e in dungeon.chestRarityTable do
		if e.rank > 1 then
			table.insert(out, { rank = e.rank, weight = e.weight * K.merchantRarityBias ^ (e.rank - 2) })
		end
	end
	return if #out > 0 then out else dungeon.chestRarityTable
end

-- 数量限定の品（D-325）：merchantSupplies の行ごとに chance で並べる。装備とは別の乱数（装備の品ぞろえを変えない）。
-- 価格 = floor(基準のダンジョンの rewardGoldBase × goldMult × (1 − 値切り上手))
local function supplies(state: any, slot: number, master: any, discount: number): { any }
	local rng = Rng.new(Rng.derive(Rng.derive(state.seed, slot), 1))
	local base = Chest.baseDungeon(state, master)
	local out = {}
	for _, row in master.K.merchantSupplies do
		-- 強化石（needsSmith）は鍛冶屋を解放した後だけ（D-486）
		if (not row.needsSmith or state.smith ~= nil) and rng:chance(row.chance) then
			table.insert(out, {
				supply = { itemId = row.itemId, count = row.count, stock = row.stock },
				price = math.floor(Formulas.rewardGold(base, row.goldMult, master.K) * (1 - discount)),
			})
		end
	end
	return out
end

-- 装備の品ぞろえ：{ { item = 装備の中身（baseId・rarity・grade・itemLevel・modifierIds・look：D-426）, price, dungeonId } }
-- 乱数の消費順：品の数 → 品ごとに（ダンジョン → レアリティ → 装備の抽選）。少し良い品（merchantUpgrade）は別の乱数
function Merchant.goods(state: any, slot: number, master: any): { any }
	local K = master.K
	local rng = Rng.new(Rng.derive(state.seed, slot))
	local dungeonIds = Merchant.dungeonIdsFor(state, slot, master)
	local n = rng:int(K.merchantItemCount.min, K.merchantItemCount.max)
	local out = {}
	local discount = Merchant.discount(state, slot, master) -- 値切り上手（D-314）
	for i = 1, n do
		local d = master.dungeons[rng:pickWeighted(dungeonIds, uniform)]
		local rank = rng:pickWeighted(Merchant.rarityTable(d, K), weightOf).rank -- D-189, D-204
		local item = Chest.rollEquipment(rank, d, rng, master)
		item.look = (slot + i) % K.equipLookVariants + 1 -- 見た目の種類は棚の番号と並び順で決め、買っても変えない（D-426。乱数は使わない）
		table.insert(out, { item = item, price = Merchant.price(item, master, discount), dungeonId = d.id })
	end
	-- 必ず1品は今の装備より少し良い品（merchantUpgrade）。なければ最後の品と入れ替える（別の乱数：ほかの品は変えない）。
	-- 比べるのは素の戦力（Power.base）。指輪・護符は冒険者の育ちで値が動くので、この枠の品には選ばない
	local avgs = Merchant.powerAveragesFor(state, slot, master)
	local U = K.merchantUpgrade
	if avgs and #out > 0 then
		-- その品の素の戦力が、同じ枠の平均の何倍か（比べられない品は 0）
		local function over(it: any): number
			local v = Power.base(it, master)
			local avg = avgs[master.equipmentBases[it.baseId].slot]
			return if v > 0 and avg then v / avg else 0
		end
		local function inRange(it: any): boolean
			local r = over(it)
			return r >= U.min and r <= U.max
		end
		local has = false
		for _, g in out do
			if inRange(g.item) then
				has = true
				break
			end
		end
		if not has then
			local urng = Rng.new(Rng.derive(Rng.derive(state.seed, slot), 2))
			local mid = (math.log(U.min) + math.log(U.max)) / 2
			local best, bestD, bestId = nil, math.huge, nil
			for _ = 1, U.tries do
				local d = master.dungeons[urng:pickWeighted(dungeonIds, uniform)]
				local rank = urng:pickWeighted(Merchant.rarityTable(d, K), weightOf).rank
				local item = Chest.rollEquipment(rank, d, urng, master)
				local r = over(item)
				-- 範囲に入れば 0。入らなければ真ん中からの比の差。平均以下（今より良くならない）は後回し
				local dd = if inRange(item)
					then 0
					elseif r <= 0 then math.huge
					else math.abs(math.log(r) - mid) + (if r <= 1 then 100 else 0)
				if dd < bestD then
					best, bestD, bestId = item, dd, d.id
					if dd == 0 then
						break
					end
				end
			end
			if best then
				best.look = (slot + #out) % K.equipLookVariants + 1
				out[#out] = { item = best, price = Merchant.price(best, master, discount), dungeonId = bestId }
			end
		end
	end
	return out
end

-- 買える品の並び（買うときの itemIndex）：装備（goods）のあとに数量限定の品 { supply = { itemId, count, stock }, price }（D-325・D-328）
function Merchant.offers(state: any, slot: number, master: any): { any }
	local out = Merchant.goods(state, slot, master)
	for _, g in supplies(state, slot, master, Merchant.discount(state, slot, master)) do
		table.insert(out, g)
	end
	return out
end

-- その時間帯の「買った」（パーティが向かっていなければ、何も買っていない）。
--   装備の行は true、数量限定の品の行は買った回数（D-328）。D-325 の版で true が入っている品の行は売り切れとして扱う
function Merchant.boughtFor(state: any, slot: number): { any }
	local e = Merchant.expeditionFor(state, slot)
	return (e and e.bought) or {}
end

-- 数量限定の品の行の、買った回数（D-328）。D-325 の版の true は在庫を全部買ったものとする
function Merchant.boughtCount(g: any, b: any): number
	if b == true then
		return math.floor(g.supply.stock / g.supply.count)
	end
	return if type(b) == "number" then b else 0
end

-- 数量限定の品の行の、残りの在庫（個数。D-328）
function Merchant.supplyLeft(g: any, b: any): number
	return math.max(0, g.supply.stock - Merchant.boughtCount(g, b) * g.supply.count)
end

-- 買う（呼び出し側で、パーティが商人のところにいることを確かめておく）。エラーコードか、作った装備を返す
function Merchant.buy(state: any, slot: number, index: any, master: any): (string?, any)
	local e = Merchant.expeditionFor(state, slot)
	if e == nil then
		return "MERCHANT_NO_PARTY", nil
	end
	local goods = Merchant.offers(state, slot, master)
	if type(index) ~= "number" or index ~= math.floor(index) or goods[index] == nil then
		return "ITEM_NOT_FOUND", nil
	end
	local g = goods[index]
	if g.supply then
		if Merchant.supplyLeft(g, e.bought[index]) <= 0 then
			return "ALREADY_BOUGHT", nil -- 売り切れ（D-328）
		end
	elseif e.bought[index] then
		return "ALREADY_BOUGHT", nil
	end
	if state.gold < g.price then
		return "NOT_ENOUGH_GOLD", nil
	end
	if g.supply then -- 数量限定の品（D-325・D-328）：アイテムとして持つ（倉庫の枠は使わない）。1回で count 個、在庫が減る
		e.bought[index] = Merchant.boughtCount(g, e.bought[index]) + 1
		state.gold -= g.price
		Inventory.gainItem(state, g.supply.itemId, g.supply.count, master)
		return nil, { itemId = g.supply.itemId, count = g.supply.count, price = g.price }
	end
	if Inventory.warehouseFree(state) < 1 then
		return "WAREHOUSE_FULL", nil
	end
	e.bought[index] = true
	state.gold -= g.price
	local item = Inventory.newEquipment(state, g.item)
	item.fromMerchant = true -- 自動売却・一括売却で売らない（D-152, D-175）
	return nil, { equipment = item, price = g.price }
end

return Merchant
