--!strict
-- 探索全体の計算・ログ生成・再生位置の計算（docs/system/07_expedition_engine.md）
-- 乱数の消費順（07章 §3）を変えたら ENGINE_VERSION を上げること。

local Combat = require("./Combat")
local Events = require("./Events")
local ExclusiveGift = require("./ExclusiveGift")
local Formulas = require("./Formulas")
local Rng = require("./Rng")

local Expedition = {}

-- v2：日替わりの特性 chestMult の端数の判定を最後に足した（07章 §3 の 4、D-173）
-- v3：専用ギフトのパーティ効果 chestMult（D-174）／レアダンジョンの倍率（D-152）を担当A・Bが別々に足した版（どちらも単独では v3）
-- v4：A・B をまとめ、宝箱を増やす判定を「日替わり → 専用ギフト → レアダンジョン」の順にした（07章 §3 の 4〜6、D-173, D-174, D-152）
-- v5：2回攻撃の判定（エンチャント：D-313）と宝探しの判定（ギフト：D-314）を足した（持つ者がいるときだけ引く。07章 §3）
-- v6：幸運（D-408）は箱の格を上げるだけになり、当たったときのランクの抽選（追加の箱）を引かなくなった
-- v7：連続行動の判定（D-425）を足した（確率が 0 より大きい者だけ、行動のあとに引く）
-- v8：一撃の判定（D-449。暗殺者がいるときだけ）
-- v9：宝箱を増やす効果を、探索の最後でなく箱を確保した瞬間に掛ける。判定は別の乱数の流れ（CHEST_BONUS_STREAM）で引き、
--     増えた箱は元の箱の直後（同じフロアの chestFrom..chestTo の中）に並ぶ（07章 §3 の 4〜6、D-471）
-- v10：宝箱1つ＝装備1つ。宝箱のイベントで格ごとの数（LootTables.chest.dropCountByRank）の箱が落ち、
--     売却用/ゴールド・指南書は箱に入れずイベントのその場で入る（開封の乱数から探索の乱数へ移った）
Expedition.ENGINE_VERSION = 10

-- 宝箱を増やす効果（D-471）の乱数：探索の seed から Rng.derive(seed, この番号) で作る別の流れ（本体の乱数の消費順を変えない）
-- 1 はレアドロップ（Game）、2 は大型ダンジョンの指南書（GreatDungeon）が使っている
local CHEST_BONUS_STREAM = 3

export type Input = {
	seed: number,
	departAt: number,
	dungeonId: string,
	members: { Formulas.MemberSnapshot }, -- 隊列順。出発時点の実効値（07章 §1）
	dailyTraitId: string?, -- 出発時刻の日に当たっている日替わりの特性（D-156、06章 §16）
	timeMult: number?, -- 所要秒の倍率。留守番は offlineTimeMult、それ以外は 1（D-161）
	chestMult: number?, -- 宝箱の数の倍率。レアダンジョンは rareDungeonChestMult（D-152）。端数は確率で切り上げ（D-173）
	noChestBonus: boolean?, -- 宝箱を増やす効果を掛けない。留守番の探索（AFK 報酬：D-472）
	bossMult: number?, -- ボスの HP・攻撃力の倍率。チュートリアルの洞窟の回ごとの強さだけ（D-374）
	passTravelMult: number?, -- 片道の秒の倍率。速度2倍のゲームパス（D-458 ⑥。ダンジョンへの行き帰りだけ。マップイベントには渡さない）
	travelDistance: number?, -- 片道の距離をダンジョンの distance の代わりに使う。レアダンジョンは水晶の祠の場所の距離で、キャンプしない（D-399）
	-- 大型ダンジョンの1層（D-441）。どれも nil なら今までどおり全フロアを1回で計算する
	layer: LayerInput?,
}

-- 大型ダンジョンの1層の計算（D-441・07章 §4c）。結果は層ごとに確定し、HP と戦闘の回数を次の層へ持ち越す
export type LayerInput = {
	index: number, -- 何層目か（1〜）
	startHp: { number }?, -- メンバー順の出発時の HP（1層目は nil＝満タン。D-441 ⑤）
	battleIndex: number, -- これまでの戦闘の回数（D-003 の強さを層をまたいで数える）
	withTravel: boolean, -- 行きの移動を入れるか（1層目だけ）
	reviveUsed: boolean?, -- これまでの層で「起こす」を使ったか（大型ダンジョンの挑戦1回に1度：D-449）
}

