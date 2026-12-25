--!strict
-- ゲームの窓口（docs/system/01_architecture.md §3、05_commands.md）
--   Game.newState(master, seed, now, opts?)   opts.tutorial = true で新しいプレイヤー（チュートリアルから：D-372）
--   Game.advance(state, ctx) -> events        すべてのコマンドの前に呼ぶ（入口側の責任）
--   Game.execute(state, command, ctx) -> { ok, events } | { ok = false, error }
--   Game.query.*                              表示用の読み取り（状態を変えない）
-- ctx = { now: number, master: any, online: boolean, friendCount: number? }
--   friendCount：同じサーバーにいる友達の数（サーバーが数える：M7b-5。ClaimFriendReward だけが使う：D-157）

local AutoSell = require("./AutoSell")
local Calendar = require("./Calendar")
local Chest = require("./Chest")
local ChestFx = require("./ChestFx")
local DailyTrait = require("./DailyTrait")
local Expedition = require("./Expedition")
local Forecast = require("./Forecast")
local Formulas = require("./Formulas")
local Friend = require("./Friend")
local GreatDungeon = require("./GreatDungeon")
local Growth = require("./Growth")
local Appearance = require("./Appearance")
local Hiring = require("./Hiring")
local Inbox = require("./Inbox")
local JobChange = require("./JobChange")
local Inventory = require("./Inventory")
local Login = require("./Login")
local MapEvent = require("./MapEvent")
local Merchant = require("./Merchant")
local Migration = require("./Migration")
local Engage = require("./Engage")
local Formation = require("./Formation")
local Notify = require("./Notify")
local Party = require("./Party")
local Power = require("./Power")
local Playtime = require("./Playtime")
local Quest = require("./Quest")
local Raid = require("./Raid")
local Requirement = require("./Requirement")
local Rebirth = require("./Rebirth")
local Rng = require("./Rng")
local AutoEquip = require("./AutoEquip")
local ListPrefs = require("./ListPrefs")
local Preferences = require("./Preferences")
local Shop = require("./Shop")
local Smith = require("./Smith")
local Training = require("./Training")
local Tutorial = require("./Tutorial")
local Visitor = require("./Visitor")

local Game = {}

export type Ctx = { now: number, master: any, online: boolean, friendCount: number?, inCommunity: boolean? }
export type Result = { ok: boolean, events: { any }?, error: string? }

-- 補助 -------------------------------------------------------------------

