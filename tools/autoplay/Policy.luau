--!strict
-- 自動プレイヤーの方針（docs/system/09_cli_sim_autoplay.md §3）
-- greedy：行ける中で1秒あたりの経験値が最も多いダンジョンへ。良い装備は即装備、不要品は売却、
--         買える拡張はすぐ買う、パーティは雇用で埋める、上限レベルに達したら転生する（費用が払えれば）。
--         遅れている冒険者には修練の護符を持たせ（D-082）、余ったゴールドでトレーニングする（D-076）。
-- M7b-6：受け取り箱を受け取る（D-164）、開封のあとに一括売却（D-167）、フレンドボタン（D-157。友達の数は ctx.friendCount）、
--         マップイベント（D-152）は出ている時間帯に空いているパーティをレアダンジョン・レイドへ、商人は余裕があれば買う。
--         クエスト・ログインボーナス・プレイ時間・今週の訪問者は、ふだんの行動と advance で自然に進む。

local Expedition = require("../../src/core/Expedition")
local Formulas = require("../../src/core/Formulas")
local Game = require("../../src/core/Game")
local GreatDungeon = require("../../src/core/GreatDungeon")
local Growth = require("../../src/core/Growth")
local JobChange = require("../../src/core/JobChange")
local Requirement = require("../../src/core/Requirement")
local Inventory = require("../../src/core/Inventory")
local Party = require("../../src/core/Party")
local Rebirth = require("../../src/core/Rebirth")
local Rng = require("../../src/core/Rng")
local Training = require("../../src/core/Training")
local Flow = require("./Flow")

local Policy = {}

-- 方針ごとの設定（docs/system/09_cli_sim_autoplay.md §3）
--   greedy    行ける中で1秒あたりの経験値が最も多い所（踏破率50%以上）。雇用は無料の引き直しのみ
--   cautious  踏破率80%以上の所だけ。未踏破への挑戦も70%以上から
--   collector 雇用でもチケットを使って粘る（合計192以上が出るまで。HP 込み：D-404、1人あたり最大30枚）。転生の目標も高め
--   player    人に近い型（D-405 ③の序盤の時刻を測る）：行き先は一番新しい未踏破（見込みが絶望でなければ）、
--             転生の引き直しをしない、トレーニングをしない。ほかは greedy と同じ
local PRESETS = {
	greedy = {
		clearMin = 0.5,
		pushMin = 0.4,
		hireGood = 167,
		hireTickets = 0,
		rebirthGood = 0.7,
		newest = false,
		noReroll = false,
		noTrain = false,
	},
	cautious = {
		clearMin = 0.8,
		pushMin = 0.7,
		hireGood = 167,
		hireTickets = 0,
		rebirthGood = 0.7,
		newest = false,
		noReroll = false,
		noTrain = false,
	},
	collector = {
		clearMin = 0.5,
		pushMin = 0.4,
		hireGood = 192,
		hireTickets = 30,
		rebirthGood = 0.75,
		newest = false,
		noReroll = false,
		noTrain = false,
	},
	player = {
		clearMin = 0.5,
		pushMin = 0.4,
		hireGood = 167,
		hireTickets = 0,
		rebirthGood = 0.7,
		newest = true,
		noReroll = true,
		noTrain = true,
	},
}
local params = PRESETS.greedy

function Policy.use(name: string)
	assert(PRESETS[name], `未知の方針: {name}`)
	params = PRESETS[name]
end

local LINE_ORDER = { warrior = 1, scout = 2, mage = 3, support = 4 }
local WANT_LINES = { "warrior", "scout", "mage", "support" }
local EXPANSION_PRIORITY = { "exp_party", "exp_warehouse", "exp_roster", "exp_training", "exp_candidate" }
-- トレーニングに使うのは「転生の備え」を除いた所持金のこの割合まで
local TRAIN_BUDGET_SHARE = 0.5

export type Ctx = { now: number, master: any, online: boolean, friendCount: number? }

-- 行動の設定（試し方の設定で、ゲームの数値ではない。tools/autoplay/Schedule.luau の behavior を Policy.configure で入れる）
local behavior: { [string]: any } = {
	mapEvents = true,
	merchant = true,
	smith = true, -- 伝説の鍛冶屋（D-484）
	smithBudgetShare = 0.3,
	smithStoneStock = 30,
	merchantBudgetShare = 0.3,
	bulkSell = true,
	faceItemShare = 0,
	great = false, -- 大型ダンジョンに挑み、指南書で転職する（終盤の計測。成績表の目標は false で測る）
	greatMinutesPerDay = 30, -- 大型ダンジョンに使う1日の上限（分）。これを過ぎたら新しく出さない
	chaseQuests = false, -- 出ているクエストの雇用・トレーニングを、要らなくてもこなす（D-434 の計測）
}

function Policy.configure(b: { [string]: any })
	for k, v in b do
		behavior[k] = v
	end
end

-- 報酬の入手先を数えるための聞き手（tools/autoplay/Ledger.luau）。listener(state, cmd, result, extra)
--   extra：ClaimInbox は受け取る前の受け取り箱、Sell / BulkSell は売る前の売却額（uid → ゴールド）
local listener: ((any, any, any, any, number?) -> ())? = nil
function Policy.setListener(fn: ((any, any, any, any, number?) -> ())?)
	listener = fn
end

-- 供給と消費の記録（tools/autoplay/Flow.luau）。nil なら記録しない
local flow: any = nil
function Policy.setFlow(f: any)
	flow = f
