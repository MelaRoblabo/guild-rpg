--!strict
-- トレーニングの長押し中の表示（D-232 ⑦）
local TrainHold = require("../src/client/guild/TrainHold")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	describe("D-232 ⑦ トレーニングの長押し中の表示", function()
		it("D-232 レベルが上がる前は、増えた能力を出さない", function()
			expect(TrainHold.gains(5, { hp = 100 }, 5, { hp = 100 })).toBe(nil)
		end)
		it("D-232 何レベル上がっても、長押しを始めたときからの合計を出す", function()
			local from = { hp = 100, str = 10, mag = 3 }
			local a = TrainHold.gains(5, from, 6, { hp = 108, str = 12, mag = 3 }) :: any
			expect(a.hp).toBe(8)
			expect(a.str).toBe(2)
			expect(a.mag).toBe(0)
			local b = TrainHold.gains(5, from, 9, { hp = 131, str = 17, mag = 4 }) :: any
			expect(b.hp).toBe(31)
			expect(b.str).toBe(7)
			expect(b.mag).toBe(1)
		end)
	end)
end
