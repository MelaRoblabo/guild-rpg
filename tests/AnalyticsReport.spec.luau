--!strict
-- 毎週の報告（MA-3。tools/analytics）：取り込んだ答え → 指標 → 手引きの判定 → 報告
-- 答えは資料の形の見本（tools/analytics/Sample）。本物の場所には問い合わせない

local ApiSpec = require("../tools/analytics/ApiSpec")
local Goal = require("../tools/analytics/Goal")
local Http = require("../tools/analytics/Http")
local Indicators = require("../tools/analytics/Indicators")
local Kpi = require("../tools/analytics/Kpi")
local MasterData = require("../src/core/MasterData")
local Queries = require("../tools/analytics/Queries")
local Report = require("../tools/analytics/Report")
local Rules = require("../tools/analytics/Rules")
local Sample = require("../tools/analytics/Sample")
local Snapshot = require("../tools/analytics/Snapshot")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local R = master.analyticsReport

	local function indicatorsOf(opts: any?): { [string]: any }
		local series = Snapshot.build(Sample.answers(master, opts))
		return Indicators.compute(series, master)
	end
	local function ids(list: { any }): { [string]: boolean }
		local out = {}
		for _, m in list do
			out[m.rule.id] = true
		end
		return out
	end
	local function near(a: number?, b: number): boolean
		return a ~= nil and math.abs(a - b) < 1e-6
	end

	describe("D-390 判定の表は手引きの P1〜P15 と指標にそろっている", function()
		it("D-390 P1〜P15 が1つずつある", function()
			local seen = {}
			for _, r in R.rules do
				seen[r.id] = true
			end
			for i = 1, 15 do
				expect(seen["P" .. i]).toBe(true)
			end
		end)
		it("D-390 表の指標の名前は tools/analytics の指標にある", function()
			local names = {}
			for _, n in Indicators.NAMES do
				names[n] = true
			end
			for _, r in R.rules do
				if r.metric then
					expect(names[r.metric] or r.metric).toBe(true)
				end
				for _, k in r.look do
					expect(names[k] or k).toBe(true)
				end
			end
		end)
		it("D-390 判定の向きが違う表は検証で止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.AnalyticsReport.rules[1].op = "=="
			local bad = false
			for _, i in MasterData.validate(raw) do
				bad = bad or (i.level == "error" and string.find(i.path, "^AnalyticsReport") ~= nil)
			end
			expect(bad).toBe(true)
		end)
	end)

	describe("D-388 答えを読む", function()
		it("D-388 資料の形の答えを、次元つきの系列にする", function()
			local s = Snapshot.series({
				done = true,
				response = {
					values = {
						{
							breakdowns = { { dimension = "Platform", value = "Phone" } },
							dataPoints = { { time = "a", value = 3 }, { time = "b", value = 4 } },
						},
					},
				},
			})
			expect(s and s[1].dims.Platform).toBe("Phone")
			expect(s and Snapshot.sum(s[1])).toBe(7)
		end)
		it("D-388 失敗した答えは理由つきで外す", function()
			local _, problems = Snapshot.build(Sample.answers(master))
			expect(#problems).toBe(1)
			expect(string.find(problems[1], "^broken: 2001") ~= nil).toBe(true)
		end)
		it(
			"D-388 問い合わせの id は重ならず、資料の決まりに合い、オンボーディングは表のファネルの名前で絞る",
			function()
				local seen = {}
				local onb
				for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", master) do
					expect(seen[q.id]).toBe(nil)
					seen[q.id] = true
					expect(type(q.body.metric)).toBe("string")
					if q.kind == "metric" then
						expect(ApiSpec.check(q.body)).toBe(nil)
					end
					if q.id == `funnelUsers:FunnelName={R.onboardingFunnelName}` then
						onb = q
					end
				end
				expect(onb and onb.body.filter[1].values[1]).toBe(R.onboardingFunnelName)
			end
		)
	end)

	describe("D-390 指標と手引きの判定", function()
		it("D-390 見本の数から指標を出す", function()
			local I = indicatorsOf()
			expect(near(I.firstOwnDispatchChurn, 200 / 760)).toBe(true)
			expect(near(I.skipRate, 150 / 760)).toBe(true)
			expect(near(I.hireCancelRate, 0.25)).toBe(true)
			expect(near(I.firstRunRetreatRate, 180 / 560)).toBe(true)
			expect(near(I.dailyQuestRate, 2400 / (2310 * master.K.questDailyCount))).toBe(true)
			expect(I.tutorialSecondsMedian).toBe("300-600")
			expect(I.onboardingStepChurnMaxAt).toBe("2→3 CaveAppeared→FirstReturn")
		end)
		it("D-390 P4（締め→初めて自分で送り出す の離脱 20% 超え）だけ当てはまる", function()
			local res = Rules.evaluate(indicatorsOf(), R)
			local hit = ids(res.matched)
			expect(hit.P4).toBe(true)
			expect(#res.matched).toBe(1)
			expect(#res.missing).toBe(0)
		end)
		it(
			"D-534 最後までやった人と Skip した人を分けて取り、報告に並べる。Skip は離脱に数えない",
			function()
				local n = 0
				for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", master) do
					if string.find(q.id, "^afterTutorial:") or string.find(q.id, "^stay:") then
						n += 1
						expect(#q.body.filter).toBe(2)
					end
				end
				expect(n).toBe(4)
				local I = indicatorsOf()
				expect(I.afterTutorial.done[2]).toBe(470)
				expect(I.afterTutorial.skip[2]).toBe(90)
				expect(I.stay.skip[2]).toBe(45)
				expect(near(I.loadingLeaveRate, 0.1)).toBe(true)
				expect(near(I.tutorialDoneRate, 0.76)).toBe(true) -- 終わりまで来た人（Skip を含む）
				expect(I.onboardingStepChurnMax < 0.15).toBe(true) -- 着任の 1000→800 のうち 150 は Skip
				local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
				expect(
					string.find(md, "| AfterTutorial 2 OwnDispatch | 470（77.0%） | 90（60.0%） |", 1, true) ~= nil
				).toBe(true)
				expect(string.find(md, "| Stay 2 Min5 | 500（82.0%） | 45（30.0%） |", 1, true) ~= nil).toBe(true)
			end
		)
		it("D-390 P1：チュートリアルの中の1つの段で 15% を超えたら当てはまる", function()
			local I = indicatorsOf({ onboarding = { 1000, 950, 900, 700, 690, 680, 670, 660, 650, 600 } })
			expect(ids(Rules.evaluate(I, R).matched).P1).toBe(true)
			expect(I.onboardingStepChurnMaxAt).toBe("3→4 FirstReturn→FirstChestOpened")
		end)
		it("D-390 P2：締めに届いた人の秒の中央が想定の2倍以上なら当てはまる", function()
			local I = indicatorsOf({ seconds = { ["300-600"] = 100, ["600-900"] = 300, ["900+"] = 50 } })
			expect(I.tutorialSecondsRatio).toBe(600 / R.tutorialSecondsExpected)
			expect(ids(Rules.evaluate(I, R).matched).P2).toBe(true)
		end)
		it(
			"D-391 P6：ダンジョンごとの撤退率（DungeonResult の値の合計）が 50% を超えたら当てはまる",
			function()
				local I = indicatorsOf()
				expect(near(I.retreatRateMax, 80 / 240)).toBe(true)
				expect(I.retreatRateMaxAt).toBe("dng_tower（240 回）")
				expect(ids(Rules.evaluate(I, R).matched).P6).toBe(nil)
				local function s(d: string, res: string, n: number): any
					return {
						breakdowns = {
							{ dimension = "CustomField1", value = d },
							{ dimension = "CustomField2", value = res },
						},
						dataPoints = { { time = "t", value = n } },
					}
				end
				local I2 = indicatorsOf({
					dungeonResults = { s("dng_tower", "clear", 40), s("dng_tower", "retreat", 60) },
				})
				expect(near(I2.retreatRateMax, 0.6)).toBe(true)
				expect(ids(Rules.evaluate(I2, R).matched).P6).toBe(true)
			end
		)
		it("D-390 P8・P15：デイリーの達成率 30% 未満、雇用をやめた率 30% 超え", function()
			local I = indicatorsOf({ dailyQuests = 1000, hire = { 400, 300, 200 } })
			local hit = ids(Rules.evaluate(I, R).matched)
			expect(hit.P8).toBe(true)
			expect(hit.P15).toBe(true)
		end)
		it("D-390 数字が取れないときは判定せず「取れなかった」に入れる", function()
			local res = Rules.evaluate({}, R)
			expect(#res.matched).toBe(0)
			expect(#res.missing > 0).toBe(true)
			expect(#res.observe > 0).toBe(true)
		end)
	end)

	describe("D-388 資料の決まりに合わない問い合わせは送る前に止まる", function()
		it(
			"D-388 絞り込み専用の次元で分ける・必要な絞り込みがない・粒度が違う",
			function()
				local function body(metric: string, granularity: string, breakdown: { string }?, dim: string?): any
					return {
						metric = metric,
						granularity = granularity,
						breakdown = breakdown,
						filter = if dim then { { dimension = dim, values = { "x" }, operation = "In" } } else nil,
					}
				end
				expect(ApiSpec.check(body("FunnelUserTotalCount", "None", { "FunnelName" })) ~= nil).toBe(true)
				expect(ApiSpec.check(body("EconomyTransactionAmount", "None", { "FlowType" })) ~= nil).toBe(true)
				expect(ApiSpec.check(body("ForwardD1Retention", "None")) ~= nil).toBe(true)
				expect(ApiSpec.check(body("JourneyNodeUserCount", "None", { "ToNode" })) ~= nil).toBe(true)
				expect(ApiSpec.check(body("CustomEventCount", "None", { "CustomField1" }, "CustomEventName"))).toBe(nil)
			end
		)
		it(
			"D-388 継続率の窓は、戻ったかが決まっている日まで前へずらす（月・年・うるう日をまたぐ）",
			function()
				expect(Queries.shift("2027-01-01T00:00:00Z", -1)).toBe("2026-12-31T00:00:00Z")
				expect(Queries.shift("2028-03-01T00:00:00Z", -1)).toBe("2028-02-29T00:00:00Z")
				expect(Queries.shift("2027-01-31T00:00:00Z", 1)).toBe("2027-02-01T00:00:00Z")
				for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", master) do
					if q.id == "d7" then
						expect(q.body.startTime).toBe("2026-12-25T00:00:00Z")
						expect(q.body.endTime).toBe("2027-01-01T00:00:00Z")
					end
				end
			end
		)
	end)

	describe("D-388 目標からの逆算と KPI", function()
		it("D-388 同時接続と売上の目標から、要る DAU と ARPDAU を出す", function()
			local goal = {
				peakCcu = 1000,
				revenuePerMonth = 30000,
				daysPerMonth = 30,
				peakPerAverage = 2,
				lifetimeWindowDays = 90,
			}
			-- 平均 500 人 ＝ DAU × 30 ÷ 1440 → DAU 24,000。1日 1,000 Robux ÷ 24,000
			local n = Goal.need(goal, { playtime = 30, d1 = 0.2, d7 = 0.08, d30 = 0.03 })
			expect(near(n.dauForCcu, 24000)).toBe(true)
			expect(near(n.arpdau, 1000 / 24000)).toBe(true)
			expect(near(n.newPerDay * n.lifetimeDays, 24000)).toBe(true)
		end)
		it("D-388 1人が残す延べ日数は D1・D7・D30 を通る線の合計", function()
			expect(near(Goal.lifetimeDays(0.2, 0.08, 0.03, 1), 1.2)).toBe(true)
			local d6, d7 = Goal.lifetimeDays(0.2, 0.08, 0.03, 6), Goal.lifetimeDays(0.2, 0.08, 0.03, 7)
			expect(near(d7 - d6, 0.08)).toBe(true)
			local d29, d30 = Goal.lifetimeDays(0.2, 0.08, 0.03, 29), Goal.lifetimeDays(0.2, 0.08, 0.03, 30)
			expect(near(d30 - d29, 0.03)).toBe(true)
			expect(Goal.lifetimeDays(0.2, 0, 0, 90)).toBe(1.2)
		end)
		it("D-388 最後の段の目安どおりなら、同時接続と売上の目標に両方届く", function()
			local v: { [string]: number } = {}
			for _, k in R.kpis do
				if k.gate then
					v[k.metric] = k.gate[#k.gate]
				end
			end
			local n = Goal.need(R.goal, { playtime = v.playtimePerDau, d1 = v.d1, d7 = v.d7, d30 = v.d30 })
			expect(v.arpdau >= n.arpdau).toBe(true)
			expect(v.payerCvr * v.arppu >= n.arpdau).toBe(true)
		end)
		it("D-388 KPI の指標は tools/analytics の指標にある", function()
			local names = {}
			for _, n in Indicators.NAMES do
				names[n] = true
			end
			for _, k in R.kpis do
				expect(names[k.metric] or k.metric).toBe(true)
			end
		end)
		it(
			"D-388 必須の KPI が通るまで次の段へ進まない。数字がないときも進まない",
			function()
				expect(Kpi.stage({}, R)).toBe(1)
				local I = indicatorsOf({ onboarding = { 1000, 950, 900, 880, 860, 840, 800, 780, 760, 560 } })
				-- 見本は段1の必須を全部満たし、段2（おすすめの信号と ARPDAU 0.3）で止まる
				expect(Kpi.stage(I, R)).toBe(2)
				local bad = indicatorsOf({ crash = 0.05 })
				expect(Kpi.stage(bad, R)).toBe(1)
			end
		)
		it("D-388 小さいほど良い KPI は、目安以下で通る", function()
			local function statusOf(I: any, id: string): string
				for _, r in Kpi.rows(I, R, 1) do
					if r.kpi.id == id then
						return r.status
					end
				end
				return "?"
			end
			expect(statusOf(indicatorsOf(), "K2")).toBe("pass") -- 0.2 ≤ 中央 0.25
			expect(statusOf(indicatorsOf({ bounce = 0.3 }), "K2")).toBe("fail")
			expect(statusOf(indicatorsOf({ bench = {} }), "K2")).toBe("nobar")
		end)
		it("D-388 入口ごとの数・初めての購入・アイテムの出入りを出す", function()
			local I = indicatorsOf()
			expect(I.storeByPlace.shop.viewed).toBe(420)
			expect(I.storeByPlace.shop.bought).toBe(8) -- やめた分は入れない
			expect(I.firstPurchaseByProduct.prd_locket_first).toBe(16)
			expect(I.firstPurchaseByProduct.pass_vip).toBe(nil) -- 2回目の購入
			expect(I.itemFlow.itm_potion_appearance_keep.iap).toBe(48)
			expect(I.itemFlow.itm_potion_appearance_keep.source).toBe(248)
			expect(near(I.newOver10, 0.5)).toBe(true)
		end)
		it(
			"D-516 最初のセッションで5分後も遊んでいる率（K17）は、65% を割ったら報告の先頭で知らせる",
			function()
				local function build(o: any?): (any, string)
					local I = indicatorsOf(o)
					return I, Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
				end
				local good, goodMd = build()
				expect(near(good.firstSession5m, 0.7)).toBe(true)
				expect(string.find(goodMd, "🚨", 1, true)).toBe(nil)
				local bad, badMd = build({ firstSessionShort = 350 })
				expect(bad.firstSession5m < 0.65).toBe(true)
				expect(string.find(badMd, "🚨 **K17", 1, true) ~= nil).toBe(true)
				expect(Kpi.stage(bad, R)).toBe(1)
				for _, k in R.kpis do
					if k.id == "K17" then
						for _, g in k.gate do
							expect(g).toBe(0.65)
						end
					end
				end
			end
		)
		it("D-516 帯の名前が読めない・5分の境目がないときは、率を出さない", function()
			local function compute(names: { string }): any
				local list = {}
				for _, n in names do
					table.insert(list, { dims = { SessionTimeBucket = n }, points = { { value = 10 } } })
				end
				return Indicators.compute({ firstSessions = list } :: any, master)
			end
			expect(compute({ "0-1", "Under5" }).firstSession5m).toBe(nil)
			expect(compute({ "0-3", "3-10", "10+" }).firstSession5m).toBe(nil)
		end)
		it("D-515 新しい人が最初の20秒で抜けた率を、場面ごとに出す", function()
			local I = indicatorsOf()
			expect(near(I.entryLeave20, 0.15)).toBe(true) -- 20-30 の帯は入れない
			expect(near(I.entryLeave20ByStage.compass, 0.05)).toBe(true)
			expect(near(I.entryLeave20ByStage.book, 0.1)).toBe(true)
			expect(I.entryLeave20ByStage.map).toBe(nil)
			expect(table.find(master.analytics.bands.entrySeconds, R.entryLeaveSeconds) ~= nil).toBe(true)
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			expect(string.find(md, "最初の20秒で抜けた率", 1, true) ~= nil).toBe(true)
		end)
		it("D-388 割合が1を超えたら、単位の疑いを報告に出す", function()
			local I = indicatorsOf({ payerCvr = 1.2 })
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			expect(string.find(md, "payerCvr が 1 を超えた", 1, true) ~= nil).toBe(true)
		end)
	end)

	-- 日付つきの系列（{ { 日, 値 } }）
	local function daily(dims: { [string]: string }, days: { { number } }): any
		local points = {}
		for _, d in days do
			table.insert(points, { time = string.format("2026-12-%02dT00:00:00Z", d[1]), value = d[2] })
		end
		return { dims = dims, points = points }
	end

	describe("D-388 API が返す値の形", function()
		it(
			"D-388 新しい人は IsNewUser=New（Returning は数えない）。問い合わせも New で絞る",
			function()
				local I = Indicators.compute(
					{
						dauByNew = {
							daily({ IsNewUser = "New" }, { { 21, 3 }, { 22, 4 } }),
							daily({ IsNewUser = "Returning" }, { { 21, 100 } }),
						},
					} :: any,
					master
				)
				expect(I.newUsers).toBe(7)
				expect(indicatorsOf().newUsers).toBe(1000)
				local n = 0
				for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", master) do
					for _, f in q.body.filter or {} do
						if f.dimension == "IsNewUser" then
							expect(f.values[1]).toBe("New")
							n += 1
						end
					end
				end
				expect(n).toBe(3) -- newByDay・newSessions・newEntries
			end
		)
		it("D-387 経済の出は負の数で返っても、大きさで数える", function()
			local function flow(dims: { [string]: string }, v: number): any
				return daily(dims, { { 21, v } })
			end
			local I = Indicators.compute(
				{
					economy = {
						flow({ FlowType = "Source", TransactionType = "Gameplay" }, 1000),
						flow({ FlowType = "Sink", TransactionType = "Shop" }, -800),
					},
					economyBySku = { flow({ FlowType = "Sink", ItemSku = "x" }, -702) },
					itemFlow = { flow({ CurrencyType = "itm", FlowType = "Sink" }, -702) },
				} :: any,
				master
			)
			expect(near(I.economySinkPerSource, 0.8)).toBe(true)
			expect(I.economyByTransaction["Sink:Shop"]).toBe(800)
			expect(I.economyBySku["Sink:x"]).toBe(702)
			expect(I.itemFlow.itm.sink).toBe(702)
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			expect(string.find(md, "| itm | 0 | 0 | 702 |", 1, true) ~= nil).toBe(true)
		end)
		it("D-388 大きい数の表示は、負の数でも崩れない", function()
			local I = indicatorsOf()
			I.itemFlow = { itm = { source = -1234567, iap = 0, sink = -702 } }
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			expect(string.find(md, "| itm | -1,234,567 | 0 | -702 |", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("D-388 日ごとの率は人数で重み付けする", function()
		it("D-388 継続率は、その日に始めた人の数で重み付けする", function()
			local rate = { daily({}, { { 21, 1 }, { 22, 0 }, { 23, 0.5 }, { 26, 0.02 } }) }
			-- 23日は始めた人がいない（人数の点がない）。並びが違っても日付で合わせる
			local new = { daily({}, { { 26, 200 }, { 22, 99 }, { 21, 1 }, { 25, 50 } }) }
			local I = Indicators.compute({ d1 = rate, d7 = rate, d30 = rate, newByDay = new } :: any, master)
			for _, v in { I.d1, I.d7, I.d30 } do
				expect(near(v, (1 * 1 + 0.02 * 200) / 300)).toBe(true)
			end
		end)
		it(
			"D-388 始めた人がいない期間・人数が取れないときは、継続率は数字がない",
			function()
				local rate = { daily({}, { { 21, 0 }, { 22, 0 } }) }
				local empty = Indicators.compute({ d7 = rate, newByDay = { daily({}, { { 21, 0 } }) } } :: any, master)
				expect(empty.d7).toBe(nil)
				expect(Indicators.compute({ d7 = rate } :: any, master).d7).toBe(nil)
			end
		)
		it("D-388 ARPDAU と課金率は、1日の人数で重み付けする", function()
			local I = Indicators.compute(
				{
					dau = { daily({}, { { 21, 1 }, { 22, 99 } }) },
					arpdau = { daily({}, { { 21, 100 }, { 22, 0 } }) },
					payerCvr = { daily({}, { { 21, 1 }, { 22, 0 } }) },
				} :: any,
				master
			)
			expect(near(I.arpdau, 1)).toBe(true)
			expect(near(I.payerCvr, 0.01)).toBe(true)
		end)
		it("D-388 人数の問い合わせは、D30 の窓の始まりから D1 の窓の終わりまで", function()
			local found = false
			for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", master) do
				if q.id == "newByDay" then
					found = true
					expect(q.body.startTime).toBe("2026-12-02T00:00:00Z")
					expect(q.body.endTime).toBe("2027-01-07T00:00:00Z")
				end
			end
			expect(found).toBe(true)
		end)
	end)

	describe("D-388 通信は curl（プロキシの証明書を読む）", function()
		it("D-388 検証を切る指定がなく、キーは引数に出さず標準入力で渡す", function()
			for _, a in Http.ARGS do
				expect(a == "-k" or a == "--insecure").toBe(false)
			end
			expect(Http.ARGS[1]).toBe("-q")
			local c = Http.config("POST", "https://example.com/a", { ["x-api-key"] = "secret" }, '{"a":"b\\c"}')
			expect(string.find(c, "insecure", 1, true)).toBe(nil)
			expect(string.find(c, 'header = "x-api-key: secret"', 1, true) ~= nil).toBe(true)
			expect(string.find(c, 'data-raw = "{\\"a\\":\\"b\\\\c\\"}"', 1, true) ~= nil).toBe(true)
		end)
		it("D-388 答えを状態の番号と本文に分ける。つながらないときは 0", function()
			local r = Http.parse(true, '{"a":1}\n\n202', "")
			expect(r.status).toBe(202)
			expect(r.body).toBe('{"a":1}\n')
			local bad = Http.parse(false, "\n000", "curl: (60) SSL")
			expect(bad.status).toBe(0)
			expect(bad.body).toBe("curl: (60) SSL")
		end)
	end)

	describe("D-516 最初の取り込みの帯の形", function()
		it(
			"D-516 0・30・60…の帯（秒とみられる）は、照らすまで分として率を出さない",
			function()
				local list = {}
				for _, b in { "0", "30", "60", "300", "600", "1800" } do
					table.insert(list, daily({ SessionTimeBucket = b }, { { 21, 10 } }))
				end
				expect(Indicators.compute({ firstSessions = list } :: any, master).firstSession5m).toBe(nil)
			end
		)
	end)

	describe("D-388 報告", function()
		it("D-388 報告に主な数字・判定・仮説の欄・要約がある", function()
			local I = indicatorsOf()
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			for _, h in
				{
					"## 1. 主な数字",
					"## 2. オンボーディング",
					"## 0. 目標までの道",
					"## 5. 課金と集客",
					"## 6. 手引きに当てはまったもの",
					"## 8. 仮説",
					"```json",
				}
			do
				expect(string.find(md, h, 1, true) ~= nil).toBe(true)
			end
			expect(string.find(md, "| P4 |", 1, true) ~= nil).toBe(true)
		end)
		it("D-388 前の週から大きく変わった数字に印を付ける", function()
			local I = indicatorsOf()
			local prev = Report.summary(I)
			prev.dau = I.dau / 2 -- 今週は倍
			local md = Report.build(I, prev, master, { startTime = "s", endTime = "e" }, "{}")
			expect(string.find(md, "+100% ⚠", 1, true) ~= nil).toBe(true)
		end)
		it("D-388 要約は数だけ（次の週と比べる）", function()
			local sum = Report.summary(indicatorsOf())
			for _, v in sum do
				expect(type(v)).toBe("number")
			end
			expect(sum.retreatsByDungeon).toBe(nil)
		end)
	end)
end
