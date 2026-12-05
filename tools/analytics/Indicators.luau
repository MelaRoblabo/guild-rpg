--!strict
-- 系列の表から報告の指標を出す（MA-3。手引き docs/reports/Analytics_playbook.md §3 の「見えたこと」）
-- 指標の名前は src/data/AnalyticsReport.luau の rules（metric・look）が使う。名前を変えたら表も直す。
-- 値は数（割合は 0〜1）か、分布の表 { [値] = 数 }、または文字。取れないときは入れない（nil）。

local Snapshot = require("./Snapshot")

local Indicators = {}

Indicators.NAMES = {
	"dau",
	"dauDays",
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
	end
	if series.dauByNew then
		I.newUsers = total(only(series.dauByNew, { IsNewUser = "true" }))
	end
	I.d1 = series.d1 and series.d1[1] and Snapshot.mean(series.d1[1])
	I.d7 = series.d7 and series.d7[1] and Snapshot.mean(series.d7[1])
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
	if series.funnelUsers then
		local st = steps(only(series.funnelUsers, { FunnelName = R.onboardingFunnelName }), #onb)
		if st[1] > 0 then
			I.onboardingSteps = st
			-- P1：チュートリアルの中の段（締めまで）で、いちばん大きい離脱
			local worst, at = -1, nil
			for i = 1, doneStep - 1 do
				local c = ratio(st[i] - st[i + 1], st[i])
				if c and c > worst then
					worst, at = c, i
				end
			end
			if at then
				I.onboardingStepChurnMax = worst
				I.onboardingStepChurnMaxAt = `{at}→{at + 1} {onb[at].name}→{onb[at + 1].name}`
			end
			-- P4：締め → 初めて自分で送り出す
			if doneStep > 0 and onb[doneStep + 1] then
				I.firstOwnDispatchChurn = ratio(st[doneStep] - st[doneStep + 1], st[doneStep])
			end
			-- P3：Skip 率（締めに届いた人のうち Skip した人）
			if series.customUsers and doneStep > 0 then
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
	if series.onboardingSeconds and doneStep > 0 then
		local dist = byDim(only(series.onboardingSeconds, { FunnelStep = tostring(doneStep) }), "CustomField1")
		local med = medianBand(dist)
		if med then
			I.tutorialSecondsMedian = med
			I.tutorialSecondsRatio = (bandLow(med) :: number) / R.tutorialSecondsExpected
		end
	end

	-- Journeys（D-387 ③）
	if series.journeyNodes then
		local nodes = byDim(only(series.journeyNodes, { JourneyName = "FirstDay" }), "ToNode")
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
		local src = total(only(series.economy, { FlowType = "Source" }))
		local snk = total(only(series.economy, { FlowType = "Sink" }))
		I.economySinkPerSource = ratio(snk, src)
		local byTx = {}
		for _, s in series.economy do
			local k = `{s.dims.FlowType or "?"}:{s.dims.TransactionType or "?"}`
			byTx[k] = (byTx[k] or 0) + Snapshot.sum(s)
		end
		I.economyByTransaction = byTx
	end
	local w = series.wallet and series.wallet[1]
	if w and #w.points >= 2 and w.points[1].value > 0 then
		I.walletGrowth = w.points[#w.points].value / w.points[1].value - 1
	end
	return I
end

return Indicators
