--!strict
-- Analytics Query API と Benchmarks API に送る問い合わせの一覧（MA-3。KPI の設計 docs/reports/KPI_design.md）
-- 指標・次元の決まりは ApiSpec（資料から）。送る前に ApiSpec.check に通す。
--
-- 1つの問い合わせで1つのファネル・独自のイベント・通貨しか聞けない（名前は絞り込み専用）ので、名前ごとに分けて送る。
-- id は「まとまり:次元=値」。Snapshot が同じまとまりを1つに戻し、絞った次元の値を系列に付ける。
--
-- 資料で確かめられなかったこと（最初の取り込みで確かめる）：
--   - オンボーディングのファネルの FunnelName（AnalyticsReport.onboardingFunnelName）
--   - 割合の単位（0〜1 か %）。1 を超えたら報告の §8 に出る
--   - CustomField の値が送った文字のまま返るか

local Queries = {}

export type Query = { id: string, body: { [string]: any }, kind: string }

local LIMIT = 1000 -- 次元で分けた系列の数の上限（資料に最大値の記載なし）

-- 独自のイベント：まとまりごとに、聞く指標と名前
local CUSTOM = {
	{
		group = "customUsers",
		metric = "CustomEventCountUser",
		names = {
			"TutorialSkipped",
			"TutorialEnded",
			"PlaytimeClaimed",
			"LevelCapReached",
			"FirstClear",
			"Purchased",
			"StoreViewed",
			"StorePrompted",
			"InvitePrompted",
		},
	},
	{
		group = "customCount",
		metric = "CustomEventCount",
		names = { "QuestCompleted", "Retreated", "Blocked", "WarehouseFull", "StoreClosed", "Forged", "GreatReturned" },
	},
}

