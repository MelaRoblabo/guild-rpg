--!strict
-- レイドボス（まず自分専用。D-152, D-164, D-179、docs/system/06_formulas.md §12、07章 §4b）
--   その時間帯の3分間に出発したパーティのダメージ（出発時に計算）を、到着時刻（出発 + raidTravelSeconds）にボスへ入れる。
--   合計が HP を超えたら討伐。参加したパーティごとにレアな宝箱（special:raid）を1つ受け取り箱へ入れる
--   （討伐の時点で到着しているパーティの分はそのとき、後から到着したパーティの分は到着のとき）。報酬の段階・弱点はない。
--   HP とダメージの式は仮（M7b-6）：Constants の raidHpMult・raidHpSpread・raidDamagePerAtk
--   段位（D-412）：state.raidRank（1から）。倒したら +1、倒せなければ据え置き。HP は × raidRankHpMult^(段位−1)、
--   宝箱の表は段位で上がる（Chest.raidWeights）
-- 状態を持たない（関数の集合）。

local Chest = require("./Chest")
local Inbox = require("./Inbox")
local MapEvent = require("./MapEvent")
local Rng = require("./Rng")

local Raid = {}

-- 今の段位（D-412。次に出るボスの段位）
function Raid.rank(state: any): number
	return state.raidRank or 1
end

-- レイドの宝箱の受け取りの形（D-412：倒した段位の表で格を引く）
function Raid.chestSpec(rank: number, count: number, master: any): any
	return { chests = { { pileKey = "special:raid", count = count, rarityWeights = Chest.raidWeights(rank, master) } } }
end

-- その時間帯のボスの HP（プレイヤーごと。Rng.derive(state.seed, eventSlot)。rngCounter は進めない）
--   floor(基準のダンジョンの base.hp × raidHpMult × 一様乱数[min, max))。
--   基準のダンジョンは踏破済みの一番深いダンジョン（まだどこも踏破していなければ古い墓地：D-187）
function Raid.hp(state: any, slot: number, master: any): number
	local K = master.K
	local d = Chest.baseDungeon(state, master)
	local rng = Rng.new(Rng.derive(state.seed, slot))
	local spread = K.raidHpSpread.min + rng:float() * (K.raidHpSpread.max - K.raidHpSpread.min)
	local rankMult = K.raidRankHpMult ^ (Raid.rank(state) - 1) -- 段位（D-412）
	return math.max(1, math.floor(d.base.hp * K.raidHpMult * rankMult * spread))
end

-- パーティのダメージ（出発時に計算する）：floor(全員の攻撃力の合計 × raidDamagePerAtk)
function Raid.damage(snaps: { any }, K: any): number
	local total = 0
	for _, s in snaps do
		total += s.atk * (1 + (s.raidDamageRate or 0)) -- 特産品（D-411）
	end
	return math.floor(total * K.raidDamagePerAtk)
end

-- 今の時間帯のレイドの状態（なければ nil。古い時間帯の分は使わない：03章）
function Raid.stateFor(state: any, slot: number): any?
	local r = state.raid
	if r and r.eventSlot == slot then
		return r
	end
	return nil
end

-- そのパーティはこの時間帯のレイドに出発済みか（1パーティ1回まで：D-187）
function Raid.joined(state: any, slot: number, partyIndex: number): boolean
	local r = Raid.stateFor(state, slot)
	return r ~= nil and table.find(r.parties, partyIndex) ~= nil
end

-- 出発を記録する。HP は最初の出発のときに決めて保存する（3分間のうちに踏破が進んでも変えない）
function Raid.join(state: any, slot: number, partyIndex: number, master: any)
	if Raid.stateFor(state, slot) == nil then
		state.raid = {
			eventSlot = slot,
			rank = Raid.rank(state), -- 段位（D-412）。出発したときの段位で戦う
			hp = Raid.hp(state, slot, master),
			damage = 0,
			defeated = false,
			parties = {},
			arrived = 0,
		}
	end
	table.insert(state.raid.parties, partyIndex)
end

