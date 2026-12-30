--!strict
-- 系列の表から報告の指標を出す（MA-3。手引き docs/reports/Analytics_playbook.md §3 の「見えたこと」）
-- 指標の名前は src/data/AnalyticsReport.luau の rules（metric・look）が使う。名前を変えたら表も直す。
-- 値は数（割合は 0〜1）か、分布の表 { [値] = 数 }、または文字。取れないときは入れない（nil）。

local Goal = require("./Goal")
local Snapshot = require("./Snapshot")

local Indicators = {}

Indicators.NAMES = {
	"dau",
	"dauDays",
	"days",
	"newUsers",
	"d1",
	"d7",
	"sessionMinutes",
	"playtimePerDau",
	"onboardingSteps",
	"onboardingStepChurnMax",
	"onboardingStepChurnMaxAt",
	"firstOwnDispatchChurn",
	"tutorialSecondsMedian",
	"tutorialSecondsRatio",
	"skipRate",
	"loadingLeaveRate",
	"firstRunRetreatRate",
	"firstDayNodes",
	"dailyQuestRate",
	"hireCancelRate",
	"rebirthCompletion",
	"retreatsByDungeon",
	"dungeonRuns",
	"retreatRateByDungeon",
	"retreatRateMax",
	"retreatRateMaxAt",
	"playtimeClaimedByMinutes",
	"blockedGoldPerDau",
	"blockedByTarget",
	"economySinkPerSource",
	"economyByTransaction",
	"walletGrowth",
	"levelCapByDays",
	"warehouseFullPerDau",
	-- KPI（docs/reports/KPI_design.md §4）
	"mau",
	"stickiness",
	"d30",
	"d1BySource",
	"d1ByPlatform",
	"peakCcu",
	"peakPerAverage",
	"dauByPlatform",
	"dauByCountry",
	"impressionsBySource",
	"playsBySource",
	"qualifiedPlayRateBySource",
	"rfyPlayThrough",
	"rfyBounce60",
	"rfyBounce180",
	"rfyPlaytimeD1",
	"rfyPlaytime2to7",
	"rfyPlaytime8to28",
	"rfyPlayDays2to7",
	"rfyPlayDays8to28",
	"rfyCoplay2to7",
	"rfySessions2to7",
	"rfySpendDays2to7",
	"rfySpend2to7",
	"tutorialDoneRate",
	"firstOwnDispatchRate",
	"newOver10",
	"entryLeave20", -- 新しい人の、最初の20秒で抜けた率
	"entryLeave20ByStage", -- その内訳（場面ごと。全体に対する率）
	"entryLeave20ByStyle", -- 見た読み込み画面ごとの人数
	"entryCount",
	"entryOver5m", -- 同じことを自分の計測（EntryEnded）で出した値。K17 と照らす
	"firstSession5m",
	"firstSessionBuckets", -- Roblox の帯のままの人数
	"revenue",
	"revenuePerMonth",
	"revenueBySource",
	"payerCvr",
	"arppu",
	"arpdau",
	"arpdauByPlatform",
	"arpdauByCountry",
	"itemRevenue",
	"purchaseFunnel",
	"storeByPlace",
	"firstPurchaseByDays",
	"firstPurchaseByProduct",
	"firstClearUsers",
	"economyBySku",
	"itemFlow",
	"invitesPerDau",
	"crashRate",
	"fpsWorst",
	"serverFps",
	"serverCrash",
	"benchmarks",
}

local function lower(s: string?): string
	return string.lower(s or "")
end

local function only(list: { Snapshot.Series }?, want: { [string]: string }): { Snapshot.Series }
	local out = {}
	for _, s in list or {} do
		local ok = true
		for k, v in want do
			if lower(s.dims[k]) ~= lower(v) then
				ok = false
				break
			end
		end
		if ok then
			table.insert(out, s)
		end
	end
	return out
end

local function total(list: { Snapshot.Series }): number
	local t = 0
	for _, s in list do
		t += Snapshot.sum(s)
	end
	return t
end

