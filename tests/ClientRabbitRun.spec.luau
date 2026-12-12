--!strict
-- マップの賑やかしの兎（D-429）
local RabbitRun = require("../src/client/world/RabbitRun")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function lcg(seed: number): () -> number
		local x = seed
		return function()
			x = (x * 1103515245 + 12345) % 2147483648
			return x / 2147483648
		end
	end

	describe("D-429 兎はギルドの近くで暮らし、馬車が近づくとジグザグに逃げる", function()
		it("かじる・見る・跳ねるを混ぜ、家から WANDER より遠くへ行かない", function()
			for seed = 1, 20 do
				local r = RabbitRun.plan(10, -4, 0, lcg(seed))
				local kinds = {}
				for _, a in r.acts do
					kinds[a.kind] = true
					local d = math.sqrt((a.x1 - 10) ^ 2 + (a.z1 + 4) ^ 2)
					expect(d < RabbitRun.WANDER + RabbitRun.HOP_LEN_MAX).toBe(true)
				end
				expect(kinds.hop and (kinds.nibble or kinds.look)).toBe(true)
				expect(r.acts[#r.acts].at + r.acts[#r.acts].dur > r.idle).toBe(true)
			end
		end)
		it("跳ねている間は浮いて脚を振り、着いたら地面に戻る", function()
			local r = RabbitRun.plan(0, 0, 0, lcg(3))
			for _, a in r.acts do
				if a.kind == "hop" then
					local mid = RabbitRun.pose(r, a.at + a.dur / 2, nil, nil)
					local land = RabbitRun.pose(r, a.at + a.dur, nil, nil)
					expect(mid.y > RabbitRun.HOP_HEIGHT * 0.9).toBe(true)
					expect(mid.legH < 0 and mid.legF > 0).toBe(true)
					expect(math.abs(land.y) < 1e-6).toBe(true)
					break
				end
			end
		end)
		it("逃げると固まってから離れる向きへ駆け、最後は消える", function()
			local r = RabbitRun.plan(0, 0, 0, lcg(5))
			local alertAt = 4
			local at = RabbitRun.pose(r, alertAt, nil, nil)
			local frozen = RabbitRun.pose(r, alertAt + RabbitRun.FREEZE * 0.5, alertAt, 0)
			expect(frozen.x).toBe(at.x)
			local p = RabbitRun.pose(r, alertAt + RabbitRun.FREEZE + 1.5, alertAt, 0) -- +X へ逃げる
			expect(p.x - at.x > 4).toBe(true)
			expect(p.ears).toBe(RabbitRun.EAR_BACK)
			local last = RabbitRun.pose(r, alertAt + RabbitRun.leaveLength(), alertAt, 0)
			expect(last.shown).toBe(0)
		end)
	end)
end
