--!strict
-- プレイ時間の画面とホームの札の計算（D-154・D-356）。純粋な関数（Lune でテストする）。
--   道は「0分」の点と段の点を等間隔に並べる。塗りは今の秒が、前後の段の間のどこまで来たかで決める。
--   clock(秒)：道の上の今の時間「34:12」（1時間を超えたら「1:04:12」）
--   short(秒)：ホームの札の残り「11m」（1分未満は「45s」）
--   stepLabel(分)：段の下の語「5m」「1h」「1h 30m」
--   pictureKey(rewards)：段の主な絵の鍵（宝箱 "chest" → アイテムの id → ゴールド "gold"）
--   sum(steps, from, to, goldOf)：from〜to 段目の中身を合わせた行（LoginFlow.dayRewards と同じ形・順）
--   chestRank(steps, from, to)：宝箱の絵のレアリティ。段の表（rarityWeights）で一番出やすいレアリティの、from〜to の中の最大（D-356）

local LoginFlow = require("../login/LoginFlow")
local Fmt = require("../ui/Fmt")

local PlaytimeFlow = {}

-- 道の上の位置（0〜1）。i = 0 は「0分」の点、i = n は最後の段
function PlaytimeFlow.point(i: number, n: number): number
	return if n <= 0 then 0 else i / n
end

-- 今の秒までの塗り（0〜1）
function PlaytimeFlow.fill(seconds: number, steps: { any }): number
	local n = #steps
	if n == 0 then
		return 0
	end
	local prev = 0
	for k, step in steps do
		local at = step.minutes * 60
		if seconds < at then
			local part = (seconds - prev) / math.max(1, at - prev)
			return PlaytimeFlow.point(k - 1 + math.clamp(part, 0, 1), n)
		end
		prev = at
	end
	return 1
end

function PlaytimeFlow.clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s // 60) % 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

function PlaytimeFlow.short(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 60 then
		return Fmt.key("UI.PlaytimeFlow.minutes", "{1}m", { tostring(math.ceil(s / 60)) })
	end
	return Fmt.key("UI.PlaytimeFlow.seconds", "{1}s", { tostring(s) })
end

function PlaytimeFlow.stepLabel(minutes: number): string
	local h, m = minutes // 60, minutes % 60
	if h == 0 then
		return Fmt.key("UI.PlaytimeFlow.minutes", "{1}m", { tostring(m) })
	elseif m == 0 then
		return Fmt.key("UI.PlaytimeFlow.hours", "{1}h", { tostring(h) })
	end
	return Fmt.key("UI.PlaytimeFlow.hoursMinutes", "{1}h {2}m", { tostring(h), tostring(m) })
end

function PlaytimeFlow.pictureKey(rewards: any): string
	if rewards.chests and #rewards.chests > 0 then
		return "chest"
	end
	local ids = {}
	for id, n in rewards.items or {} do
		if n > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids[1] or "gold"
end

-- 1段の宝箱で一番出やすいレアリティ（同じ重みなら低い方。表がなければ nil）
local function modeRank(rewards: any): number?
	local best: number?, bestW = nil, -1
	for _, c in rewards.chests or {} do
		if c.rank then -- 届いたときに決めた箱（D-479）：数の一番多いランク
			if c.count > bestW then
				best, bestW = c.rank, c.count
			end
		end
		for rank, w in c.rarityWeights or {} do
			if w > bestW then
				best, bestW = rank, w
			end
		end
	end
	return best
end

function PlaytimeFlow.chestRank(steps: { any }, from: number, to: number): number
	local rank = 1
	for i = from, to do
		local step = steps[i]
		local m = if step then modeRank(step.rewards) else nil
		if m and m > rank then
			rank = m
		end
	end
	return rank
end

function PlaytimeFlow.sum(
	steps: { any },
	from: number,
	to: number,
	goldOf: (number) -> number
): { LoginFlow.RewardLine }
	local out: { LoginFlow.RewardLine } = {}
	local index: { [string]: LoginFlow.RewardLine } = {}
	for i = from, to do
		local step = steps[i]
		if step then
			for _, l in LoginFlow.dayRewards(step.rewards, goldOf) do
				local key = l.kind .. ":" .. (l.id or "")
				local have = index[key]
				if have then
					have.n += l.n
				else
					local copy: LoginFlow.RewardLine = { kind = l.kind, id = l.id, n = l.n }
					index[key] = copy
					table.insert(out, copy)
				end
			end
		end
	end
	-- ゴールド → 宝箱 → チケット → ほかのアイテム（dayRewards と同じ順）
	local rank = { gold = 1, chest = 2, item = 3 }
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then
			return rank[a.kind] < rank[b.kind]
		end
		local ta, tb = a.id == "itm_slot_ticket", b.id == "itm_slot_ticket"
		if ta ~= tb then
			return ta
		end
		return (a.id or "") < (b.id or "")
	end)
	return out
end

return PlaytimeFlow