-- 次元 dim の値ごとの合計
local function byDim(list: { Snapshot.Series }, dim: string): { [string]: number }
	local out = {}
	for _, s in list do
		local k = s.dims[dim] or "?"
		out[k] = (out[k] or 0) + Snapshot.sum(s)
	end
	return out
end

local function ratio(a: number?, b: number?): number?
	if a == nil or b == nil or b <= 0 then
		return nil
	end
	return a / b
end

-- 最初の系列に f を当てる（系列が1つの指標）
local function first(list: { Snapshot.Series }?, f: (Snapshot.Series) -> number?): number?
	return if list and list[1] then f(list[1]) else nil
end

-- 日ごとの率を、その日の人数で重み付けして平均する（人数は時刻の日付で合わせる）。
-- 人のいない日は入らない。重みがどの日にもなければ「数字がない」（nil）
local function weighted(rates: { Snapshot.Series }?, weights: { Snapshot.Series }?): number?
	local rate, weight = rates and rates[1], weights and weights[1]
	if rate == nil or weight == nil then
		return nil
	end
	local byDay: { [string]: number } = {}
	for _, p in weight.points do
		byDay[string.sub(p.time, 1, 10)] = p.value
	end
	local sum, n = 0, 0
	for _, p in rate.points do
		local w = byDay[string.sub(p.time, 1, 10)] or 0
		sum += p.value * w
		n += w
	end
	return if n > 0 then sum / n else nil
end

-- 経済の量。出（Sink）は API から負の数で返るので、大きさにそろえる
local function amount(s: Snapshot.Series): number
	return math.abs(Snapshot.sum(s))
end

-- 次元 dim の値ごとの平均（率は足せない）
local function meanByDim(list: { Snapshot.Series }?, dim: string): { [string]: number }?
	if list == nil then
		return nil
	end
	local out = {}
	for _, s in list do
		out[s.dims[dim] or "?"] = Snapshot.mean(s)
	end
	return out
end

local function extreme(t: { [string]: number }?, pick: (number, number) -> number): number?
	local best: number? = nil
	for _, v in t or {} do
		best = if best then pick(best, v) else v
	end
	return best
end

-- 帯「lo-hi」「lo+」の下限
local function bandLow(band: string): number?
	return tonumber(string.match(band, "^(%d+)"))
end