-- 宝箱を増やす効果で、そのフロア（または踏破の確定宝箱）で増えた箱（D-471。探索の再生で見せる）
-- kind：trait＝日替わりの特性、party＝専用ギフトのパーティ効果（giftId）、event＝レアダンジョンの倍率
export type ChestBonus = { kind: string, giftId: string?, count: number }

export type FloorLog = {
	floor: number,
	kind: "battle" | "event",
	startOffset: number, -- 出発からの経過秒（行きの移動を含む）
	duration: number,
	monsterId: string?,
	monsterStats: any?,
	turns: { Combat.TurnLog }?,
	outcome: string?, -- battle: win / wipe / timeout
	event: string?, -- event: chest / item / trap / fountain / none
	detail: any?,
	hpAfter: { number }, -- メンバー順（input.members の順）のフロア終了時のHP
	revive: { by: number, target: number, hp: number }?, -- 聖者が起こした（D-449。隊列番号と起きたときの HP）
	giftTriggers: { { uid: string, giftId: string } },
	chestBonus: { ChestBonus }?, -- このフロアで宝箱を増やす効果により増えた箱（D-471。増えた箱は gained の範囲に入る）
	-- このフロアで得た報酬（途中ログインで、進んだフロアの分だけ持ち帰るため：D-186）
	-- 宝箱はランクを持たず、rewards.chests の何番目からかの範囲だけ（ランクを隠すため：D-087）
	gained: {
		exp: { [string]: number },
		gold: number,
		items: { [string]: number },
		chestFrom: number,
		chestTo: number,
	}?,
}

export type Log = {
	engineVersion: number,
	seed: number,
	dungeonId: string,
	departAt: number,
	result: "clear" | "retreat",
	retreatReason: string?, -- wipe / timeout / trap
	reachedFloor: number,
	travelSeconds: number, -- 片道（キャンプの秒を含む：D-344）
	campSeconds: number?, -- 片道ごとに道の途中でキャンプする秒（D-344。0 なら nil）
	replaySeconds: number,
	totalSeconds: number,
	floors: { FloorLog },
	clearChestRanks: { number }?, -- 踏破の確定宝箱の元の箱のランク（増えた箱は含めない）
	clearChestBonus: { ChestBonus }?, -- 踏破の確定宝箱で増えた箱（D-471）
	travelGiftId: string?,
	dailyTraitId: string?,
	-- 宝箱を増やす効果で増えた箱（rewards.chests に含む）。v9 から、増えた箱は元の箱の直後に
	-- 「日替わり → 専用ギフト → レアダンジョン」の順で並ぶ（D-471）。v8 までは rewards.chests の後ろにこの順でまとめて並んだ
	traitChests: number?, -- 日替わりの特性 chestMult で増えた宝箱の数
	traitChestSources: { number }?, -- 増えた宝箱それぞれの元の宝箱の番号（rewards.chests の何番目か）
	partyChests: number?, -- 専用ギフトのパーティ効果 chestMult で増えた宝箱の数（D-174）
	partyChestSources: { number }?, -- その元の宝箱の番号
	partyEffectGiftIds: { string }?, -- 効いた専用ギフトのパーティ効果（演出用）
	eventChests: number?, -- レアダンジョンの倍率（input.chestMult）で増えた宝箱の数（D-152）
	eventChestSources: { number }?, -- その元の宝箱の番号
	chestMult: number?,
	timeMult: number?,
	rewards: Events.Rewards,
	-- 大型ダンジョンの1層（D-441）
	layerIndex: number?,
	floorFrom: number?, -- この層の最初のフロア（ダンジョン全体の番号）
	hpEnd: { number }?, -- 層の終わりのメンバー順の HP（次の層へ持ち越す）
	battleIndexEnd: number?, -- 層の終わりまでの戦闘の回数
	reviveUsedEnd: boolean?, -- 層の終わりまでに「起こす」を使ったか（次の層へ持ち越す）
}

local function weightOf(e: any): number
	return e.weight
