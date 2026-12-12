--!strict
-- マップの賑やかしの渡り鳥（D-429）
local GooseFlock = require("../src/client/world/GooseFlock")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function lcg(seed: number): () -> number
		local x = seed
		return function()
			x = (x * 1103515245 + 12345) % 2147483648
			return x / 2147483648
		end
	end

	describe(
		"D-429 ガンの群れは V 字に並んで、見ている所の近くをまっすぐ渡っていく",
		function()
			it("数は 7〜13 羽で、先頭の後ろに左右へ斜めに並ぶ", function()
				for seed = 1, 20 do
					local f = GooseFlock.plan(0, 0, lcg(seed))
					local n = #f.geese
					expect(n >= GooseFlock.COUNT_MIN and n <= GooseFlock.COUNT_MAX).toBe(true)
					local left, right = 0, 0
					for i = 2, n do
						local g = f.geese[i]
						expect(g.back > 0).toBe(true)
						if g.side > 0 then
							right += 1
						else
							left += 1
						end
					end
					expect(left >= 1 and right >= 1).toBe(true)
				end
			end)
			it("注目点の近くを通り、始めと終わりは見えない", function()
				local f = GooseFlock.plan(10, -20, lcg(3))
				local nearest = math.huge
				local tt = 0
				while tt < f.length do
					local x, _, z = GooseFlock.at(f, 1, tt)
					nearest = math.min(nearest, math.sqrt((x - 10) ^ 2 + (z + 20) ^ 2))
					tt += 0.1
				end
				expect(nearest <= GooseFlock.OFFSET + GooseFlock.WOBBLE + 0.5).toBe(true)
				for i = 1, #f.geese do
					local _, _, _, a = GooseFlock.at(f, i, 0)
					local _, _, _, b = GooseFlock.at(f, i, f.length)
					expect(a).toBe(0)
					expect(b).toBe(0)
				end
			end)
			it("1羽ずつ羽ばたきの拍がずれる", function()
				local f = GooseFlock.plan(0, 0, lcg(9))
				local same = 0
				local s1 = GooseFlock.wings(f, 1, 1.0)
				for i = 2, #f.geese do
					local s = GooseFlock.wings(f, i, 1.0)
					if math.abs(s - s1) < 1e-3 then
						same += 1
					end
				end
				expect(same < #f.geese - 1).toBe(true)
			end)
		end
	)
end