end

-- 装備の点（下で定義。exec が装備の更新の幅を記録するのに使う）
local itemScore: (item: any, master: any) -> number

local function exec(state: any, cmd: any, ctx: Ctx): any
	local extra = nil
	if listener then
		if cmd.type == "Equip" then
			-- 装備の更新の幅（D-405 ⑤の計測）：同じ枠の今の装備と新しい装備の点
			local adv = state.adventurers[cmd.adventurerUid]
			local e = state.equipment[cmd.equipmentUid]
			if adv and e then
				local cur = adv.equipment[ctx.master.equipmentBases[e.baseId].slot]
				local old = if cur then state.equipment[cur] else nil
				extra = {
					oldScore = if old then itemScore(old, ctx.master) else nil,
					newScore = itemScore(e, ctx.master),
				}
			end
		elseif cmd.type == "ClaimInbox" then
			extra = table.clone(state.inbox)
		elseif cmd.type == "Sell" or cmd.type == "BulkSell" then
			extra = {}
			for _, uid in cmd.equipmentUids or {} do
				local e = state.equipment[uid]
				if e then
					extra[uid] = Game.query.sellPrice(e, ctx.master)
				end
			end
		end
	end
	local before = if flow then Flow.snapshot(flow, state) else nil
	local r = Game.execute(state, cmd, ctx)
	if before then
		if r.ok then
			Flow.record(flow, before, state, cmd.type)
		else
			Flow.failed(flow, cmd.type, r.error)
		end
	end
	if listener and r.ok then
		(listener :: any)(state, cmd, r, extra, ctx.now) -- 5つ目は時刻（MX の出来事の記録用）
	end
	return r
end

-- 装備の評価（性能値の合計 × 倍率）
function itemScore(item: any, master: any): number
	local base = master.equipmentBases[item.baseId]
	local raw = (base.atk or 0) + (base.pdef or 0) + (base.mdef or 0)
	for _, v in base.stats or {} do
		raw += v
	end
	local s = raw * Formulas.equipMult(item.rarity, item.grade, item.itemLevel or 1, master.K)
	if item.modifierIds then
		s *= 1.05 ^ #item.modifierIds -- エンチャントは複数つく（D-410）
	end
	return s
end
Policy.itemScore = itemScore

-- 開けられる宝箱の山を、まとめ開き（D-089）で開けられるだけ開ける
-- 1回のまとめ開きのあとに、出た装備のうち「今の装備より弱い」ものを一括売却する（D-167, D-175。修飾語つきも：D-207）
local function openAll(state: any, ctx: Ctx)
	for _, c in Game.query.chestsByPile(state, ctx.master) do
		for _ = 1, 1000 do
			local r = exec(state, { type = "OpenChests", pileKey = c.pileKey }, ctx)
			if not r.ok then
				break
			end
			if behavior.bulkSell then
				local uids = {}
				for _, ev in r.events do
					if ev.type == "ChestsOpened" then
						for _, list in { ev.normal, ev.special } do
							for _, res in list do
								for _, uid in res.equipmentUids do
									table.insert(uids, uid)
								end
							end
						end
					end
				end
				if #uids > 0 then
					exec(state, { type = "BulkSell", equipmentUids = uids }, ctx) -- 弱い品がなければ失敗するだけ
				end
			end
		end
	end
end

-- パーティが持ち帰った宝箱（D-302）を宝箱の山へ移す。オンライン中の帰還の宝箱は山に入らずパーティが持つので、
-- 開ける前に毎回移す（前の作り＝帰還のときに山へ入る、と同じ時機で開ける）
local function claimHauls(state: any, ctx: Ctx)
	for i, p in state.parties do
		if p.haul then
			exec(state, { type = "ClaimHaul", partyIndex = i }, ctx)
		end
	end
end

-- 受け取り箱をまとめて受け取る（D-164）。ログイン・プレイ時間・レイドの受け取りもここ（D-356）。達成したクエストとボーナスもここで受け取る（D-286：受け取り箱を通らない）
local function claimInbox(state: any, ctx: Ctx)
	-- ログインボーナス・プレイ時間・レイドはそれぞれの画面で受け取る（D-356：受け取り箱を通らない）
	if Game.query.loginCalendar(state, ctx.now, ctx.master).claimable then
		exec(state, { type = "ClaimLogin" }, ctx)
	end
	if Game.query.playtime(state, ctx.master).claimable > 0 then
		exec(state, { type = "ClaimPlaytime" }, ctx)
	end
	if state.raidPending then
		exec(state, { type = "ClaimRaidReward" }, ctx)
	end
	if #state.inbox > 0 then
		exec(state, { type = "ClaimInbox" }, ctx)
	end
	for _, period in { "daily", "weekly" } do
		local book = state.quests and state.quests[period]
		if book then
			for _, entry in book.entries do
				if entry.done and not entry.claimed then
					exec(state, { type = "ClaimQuest", period = period, questId = entry.questId }, ctx)
				end
			end
			if book.bonusDone and not book.bonusClaimed then
				exec(state, { type = "ClaimQuestBonus", period = period }, ctx)
			end
		end
	end
end

-- フレンドボタン（D-157）：友達がいる想定（ctx.friendCount > 0）のときだけ、押せるなら押す
local function pressFriend(state: any, ctx: Ctx)
	local n = ctx.friendCount or 0
	if n > 0 and Game.query.friend(state, ctx.now, n, ctx.master).blocker == nil then
		exec(state, { type = "ClaimFriendReward" }, ctx)
	end
