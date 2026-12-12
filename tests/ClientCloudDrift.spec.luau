--!strict
-- マップの賑やかしの雲（D-429）
local CloudDrift = require("../src/client/world/CloudDrift")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function lcg(seed: number): () -> number
		local x = seed
		return function()
			x = (x * 1103515245 + 12345) % 2147483648
			return x / 2147483648
		end
	end

	local function farthestInside(c: CloudDrift.Cloud, tt: number): number
		-- かたまりのうち、地図の真ん中にいちばん近いものの距離（影の広がりの分を引く）
		local best = math.huge
		for i, p in c.puffs do
			local x, z = CloudDrift.puff(c, i, tt)
			best = math.min(best, math.max(math.abs(x), math.abs(z)) - p.size)
		end
		return best
	end

	describe(
		"D-429 雲の影は地図の外から入って風下の外へ抜け、薄くなるのは地図の外だけ",
		function()
			it(
				"始めと終わりはどのかたまりも地図の外、真ん中のころは見えきっている",
				function()
					local half = 95
					for seed = 1, 20 do
						local c = CloudDrift.plan(lcg(seed), half, nil)
						expect(farthestInside(c, 0) > half).toBe(true)
						expect(farthestInside(c, c.length) > half).toBe(true)
						-- 薄い間（出し入れ）は影が地図の外
						expect(farthestInside(c, CloudDrift.FADE) > half).toBe(true)
						expect(farthestInside(c, c.length - CloudDrift.FADE) > half).toBe(true)
						local _, _, mid = CloudDrift.at(c, c.length / 2)
						expect(mid).toBe(1)
					end
				end
			)
			it("通る点を決めると、その秒に雲の真ん中の影がそこへ来る", function()
				local c, at = CloudDrift.plan(lcg(7), 95, { x = 12, z = -30 })
				local x, z = CloudDrift.at(c, at)
				expect(math.abs(x - 12) < 1e-6 and math.abs(z + 30) < 1e-6).toBe(true)
			end)
		end
	)

	describe(
		"D-429 雲は大きさの違うかたまりを寄せて作り、渡るうちに形がゆっくり変わる",
		function()
			it("かたまりの数と大きさが雲ごとに違う", function()
				local counts = {}
				for seed = 1, 30 do
					local c = CloudDrift.plan(lcg(seed), 95, nil)
					expect(#c.puffs >= CloudDrift.PUFFS_MIN and #c.puffs <= CloudDrift.PUFFS_MAX).toBe(true)
					counts[#c.puffs] = true
					for _, p in c.puffs do
						expect(p.size <= c.size).toBe(true)
					end
				end
				local kinds = 0
				for _ in counts do
					kinds += 1
				end
				expect(kinds >= 3).toBe(true)
			end)
			it(
				"かたまりどうしの間が時間で少しずつ変わるが、ばらばらにはならない",
				function()
					local c = CloudDrift.plan(lcg(11), 95, nil)
					local function gap(tt: number): number
						local x1, z1 = CloudDrift.puff(c, 1, tt)
						local x2, z2 = CloudDrift.puff(c, 2, tt)
						return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
					end
					local a, b = gap(0), gap(c.length / 2)
					expect(math.abs(a - b) > 0.5).toBe(true)
					for k = 0, 10 do
						expect(gap(c.length * k / 10) < c.size * 2).toBe(true)
					end
				end
			)
		end
	)
end
