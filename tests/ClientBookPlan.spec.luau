--!strict
-- 読み込み画面「写本」（D-482）の数の部分
local Plan = require("../src/first/BookPlan")
local FlightPlan = require("../src/client/hub/FlightPlan")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	describe("D-482 写本：物語は本当の読み込みを追い越さず、戻らない", function()
		it("読み込みが速くても、最短の秒より速くは進まない", function()
			local s, sec = 0, 0
			while s < 1 and sec < 30 do
				s = Plan.story(s, 1, 1 / 60)
				sec += 1 / 60
			end
			expect(math.abs(sec - Plan.STORY_MIN) < 0.05).toBe(true)
		end)
		it("読み込みが止まっている間は、そこで待つ", function()
			local s = 0
			for _ = 1, 1200 do
				s = Plan.story(s, 0.4, 1 / 60)
			end
			expect(math.abs(s - 0.4) < 1e-9).toBe(true)
			expect(Plan.story(s, 0.2, 1 / 60)).toBe(s)
		end)
	end)

	describe(
		"D-482 写本：縁飾りは奥の真ん中から手前の真ん中まで切れ目なくつながる",
		function()
			it("道はなめらかにつながり、両端は本ののどに来る", function()
				local L = Plan.borderLength(18, 11, 2.6)
				local px, pz = Plan.border(0, 18, 11, 2.6)
				expect(px).toBe(0)
				expect(pz).toBe(-11)
				local N = 2000
				for i = 1, N do
					local x, z = Plan.border(i / N * L, 18, 11, 2.6)
					local d = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
					expect(d <= L / N * 1.001 + 1e-9).toBe(true)
					px, pz = x, z
				end
				expect(math.abs(px) < 1e-6 and math.abs(pz - 11) < 1e-6).toBe(true)
			end)
			it("交わる所では、必ず片方だけがくぐる（かわるがわる）", function()
				for k = 1, 12 do
					local _, a = Plan.braid(1, k)
					local _, b = Plan.braid(2, k)
					expect(a ~= b).toBe(true)
					local _, a2 = Plan.braid(1, k + 1)
					expect(a ~= a2).toBe(true)
				end
			end)
		end
	)

	describe("D-482 写本：地図への切り替えは光が満ちている間に行う", function()
		it("切り替えの前後は幕が満ち、最後は消える", function()
			expect(Plan.glow(Plan.CUT - 0.02) > 0.99).toBe(true)
			expect(Plan.glow(Plan.CUT + 0.05) > 0.99).toBe(true)
			expect(Plan.glow(Plan.DIVE_AT)).toBe(0)
			expect(Plan.glow(Plan.CUT + 1.2) < 0.001).toBe(true)
		end)
	end)

	describe("D-506 写本：押したときの近道も、光が満ちている間に切り替える", function()
		it("本の途中：光は 0 から満ちる", function()
			expect(Plan.skip(0)).toBe(0)
			expect(Plan.skip(Plan.SKIP_IN)).toBe(1)
		end)
		it("飛んでいる途中：移る瞬間は満ち、最後は消える", function()
			expect(Plan.wipe(0)).toBe(0)
			expect(Plan.wipe(Plan.WIPE_IN) > 0.99).toBe(true)
			expect(Plan.wipe(Plan.WIPE_IN + 0.05) > 0.99).toBe(true)
			expect(Plan.wipe(Plan.WIPE_IN + Plan.WIPE_HOLD + Plan.WIPE_OUT)).toBe(0)
		end)
		it("街の近くから始まり、着く構図は同じで、ふつうの道よりずっと短い", function()
			local near = FlightPlan.nearKeys(26, 50)
			local last = near[#near]
			local v = FlightPlan.at(near, last.t + 1, 2)
			expect(v.d).toBe(26)
			expect(v.pitch).toBe(50)
			expect(v.yaw).toBe(FlightPlan.END_YAW)
			expect(last.t < FlightPlan.TIME / 3).toBe(true)
			expect(Plan.WIPE_UNTIL + Plan.WIPE_IN + last.t < FlightPlan.TIME).toBe(true) -- 移ったほうが早く着く所でだけ移る
		end)
	end)

	describe("D-482 写本：地図の上を飛んで街へ近づくカメラの道", function()
		local keys = FlightPlan.keys(26, 50)
		it("着く所は、いつものギルドへ寄った構図と同じ", function()
			local v = FlightPlan.at(keys, FlightPlan.TIME + 1, 2)
			expect(v.x).toBe(0)
			expect(v.z).toBe(0)
			expect(v.d).toBe(26)
			expect(v.pitch).toBe(50)
			expect(v.yaw).toBe(FlightPlan.END_YAW)
		end)
		it("動きはなめらかで、机の面に近づきすぎず、向きは戻らない", function()
			local dt = 1 / 60
			local last: Vector3? = nil
			local vel: Vector3? = nil
			local yaw = -math.huge
			for i = 0, math.floor(FlightPlan.TIME / dt) do
				local v = FlightPlan.at(keys, i * dt, 2)
				expect(v.yaw >= yaw - 1e-9).toBe(true)
				yaw = v.yaw
				local p, y = math.rad(v.pitch), math.rad(v.yaw)
				local cam = vector.create(
					v.x + v.d * math.cos(p) * math.sin(y),
					v.d * math.sin(p),
					v.z + v.d * math.cos(p) * math.cos(y)
				)
				expect(cam.y > 3.5).toBe(true)
				if last then
					local now = (cam - last :: any) / dt
					if vel then
						expect(vector.magnitude(now - vel :: any) < 4).toBe(true) -- 速さが急に変わらない
					end
					vel = now :: any
				end
				last = cam :: any
			end
		end)
	end)
end
