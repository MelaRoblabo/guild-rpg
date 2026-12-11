--!strict
-- 送り出しの目安（D-352）：出発前に同じ探索を決まった種で回し、Safe・Fair・Hard・Hopeless の4段階に分ける
local Forecast = require("../src/core/Forecast")
local Game = require("../src/core/Game")
local Party = require("../src/core/Party")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local runs = K.forecast.runs

	local function scaled(snaps: { any }, mult: number): { any }
		local out = {}
		for _, s in snaps do
			local c = table.clone(s)
			c.atk = s.atk * mult
			c.maxHp = s.maxHp * mult
			c.pdef = s.pdef * mult
			c.mdef = s.mdef * mult
			c.dex = s.dex * mult -- 罠も避ける（深層は長く、罠が重なると全滅しうる：D-407）
			table.insert(out, c)
		end
		return out
	end

	describe("段の分け方", function()
		it("D-352 全回踏破は Safe", function()
			expect(Forecast.gradeOf(runs, runs, runs, K)).toBe("safe")
		end)
		it("D-352 踏破の割合が fairMin 以上なら Fair（全回でなくても）", function()
			local n = math.ceil(runs * K.forecast.fairMin)
			expect(Forecast.gradeOf(n, runs, runs, K)).toBe("fair")
			expect(Forecast.gradeOf(runs - 1, runs, runs, K)).toBe("fair")
		end)
		it("D-352 踏破が fairMin 未満で最初の戦闘に firstWinMin 以上勝てるなら Hard", function()
			local n = math.ceil(runs * K.forecast.fairMin) - 1
			local w = math.ceil(runs * K.forecast.firstWinMin)
			expect(Forecast.gradeOf(n, w, runs, K)).toBe("hard")
			expect(Forecast.gradeOf(0, runs, runs, K)).toBe("hard")
		end)
		it("D-352 最初の戦闘に勝つ割合が firstWinMin 未満なら Hopeless", function()
			local w = math.ceil(runs * K.forecast.firstWinMin) - 1
			expect(Forecast.gradeOf(0, w, runs, K)).toBe("hopeless")
			expect(Forecast.gradeOf(0, 0, runs, K)).toBe("hopeless")
		end)
	end)

	describe("計算", function()
		local state = Game.newState(master, 1, T0)
		local snaps = Party.snapshots(state, 1, master)
		local first = master.dungeonList[1].id
		local last = master.dungeonList[#master.dungeonList].id

		it(
			"D-352 回数は K.forecast.runs、とても強いパーティは Safe、とても弱いパーティは Hopeless",
			function()
				local strong = Forecast.run(scaled(snaps, 1000), last, master) :: Forecast.Result
				expect(strong.runs).toBe(runs)
				expect(strong.grade).toBe("safe")
				expect(strong.clears).toBe(runs)
				local weak = Forecast.run(scaled(snaps, 0.001), first, master) :: Forecast.Result
				expect(weak.grade).toBe("hopeless")
				expect(weak.firstWins).toBe(0)
			end
		)

		it(
			"D-352 同じパーティ・同じ行き先なら何度計算しても同じ結果（決まった種）",
			function()
				local a = Forecast.run(snaps, first, master) :: Forecast.Result
				local b = Forecast.run(snaps, first, master) :: Forecast.Result
				expect(a.clears).toBe(b.clears)
				expect(a.firstWins).toBe(b.firstWins)
				expect(a.grade).toBe(b.grade)
			end
		)

		it("D-352 メンバーがいない・知らないダンジョンなら nil", function()
			expect(Forecast.run({}, first, master)).toBe(nil)
			expect(Forecast.run(snaps, "dng_nowhere", master)).toBe(nil)
		end)

		it("D-352 問い合わせは状態の乱数を使わず、状態を変えない", function()
			local s = Game.newState(master, 7, T0)
			local before = s.rngCounter
			local r = Game.query.forecast(s, 1, first, master, T0)
			expect(r ~= nil).toBe(true)
			expect(s.rngCounter).toBe(before)
			local direct = Forecast.run(Party.snapshots(s, 1, master), first, master, {
				dailyTraitId = nil,
			}) :: Forecast.Result
			expect(direct.runs).toBe(runs)
		end)
	end)
end
