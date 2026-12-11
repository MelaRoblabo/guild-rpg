--!strict
-- Total に HP を入れる（D-404）：雇用・転生の合計と、光り方の出やすさ
local Hiring = require("../src/core/Hiring")
local Rebirth = require("../src/core/Rebirth")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local KEYS = { "str", "mag", "agi", "dex", "hp" }

	-- 雇用の Total（5項目の一様な抽選の和）が line 以上になる確率を数え上げで出す
	local function hireRate(line: number): number
		local dist: { [number]: number } = { [0] = 1 }
		for _, s in KEYS do
			local r = K.hireStatRange[s]
			local n = r.max - r.min + 1
			local nextDist: { [number]: number } = {}
			for v, p in dist do
				for x = r.min, r.max do
					nextDist[v + x] = (nextDist[v + x] or 0) + p / n
				end
			end
			dist = nextDist
		end
		local sum = 0
		for v, p in dist do
			if v >= line then
				sum += p
			end
		end
		return sum
	end

	-- 転生の Total の段の出やすさ（固定シードで抽選を重ねる）
	local function rebirthRates(base: any, newRebirthCount: number, n: number): (number, number)
		local rng = Rng.new(404 + newRebirthCount)
		local bonusMax = Rebirth.bonusMax(base, master)
		local amazing, great = 0, 0
		for _ = 1, n do
			local tier = Rebirth.totalTier(Rebirth.rollBonus(base, newRebirthCount, rng, master), bonusMax, master)
			if tier == "amazing" then
				amazing += 1
			elseif tier == "great" then
				great += 1
			end
		end
		return amazing / n, great / n
	end

	describe("D-404 Total に HP を入れる", function()
		it("D-404 雇用の Total は HP を含む5項目の合計", function()
			expect(Hiring.total({ str = 10, mag = 20, agi = 30, dex = 40, hp = 50 })).toBe(150)
		end)

		it("D-404 転生の Total は HP を含む5項目の合計", function()
			expect(Rebirth.total({ str = 1, mag = 2, agi = 3, dex = 4, hp = 5 })).toBe(15)
		end)

		it(
			"D-404 雇用の Great は約12%・Amazing は約2%（HP なしの 110・130 のときと同じ出やすさ）",
			function()
				local great, amazing = hireRate(K.hireTotalGreat), hireRate(K.hireTotalAmazing)
				expect(great > 0.10 and great < 0.14).toBe(true)
				expect(amazing > 0.012 and amazing < 0.025).toBe(true)
			end
		)

		it("D-404 転生の光り方は各項目の「加算分÷上限」の平均で決める", function()
			local max = { str = 10, mag = 10, agi = 10, dex = 10, hp = 100 }
			-- 合計の割合なら HP だけで決まってしまうが、平均なら各項目が同じ重さ
			expect(Rebirth.bonusRatio({ str = 10, mag = 10, agi = 10, dex = 10, hp = 0 }, max)).toBeCloseTo(0.8)
			expect(Rebirth.totalTier({ str = 10, mag = 10, agi = 10, dex = 10, hp = 0 }, max, master)).toBe("amazing")
			expect(Rebirth.totalTier({ str = 7, mag = 7, agi = 7, dex = 7, hp = 0 }, max, master)).toBe(nil)
			-- 上限が0の項目は数えない
			expect(Rebirth.bonusRatio({ str = 5, mag = 0, agi = 0, dex = 0, hp = 0 }, {
				str = 10,
				mag = 0,
				agi = 0,
				dex = 0,
				hp = 0,
			})).toBeCloseTo(0.5)
		end)

		it("D-404 転生の Amazing は約0.1%・Great は約1%（職業によらない）", function()
			-- 戦士（STR と HP が伸びる）と盗賊（AGI と DEX が伸びる）の Lv20 前後の素の値
			local warrior = { str = 96, mag = 20, agi = 39, dex = 20, hp = 145 }
			local thief = { str = 58, mag = 20, agi = 77, dex = 96, hp = 107 }
			for _, base in { warrior, thief } do
				local amazing, great = rebirthRates(base, 1, 60000)
				expect(amazing > 0.0003 and amazing < 0.004).toBe(true)
				expect(great > 0.005 and great < 0.02).toBe(true)
			end
		end)
	end)
end