local function deepClone(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepClone(x)
	end
	return out
end
Game._deepClone = deepClone

local function newUid(state: any, prefix: string): string
	local uid = `{prefix}_{state.nextUid}`
	state.nextUid += 1
	return uid
end

-- レアダンジョンのレアドロップ（D-329）の乱数：探索の seed から Rng.derive(seed, この番号) で作る別の流れ
local RARE_DROP_STREAM = 1

-- 乱数を1本払い出す（08章 §2）
local function takeRng(state: any): (Rng.Rng, number)
	local seed = Rng.derive(state.seed, state.rngCounter)
	state.rngCounter += 1
	return Rng.new(seed), seed
end

-- 乱数が要るときだけ1本払い出す関数（受け取り箱の宝箱のランク：D-166）
local function rngTaker(state: any): () -> Rng.Rng
	return function()
		return (takeRng(state))
	end
end

local function bump(state: any, key: string, n: number?)
	state.stats[key] = (state.stats[key] or 0) + (n or 1)
end

local function fail(code: string): Result
	return { ok = false, error = code }
end

-- 状態の作成 -------------------------------------------------------------

-- opts.tutorial：新しく始めるプレイヤー（チュートリアルから。初期の冒険者は3人：D-376）。
-- 省略時はチュートリアルが済んだ状態（ツール・テスト。雇う前にスキップしたのと同じく戦士の Aldo が先頭にいる）
function Game.newState(master: any, seed: number, now: number, opts: { tutorial: boolean? }?): any
	local S = master.raw.StarterSet
	local withTutorial = opts ~= nil and opts.tutorial == true
	local state = {
		version = Migration.CURRENT,
		seed = seed,
		rngCounter = 0,
		nextUid = 1,
		gold = S.gold,
		expansions = table.clone(S.expansions),
		adventurers = {},
		parties = {},
		equipment = {},
		chests = {},
		items = {},
		expeditions = {},
		unlockedDungeons = {},
		clearedDungeons = {},
		hireSession = nil,
		rebirthSession = nil,
		-- D-167・D-468：自動売却は最初からオン（線の割合の初期値）。notifyPrompt：通知の許可の画面を出した記録（D-196・D-117。version 11）
		settings = { autoSell = { ratio = master.K.autoSellDefaultRatio }, notifyPrompt = Notify.newPromptState() },
		stats = {},
		createdAt = now,
		lastAdvancedAt = now,
		lastSavedAt = now, -- 最後に保存した時刻（留守の始まり：D-161）。サーバーが保存のときに書く（M7b-5）
		quests = Quest.newState(), -- D-153。次のオンラインの advance で今日・今週の分を作る
		login = Login.newState(), -- D-155。次のオンラインの advance で1日目
		playtime = Playtime.newState(), -- D-154
		inbox = {}, -- 受け取り箱（D-164）
		friend = Friend.newState(), -- フレンドの宝箱（D-157, D-430）。version 9（progress は version 25）
		referral = Friend.newReferralState(), -- 紹介（D-157, D-180）。version 9
		loginTimes = {}, -- 直近のログイン時刻（1日の中の位置・秒。D-196）。サーバーがログインのたびに Notify.recordLogin で足す。version 11
		tutorial = if withTutorial then Tutorial.newState() else Tutorial.doneState(), -- D-372〜D-376。version 23
		loot = { dry = 0 }, -- 宝箱の天井（D-409 ②）：今より強くなる品が出なかった箱の数。version 24
		raidRank = 1, -- レイドの段位（D-412）：次に出るボスの段位。倒したら +1。version 24
		totals = { clears = 0, rebirths = 0 }, -- 踏破・転生の回数の累計（D-414：拡張の条件）。version 24
		shop = Shop.newState(), -- Robux の購入の記録（D-458）。version 27
		engage = Engage.newState(), -- お気に入り・コミュニティを勧める記録（D-462）。version 28
		-- 別の世界の開封演出の記録（見た演出・直前の演出・遊んだ時間の累計・最後の大きな出来事と初出しのとき）。version 33・34
		chestWorlds = { seen = {}, last = nil, playedSeconds = 0, quietFrom = 0, shownAt = nil },
	}
	for i = 1, state.expansions.partySlots do
		state.parties[i] = { index = i, slots = Party.newSlots(), autoRepeat = nil }
	end
	for _, d in master.dungeonList do
		if d.unlockAfterClear == nil then
			state.unlockedDungeons[d.id] = true
		end
	end
	local starters = table.clone(S.adventurers)
	if not withTutorial then
		table.insert(starters, 1, master.tutorial.skipReinforcement)
	end
	for i, a in starters do
		local uid = newUid(state, "adv")
		local adv = {
			uid = uid,
			uniqueId = nil,
			name = a.name,
			appearanceId = a.appearanceId,
			gender = a.gender,
			jobId = a.jobId,
			level = a.level or 1, -- 最初のレベルに差をつける（D-406）
			levelCap = master.K.levelCapInitial,
			exp = 0,
			rebirthCount = 0,
			baseStats = Growth.starterStats(a, master),
			giftIds = table.clone(a.giftIds),
			equipment = {},
			locked = false,
			hiredAt = now,
		}
		state.adventurers[uid] = adv
		for _, baseId in a.equipment do
			local e = Inventory.newEquipment(state, { baseId = baseId, rarity = 1, grade = 0, itemLevel = 1 })
			Inventory.equip(state, adv, e, master)
		end
		if i <= 4 then
			state.parties[1].slots[i] = uid
		end
	end
	return state
end

-- 探索を1回計算する（状態には入れない。乱数は1本使う）
-- 日替わりの特性は出発時刻の日のものを固定する（D-156）。留守番は所要秒を offlineTimeMult 倍にする（D-161）
local function planExpedition(
	state: any,
	partyIndex: number,
	dungeonId: string,
	departAt: number,
	master: any,
	offline: boolean,
	rare: any?
): any
	local _, seed = takeRng(state)
	local snaps = Party.snapshots(state, partyIndex, master)
	-- レアダンジョン（rare = { eventSlot, pileKey, travelDistance }）は日替わりの特性を当てない（D-187）。片道は祠の場所の距離（D-399）
	local traitId = if rare then nil else DailyTrait.traitIdFor(dungeonId, departAt, master)
	-- チュートリアルの洞窟（D-373・D-374）：日替わりは当てず、その回のボスの倍率。宝箱は古い墓地の山へ
	local tutorialAttempt, attemptRow = nil, nil
	if Tutorial.isCave(dungeonId, master) then
		tutorialAttempt, attemptRow = Tutorial.nextAttempt(state, master)
		traitId = nil
	end
	local log = Expedition.simulate({
		seed = seed,
		departAt = departAt,
		dungeonId = dungeonId,
		members = snaps,
		dailyTraitId = traitId,
		timeMult = if offline then master.K.offlineTimeMult else nil,
		chestMult = if rare then master.K.rareDungeonChestMult else nil, -- D-152
		noChestBonus = if offline then true else nil, -- 留守番（AFK 報酬）は宝箱を増やす効果を掛けない（D-472）
		bossMult = if attemptRow then attemptRow.bossMult else nil, -- D-374
		travelDistance = if rare then rare.travelDistance else nil, -- 水晶の祠の場所までの道のり（D-399）
		passTravelMult = if rare then nil else Shop.travelMult(state, master), -- 速度2倍はダンジョンへの行き帰りだけ（D-458 ⑥）
	}, master)
	local memberUids = {}
	for _, s in snaps do
		table.insert(memberUids, s.uid)
	end
	return {
		uid = "",
		partyIndex = partyIndex,
		dungeonId = dungeonId,
		seed = seed,
		departAt = departAt,
		returnAt = departAt + log.totalSeconds,
		memberUids = memberUids,
		log = log,
		offline = if offline then true else nil, -- 留守番の探索（D-161）。クエストに数えない・休息ボーナスを使わない
		dailyTraitId = traitId,
		eventSlot = if rare then rare.eventSlot else nil, -- マップイベントへの派遣（D-152）
		chestPile = if rare then rare.pileKey elseif tutorialAttempt then master.tutorial.dungeon.chestPile else nil, -- 宝箱の山（レアダンジョンは special:rare:<相当>：D-171。洞窟は古い墓地：D-373 ④）
		tutorial = tutorialAttempt, -- チュートリアルの冒険の回（何にも数えない：D-373 ⑤。Expedition.isTutorial）
	}
end

local function commitExpedition(state: any, e: any): any
	e.uid = newUid(state, "ex")
	state.expeditions[e.uid] = e
	bump(state, "expeditions")
	-- 最後の行き先（「同じ所へ再出発」の行き先：D-228）。マップイベントへの派遣は書かない
	-- 大型ダンジョンも書かない（留守番の行き先にしない：D-443 ③）
	if e.eventSlot == nil and e.raidDamage == nil and e.great == nil and not Expedition.isTutorial(e) then
		local party = state.parties[e.partyIndex]
		if party then
			party.lastDungeonId = e.dungeonId
		end
	end
	if e.offline then
		bump(state, "offlineExpeditions")
	end
	if Expedition.isTutorial(e) then
		Tutorial.onDispatch(state, e.tutorial)
	end
	return e
end

-- 派遣（D-026）。departAt を指定できる（自動再派遣は帰還時刻から出発する）。派遣費は廃止（D-163）
local function dispatch(state: any, partyIndex: number, dungeonId: string, departAt: number, master: any): any
	return commitExpedition(state, planExpedition(state, partyIndex, dungeonId, departAt, master, false))
end

-- 大型ダンジョンへ出発する（D-441）。1層目を計算し、層を抜けるとキャンプで止まる
local function dispatchGreat(state: any, partyIndex: number, dungeonId: string, departAt: number, master: any): any
	local _, seed = takeRng(state)
	local snaps = Party.snapshots(state, partyIndex, master)
	local memberUids = {}
	for _, s in snaps do
		table.insert(memberUids, s.uid)
	end
	local e = {
		uid = "",
		partyIndex = partyIndex,
		dungeonId = dungeonId,
		seed = seed,
		departAt = departAt,
		returnAt = departAt,
		memberUids = memberUids,
	}
	GreatDungeon.depart(e, snaps, seed, departAt, master, Shop.travelMult(state, master)) -- D-458 ⑥
	return commitExpedition(state, e)
end

-- 自動再派遣できない理由（できるなら nil）。派遣費の不足による停止は D-163 で削除
local function autoRepeatBlocker(state: any): string?
	if Inventory.warehouseFree(state) <= 0 then
		return "WAREHOUSE_FULL"
	end
	return nil
end

-- 帰還の獲得をパーティに積む（D-287・D-302）。オンライン中の帰還だけ。自動再派遣の間は積み続け、
-- プレイヤーがギルドで待つパーティの宝箱の吹き出しを押して開ける（ClaimHaul）まで残す。
-- ゴールドは帰還のときに入れ、見せるための記録として足す。宝箱は宝箱の山へ入れずに、ここで持つ（山ごと・ランクごとの数）。
-- ランクはクライアントへ送らない（Protocol.view が山ごとの数に直す：D-087）
local function addHaul(state: any, e: any, gold: number, chests: { any }, pileKey: string)
	local p = state.parties[e.partyIndex]
	if p == nil then
		return
	end
	local h = p.haul or { runs = 0, gold = 0, chests = {}, dungeonId = e.dungeonId }
	h.runs += 1
	h.gold += gold
	h.dungeonId = e.dungeonId
	for _, c in chests do
		local byRank = h.chests[pileKey] or {}
		-- 抜けのない配列にする（1 から 0 で埋める）。抜けがあると Roblox の保存でランクが文字の鍵になり、
		-- 読み込み直したあとに開けなくなっていた（Migration.migrate でも直す）
		for r = 1, c.rank - 1 do
			if byRank[r] == nil then
				byRank[r] = 0
			end
		end
		byRank[c.rank] = (byRank[c.rank] or 0) + (c.n or 1)
		h.chests[pileKey] = byRank
	end
	p.haul = h
end

-- 帰還の獲得に、直接入れたアイテム（初回踏破・レアドロップの手鏡・ロケット：D-329）を見せるための記録として足す。
-- アイテムは Inventory.gainItem で入れ済み。ClaimHaul・haulToInbox ではアイテムを動かさず、記録ごと消す
local function addHaulItems(state: any, e: any, items: { [string]: number })
	local p = state.parties[e.partyIndex]
	if p == nil then
		return
	end
	local h = p.haul or { runs = 0, gold = 0, chests = {}, dungeonId = e.dungeonId }
	h.items = h.items or {}
	for itemId, n in items do
		h.items[itemId] = (h.items[itemId] or 0) + n
	end
	p.haul = h
end

-- 開けないまま次の冒険へ出たら、持っていた宝箱は受け取り箱へ（失わない：D-302）。記録は消す
local function haulToInbox(state: any, partyIndex: number, now: number, master: any, events: { any })
	local p = state.parties[partyIndex]
	local h = p and p.haul
	if h == nil then
		return
	end
	p.haul = nil
	local list = {}
	local keys = {}
	for pileKey in h.chests or {} do
		table.insert(keys, pileKey)
	end
	table.sort(keys)
	for _, pileKey in keys do
		for rank = 1, master.rarityCount do
			local byRank = h.chests[pileKey]
			local c = byRank[rank] or byRank[tostring(rank)] -- 保存で文字の鍵になった古い記録も拾う
			if c and c > 0 then
				table.insert(list, { pileKey = pileKey, rank = rank, count = c })
			end
		end
	end
	if #list == 0 then
		return
	end
	for _, c in list do
		c.exact = true -- もう1箱＝装備1つの数なので、受け取り箱で格ごとの数に増やさない
	end
	local entry = Inbox.push(state, "expedition", now, { chests = list }, function(): Rng.Rng
		error("haulToInbox: ランクの決まった宝箱しか入れない")
	end, master)
	table.insert(events, { type = "HaulToInbox", at = now, partyIndex = partyIndex, inboxUid = entry.uid })
end

-- 帰還処理：報酬を状態に反映する。online はオンライン中の時間経過での帰還（帰還の獲得を積む：D-287）
local function collect(state: any, e: any, master: any, events: { any }, online: boolean?)
	if e.merchant then
		-- 商人からの帰還（D-274）：買った品はその場で倉庫に入れた。ここでは帰るだけ
		state.expeditions[e.uid] = nil
		bump(state, "merchantReturns")
		table.insert(events, {
			type = "MerchantReturned",
			at = e.returnAt,
			partyIndex = e.partyIndex,
			eventSlot = e.eventSlot,
		})
		return
	end
	if e.smith then
		-- 鍛冶屋からの帰還（D-484）：鍛冶の結果はその場で装備に入れた。ここでは帰るだけ
		state.expeditions[e.uid] = nil
		table.insert(events, {
			type = "SmithReturned",
			at = e.returnAt,
			partyIndex = e.partyIndex,
			eventSlot = e.eventSlot,
		})
		return
	end
	if e.raidDamage then
		-- レイドからの帰還：報酬は到着時に入れた（受け取り箱：D-179）。ここでは帰るだけ
		state.expeditions[e.uid] = nil
		bump(state, "raidReturns")
		table.insert(events, {
			type = "RaidReturned",
			at = e.returnAt,
			partyIndex = e.partyIndex,
			eventSlot = e.eventSlot,
			damage = e.raidDamage,
		})
		return
	end
	local log = e.log
	local r = log.rewards
	local rng = takeRng(state)

	state.gold += r.gold
	-- 売却用アイテム（素材）は常にその場で売る（D-167）
	local itemsSoldGold = 0
	for itemId, c in r.items do
		itemsSoldGold += Inventory.gainItem(state, itemId, c, master, 1 + (r.materialSell or 0)) -- 目利き（D-314）
	end
	-- 宝箱はギルドの宝箱置き場へ（倉庫とは別、上限なし：D-084）。普通の探索の山の鍵は dungeonId（D-166）
	-- レアダンジョンは special:rare:<相当するダンジョン>（D-171, D-185）
	-- オンライン中の帰還の宝箱はパーティが持ち、吹き出しから開ける（右下の Chests には入れない：D-302）。
	-- ただし自動再派遣のパーティは帰るたびに Chests へ入れる（持たせたままだと、受け取るたびに自動再派遣を外す必要があった：D-433）
	local pileKey = e.chestPile or e.dungeonId
	local party = state.parties[e.partyIndex]
	local toPile = not online or (party ~= nil and party.autoRepeat ~= nil)
	if toPile then
		for _, c in r.chests do
			Chest.add(state, pileKey, c.rank, c.n or 1) -- n：v29 までの古い記録の1箱（格ごとの数の箱にする：Migration v29 → v30）
		end
	end

	-- 経験値（D-041：生存者で等分済み。個人倍率はここで掛ける）。順序を固定するため隊列順に処理
	-- 日替わりの expMult は expBonusCap の外で掛ける（D-173）。留守番の探索は経験値を得ない（D-280）
	local outerMult = DailyTrait.expMult(e.dailyTraitId, master)
	local levelUps = {}
	for _, uid in e.memberUids do
		local amount = if e.offline then nil else r.exp[uid]
		local adv = state.adventurers[uid]
		if amount and amount > 0 and adv then
			local from = adv.level
			local levels = Growth.addExp(adv, amount, rng, master, state.equipment, outerMult)
			if #levels > 0 then
				table.insert(levelUps, { uid = uid, level = adv.level, from = from })
			end
		end
	end

	-- 初回踏破（Q-017。ギルド経験値は D-325 で廃止。初回踏破で拡張が開く）
	local firstClear = false
	local tutorialRun = Expedition.isTutorial(e)
	if tutorialRun then
		-- チュートリアルの冒険は初回踏破・踏破の記録に数えない（D-373 ⑤）。章を進める
		Tutorial.onReturn(state, log.result)
	elseif log.result == "clear" and not state.clearedDungeons[e.dungeonId] then
		firstClear = true
		state.clearedDungeons[e.dungeonId] = true
	end
	if not tutorialRun and log.result == "clear" then
		Requirement.bump(state, "clears") -- 踏破の回数の累計（D-414。拡張の条件）
	end

	if online and not toPile then
		addHaul(state, e, r.gold + itemsSoldGold, r.chests, pileKey)
	end
	state.expeditions[e.uid] = nil
	bump(state, if tutorialRun then "tutorialRuns" elseif log.result == "clear" then "clears" else "retreats")
	bump(state, "chestsGained", #r.chests)
	if state.stats.firstReturnAt == nil then
		state.stats.firstReturnAt = e.returnAt
	end
	-- お気に入りを聞く時（初日の慣れてきたころ）を数える（D-462）
	if online and not tutorialRun then
		Engage.onReturn(state, master)
	end

	table.insert(events, {
		type = "ExpeditionReturned",
		at = e.returnAt,
		partyIndex = e.partyIndex,
		dungeonId = e.dungeonId,
		result = log.result,
		retreatReason = log.retreatReason,
		reachedFloor = log.reachedFloor,
		chests = #r.chests,
		gold = r.gold,
		items = r.items,
		itemsSoldGold = itemsSoldGold,
		offline = e.offline,
		interrupted = e.interrupted, -- 途中ログインで戻った（D-186）
		dailyTraitId = e.dailyTraitId,
		eventSlot = e.eventSlot, -- レアダンジョンからの帰還（D-152）
		pileKey = if e.chestPile then e.chestPile else nil,
		tutorial = e.tutorial, -- チュートリアルの冒険の回（D-372）
		great = log.great, -- 大型ダンジョンの帰還（層・理由・袋を失ったか：D-442）
	})
	for _, lu in levelUps do
		-- from は上がる前のレベル（帰還のレベルアップの演出で数え上げる：D-337）
		table.insert(events, { type = "LevelUp", at = e.returnAt, uid = lu.uid, level = lu.level, from = lu.from })
	end
	-- レアダンジョンのレアドロップ（D-329 → D-413）：帰還で行ごとに chance で1個（手鏡・ロケット）。
	--   1日（Calendar の日）に行ごとに dailyCap 個まで。探索の seed から別の乱数を作る（帰還の乱数の並びを変えない）
	if e.eventSlot then
		local day = Calendar.dayIndex(e.returnAt)
		local rec = state.rareDrop
		if rec == nil or rec.day ~= day then
			rec = { day = day, counts = {} }
			state.rareDrop = rec
		end
		local dropRng = Rng.new(Rng.derive(e.seed, RARE_DROP_STREAM))
		for _, rm in master.K.rareDungeonDrops do
			local got = rec.counts[rm.itemId] or 0
			if dropRng:chance(rm.chance) and got < rm.dailyCap then
				rec.counts[rm.itemId] = got + 1
				Inventory.gainItem(state, rm.itemId, 1, master)
				if online and not toPile then
					addHaulItems(state, e, { [rm.itemId] = 1 }) -- 帰還の獲得の画面に出す
				end
				table.insert(
					events,
					{ type = "RareDrop", at = e.returnAt, itemId = rm.itemId, count = 1, eventSlot = e.eventSlot }
				)
			end
		end
	end
	-- 2回目の踏破で開く大型ダンジョン（D-456）：初回踏破のあと、もう一度踏破したとき
	--   初回踏破で次の普通のダンジョンも開く所は、見せ場が同時に重ならないよう1回ずらす
	if not firstClear and not tutorialRun and log.result == "clear" then
		for _, d in master.greatDungeonList do
			if d.unlockAfterClear == e.dungeonId and d.unlockClears == 2 and not state.unlockedDungeons[d.id] then
				state.unlockedDungeons[d.id] = true
				table.insert(events, { type = "DungeonUnlocked", at = e.returnAt, dungeonId = d.id })
			end
		end
	end
	if firstClear then
		-- 初回踏破の報酬（D-329）：手鏡・ロケット。受け取り箱を通さず、ここで直接入れる
		local fcItems = master.K.firstClearRewards.items or {}
		for itemId, n in fcItems do -- 乱数を使わないので順は問わない
			Inventory.gainItem(state, itemId, n, master)
		end
		if online and not toPile then
			addHaulItems(state, e, fcItems) -- 帰還の獲得の画面に出す
		end
		ChestFx.markEvent(state) -- 別の世界の演出は、踏破の直後には出さない（D-522）
		table.insert(events, { type = "FirstClear", at = e.returnAt, dungeonId = e.dungeonId, items = fcItems })
		-- ユニークキャラの初回踏破報酬（02章 §2、企画書§16.7）。所属枠を超えても加入する
		for _, u in master.raw.Uniques do
			if u.acquire == "firstClear:" .. e.dungeonId then
				local owned = false
				for _, a in state.adventurers do
					owned = owned or a.uniqueId == u.id
				end
				if not owned then
					local uid = newUid(state, "adv")
					local cand = {
						uniqueId = u.id,
						name = u.name,
						gender = u.gender,
						appearanceId = u.appearanceId,
						jobId = u.jobId,
						giftIds = u.giftIds,
					}
					state.adventurers[uid] = Hiring.newAdventurer(uid, cand, u.baseStats, e.returnAt, master)
					table.insert(events, { type = "UniqueJoined", at = e.returnAt, uid = uid, uniqueId = u.id })
				end
			end
		end
		for _, list in { master.dungeonList, master.greatDungeonList } do
			for _, d in list do
				if
					d.unlockAfterClear == e.dungeonId
					and (d.unlockClears or 1) == 1
					and not state.unlockedDungeons[d.id]
				then
					state.unlockedDungeons[d.id] = true
					table.insert(events, { type = "DungeonUnlocked", at = e.returnAt, dungeonId = d.id })
				end
			end
		end
		-- 大型ダンジョンの初回走破のレリック（D-444）：袋とは別に直接倉庫へ入れる
		local relic = master.relicsByDungeon[e.dungeonId]
		if relic then
			state.relicsOwned = state.relicsOwned or {}
			if not state.relicsOwned[relic.id] then
				state.relicsOwned[relic.id] = true
				local item = Inventory.newEquipment(state, {
					baseId = relic.baseId,
					rarity = relic.rarity,
					grade = relic.grade,
					itemLevel = relic.itemLevel,
					relicId = relic.id,
				})
				item.locked = true -- 手に入れた時点で保護する（売らない・解体しない。外すのはプレイヤー：D-444）
				table.insert(events, {
					type = "RelicObtained",
					at = e.returnAt,
					dungeonId = e.dungeonId,
					relicId = relic.id,
					uid = item.uid,
				})
			end
		end
	end
end

-- 時間経過（05章 §3） ------------------------------------------------------

-- 帰還時刻が ctx.now 以前で最も早い探索（同時刻は uid の数値順）
local function nextReturn(state: any, now: number): any?
	local nextE = nil
	for _, e in state.expeditions do
		-- 大型ダンジョンは帰り道に入ってから（層の中・キャンプは greatTick で進める：D-441）
		if e.returnAt <= now and (e.great == nil or e.great.phase == "returning") then
			if
				nextE == nil
				or e.returnAt < nextE.returnAt
				or (
					e.returnAt == nextE.returnAt
					and tonumber(string.sub(e.uid, 4)) < tonumber(string.sub(nextE.uid, 4))
				)
			then
				nextE = e
			end
		end
	end
	return nextE
end

-- レイドの到着（D-152, D-179）：到着時刻が ctx.now 以前でまだ入れていないダメージを、到着の早い順に入れる
-- 結果は出発時に決まっているので、オンラインでも留守の計算でも同じに入れる
-- レイドの受け取り待ちの宝箱を受け取り箱へ移す（ウィンドウを閉じた・受け取らずにゲームを離れた：D-356）。移した件の uid の配列
local function raidPendingToInbox(state: any, now: number, master: any): { string }
	local p = state.raidPending
	local uids = {}
	if p == nil then
		return uids
	end
	state.raidPending = nil
	if p.chests then -- 届いたときに決めた箱（D-479）は1件にまとめて入れる
		table.insert(uids, Inbox.push(state, "raid", now, { chests = p.chests }, rngTaker(state), master).uid)
		return uids
	end
	local take = rngTaker(state)
	for _ = 1, p.count do
		local entry = Inbox.push(state, "raid", now, Raid.chestSpec(p.rank or 1, 1, master), take, master)
		table.insert(uids, entry.uid)
	end
	return uids
end

local function raidArrivals(state: any, now: number, master: any, events: { any }, online: boolean?)
	local list = {}
	for _, e in state.expeditions do
		if e.raidDamage and not e.raidArrived and Raid.hitAt(e) <= now then -- 戦闘を流し終わった時刻（D-423）
			table.insert(list, e)
		end
	end
	table.sort(list, function(x, y)
		local hx, hy = Raid.hitAt(x), Raid.hitAt(y)
		if hx ~= hy then
			return hx < hy
		end
		return tonumber(string.sub(x.uid, 4)) < tonumber(string.sub(y.uid, 4))
	end)
	local take = rngTaker(state)
	for _, e in list do
		e.raidArrived = true
		Raid.arrive(state, e, take, master, events, online)
	end
end

-- 大型ダンジョンを now まで進める（D-441〜D-443）。層を抜けたらキャンプ、全滅・走破・打ち切りなら帰り道、
-- キャンプの上限を過ぎたら自動で撤退。logoutAt があれば留守番：キャンプのパーティはその時刻に撤退し、
-- 層の途中のパーティは層を最後まで計算して、生き残ればキャンプで待たずに撤退する（D-443 ②）
local function greatTick(state: any, now: number, master: any, events: { any }, logoutAt: number?)
	while true do
		local nextE, nextAt = nil, math.huge
		for _, e in state.expeditions do
			local at = GreatDungeon.nextTickAt(e)
			if e.great and e.great.phase == "camp" and logoutAt then
				at = math.min(at or math.huge, math.max(logoutAt, e.great.layerEndAt))
			end
			if at and at <= now then
				if
					at < nextAt
					or (at == nextAt and nextE and tonumber(string.sub(e.uid, 4)) < tonumber(string.sub(nextE.uid, 4)))
				then
					nextE, nextAt = e, at
				end
			end
		end
		if nextE == nil then
			return
		end
		local g = nextE.great
		if g.phase == "layer" then
			local next = GreatDungeon.finishLayer(nextE, master, logoutAt ~= nil, state)
			if next == "camp" then
				table.insert(events, {
					type = "GreatCamp",
					at = g.layerEndAt,
					partyIndex = nextE.partyIndex,
					dungeonId = nextE.dungeonId,
					layer = g.layer,
					layers = g.layers,
					campUntil = g.campUntil,
				})
			else
				table.insert(events, {
					type = "GreatReturning",
					at = g.returnStartAt,
					partyIndex = nextE.partyIndex,
					dungeonId = nextE.dungeonId,
					layer = g.layer,
					outcome = g.outcome,
					returnAt = nextE.returnAt,
				})
			end
		else
			-- キャンプ：上限を過ぎた（camp_timeout）か、ログアウトした（logout）
			local reason = if nextAt >= g.campUntil then "camp_timeout" else "logout"
			GreatDungeon.startReturn(nextE, nextAt, reason, master)
			table.insert(events, {
				type = "GreatReturning",
				at = nextAt,
				partyIndex = nextE.partyIndex,
				dungeonId = nextE.dungeonId,
				layer = g.layer,
				outcome = reason,
				returnAt = nextE.returnAt,
			})
		end
	end
end

-- 留守の始まり（06章 §13、D-193）＝ max(lastSavedAt, lastAdvancedAt)。lastSavedAt はサーバーが保存のときに書く（M7b-5）。
-- オンラインで進めた時間を留守として重ねて数えないよう、最後の advance の時刻より前にはしない。
-- サーバーが落ちて失われた進み具合（最後の定期保存から落ちるまで）は、次のログインで留守として計算される（D-193）
function Game.offlineStart(state: any): number
	return math.max(state.lastSavedAt or state.lastAdvancedAt, state.lastAdvancedAt)
end

-- オンライン（ctx.online == true）：帰還 → 自動再派遣を ctx.now に追いつくまで
-- 帰還・自動再派遣のあとで、日・週の切り替え（クエストの入れ替え・ログインボーナスの前進）とプレイ時間（05章 §3-4）
local function advanceOnline(state: any, ctx: Ctx, events: { any })
	local master = ctx.master
	local t0 = state.lastAdvancedAt
	local take = rngTaker(state)
	raidArrivals(state, ctx.now, master, events, true)
	greatTick(state, ctx.now, master, events)
	while true do
		local nextE = nextReturn(state, ctx.now)
		if nextE == nil then
			break
		end
		collect(state, nextE, master, events, true)
		-- クエストの「踏破」はオンライン中の帰還で数える（留守番の探索は数えない：D-153, D-161）
		-- レアダンジョンの踏破は数え、レイドは数えない（D-191）
		if
			nextE.log.result == "clear"
			and not nextE.offline
			and not nextE.raidDamage
			and not Expedition.isTutorial(nextE)
		then
			Quest.count(state, "clears", 1, nextE.returnAt, master, take, events)
		end

		local party = state.parties[nextE.partyIndex]
		if party and party.autoRepeat then
			local blocker = autoRepeatBlocker(state)
			if blocker then
				party.autoRepeat = nil
				table.insert(
					events,
					{ type = "AutoRepeatStopped", at = nextE.returnAt, partyIndex = nextE.partyIndex, reason = blocker }
				)
			elseif state.unlockedDungeons[party.autoRepeat.dungeonId] then
				local e2 = dispatch(state, nextE.partyIndex, party.autoRepeat.dungeonId, nextE.returnAt, master)
				table.insert(events, {
					type = "AutoDispatched",
					at = nextE.returnAt,
					partyIndex = nextE.partyIndex,
					dungeonId = e2.dungeonId,
					returnAt = e2.returnAt,
				})
				-- オンライン中の自動再派遣も「探索の回数」に数える（D-179）
				Quest.count(state, "expeditions", 1, nextE.returnAt, master, take, events)
			end
		end
	end
	Quest.refresh(state, ctx.now, master, take) -- D-153：日・週が変わったら入れ替える（引き直しなし）。受け取り残しは破棄（D-356）
	Login.advance(state, ctx.now, master, events) -- D-155・D-356：その日の最初のオンラインの advance で受け取れることを知らせる
	-- プレイ時間：前回の advance からのオンラインの経過秒を足す（D-154。留守番の時間は数えない）。届いた段は画面で受け取る（D-356）
	Playtime.advance(state, t0, ctx.now, master, events, rngTaker(state))
	ChestFx.addPlayed(state, ctx.now - t0) -- 別の世界の演出の初出しの時計（D-522）
	-- フレンドの宝箱：同じサーバーにフレンドがいる間だけ時計を進める（D-430。人数はサーバーが数えて ctx.friendCount）
	Friend.advance(state, t0, ctx.now, ctx.friendCount or 0, master, events)
end

-- 留守番の行き先（D-433）：どのパーティも、最後に探索したダンジョンに自動再派遣を付けていた前提で留守番の探索を続ける。
-- 自動再派遣を付けていればその行き先、なければ最後の行き先（lastDungeonId）。一度も出ていない・空のパーティ・
-- 解放していない行き先・チュートリアル中（留守番は教えない：D-372 ④）は出さない（nil）
local function offlineDest(state: any, party: any, master: any): string?
	if party == nil or Party.isEmpty(party) or Tutorial.active(state) then
		return nil
	end
	local id = if party.autoRepeat then party.autoRepeat.dungeonId else party.lastDungeonId
	if id == nil or not state.unlockedDungeons[id] or master.dungeons[id] == nil or Tutorial.isCave(id, master) then
		return nil
	end
	return id
end

-- 留守番の探索に出す（出せたら true）。留守番の枠（offlineMaxSeconds）を越える探索は出さず、乱数も使わなかったことにする
local function offlineDispatch(
	state: any,
	partyIndex: number,
	dungeonId: string,
	departAt: number,
	finish: number,
	master: any,
	events: { any }
): boolean
	local counter = state.rngCounter
	local plan = planExpedition(state, partyIndex, dungeonId, departAt, master, true)
	if plan.returnAt > finish then
		state.rngCounter = counter
		return false
	end
	local e2 = commitExpedition(state, plan)
	table.insert(events, {
		type = "AutoDispatched",
		at = departAt,
		partyIndex = partyIndex,
		dungeonId = e2.dungeonId,
		returnAt = e2.returnAt,
		offline = true,
	})
	return true
end

-- 留守番（ctx.online == false。ログイン時の留守の計算：05章 §3、06章 §13・§14、D-161, D-172, D-433）
local function advanceOffline(state: any, ctx: Ctx, events: { any })
	local master = ctx.master
	local K = master.K
	local start = Game.offlineStart(state)
	local finish = start + K.offlineMaxSeconds -- 4時間までに最後の探索を帰還させる（D-472）
	-- ログアウトの前に出発したレイドのダメージは入れる（結果は出発時に決まる：D-152）。留守中は新しく参加しない（D-161）
	-- 受け取らずにゲームを離れたレイドの報酬（受け取り待ち）は受け取り箱へ（D-356）
	raidPendingToInbox(state, ctx.now, master)
	raidArrivals(state, ctx.now, master, events, false)
	-- 商人のところのパーティは、ログアウトの時刻（まだ着いていなければ着いた時刻）に帰り始める（D-274）
	for _, e in state.expeditions do
		if (e.merchant or e.smith) and e.leaveAt == nil then
			Merchant.leave(e, start, K)
		end
	end
	-- 大型ダンジョン（D-443 ②）：キャンプのパーティはログアウトの時刻に撤退、層の途中は層の終わりに撤退
	greatTick(state, ctx.now, master, events, start)

	-- ログアウトのときギルドで待っていたパーティも、留守の始まりに最後の行き先へ留守番に出る（D-433）。番号の順
	local busy: { [number]: boolean } = {}
	for _, e in state.expeditions do
		busy[e.partyIndex] = true
	end
	local idle = {}
	for _, party in state.parties do
		if not busy[party.index] then
			table.insert(idle, party)
		end
	end
	table.sort(idle, function(x, y)
		return x.index < y.index
	end)
	for _, party in idle do
		local dest = offlineDest(state, party, master)
		if dest and start < ctx.now then
			offlineDispatch(state, party.index, dest, start, finish, master, events)
		end
	end

	while true do
		local nextE = nextReturn(state, ctx.now)
		if nextE == nil then
			break
		end
		collect(state, nextE, master, events)
		-- 留守番の探索を続ける（自動再派遣の有無によらない：D-433）。倉庫がいっぱいでも止めない（D-172）
		local dest = offlineDest(state, state.parties[nextE.partyIndex], master)
		if dest then
			offlineDispatch(state, nextE.partyIndex, dest, nextE.returnAt, finish, master, events)
		end
	end

	-- 留守番の終わり（4時間）より前にログインしたら、帰っていない留守番の探索はログインの時点で帰還させる（D-172）。全員ギルドで待機
	-- 持ち帰るのはその時点までに進んだフロアの分だけ（その時点で撤退したのと同じ：D-186）
	local pending = {}
	for _, e in state.expeditions do
		if e.offline then
			table.insert(pending, e)
		end
	end
	table.sort(pending, function(x, y)
		return tonumber(string.sub(x.uid, 4)) < tonumber(string.sub(y.uid, 4))
	end)
	for _, e in pending do
		local part = Expedition.rewardsAt(e.log, ctx.now - e.departAt, K)
		local log = table.clone(e.log)
		log.result = part.result
		log.retreatReason = part.retreatReason
		log.reachedFloor = part.reachedFloor
		log.rewards = part.rewards
		e.log = log
		e.returnAt = ctx.now
		e.interrupted = if part.interrupted then true else nil
		collect(state, e, master, events)
	end
	state.stats.offlineSecondsTotal = (state.stats.offlineSecondsTotal or 0) + math.max(0, ctx.now - start)
end

function Game.advance(state: any, ctx: Ctx): { any }
	local events = {}
	if ctx.online then
		advanceOnline(state, ctx, events)
	else
		advanceOffline(state, ctx, events)
	end
	-- 雇う章の行き止まりの救済（D-435）。もう止まっているセーブも、次に入ったときに進めるようになる
	local topUp = Tutorial.rescueHireGold(state, ctx.master)
	if topUp > 0 then
		table.insert(events, { type = "TutorialGoldTopUp", at = ctx.now, gold = topUp })
	end
	Smith.unlock(state, ctx.now, ctx.master, events) -- 伝説の鍛冶屋の解放（D-484）
	state.lastAdvancedAt = math.max(state.lastAdvancedAt, ctx.now)
	return events
end

-- コマンド ---------------------------------------------------------------

local handlers: { [string]: (any, any, Ctx) -> Result } = {}

handlers.SetPartySlot = function(state, cmd, ctx)
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	if cmd.slot < 1 or cmd.slot > Party.SIZE then
		return fail("INVALID_SLOT")
	end
	if Party.isBusy(state, cmd.partyIndex) then
		return fail("PARTY_BUSY")
	end
	local uid = cmd.adventurerUid
	if uid == nil or uid == Party.EMPTY then
		p.slots[cmd.slot] = Party.EMPTY
		Party.fixLeader(state, cmd.partyIndex)
		return { ok = true, events = {} }
	end
	if not state.adventurers[uid] then
		return fail("ADVENTURER_NOT_FOUND")
	end
	local otherParty, otherSlot = Party.find(state, uid)
	if otherParty and otherParty ~= cmd.partyIndex then
		return fail("ADVENTURER_IN_OTHER_PARTY")
	end
	if otherParty == cmd.partyIndex and otherSlot then
		-- 同じパーティ内なら入れ替え
		p.slots[otherSlot] = p.slots[cmd.slot]
	end
	p.slots[cmd.slot] = uid
	Party.fixLeader(state, cmd.partyIndex)
	local _ = ctx
	return { ok = true, events = {} }
end

-- ほかのパーティの人を入れる（D-463 ①）。押し出された人はその人の元の隊列へ。両方のパーティが待機中のときだけ
handlers.SwapPartyMember = function(state, cmd, _ctx)
	local err = Formation.swap(state, cmd.partyIndex, cmd.slot, cmd.adventurerUid)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

-- おまかせ編成（D-463 ②）。このパーティの人と控えの人から強い順に4人を選んで並べ、自動装備する
handlers.FormBestParty = function(state, cmd, ctx)
	if state.parties[cmd.partyIndex] == nil then
		return fail("PARTY_NOT_FOUND")
	end
	if Party.isBusy(state, cmd.partyIndex) then
		return fail("PARTY_BUSY")
	end
	local slots = Formation.preview(state, cmd.partyIndex, ctx.master)
	if slots == nil then
		return fail("NOTHING_TO_CHANGE")
	end
	state.parties[cmd.partyIndex].slots = slots
	Party.fixLeader(state, cmd.partyIndex)
	local n = AutoEquip.apply(state, AutoEquip.plan(state, cmd.partyIndex, ctx.master), ctx.master)
	return {
		ok = true,
		events = { { type = "PartyFormed", at = ctx.now, partyIndex = cmd.partyIndex, changes = n } },
	}
end

-- パーティのリーダーを決める（D-271 ①）。役割はアイコンと名前だけなので、探索中でも変えられる
handlers.SetPartyLeader = function(state, cmd, _ctx)
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	if table.find(p.slots, cmd.adventurerUid) == nil or state.adventurers[cmd.adventurerUid] == nil then
		return fail("ADVENTURER_NOT_IN_PARTY")
	end
	p.leaderUid = cmd.adventurerUid
	return { ok = true, events = {} }
end

handlers.Equip = function(state, cmd, ctx)
	local adv = state.adventurers[cmd.adventurerUid]
	local item = state.equipment[cmd.equipmentUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	if not item then
		return fail("ITEM_NOT_FOUND")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	if item.equippedBy and Party.isAdventurerBusy(state, item.equippedBy) then
		return fail("ITEM_HOLDER_ON_EXPEDITION") -- 品を装備している別の冒険者が探索中
	end
	local err = Inventory.equip(state, adv, item, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

handlers.Unequip = function(state, cmd, _ctx)
	local adv = state.adventurers[cmd.adventurerUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	local err = Inventory.unequip(state, adv, cmd.slot)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

handlers.Dispatch = function(state, cmd, ctx)
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	if Party.isBusy(state, cmd.partyIndex) then
		return fail("PARTY_BUSY")
	end
	if state.rebirthSession and table.find(p.slots, state.rebirthSession.adventurerUid) then
		return fail("ADVENTURER_IN_REBIRTH")
	end
	if not ctx.master.dungeons[cmd.dungeonId] then
		return fail("DUNGEON_NOT_FOUND")
	end
	local cave = Tutorial.isCave(cmd.dungeonId, ctx.master)
	if not cave and not state.unlockedDungeons[cmd.dungeonId] then
		return fail("DUNGEON_LOCKED")
	end
	if Party.isEmpty(p) then
		return fail("PARTY_EMPTY")
	end
	-- チュートリアル中は洞窟だけ・済んだら洞窟へは出られない・その回の人数（D-375 ①）
	local tutorialErr = Tutorial.dispatchError(state, Party.memberCount(p), cmd.dungeonId, ctx.master)
	if tutorialErr then
		return fail(tutorialErr)
	end
	local great = GreatDungeon.isGreat(cmd.dungeonId, ctx.master)
	if great and GreatDungeon.runIn(state, cmd.dungeonId) then
		return fail("GREAT_OCCUPIED") -- 1つの大型に1パーティまで（D-441 ⑦）
	end
	local pre: { any } = {}
	haulToInbox(state, cmd.partyIndex, ctx.now, ctx.master, pre) -- 開けないまま出たら受け取り箱へ（D-302）
	local e = if great
		then dispatchGreat(state, cmd.partyIndex, cmd.dungeonId, ctx.now, ctx.master)
		else dispatch(state, cmd.partyIndex, cmd.dungeonId, ctx.now, ctx.master)
	local events: { any } = {
		{
			type = "Dispatched",
			at = ctx.now,
			partyIndex = cmd.partyIndex,
			dungeonId = cmd.dungeonId,
			returnAt = e.returnAt,
		},
	}
	if not Expedition.isTutorial(e) then -- チュートリアルの冒険はクエストに数えない（D-373 ⑤）
		Quest.count(state, "expeditions", 1, ctx.now, ctx.master, rngTaker(state), events) -- D-179：オンライン中の出発
	end
	for _, ev in pre do
		table.insert(events, ev)
	end
	return { ok = true, events = events }
end

handlers.SetAutoRepeat = function(state, cmd, ctx)
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	if cmd.dungeonId == nil then
		p.autoRepeat = nil
	else
		if not ctx.master.dungeons[cmd.dungeonId] then
			return fail("DUNGEON_NOT_FOUND")
		end
		if Tutorial.active(state) then
			return fail("TUTORIAL_ACTIVE") -- 留守番・自動再派遣は教えない・使わない（D-372 ④）
		end
		if not state.unlockedDungeons[cmd.dungeonId] then
			return fail("DUNGEON_LOCKED") -- 洞窟は解放の表に入らない（D-373）
		end
		if GreatDungeon.isGreat(cmd.dungeonId, ctx.master) then
			return fail("GREAT_NO_REPEAT") -- 大型ダンジョンは自動再派遣しない（D-443 ③）
		end
		p.autoRepeat = { dungeonId = cmd.dungeonId }
	end
	return { ok = true, events = {} }
end

handlers.OpenChests = function(state, cmd, ctx)
	-- D-087：プレイヤーに見えるのは「どの宝箱の山が何個」だけ。レアリティは開けるまで分からない
	-- D-089, D-166：まとめ開き。指定した宝箱の山から最大 count 個（省略時 chestBatchOpen）を、残り数で重み付けして1つずつ引く
	local master = ctx.master
	local pileKey = cmd.pileKey
	-- 中身の表（普通の山・特別な宝箱・レアダンジョンの山：D-166, D-171）
	local source = if type(pileKey) == "string" then Chest.pileSource(pileKey, state, master) else nil
	if not source then
		return fail("PILE_NOT_FOUND")
	end
	if cmd.count ~= nil and (type(cmd.count) ~= "number" or cmd.count < 1 or cmd.count ~= math.floor(cmd.count)) then
		return fail("INVALID_COUNT")
	end
	local available = Chest.pileTotal(state, pileKey)
	if available == 0 then
		return fail("NO_CHEST")
	end
	local n = math.min(cmd.count or master.K.chestBatchOpen, available)
	local perChest = Chest.maxEquipmentPerChest(master)
	-- 開封の束（D-350）：結果の画面で自動売却の線を動かしたとき、この束の品を振り分け直す。
	-- 結果の画面は、1回の開封の最初の山で newBatch = true、続く山で false を付ける。
	-- 付けないコマンド（自動プレイなど）は毎回新しい束にする（束が溜まり続けないように）
	if cmd.newBatch ~= false or state.chestBatch == nil then
		AutoSell.beginBatch(state)
	end
	local pickRng = takeRng(state)
	-- 開封演出の基準点（D-317・D-364）。開け始めに1回だけ出す
	local fx = ChestFx.context(state, source, master)
	local normal, special = {}, {}
	local results = {} -- 開けた順の箱（段は最後にまとめて決める：D-364）
	local worldRes: any, worldUid: string? = nil, nil -- 別の世界の演出の初出しの箱と品
	local opened = 0
	local stoppedBy = nil
	for _ = 1, n do
		if Inventory.warehouseFree(state) < perChest then
			stoppedBy = "WAREHOUSE_FULL" -- 途中で倉庫がいっぱいになった
			break
		end
		local rank = Chest.draw(state, pileKey, pickRng)
		Chest.add(state, pileKey, rank, -1)
		local res = Chest.open(state, { pileKey = pileKey, rank = rank }, takeRng(state), master, fx.baselines)
		-- 初めて開ける宝箱は、中身をパーティの誰かが強くなる装備に差し替える（D-246 ①。宝箱1つ＝装備1つなので足さずに替える。自動売却しない）
		local first: any = nil
		if opened == 0 and state.stats.firstChestOpenedAt == nil then
			first = Chest.firstUpgrade(state, source.dungeon, takeRng(state), master)
		end
		-- 別の世界の演出の初出しなら、最初の1箱を誰かがはっきり強くなる武器に差し替える（ChestFxWorlds。自動売却しない）
		local worldItem: any = nil
		if opened == 0 and first == nil then
			if ChestFx.pendingWorld(state, master) then
				worldItem = Chest.worldItem(state, source, fx.baselines, takeRng(state), master)
			end
		end
		local swap = first or worldItem
		if swap then
			for _, uid in res.equipmentUids do
				state.equipment[uid] = nil
			end
			res.equipmentUids = {}
		end
		-- 自動売却（06章 §17b、D-167・D-504）：戦力が線以下の品を売る。品は開封の束に記録する
		local kept, sold, soldGold = AutoSell.apply(state, res.equipmentUids, master)
		res.equipmentUids = kept
		res.autoSold = sold
		res.autoSoldGold = soldGold
		if first then
			table.insert(res.equipmentUids, first.uid)
			res.firstUpgrade = first.uid
		elseif worldItem then
			table.insert(res.equipmentUids, worldItem.uid)
			worldRes, worldUid = res, worldItem.uid
		end
		opened += 1
		res.order = opened
		res.fxCounter = state.stats.chestsOpened or 0 -- 演出の台本の乱数の番号（開けた時点の数）
		table.insert(results, res)
		bump(state, "chestsOpened")
	end
	-- D-317・D-364：箱ごとの段を、1回の開封の品をまとめて決める（同じ束で同じ人を何度も強くする品は数えない）
	ChestFx.assign(state, results, fx, master)
	if worldRes then
		-- 別の世界の演出の初出しの箱は、品の倍率にかかわらず最大の段で、この回の最後に明かす
		local top = 0
		for _, res in results do
			top = math.max(top, res.fxMargin or 0)
		end
		worldRes.fxLevel, worldRes.fxUid, worldRes.fxMargin = ChestFx.maxLevel(master.K), worldUid, top + 1
	end
	for _, res in results do
		local level = res.fxLevel
		if res.firstUpgrade and level < ChestFx.SMALL then
			-- 初めての開封の確定の装備（D-246 ①）は少なくとも小で見せる（Equip の誘導があるため）
			level = ChestFx.SMALL
			res.fxLevel, res.fxUid = level, res.firstUpgrade
			res.fxMargin = res.fxMargin or 0
		end
		res.effect = ChestFx.uses3D(level) -- 3D の舞台で明かす（一覧の段は宝箱一覧の GUI だけ：D-363）
		-- 演出の台本（D-321）。専用の乱数で選ぶので、中身の抽選の並びは変わらない
		local fxItem = if res.fxUid then state.equipment[res.fxUid] else nil
		if fxItem then
			res.fxScript = ChestFx.script(
				level,
				fxItem.rarity,
				Inventory.enchantTier(fxItem, master), -- 複数あれば一番上のランク（D-410）
				ChestFx.scriptRng(state.seed, res.fxCounter),
				master
			)
		end
		res.fxCounter = nil
		table.insert(if res.effect then special else normal, res)
	end
	if opened == 0 then
		return fail("WAREHOUSE_FULL")
	end
	if state.stats.firstChestOpenedAt == nil then
		state.stats.firstChestOpenedAt = ctx.now
	end
	-- 表示の順（D-089・D-317）：演出なしをまとめて一覧 → 演出ありを段の低い順、同じ段は段を決めた倍率（D-505）の小さい順に1つずつ（最後が一番派手）
	table.sort(special, ChestFx.revealOrder)
	-- レア演出は最大 chestFxMaxReveal 回（D-340）：一番派手なものから数えて残し、低い順に開ける
	ChestFx.capReveal(special, normal, master.K.chestFxMaxReveal)
	-- 束ごとの語彙（先読み・群予告：D-321）
	local topLevel = 0
	for _, r in special do
		topLevel = math.max(topLevel, r.fxLevel or 0)
	end
	local batchRng = ChestFx.scriptRng(state.seed, -(state.stats.chestsOpened or 0))
	local fxBatch = ChestFx.batchScript(topLevel, batchRng, master)
	-- 別の世界の演出（ChestFxWorlds）：一番派手な箱が最大なら、その1箱だけ。まとめて開けた山（同じ束）でも1回まで
	local best = special[#special]
	if best and best.fxScript and best.fxLevel >= ChestFx.maxLevel(master.K) and not state.chestBatch.world then
		local world, isFirst = ChestFx.takeWorld(state, batchRng, master)
		if world then
			state.chestBatch.world = true
			best.fxScript.world = world
			best.fxScript.worldFirst = isFirst -- 初めて見る演出は、設定にかかわらず全部見せる
			local item = state.equipment[best.fxUid]
			if item and best.fxUid ~= worldUid then
				-- 特別な演出の品はグレードを上乗せする（初出しの差し替えの品は、作るときに足してある）
				item.grade = ChestFx.worldGrade(item.grade, master)
				AutoSell.refreshEntry(state, item.uid, master)
			end
		end
	end
	local events: { any } = {
		{
			type = "ChestsOpened",
			at = ctx.now,
			pileKey = pileKey,
			opened = opened,
			normal = normal,
			special = special,
			remaining = Chest.pileTotal(state, pileKey),
			stoppedBy = stoppedBy,
			fxBatch = fxBatch,
		},
	}
	Quest.count(state, "chestsOpened", opened, ctx.now, master, rngTaker(state), events) -- D-153
	return { ok = true, events = events }
end

-- 一括売却（05章 BulkSell、06章 §17、D-167, D-175, D-207）：開封結果に出た装備のうち「今の装備より弱い」ものを全部売る
-- 修飾語つきも弱ければ売る（D-207）。確認は出さない（数と合計額は Game.query.bulkSellPreview）
-- 倉庫からの一括売却（D-120、確認あり）はこのコマンドではなく Sell で売る
-- もう無い品（売った・自動売却された）は飛ばす
handlers.BulkSell = function(state, cmd, ctx)
	local master = ctx.master
	local targets, total = Inventory.bulkSellTargets(state, cmd.equipmentUids or {}, master, Power.gain)
	if #targets == 0 then
		return fail("NOTHING_TO_SELL")
	end
	for _, uid in targets do
		state.equipment[uid] = nil
	end
	state.gold += total
	bump(state, "goldFromSales", total)
	return { ok = true, events = { { type = "Sold", at = ctx.now, gold = total, equipmentUids = targets } } }
end

handlers.Sell = function(state, cmd, ctx)
	local master = ctx.master
	local total = 0
	local sold = {}
	for _, uid in cmd.equipmentUids or {} do
		local e = state.equipment[uid]
		if not e then
			return fail("ITEM_NOT_FOUND")
		end
		if e.locked then
			return fail("ITEM_LOCKED")
		end
		if e.equippedBy then
			return fail("ITEM_EQUIPPED")
		end
		total += Inventory.equipmentSellPrice(e, master)
		state.equipment[uid] = nil
		table.insert(sold, uid)
	end
	if cmd.itemId then
		local item = master.items[cmd.itemId]
		local count = cmd.count or 1
		if not item then
			return fail("ITEM_NOT_FOUND")
		end
		if item.kind ~= "sellable" then
			return fail("ITEM_NOT_SELLABLE")
		end
		if (state.items[cmd.itemId] or 0) < count then
			return fail("NOT_ENOUGH_ITEMS")
		end
		state.items[cmd.itemId] -= count
		total += item.sellPrice * count
	end
	state.gold += total
	bump(state, "goldFromSales", total)
	return { ok = true, events = { { type = "Sold", at = ctx.now, gold = total, equipmentUids = sold } } }
end

handlers.SetLock = function(state, cmd, _ctx)
	local target = state.adventurers[cmd.uid] or state.equipment[cmd.uid]
	if not target then
		return fail("NOT_FOUND")
	end
	target.locked = cmd.locked == true
	return { ok = true, events = {} }
end

-- 雇用・面接（02章 §3、Q-006） -------------------------------------------

local function rosterCount(state: any): number
	local n = 0
	for _ in state.adventurers do
		n += 1
	end
	return n
end

handlers.HireStart = function(state, _cmd, ctx)
	local K = ctx.master.K
	if state.hireSession then
		return fail("SESSION_EXISTS")
	end
	if rosterCount(state) >= state.expansions.rosterSize then
		return fail("ROSTER_FULL")
	end
	if state.gold < K.hireCost then
		return fail("NOT_ENOUGH_GOLD")
	end
	state.gold -= K.hireCost
	local rng = takeRng(state)
	state.hireSession = {
		candidates = Hiring.rollCandidates(state, rng, ctx.master, ctx.now), -- 今週の訪問者は ctx.now の週（D-158）
		pickedIndex = nil,
		previousRoll = nil,
		currentRoll = nil,
		freeRerollsLeft = K.hireFreeRerolls,
	}
	bump(state, "hireStarted")
	return { ok = true, events = { { type = "HireStarted", at = ctx.now, cost = K.hireCost } } }
end

-- 求人票の引き直し（D-310）：面接の前（候補を選ぶ前）だけ。雇用費と同じ額（D-311）を払って候補を全員引き直す。
-- 面接の無料の引き直し回数は変わらない。今週の訪問者・特別な訪問者の判定もやり直す（D-158・D-170）
handlers.HireRerollCandidates = function(state, _cmd, ctx)
	local K = ctx.master.K
	local h = state.hireSession
	if not h then
		return fail("NO_SESSION")
	end
	if h.pickedIndex then
		return fail("ALREADY_PICKED")
	end
	if state.gold < K.hireCost then
		return fail("NOT_ENOUGH_GOLD")
	end
	state.gold -= K.hireCost
	h.candidates = Hiring.rollCandidates(state, takeRng(state), ctx.master, ctx.now)
	bump(state, "hireCandidateRerolls")
	return {
		ok = true,
		events = { { type = "HireCandidatesRerolled", at = ctx.now, cost = K.hireCost } },
	}
end

handlers.HirePick = function(state, cmd, ctx)
	local h = state.hireSession
	if not h then
		return fail("NO_SESSION")
	end
	if h.pickedIndex then
		return fail("ALREADY_PICKED")
	end
	local c = h.candidates[cmd.candidateIndex]
	if not c then
		return fail("CANDIDATE_NOT_FOUND")
	end
	h.pickedIndex = cmd.candidateIndex
	if c.kind == "unique" then
		h.currentRoll = Hiring.uniqueStats(c.uniqueId, ctx.master)
	else
		h.currentRoll = Hiring.rollStats(takeRng(state), ctx.master)
	end
	return { ok = true, events = { { type = "StatsRolled", at = ctx.now, stats = h.currentRoll } } }
end

handlers.HireReroll = function(state, _cmd, ctx)
	local h = state.hireSession
	if not h then
		return fail("NO_SESSION")
	end
	if not h.pickedIndex then
		return fail("NOT_PICKED")
	end
	local c = h.candidates[h.pickedIndex]
	if c.kind == "unique" then
		return fail("UNIQUE_FIXED_STATS")
	end
	local usedTicket = false
	if h.freeRerollsLeft > 0 then
		h.freeRerollsLeft -= 1
	else
		if (state.items.itm_slot_ticket or 0) < 1 then
			return fail("NO_TICKET")
		end
		state.items.itm_slot_ticket -= 1
		usedTicket = true
	end
	-- D-086：直前の結果だけを比較用に残す（それより前の結果は消える。良い結果を残すには採用するしかない）
	h.previousRoll = h.currentRoll
	h.currentRoll = Hiring.rollStats(takeRng(state), ctx.master)
	bump(state, "hireRerolls")
	return {
		ok = true,
		events = { { type = "StatsRolled", at = ctx.now, stats = h.currentRoll, usedTicket = usedTicket } },
	}
end

handlers.HireChoose = function(state, cmd, ctx)
	local h = state.hireSession
	if not h then
		return fail("NO_SESSION")
	end
	if not h.pickedIndex then
		return fail("NOT_PICKED")
	end
	local stats = if cmd.which == "previous"
		then h.previousRoll
		elseif cmd.which == "current" then h.currentRoll
		else nil
	if not stats then
		return fail("INVALID_CHOICE")
	end
	if rosterCount(state) >= state.expansions.rosterSize then
		return fail("ROSTER_FULL")
	end
	local uid = newUid(state, "adv")
	local adv = Hiring.newAdventurer(uid, h.candidates[h.pickedIndex], stats, ctx.now, ctx.master)
	state.adventurers[uid] = adv
	-- 職業に合ったコモンの装備3点を付けて来る（D-266）。装備中の品は倉庫の数に入らない（Q-020）
	for _, slot in Inventory.SLOTS do
		local baseId = ctx.master.jobs[adv.jobId].hireEquipment[slot]
		local e = Inventory.newEquipment(state, { baseId = baseId, rarity = 1, grade = 0, itemLevel = 1 })
		Inventory.equip(state, adv, e, ctx.master)
	end
	state.hireSession = nil
	bump(state, "hired")
	local events: { any } = { { type = "Hired", at = ctx.now, uid = uid } }
	Quest.count(state, "hires", 1, ctx.now, ctx.master, rngTaker(state), events) -- D-153
	Tutorial.onHire(state) -- チュートリアル中に雇った（D-372 ⑤・D-376 ③）
	return { ok = true, events = events }
end

handlers.HireCancel = function(state, _cmd, ctx)
	if not state.hireSession then
		return fail("NO_SESSION")
	end
	if Tutorial.hireCancelLocked(state) then
		return fail("TUTORIAL_ACTIVE") -- 雇う前のチュートリアル中はやめられない（D-435 ①）
	end
	state.hireSession = nil -- 雇用費は戻らない（05章）
	return { ok = true, events = { { type = "HireCanceled", at = ctx.now } } }
end

-- 解雇（Q-020）：保護中・探索中は不可。装備は倉庫へ戻す
handlers.Dismiss = function(state, cmd, ctx)
	local adv = state.adventurers[cmd.adventurerUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	if adv.locked then
		return fail("ADVENTURER_LOCKED")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	if state.rebirthSession and state.rebirthSession.adventurerUid == adv.uid then
		return fail("ADVENTURER_IN_SESSION")
	end
	local equipped = 0
	for _ in adv.equipment do
		equipped += 1
	end
	if Inventory.warehouseFree(state) < equipped then
		return fail("WAREHOUSE_FULL")
	end
	for slot, uid in adv.equipment do
		state.equipment[uid].equippedBy = nil
		adv.equipment[slot] = nil
	end
	local partyIndex, slot = Party.find(state, adv.uid)
	if partyIndex and slot then
		state.parties[partyIndex].slots[slot] = Party.EMPTY
		Party.fixLeader(state, partyIndex)
	end
	state.adventurers[adv.uid] = nil
	return { ok = true, events = { { type = "Dismissed", at = ctx.now, uid = adv.uid, name = adv.name } } }
end

-- 転生（07章 §2、D-071, D-072, Q-021） ------------------------------------

handlers.RebirthStart = function(state, cmd, ctx)
	local master = ctx.master
	local adv = state.adventurers[cmd.adventurerUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	if state.rebirthSession then
		return fail("SESSION_EXISTS")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	local err = Rebirth.canRebirth(adv, master)
	if err then
		return fail(err)
	end
	local cost = Rebirth.cost(adv, master) -- D-080
	if state.gold < cost then
		return fail("NOT_ENOUGH_GOLD")
	end
	-- D-322：顔を残すか（見た目維持ポーション）は確認の画面で選ぶ。ユニークは見た目が固定なので使わない
	local keep = cmd.keepAppearance == true and not adv.uniqueId
	if keep and (state.items.itm_potion_appearance_keep or 0) < 1 then
		return fail("NO_POTION")
	end
	local rng = takeRng(state)
	state.gold -= cost
	bump(state, "goldSpentOnRebirth", cost)
	if keep then
		state.items.itm_potion_appearance_keep -= 1
	end
	local newCount = adv.rebirthCount + 1
	local currentBonus = Rebirth.rollBonus(adv.baseStats, newCount, rng, master, adv.giftIds)
	-- D-322：ギフト（D-024）と新しい顔は始めるときに引き、顔の段で見せる。確定は RebirthChoose で一緒に
	local giftId = Rebirth.rollGift(adv, newCount, rng, master)
	local currentId = adv.appearanceId
	if not keep and not adv.uniqueId then
		local outfit = Appearance.outfitClassOf(adv.jobId, master)
		currentId = Appearance.roll(adv.gender, outfit, rng, master, adv.appearanceId).appearanceId -- D-051：性別は固定
	end
	state.rebirthSession = {
		adventurerUid = adv.uid,
		stage = "appearance", -- "appearance"（顔とギフト）→ "stats"（能力）
		appearance = { originalId = adv.appearanceId, currentId = currentId, kept = keep },
		giftRolled = true,
		giftId = giftId,
		inherited = Rebirth.inherited(adv.baseStats),
		bonusMax = Rebirth.bonusMax(adv.baseStats, master),
		previousBonus = nil,
		currentBonus = currentBonus,
		-- 最初の転生（これまでの転生が0回）だけ無料の引き直しを増やす（D-458 ⑥）
		freeRerollsLeft = if (state.stats.rebirths or 0) == 0
			then master.K.firstRebirthFreeRerolls
			else master.K.rebirthFreeRerolls,
	}
	return {
		ok = true,
		events = {
			{
				type = "RebirthStarted",
				at = ctx.now,
				uid = adv.uid,
				cost = cost,
				appearanceId = currentId,
				kept = keep,
				giftAdded = giftId,
			},
		},
	}
end

-- 顔の段の検証（D-322）
local function appearanceStage(state: any): (any, string?)
	local r = state.rebirthSession
	if not r then
		return nil, "NO_SESSION"
	end
	if r.stage ~= "appearance" then
		return nil, "NOT_APPEARANCE_STAGE"
	end
	return r, nil
end

-- 能力の段の検証。段の印がない旧版の途中のセッションは能力の段（D-322）
local function statsStage(state: any): (any, string?)
	local r = state.rebirthSession
	if not r then
		return nil, "NO_SESSION"
	end
	if r.stage == "appearance" then
		return nil, "APPEARANCE_NOT_CHOSEN"
	end
	return r, nil
end

-- 顔の引き直し（D-322）：見た目変更ポーションを1個使い、今の顔を置き換える（前に引いた顔には戻せない）
handlers.RebirthAppearanceReroll = function(state, _cmd, ctx)
	local r, err = appearanceStage(state)
	if not r then
		return fail(err :: string)
	end
	local adv = state.adventurers[r.adventurerUid]
	if adv.uniqueId then
		return fail("UNIQUE_CANNOT_CHANGE")
	end
	if (state.items.itm_potion_appearance_change or 0) < 1 then
		return fail("NO_POTION")
	end
	state.items.itm_potion_appearance_change -= 1
	local a = r.appearance
	local outfit = Appearance.outfitClassOf(adv.jobId, ctx.master)
	a.currentId = Appearance.roll(adv.gender, outfit, takeRng(state), ctx.master, a.currentId).appearanceId
	return {
		ok = true,
		events = { { type = "RebirthAppearanceRerolled", at = ctx.now, uid = adv.uid, appearanceId = a.currentId } },
	}
end

-- 今の顔に決めて能力の段へ進む（D-322。前に引いた顔は選べない）
handlers.RebirthAppearanceChoose = function(state, _cmd, ctx)
	local r, err = appearanceStage(state)
	if not r then
		return fail(err :: string)
	end
	local a = r.appearance
	local chosen = a.currentId
	a.chosenId = chosen
	r.stage = "stats"
	return {
		ok = true,
		events = {
			{ type = "RebirthAppearanceChosen", at = ctx.now, uid = r.adventurerUid, appearanceId = chosen },
		},
	}
end

handlers.RebirthReroll = function(state, _cmd, ctx)
	local r, err = statsStage(state)
	if not r then
		return fail(err :: string)
	end
	local usedTicket = false
	if r.freeRerollsLeft > 0 then
		r.freeRerollsLeft -= 1
	else
		if (state.items.itm_slot_ticket or 0) < 1 then
			return fail("NO_TICKET")
		end
		state.items.itm_slot_ticket -= 1
		usedTicket = true
	end
	local adv = state.adventurers[r.adventurerUid]
	r.previousBonus = r.currentBonus -- D-086：直前の結果だけを残す
	r.currentBonus = Rebirth.rollBonus(adv.baseStats, adv.rebirthCount + 1, takeRng(state), ctx.master, adv.giftIds)
	bump(state, "rebirthRerolls")
	return { ok = true, events = { { type = "RebirthRerolled", at = ctx.now, usedTicket = usedTicket } } }
end

handlers.RebirthChoose = function(state, cmd, ctx)
	local r, err = statsStage(state)
	if not r then
		return fail(err :: string)
	end
	local bonus = if cmd.which == "previous"
		then r.previousBonus
		elseif cmd.which == "current" then r.currentBonus
		else nil
	if not bonus then
		return fail("INVALID_CHOICE")
	end
	local adv = state.adventurers[r.adventurerUid]
	local previousAppearanceId = adv.appearanceId
	local giftId = Rebirth.apply(adv, r, bonus, takeRng(state), ctx.master)
	state.rebirthSession = nil
	if r.appearance then
		adv.appearanceId = r.appearance.chosenId -- D-322：顔の段で決めた顔
	elseif r.newAppearanceId then
		adv.appearanceId = r.newAppearanceId -- 旧版（D-230 より前）：始めたときに決めた見た目
	elseif not adv.uniqueId then
		-- 旧版（D-230）の途中のセッション：確定の後に引いた新しい見た目のまま（選ぶ段は D-322 で廃止）
		local outfit = Appearance.outfitClassOf(adv.jobId, ctx.master)
		adv.appearanceId =
			Appearance.roll(adv.gender, outfit, takeRng(state), ctx.master, previousAppearanceId).appearanceId
	end
	ChestFx.markEvent(state) -- 別の世界の演出は、転生の直後には出さない（D-522）
	bump(state, "rebirths") -- 転生回数の累計（解雇で戻らない）。紹介の進み具合もこれで数える（D-195）
	Requirement.bump(state, "rebirths") -- 拡張の条件（D-414）。stats はクライアントに送らないので別に持つ
	local events: { any } = {
		{
			type = "Reborn",
			at = ctx.now,
			uid = adv.uid,
			rebirthCount = adv.rebirthCount,
			levelCap = adv.levelCap,
			giftAdded = giftId,
			appearanceId = adv.appearanceId,
			previousAppearanceId = if adv.appearanceId ~= previousAppearanceId then previousAppearanceId else nil,
		},
	}
	Quest.count(state, "rebirths", 1, ctx.now, ctx.master, rngTaker(state), events) -- D-153（ウィークリーだけ）
	return { ok = true, events = events }
end

-- 転職（03章 §4） --------------------------------------------------------

handlers.ChangeJob = function(state, cmd, ctx)
	local master = ctx.master
	local adv = state.adventurers[cmd.adventurerUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	local err = JobChange.check(adv, cmd.jobId, master)
	if err then
		return fail(err)
	end
	local potion = JobChange.potionId(cmd.jobId)
	if (state.items[potion] or 0) < 1 then
		return fail("NO_POTION")
	end
	-- 装備できなくなる品は倉庫へ戻す
	local slots = JobChange.unequippableSlots(state, adv, cmd.jobId, master)
	if Inventory.warehouseFree(state) < #slots then
		return fail("WAREHOUSE_FULL")
	end
	for _, slot in slots do
		state.equipment[adv.equipment[slot]].equippedBy = nil
		adv.equipment[slot] = nil
	end
	state.items[potion] -= 1
	local from = adv.jobId
	Growth.markMastery(adv, master) -- 念のため（職の上限に届いていれば習得：D-450）
	adv.jobId = cmd.jobId -- 見た目は維持（D-052）。以降の成長は新しい職業（D-045）
	-- D-450：レベルはそのまま。上限レベルだけ新しい職の上限に変える（上限を超えていても下げない）
	Growth.syncLevelCap(adv, master)
	Growth.markMastery(adv, master)
	bump(state, "jobChanges")
	return {
		ok = true,
		events = {
			{
				type = "JobChanged",
				at = ctx.now,
				uid = adv.uid,
				from = from,
				to = cmd.jobId,
				unequipped = slots,
			},
		},
	}
end

-- トレーニング（D-076, D-077） ----------------------------------------------

handlers.Train = function(state, cmd, ctx)
	local master = ctx.master
	local adv = state.adventurers[cmd.adventurerUid]
	if not adv then
		return fail("ADVENTURER_NOT_FOUND")
	end
	local n = cmd.sessions
	if type(n) ~= "number" or n < 1 or n ~= math.floor(n) then
		return fail("INVALID_COUNT")
	end
	if Party.isAdventurerBusy(state, adv.uid) then
		return fail("ADVENTURER_ON_EXPEDITION")
	end
	if state.rebirthSession and state.rebirthSession.adventurerUid == adv.uid then
		return fail("ADVENTURER_IN_REBIRTH")
	end
	if adv.level >= Training.levelCap(adv, state, master) then
		return fail("TRAINING_CAP")
	end
	local useTicket = cmd.useTicket == true -- D-458：トレーニングチケットで行う
	if useTicket then
		if (state.items[Training.TICKET] or 0) < 1 then
			return fail("NO_TRAINING_TICKET")
		end
	elseif state.gold < Training.sessionCost(adv.level, master.K) then
		return fail("NOT_ENOUGH_GOLD")
	end
	local r = Training.run(state, adv, n, takeRng(state), master, useTicket)
	bump(state, "goldSpentOnTraining", r.gold)
	bump(state, "trainingSessions", r.sessions)
	local events: { any } = {
		{
			type = "Trained",
			at = ctx.now,
			uid = adv.uid,
			sessions = r.sessions,
			gold = r.gold,
			tickets = if r.tickets > 0 then r.tickets else nil,
			level = adv.level,
			levelsGained = #r.levels,
		},
	}
	-- D-153, D-191：トレーニングは行った回数（sessions）で数える
	Quest.count(state, "trainings", r.sessions, ctx.now, master, rngTaker(state), events)
	return { ok = true, events = events }
end

-- 拡張・設定（08章 §4、06章 §6） --------------------------------------------

-- 次に買える段階（なければ nil）
function Game.nextExpansionStep(state: any, expansionId: string, master: any): any
	local e = master.expansions[expansionId]
	if not e then
		return nil
	end
	local current = state.expansions[e.kind]
	for _, s in e.steps do
		if s.value > current then
			return s
		end
	end
	return nil
end

handlers.BuyExpansion = function(state, cmd, ctx)
	local master = ctx.master
	local e = master.expansions[cmd.expansionId]
	if not e then
		return fail("EXPANSION_NOT_FOUND")
	end
	local step = Game.nextExpansionStep(state, cmd.expansionId, master)
	if not step then
		return fail("EXPANSION_MAXED")
	end
	if not Requirement.met(state, step.requires) then
		-- D-414：初回踏破はこれまでどおり DUNGEON_NOT_CLEARED、累計の条件は REQUIREMENT_NOT_MET
		return fail(if step.requires.kind == "cleared" then "DUNGEON_NOT_CLEARED" else "REQUIREMENT_NOT_MET")
	end
	if state.gold < step.gold then
		return fail("NOT_ENOUGH_GOLD")
	end
	state.gold -= step.gold
	state.expansions[e.kind] = step.value
	if e.kind == "partySlots" then
		for i = #state.parties + 1, step.value do
			state.parties[i] = { index = i, slots = Party.newSlots(), autoRepeat = nil }
		end
	end
	bump(state, "goldSpentOnExpansions", step.gold)
	return {
		ok = true,
		events = { { type = "Expanded", at = ctx.now, expansionId = e.id, value = step.value, gold = step.gold } },
	}
end

-- ゴールドでダンジョンを先に解放する（D-279）。前のダンジョンが解放済みのときだけ。踏破の無料解放は collect のまま
handlers.UnlockDungeon = function(state, cmd, ctx)
	local d = ctx.master.dungeons[cmd.dungeonId]
	if not d then
		return fail("DUNGEON_NOT_FOUND")
	end
	if state.unlockedDungeons[d.id] then
		return fail("DUNGEON_ALREADY_UNLOCKED")
	end
	if d.unlockAfterClear == nil or d.unlockGold == nil or not state.unlockedDungeons[d.unlockAfterClear] then
		return fail("DUNGEON_PREV_LOCKED")
	end
	if state.gold < d.unlockGold then
		return fail("NOT_ENOUGH_GOLD")
	end
	state.gold -= d.unlockGold
	state.unlockedDungeons[d.id] = true
	bump(state, "goldSpentOnDungeonUnlocks", d.unlockGold)
	return {
		ok = true,
		events = { { type = "DungeonUnlocked", at = ctx.now, dungeonId = d.id, gold = d.unlockGold } },
	}
end

handlers.SetAutoSell = function(state, cmd, ctx)
	-- D-468：線の割合だけ。0（売らない）〜 autoSellMaxRatio
	local r = cmd.ratio
	if type(r) ~= "number" or r ~= r or r < 0 or r > ctx.master.K.autoSellMaxRatio + 1e-9 then
		return fail("INVALID_RATIO")
	end
	state.settings.autoSell = { ratio = math.min(r, ctx.master.K.autoSellMaxRatio) }
	return { ok = true, events = {} }
end

-- 開封の画面で自動売却した品を Keep：その品だけ倉庫へ戻し、売値ぶんのゴールドを引く（D-351）
handlers.KeepAutoSold = function(state, cmd, _ctx)
	local err = AutoSell.keep(state, cmd.equipmentUid)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end
-- 開封の画面を閉じた：開封の束を終える（D-350・D-351）
handlers.CloseChestBatch = function(state, _cmd, _ctx)
	state.chestBatch = nil
	return { ok = true, events = {} }
end

-- 自動装備（05章 AutoEquip、D-120・D-231 ⑨・D-235 ③）。提案（Game.query.autoEquipPlan）と同じ計算で付け替える
-- adventurerUid を渡すと、そのパーティにいるその人の分だけ付け替える（パーティに入れた瞬間：D-266）
-- partyIndex を省くと、パーティにいない人にも使える（冒険者の詳細の Auto Equip：D-501）
handlers.AutoEquip = function(state, cmd, ctx)
	local changes
	if cmd.partyIndex == nil then
		if cmd.adventurerUid == nil or state.adventurers[cmd.adventurerUid] == nil then
			return fail("ADVENTURER_NOT_FOUND")
		end
		if Party.isAdventurerBusy(state, cmd.adventurerUid) then
			return fail("PARTY_BUSY")
		end
		changes = AutoEquip.planFor(state, { cmd.adventurerUid }, ctx.master)
	else
		local party = state.parties[cmd.partyIndex]
		if party == nil then
			return fail("PARTY_NOT_FOUND")
		end
		if Party.isBusy(state, cmd.partyIndex) then
			return fail("PARTY_BUSY")
		end
		if cmd.adventurerUid ~= nil and table.find(party.slots, cmd.adventurerUid) == nil then
			return fail("ADVENTURER_NOT_IN_PARTY")
		end
		changes = AutoEquip.plan(state, cmd.partyIndex, ctx.master, cmd.adventurerUid)
	end
	if #changes == 0 then
		return fail("NOTHING_TO_CHANGE")
	end
	local n = AutoEquip.apply(state, changes, ctx.master)
	return {
		ok = true,
		events = { { type = "AutoEquipped", at = ctx.now, partyIndex = cmd.partyIndex, changes = n } },
	}
end

-- 設定（05章 SetSettings、D-117・D-237 ③）
handlers.SetSettings = function(state, cmd, ctx)
	local err = Preferences.set(state, cmd, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

-- 一覧の並べ方と一括売却の上限（05章 SetListPrefs、D-117・D-119・D-231 ⑮）
handlers.SetListPrefs = function(state, cmd, ctx)
	local err = ListPrefs.set(state, cmd, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

-- 通知の許可の画面を出した記録（05章 MarkNotifyPrompt、D-196・D-117）。クライアントが出したあとに送る
handlers.MarkNotifyPrompt = function(state, cmd, ctx)
	local err = Notify.markPrompted(state, cmd.stage)
	if err then
		return fail(err)
	end
	return { ok = true, events = { { type = "NotifyPromptMarked", at = ctx.now, stage = cmd.stage } } }
end

-- 初回の誘導の進み（D-244 ①）。済んだ段の数を settings.guideStep に保存する（設定と一緒にサーバーへ：D-117）。
-- 戻らない（小さい数は無視）。段の中身（馬車→Go→宝箱ボタン→Open All→Equip）は画面が持つ
handlers.SetGuideStep = function(state, cmd, _ctx)
	state.settings = state.settings or {}
	local cur = state.settings.guideStep or 0
	if cmd.step > cur then
		state.settings.guideStep = cmd.step
	end
	return { ok = true, events = {} }
end

-- チュートリアル（D-372〜D-376） -------------------------------------------------
-- 画面で済んだ章を保存する（戻らない）。doneChapter は洞窟を踏破したあとの締めだけ。
-- 出発・帰還・雇用で進む章はサーバーが進める（D-372 ⑤）
handlers.TutorialStep = function(state, cmd, ctx)
	local err = Tutorial.step(state, cmd.chapter, ctx.master)
	if err then
		return fail(err)
	end
	local events: { any } = {}
	if state.tutorial.done then
		table.insert(events, { type = "TutorialDone", at = ctx.now, skipped = false })
	end
	return { ok = true, events = events }
end

-- あとの案内を出し終えた（D-379）。画面が出したあとに送り、二度と出さない
handlers.HintSeen = function(state, cmd, ctx)
	local err = Tutorial.markHint(state, cmd.id, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

-- スキップ（D-376）。雇う前なら戦士の Aldo が加わる（パーティ1が待機中なら先頭に入れ、ほかの人を後ろへずらす）
handlers.TutorialSkip = function(state, _cmd, ctx)
	local master = ctx.master
	if not Tutorial.active(state) then
		return fail("TUTORIAL_DONE")
	end
	local t = state.tutorial
	t.done = true
	t.skipped = true
	local events: { any } = {}
	if not t.hired then
		local a = master.tutorial.skipReinforcement
		local uid = newUid(state, "adv")
		local adv = {
			uid = uid,
			uniqueId = nil,
			name = a.name,
			appearanceId = a.appearanceId,
			gender = a.gender,
			jobId = a.jobId,
			level = a.level or 1, -- 最初のレベルに差をつける（D-406）
			levelCap = master.K.levelCapInitial,
			exp = 0,
			rebirthCount = 0,
			baseStats = Growth.starterStats(a, master),
			giftIds = table.clone(a.giftIds),
			equipment = {},
			locked = false,
			hiredAt = ctx.now,
		}
		state.adventurers[uid] = adv
		for _, baseId in a.equipment do
			local e = Inventory.newEquipment(state, { baseId = baseId, rarity = 1, grade = 0, itemLevel = 1 })
			Inventory.equip(state, adv, e, master)
		end
		local p = state.parties[1]
		if p and not Party.isBusy(state, 1) then
			local order = { uid }
			for _, u in p.slots do
				if u ~= Party.EMPTY then
					table.insert(order, u)
				end
			end
			for i = 1, Party.SIZE do
				p.slots[i] = order[i] or Party.EMPTY
			end
			Party.fixLeader(state, 1)
		end
		table.insert(events, { type = "TutorialReinforcement", at = ctx.now, uid = uid })
	end
	table.insert(events, { type = "TutorialDone", at = ctx.now, skipped = true })
	return { ok = true, events = events }
end

-- マップイベント（05章 DispatchEvent・BuyFromMerchant、06章 §12、D-152, D-179） ---------------------
-- コマンドはオンラインでだけ届く。留守中（advance の ctx.online == false）はイベントに参加しない（D-161）

-- レアダンジョンに出発したパーティ（partyIndex → eventSlot）。今の時間帯の分だけ残す（03章）
local function rareJoined(state: any, slot: number, partyIndex: number): boolean
	local slots = state.rareDungeonSlots
	return slots ~= nil and slots[tostring(partyIndex)] == slot
end

local function markRareJoined(state: any, slot: number, partyIndex: number)
	local slots = {}
	for k, v in state.rareDungeonSlots or {} do
		if v == slot then
			slots[k] = v
		end
	end
	slots[tostring(partyIndex)] = slot
	state.rareDungeonSlots = slots
end

handlers.DispatchEvent = function(state, cmd, ctx)
	local master = ctx.master
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	if Tutorial.active(state) then
		return fail("TUTORIAL_ACTIVE") -- チュートリアル中は洞窟だけ（D-375 ①）
	end
	local slot = cmd.eventSlot
	-- 種類はその時間帯のイベント（全員共通）で決まる。商人へも派遣する（D-274：着かないと買えない）
	local kind = if type(slot) == "number" and slot == math.floor(slot)
		then MapEvent.eventAt(slot, master, state).kind
		else nil
	if kind ~= "rareDungeon" and kind ~= "raid" and kind ~= "merchant" and kind ~= "smith" then
		return fail("EVENT_NOT_ACTIVE")
	end
	local err = MapEvent.check(slot, kind, ctx.now, master, state)
	if err then
		return fail(err)
	end
	if
		(kind == "rareDungeon" and rareJoined(state, slot, cmd.partyIndex))
		or (kind == "raid" and Raid.joined(state, slot, cmd.partyIndex))
	then
		return fail("EVENT_ALREADY_JOINED") -- 1パーティ1回まで（D-152）
	end
	if kind == "merchant" and Merchant.sent(state, slot) then
		return fail("EVENT_ALREADY_JOINED") -- 1つの商人に1パーティだけ（D-274）
	end
	if kind == "smith" and Smith.sent(state, slot) then
		return fail("EVENT_ALREADY_JOINED") -- 1つの鍛冶屋に1パーティだけ（D-484）
	end
	if Party.isBusy(state, cmd.partyIndex) then
		return fail("PARTY_BUSY")
	end
	if state.rebirthSession and table.find(p.slots, state.rebirthSession.adventurerUid) then
		return fail("ADVENTURER_IN_REBIRTH")
	end
	if Party.isEmpty(p) then
		return fail("PARTY_EMPTY")
	end
	local events: { any } = {}
	haulToInbox(state, cmd.partyIndex, ctx.now, master, events) -- 開けないまま出たら受け取り箱へ（D-302）
	if kind == "merchant" or kind == "smith" then
		-- 商人・鍛冶屋へ向かう（D-274・D-484）。片道は場所の距離だけで決まる。着いたら Leave まで、とどまって買える
		local memberUids = {}
		for _, sn in Party.snapshots(state, cmd.partyIndex, master) do
			table.insert(memberUids, sn.uid)
		end
		local dungeonId = MapEvent.rareDungeonTarget(state, master).dungeonId
		local plan = if kind == "smith" then Smith.planExpedition else Merchant.planExpedition
		local e = commitExpedition(state, plan(state, slot, cmd.partyIndex, memberUids, dungeonId, ctx.now, master))
		if kind == "smith" then
			-- 解放の前に管理者が出した鍛冶屋（D-306）では state.smith がない。記録は探索の側だけに残す
			if state.smith then
				state.smith.eventSlot = slot
			end
			bump(state, "smithDispatches")
		else
			state.merchant = { eventSlot = slot }
			bump(state, "merchantDispatches")
		end
		table.insert(events, {
			type = "EventDispatched",
			at = ctx.now,
			kind = kind,
			eventSlot = slot,
			partyIndex = cmd.partyIndex,
			placeId = e.placeId,
			arriveAt = e.arriveAt,
		})
		-- 探索ではないので「探索の回数」には数えない（D-274）
		return { ok = true, events = events }
	end
	if kind == "rareDungeon" then
		-- 強さは踏破済みの一番深いダンジョン、宝箱 × rareDungeonChestMult、山は special:rare:<1段上>（D-152, D-171, D-185）
		local target = MapEvent.rareDungeonTarget(state, master)
		local e = commitExpedition(
			state,
			planExpedition(state, cmd.partyIndex, target.dungeonId, ctx.now, master, false, {
				eventSlot = slot,
				pileKey = target.pileKey,
				travelDistance = MapEvent.placeDistance(MapEvent.eventAt(slot, master, state).placeId, master),
			})
		)
		markRareJoined(state, slot, cmd.partyIndex)
		bump(state, "rareDungeonDispatches")
		table.insert(events, {
			type = "EventDispatched",
			at = ctx.now,
			kind = kind,
			eventSlot = slot,
			partyIndex = cmd.partyIndex,
			dungeonId = target.dungeonId,
			pileKey = target.pileKey,
			returnAt = e.returnAt,
		})
	else
		-- レイド：ダメージは出発時に計算し、ボスとの戦闘（見せるだけ）を流し終わった時刻にボスへ入れる（D-152, D-179, D-423、07章 §4b）
		local K = master.K
		local snaps = Party.snapshots(state, cmd.partyIndex, master)
		local damage = Raid.damage(snaps, K)
		local memberUids = {}
		for _, sn in snaps do
			table.insert(memberUids, sn.uid)
		end
		-- 表示用にダンジョンを持たせる（強さの基準と同じ、踏破済みの一番深いダンジョン）
		local dungeonId = MapEvent.rareDungeonTarget(state, master).dungeonId
		local travel = K.raidTravelSeconds
		Raid.join(state, slot, cmd.partyIndex, master)
		-- 画面のボスの HP は出発時の残り（D-423）
		local left = math.max(1, state.raid.hp - state.raid.damage)
		local battle, replay = Raid.battleLog(snaps, damage, left, travel, K)
		local e = commitExpedition(state, {
			uid = "",
			partyIndex = cmd.partyIndex,
			dungeonId = dungeonId,
			seed = 0,
			departAt = ctx.now,
			arriveAt = ctx.now + travel,
			returnAt = ctx.now + travel * 2 + replay,
			memberUids = memberUids,
			log = {
				engineVersion = Expedition.ENGINE_VERSION,
				seed = 0,
				dungeonId = dungeonId,
				departAt = ctx.now,
				result = "raid",
				reachedFloor = 1,
				travelSeconds = travel,
				replaySeconds = replay,
				totalSeconds = travel * 2 + replay,
				floors = { battle },
				rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 },
			},
			eventSlot = slot,
			raidDamage = damage,
		})
		bump(state, "raidDispatches")
		table.insert(events, {
			type = "EventDispatched",
			at = ctx.now,
			kind = kind,
			eventSlot = slot,
			partyIndex = cmd.partyIndex,
			damage = damage,
			hp = state.raid.hp,
			arriveAt = e.arriveAt,
			returnAt = e.returnAt,
		})
	end
	-- D-179：オンライン中の出発（DispatchEvent）も「探索の回数」に数える
	Quest.count(state, "expeditions", 1, ctx.now, master, rngTaker(state), events)
	return { ok = true, events = events }
end

-- 買えるのは、その時間帯の商人のところにパーティがいる間だけ（D-274。商人の3分間は過ぎていてもよい）
handlers.BuyFromMerchant = function(state, cmd, ctx)
	local master = ctx.master
	local slot = cmd.eventSlot
	if
		type(slot) ~= "number"
		or slot ~= math.floor(slot)
		or slot > MapEvent.currentSlot(ctx.now, master, state)
		or MapEvent.eventAt(slot, master, state).kind ~= "merchant"
	then
		return fail("EVENT_NOT_ACTIVE")
	end
	local e = Merchant.expeditionFor(state, slot)
	if e == nil or not Merchant.isHere(e, ctx.now, master.K) then
		return fail("MERCHANT_NO_PARTY")
	end
	local buyErr, r = Merchant.buy(state, slot, cmd.itemIndex, master)
	if buyErr then
		return fail(buyErr)
	end
	bump(state, "goldSpentOnMerchant", r.price)
	bump(state, "merchantBought")
	return {
		ok = true,
		events = {
			{
				type = "MerchantBought",
				at = ctx.now,
				eventSlot = cmd.eventSlot,
				itemIndex = cmd.itemIndex,
				equipmentUid = if r.equipment then r.equipment.uid else nil,
				itemId = r.itemId, -- 数量限定の品（D-325）
				count = r.count,
				price = r.price,
			},
		},
	}
end

-- 商人のところから帰る（D-274）。帰り始めたら、もう買えない（商人も去る）
-- 大型ダンジョンのキャンプで次の層へ（Go Deeper：D-441 ④）。層は入った時点で確定する
handlers.GreatDeeper = function(state, cmd, ctx)
	local e = Game.query.expeditionOf(state, cmd.partyIndex)
	if e == nil or e.great == nil then
		return fail("GREAT_NO_PARTY")
	end
	if not GreatDungeon.isCamping(e, ctx.now) then
		return fail("GREAT_NOT_CAMPING")
	end
	local _, seed = takeRng(state)
	GreatDungeon.goDeeper(e, seed, ctx.now, ctx.master)
	local g = e.great
	return {
		ok = true,
		events = {
			{
				type = "GreatDeeper",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				dungeonId = e.dungeonId,
				layer = g.layer,
				layerEndAt = g.layerEndAt,
			},
		},
	}
end

-- 大型ダンジョンのキャンプから撤退（Return：D-441 ④・D-442 ②）。袋の中身を全部持ち帰る
handlers.GreatReturn = function(state, cmd, ctx)
	local e = Game.query.expeditionOf(state, cmd.partyIndex)
	if e == nil or e.great == nil then
		return fail("GREAT_NO_PARTY")
	end
	if not GreatDungeon.isCamping(e, ctx.now) then
		return fail("GREAT_NOT_CAMPING")
	end
	GreatDungeon.startReturn(e, ctx.now, "return", ctx.master)
	return {
		ok = true,
		events = {
			{
				type = "GreatReturning",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				dungeonId = e.dungeonId,
				layer = e.great.layer,
				outcome = "return",
				returnAt = e.returnAt,
			},
		},
	}
end

handlers.LeaveMerchant = function(state, cmd, ctx)
	local master = ctx.master
	local e = Game.query.expeditionOf(state, cmd.partyIndex)
	if e == nil or not e.merchant then
		return fail("MERCHANT_NO_PARTY")
	end
	if not Merchant.isHere(e, ctx.now, master.K) then
		return fail(if ctx.now < e.arriveAt then "MERCHANT_NOT_ARRIVED" else "MERCHANT_NO_PARTY")
	end
	Merchant.leave(e, ctx.now, master.K)
	return {
		ok = true,
		events = {
			{
				type = "MerchantLeft",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				eventSlot = e.eventSlot,
				returnAt = e.returnAt,
			},
		},
	}
end

-- 鍛冶屋のところにいるパーティの派遣の記録。いなければエラーコード（D-484）
local function smithHere(state: any, partyIndex: number, ctx: Ctx): (any?, string?)
	local e = Game.query.expeditionOf(state, partyIndex)
	if e == nil or not e.smith then
		return nil, "SMITH_NO_PARTY"
	end
	if not Merchant.isHere(e, ctx.now, ctx.master.K) then
		return nil, if ctx.now < e.arriveAt then "SMITH_NOT_ARRIVED" else "SMITH_NO_PARTY"
	end
	return e, nil
end

-- 鍛冶を1回行う（D-485）。forgesPerVisit 回行うと、鍛冶屋は去りパーティは帰り始める
handlers.Forge = function(state, cmd, ctx)
	local e, err = smithHere(state, cmd.partyIndex, ctx)
	if e == nil then
		return fail(err :: string)
	end
	local item = state.equipment[cmd.equipmentUid]
	if item == nil then
		return fail("ITEM_NOT_FOUND")
	end
	local forgeErr, r = Smith.forge(state, item, rngTaker(state), ctx.master)
	if forgeErr then
		return fail(forgeErr)
	end
	e.forges += 1
	bump(state, "forges")
	bump(state, "goldSpentOnForge", r.price)
	local left = ctx.master.K.smith.forgesPerVisit - e.forges
	if left <= 0 then
		Merchant.leave(e, ctx.now, ctx.master.K)
	end
	return {
		ok = true,
		events = {
			{
				type = "Forged",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				equipmentUid = item.uid,
				from = r.from,
				to = r.to,
				result = r.result,
				price = r.price,
				stones = r.stones,
				left = left, -- この来訪の残りの回数。0 なら帰り始めた
			},
		},
	}
end

-- 鍛冶屋のところから帰る（D-484）
handlers.LeaveSmith = function(state, cmd, ctx)
	local e, err = smithHere(state, cmd.partyIndex, ctx)
	if e == nil then
		return fail(err :: string)
	end
	Merchant.leave(e, ctx.now, ctx.master.K)
	return {
		ok = true,
		events = {
			{
				type = "SmithLeft",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				eventSlot = e.eventSlot,
				returnAt = e.returnAt,
			},
		},
	}
end

-- クエストの報酬をその場で受け取る（D-286）。受け取り箱を通さない
handlers.ClaimQuest = function(state, cmd, ctx)
	local got, err = Quest.claim(state, cmd.period, cmd.questId, ctx.master, rngTaker(state))
	if got == nil then
		return fail(err or "QUEST_NOT_FOUND")
	end
	return {
		ok = true,
		events = {
			{ type = "QuestClaimed", at = ctx.now, period = cmd.period, questId = cmd.questId, rewards = got },
		},
	}
end

handlers.ClaimQuestBonus = function(state, cmd, ctx)
	local got, err = Quest.claimBonus(state, cmd.period, ctx.master, rngTaker(state))
	if got == nil then
		return fail(err or "QUEST_NOT_FOUND")
	end
	return {
		ok = true,
		events = { { type = "QuestBonusClaimed", at = ctx.now, period = cmd.period, rewards = got } },
	}
end

-- 帰還の獲得の吹き出しから開ける（D-287・D-302）：パーティが持つ宝箱を宝箱の山へ移し、記録を消す。
-- クライアントはこのあと、移した数だけその山を開ける。ゴールドは帰還のときに入っている
handlers.ClaimHaul = function(state, cmd, ctx)
	local p = state.parties[cmd.partyIndex]
	if not p then
		return fail("PARTY_NOT_FOUND")
	end
	local h = p.haul
	if h == nil then
		return fail("HAUL_EMPTY")
	end
	p.haul = nil
	local counts: { [string]: number } = {}
	for pileKey, byRank in h.chests or {} do
		for rank, c in byRank do
			local r = tonumber(rank) -- 保存で文字の鍵になった古い記録も数字に直す
			if r and c > 0 then
				Chest.add(state, pileKey, r, c)
				counts[pileKey] = (counts[pileKey] or 0) + c
			end
		end
	end
	return {
		ok = true,
		events = {
			{
				type = "HaulClaimed",
				at = ctx.now,
				partyIndex = cmd.partyIndex,
				gold = h.gold,
				runs = h.runs,
				chests = counts, -- 山ごとの数（ランクは出さない：D-087）
				items = h.items, -- 直接入れたアイテムの記録（D-329。ここでは入れない）
			},
		},
	}
end

-- 受け取り箱（05章 ClaimInbox、D-164, D-176）：受け取れるものだけ受け取り、残りは受け取り箱に残す（期限なし）
-- ログインボーナスの今日の分を受け取る（D-356。受け取り箱を通さない）
handlers.ClaimLogin = function(state, _cmd, ctx)
	local got, err = Login.claim(state, ctx.now, ctx.master, rngTaker(state))
	if got == nil then
		return fail(err or "NOTHING_TO_CLAIM")
	end
	local events: { any } = {
		{
			type = "LoginClaimed",
			at = ctx.now,
			day = got.day,
			rewards = got.rewards,
			uniqueId = got.uniqueId,
			inboxUid = got.inboxUid, -- 所属枠がいっぱいでユニークが受け取り箱へ（D-176）
		},
	}
	if got.joinedUid then
		table.insert(events, { type = "UniqueJoined", at = ctx.now, uid = got.joinedUid, uniqueId = got.uniqueId })
	end
	return { ok = true, events = events }
end

-- プレイ時間の届いた段を全部受け取る（D-356。プレイ時間の画面だけで受け取る）
handlers.ClaimPlaytime = function(state, _cmd, ctx)
	local got, err = Playtime.claim(state, ctx.master, rngTaker(state))
	if got == nil then
		return fail(err or "NOTHING_TO_CLAIM")
	end
	return { ok = true, events = { { type = "PlaytimeClaimed", at = ctx.now, rewards = got, minutes = got.minutes } } }
end

-- レイドの受け取り待ちの宝箱を受け取る（D-356。レイドが終わったときのウィンドウ）
handlers.ClaimRaidReward = function(state, _cmd, ctx)
	local p = state.raidPending
	if p == nil or p.count <= 0 then
		return fail("NOTHING_TO_CLAIM")
	end
	state.raidPending = nil
	local spec = if p.chests then { chests = p.chests } else Raid.chestSpec(p.rank or 1, p.count, ctx.master)
	local got = Inbox.grant(state, spec, rngTaker(state), ctx.master)
	return {
		ok = true,
		events = { { type = "RaidRewardClaimed", at = ctx.now, eventSlot = p.eventSlot, rewards = got } },
	}
end

-- 受け取らずにウィンドウを閉じた：受け取り箱へ移す（D-356）
handlers.DismissRaidReward = function(state, _cmd, ctx)
	if state.raidPending == nil then
		return fail("NOTHING_TO_CLAIM")
	end
	local uids = raidPendingToInbox(state, ctx.now, ctx.master)
	return { ok = true, events = { { type = "RaidRewardToInbox", at = ctx.now, inboxUids = uids } } }
end

handlers.ClaimInbox = function(state, _cmd, ctx)
	if #state.inbox == 0 then
		return fail("INBOX_EMPTY")
	end
	local r = Inbox.claim(state, ctx.now, ctx.master)
	local events: { any } = {
		{
			type = "InboxClaimed",
			at = ctx.now,
			gold = r.gold,
			items = r.items,
			chests = r.chests, -- 宝箱の山ごとの数（ランクは出さない：D-087）
			remaining = r.remaining,
			blocked = r.blocked,
		},
	}
	for _, j in r.joined do
		table.insert(events, { type = "UniqueJoined", at = ctx.now, uid = j.uid, uniqueId = j.uniqueId })
	end
	return { ok = true, events = events }
end

-- フレンドの宝箱（05章 ClaimFriendReward、D-157, D-430）：友達の数はサーバーが数えて ctx.friendCount で渡す（M7b-5）
-- 受け取り箱には入れず、その場で宝箱の山へ入れる
handlers.ClaimFriendReward = function(state, _cmd, ctx)
	local ev, err = Friend.claim(state, ctx.now, ctx.friendCount or 0, rngTaker(state), ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

-- 紹介の報酬（05章 GrantReferral、D-157, D-180, D-192。サーバー専用）：受け取り箱へ入れる
--   role = "invitee"：招待された側（1回だけ。Friend.referralProgressReached に届いてから：D-192）
--   role = "inviter"：招待した側。userId は招待された人、deliveryId は届け物の id（同じ id は二度受け取らない）
-- Robux の購入（D-458）---------------------------------------------------------

-- 購入を渡す（サーバー専用：ProcessReceipt から）。同じ購入の番号は二度渡さない
handlers.GrantPurchase = function(state, cmd, ctx)
	local ev, err = Shop.grant(state, cmd.productId, cmd.purchaseId, ctx.now, ctx.master, cmd.ad == true)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

-- ゲームパスを持っているか書く（サーバー専用：Roblox に確かめた結果）
handlers.SetPass = function(state, cmd, ctx)
	local ev, err = Shop.setPass(state, cmd.passId, cmd.owned == true, ctx.now, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = if ev then { ev } else {} }
end

-- 勧めの窓を出した記録（1日1回まで：D-458）
handlers.MarkOffer = function(state, _cmd, ctx)
	local ev, err = Shop.markOffer(state, ctx.now)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

-- お気に入りを聞いた記録（D-462。Favorite・Later のどちらでも）
handlers.MarkFavorite = function(state, _cmd, ctx)
	local err = Engage.markFavorite(state, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = { { type = "FavoritePrompted", at = ctx.now } } }
end

-- 転生の比べる画面にコミュニティの入口を出した記録（D-462）
handlers.MarkCommunity = function(state, _cmd, ctx)
	local err = Engage.markCommunity(state, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = {} }
end

-- コミュニティに参加したお礼（D-462）。参加しているかはサーバーが Roblox に確かめて ctx.inCommunity で渡す
handlers.ClaimCommunity = function(state, _cmd, ctx)
	local ev, err = Engage.claimCommunity(state, ctx.inCommunity == true, ctx.now, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

-- VIP の毎日の受け取り
handlers.ClaimVip = function(state, _cmd, ctx)
	local ev, err = Shop.claimVip(state, ctx.now, ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

handlers.GrantReferral = function(state, cmd, ctx)
	if type(cmd.userId) ~= "number" then
		return fail("INVALID_USER")
	end
	local ev, err =
		Friend.grantReferral(state, cmd.role, cmd.userId, cmd.deliveryId, ctx.now, rngTaker(state), ctx.master)
	if err then
		return fail(err)
	end
	return { ok = true, events = { ev } }
end

Game.COMMANDS = {}
for name in handlers do
	table.insert(Game.COMMANDS, name)
end
table.sort(Game.COMMANDS)

-- 検証 → 変更。失敗したら state は一切変わらない（01章 §3）
function Game.execute(state: any, command: any, ctx: Ctx): Result
	local handler = handlers[command.type]
	if not handler then
		return fail("UNKNOWN_COMMAND")
	end
	local work = deepClone(state)
	local result = handler(work, command, ctx)
	if result.ok then
		for k in state do
			state[k] = nil
		end
		for k, v in work do
			state[k] = v
		end
	end
	return result
end

-- 届け物（D-180）：別の保存場所（サーバーが M7b-5 で持つ）から届いた物を受け取り箱へ入れる
-- delivery = { id, kind, fromUserId, at, data? }。kind = "referral" は紹介で招待した側への報酬
-- 戻り値：(状態を変えたか, events)。同じ id の届け物は二度受け取らない（変えずに false）。
-- false のとき（受け取り済み・週の上限・知らない種類）も、サーバーは届け物を消してよい
function Game.grantDelivery(state: any, delivery: any, ctx: Ctx): (boolean, { any })
	if type(delivery) ~= "table" or type(delivery.id) ~= "string" then
		return false, {}
	end
	if delivery.kind == "referral" then
		local r = Game.execute(
			state,
			{ type = "GrantReferral", role = "inviter", userId = delivery.fromUserId, deliveryId = delivery.id },
			ctx
		)
		return r.ok, r.events or {}
	end
	return false, {}
end

-- 読み取り ---------------------------------------------------------------

Game.query = {}

function Game.query.snapshot(state: any, uid: string, master: any)
	local adv = state.adventurers[uid]
	if not adv then
		return nil
	end
	local _, slot = Party.find(state, uid)
	return Formulas.memberSnapshot(Party.memberDef(state, adv, slot or 1), master)
end

function Game.query.partySnapshots(state: any, partyIndex: number, master: any)
	return Party.snapshots(state, partyIndex, master)
end

-- 送り出しの目安（D-352）：このパーティを今 dungeonId へ送ったときの段。本番の出発（planExpedition）と同じ入力で計算する。
-- rare なら日替わりの特性を当てず、宝箱の倍率をレアダンジョンのものにする（D-187・D-152）
function Game.query.forecast(
	state: any,
	partyIndex: number,
	dungeonId: string,
	master: any,
	now: number,
	rare: boolean?
)
	local snaps = Party.snapshots(state, partyIndex, master)
	if Tutorial.isCave(dungeonId, master) then
		-- チュートリアルの洞窟はその回の強さで出す（目安と結果が合う：D-374 ③）
		local _, row = Tutorial.nextAttempt(state, master)
		return Forecast.run(snaps, dungeonId, master, { bossMult = row.bossMult })
	end
	if GreatDungeon.isGreat(dungeonId, master) then
		-- 大型ダンジョン（D-441）：出発前は1層目、キャンプでは次の層を、持ち越した HP で計算する。日替わりは当てない
		local e = Game.query.expeditionOf(state, partyIndex)
		local g = if e and e.dungeonId == dungeonId then e.great else nil
		return Forecast.run(snaps, dungeonId, master, { layer = GreatDungeon.forecastLayer(g) })
	end
	return Forecast.run(snaps, dungeonId, master, {
		dailyTraitId = if rare then nil else DailyTrait.traitIdFor(dungeonId, now, master),
		chestMult = if rare then master.K.rareDungeonChestMult else nil,
	})
end

function Game.query.expeditionOf(state: any, partyIndex: number)
	for _, e in state.expeditions do
		if e.partyIndex == partyIndex then
			return e
		end
	end
	return nil
end

function Game.query.progress(e: any, now: number)
	return Expedition.progressAt(e.log, now)
end

function Game.query.warehouse(state: any)
	return { used = Inventory.warehouseUsage(state), size = state.expansions.warehouseSize }
end

function Game.query.sellPrice(item: any, master: any): number
	return Inventory.equipmentSellPrice(item, master)
end

-- 開封結果からの一括売却のボタンに出す、売る数と合計額（06章 §17、D-207）。BulkSell と同じ判定
function Game.query.bulkSellPreview(state: any, equipmentUids: { string }, master: any): any
	local targets, gold = Inventory.bulkSellTargets(state, equipmentUids, master, Power.gain)
	return { count = #targets, gold = gold, equipmentUids = targets }
end

-- 未開封の宝箱：普通のダンジョンの山ごとの数（プレイヤーに見せてよいのはこれだけ：D-087）
-- 開封の束の今の数（開封の画面：D-351）
function Game.query.chestBatch(state: any): AutoSell.Totals
	return AutoSell.totals(state)
end

function Game.query.chestsByDungeon(state: any, master: any): { any }
	local out = {}
	for _, list in { master.dungeonList, master.greatDungeonList } do -- 大型ダンジョンの山も（D-441）
		for _, d in list do
			local n = Chest.pileTotal(state, d.id)
			if n > 0 then
				table.insert(out, { dungeonId = d.id, count = n })
			end
		end
	end
	return out
end

-- 未開封の宝箱：宝箱の山ごとの数（D-087, D-166。レアリティは返さない）
-- 普通の山はダンジョンの順、続けて特別な宝箱の山を鍵の順に並べる
function Game.query.chestsByPile(state: any, master: any): { any }
	local out = {}
	for _, list in { master.dungeonList, master.greatDungeonList } do -- 大型ダンジョンの山は通常の後ろ（D-441）
		for _, d in list do
			local n = Chest.pileTotal(state, d.id)
			if n > 0 then
				table.insert(out, { pileKey = d.id, count = n })
			end
		end
	end
	local others = {}
	for key in state.chests do
		if not master.dungeons[key] then
			table.insert(others, key)
		end
	end
	table.sort(others)
	for _, key in others do
		local n = Chest.pileTotal(state, key)
		if n > 0 then
			table.insert(out, { pileKey = key, count = n })
		end
	end
	return out
end

-- 未開封の宝箱のランクごとの数。開発・自動プレイ用（プレイヤーに見せない：D-087）
function Game.query.chestsByRank(state: any, master: any): { number }
	return Chest.countByRank(state, master)
end

-- 今日・明日の日替わりの特性（D-156、06章 §16）。帯の順に { band, dungeonId, traitId }
function Game.query.dailyTraits(now: number, master: any): any
	local day = Calendar.dayIndex(now)
	return {
		today = DailyTrait.forDay(day, master),
		tomorrow = DailyTrait.forDay(day + 1, master),
		nextDayAt = Calendar.nextDayStart(now),
	}
end

-- 今週の訪問者（D-158, D-170）：雇用画面のバナー用
-- { uniqueId, chance（候補1人ごと）, candidateSlots, owned, weekIndex, nextWeekAt }
function Game.query.weeklyVisitor(state: any, now: number, master: any): any
	return Visitor.summary(state, now, master)
end

-- フレンドの宝箱（D-157, D-430）：たまった秒・受け取れる秒・今日受け取った回数・1日の上限・今押したときの宝箱の数
function Game.query.friend(state: any, now: number, friendCount: number, master: any): any
	local F = state.friend
	return {
		progress = F.progress or 0,
		interval = master.K.friendRewardIntervalSeconds,
		todayCount = if F.dayIndex == Calendar.dayIndex(now) then F.todayCount else 0,
		dailyCap = master.K.friendRewardDailyCap,
		chests = Friend.chestCount(friendCount, master),
		blocker = Friend.blocker(state, now, friendCount, master),
	}
end

-- 受け取り箱の中身（D-164）。宝箱は山ごとの数だけ（ランクは返さない：D-087）
function Game.query.inbox(state: any): { any }
	return Inbox.summary(state)
end

-- 今日・今週のクエスト（D-153）。{ daily = { entries, bonusDone }, weekly = ... }。entries の行に kind を添える
function Game.query.quests(state: any, master: any): any
	local out = {}
	for _, period in { "daily", "weekly" } do
		local book = state.quests[period]
		local entries = {}
		for _, e in book.entries do
			local row = master.quests[e.questId]
			table.insert(entries, {
				questId = e.questId,
				kind = if row then row.kind else nil,
				target = e.target,
				progress = e.progress,
				done = e.done,
				claimed = e.claimed == true, -- 受け取り済み（D-286）
			})
		end
		out[period] = { entries = entries, bonusDone = book.bonusDone, bonusClaimed = book.bonusClaimed == true }
	end
	return out
end

-- ログインボーナスのカレンダー（D-155・D-332・D-335）。day は次に受け取る位置、uniqueId は7日目のユニーク（いない・終わった後は nil）、
-- nextAt は次の日の始まり（明日の分が届く時刻）
function Game.query.loginCalendar(state: any, now: number, master: any): any
	local L = state.login
	local u = Login.uniqueFor(state, master)
	return {
		day = L.day,
		finished = Login.finished(state), -- 7日目まで受け取り終えた（D-332）
		nextAt = Calendar.nextDayStart(now), -- 次の日の始まり（明日の分が届く時刻。タイマー：D-335）
		receivedToday = L.lastDayIndex >= Calendar.dayIndex(now),
		claimable = Login.claimable(state, now), -- 今日の分をまだ受け取っていない（D-356：画面の Claim で受け取る）
		uniqueId = if u then u.id else nil,
	}
end

-- 今日のプレイ時間（D-154）
function Game.query.playtime(state: any, master: any): any
	local P = state.playtime
	local nextStep = Playtime.nextStep(state, master)
	return {
		seconds = P.seconds,
		capSeconds = master.K.playtimeDailyCapSeconds,
		claimedSteps = P.claimedSteps,
		reachedSteps = P.reachedSteps or P.claimedSteps, -- 今日届いた段の数（D-356）
		claimable = Playtime.claimable(state), -- 届いていてまだ受け取っていない段の数（D-356：プレイ時間の画面で受け取る）
		nextMinutes = if nextStep then nextStep.minutes else nil,
		nextRewards = if nextStep then nextStep.rewards else nil, -- 次の段の報酬（D-331 ①：あと何分で何がもらえるか）
		steps = Playtime.steps(state, master), -- 今日の段の一覧。宝箱は届く箱の数（D-479）
	}
end

-- そのダンジョンの初回踏破の報酬（D-329・D-331 ③）。踏破済みなら nil。{ items = { [itemId] = 数 } }
function Game.query.firstClearReward(state: any, dungeonId: string, master: any): any?
	if state.clearedDungeons[dungeonId] then
		return nil
	end
	return master.K.firstClearRewards
end

-- レアダンジョンのレアドロップ（D-329・D-331 ④・D-413）：
--   { drops = { { itemId, left（今日あと何個出うるか）, dailyCap } }, items = { [itemId] = 1（今日まだ出うるもの） }, left（合計） }
function Game.query.rareDrop(state: any, now: number, master: any): any
	local rec = state.rareDrop
	local today = rec and rec.day == Calendar.dayIndex(now)
	local drops, items, left = {}, {}, 0
	for _, rm in master.K.rareDungeonDrops do
		local used = if today then (rec.counts or {})[rm.itemId] or 0 else 0
		local n = math.max(0, rm.dailyCap - used)
		table.insert(drops, { itemId = rm.itemId, left = n, dailyCap = rm.dailyCap })
		if n > 0 then
			items[rm.itemId] = 1
		end
		left += n
	end
	return { drops = drops, items = items, left = left }
end

-- 休息ボーナスの残り秒（D-161）
-- 自動装備の提案（D-120・D-231 ⑨）：{ { advUid, slot, from, to } }。空なら付け替えるものがない
-- おまかせ編成の隊列と自動装備の提案（D-463 ②）。変わらなければ nil
function Game.query.bestParty(state: any, partyIndex: number, master: any): ({ string }?, { any })
	return Formation.preview(state, partyIndex, master)
end

function Game.query.autoEquipPlan(state: any, partyIndex: number, master: any): { any }
	return AutoEquip.plan(state, partyIndex, master)
end

-- 初回の誘導の済んだ段の数（D-244 ①）。保存がなく、もう一度でも帰還していれば（誘導の前からのセーブ）全部済んだ扱い
Game.GUIDE_DONE = 99
function Game.query.guideStep(state: any): number
	local saved = state.settings and state.settings.guideStep
	if saved then
		return saved
	end
	if state.stats and state.stats.firstReturnAt then
		return Game.GUIDE_DONE
	end
	return 0
end

-- 設定（保存がなければ StarterSet.preferences の初期値。D-117・D-237 ③）
function Game.query.preferences(state: any, master: any): any
	return Preferences.get(state, master)
end

-- 一覧の並べ方と一括売却の上限（保存がなければ StarterSet.listPrefs の初期値。D-117・D-231 ⑮）
function Game.query.listPrefs(state: any, master: any): any
	return ListPrefs.get(state, master)
end

-- 今と次のマップイベント（D-152、06章 §12）。全員共通。next は予告の時間に入るまで nil
--   { current = { eventSlot, kindId, kind, placeId, startAt, closeAt, open, closesIn }, next = { ..., startsIn }?, nextAt }
--   state を渡すと、そのプレイヤーに管理者が出したイベント（D-306）も見る
function Game.query.mapEvent(now: number, master: any, state: any?): any
	return MapEvent.status(now, master, state)
end

-- 旅の商人の品（D-152）。その時間帯のプレイヤーごとの品ぞろえと価格・買ったか
--   supplies の行（D-325・D-328）：{ itemIndex, itemId, count, price, stock（残りの在庫）, stockMax, bought（売り切れ） }
--   { eventSlot, open, items = { { baseId, rarity, grade, itemLevel, modifierIds, modifierValue, price, bought } } }
--   その時間帯が商人でなければ nil
function Game.query.merchant(state: any, eventSlot: number, now: number, master: any): any
	local ev = MapEvent.eventAt(eventSlot, master, state)
	if ev.kind ~= "merchant" then
		return nil
	end
	local bought = Merchant.boughtFor(state, eventSlot)
	-- items：装備（添字＝買うときの itemIndex）。supplies：数量限定の品（D-325。装備のあとに並ぶ。itemIndex で買う）
	local items, supplyRows = {}, {}
	for i, g in Merchant.offers(state, eventSlot, master) do
		if g.supply then
			table.insert(supplyRows, {
				itemIndex = i,
				itemId = g.supply.itemId,
				count = g.supply.count,
				price = g.price,
				stock = Merchant.supplyLeft(g, bought[i]), -- 残りの在庫（D-328。画面に出す）
				stockMax = g.supply.stock,
				bought = Merchant.supplyLeft(g, bought[i]) <= 0, -- 売り切れ
			})
		else
			local row = table.clone(g.item)
			row.price = g.price
			row.bought = bought[i] == true
			table.insert(items, row)
		end
	end
	-- open：買える（パーティが商人のところにいる：D-274）。partyIndex・arriveAt：向かった・とどまっているパーティ
	local e = Merchant.expeditionFor(state, eventSlot)
	return {
		eventSlot = eventSlot,
		open = e ~= nil and Merchant.isHere(e, now, master.K),
		partyIndex = if e then e.partyIndex else nil,
		arriveAt = if e then e.arriveAt else nil,
		travelSeconds = Merchant.travelSeconds(ev.placeId, master),
		items = items,
		supplies = supplyRows,
	}
end

-- マップに出ているレイドボス（D-275。Raid.presence）
function Game.query.raidPresence(state: any, now: number, master: any): { any }
	return Raid.presence(state, now, master)
end

-- その時間帯のイベント（全員共通。種類・場所：D-152）
function Game.query.mapEventAt(slot: number, master: any, state: any?): any
	return MapEvent.eventAt(slot, master, state)
end

-- マップに出ている商人（D-274。Merchant.presence）
function Game.query.merchantPresence(state: any, now: number, master: any): { any }
	return Merchant.presence(state, now, master)
end

-- マップに出ている伝説の鍛冶屋（D-484。Smith.presence）
function Game.query.smithPresence(state: any, now: number, master: any): { any }
	return Smith.presence(state, now, master)
end

-- マップに出ているレアダンジョンの祠（D-304。MapEvent.rarePresence）
function Game.query.rarePresence(state: any, now: number, master: any): { any }
	return MapEvent.rarePresence(state, now, master)
end

-- その装備の鍛冶1回の費用と確率（D-485）：{ gold, stones, success, great, down, fail }。最大のグレードなら nil
function Game.query.forgeQuote(state: any, equipmentUid: string, master: any): any?
	local item = state.equipment[equipmentUid]
	return if item then Smith.quote(item, master) else nil
end

-- 商人の場所までの片道秒（D-274）
function Game.query.merchantTravelSeconds(placeId: string, master: any): number
	return Merchant.travelSeconds(placeId, master)
end

-- レイドボスの進み具合（D-152。自分専用）。その時間帯がレイドでなければ nil
--   { eventSlot, hp, damage, defeated, parties（出発したパーティ）, arrived }。まだ誰も出発していなければ HP の見込みと damage = 0
function Game.query.raid(state: any, eventSlot: number, master: any): any
	if MapEvent.eventAt(eventSlot, master, state).kind ~= "raid" then
		return nil
	end
	local r = Raid.stateFor(state, eventSlot)
	if r then
		return table.clone(r)
	end
	return {
		eventSlot = eventSlot,
		rank = Raid.rank(state), -- 段位（D-412）
		hp = Raid.hp(state, eventSlot, master),
		damage = 0,
		defeated = false,
		parties = {},
		arrived = 0,
	}
end

-- レアダンジョンの行き先（D-152, D-171, D-185）：{ dungeonId（強さ）, pileKey（宝箱の山）, joined（出発済みのパーティ番号）,
--   distance（片道の距離＝水晶の祠の場所の距離：D-399） }
function Game.query.rareDungeon(state: any, eventSlot: number, master: any): any
	local t = MapEvent.rareDungeonTarget(state, master)
	local joined = {}
	for k, v in state.rareDungeonSlots or {} do
		if v == eventSlot then
			table.insert(joined, tonumber(k))
		end
	end
	table.sort(joined)
	local distance = MapEvent.placeDistance(MapEvent.eventAt(eventSlot, master, state).placeId, master)
	return { dungeonId = t.dungeonId, pileKey = t.pileKey, joined = joined, distance = distance }
end

-- レイドのパーティのダメージの見込み（出発したときに入るダメージ。D-152）
function Game.query.raidDamage(state: any, partyIndex: number, master: any): number
	return Raid.damage(Party.snapshots(state, partyIndex, master), master.K)
end

function Game.query.trainingQuote(state: any, uid: string, targetLevel: number, master: any)
	return Training.quote(state, state.adventurers[uid], targetLevel, master)
end

function Game.query.trainingSessionCost(level: number, master: any): number
	return Training.sessionCost(level, master.K)
end

function Game.query.rebirthCost(state: any, uid: string, master: any): number
	return Rebirth.cost(state.adventurers[uid], master)
end

function Game.query.expToNext(level: number, master: any, rebirthCount: number?, jobId: string?): number
	return Formulas.expToNext(level, master.K, rebirthCount, Formulas.jobExpMult(jobId, master))
end

-- 通知の許可の画面を今出すか（D-196 ③）："firstReturn" / "loginDay2" / nil
function Game.query.notifyPromptDue(state: any): string?
	return Notify.promptDue(state)
end

-- お気に入り・コミュニティを勧める（D-462）
function Game.query.engage(state: any, master: any): any
	return {
		favoriteDue = Engage.favoriteDue(state, master),
		communityOffer = Engage.communityOffer(state, master),
		communityClaimable = Engage.communityClaimable(state),
	}
end

return Game
