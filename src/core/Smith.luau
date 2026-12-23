--!strict
-- 伝説の鍛冶屋（D-484・D-485、docs/system/06_formulas.md §12b）
--   ゴールドと強化石で装備のグレードを上げる。出方・派遣・とどまり方は旅の商人と同じ（Merchant の計算を使う）。
--   解放：MapEvents.kinds の unlockAfterDungeon を踏破した後の advance で state.smith を作り、強化石を渡す（Smith.unlock）。
--   state.smith = { unlockedSlot（解放した時間帯）, eventSlot?（最後に送った時間帯。nil なら一度も送っていない） }
--   探索の記録（expedition）：smith = true, eventSlot, placeId, arriveAt, leaveAt, forges（この来訪で行った回数）
--   装備の forged：鍛冶で変わったグレードの合計（自動売却の線の平均で使う：D-487）
-- 状態を持たない（関数の集合）。

local Inventory = require("./Inventory")
local MapEvent = require("./MapEvent")
local Merchant = require("./Merchant")
local Rng = require("./Rng")

local Smith = {}

-- 解放する（条件を満たした最初の advance で1回）。Constants.smithOpen が false の間は解放しない
function Smith.unlock(state: any, now: number, master: any, events: { any })
	local K = master.K
	if state.smith ~= nil or not K.smithOpen then
		return
	end
	local need = master.mapEventKinds[K.smith.kindId].unlockAfterDungeon
	if need and not state.clearedDungeons[need] then
		return
	end
	state.smith = { unlockedSlot = MapEvent.slotOf(now, K) }
	Inventory.gainItem(state, K.smith.stoneItemId, K.smith.starterStones, master)
	table.insert(events, { type = "SmithUnlocked", at = now, stones = K.smith.starterStones })
end

-- その時間帯の鍛冶屋へ向かった（向かっている・とどまっている）探索。なければ nil
function Smith.expeditionFor(state: any, slot: number): any?
	for _, e in state.expeditions do
		if e.smith and e.eventSlot == slot then
			return e
		end
	end
	return nil
end

-- その時間帯の鍛冶屋へもう送ったか（帰ってきたあとも true）
function Smith.sent(state: any, slot: number): boolean
	return (state.smith ~= nil and state.smith.eventSlot == slot) or Smith.expeditionFor(state, slot) ~= nil
end

-- 探索の記録を作る（DispatchEvent）。旅の商人の記録から、品ぞろえの分を除いたもの
function Smith.planExpedition(
	state: any,
	slot: number,
	partyIndex: number,
	memberUids: { string },
	dungeonId: string,
	now: number,
	master: any
): any
	local e = Merchant.planExpedition(state, slot, partyIndex, memberUids, dungeonId, now, master)
	e.merchant = nil
	e.dungeonIds = nil
	e.powerAverages = nil
	e.bought = nil
	e.log.result = "smith"
	e.smith = true
	e.forges = 0
	return e
end

-- マップに出ている鍛冶屋（画面用。Merchant.presence と同じ形。left＝残りの回数）
function Smith.presence(state: any, now: number, master: any): { any }
	local K = master.K
	local out = {}
	for _, e in state.expeditions do
		if e.smith and now < Merchant.stayEnd(e, K) then
			table.insert(out, {
				eventSlot = e.eventSlot,
				placeId = e.placeId,
				phase = if now < e.arriveAt then "coming" else "here",
				arriveIn = math.max(0, e.arriveAt - now),
				partyIndex = e.partyIndex,
				left = K.smith.forgesPerVisit - e.forges,
			})
		end
	end
	local cur = MapEvent.eventAt(MapEvent.currentSlot(now, master, state), master, state)
	if cur.kind == "smith" and now < cur.closeAt and not Smith.sent(state, cur.eventSlot) then
		table.insert(out, {
			eventSlot = cur.eventSlot,
			placeId = cur.placeId,
			phase = "open",
			closesIn = cur.closeAt - now,
			left = K.smith.forgesPerVisit,
		})
	end
	table.sort(out, function(a, b)
		return a.eventSlot < b.eventSlot
	end)
	return out
end

-- 1回の鍛冶の見積もり（D-485）。もう上げられなければ nil
--   gold = floor(baseGold[レアリティ] × gradeMult[グレード + 1])
function Smith.quote(item: any, master: any): any?
	local S = master.K.smith
	local step = item.grade + 1
	if item.grade >= S.maxGrade then
		return nil
	end
	local o = S.odds[step]
	return {
		gold = math.floor(S.baseGold[item.rarity] * S.gradeMult[step]),
		stones = S.stonesPerForge,
		success = o.success,
		great = o.great,
		down = o.down,
		fail = 1 - o.success - o.great - o.down,
	}
end

-- 鍛冶を1回行う（呼び出し側で、パーティが鍛冶屋のところにいることを確かめておく）。
-- ゴールドと強化石は結果にかかわらず減る。エラーコードか、結果 { from, to, result, price, stones } を返す
--   乱数 u を1つ引く：u < down → −1、次の great → +2、次の success → +1、残り → そのまま
function Smith.forge(state: any, item: any, takeRng: () -> Rng.Rng, master: any): (string?, any)
	local S = master.K.smith
	local q = Smith.quote(item, master)
	if q == nil then
		return "GRADE_MAX", nil
	end
	if (state.items[S.stoneItemId] or 0) < q.stones then
		return "NOT_ENOUGH_STONES", nil
	end
	if state.gold < q.gold then
		return "NOT_ENOUGH_GOLD", nil
	end
	state.gold -= q.gold
	state.items[S.stoneItemId] -= q.stones
	local u = takeRng():float()
	local result, delta = "fail", 0
	if u < q.down then
		result, delta = "down", -1
	elseif u < q.down + q.great then
		result, delta = "great", 2
	elseif u < q.down + q.great + q.success then
		result, delta = "success", 1
	end
	local from = item.grade
	item.grade = math.clamp(from + delta, 0, S.maxGrade)
	local forged = (item.forged or 0) + item.grade - from
	item.forged = if forged ~= 0 then forged else nil
	return nil, { from = from, to = item.grade, result = result, price = q.gold, stones = q.stones }
end

return Smith
