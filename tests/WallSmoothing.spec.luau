--!strict
-- 5つ目の壁をならす（D-403）：水没神殿の強さの伸びと、転生1周目の重さ
local Formulas = require("../src/core/Formulas")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	-- Lv1 → 上限 の必要経験値を、転生の経験値ボーナスで割った実質の量
	local function effectiveCycleExp(rebirths: number): number
		local cap = math.min(K.levelCapInitial + K.levelCapPerRebirth * rebirths, K.levelCapMax)
		local sum = 0
		for lv = 1, cap - 1 do
			sum += Formulas.expToNext(lv, K, rebirths)
		end
		return sum / (1 + K.rebirthExpBonusPerCount * rebirths)
	end

	describe("D-403 5つ目の壁をならす", function()
		-- D-403 ②（転生1周目を最初の周回より軽く）は D-416 で置き換えた：0周目を大きく軽くし（最初の転生を約30分に）、
		-- 1・2周目を重くして転生の間隔を広げる（D-405：0.5時間 → 2時間 → 約4時間）
		it("D-416 実質の必要経験値は 0周目 < 1周目 < 2周目（転生の間隔が広がる）", function()
			expect(effectiveCycleExp(0) < effectiveCycleExp(1)).toBe(true)
			expect(effectiveCycleExp(1) < effectiveCycleExp(2)).toBe(true)
		end)

		it(
			"D-403 5つ目（水没神殿）の強さ（HP×攻撃）の伸びは前のダンジョンの2倍未満",
			function()
				local list = master.dungeonList
				local d4, d5 = list[4], list[5]
				expect(d5.id).toBe("dng_sunken_temple")
				local step = (d5.base.hp * d5.base.atk) / (d4.base.hp * d4.base.atk)
				expect(step < 2).toBe(true)
				expect(step > 1).toBe(true)
			end
		)
	end)
end
