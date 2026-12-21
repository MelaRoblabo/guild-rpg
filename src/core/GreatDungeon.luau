--!strict
-- 大型ダンジョン（D-441〜D-444、07章 §4c）
--   5フロアを1層とし、層を抜けるたびにキャンプで止まる。Go Deeper で次の層、Return で撤退。
--   結果は1層ずつ、層に入った時点で確定する（D-026）。HP と戦闘の回数は次の層へ持ち越す。
--   層の中で得た物は背負い袋にため、撤退なら全部持ち帰り、全滅なら全部失う（D-442）。
--   探索 e に e.great を持たせる。e.log は今の層のログ（帰り道に入ったら帰りのログ）。
--     e.great = {
--       layer, layers,          -- 今の層の番号・層の数
--       phase,                  -- "layer"（層の中）／"camp"（キャンプで待つ）／"returning"（帰り道）
--       layerEndAt,             -- 今の層を抜ける（または全滅する）時刻
--       campUntil,              -- キャンプで待つ上限の時刻（D-443）
--       bag,                    -- 背負い袋 { exp, gold, chests, items, materialSell }
--       hp, battleIndex,        -- 次の層へ持ち越す HP（メンバー順）と戦闘の回数
--       snaps,                  -- 出発時のメンバーの実効値（層をまたいで同じものを使う）
--       travelSeconds,          -- 片道の秒（帰り道に使う）
--       outcome,                -- 帰り道の理由：clear / return / timeout / wipe / trap / camp_timeout / logout
--     }
-- 状態は持たない（関数の集合）。乱数の種は Game から受け取る

local Expedition = require("./Expedition")
local JobChange = require("./JobChange")
local Rng = require("./Rng")

-- 走破したときの指南書（D-446・D-448）の乱数：探索の seed から Rng.derive(seed, この番号) で作る別の流れ
local CLEAR_MANUAL_STREAM = 2

local GreatDungeon = {}

-- 大型ダンジョンか（1層のフロア数 layerFloors を持つ）
function GreatDungeon.isGreat(dungeonId: string?, master: any): boolean
	local d = if dungeonId then master.dungeons[dungeonId] else nil
	return d ~= nil and d.layerFloors ~= nil
end

function GreatDungeon.layerCount(dungeon: any): number
	return math.ceil(dungeon.floors / dungeon.layerFloors)
end

-- 大型ダンジョンの探索か
function GreatDungeon.of(e: any): any?
	return if e then e.great else nil
end

-- キャンプで待っているか（Go Deeper・Return を受け付ける）
function GreatDungeon.isCamping(e: any, now: number): boolean
	local g = e and e.great
	return g ~= nil and g.phase == "camp" and now < g.campUntil
end

-- その大型ダンジョンに出ているパーティの探索（1つの大型に1パーティまで：D-441 ⑦）
function GreatDungeon.runIn(state: any, dungeonId: string): any?
	for _, e in state.expeditions do
		if e.great and e.dungeonId == dungeonId then
			return e
		end
	end
	return nil
end

local function newBag(): any
	return { exp = {}, gold = 0, chests = {}, items = {}, materialSell = 0 }
end

-- 層のログの報酬を袋に足す
local function addToBag(bag: any, r: any)
	bag.gold += r.gold
	for uid, v in r.exp do
		bag.exp[uid] = (bag.exp[uid] or 0) + v
	end
	for id, v in r.items do
		bag.items[id] = (bag.items[id] or 0) + v
	end
	for _, c in r.chests do
		table.insert(bag.chests, { rank = c.rank, n = c.n }) -- n：v29 までの古い記録（Migration v29 → v30）
	end
	bag.materialSell = math.max(bag.materialSell or 0, r.materialSell or 0)
end

