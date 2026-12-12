--!strict
-- マップの賑やかしのスズメの群れ（D-429）
local SparrowFlock = require("../src/client/world/SparrowFlock")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function seq(values: { number }): () -> number
		local i = 0
		return function()
			i += 1
			return values[((i - 1) % #values) + 1]
		end
	end

	local rand = seq({ 0.31, 0.72, 0.55, 0.18, 0.93, 0.07, 0.64, 0.42, 0.86, 0.25 })
	local flock = SparrowFlock.plan(5, -3, 1, 0, rand, 32)

	describe("D-429 スズメは馬車の道に沿って群れでついばむ", function()
		it("5〜8羽で、道に沿った広がりの中にいて、近づきすぎない", function()
			local n = #flock.birds
			expect(n >= SparrowFlock.COUNT_MIN and n <= SparrowFlock.COUNT_MAX).toBe(true)
			for i, a in flock.birds do
				expect(math.abs(a.x - 5) <= SparrowFlock.SPREAD_ALONG + 1e-6).toBe(true)
				expect(math.abs(a.z + 3) <= SparrowFlock.SPREAD_ACROSS + 1e-6).toBe(true)
				for j, b in flock.birds do
					if i ~= j then
						expect((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 >= SparrowFlock.GAP ^ 2 - 1e-9).toBe(true)
					end
				end
			end
		end)
		it("跳ねる・ついばむをくり返す（どちらもある）", function()
			local hop, peck = 0, 0
			for _, b in flock.birds do
				for _, a in b.acts do
					if a.kind == "hop" then
						hop += 1
					else
						peck += 1
					end
				end
			end
			expect(hop > 0 and peck > 0).toBe(true)
		end)
		it("ついばむ間は体を前へ倒し、跳ねる間は地面から浮く", function()
			local b = flock.birds[1]
			local sawPitch, sawHop = false, false
			local tt = 0
			while tt < 32 do
				local _, _, y, _, pitch = SparrowFlock.ground(flock, b, tt)
				if pitch > SparrowFlock.PECK_PITCH * 0.5 then
					sawPitch = true
				end
				if y > SparrowFlock.HOP_HEIGHT * 0.5 then
					sawHop = true
				end
				expect(y >= 0 and y <= SparrowFlock.HOP_HEIGHT + 1e-6).toBe(true)
				tt += 0.02
			end
			expect(sawPitch and sawHop).toBe(true)
		end)
	end)

	describe("D-429 スズメは馬車が近づくと一斉に飛び立ち、離れて消える", function()
		it("1羽ずつのずれは STAGGER の中", function()
			for _, b in flock.birds do
				expect(b.delay >= 0 and b.delay <= SparrowFlock.STAGGER).toBe(true)
			end
		end)
		it("逃げる向きへ離れながら上り、最後は見えなくなる", function()
			local b = flock.birds[1]
			local away = 0 -- +X へ逃げる
			local x1, _, y1, _, _, _, s1 = SparrowFlock.flight(b, 0.5, 0, 0, away)
			local x2, _, y2, _, _, _, s2 = SparrowFlock.flight(b, 1.5, 0, 0, away)
			local _, _, _, _, _, _, s3 =
				SparrowFlock.flight(b, SparrowFlock.FADE_DELAY + SparrowFlock.FADE_TIME, 0, 0, away)
			expect(math.abs(b.scatter) <= SparrowFlock.SCATTER + 1e-6).toBe(true)
			expect(x2 > x1 and x1 > 0).toBe(true)
			expect(y1 > 0.5 and y2 > y1 - SparrowFlock.BOUND * 2).toBe(true)
			expect(s1).toBe(1)
			expect(s2 > 0).toBe(true)
			expect(s3).toBe(0)
		end)
	end)
end