-- 到着：ダメージを入れ、討伐の判定をする（D-179）。宝箱は、オンライン中なら受け取り待ち（state.raidPending）にためて
-- 画面のウィンドウで受け取る。留守中に届いた分は受け取り箱へ（D-356）
function Raid.arrive(state: any, e: any, takeRng: () -> Rng.Rng, master: any, events: { any }, online: boolean?)
	local r = Raid.stateFor(state, e.eventSlot)
	if r == nil then
		return -- 起きない（到着は次の時間帯より前：MasterData の検証）
	end
	r.damage += e.raidDamage
	r.arrived += 1
	local at = e.arriveAt
	local chests = 0
	local justDefeated = false
	if r.defeated then
		chests = 1 -- 討伐の後に到着したパーティの分
	elseif r.damage > r.hp then
		r.defeated = true
		justDefeated = true
		chests = r.arrived -- 討伐の時点で到着しているパーティの分
		state.raidRank = math.max(Raid.rank(state), (r.rank or 1) + 1) -- 段位が上がる（D-412）
	end
	local rank = r.rank or 1
	table.insert(events, {
		type = "RaidHit",
		at = at,
		partyIndex = e.partyIndex,
		eventSlot = e.eventSlot,
		damage = e.raidDamage,
		total = r.damage,
		hp = r.hp,
		defeated = r.defeated,
		rank = rank,
	})
	if justDefeated then
		table.insert(
			events,
			{ type = "RaidDefeated", at = at, eventSlot = e.eventSlot, rank = rank, nextRank = Raid.rank(state) }
		)
	end
	if chests <= 0 then
		return
	end
	if online then
		local p = state.raidPending
		if p == nil then
			p = { eventSlot = e.eventSlot, count = 0 }
			state.raidPending = p
		end
		p.eventSlot = e.eventSlot
		p.rank = rank -- 倒した段位（D-412：宝箱の表）
		p.count += chests
		table.insert(
			events,
			{ type = "RaidReward", at = at, eventSlot = e.eventSlot, count = chests, pending = p.count }
		)
	else
		for _ = 1, chests do
			local entry = Inbox.push(state, "raid", at, Raid.chestSpec(rank, 1, master), takeRng, master)
			table.insert(events, { type = "RaidReward", at = at, eventSlot = e.eventSlot, inboxUid = entry.uid })
		end
	end
end

-- マップに出ているレイドボス（画面用：D-275）。{ { eventSlot, placeId, phase, closesIn?, coming, arriveIn? } }
--   phase："open"（出発できる3分間）・"closed"（3分間は過ぎたが、向かっているパーティがまだ着いていない）
--   coming：向かっている（まだ着いていない）パーティの番号。討伐したら出さない
function Raid.presence(state: any, now: number, master: any): { any }
	local bySlot: { [number]: any } = {}
	local function entry(slot: number): any
		local r = Raid.stateFor(state, slot)
		if r and r.defeated then
			return nil
		end
		local e = bySlot[slot]
		if e == nil then
			local ev = MapEvent.eventAt(slot, master, state)
			e = { eventSlot = slot, placeId = ev.placeId, phase = "closed", coming = {} }
			bySlot[slot] = e
		end
		return e
	end
	local slot = MapEvent.currentSlot(now, master, state) -- 管理者が出したレイドも（D-306）
	local cur = MapEvent.eventAt(slot, master, state)
	if cur.kind == "raid" and now < cur.closeAt then
		local e = entry(slot)
		if e then
			e.phase = "open"
			e.closesIn = cur.closeAt - now
		end
	end
	for _, x in state.expeditions do
		if x.raidDamage and not x.raidArrived and now < x.arriveAt then
			local e = entry(x.eventSlot)
			if e then
				table.insert(e.coming, x.partyIndex)
				e.arriveIn = math.min(e.arriveIn or math.huge, x.arriveAt - now) -- 最初に着くパーティまで
			end
		end
	end
	local out = {}
	for _, e in bySlot do
		if e.phase == "open" or #e.coming > 0 then
			table.sort(e.coming)
			table.insert(out, e)
		end
	end
	table.sort(out, function(a, b)
		return a.eventSlot < b.eventSlot
	end)
	return out
end

return Raid