-- 層を1つ計算して e.log・e.great を進める（層に入った時点で確定：D-441 ⑥）
local function runLayer(e: any, seed: number, at: number, master: any)
	local g = e.great
	local log = Expedition.simulate({
		seed = seed,
		departAt = at,
		dungeonId = e.dungeonId,
		members = g.snaps,
		layer = {
			index = g.layer,
			startHp = if g.layer > 1 then g.hp else nil,
			battleIndex = g.battleIndex,
			withTravel = g.layer == 1,
			reviveUsed = g.reviveUsed, -- 起こすは挑戦1回に1度（D-449）
		},
		passTravelMult = g.passTravelMult,
	}, master)
	g.phase = "layer"
	g.layerEndAt = at + log.travelSeconds + log.replaySeconds
	g.campUntil = nil
	if g.layer == 1 then
		g.travelSeconds = log.travelSeconds
	else
		-- 2層目から：画面の再生（progressAt）が「行き先にいる」と読むよう、行きの移動を済ませた形に直す。
		-- departAt を片道ぶん前にずらし、フロアの経過秒も同じだけ足す（時刻そのものは変わらない）
		local travel = g.travelSeconds
		log.departAt = at - travel
		log.travelSeconds = travel
		for _, f in log.floors do
			f.startOffset += travel
		end
		log.totalSeconds = travel * 2 + log.replaySeconds
	end
	log.hpStart = if g.layer > 1 then table.clone(g.hp) else nil -- 層の始まりの HP（再生の元の HP）
	e.log = log
	e.seed = seed
	e.returnAt = g.layerEndAt -- 帰還の時刻ではない（帰り道に入るまで nextReturn は大型を見ない）
end

-- 出発（1層目）。e は Game が作った探索の器（uid・partyIndex・memberUids など）
function GreatDungeon.depart(e: any, snaps: { any }, seed: number, at: number, master: any, passTravelMult: number?)
	local dungeon = master.dungeons[e.dungeonId]
	e.great = {
		layer = 1,
		layers = GreatDungeon.layerCount(dungeon),
		phase = "layer",
		layerEndAt = at,
		bag = newBag(),
		hp = {},
		battleIndex = 0,
		snaps = snaps,
		travelSeconds = 0,
		passTravelMult = passTravelMult, -- 速度2倍のゲームパス（D-458 ⑥）。出発のときに決める
	}
	e.departAt = at
	runLayer(e, seed, at, master)
end

