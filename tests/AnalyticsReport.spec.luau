--!strict
-- 毎週の報告（MA-3。tools/analytics）：取り込んだ答え → 指標 → 手引きの判定 → 報告
-- 答えは資料の形の見本（tools/analytics/Sample）。本物の場所には問い合わせない

local Indicators = require("../tools/analytics/Indicators")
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
			"D-388 問い合わせの id は重ならず、オンボーディングは表のファネルの名前で絞る",
			function()
				local seen = {}
				local onb
				for _, q in Queries.list("2027-01-01T00:00:00Z", "2027-01-08T00:00:00Z", R) do
					expect(seen[q.id]).toBe(nil)
					seen[q.id] = true
					expect(type(q.body.metric)).toBe("string")
					if q.id == "onboardingSeconds" then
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

	describe("D-388 報告", function()
		it("D-388 報告に主な数字・判定・仮説の欄・要約がある", function()
			local I = indicatorsOf()
			local md = Report.build(I, nil, master, { startTime = "s", endTime = "e" }, "{}")
			for _, h in
				{
					"## 1. 主な数字",
					"## 2. オンボーディング",
					"## 5. 手引きに当てはまったもの",
					"## 7. 仮説",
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