end

-- 遅れている冒険者（最も進んだ人より転生回数が2以上少ない）
local function isCatchingUp(state: any, adv: any): boolean
	local maxReb = 0
	for _, a in state.adventurers do
		maxReb = math.max(maxReb, a.rebirthCount)
	end
	return adv.rebirthCount <= maxReb - 2
end

local function equipBest(state: any, ctx: Ctx)
	local master = ctx.master
	-- 表の読み出し順に任せない（uid の順）。core は操作のたびに状態を複製するので、読み出し順は操作の数で変わる
	local uids = {}
	for uid in state.adventurers do
		table.insert(uids, uid)
	end
	table.sort(uids)
	for _, uid in uids do
		local adv = state.adventurers[uid]
		if adv and not Party.isAdventurerBusy(state, uid) then
			local catching = isCatchingUp(state, adv)
			for _, slot in Inventory.SLOTS do
				adv = state.adventurers[uid]
				local cur = adv.equipment[slot]
				local function score(e: any): number
					if catching and slot == "sub" then
						-- 遅れている人は補助枠に経験値補正を優先（D-082）
						return Formulas.equipExpPct(e, master) * 10000 + itemScore(e, master)
					end
					return itemScore(e, master)
				end
				local curScore = if cur then score(state.equipment[cur]) else -1
				local best, bestScore = nil, curScore
				for euid, e in state.equipment do
					if e.equippedBy == nil and master.equipmentBases[e.baseId].slot == slot then
						if Inventory.canEquip(adv.jobId, e.baseId, master) then
							local sc = score(e)
							-- 同じ点数なら uid の小さい方（読み出し順に任せない）
							if sc > bestScore or (sc == bestScore and best ~= nil and euid < best) then
								best, bestScore = euid, sc
							end
						end
					end
				end
				if best then
					exec(state, { type = "Equip", adventurerUid = uid, equipmentUid = best }, ctx)
				end
			end
		end
	end
end

-- 倉庫の装備は「枠×種類ごとに上位2個」だけ残して売る
local function sellJunk(state: any, ctx: Ctx)
	local master = ctx.master
	local groups = {}
	for uid, e in state.equipment do
		if e.equippedBy == nil and not e.locked then
			local b = master.equipmentBases[e.baseId]
			local key = b.slot .. ":" .. b.kind .. (if b.expPct then ":exp" else "")
			groups[key] = groups[key] or {}
			table.insert(groups[key], { uid = uid, score = itemScore(e, master) })
		end
	end
	local toSell = {}
	for _, list in groups do
		table.sort(list, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return a.uid < b.uid -- 同じ点数なら uid の順（読み出し順に任せない）
		end)
		for i = 3, #list do
			table.insert(toSell, list[i].uid)
		end
	end
	if #toSell > 0 then
		exec(state, { type = "Sell", equipmentUids = toSell }, ctx)
	end
	-- 売却用アイテム（素材）は手に入れたときに自動で売られる（D-167）
end

local function buyExpansions(state: any, ctx: Ctx)
	local bought = true
	while bought do
		bought = false
		for _, id in EXPANSION_PRIORITY do
			local r = exec(state, { type = "BuyExpansion", expansionId = id }, ctx)
			if r.ok then
				bought = true
			end
		end
	end
end

-- 加算分の上限比（4項目の平均。D-074 の「良い結果」の定義）
local function bonusRatio(bonus: any, maxs: any): number
	local sum, n = 0, 0
	for _, k in { "str", "mag", "agi", "dex" } do
		if maxs[k] > 0 then
			sum += bonus[k] / maxs[k]
			n += 1
		end
	end
	return if n > 0 then sum / n else 1
end

