--!strict
-- マップの賑やかしの鹿（D-429）
local DeerRun = require("../src/client/world/DeerRun")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function seq(values: { number }): () -> number
		local i = 0
		return function()
			i += 1
			return values[((i - 1) % #values) + 1]
		end
	end

	local deer = DeerRun.plan(3, 4, 0.5, seq({ 0.2, 0.6 }))

	describe(
		"D-429 鹿は道ばたで草を食み、馬車に気づくと固まってから跳ねて逃げる",
		function()
			it("食んでいる間はその場で首を下げ上げし、脚は動かさない", function()
				local low, high = 0, -1
				local tt = 0
				while tt < DeerRun.GRAZE_PERIOD * 2 do
					local p = DeerRun.pose(deer, tt, nil, nil)
					expect(p.x).toBe(3)
					expect(p.z).toBe(4)
					expect(p.legF).toBe(0)
					low = math.min(low, p.neck)
					high = math.max(high, p.neck)
					tt += 0.05
				end
				expect(low < DeerRun.GRAZE_NECK * 0.9).toBe(true)
				expect(high > -0.1).toBe(true)
			end)
			it("気づいたら頭を上げ、固まっている間は動かない", function()
				local alertAt = 5
				local p = DeerRun.pose(deer, alertAt + DeerRun.ALERT_UP + DeerRun.FREEZE * 0.5, alertAt, 2)
				expect(math.abs(p.neck - DeerRun.ALERT_NECK) < 1e-6).toBe(true)
				expect(p.x).toBe(3)
				expect(p.tail).toBe(DeerRun.TAIL_UP)
			end)
			it("逃げる向きへ離れながら跳ね（浮く・脚を振る）、最後は消える", function()
				local alertAt, away = 5, 0 -- +X へ逃げる
				local run0 = alertAt + DeerRun.ALERT_UP + DeerRun.FREEZE
				local maxY, maxLeg = 0, 0
				local tt = run0
				while tt < run0 + 2 do
					local p = DeerRun.pose(deer, tt, alertAt, away)
					maxY = math.max(maxY, p.y)
					maxLeg = math.max(maxLeg, math.abs(p.legF))
					tt += 0.02
				end
				local p1 = DeerRun.pose(deer, run0 + 1, alertAt, away)
				local p2 = DeerRun.pose(deer, run0 + 2, alertAt, away)
				expect(p2.x > p1.x and p1.x > 3).toBe(true)
				expect(maxY > DeerRun.BOUND_HEIGHT * 0.8).toBe(true)
				expect(maxLeg > DeerRun.LEG_SWING * 0.8).toBe(true)
				local last = DeerRun.pose(deer, alertAt + DeerRun.leaveLength(), alertAt, away)
				expect(last.shown).toBe(0)
			end)
		end
	)
end
