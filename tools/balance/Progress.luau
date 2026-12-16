--!strict
-- 進み方の計測（MR-1。D-405 ⑦、docs/system/09_cli_sim_autoplay.md §5）
-- 自動プレイの出来事の記録（Days.run の opts.trace）を、最大の育成の後も含めて最後まで集め、
-- 転生の時刻の分布・ログインごとの節目・装備の更新・顔の道具の残り・やることがなくなる日を出す。
-- ゲームのルールも目標の値も持たない（目標は src/data/BalanceTargets.luau、測り方の設定は Settings.luau）。
--
-- 時刻の単位：
--   オンライン時間 … ゲームを始めてから遊んだ時間の累計（留守の間は進まない）。序盤の目標（D-405 ③④）はこれで測る
--   暦日           … Schedule の地域の時計の何日目か（1日目 = 1）
--   経過日数       … 最初のログインからの日数（最大の育成までの暦日数 daysToMaxGrowth と同じ数え方）
--
-- 節目（D-405 ④）は体験の指標（Experience.luau）と同じ分け方：ダンジョンの解放・転生（1人ずつ）・ユニークの加入・
-- 転職・パーティ枠とトレーニング場の拡張・初めてのレアリティ。留守の間に起きたものは次のログインの時刻に数える。
-- 装備の更新（D-405 ⑤）：方針が装備を付け替えたうち、同じ枠の前の装備より点（Policy.itemScore）が高いもの。
-- 空いた枠に付けたもの（前の装備なし）は数えない。

local Experience = require("./Experience")

local Progress = {}

local DAY = 86400

type Session = { login: number, logout: number?, onlineStart: number, milestones: number, upgrades: { number } }

export type Collector = {
	firstLogin: number?,
	onlineCum: number,
	sessions: { Session },
	rebirths: { { at: number, onl: number, uid: string, count: number } },
	milestones: { { at: number, onl: number } },
	upgrades: { { at: number, onl: number, ratio: number } },
	firstClears: { [string]: number },
	seenRarity: { [number]: boolean },
	pending: number,
	maxGrowthAt: number?,
	fullGrowthAt: number?, -- 完全な育成（D-451：全員が上位ジョブ Lv100）
}

function Progress.new(): Collector
	return {
		firstLogin = nil,
		onlineCum = 0,
		sessions = {},
		rebirths = {},
		milestones = {},
		upgrades = {},
		firstClears = {},
		seenRarity = {},
		pending = 0,
		maxGrowthAt = nil,
		fullGrowthAt = nil,
	}
end