end

-- メンバーの並び（input.members の順）で HP を返す。JSON にできるよう穴のない配列にする
local function hpSnapshot(members: { Combat.MemberState }): { number }
	local out = {}
	for i, m in members do
		out[i] = m.hp
	end
	return out
end

function Expedition.simulate(input: Input, master: any): Log
	local K = master.K
	local dungeon = master.dungeons[input.dungeonId]
	assert(dungeon, `未知のダンジョン: {input.dungeonId}`)
	if input.travelDistance then
		-- D-399：強さ・宝箱はダンジョンのまま、道のりだけ差し替える（短い道でキャンプしない）
		dungeon = table.clone(dungeon)
		dungeon.distance = input.travelDistance
		dungeon.campSeconds = nil
	end
	assert(#input.members > 0, "メンバーがいない")

	local layer = input.layer
	local layerFloors = dungeon.layerFloors -- 大型ダンジョンの1層のフロア数（D-441）
	if layer then
		assert(layerFloors, `大型ダンジョンでない: {input.dungeonId}`)
		-- 層ごとの宝箱の格（深い層ほど良い：D-441・06章 §28）
		local weights = dungeon.layerChestRarityWeights and dungeon.layerChestRarityWeights[layer.index]
		if weights then
			dungeon = table.clone(dungeon)
			dungeon.chestRarityWeights = weights
			local t = {}
			for rank, w in weights do
				if w > 0 then
					table.insert(t, { rank = rank, weight = w })
				end
			end
			dungeon.chestRarityTable = t
		end
	end

	local rng = Rng.new(input.seed)
	-- 日替わりの特性（D-156, D-173）：攻撃力は出発時の実効値に掛けて固定する（個体補正の上限の外）
	local trait = if input.dailyTraitId then master.dailyTraits[input.dailyTraitId] else nil
	local members: { Combat.MemberState } = {}
	for _, snap in input.members do
		local s = snap
		local atk = Formulas.traitAttack(snap, trait)
		if atk ~= snap.atk then
			s = table.clone(snap)
			s.atk = atk
		end
		table.insert(members, { slot = s.slot, snap = s, hp = s.maxHp }) -- 満タンで出発（D-011）
	end
	if layer and layer.startHp then
		-- 大型ダンジョンの2層目から：HP は前の層の終わりのまま（キャンプで回復しない：D-441 ⑤）
		for i, m in members do
			m.hp = math.clamp(layer.startHp[i] or m.snap.maxHp, 0, m.snap.maxHp)
		end
	end

	local travelMult = if trait and trait.effect == "travelMult" then trait.value else 1
	-- 専用ギフトのパーティ全体の効果（D-174、06章 §21）：移動は片道秒に掛ける。同じ効果は重ねない
	local party = ExclusiveGift.partyEffects(input.members, master)
	local travel, travelGiftId =
		Formulas.travelSeconds(input.members, dungeon, K, travelMult * party.travelMult * (input.passTravelMult or 1))
	if dungeon.travelSeconds then
		-- チュートリアルの洞窟は片道を固定（俊敏・ギフト・日替わりで変えない：D-373 ③）
		travel, travelGiftId = dungeon.travelSeconds, nil
	end
	local rewards: Events.Rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 }
	-- 宝箱の数を増やす効果（D-173, D-174, D-152, D-187, D-471）：箱を確保した瞬間に、元の箱1個ごとに整数部ぶん増やし、
	-- 端数は確率で +1。どの効果も元の箱に掛けて足し合わせる（掛け合わせない）。増えた箱は元の箱の直後に、この順で並べる
	local chestMult = input.chestMult
	local bonuses: { { kind: string, value: number, giftId: string?, count: number, sources: { number } } } = {}
	local bonusOk = not input.noChestBonus -- 留守番の探索では増やさない（D-472）
	if bonusOk and trait and trait.effect == "chestMult" then
		table.insert(bonuses, { kind = "trait", value = trait.value, count = 0, sources = {} }) -- 07章 §3 の 4
	end
	if bonusOk and party.chestMult > 1 then
		table.insert(
			bonuses,
			{ kind = "party", value = party.chestMult, giftId = party.chestGiftId, count = 0, sources = {} }
		) -- 5
	end
	if bonusOk and chestMult and chestMult > 1 then
		table.insert(bonuses, { kind = "event", value = chestMult, count = 0, sources = {} }) -- 6
	end
	local bonusRng = Rng.new(Rng.derive(input.seed, CHEST_BONUS_STREAM))
	local tally: { ChestBonus } = {} -- 今のフロア（または踏破の確定宝箱）で増えた箱
	local function onChest(index: number)
		local rank = rewards.chests[index].rank
		for _, b in bonuses do
			local whole = math.floor(b.value - 1)
			local frac = (b.value - 1) - whole
			local extra = whole
			if frac > 0 and bonusRng:chance(frac) then
				extra += 1
			end
			for _ = 1, extra do
				table.insert(rewards.chests, { rank = rank })
				table.insert(b.sources, index)
			end
			b.count += extra
			if extra > 0 then
				local row: ChestBonus? = nil
				for _, r in tally do
					if r.kind == b.kind then
						row = r
					end
				end
				if row then
					row.count += extra
				else
					table.insert(tally, { kind = b.kind, giftId = b.giftId, count = extra })
				end
			end
		end
	end
	local chestHook = if #bonuses > 0 then onChest else nil
	-- フロアのログの効果の並びは「日替わり → 専用ギフト → レアダンジョン」（効果の表の順）。
	-- 宝箱のイベントで箱が何個も落ちると、後の箱で先の種類が初めて出ることがあるので、最後に並べ直す
	local kindOrder = { trait = 1, party = 2, event = 3 }
	local function sortedTally(): { ChestBonus }
		table.sort(tally, function(a, b)
			return (kindOrder[a.kind] or 99) < (kindOrder[b.kind] or 99)
		end)
		return tally
	end
	-- 目利き（D-314）：パーティで一番大きい値だけ（重ならない）。帰還で素材を売るときに掛ける
	for _, snap in input.members do
		rewards.materialSell = math.max(rewards.materialSell or 0, snap.materialSell or 0)
	end
	if layer and not layer.withTravel then
		travel, travelGiftId = 0, nil -- 2層目からはキャンプから続けて入る
	end
	local floors: { FloorLog } = {}
	local offset = travel
	-- 起こす（D-449）：探索1回に1度。大型ダンジョンは挑戦1回に1度（層をまたいで持ち越す）
	local reviveUsed = if layer then layer.reviveUsed == true else false
	local battleIndex = if layer then layer.battleIndex else 0
	local floorFrom, floorTo = 1, dungeon.floors
	if layer then
		floorFrom = (layer.index - 1) * layerFloors + 1
		floorTo = math.min(layer.index * layerFloors, dungeon.floors)
	end
	local result: "clear" | "retreat" = "clear"
	local retreatReason: string? = nil
	local reached = 0

	for floor = floorFrom, floorTo do
		reached = floor
		local triggers = {}
		tally = {}
		-- このフロアの報酬の差分を取るための、フロア前の値（D-186）
		local before = {
			exp = table.clone(rewards.exp),
			gold = rewards.gold,
			items = table.clone(rewards.items),
			chests = #rewards.chests,
		}
		local entry: FloorLog

		if (floor - floorFrom) % 2 == 0 then
			-- 戦闘フロア（D-001。大型ダンジョンは層の頭から数える：D-441 ③）
			battleIndex += 1
			-- 大型ダンジョンは層の最後のフロアが中ボス、最後の層の最後が大ボス（D-441 ③）
			local isBoss = floor == dungeon.floors or (layer ~= nil and floor == floorTo)
			local list = if floor == dungeon.floors
				then dungeon.bosses
				elseif isBoss then dungeon.midBosses or dungeon.bosses
				else dungeon.monsters
			local monsterId = rng:pickWeighted(list, weightOf).id
			local def = master.monsters[monsterId]
			local stats = Formulas.monsterStats(dungeon, battleIndex, K)
			if floor == dungeon.floors and input.bossMult and input.bossMult ~= 1 then
				-- チュートリアルの洞窟の回ごとのボスの強さ（D-374）。経験値とゴールドは変えない
				stats = table.clone(stats)
				stats.hp = math.max(1, math.floor(stats.hp * input.bossMult))
				stats.atk = math.floor(stats.atk * input.bossMult)
			end
			local monster: Combat.MonsterState = {
				id = monsterId,
				raceTag = def.raceTag,
				attackType = def.attackType,
				hp = stats.hp,
				atk = stats.atk,
				pdef = stats.pdef,
				mdef = stats.mdef,
				boss = isBoss,
				refAgi = dungeon.refAgi, -- 連続行動（D-425）
			}
			local combat = Combat.run(members, monster, rng, K)
			-- 応急手当（D-314）：勝ったら、生き残った持ち主が最大 HP の割合だけ回復する（乱数は使わない）
			if combat.outcome == "win" then
				for _, m in members do
					local r = m.snap.battleHeal or 0
					if m.hp > 0 and r > 0 then
						m.hp = math.min(m.snap.maxHp, m.hp + math.floor(m.snap.maxHp * r))
					end
				end
			end
			for _, t in combat.giftTriggers do
				table.insert(triggers, t)
			end
			entry = {
				floor = floor,
				kind = "battle",
				startOffset = offset,
				duration = #combat.turns * K.replaySecondsPerTurn,
				monsterId = monsterId,
				monsterStats = stats,
				turns = combat.turns,
				outcome = combat.outcome,
				hpAfter = hpSnapshot(members),
				giftTriggers = triggers,
			}
			if combat.outcome == "win" then
				-- D-012, D-041：経験値は勝利時点の生存者で等分
				rewards.gold += stats.gold
				local survivors = Combat._alive(members)
				local share = math.floor(stats.exp / #survivors)
				for _, m in survivors do
					rewards.exp[m.snap.uid] = (rewards.exp[m.snap.uid] or 0) + share
				end
				-- 起こす（D-449）：生き残った聖者が、戦闘不能の仲間を1人（隊列の前から）最大 HP の hpRate で起こす
				if not reviveUsed then
					local saint: Combat.MemberState? = nil
					for _, m in members do
						local a = m.snap.ability
						if m.hp > 0 and a and a.kind == "revive" then
							saint = m
							break
						end
					end
					if saint then
						for _, m in members do
							if m.hp <= 0 then
								reviveUsed = true
								m.hp = math.max(1, math.floor(m.snap.maxHp * saint.snap.ability.hpRate))
								entry.revive = { by = saint.slot, target = m.slot, hp = m.hp }
								entry.hpAfter = hpSnapshot(members)
								break
							end
						end
					end
				end
			else
				result, retreatReason = "retreat", combat.outcome
			end
		else
			-- イベントフロア（D-001, D-014）
			local ctx: Events.EventContext = {
				members = members,
				dungeon = dungeon,
				rng = rng,
				K = K,
				rewards = rewards,
				giftTriggers = triggers,
				onChest = chestHook,
				loot = master.raw.LootTables.chest,
			}
			-- チュートリアルの洞窟は決まったイベント（共通の表を引かない：D-373 ②）
			local kind, detail, wiped = Events.run(ctx, if dungeon.floorEvents then dungeon.floorEvents[floor] else nil)
			entry = {
				floor = floor,
				kind = "event",
				startOffset = offset,
				duration = K.replaySecondsPerEvent,
				event = kind,
				detail = detail,
				hpAfter = hpSnapshot(members),
				giftTriggers = triggers,
			}
			if wiped then
				result, retreatReason = "retreat", "trap"
			end
		end

		local gainedExp = {}
		for uid, v in rewards.exp do
			local d = v - (before.exp[uid] or 0)
			if d > 0 then
				gainedExp[uid] = d
			end
		end
		local gainedItems = {}
		for id, v in rewards.items do
			local d = v - (before.items[id] or 0)
			if d > 0 then
				gainedItems[id] = d
			end
		end
		entry.gained = {
			exp = gainedExp,
			gold = rewards.gold - before.gold,
			items = gainedItems,
			chestFrom = before.chests + 1,
			chestTo = #rewards.chests,
		}
		if #tally > 0 then
			entry.chestBonus = sortedTally()
		end
		table.insert(floors, entry)
		offset += entry.duration
		if result == "retreat" then
			break
		end
	end

	local clearChestRanks = nil
	local clearChestBonus = nil
	if result == "clear" then
		rewards.floorsCleared = floorTo
		-- 踏破報酬の確定宝箱（D-019）。増やす効果もその場で掛ける（D-471）
		tally = {}
		clearChestRanks = Events.secureChest({
			members = members,
			dungeon = dungeon,
			rng = rng,
			K = K,
			rewards = rewards,
			giftTriggers = floors[#floors].giftTriggers,
			onChest = chestHook,
			loot = master.raw.LootTables.chest,
		})
		if #tally > 0 then
			clearChestBonus = sortedTally()
		end
	else
		rewards.floorsCleared = reached - 1
	end
	local hpEnd = hpSnapshot(members)
	-- 宝箱を増やす効果の数と元の箱の番号（効果がないものは nil）
	local traitChests, traitChestSources, partyChests, partyChestSources, eventChests, eventChestSources
	for _, b in bonuses do
		if b.kind == "trait" then
			traitChests, traitChestSources = b.count, b.sources
		elseif b.kind == "party" then
			partyChests, partyChestSources = b.count, b.sources
		else
			eventChests, eventChestSources = b.count, b.sources
		end
	end
	local partyEffectGiftIds = nil
	if party.travelGiftId or party.chestGiftId then
		partyEffectGiftIds = {}
		for _, id in { party.travelGiftId, party.chestGiftId } do
			if id and not table.find(partyEffectGiftIds, id) then
				table.insert(partyEffectGiftIds, id)
			end
		end
	end
	local replay = offset - travel
	local camp = dungeon.campSeconds or 0 -- D-344：travel に含まれている
	-- 留守番（D-161、07章 §4b）：時間だけを倍率で伸ばす（戦闘・イベント・報酬は同じ）
	local timeMult = input.timeMult or 1
	if timeMult ~= 1 then
		travel *= timeMult
		camp *= timeMult
		replay *= timeMult
		for _, f in floors do
			f.startOffset *= timeMult
			f.duration *= timeMult
		end
	end
	return {
		engineVersion = Expedition.ENGINE_VERSION,
		seed = input.seed,
		dungeonId = input.dungeonId,
		departAt = input.departAt,
		result = result,
		retreatReason = retreatReason,
		reachedFloor = reached,
		travelSeconds = travel,
		campSeconds = if camp > 0 then camp else nil,
		replaySeconds = replay,
		totalSeconds = travel * 2 + replay, -- D-026
		floors = floors,
		clearChestRanks = clearChestRanks,
		clearChestBonus = clearChestBonus,
		travelGiftId = travelGiftId,
		dailyTraitId = input.dailyTraitId,
		traitChests = traitChests,
		traitChestSources = traitChestSources,
		partyChests = partyChests,
		partyChestSources = partyChestSources,
		partyEffectGiftIds = partyEffectGiftIds,
		eventChests = eventChests,
		eventChestSources = eventChestSources,
		chestMult = if chestMult and chestMult > 1 then chestMult else nil,
		timeMult = if timeMult ~= 1 then timeMult else nil,
		rewards = rewards,
		layerIndex = if layer then layer.index else nil,
		floorFrom = if layer then floorFrom else nil,
		hpEnd = if layer then hpEnd else nil,
		battleIndexEnd = if layer then battleIndex else nil,
		reviveUsedEnd = if layer and reviveUsed then true else nil,
	}
end

-- チュートリアルの冒険か（D-373 ⑤）。クエスト・初回踏破・踏破の記録・最後の行き先・自動再派遣は、必ずここを見て数えない
function Expedition.isTutorial(e: any): boolean
	return e ~= nil and e.tutorial ~= nil
end

-- D-186：途中ログイン。出発から elapsed 秒の時点までに終わったフロアの報酬だけを持ち帰る（その時点で撤退したのと同じ）
-- 全フロアが終わっていれば（帰りの移動中・帰還済み）ログのとおり全部。踏破していなければ踏破の報酬（確定宝箱など）は出さない
-- 戻り値：{ result, retreatReason, reachedFloor, floorsCleared, rewards, interrupted }
function Expedition.rewardsAt(log: Log, elapsed: number, _K: any): any
	local done = 0
	for _, f in log.floors do
		if f.startOffset + f.duration <= elapsed then
			done += 1
		else
			break
		end
	end
	local full = log.rewards
	if done >= #log.floors then
		return {
			result = log.result,
			retreatReason = log.retreatReason,
			reachedFloor = log.reachedFloor,
			rewards = full,
			interrupted = false,
		}
	end
	local exp, items, gold = {}, {}, 0
	local included: { [number]: boolean } = {}
	local chests = {}
	for k = 1, done do
		local g = log.floors[k].gained
		if g then -- v9 から、増えた箱は元の箱と同じフロアの範囲に入っている（D-471）
			for uid, v in g.exp do
				exp[uid] = (exp[uid] or 0) + v
			end
			for id, v in g.items do
				items[id] = (items[id] or 0) + v
			end
			gold += g.gold
			for i = g.chestFrom, g.chestTo do
				included[i] = true
				table.insert(chests, full.chests[i])
			end
		end
	end
	-- v8 までのログ：日替わりの特性・専用ギフトのパーティ効果・レアダンジョンの倍率で増えた宝箱は
	-- rewards.chests の後ろにこの順で並ぶので、元の宝箱を持ち帰るときだけ持ち帰る
	local legacy = (log.engineVersion or 0) < 9
	local sourceLists = { log.traitChestSources or {}, log.partyChestSources or {}, log.eventChestSources or {} }
	local addedCount = 0
	if legacy then
		for _, list in sourceLists do
			addedCount += #list
		end
	else
		sourceLists = {}
	end
	local at = #full.chests - addedCount
	for _, list in sourceLists do
		for _, src in list do
			at += 1
			if included[src] then
				table.insert(chests, full.chests[at])
			end
		end
	end
	return {
		result = "retreat",
		retreatReason = "login",
		reachedFloor = done,
		rewards = {
			exp = exp,
			gold = gold,
			chests = chests,
			items = items,
			floorsCleared = done,
		},
		interrupted = true,
	}
end

-- 07章 §5：再生位置
export type Progress = {
	phase: "outbound" | "floor" | "inbound" | "returned",
	floorIndex: number?, -- floors の何番目か
	ratio: number, -- その区間の進捗 0〜1（行き・帰りは道の上の位置の割合。キャンプ中は 0.5 で止まる）
	camping: boolean?, -- 行き・帰りの途中でキャンプしている（D-344）
}

-- D-344：片道 travel 秒のうち camp 秒は道の真ん中で止まる。t 秒たったときの道の上の位置の割合と、キャンプ中か
function Expedition.legAlong(t: number, travel: number, camp: number?): (number, boolean)
	local c = math.clamp(camp or 0, 0, travel)
	local move = travel - c
	if c <= 0 or move <= 0 then
		if move <= 0 and c > 0 then
			return 0.5, t < travel
		end
		return math.clamp(t / math.max(travel, 1e-9), 0, 1), false
	end
	local half = move / 2
	if t < half then
		return t / move, false
	elseif t < half + c then
		return 0.5, true
	end
	return math.clamp((t - c) / move, 0, 1), false
end

function Expedition.progressAt(log: Log, now: number): Progress
	local t = now - log.departAt
	if t < 0 then
		return { phase = "outbound", ratio = 0 }
	end
	if t < log.travelSeconds then
		local along, camping = Expedition.legAlong(t, log.travelSeconds, log.campSeconds)
		return { phase = "outbound", ratio = along, camping = camping or nil }
	end
	local replayEnd = log.travelSeconds + log.replaySeconds
	if t < replayEnd then
		for i, f in log.floors do
			if t < f.startOffset + f.duration then
				return { phase = "floor", floorIndex = i, ratio = (t - f.startOffset) / math.max(f.duration, 1) }
			end
		end
		-- フロアのない間（商人のところにとどまっている：D-274）は行き先にいる（フロアの番号なし）
		return { phase = "floor", ratio = (t - log.travelSeconds) / math.max(log.replaySeconds, 1) }
	end
	if t < log.totalSeconds then
		local along, camping = Expedition.legAlong(t - replayEnd, log.travelSeconds, log.campSeconds)
		return { phase = "inbound", ratio = along, camping = camping or nil }
	end
	return { phase = "returned", ratio = 1 }
end

return Expedition