-- 転生：無料3回＋チケットを「残りの枚数 ÷ 上限に達した人数」まで使い、合計の高い方を採用
local function rebirthCapped(state: any, ctx: Ctx, stats: any)
	local capped = {}
	for uid, a in state.adventurers do
		if
			Rebirth.canRebirth(a, ctx.master) == nil -- 上限に届いていて、転生で上限が伸びる（職の上限：D-450）
			and not Party.isAdventurerBusy(state, uid)
		then
			table.insert(capped, uid)
		end
	end
	table.sort(capped)
	for i, uid in capped do
		-- 顔の道具（D-322・D-405 ⑥）：転生のうち faceItemShare の割合で「顔を残したい（ロケット）／気に入る顔を
		-- 引き直したい（手鏡）」と考える。ロケットがあれば残し、なければ手鏡で1回引き直し、どちらもなければ不足と数える。
		-- 割合は乱数を使わず、転生のたびに足して1に届いたら使う（ユニークは顔が決まっているので数えない）
		stats.face = stats.face or { acc = 0, wanted = 0, lockets = 0, mirrors = 0, short = 0 }
		local face = stats.face
		local wantFace = false
		if behavior.faceItemShare > 0 and not state.adventurers[uid].uniqueId then
			wantFace = face.acc + behavior.faceItemShare >= 1 - 1e-9
		end
		local keep = wantFace and (state.items.itm_potion_appearance_keep or 0) > 0
		if not exec(state, { type = "RebirthStart", adventurerUid = uid, keepAppearance = keep }, ctx).ok then
			continue -- 転生費用が足りなければ待つ（D-080）
		end
		if behavior.faceItemShare > 0 and not state.adventurers[uid].uniqueId then
			face.acc += behavior.faceItemShare
			if wantFace then
				face.acc -= 1
				face.wanted += 1
				if keep then
					face.lockets += 1
				elseif exec(state, { type = "RebirthAppearanceReroll" }, ctx).ok then
					face.mirrors += 1
				else
					face.short += 1
				end
			end
		end
		exec(state, { type = "RebirthAppearanceChoose" }, ctx) -- D-322：顔は今のものに決める
		-- D-086：上限比の平均が rebirthGood 以上の結果が出たらその場で採用。予算を使い切ったら前回・今回の良い方
		local budget = if params.noReroll
			then -1 -- 人に近い型は引き直さない
			else ctx.master.K.rebirthFreeRerolls + math.floor(
				(state.items.itm_slot_ticket or 0) / (#capped - i + 1)
			)
		local which = nil
		for _ = 0, budget do
			local r = state.rebirthSession
			if bonusRatio(r.currentBonus, r.bonusMax) >= params.rebirthGood then
				which = "current"
				break
			end
			if not exec(state, { type = "RebirthReroll" }, ctx).ok then
				break
			end
			stats.rebirthRerolls += 1
		end
		local r = state.rebirthSession
		if which == nil then
			which = "current"
			if r.previousBonus and Rebirth.total(r.previousBonus) > Rebirth.total(r.currentBonus) then
				which = "previous"
			end
		end
		exec(state, { type = "RebirthChoose", which = which }, ctx)
		stats.rebirths += 1
		local adv = state.adventurers[uid]
		if adv.rebirthCount > stats.maxRebirth then
			stats.maxRebirth = adv.rebirthCount
			table.insert(stats.timeline, { at = ctx.now, what = `初めて転生{adv.rebirthCount}回目に到達` })
		end
	end
end

local function rosterCount(state: any): number
	local n = 0
	for _ in state.adventurers do
		n += 1
	end
	return n
end

-- 転生の備え：上限まで残り10レベル以内の人の転生費用の合計＋条件を満たしたパーティ枠の費用
local function rebirthReserve(state: any, master: any): number
	local sum = 0
	for _, id in { "exp_party" } do
		local step = Game.nextExpansionStep(state, id, master)
		if step and Requirement.met(state, step.requires) then -- D-414
			sum += step.gold
		end
	end
	for _, a in state.adventurers do
		if a.levelCap < master.K.levelCapMax and a.level >= a.levelCap - 10 then
			sum += Rebirth.cost(a, master)
		end
	end
	return sum
end

-- 商人の計測（D-198 の価格倍率の見直し用。行動には使わない）
local merchantSeen: { [number]: boolean } = {}
local shopAt: (state: any, ctx: Ctx, eventSlot: number) -> ()
local merchantStats = { offers = 0, priceSum = 0, upgrades = 0, affordable = 0, bought = 0, spent = 0 }
Policy.merchantStats = merchantStats

-- 旅の商人（D-152, D-274）：今の時間帯が商人で、まだ送っていなければ、空いているパーティ（番号の大きい方）を送る。
-- 着いたら、誰かの今の装備より良い品を、予算（転生の備えを除いた所持金 × merchantBudgetShare）内で買い、すぐ帰る（Leave）
local function buyFromMerchant(state: any, ctx: Ctx)
	if not behavior.merchant then
		return
	end
	local master = ctx.master
	local cur = Game.query.mapEvent(ctx.now, master, state).current
	if cur.kind == "merchant" and cur.open then
		for i = #state.parties, 1, -1 do
			if not Party.isBusy(state, i) and not Party.isEmpty(state.parties[i]) then
				if exec(state, { type = "DispatchEvent", partyIndex = i, eventSlot = cur.eventSlot }, ctx).ok then
					break
				end
			end
		end
	end
	for _, p in Game.query.merchantPresence(state, ctx.now, master) do
		if p.phase == "here" then
			shopAt(state, ctx, p.eventSlot)
			exec(state, { type = "LeaveMerchant", partyIndex = p.partyIndex }, ctx)
		end
	end
end

-- 商人のところで買う（パーティが着いている時間帯）
shopAt = function(state: any, ctx: Ctx, eventSlot: number)
	local master = ctx.master
	local cur = { eventSlot = eventSlot }
	local m = Game.query.merchant(state, eventSlot, ctx.now, master)
	if not m or not m.open then
		return
	end
	-- 測るだけ（行動は変えない）：品を見た回数・そのうち誰かの装備より良い品・予算内だった品・買った品と額
	local seen = merchantSeen[cur.eventSlot] == nil
	merchantSeen[cur.eventSlot] = true
	for i, item in m.items do
		if not item.bought then
			local budget = (state.gold - rebirthReserve(state, master)) * behavior.merchantBudgetShare
			local slot = master.equipmentBases[item.baseId].slot
			local sc = itemScore(item, master)
			local upgrade = false
			for _, a in state.adventurers do
				if Inventory.canEquip(a.jobId, item.baseId, master) then
					local eq = a.equipment[slot]
					if eq == nil or itemScore(state.equipment[eq], master) < sc then
						upgrade = true
						break
					end
				end
			end
			if seen then
				merchantStats.offers += 1
				merchantStats.priceSum += item.price
				if upgrade then
					merchantStats.upgrades += 1
					if item.price <= budget then
						merchantStats.affordable += 1
					end
				end
			end
			if item.price <= budget and upgrade then
				local r = exec(state, { type = "BuyFromMerchant", eventSlot = cur.eventSlot, itemIndex = i }, ctx)
				if r.ok then
					merchantStats.bought += 1
					merchantStats.spent += item.price
				end
			end
		end
	end
	-- 数量限定の品（D-325・D-328）：在庫が残っていて予算内なら、1つずつ買い続ける
	for _, sup in m.supplies or {} do
		for _ = 1, sup.stock do
			local budget = (state.gold - rebirthReserve(state, master)) * behavior.merchantBudgetShare
			local enough = sup.itemId == master.K.smith.stoneItemId
				and (state.items[sup.itemId] or 0) >= behavior.smithStoneStock -- 強化石は足りている間は買わない
			if sup.price > budget or enough then
				break
			end
			local r =
				exec(state, { type = "BuyFromMerchant", eventSlot = cur.eventSlot, itemIndex = sup.itemIndex }, ctx)
			if not r.ok then
				break
			end
		end
	end
end

-- 鍛冶（D-485）：パーティが付けている装備から、費用の割に強くなる品を選んで続ける。
-- 予算は所持金 × smithBudgetShare（転生の備えは除かない：来るのがまれなので、来たら少しは使う）
local FORGE_SLOT_WEIGHT = { weapon = 0.55, armor = 0.2, sub = 0.2 }
local function forgeAt(state: any, ctx: Ctx, partyIndex: number, left: number)
	local master = ctx.master
	local K = master.K
	for _ = 1, left do
		local budget = state.gold * behavior.smithBudgetShare
		local best, bestValue = nil, 0
		for _, p in state.parties do
			for _, uid in p.slots do
				local adv = if uid ~= Party.EMPTY then state.adventurers[uid] else nil
				for slot, weight in FORGE_SLOT_WEIGHT do
					local itemUid = if adv then adv.equipment[slot] else nil
					local item = if itemUid then state.equipment[itemUid] else nil
					local q = if item then Game.query.forgeQuote(state, item.uid, master) else nil
					if q and q.gold <= budget then
						local power = K.equipRarityMult[item.rarity] * K.equipTierMult ^ ((item.itemLevel or 1) - 1)
						local v = weight * (q.success + 2 * q.great - q.down) * power / math.sqrt(q.gold)
						if v > bestValue or (v == bestValue and best and item.uid < best) then
							best, bestValue = item.uid, v
						end
					end
				end
			end
		end
		if best == nil then
			return
		end
		if not exec(state, { type = "Forge", partyIndex = partyIndex, equipmentUid = best }, ctx).ok then
			return
		end
	end
end

-- 伝説の鍛冶屋（D-484）：出ていれば空いているパーティを送り、着いたら鍛冶をして帰る。強化石がなければ送らない
local function visitSmith(state: any, ctx: Ctx)
	local master = ctx.master
	if not behavior.smith or state.smith == nil then
		return
	end
	for _, s in Game.query.smithPresence(state, ctx.now, master) do
		if s.phase == "open" and (state.items[master.K.smith.stoneItemId] or 0) > 0 then
			for i = #state.parties, 1, -1 do
				if not Party.isBusy(state, i) and not Party.isEmpty(state.parties[i]) then
					if exec(state, { type = "DispatchEvent", partyIndex = i, eventSlot = s.eventSlot }, ctx).ok then
						break
					end
				end
			end
		elseif s.phase == "here" then
			forgeAt(state, ctx, s.partyIndex, s.left)
			exec(state, { type = "LeaveSmith", partyIndex = s.partyIndex }, ctx) -- 5回行ったあとはもう帰り始めている（失敗してよい）
		end
	end
end

-- 今の時間帯のマップイベントがレアダンジョン・レイドで出発できるなら、その時間帯（nil なら出ていない）
local function openEventSlot(state: any, ctx: Ctx): number?
	if not behavior.mapEvents then
		return nil
	end
	local cur = Game.query.mapEvent(ctx.now, ctx.master, state).current
	if cur.open and (cur.kind == "rareDungeon" or cur.kind == "raid") then
		return cur.eventSlot
	end
	return nil
end

-- トレーニング（D-076）：レベルの低い人から、予算内で上げられるところまで
local function trainBehind(state: any, ctx: Ctx, stats: any)
	if params.noTrain then
		return -- 人に近い型はトレーニングをしない
	end
	local master = ctx.master
	local list = {}
	for uid, a in state.adventurers do
		if
			not Party.isAdventurerBusy(state, uid)
			and not (state.rebirthSession and state.rebirthSession.adventurerUid == uid)
			and a.level < Training.levelCap(a, state, master)
		then
			table.insert(list, uid)
		end
	end
	table.sort(list, function(x, y)
		local a, b = state.adventurers[x], state.adventurers[y]
		if a.level ~= b.level then
			return a.level < b.level
		end
		return x < y
	end)
	for _, uid in list do
		local budget = math.floor((state.gold - rebirthReserve(state, master)) * TRAIN_BUDGET_SHARE)
		if budget <= 0 then
			return
		end
		local adv = state.adventurers[uid]
		local cap = Training.levelCap(adv, state, master)
		-- 予算で届く最も高いレベル（二分探索）
		local lo, hi, best = adv.level + 1, cap, nil
		while lo <= hi do
			local mid = (lo + hi) // 2
			local q = Training.quote(state, adv, mid, master)
			if q.gold <= budget then
				best, lo = q, mid + 1
			else
				hi = mid - 1
			end
		end
		if best and best.sessions > 0 then
			local r = exec(state, { type = "Train", adventurerUid = uid, sessions = best.sessions }, ctx)
			if r.ok then
				stats.trainedLevels += r.events[1].levelsGained
			end
		end
	end
end

-- 1人雇う（足りない系統を優先。ユニークがいればユニーク）
local function hireOne(state: any, ctx: Ctx, stats: any): boolean
	local master = ctx.master
	do
		-- 足りない系統を数える
		local have = { warrior = 0, scout = 0, mage = 0, support = 0 }
		for _, a in state.adventurers do
			local line = master.jobs[a.jobId].line
			have[line] += 1
		end
		local wantLine = "warrior"
		local fewest = math.huge
		for _, l in WANT_LINES do
			if have[l] < fewest then
				fewest, wantLine = have[l], l
			end
		end
		if not exec(state, { type = "HireStart" }, ctx).ok then
			return false
		end
		local pick = 1
		for i, c in state.hireSession.candidates do
			if c.kind == "unique" or master.jobs[c.jobId].line == wantLine then
				pick = i
				if c.kind == "unique" then
					break
				end
			end
		end
		exec(state, { type = "HirePick", candidateIndex = pick }, ctx)
		-- D-086：合計が hireGood 以上ならその場で採用。無料の引き直しを使い切ったら前回・今回の良い方
		local which = nil
		for _ = 0, master.K.hireFreeRerolls + params.hireTickets do
			local h = state.hireSession
			if h.currentRoll and Rebirth.total(h.currentRoll) >= params.hireGood then
				which = "current"
				break
			end
			if not exec(state, { type = "HireReroll" }, ctx).ok then
				break
			end
			stats.hireRerolls = (stats.hireRerolls or 0) + 1
		end
		local h = state.hireSession
		if which == nil then
			which = "current"
			if h.previousRoll and Rebirth.total(h.previousRoll) > Rebirth.total(h.currentRoll) then
				which = "previous"
			end
		end
		exec(state, { type = "HireChoose", which = which }, ctx)
		stats.hired += 1
	end
	return true
end

local function hireIfNeeded(state: any, ctx: Ctx, stats: any)
	local master = ctx.master
	local need = state.expansions.partySlots * Party.SIZE
	while rosterCount(state) < math.min(need, state.expansions.rosterSize) and state.gold >= master.K.hireCost do
		if not hireOne(state, ctx, stats) then
			break
		end
	end
end

-- 出ているクエストの雇用・トレーニングをこなす（behavior.chaseQuests。人はお題を見て動く：D-434 の計測）
--   雇用：枠に空きがあり、ゴールドが足りれば残りの人数を雇う。トレーニング：レベルの低い順に、残りの回数ぶん
local function chaseQuests(state: any, ctx: Ctx, stats: any)
	if not behavior.chaseQuests or state.quests == nil then
		return
	end
	local master = ctx.master
	for _, period in { "daily", "weekly" } do
		for _, entry in state.quests[period].entries do
			local row = master.quests[entry.questId]
			local left = entry.target - entry.progress
			if row and not entry.done and left > 0 then
				if row.kind == "hires" then
					for _ = 1, left do
						if rosterCount(state) >= state.expansions.rosterSize or state.gold < master.K.hireCost then
							break
						end
						if not hireOne(state, ctx, stats) then
							break
						end
					end
				elseif row.kind == "trainings" then
					local list = {}
					for uid, a in state.adventurers do
						if
							not Party.isAdventurerBusy(state, uid)
							and not (state.rebirthSession and state.rebirthSession.adventurerUid == uid)
							and a.level < Training.levelCap(a, state, master)
						then
							table.insert(list, uid)
						end
					end
					table.sort(list, function(x, y)
						return state.adventurers[x].level < state.adventurers[y].level
					end)
					for _, uid in list do
						if left <= 0 then
							break
						end
						local r = exec(state, { type = "Train", adventurerUid = uid, sessions = left }, ctx)
						if r.ok then
							left -= r.events[1].sessions
							stats.trainedLevels += r.events[1].levelsGained
						end
					end
				end
			end
		end
	end
end

-- 空いている冒険者をパーティに入れ、系統の順（戦士系→探索系→魔法系→支援系）に並べる
local function arrangeParties(state: any, ctx: Ctx)
	local master = ctx.master
	local free = {}
	for uid in state.adventurers do
		if Party.find(state, uid) == nil then
			table.insert(free, uid)
		end
	end
	table.sort(free)
	for i = 1, #state.parties do
		if not Party.isBusy(state, i) and not state.rebirthSession then
			local members = {}
			for slot = 1, Party.SIZE do
				local uid = state.parties[i].slots[slot]
				if uid ~= Party.EMPTY then
					table.insert(members, uid)
				end
			end
			while #members < Party.SIZE and #free > 0 do
				table.insert(members, table.remove(free, 1))
			end
			table.sort(members, function(a, b)
				local la = LINE_ORDER[master.jobs[state.adventurers[a].jobId].line]
				local lb = LINE_ORDER[master.jobs[state.adventurers[b].jobId].line]
				if la ~= lb then
					return la < lb
				end
				return a < b
			end)
			for slot = 1, Party.SIZE do
				exec(state, { type = "SetPartySlot", partyIndex = i, slot = slot }, ctx)
			end
			for slot, uid in members do
				exec(state, { type = "SetPartySlot", partyIndex = i, slot = slot, adventurerUid = uid }, ctx)
			end
		end
	end
end

-- 行き先：踏破率50%以上で1秒あたりの経験値が最大の所。未踏破で40%以上なら挑戦
local function chooseDungeon(state: any, partyIndex: number, ctx: Ctx, rng: Rng.Rng): string?
	local master = ctx.master
	local snaps = Party.snapshots(state, partyIndex, master)
	if #snaps == 0 then
		return nil
	end
	local unlocked = {}
	for _, d in master.dungeonList do
		if state.unlockedDungeons[d.id] then
			table.insert(unlocked, d)
		end
	end
	if #unlocked == 0 then
		return nil
	end
	if params.newest then
		-- 人に近い型：一番新しい未踏破へ（見込みが絶望でなければ）。なければ踏破した一番深い所
		local deepestCleared = unlocked[1].id
		for _, d in unlocked do
			if state.clearedDungeons[d.id] then
				deepestCleared = d.id
			end
		end
		for i = #unlocked, 1, -1 do
			local d = unlocked[i]
			if not state.clearedDungeons[d.id] then
				local f = Game.query.forecast(state, partyIndex, d.id, master, ctx.now)
				if f and f.grade ~= "hopeless" then
					return d.id
				end
			end
		end
		return deepestCleared
	end
	-- 深い方から試算し、踏破率50%以上のダンジョンが2つ見つかったら打ち切る
	local best, bestScore, push = unlocked[1].id, -1, nil
	local qualified = 0
	for i = #unlocked, 1, -1 do
		local d = unlocked[i]
		local clears, exp, secs = 0, 0, 0
		for _ = 1, 12 do
			local log =
				Expedition.simulate({ seed = rng:nextU32(), departAt = 0, dungeonId = d.id, members = snaps }, master)
			if log.result == "clear" then
				clears += 1
			end
			for _, v in log.rewards.exp do
				exp += v
			end
			secs += log.totalSeconds
		end
		local rate = clears / 12
		if not state.clearedDungeons[d.id] and rate >= params.pushMin then
			push = d.id
		end
		if rate >= params.clearMin then
			qualified += 1
			if exp / secs > bestScore then
				best, bestScore = d.id, exp / secs
			end
			if qualified >= 2 then
				break
			end
		end
	end
	return push or best
end

-- パーティごとに最後に選んだ普通のダンジョン（ログアウトのときの自動再派遣の行き先）
local lastDungeon: { [number]: string } = {}

-- 大型ダンジョンと転職（behavior.great のときだけ） ------------------------------

-- 系統の中の転職の順番（基本職 → レア職 → 上位ジョブ）。マスターデータから作るので、職が増えてもそのまま使う
local function jobTier(job: any): number
	return if job.isUpper then 3 elseif job.isRare then 2 else 1
end

-- 今の職の上限に届いた人が次になりたい職（1つ上の段）。なければ空
local function wantedJobs(adv: any, master: any): { string }
	local out = {}
	local job = master.jobs[adv.jobId]
	if adv.level < Growth.jobLevelCap(adv, master) then
		return out
	end
	for _, j in master.raw.Jobs do
		if j.line == job.line and jobTier(j) == jobTier(job) + 1 and JobChange.check(adv, j.id, master) == nil then
			table.insert(out, j.id)
		end
	end
	return out
end

local function sortedUids(state: any): { string }
	local uids = {}
	for uid in state.adventurers do
		table.insert(uids, uid)
	end
	table.sort(uids)
	return uids
end

local function changeJobs(state: any, ctx: Ctx)
	for _, uid in sortedUids(state) do
		if Party.find(state, uid) and not Party.isAdventurerBusy(state, uid) then
			for _, jobId in wantedJobs(state.adventurers[uid], ctx.master) do
				if (state.items[JobChange.potionId(jobId)] or 0) > 0 then
					if exec(state, { type = "ChangeJob", adventurerUid = uid, jobId = jobId }, ctx).ok then
						break
					end
				end
			end
		end
	end
end

-- 1日の使った秒と、その日に失敗した初挑戦（同じ日には繰り返さない）
local greatRec = { day = -1, used = 0, startAt = 0, failed = {} :: { [string]: boolean } }

local function greatDay(now: number)
	local day = now // 86400
	if greatRec.day ~= day then
		greatRec.day, greatRec.used, greatRec.failed = day, 0, {}
	end
end

-- キャンプ：次の層の見込みが Safe・Fair なら進む。それ以外は引き返す（D-447：何度も賭けない）
local function greatCamps(state: any, ctx: Ctx)
	for i = 1, #state.parties do
		local e = Game.query.expeditionOf(state, i)
		if e and GreatDungeon.isCamping(e, ctx.now) then
			local f = Game.query.forecast(state, i, e.dungeonId, ctx.master, ctx.now)
			local go = f ~= nil and (f.grade == "safe" or f.grade == "fair")
			exec(state, { type = if go then "GreatDeeper" else "GreatReturn", partyIndex = i }, ctx)
		end
	end
end

-- 行き先：まだ走破していない一番深い所（その日に失敗していなければ）→ 欲しい指南書が出る所 → 一番深い所。
-- 1層目の見込みが Safe・Fair の所だけ。同時に挑むのは1パーティだけ（張り付いて選ぶため）
local function chooseGreat(state: any, partyIndex: number, ctx: Ctx): string?
	local master = ctx.master
	greatDay(ctx.now)
	for _, e in state.expeditions do
		if e.great then
			return nil
		end
	end
	if greatRec.startAt > 0 then
		greatRec.used += ctx.now - greatRec.startAt
		greatRec.startAt = 0
	end
	if greatRec.used >= behavior.greatMinutesPerDay * 60 then
		return nil
	end
	local wanted: { [string]: boolean } = {}
	for _, uid in sortedUids(state) do
		if Party.find(state, uid) then
			for _, jobId in wantedJobs(state.adventurers[uid], master) do
				if (state.items[JobChange.potionId(jobId)] or 0) == 0 then
					wanted[jobId] = true
				end
			end
		end
	end
	local best, bestScore = nil, -1
	for depth, d in master.greatDungeonList do
		if not state.unlockedDungeons[d.id] then
			continue
		end
		local score = depth
		if not state.clearedDungeons[d.id] then
			if greatRec.failed[d.id] then
				continue
			end
			score += 10000
		end
		for _, t in d.jobPotionTargets or {} do
			score += if wanted[t.id] then 100 else 0
		end
		for _, id in (d.clearJobManuals and d.clearJobManuals.jobs) or {} do
			score += if wanted[id] then 100 else 0
		end
		if score > bestScore then
			local f = Game.query.forecast(state, partyIndex, d.id, master, ctx.now)
			if f and (f.grade == "safe" or f.grade == "fair") then
				best, bestScore = d.id, score
			end
		end
	end
	return best
end

-- 空いているパーティを出す。マップイベント（レアダンジョン・レイド）が出ていて、まだ参加していなければそちらへ（D-152）
local function dispatchIdle(state: any, ctx: Ctx, rng: Rng.Rng, stats: any)
	local slot = openEventSlot(state, ctx)
	for i = 1, #state.parties do
		if not Party.isBusy(state, i) and not Party.isEmpty(state.parties[i]) then
			local sent = false
			if behavior.great then
				local g = chooseGreat(state, i, ctx)
				if g and exec(state, { type = "Dispatch", partyIndex = i, dungeonId = g }, ctx).ok then
					greatRec.startAt = ctx.now
					greatRec.failed[g] = true -- 走破すれば未走破の扱いでなくなるので、この印は効かない
					sent = true
				end
			end
			if slot and not sent then
				local r = exec(state, { type = "DispatchEvent", partyIndex = i, eventSlot = slot }, ctx)
				if r.ok then
					sent = true
					local kind = r.events[1].kind
					stats.eventDispatches = stats.eventDispatches or {}
					stats.eventDispatches[kind] = (stats.eventDispatches[kind] or 0) + 1
				end
			end
			if not sent then
				local d = chooseDungeon(state, i, ctx, rng)
				if d and exec(state, { type = "Dispatch", partyIndex = i, dungeonId = d }, ctx).ok then
					lastDungeon[i] = d
				end
			end
		end
	end
end

function Policy.manage(state: any, ctx: Ctx, rng: Rng.Rng, stats: any)
	claimInbox(state, ctx)
	pressFriend(state, ctx)
	claimHauls(state, ctx)
	openAll(state, ctx)
	if behavior.great then
		greatCamps(state, ctx)
		changeJobs(state, ctx)
	end
	equipBest(state, ctx)
	sellJunk(state, ctx)
	buyExpansions(state, ctx)
	rebirthCapped(state, ctx, stats)
	hireIfNeeded(state, ctx, stats)
	buyFromMerchant(state, ctx)
	visitSmith(state, ctx)
	trainBehind(state, ctx, stats)
	chaseQuests(state, ctx, stats)
	arrangeParties(state, ctx)
	equipBest(state, ctx)
	dispatchIdle(state, ctx, rng, stats)
end

-- 帰還がないときの軽い見回り（マップイベントの始まり・フレンドボタンの時刻に呼ぶ）
function Policy.glance(state: any, ctx: Ctx, rng: Rng.Rng, stats: any)
	-- 出発の前にパーティの宝箱を山へ移す（開けないまま出ると受け取り箱へ回り、前の作りと時機がずれる：D-302）
	claimHauls(state, ctx)
	if behavior.great then
		greatCamps(state, ctx)
	end
	pressFriend(state, ctx)
	buyFromMerchant(state, ctx)
	visitSmith(state, ctx)
	dispatchIdle(state, ctx, rng, stats)
end

-- 空いているパーティがあるか（マップイベントの始まりに起きるかの判断）
function Policy.hasIdleParty(state: any): boolean
	for i = 1, #state.parties do
		if not Party.isBusy(state, i) and not Party.isEmpty(state.parties[i]) then
			return true
		end
	end
	return false
end

-- ログイン：留守番の自動再派遣を外し、オンラインでは帰還のたびに方針で出し直す
function Policy.onLogin(state: any, ctx: Ctx)
	for i, p in state.parties do
		if p.autoRepeat then
			exec(state, { type = "SetAutoRepeat", partyIndex = i }, ctx)
		end
	end
end

-- ログアウト：各パーティに自動再派遣を付ける（留守番：D-161）。行き先は最後に選んだ普通のダンジョン
function Policy.onLogout(state: any, ctx: Ctx)
	for i = 1, #state.parties do
		local d = lastDungeon[i]
		if d and not Party.isEmpty(state.parties[i]) then
			exec(state, { type = "SetAutoRepeat", partyIndex = i, dungeonId = d }, ctx)
		end
	end
end

return Policy
