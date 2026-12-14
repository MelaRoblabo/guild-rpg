--!strict
-- デイリー・ウィークリークエスト（D-153, D-179、docs/system/06_formulas.md §15）
--   Quest.newState()                       空のクエスト（次のオンラインの advance で今日・今週の分を作る）
--   Quest.refresh(state, now, master)      日・週が変わっていれば入れ替える（引き直しなし）
--   Quest.count(state, kind, n, ...)       オンライン中の行動を数える。達成したら受け取れる印を付ける（D-286）
--   Quest.claim / Quest.claimBonus         達成したお題・ボーナスの報酬をその場で受け取る（受け取り箱を通さない：D-286）
--   受け取らないまま日・週が変わったお題の報酬は破棄する（D-356）
-- お題は calendarSeed と日・週の番号とプレイヤーの seed から決まる（rngCounter は進めない）。
-- 状態を持たない（関数の集合）。

local Calendar = require("./Calendar")
local Inbox = require("./Inbox")
local Party = require("./Party")
local Rng = require("./Rng")
local Training = require("./Training")

local Quest = {}

export type Period = "daily" | "weekly"

-- 抽選の乱数をデイリーとウィークリーで分けるための番号（ゲームの調整値ではない）
local PERIOD_STREAM = { daily = 1, weekly = 2 }

local function uniform(_e: any): number
	return 1
end

function Quest.newState(): any
	return {
		daily = { dayIndex = -1, entries = {}, bonusDone = false },
		weekly = { weekIndex = -1, entries = {}, bonusDone = false },
	}
end

-- 引いた時点で達成できる見込みがあるか（D-434 ①：requires のあるお題だけ）
--   partyOpening：パーティに空きがあり、所属枠にも空きがある（雇用。控えを増やすだけの雇用は求めない）／ trainable：トレーニングで上げられる冒険者がいる／
--   rebirthable：まだ転生で上限を伸ばせる冒険者がいる
local function eligible(state: any, requires: string?, master: any): boolean
	if requires == nil then
		return true
	end
	local advs = state.adventurers
	if advs == nil then
		return false
	end
	if requires == "partyOpening" then
		local n = 0
		for _ in advs do
			n += 1
		end
		return n < math.min(state.expansions.partySlots * Party.SIZE, state.expansions.rosterSize)
	end
	for _, adv in advs do
		if requires == "trainable" and adv.level < Training.levelCap(adv, state, master) then
			return true
		elseif requires == "rebirthable" and adv.levelCap < master.K.levelCapMax then
			return true
		end
	end
	return false
end

-- お題の量（06章 §15）：amount（固定）か amountPerParty × 解放済みのパーティ数。
-- 日数のお題（dailyBonusDays）は、その週の残りの日数（今日を含む）より多くしない（D-434 ②：週の途中で始めた人）
local function targetOf(state: any, q: any, today: number?): number
	local n = q.amount or (q.amountPerParty * state.expansions.partySlots)
	if q.kind == "dailyBonusDays" and today then
		n = math.min(n, Calendar.daysLeftInWeek(today))
	end
	return n
end

-- その期間のお題を抽選する（06章 §15）
--   rng = Rng.new(Rng.derive(Rng.derive(Rng.derive(calendarSeed, 日または週の番号), state.seed), 期間の番号))
--   fixed のお題は必ず入れ、残りを候補（Quests のその期間の行、データの順。requires を満たすものだけ）から
--   重複なしで、合わせて questDailyCount / questWeeklyCount 個まで
--   today：今日の日の番号（日数のお題の量に使う。省くと量を縮めない）
function Quest.draw(state: any, period: Period, periodIndex: number, master: any, today: number?): { any }
	local K = master.K
	local rng =
		Rng.new(Rng.derive(Rng.derive(Rng.derive(K.calendarSeed, periodIndex), state.seed), PERIOD_STREAM[period]))
	local entries = {}
	local candidates = {}
	for _, q in master.questList do
		if q.period == period then
			if q.fixed then
				table.insert(
					entries,
					{ questId = q.id, target = targetOf(state, q, today), progress = 0, done = false }
				)
			elseif eligible(state, q.requires, master) then
				table.insert(candidates, q)
			end
		end
	end
	local count = if period == "daily" then K.questDailyCount else K.questWeeklyCount
	while #entries < count and #candidates > 0 do
		local q = rng:pickWeighted(candidates, uniform)
		table.remove(candidates, table.find(candidates, q) :: number)
		table.insert(entries, { questId = q.id, target = targetOf(state, q, today), progress = 0, done = false })
	end
	return entries