-- "YYYY-MM-DDT00:00:00Z" を days 日ずらす（うるう年も数える。グレゴリオ暦の通し日）
function Queries.shift(iso: string, days: number): string
	local ys, ms, ds = string.match(iso, "^(%d+)%-(%d+)%-(%d+)")
	local y, m, d = tonumber(ys) :: number, tonumber(ms) :: number, tonumber(ds) :: number
	local a = (14 - m) // 12
	local yy, mm = y + 4800 - a, m + 12 * a - 3
	local j = d + (153 * mm + 2) // 5 + 365 * yy + yy // 4 - yy // 100 + yy // 400 - 32045 + days
	local e = j + 32044
	local g = (4 * e + 3) // 146097
	local h = e - 146097 * g // 4
	local i = (4 * h + 3) // 1461
	local k = h - 1461 * i // 4
	local n = (5 * k + 2) // 153
	return string.format(
		"%04d-%02d-%02dT00:00:00Z",
		100 * g + i - 4800 + n // 10,
		n + 3 - 12 * (n // 10),
		k - (153 * n + 2) // 5 + 1
	)
end

function Queries.list(startTime: string, endTime: string, master: any): { Query }
	local R, A = master.analyticsReport, master.analytics
	local out: { Query } = {}
	local function q(
		id: string,
		metric: string,
		granularity: string,
		breakdown: { string }?,
		filter: { [string]: string }?,
		window: { from: string, to: string }?
	)
		local body: { [string]: any } = {
			metric = metric,
			granularity = granularity,
			startTime = if window then window.from else startTime,
			endTime = if window then window.to else endTime,
		}
		if breakdown then
			body.breakdown = breakdown
			if granularity == "None" then
				body.limit = LIMIT
			end
		end
		if filter then
			local list = {}
			for dimension, value in filter do
				table.insert(list, { dimension = dimension, values = { value }, operation = "In" })
			end
			body.filter = list
		end
		table.insert(out, { id = id, body = body, kind = "metric" })
	end
	-- 継続率の日付は「初めて遊んだ日」。戻ったかが決まっている日だけになるよう、窓を前へずらす
	local function cohort(days: number): { from: string, to: string }
		return { from = Queries.shift(startTime, -days), to = Queries.shift(endTime, -days) }
	end

	-- 人数・継続・遊んだ時間
	q("dau", "DailyActiveUsers", "OneDay")
	q("dauByNew", "DailyActiveUsers", "OneDay", { "IsNewUser" })
	q("dauByPlatform", "DailyActiveUsers", "OneDay", { "Platform" })
	q("dauByCountry", "DailyActiveUsers", "None", { "Country" })
	q("mau", "MonthlyActiveUsers", "OneDay")
	q("stickiness", "DauMauStickiness", "OneDay")
	q("d1", "ForwardD1Retention", "OneDay", nil, nil, cohort(1))
	q("d7", "ForwardD7Retention", "OneDay", nil, nil, cohort(7))
	q("d30", "ForwardD30Retention", "OneDay", nil, nil, cohort(30))
	-- 継続率の重み：その日に始めた人の数（いちばん前へずらした D30 の窓から、D1 の窓の終わりまで）
	q(
		"newByDay",
		"DailyActiveUsers",
		"OneDay",
		nil,
		{ IsNewUser = "New" },
		{ from = cohort(30).from, to = cohort(1).to }
	)
	q("d1BySource", "ForwardD1Retention", "OneDay", { "FirstPlayAcquisitionSource" }, nil, cohort(1))
	q("d1ByPlatform", "ForwardD1Retention", "OneDay", { "Platform" }, nil, cohort(1))
	q("sessionMinutes", "AverageSessionLengthMinutes", "None")
	q("playtimePerDau", "AveragePlayTimeMinutesPerDAU", "None")
	q("peakCcu", "PeakConcurrentPlayers", "OneDay")

	-- 集客
	q("impressions", "UniqueUsersWithImpressions", "None", { "AcquisitionSource" })
	q("plays", "UniqueUsersWithPlaySessions", "None", { "AcquisitionSource" })
	q("qualifiedPlayRate", "QualifiedEndToEndCVR", "None", { "AcquisitionSource" })

	-- ホームのおすすめの信号（資料 docs/discovery の Key signals）。数日遅れて決まるので28日分を取り、最後の7日をならす
	local month = { from = Queries.shift(endTime, -28), to = endTime }
	for _, m in
		{
			"RFYPlayThroughRate",
			"RFYDuration0To60",
			"RFYDuration61To180",
			"RFYD1Playtime",
			"RFYD2To7Playtime",
			"RFYD8To28Playtime",
			"RFYD2To7PlayDays",
			"RFYD8To28PlayDays",
			"RFYD2To7CoplayDays",
			"RFYD2To7QualifiedPlaySessions",
			"RFYD2To7SpendDays",
			"RFYD2To7RobuxSpend",
		}
	do
		q(m, m, "OneDay", nil, nil, month)
	end

	-- 課金
	q("revenue", "DailyRevenue", "OneDay")
	q("revenueBySource", "DailyRevenue", "None", { "RevenueSource" })
	q("payerCvr", "PayingUsersCVR", "OneDay")
	q("arppu", "AverageRevenuePerPayingUser", "OneDay")
	q("arpdau", "AverageRevenuePerUser", "OneDay")
	q("arpdauByPlatform", "AverageRevenuePerUser", "None", { "Platform" })
	q("arpdauByCountry", "AverageRevenuePerUser", "None", { "Country" })
	q("itemRevenue", "ItemMonetizationRevenue", "None", { "ProductKey" })

	-- 動き
	q("crashRate", "ClientCrashRate15m", "OneDay", { "Platform" })
	q("fps", "ClientFpsAvg", "OneDay", { "Platform" })
	q("serverFps", "ServerFrameRateAvg", "OneDay")
	q("serverCrash", "ServerCrashCount", "OneDay")

	-- ファネル（オンボーディングと、流れごと）
	local names = { R.onboardingFunnelName }
	for name in A.funnels do
		if name ~= "AfterTutorial" and name ~= "Stay" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		q(`funnelUsers:FunnelName={name}`, "FunnelUserTotalCount", "None", { "FunnelStep" }, { FunnelName = name })
	end

	-- 最後までやった人（done）と Skip した人（skip）を分けて見るファネル。項目は最初の段の値で絞られる
	for group, name in { afterTutorial = "AfterTutorial", stay = "Stay" } do
		for _, how in { "done", "skip" } do
			q(
				`{group}:CustomField1={how}`,
				"FunnelUserTotalCount",
				"None",
				{ "FunnelStep" },
				{ FunnelName = name, CustomField1 = how }
			)
		end
	end

	-- 独自のイベント
	for _, c in CUSTOM do
		for _, name in c.names do
			local fields = {}
			for i in A.customEvents[name].fields do
				table.insert(fields, `CustomField{i}`)
			end
			q(
				`{c.group}:CustomEventName={name}`,
				c.metric,
				"None",
				if #fields > 0 then fields else nil,
				{ CustomEventName = name }
			)
		end
	end
	q(
		"dungeonResults",
		"CustomEventSumValue",
		"None",
		{ "CustomField1", "CustomField2" },
		{ CustomEventName = "DungeonResult" }
	)
	-- 新しい人だけの、1回の長さ
	q(
		"newSessions",
		"CustomEventCount",
		"None",
		{ "CustomField1" },
		{ CustomEventName = "SessionEnded", IsNewUser = "New" }
	)

	-- 新しい人の最初のセッションの長さ（K17）
	q("firstSessions", "TotalSessionsEndedInBucket", "None", { "SessionTimeBucket" })
	-- 新しい人だけの、入ってから抜けるまでの秒と場面
	q(
		"newEntries",
		"CustomEventCount",
		"None",
		{ "CustomField1", "CustomField2", "CustomField3" },
		{ CustomEventName = "EntryEnded", IsNewUser = "New" }
	)

	-- Journeys（FromNode＝その分かれ道に来た人）
	q("journeyNodes", "JourneyNodeUserCount", "None", { "JourneyName", "FromNode" })

	-- 経済
	local gold = A.economy.currency
	q("economy", "EconomyTransactionAmount", "None", { "FlowType", "TransactionType" }, { CurrencyType = gold })
	q("economyBySku", "EconomyTransactionAmount", "None", { "FlowType", "ItemSku" }, { CurrencyType = gold })
	q("wallet", "EconomyAverageWalletBalance", "OneDay", nil, { CurrencyType = gold })
	for _, itemId in A.economy.items do
		q(
			`itemFlow:CurrencyType={itemId}`,
			"EconomyTransactionAmount",
			"None",
			{ "FlowType", "TransactionType" },
			{ CurrencyType = itemId }
		)
	end

	-- ほかのゲームとの比べ（Benchmarks API。experimental。endTime はその日を含む）
	for _, k in R.kpis do
		if k.bench then
			table.insert(out, {
				id = `bench:Metric={k.bench}`,
				kind = "benchmark",
				body = { metric = k.bench, startTime = month.from, endTime = Queries.shift(endTime, -1) },
			})
		end
	end
	return out
end

return Queries