local function current(c: Collector): Session?
	local s = c.sessions[#c.sessions]
	if s and s.logout == nil then
		return s
	end
	return nil
end

-- その時刻のオンライン時間（秒）。ログインしていなければ、今までの累計
local function onlineAt(c: Collector, at: number): number
	local s = current(c)
	if s then
		return s.onlineStart + math.max(0, at - s.login)
	end
	return c.onlineCum
end

local function milestone(c: Collector, at: number, online: boolean)
	local s = current(c)
	if not online or s == nil then
		c.pending += 1 -- 次のログインの時刻に見たものとして数える
		return
	end
	table.insert(c.milestones, { at = at, onl = onlineAt(c, at) })
	s.milestones += 1
end

-- Days.run の opts.trace に渡す関数
function Progress.collector(c: Collector): (any, boolean) -> ()
	return function(ev: any, online: boolean)
		local t = ev.type
		if t == "Login" then
			c.firstLogin = c.firstLogin or ev.at
			local s: Session = { login = ev.at, logout = nil, onlineStart = c.onlineCum, milestones = 0, upgrades = {} }
			table.insert(c.sessions, s)
			for _ = 1, c.pending do
				table.insert(c.milestones, { at = ev.at, onl = c.onlineCum })
				s.milestones += 1
			end
			c.pending = 0
			return
		elseif t == "Logout" then
			local s = current(c)
			if s then
				s.logout = ev.at
				c.onlineCum += ev.at - s.login
			end
			return
		elseif t == "MaxGrowth" then
			c.maxGrowthAt = c.maxGrowthAt or ev.at
			return
		elseif t == "FullGrowth" then
			c.fullGrowthAt = c.fullGrowthAt or ev.at
			return
		end
		if c.firstLogin == nil then
			return
		end
		if t == "Command" then
			local x = ev.extra
			if
				ev.command == "Equip"
				and type(x) == "table"
				and x.oldScore
				and x.oldScore > 0
				and x.newScore > x.oldScore
			then
				local s = current(c)
				local ratio = x.newScore / x.oldScore
				table.insert(c.upgrades, { at = ev.at, onl = onlineAt(c, ev.at), ratio = ratio })
				if s then
					table.insert(s.upgrades, ratio)
				end
			end
			return
		end
		if t == "FirstClear" then
			if c.firstClears[ev.dungeonId] == nil then
				c.firstClears[ev.dungeonId] = ev.at
			end
		end
		if t == "Reborn" then
			table.insert(c.rebirths, { at = ev.at, onl = onlineAt(c, ev.at), uid = ev.uid, count = ev.rebirthCount })
		end
		if t == "ChestsOpened" then
			local new = false
			for _, list in { ev.normal or {}, ev.special or {} } do
				for _, res in list do
					if res.rank and not c.seenRarity[res.rank] then
						c.seenRarity[res.rank] = true
						new = true
					end
				end
			end
			if new then
				milestone(c, ev.at, online)
			end
			return
		end
		if Experience.BIG[t] or (t == "Expanded" and Experience.BIG_EXPANSION[ev.expansionId]) then
			milestone(c, ev.at, online)
		end
	end
end

-- 集計の部品 ----------------------------------------------------------------------

local function sorted(list: { number }): { number }
	local s = table.clone(list)
	table.sort(s)
	return s
end

local function median(list: { number }): number?
	if #list == 0 then
		return nil
	end
	local s = sorted(list)
	local n = #s
	if n % 2 == 1 then
		return s[(n + 1) // 2]
	end
	return (s[n // 2] + s[n // 2 + 1]) / 2
end

local function mean(list: { number }): number?
	if #list == 0 then
		return nil
	end
	local sum = 0
	for _, v in list do
		sum += v
	end
	return sum / #list
end

-- 区間 [from, to)（オンライン時間の秒）の節目の数と、節目のない一番長い間（分。区間の端も数える）
function Progress.window(times: { number }, from: number, to: number): (number, number)
	local inside = {}
	for _, t in times do
		if t >= from and t < to then
			table.insert(inside, t)
		end
	end
	table.sort(inside)
	local prev, longest = from, 0
	for _, t in inside do
		longest = math.max(longest, t - prev)
		prev = t
	end
	longest = math.max(longest, to - prev)
	return #inside, longest / 60
end

-- 日ごとの数から「1日1回を下回り続ける最初の日」：window 日の移動平均が1未満のまま最後まで続く最初の日。
-- 最後の日までに window 日ぶんの記録がなければ nil（まだ分からない）
function Progress.quietDay(perDay: { number }, window: number): number?
	local n = #perDay
	if n < window then
		return nil
	end
	local found: number? = nil
	for d = n - window + 1, 1, -1 do
		local sum = 0
		for k = d, d + window - 1 do
			sum += perDay[k] or 0
		end
		if sum / window < 1 then
			found = d
		else
			break
		end
	end
	return found
end

-- 転生の時刻の分布：k 回目ごとに、届いた人の時刻（オンライン時間の秒）を早い順に
function Progress.rebirthTimes(rebirths: { any }): { [number]: { number } }
	local byK: { [number]: { number } } = {}
	local seen: { [string]: boolean } = {}
	for _, r in rebirths do
		local key = `{r.uid}:{r.count}`
		if not seen[key] then
			seen[key] = true
			byK[r.count] = byK[r.count] or {}
			table.insert(byK[r.count], r.onl)
		end
	end
	for k, list in byK do
		byK[k] = sorted(list)
	end
	return byK
end

local function pad(d: number): string
	return string.format("d%03d", d)
end

-- 集計 --------------------------------------------------------------------------
-- r：Days.run の戻り値（full に最後まで回した分）。S：tools/balance/Settings.luau
function Progress.finish(c: Collector, r: any, master: any, S: any): { [string]: any }
	local out: { [string]: any } = {}
	local first = c.firstLogin or r.firstLogin
	local full = r.full or r
	local rows = full.dayRows
	local nDays = full.finishedDays
	local function calDay(t: number): number
		return (t - r.dayBase) // DAY + 1
	end
	local lastLogout = first
	for _, s in c.sessions do
		lastLogout = math.max(lastLogout, s.logout or s.login)
	end

	-- 装備の更新：暦日ごとの数（×upgradeQuietMinRatio 以上の更新だけ。D-418）
	local perDay = table.create(nDays, 0)
	for _, u in c.upgrades do
		local d = calDay(u.at)
		if d >= 1 and d <= nDays and u.ratio >= S.upgradeQuietMinRatio then
			perDay[d] += 1
		end
	end
	local window = S.upgradeQuietWindowDays
	local quiet = Progress.quietDay(perDay, window)
	out.upgradeQuietDay = if quiet then quiet - 1 else nil -- 経過日数（その日の最初のログイン）

	-- やることがなくなる日（D-405 ①）：最後のダンジョンの初回踏破と、装備の更新が静かになる日の遅い方。
	-- 最後のダンジョンはマスターデータのダンジョンの並びの最後（16番目ができたらそのまま効く）
	local lastDungeon = master.dungeonList[#master.dungeonList].id
	local lastClear = c.firstClears[lastDungeon]
	out.lastDungeonClearDay = if lastClear then (lastClear - first) / DAY else nil
	local done: number? = nil
	if out.lastDungeonClearDay and out.upgradeQuietDay then
		done = math.max(out.lastDungeonClearDay, out.upgradeQuietDay)
	end
	out.daysToDone = done
	local maxGrowthDay = if r.reachedAt then (r.reachedAt - r.firstLogin) / DAY else nil
	out.maxGrowthShareOfDone = if done and maxGrowthDay and done > 0 then maxGrowthDay / done else nil
	-- 完全な育成（D-451）：期間の 6〜7割の目安はこちら（D-405 ②）。ボットが大型に入るまでは届かない
	local fullGrowthDay = if c.fullGrowthAt and first then (c.fullGrowthAt - first) / DAY else nil
	out.fullGrowthShareOfDone = if done and fullGrowthDay and done > 0 then fullGrowthDay / done else nil
	-- 成長の最後のダンジョン（深層でない最後。今は12番目）の初回踏破 ÷ やることがなくなる日（D-419：ダンジョンの間隔）
	local growthLast: string? = nil
	for _, dg in master.dungeonList do
		if dg.deepOf == nil then
			growthLast = dg.id
		end
	end
	local growthClear = if growthLast then c.firstClears[growthLast] else nil
	out.growthEndClearDay = if growthClear then (growthClear - first) / DAY else nil
	out.growthEndShareOfDone = if done and out.growthEndClearDay and done > 0 then out.growthEndClearDay / done else nil
	out.doneParts = {
		["最後のダンジョンの初回踏破（日）"] = out.lastDungeonClearDay,
		["×1.1以上の装備の更新が1日1回を下回り続ける（日）"] = out.upgradeQuietDay,
		["最大の育成（日）"] = maxGrowthDay,
		["完全な育成（日）"] = fullGrowthDay,
		["成長の最後のダンジョン（12番目）の初回踏破（日）"] = out.growthEndClearDay,
		["やることがなくなる日（日）"] = done,
	}
	-- 期間の終わり（後半・ログインごとの数え方）：やることがなくなる日、届かなければ最後のログアウト
	local periodEnd = if done then first + done * DAY else lastLogout

	-- 転生の時刻の分布（D-405 ③・⑦。D-406 のばらけ）
	local byK = Progress.rebirthTimes(c.rebirths)
	local spread: { [string]: number } = {}
	local firstAtK: { [number]: number } = {}
	for k, list in byK do
		spread[`{k}回目 先頭（h）`] = list[1] / 3600
		spread[`{k}回目 中央値（h）`] = (median(list) :: number) / 3600
		spread[`{k}回目 届いた人数`] = #list
		if #list >= 5 then
			spread[`{k}回目 先頭と5人目の差（分）`] = (list[5] - list[1]) / 60
		end
		firstAtK[k] = list[1]
	end
	for _, rb in c.rebirths do
		if rb.onl == firstAtK[rb.count] and spread[`{rb.count}回目 先頭（暦日）`] == nil then
			spread[`{rb.count}回目 先頭（暦日）`] = calDay(rb.at)
		end
	end
	out.rebirthSpread = spread
	for k = 1, 3 do
		out[`rebirth{k}LeadOnlineH`] = if firstAtK[k] then firstAtK[k] / 3600 else nil
	end
	local list1 = byK[1]
	out.rebirth1SpreadMin = if list1 and #list1 >= 5 then (list1[5] - list1[1]) / 60 else nil
	-- 1日目に3回目の転生に届いた人数（D-405 ③：ヘビーで1〜2人）
	local day1: { [string]: boolean } = {}
	local day1Count = 0
	for _, rb in c.rebirths do
		if rb.count >= 3 and calDay(rb.at) == 1 and not day1[rb.uid] then
			day1[rb.uid] = true
			day1Count += 1
		end
	end
	out.day1ThirdRebirthCount = day1Count

	-- 節目の間隔（D-405 ④）：オンライン時間で最初の30分、30分〜2時間
	local times = {}
	for _, m in c.milestones do
		table.insert(times, m.onl)
	end
	local w1, w2 = S.earlyWindowsMin[1] * 60, S.earlyWindowsMin[2] * 60
	local totalOnline = c.onlineCum
	if totalOnline >= w1 then
		out.milestonesFirst30m, out.milestoneGapMaxFirst30m = Progress.window(times, 0, w1)
	end
	if totalOnline >= w2 then
		out.milestones30mTo2h, out.milestoneGapMax30mTo2h = Progress.window(times, w1, w2)
	end
	-- その後：遊ぶログイン（受け取りだけを除く）のうち、オンライン2時間より後に始まり、期間の終わりより前のもの
	local playMin = S.playLoginMinMinutes * 60
	local lateCounts = {}
	local playLogins: { Session } = {}
	for _, s in c.sessions do
		local len = (s.logout or s.login) - s.login
		if len > playMin and s.login < periodEnd then
			table.insert(playLogins, s)
			if s.onlineStart >= w2 then
				table.insert(lateCounts, s.milestones)
			end
		end
	end
	out.lateLoginMilestonesMean = mean(lateCounts)
	local lateMax, lateHit = 0, 0
	for _, n in lateCounts do
		lateMax = math.max(lateMax, n)
		if n > 0 then
			lateHit += 1
		end
	end
	local allMax, allHit = 0, 0
	for _, s in playLogins do
		allMax = math.max(allMax, s.milestones)
		if s.milestones > 0 then
			allHit += 1
		end
	end
	out.milestoneDensity = {
		["最初の30分の節目の数"] = out.milestonesFirst30m,
		["最初の30分の一番長い間（分）"] = out.milestoneGapMaxFirst30m,
		["30分〜2時間の節目の数"] = out.milestones30mTo2h,
		["30分〜2時間の一番長い間（分）"] = out.milestoneGapMax30mTo2h,
		["2時間より後：1回の遊びの節目（平均）"] = out.lateLoginMilestonesMean,
		["2時間より後：1回の遊びの節目（最多）"] = if #lateCounts > 0 then lateMax else nil,
		["2時間より後：節目のある遊びの割合"] = if #lateCounts > 0 then lateHit / #lateCounts else nil,
		["全体：1回の遊びの節目（最多）"] = if #playLogins > 0 then allMax else nil,
		["全体：節目のある遊びの割合"] = if #playLogins > 0 then allHit / #playLogins else nil,
	}

	-- 装備の更新（D-405 ⑤）：1回の遊びあたりの回数と幅
	local lines = S.upgradeRatioLines
	local counts, ratios, withUp = {}, {}, 0
	local half = first + (periodEnd - first) / 2
	local lateUp = {}
	for _, s in playLogins do
		table.insert(counts, #s.upgrades)
		if #s.upgrades > 0 then
			withUp += 1
		end
		for _, x in s.upgrades do
			table.insert(ratios, x)
		end
		if s.login >= half then
			table.insert(lateUp, #s.upgrades)
		end
	end
	local function shareAtLeast(list: { number }, line: number): number?
		if #list == 0 then
			return nil
		end
		local n = 0
		for _, x in list do
			if x >= line - 1e-9 then
				n += 1
			end
		end
		return n / #list
	end
	out.upgradesPerPlayLogin = mean(counts)
	out.upgradesPerPlayLoginLate = mean(lateUp)
	out.upgradeBigShare = shareAtLeast(ratios, lines[1])
	local perLogin: { [string]: number? } = {
		["1回の遊びの更新（平均）"] = out.upgradesPerPlayLogin,
		["後半の1回の遊びの更新（平均）"] = out.upgradesPerPlayLoginLate,
		["更新のある遊びの割合"] = if #playLogins > 0 then withUp / #playLogins else nil,
		["幅の中央値（倍）"] = median(ratios),
	}
	for _, line in lines do
		perLogin[`幅 ×{line} 以上の割合`] = shareAtLeast(ratios, line)
	end
	out.upgradesPerLogin = perLogin
	-- 日ごとの推移：区切りの日までの、前の区切りの次の日からの1日あたりの数と幅
	local trend: { [string]: number } = {}
	local prev = 0
	for _, cp in S.checkpointDays do
		if prev >= nDays then
			break
		end
		local last = math.min(cp, nDays)
		local n, rs = 0, {}
		for _, u in c.upgrades do
			local d = calDay(u.at)
			if d > prev and d <= last then
				n += 1
				table.insert(rs, u.ratio)
			end
		end
		local label = `{pad(prev + 1)}〜{pad(last)}`
		trend[`{label} 更新/日`] = n / (last - prev)
		local big = shareAtLeast(rs, lines[1])
		if big then
			trend[`{label} 幅 ×{lines[1]} 以上の割合`] = big
		end
		prev = last
	end
	out.upgradesByDay = trend

	-- 顔の道具（D-405 ⑥）：日ごとの入手・使用・不足・残り
	local face: { [string]: number } = {}
	local firstShort: number? = nil
	local prevFace = { lockets = 0, mirrors = 0, short = 0 }
	local gained2, rebirths2, prevReb = 0, 0, 0
	local endDay = calDay(periodEnd)
	for _, row in rows do
		local f = row.face or prevFace
		local used = (f.lockets - prevFace.lockets) + (f.mirrors - prevFace.mirrors)
		local short = f.short - prevFace.short
		local gained = (row.mirrorsGained or 0) + (row.locketsGained or 0)
		if short > 0 and firstShort == nil then
			firstShort = row.day
		end
		if table.find(S.checkpointDays, row.day) then
			face[`{pad(row.day)} 入手`] = gained
			face[`{pad(row.day)} 使用`] = used
			face[`{pad(row.day)} 不足`] = short
			face[`{pad(row.day)} 残り`] = (row.mirrorsHeld or 0) + (row.locketsHeld or 0)
		end
		local reb = (row.rebirths or 0) - prevReb
		if row.day >= 2 and row.day <= endDay then
			gained2 += gained
			rebirths2 += reb
		end
		prevReb = row.rebirths or 0
		prevFace = f
	end
	out.faceItemsByDay = face
	-- 不足が出なかったら、回した日数 + 1（「回した間は不足しない」）
	out.faceItemsFirstShortDay = firstShort or (nDays + 1)
	out.faceItemsSupplyRatio = if rebirths2 > 0 then gained2 / rebirths2 else nil
	return out
end

-- 成績表の指標の名前（Metrics.autoplay に足す）
Progress.METRICS = {
	"daysToDone",
	"maxGrowthShareOfDone",
	"fullGrowthShareOfDone",
	"growthEndShareOfDone",
	"doneParts",
	"rebirthSpread",
	"rebirth1LeadOnlineH",
	"rebirth2LeadOnlineH",
	"rebirth3LeadOnlineH",
	"rebirth1SpreadMin",
	"day1ThirdRebirthCount",
	"milestonesFirst30m",
	"milestoneGapMaxFirst30m",
	"milestones30mTo2h",
	"milestoneGapMax30mTo2h",
	"lateLoginMilestonesMean",
	"milestoneDensity",
	"upgradesPerPlayLogin",
	"upgradesPerPlayLoginLate",
	"upgradeBigShare",
	"upgradesPerLogin",
	"upgradesByDay",
	"upgradeQuietDay",
	"faceItemsByDay",
	"faceItemsFirstShortDay",
	"faceItemsSupplyRatio",
}

return Progress
