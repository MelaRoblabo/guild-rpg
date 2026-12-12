--!strict
-- マップの賑やかしの狐（D-429）
local FoxRun = require("../src/client/world/FoxRun")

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
		"D-429 狐は道のそばの草地で嗅ぎ回り、ネズミ捕りの跳びかかりをして、馬車が来ると駆け去る",
		function()
			it("初めの数手のうちに必ず跳びかかる", function()
				for seed = 1, 30 do
					local f = FoxRun.plan(0, 0, 0, lcg(seed))
					local first = nil
					for i, a in f.acts do
						if a.kind == "pounce" then
							first = i
							break
						end
					end
					expect(first ~= nil and first <= FoxRun.POUNCE_FIRST).toBe(true)
				end
			end)
			it("家から離れすぎない", function()
				for seed = 1, 30 do
					local f = FoxRun.plan(10, -5, 1, lcg(seed))
					for _, a in f.acts do
						local d = math.sqrt((a.x1 - 10) ^ 2 + (a.z1 + 5) ^ 2)
						expect(d <= FoxRun.WANDER + FoxRun.TROT_LEN_MAX + FoxRun.LEAP_LEN).toBe(true)
					end
				end
			end)
			it("小走りは対角の脚をそろえて出す", function()
				local f = FoxRun.plan(0, 0, 0, lcg(4))
				local seen = false
				for _, a in f.acts do
					if a.kind == "trot" and a.dur > 1.2 then
						local p = FoxRun.pose(f, a.at + FoxRun.TURN_TIME + 0.4, nil, nil)
						expect(math.abs(p.legF - p.legHR) < 1e-9).toBe(true)
						expect(math.abs(p.legFR - p.legH) < 1e-9).toBe(true)
						expect(math.abs(p.legF + p.legFR) < 1e-9).toBe(true)
						seen = true
						break
					end
				end
				expect(seen).toBe(true)
			end)
			it("跳びかかりは高く跳んで頭から草むらへ落ちる", function()
				local f = FoxRun.plan(0, 0, 0, lcg(7))
				for _, a in f.acts do
					if a.kind == "pounce" then
						local top = FoxRun.pose(f, a.at + FoxRun.CROUCH + FoxRun.LEAP / 2, nil, nil)
						expect(top.y > FoxRun.LEAP_HEIGHT * 0.9).toBe(true)
						local dive = FoxRun.pose(f, a.at + FoxRun.CROUCH + FoxRun.LEAP * 0.95, nil, nil)
						expect(dive.pitch < 0).toBe(true)
						local dig = FoxRun.pose(f, a.at + FoxRun.CROUCH + FoxRun.LEAP + FoxRun.DIG * 0.6, nil, nil)
						expect(dig.pitch < 0 and dig.y == 0).toBe(true)
						break
					end
				end
			end)
			it("逃げると離れて薄くなって消える", function()
				local f = FoxRun.plan(0, 0, 0, lcg(2))
				local at = 3
				local a = FoxRun.pose(f, at, at, 0)
				local b = FoxRun.pose(f, at + FoxRun.leaveLength(), at, 0)
				expect(b.x - a.x > 3).toBe(true)
				expect(b.shown).toBe(0)
			end)
		end
	)
end