-- 分布 { [帯] = 人数 } の中央の帯
local function medianBand(dist: { [string]: number }): string?
	local keys = {}
	local n = 0
	for k, v in dist do
		if bandLow(k) then
			table.insert(keys, k)
			n += v
		end
	end
	if n <= 0 then
		return nil
	end
	table.sort(keys, function(a, b)
		return (bandLow(a) :: number) < (bandLow(b) :: number)
	end)
	local acc = 0
	for _, k in keys do
		acc += dist[k]
		if acc >= n / 2 then
			return k
		end
	end
	return keys[#keys]
end

-- 段ごとの人数（ファネルの段の番号 → 人数）
local function steps(list: { Snapshot.Series }, count: number): { number }
	local out = {}
	for i = 1, count do
		out[i] = total(only(list, { FunnelStep = tostring(i) }))
	end
	return out
end

function Indicators.compute(series: { [string]: { Snapshot.Series } }, master: any): { [string]: any }
	local A = master.analytics
	local R = master.analyticsReport
	local I: { [string]: any } = {}

	-- 標準の数字
	local dau = series.dau and series.dau[1]
	if dau then
		I.dau = Snapshot.mean(dau)
		I.dauDays = Snapshot.sum(dau)
		I.days = #dau.points
	end
	if series.dauByNew then
		I.newUsers = total(only(series.dauByNew, { IsNewUser = "New" }))
	end
	-- 継続率は「その日に始めた人」の数で重み付け（始めた人がいない日は数えない）
	I.d1 = weighted(series.d1, series.newByDay)
	I.d7 = weighted(series.d7, series.newByDay)
	I.sessionMinutes = series.sessionMinutes and series.sessionMinutes[1] and Snapshot.mean(series.sessionMinutes[1])
	I.playtimePerDau = series.playtimePerDau and series.playtimePerDau[1] and Snapshot.mean(series.playtimePerDau[1])

	-- オンボーディング（D-387 ①）
	local onb = A.onboarding
	local doneStep = 0
	for i, s in onb do
		if s.name == "TutorialDone" then
			doneStep = i
		end
	end
	-- 最後までやった人（done）と Skip した人（skip）のファネル
	local function split(list: any, n: number): any?
		if list == nil then
			return nil
		end
		local r = {
			done = steps(only(list, { CustomField1 = "done" }), n),
			skip = steps(only(list, { CustomField1 = "skip" }), n),
		}
		return if r.done[1] + r.skip[1] > 0 then r else nil
	end
	local after = split(series.afterTutorial, #A.funnels.AfterTutorial)
	I.afterTutorial = after
	I.stay = split(series.stay, #A.funnels.Stay)
	if series.funnelUsers then
		local entry = steps(only(series.funnelUsers, { FunnelName = "Entry" }), #A.funnels.Entry)
		I.loadingLeaveRate = ratio(entry[1] - entry[#entry], entry[1])
		local st = steps(only(series.funnelUsers, { FunnelName = R.onboardingFunnelName }), #onb)
		if st[1] > 0 then
			I.onboardingSteps = st
			-- P1：チュートリアルの中の段（締めまで）で、いちばん大きい離脱
			local worst, at = -1, nil
			for i = 1, doneStep - 1 do
				-- Skip できるのは着任の章だけ。Skip した人は「離れた」に数えない
				local from = st[i] - (if i == 1 and after then after.skip[1] else 0)
				local c = if from > 0 then ratio(from - st[i + 1], from) else nil
				if c and c > worst then
					worst, at = c, i
				end
			end
			if at then
				I.onboardingStepChurnMax = worst
				I.onboardingStepChurnMaxAt = `{at}→{at + 1} {onb[at].name}→{onb[at + 1].name}`
			end
			-- P4：終わった（Skip を含む）→ 初めて自分で送り出す
			if after then
				local ended = after.done[1] + after.skip[1]
				I.firstOwnDispatchChurn = ratio(ended - after.done[2] - after.skip[2], ended)
			elseif doneStep > 0 and onb[doneStep + 1] then
				I.firstOwnDispatchChurn = ratio(st[doneStep] - st[doneStep + 1], st[doneStep])
			end
			-- K3：終わりまで来た率（Skip を含む）
			I.tutorialDoneRate = ratio(if after then after.done[1] + after.skip[1] else st[doneStep], st[1])
			I.firstOwnDispatchRate = if I.firstOwnDispatchChurn then 1 - I.firstOwnDispatchChurn else nil
			-- P3：Skip 率（締めに届いた人のうち Skip した人）
			if after then
				I.skipRate = ratio(after.skip[1], after.done[1] + after.skip[1])
			elseif series.customUsers and doneStep > 0 then
				I.skipRate =
					ratio(total(only(series.customUsers, { CustomEventName = "TutorialSkipped" })), st[doneStep])
			end
		end
		-- P15・P12：雇う・転生のファネル
		local hire = steps(only(series.funnelUsers, { FunnelName = "Hire" }), #A.funnels.Hire)
		if hire[1] > 0 then
			I.hireCancelRate = 1 - hire[#hire] / hire[1]
		end
		local reb = steps(only(series.funnelUsers, { FunnelName = "Rebirth" }), #A.funnels.Rebirth)
		if reb[1] > 0 then
			I.rebirthCompletion = reb[#reb] / reb[1]
		end
	end
	-- P2：締めに届いた人の「入ってからの秒」の中央の帯
	-- （Skip しないで終えた人。ファネルの項目は最初の段の値しか残らないので、独自のイベントで見る）
	if series.customUsers then
		local dist = byDim(
			only(series.customUsers, { CustomEventName = "TutorialEnded", CustomField2 = "done" }),
			"CustomField1"
		)
		local med = medianBand(dist)
		if med then
			I.tutorialSecondsMedian = med
			I.tutorialSecondsRatio = (bandLow(med) :: number) / R.tutorialSecondsExpected
		end
	end

	-- Journeys（D-387 ③）
	if series.journeyNodes then
		local nodes = byDim(only(series.journeyNodes, { JourneyName = "FirstDay" }), "FromNode")
		if next(nodes) then
			I.firstDayNodes = nodes
			local cl, rt = nodes.Cleared or 0, nodes.Retreated or 0
			I.firstRunRetreatRate = ratio(rt, cl + rt)
		end
	end

	-- 独自のイベント（D-387 ⑥・D-390 §4）。項目は表の fields の順に CustomField1〜3
	local cc, cu = series.customCount, series.customUsers
	if cc then
		local daily = total(only(cc, { CustomEventName = "QuestCompleted", CustomField1 = "daily" }))
		I.dailyQuestRate = ratio(daily, (I.dauDays or 0) * master.K.questDailyCount)
		I.retreatsByDungeon = byDim(only(cc, { CustomEventName = "Retreated" }), "CustomField1")
		I.blockedGoldPerDau = ratio(total(only(cc, { CustomEventName = "Blocked", CustomField1 = "gold" })), I.dauDays)
		I.blockedByTarget = byDim(only(cc, { CustomEventName = "Blocked" }), "CustomField2")
		I.warehouseFullPerDau = ratio(total(only(cc, { CustomEventName = "WarehouseFull" })), I.dauDays)
	end
	-- P6：ダンジョンごとの撤退率（D-391 DungeonResult。値＝回数。CustomField1＝ダンジョン、CustomField2＝結果）
	if series.dungeonResults then
		local runs: { [string]: number } = {}
		local retreats: { [string]: number } = {}
		for _, s in series.dungeonResults do
			local d = s.dims.CustomField1 or "?"
			local n = Snapshot.sum(s)
			runs[d] = (runs[d] or 0) + n
			if lower(s.dims.CustomField2) == "retreat" then
				retreats[d] = (retreats[d] or 0) + n
			end
		end
		local rates: { [string]: number } = {}
		local worst, at = -1, nil
		local order = {}
		for d in runs do
			table.insert(order, d)
		end
		table.sort(order)
		for _, d in order do
			if runs[d] > 0 then
				local r = (retreats[d] or 0) / runs[d]
				rates[d] = r
				if r > worst then
					worst, at = r, d
				end
			end
		end
		if at then
			I.dungeonRuns = runs
			I.retreatRateByDungeon = rates
			I.retreatRateMax = worst
			I.retreatRateMaxAt = `{at}（{math.floor(runs[at] + 0.5)} 回）`
		end
	end
	if cu then
		I.playtimeClaimedByMinutes = byDim(only(cu, { CustomEventName = "PlaytimeClaimed" }), "CustomField1")
		I.levelCapByDays = byDim(only(cu, { CustomEventName = "LevelCapReached" }), "CustomField1")
	end

	-- 経済（D-387 ⑤）
	if series.economy then
		local src, snk = 0, 0
		for _, s in only(series.economy, { FlowType = "Source" }) do
			src += amount(s)
		end
		for _, s in only(series.economy, { FlowType = "Sink" }) do
			snk += amount(s)
		end
		I.economySinkPerSource = ratio(snk, src)
		local byTx = {}
		for _, s in series.economy do
			local k = `{s.dims.FlowType or "?"}:{s.dims.TransactionType or "?"}`
			byTx[k] = (byTx[k] or 0) + amount(s)
		end
		I.economyByTransaction = byTx
	end
	local w = series.wallet and series.wallet[1]
	if w and #w.points >= 2 and w.points[1].value > 0 then
		I.walletGrowth = w.points[#w.points].value / w.points[1].value - 1
	end

	-- 継続・人数（KPI）
	I.mau = first(series.mau, function(s)
		return Snapshot.lastMean(s, 1)
	end)
	I.stickiness = first(series.stickiness, Snapshot.mean)
	I.d30 = weighted(series.d30, series.newByDay)
	I.d1BySource = meanByDim(series.d1BySource, "FirstPlayAcquisitionSource")
	I.d1ByPlatform = meanByDim(series.d1ByPlatform, "Platform")
	I.dauByPlatform = meanByDim(series.dauByPlatform, "Platform")
	I.dauByCountry = meanByDim(series.dauByCountry, "Country")
	I.peakCcu = first(series.peakCcu, Snapshot.max)
	if I.peakCcu and I.dau and I.playtimePerDau then
		-- 1日の最大の平均 ÷ 平均の同時接続
		local daily = first(series.peakCcu, Snapshot.mean)
		I.peakPerAverage = ratio(daily, Goal.averageCcu(I.dau, I.playtimePerDau))
	end

	-- 集客
	I.impressionsBySource = series.impressions and byDim(series.impressions, "AcquisitionSource")
	I.playsBySource = series.plays and byDim(series.plays, "AcquisitionSource")
	I.qualifiedPlayRateBySource = meanByDim(series.qualifiedPlayRate, "AcquisitionSource")
	for key, metric in
		{
			rfyPlayThrough = "RFYPlayThroughRate",
			rfyBounce60 = "RFYDuration0To60",
			rfyBounce180 = "RFYDuration61To180",
			rfyPlaytimeD1 = "RFYD1Playtime",
			rfyPlaytime2to7 = "RFYD2To7Playtime",
			rfyPlaytime8to28 = "RFYD8To28Playtime",
			rfyPlayDays2to7 = "RFYD2To7PlayDays",
			rfyPlayDays8to28 = "RFYD8To28PlayDays",
			rfyCoplay2to7 = "RFYD2To7CoplayDays",
			rfySessions2to7 = "RFYD2To7QualifiedPlaySessions",
			rfySpendDays2to7 = "RFYD2To7SpendDays",
			rfySpend2to7 = "RFYD2To7RobuxSpend",
		}
	do
		I[key] = first(series[metric], function(s)
			return Snapshot.lastMean(s, 7)
		end)
	end
	if series.newSessions then
		local all, long = 0, 0
		for band, n in byDim(series.newSessions, "CustomField1") do
			local lo = bandLow(band)
			if lo then
				all += n
				long += if lo >= 10 then n else 0
			end
		end
		I.newOver10 = ratio(long, all)
	end

	-- K17：新しい人の最初のセッションで、5分後も遊んでいる率。
	-- 帯の名前の形は資料にない。先頭の数字を分として読み、5分の境目がない・読めない帯があるときは率を出さない
	-- 最初の取り込みでは 0・30・60…1800 が返った（秒の累計とみられる）。この形では率は出ない。
	-- Creator Hub の値と照らすまで読み方は変えない
	if series.firstSessions then
		local buckets = byDim(series.firstSessions, "SessionTimeBucket")
		local all, long, edge, readable = 0, 0, false, true
		for band, n in buckets do
			local lo = bandLow(band)
			if lo == nil then
				readable = false
			else
				all += n
				long += if lo >= R.firstSessionMinutes then n else 0
				edge = edge or lo == R.firstSessionMinutes
			end
		end
		I.firstSessionBuckets = buckets
		if readable and edge then
			I.firstSession5m = ratio(long, all)
		end
	end

	-- 最初の20秒（EntryEnded）
	if series.newEntries then
		local all, left, stayed = 0, 0, 0
		local stages: { [string]: number }, styles: { [string]: number } = {}, {}
		for _, s in series.newEntries do
			local lo = bandLow(s.dims.CustomField1 or "")
			if lo then
				local n = Snapshot.sum(s)
				all += n
				stayed += if lo >= R.firstSessionMinutes * 60 then n else 0
				if lo < R.entryLeaveSeconds then
					left += n
					local stage, style = s.dims.CustomField2 or "?", s.dims.CustomField3 or "?"
					stages[stage] = (stages[stage] or 0) + n
					styles[style] = (styles[style] or 0) + n
				end
			end
		end
		if all > 0 then
			for k, n in stages do
				stages[k] = n / all
			end
			I.entryCount = all
			I.entryLeave20 = left / all
			I.entryOver5m = stayed / all
			I.entryLeave20ByStage = stages
			I.entryLeave20ByStyle = styles
		end
	end

	-- 課金
	local rev = series.revenue and series.revenue[1]
	if rev and #rev.points > 0 then
		I.revenue = Snapshot.sum(rev)
		I.revenuePerMonth = (Snapshot.mean(rev) :: number) * R.goal.daysPerMonth
	end
	I.revenueBySource = series.revenueBySource and byDim(series.revenueBySource, "RevenueSource")
	-- 課金率と ARPDAU は1日の人数で重み付け（期間の 課金した人・売上 ÷ 延べ人日 になる）
	I.payerCvr = weighted(series.payerCvr, series.dau)
	I.arppu = first(series.arppu, Snapshot.mean)
	I.arpdau = weighted(series.arpdau, series.dau)
	I.arpdauByPlatform = meanByDim(series.arpdauByPlatform, "Platform")
	I.arpdauByCountry = meanByDim(series.arpdauByCountry, "Country")
	I.itemRevenue = series.itemRevenue and byDim(series.itemRevenue, "ProductKey")
	if series.funnelUsers then
		local st = steps(only(series.funnelUsers, { FunnelName = "Purchase" }), #A.funnels.Purchase)
		if st[1] > 0 then
			I.purchaseFunnel = st
		end
	end
	-- 入口ごとの 見た人・開いた人・買った回数
	if cu and cc then
		local places: { [string]: { viewed: number, prompted: number, bought: number } } = {}
		for _, p in A.clientValues.StoreViewed.place do
			places[p] = {
				viewed = total(only(cu, { CustomEventName = "StoreViewed", CustomField1 = p })),
				prompted = total(only(cu, { CustomEventName = "StorePrompted", CustomField1 = p })),
				bought = total(
					only(cc, { CustomEventName = "StoreClosed", CustomField1 = p, CustomField3 = "bought" })
				),
			}
		end
		I.storeByPlace = places
	end
	if cu then
		-- 帯の下限が 1 のもの＝初めての購入
		local firsts = {}
		for _, s in only(cu, { CustomEventName = "Purchased" }) do
			if bandLow(s.dims.CustomField2 or "") == 1 then
				table.insert(firsts, s)
			end
		end
		I.firstPurchaseByProduct = byDim(firsts, "CustomField1")
		I.firstPurchaseByDays = byDim(firsts, "CustomField3")
		I.firstClearUsers = byDim(only(cu, { CustomEventName = "FirstClear" }), "CustomField1")
		I.invitesPerDau = ratio(total(only(cu, { CustomEventName = "InvitePrompted" })), I.dauDays)
	end

	-- 経済：何に使ったか・売っているアイテムの出入り
	if series.economyBySku then
		local by = {}
		for _, s in series.economyBySku do
			local k = `{s.dims.FlowType or "?"}:{s.dims.ItemSku or "?"}`
			by[k] = (by[k] or 0) + amount(s)
		end
		I.economyBySku = by
	end
	if series.itemFlow then
		local flow: { [string]: { source: number, sink: number, iap: number } } = {}
		for _, s in series.itemFlow do
			local id = s.dims.CurrencyType or "?"
			local e = flow[id] or { source = 0, sink = 0, iap = 0 }
			flow[id] = e
			local n = amount(s)
			if lower(s.dims.FlowType) == "sink" then
				e.sink += n
			else
				e.source += n
				e.iap += if lower(s.dims.TransactionType) == "iap" then n else 0
			end
		end
		I.itemFlow = flow
	end

	-- 動き：端末ごとのいちばん悪い値
	I.crashRate = extreme(meanByDim(series.crashRate, "Platform"), math.max)
	I.fpsWorst = extreme(meanByDim(series.fps, "Platform"), math.min)
	I.serverFps = first(series.serverFps, Snapshot.mean)
	I.serverCrash = first(series.serverCrash, Snapshot.sum)

	-- ほかのゲームとの比べ：[指標][パーセンタイル] = 最後の7日の平均
	if series.bench then
		local bench: { [string]: { [string]: number } } = {}
		for _, s in series.bench do
			local m, p = s.dims.Metric or "?", s.dims.Percentile or "?"
			bench[m] = bench[m] or {}
			bench[m][p] = Snapshot.lastMean(s, 7) :: number
		end
		I.benchmarks = bench
	end
	return I
end

return Indicators
