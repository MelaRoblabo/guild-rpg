--!strict
-- プレイ時間報酬（D-154・D-356、docs/system/06_formulas.md §20）
-- 今日のオンラインの合計秒（1日 playtimeDailyCapSeconds まで）で、PlaytimeRewards の段階に届いたら「受け取れる」にする。
-- 受け取りはプレイ時間の画面の Claim（Playtime.claim）だけで、受け取り箱は通さない（D-356）。
-- 日の区切り（D-168）で 0 に戻し、受け取らなかった段は破棄する（D-356）。ログアウトでは戻さない。
-- 留守番の時間は数えない（オンラインの advance だけで呼ぶ）。
--   playtime.reachedSteps 今日届いた段の数　playtime.claimedSteps 今日受け取った段の数（reachedSteps 以下）
--   playtime.chests・chestsDay 今日の各段の宝箱（D-479：日の区切りでランクと箱の数を決め、画面に届く数を出す）。
--     段の順の配列（宝箱のない段は空の表）。chestsDay が今日でなければ、次のオンラインの advance で決め直す
-- 状態を持たない（関数の集合）。

local Calendar = require("./Calendar")
local Inbox = require("./Inbox")
local Rng = require("./Rng")

local Playtime = {}

function Playtime.newState(): any
	return { dayIndex = -1, seconds = 0, claimedSteps = 0, reachedSteps = 0 }
end

-- 届いた段の数（D-356 の前のセーブは reachedSteps がないので claimedSteps＝受け取り箱へ入れ済みの段）
local function reached(P: any): number
	return P.reachedSteps or P.claimedSteps
end

-- オンラインの advance で呼ぶ。from = 前回の advance の時刻、now = 今
--   日が変わっていれば 0 に戻し（受け取らなかった段は破棄：D-356）、足すのは今日の区切りより後の分だけ
--   ログイン直後の最初の advance は、ログイン時の留守の計算（offline の advance）で from が今になっているので足さない
function Playtime.advance(
	state: any,
	from: number,
	now: number,
	master: any,
	events: { any },
	takeRng: (() -> Rng.Rng)?
)
	local P = state.playtime
	local today = Calendar.dayIndex(now)
	local add = math.max(0, now - from)
	if P.dayIndex ~= today then
		P.dayIndex = today
		P.seconds = 0
		P.claimedSteps = 0
		P.reachedSteps = 0
		add = math.min(add, math.max(0, now - Calendar.dayStart(now)))
	end
	P.reachedSteps = reached(P)
	P.seconds = math.min(P.seconds + add, master.K.playtimeDailyCapSeconds)
	local steps = master.playtimeRewards
	if takeRng and P.chestsDay ~= P.dayIndex then
		local rolled = {}
		for i, step in steps do
			rolled[i] = Inbox.rollChests(step.rewards.chests, takeRng, master)
		end
		P.chests = rolled
		P.chestsDay = P.dayIndex
	end
	while P.reachedSteps < #steps do
		local step = steps[P.reachedSteps + 1]
		if P.seconds < step.minutes * 60 then
			break
		end
		P.reachedSteps += 1
		table.insert(events, { type = "PlaytimeReward", at = now, minutes = step.minutes })
	end
end

-- i 段目の報酬（D-479）。今日の宝箱が決まっていれば、宝箱の行を決めた箱（exact）に差し替える
function Playtime.rewardsAt(state: any, i: number, master: any): any?
	local step = master.playtimeRewards[i]
	if step == nil then
		return nil
	end
	local P = state.playtime
	local rolled = if P.chestsDay == P.dayIndex and P.chests then P.chests[i] else nil
	if rolled == nil or step.rewards.chests == nil then
		return step.rewards
	end
	local r = table.clone(step.rewards)
	r.chests = rolled
	return r
end

-- 今日の段の一覧（{ minutes, rewards }。rewards は Playtime.rewardsAt）。画面はこれで届く数を出す
function Playtime.steps(state: any, master: any): { any }
	local out = {}
	for i, step in master.playtimeRewards do
		out[i] = { minutes = step.minutes, rewards = Playtime.rewardsAt(state, i, master) }
	end
	return out
end

-- 届いていてまだ受け取っていない段の数
function Playtime.claimable(state: any): number
	local P = state.playtime
	return math.max(0, reached(P) - P.claimedSteps)
end

-- 届いた段を全部受け取る（ClaimPlaytime：D-356）。その場でゴールド・アイテム・宝箱を入れ、
-- 受け取った中身の合計（gold・items・chests）と段の分数を返す
function Playtime.claim(state: any, master: any, takeRng: () -> Rng.Rng): (any?, string?)
	local P = state.playtime
	if Playtime.claimable(state) <= 0 then
		return nil, "NOTHING_TO_CLAIM"
	end
	local total: any = { gold = 0, items = {}, chests = {}, minutes = {} }
	local steps = master.playtimeRewards
	for i = P.claimedSteps + 1, reached(P) do
		local r = Inbox.grant(state, Playtime.rewardsAt(state, i, master), takeRng, master)
		total.gold += r.gold or 0
		for id, n in r.items or {} do
			total.items[id] = (total.items[id] or 0) + n
		end
		for _, c in r.chests or {} do
			table.insert(total.chests, c)
		end
		table.insert(total.minutes, steps[i].minutes)
	end
	P.claimedSteps = reached(P)
	return total, nil
end

-- 次に届く段（なければ nil）
function Playtime.nextStep(state: any, master: any): any?
	local i = reached(state.playtime) + 1
	local step = master.playtimeRewards[i]
	if step == nil then
		return nil
	end
	return { minutes = step.minutes, rewards = Playtime.rewardsAt(state, i, master) }
end

return Playtime
