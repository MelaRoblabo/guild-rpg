--!strict
-- 馬車の道案内をする妖精の光の飛び方（D-270・D-277。src/client/hub/RoutePlan）
local RoutePlan = require("../src/client/hub/RoutePlan")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local L = 30
	local DT = 1 / 30

	describe("D-270 馬車の道案内", function()
		it("D-270 馬車の先に現れ、行き先へ向かって進み、道からはみ出さない", function()
			local w = RoutePlan.new()
			local start = RoutePlan.start({ 4 })
			expect(RoutePlan.step(w, start, L, DT)).toBe(true)
			expect(w.at).toBe(4 + RoutePlan.CLEAR)
			local last = w.at
			for _ = 1, 60 do
				RoutePlan.step(w, start, L, DT)
				expect(w.at >= last and w.at <= L).toBe(true)
				last = w.at
			end
			expect(w.shown).toBe(1)
		end)
		it("D-270 着いたら消えて休み、また馬車の先から案内する", function()
			local w = RoutePlan.new()
			local start = RoutePlan.start({ 10 })
			RoutePlan.step(w, start, L, DT)
			local again, dark = 0, false
			for _ = 1, 30 * 20 do
				if RoutePlan.step(w, start, L, DT) then
					again += 1
					expect(dark).toBe(true) -- 消えてから戻る
					expect(w.at).toBe(start)
				end
				dark = w.shown <= 0
			end
			expect(again >= 2).toBe(true)
		end)
		it("D-270 同じ道に何台いても、いちばん後ろの馬車の先から案内する", function()
			expect(RoutePlan.start({ 20, 5, 12 })).toBe(5 + RoutePlan.CLEAR)
		end)
		it("D-270 馬車が着くころには消える", function()
			local w = RoutePlan.new()
			for _ = 1, 40 do
				RoutePlan.step(w, 3, L, DT)
			end
			for _ = 1, 40 do
				expect(RoutePlan.step(w, RoutePlan.start({ L }), L, DT)).toBe(false)
			end
			expect(w.shown).toBe(0)
		end)
	end)
end
