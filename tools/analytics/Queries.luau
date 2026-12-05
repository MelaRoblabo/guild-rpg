--!strict
-- Analytics Query API に送る問い合わせの一覧（MA-3。設計 §4）
-- 指標の名前・次元の名前は Roblox の資料（2026-12-05 時点、大文字小文字を区別）のとおり。
-- 返ってくる形は Snapshot.luau が読む。ここは universe やキーに関係しない（どの場所でも同じ問い合わせ）。
--
-- 資料で確かめられなかったこと（最初の取り込みで確かめる）：
--   - オンボーディングのファネルの FunnelName（AnalyticsReport.onboardingFunnelName）
--   - Journeys の分かれ道の次元（ここでは ToNode）
--   - CustomField の値が送った文字のまま返るか
--   - 進行のイベント（LogProgression…）の指標は資料にない。撤退率は独自のイベント DungeonResult の値の合計で見る（D-391）

local Queries = {}

export type Query = { id: string, body: { [string]: any } }

local LIMIT = 1000 -- 次元で分けた系列の数の上限（資料に最大値の記載なし）

function Queries.list(startTime: string, endTime: string, report: any): { Query }
	local function q(id: string, metric: string, granularity: string, breakdown: { string }?, filter: { any }?): Query
		local body: { [string]: any } = {
			metric = metric,
			granularity = granularity,
			startTime = startTime,
			endTime = endTime,
		}
		if breakdown then
			body.breakdown = breakdown
			if granularity == "None" then
				body.limit = LIMIT
			end
		end
		if filter then
			body.filter = filter
		end
		return { id = id, body = body }
	end
	return {
		q("dau", "DailyActiveUsers", "OneDay"),
		q("dauByNew", "DailyActiveUsers", "OneDay", { "IsNewUser" }),
		q("d1", "ForwardD1Retention", "OneDay"),
		q("d7", "ForwardD7Retention", "OneDay"),
		q("sessionMinutes", "AverageSessionLengthMinutes", "None"),
		q("playtimePerDau", "AveragePlayTimeMinutesPerDAU", "None"),
		q("funnelUsers", "FunnelUserTotalCount", "None", { "FunnelName", "FunnelStep" }),
		q(
			"onboardingSeconds",
			"FunnelUserTotalCount",
			"None",
			{ "FunnelStep", "CustomField1" },
			{ { dimension = "FunnelName", values = { report.onboardingFunnelName }, operation = "In" } }
		),
		q("customUsers", "CustomEventCountUser", "None", { "CustomEventName", "CustomField1", "CustomField2" }),
		q("customCount", "CustomEventCount", "None", { "CustomEventName", "CustomField1", "CustomField2" }),
		q(
			"dungeonResults",
			"CustomEventSumValue",
			"None",
			{ "CustomField1", "CustomField2" },
			{ { dimension = "CustomEventName", values = { "DungeonResult" }, operation = "In" } }
		),
		q("journeyNodes", "JourneyNodeUserCount", "None", { "JourneyName", "ToNode" }),
		q("economy", "EconomyTransactionAmount", "None", { "FlowType", "TransactionType" }),
		q("wallet", "EconomyAverageWalletBalance", "OneDay"),
	}
end

return Queries