-- 走破したときの指南書（D-448）：初回の走破は必ず、以降は chance の確率。pityMisses 回続けて外れたら必ず。
-- 外れた回数は state.greatManualMiss[ダンジョン ID] に持つ（当たったら 0 に戻す）。出す指南書の ID か nil
local function clearManual(e: any, dungeon: any, state: any): string?
	local cm = dungeon.clearJobManuals
	if cm == nil or #cm.jobs == 0 then
		return nil
	end
	state.greatManualMiss = state.greatManualMiss or {}
	local misses = state.greatManualMiss[e.dungeonId] or 0
	local rng = Rng.new(Rng.derive(e.seed, CLEAR_MANUAL_STREAM))
	local roll = rng:chance(cm.chance)
	local first = not state.clearedDungeons[e.dungeonId]
	if not (first or roll or misses >= cm.pityMisses) then
		state.greatManualMiss[e.dungeonId] = misses + 1
		return nil
	end
	if not first then
		state.greatManualMiss[e.dungeonId] = 0 -- 初回の1冊は数えない（確実枠の数え方とは別）
	end
	return JobChange.potionId(cm.jobs[rng:int(1, #cm.jobs)])
end

-- 帰り道に入る（D-442）。lost なら袋を失う。帰りのログは帰り道だけ（再生の位置が帰り道になるように departAt をずらす）
-- state は走破したとき（outcome = "clear"）の指南書に使う（D-448）
function GreatDungeon.startReturn(e: any, at: number, outcome: string, master: any, state: any?)
	local g = e.great
	local lost = outcome == "wipe" or outcome == "trap"
	local bag = if lost then newBag() else g.bag
	local travel = g.travelSeconds
	local clear = outcome == "clear"
	-- 最後の層まで走破したときの指南書（D-448。呪われた世界樹）
	local dungeon = master.dungeons[e.dungeonId]
	if clear and dungeon and state then
		local itemId = clearManual(e, dungeon, state)
		if itemId then
			bag.items[itemId] = (bag.items[itemId] or 0) + 1
		end
	end
	local layerLog = e.log
	e.log = {
		engineVersion = Expedition.ENGINE_VERSION,
		seed = e.seed,
		dungeonId = e.dungeonId,
		departAt = at - travel,
		result = if clear then "clear" else "retreat",
		retreatReason = if clear then nil else outcome,
		reachedFloor = if layerLog then layerLog.reachedFloor else 0,
		travelSeconds = travel,
		replaySeconds = 0,
		totalSeconds = travel * 2,
		floors = {},
		hpStart = if g.hp then table.clone(g.hp) else nil, -- 帰り道の HP（画面の棒：D-441 ⑤）
		rewards = {
			exp = bag.exp,
			gold = bag.gold,
			chests = bag.chests,
			items = bag.items,
			floorsCleared = if layerLog then layerLog.rewards.floorsCleared else 0,
			materialSell = if bag.materialSell > 0 then bag.materialSell else nil,
		},
		great = { layer = g.layer, layers = g.layers, outcome = outcome, lost = lost or nil },
	}
	g.phase = "returning"
	g.outcome = outcome
	g.returnStartAt = at
	g.campUntil = nil
	e.returnAt = at + travel
end

-- 層を抜けた（または全滅した）ときの処理。戻り値は次にすること：
--   "camp"（キャンプで待つ）／"return"（帰り道に入った）
--   autoReturn なら、生き残ってもキャンプで待たずに撤退する（ログアウト中：D-443 ②）
--   state は走破したときの指南書に使う（D-448）
function GreatDungeon.finishLayer(e: any, master: any, autoReturn: boolean?, state: any?): string
	local g = e.great
	local log = e.log
	local at = g.layerEndAt
	g.hp = log.hpEnd
	g.battleIndex = log.battleIndexEnd
	g.reviveUsed = log.reviveUsedEnd or g.reviveUsed
	if log.result ~= "clear" then
		local reason = log.retreatReason or "wipe"
		if reason == "timeout" then
			-- 30ターンの打ち切りは撤退（袋は持ち帰る：D-442 ②）。その層で得た物も入れる
			addToBag(g.bag, log.rewards)
		end
		GreatDungeon.startReturn(e, at, reason, master)
		return "return"
	end
	addToBag(g.bag, log.rewards)
	if g.layer >= g.layers then
		GreatDungeon.startReturn(e, at, "clear", master, state)
		return "return"
	end
	if autoReturn then
		GreatDungeon.startReturn(e, at, "logout", master)
		return "return"
	end
	g.phase = "camp"
	g.campUntil = at + master.K.greatCampMaxSeconds
	e.returnAt = g.campUntil
	-- キャンプの間も再生は「行き先にいる」まま（旅の商人と同じ形：D-274）。待つ上限まで再生の秒を伸ばす
	log.replaySeconds += master.K.greatCampMaxSeconds
	log.totalSeconds += master.K.greatCampMaxSeconds
	return "camp"
end

-- キャンプから次の層へ（Go Deeper）
function GreatDungeon.goDeeper(e: any, seed: number, at: number, master: any)
	local g = e.great
	g.layer += 1
	runLayer(e, seed, at, master)
end

-- 層の中でまだ帰り道に入っていない大型の探索の、次に処理する時刻（層の終わり・キャンプの上限）。なければ nil
function GreatDungeon.nextTickAt(e: any): number?
	local g = e.great
	if g == nil then
		return nil
	end
	if g.phase == "layer" then
		return g.layerEndAt
	elseif g.phase == "camp" then
		return g.campUntil
	end
	return nil
end

-- 目安（D-352）に渡す層：出発前は1層目、キャンプでは次の層（HP と戦闘の回数を持ち越す）
function GreatDungeon.forecastLayer(g: any?): any
	if g == nil or g.phase ~= "camp" then
		return { index = 1, battleIndex = 0, withTravel = true }
	end
	return {
		index = g.layer + 1,
		startHp = g.hp,
		battleIndex = g.battleIndex,
		withTravel = false,
		reviveUsed = g.reviveUsed,
	}
end

-- 次の層で出る宝箱の一番上の格（キャンプの画面で深く潜る理由を見せる。D-087 で袋の格は隠す）
function GreatDungeon.topRankOfLayer(dungeon: any, layerIndex: number): number?
	local w = dungeon.layerChestRarityWeights and dungeon.layerChestRarityWeights[layerIndex]
	if w == nil then
		return nil
	end
	local top = nil
	for rank, v in w do
		if v > 0 and (top == nil or rank > top) then
			top = rank
		end
	end
	return top
end

return GreatDungeon