end

-- 日・週が変わっていれば入れ替える（オンラインの advance で呼ぶ：05章 §3）。入れ替えたら true
-- 受け取らないまま期間が終わったお題・ボーナスの報酬は破棄する（本ごと新しくなる。D-356：D-286 の「受け取り箱へ入れる」を置き換え）。
-- _takeRng は呼び出しの形を保つために残す（使わない）
function Quest.refresh(state: any, now: number, master: any, _takeRng: (() -> Rng.Rng)?): boolean
	local q = state.quests
	local changed = false
	local day = Calendar.dayIndex(now)
	-- データから消えたお題が残っていたら、その期間を引き直す（D-434：候補を入れ替えた。残すと全部達成できない）
	local function stale(book: any): boolean
		for _, e in book.entries do
			if master.quests[e.questId] == nil then
				return true
			end
		end
		return false
	end
	if stale(q.daily) then
		q.daily.dayIndex = -1
	end
	if stale(q.weekly) then
		q.weekly.weekIndex = -1
	end
	if q.daily.dayIndex ~= day then
		q.daily = { dayIndex = day, entries = Quest.draw(state, "daily", day, master, day), bonusDone = false }
		changed = true
	end
	local week = Calendar.weekIndex(now)
	if q.weekly.weekIndex ~= week then
		q.weekly = { weekIndex = week, entries = Quest.draw(state, "weekly", week, master, day), bonusDone = false }
		changed = true
	end
	return changed
end

-- 行動を n だけ数える（オンライン中の行動だけ：D-153, D-161, D-179）。
-- 達成したお題に受け取れる印（done）を付け、その期間のお題が全部達成ならボーナスも受け取れるようにする。
-- 報酬はここでは渡さない。クエストの面の受け取るボタンで受け取る（D-286）
function Quest.count(
	state: any,
	kind: string,
	n: number,
	at: number,
	master: any,
	takeRng: () -> Rng.Rng,
	events: { any }
)
	if n <= 0 or state.quests == nil then
		return
	end
	for _, period in { "daily", "weekly" } do
		local book = state.quests[period]
		local completed = false
		for _, entry in book.entries do
			local row = master.quests[entry.questId]
			if row and row.kind == kind and not entry.done then
				entry.progress = math.min(entry.target, entry.progress + n)
				if entry.progress >= entry.target then
					entry.done = true
					completed = true
					table.insert(events, {
						type = "QuestCompleted",
						at = at,
						period = period,
						questId = entry.questId,
					})
				end
			end
		end
		if completed and not book.bonusDone and #book.entries > 0 then
			local all = true
			for _, entry in book.entries do
				all = all and entry.done
			end
			if all then
				book.bonusDone = true
				table.insert(events, { type = "QuestBonus", at = at, period = period })
				if period == "daily" then
					-- デイリーを全部達成した日を、ウィークリーの日数のお題で数える（D-434 ②）
					Quest.count(state, "dailyBonusDays", 1, at, master, takeRng, events)
				end
			end
		end
	end
end

-- 達成したお題の報酬を受け取る（D-286）。渡した中身を返す。受け取れなければ nil とエラーの名前
function Quest.claim(state: any, period: Period, questId: string, master: any, takeRng: () -> Rng.Rng): (any?, string?)
	local book = state.quests and state.quests[period]
	if book == nil then
		return nil, "QUEST_NOT_FOUND"
	end
	for _, entry in book.entries do
		if entry.questId == questId then
			if not entry.done then
				return nil, "QUEST_NOT_DONE"
			elseif entry.claimed then
				return nil, "QUEST_ALREADY_CLAIMED"
			end
			local row = master.quests[questId]
			entry.claimed = true
			return Inbox.grant(state, row and row.rewards, takeRng, master), nil
		end
	end
	return nil, "QUEST_NOT_FOUND"
end

-- 全部達成のボーナスを受け取る（D-286）
function Quest.claimBonus(state: any, period: Period, master: any, takeRng: () -> Rng.Rng): (any?, string?)
	local book = state.quests and state.quests[period]
	if book == nil then
		return nil, "QUEST_NOT_FOUND"
	end
	if not book.bonusDone then
		return nil, "QUEST_NOT_DONE"
	elseif book.bonusClaimed then
		return nil, "QUEST_ALREADY_CLAIMED"
	end
	book.bonusClaimed = true
	local bonus = if period == "daily" then master.K.questDailyBonus else master.K.questWeeklyBonus
	return Inbox.grant(state, bonus, takeRng, master), nil
end

return Quest
