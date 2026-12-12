--!strict
-- マップの賑やかしの鷹の飛び方（D-429）
local BirdFlight = require("../src/client/world/BirdFlight")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	-- 決まった並びの乱数（テスト用）
	local function seq(values: { number }): () -> number
		local i = 0
		return function()
			i += 1
			return values[((i - 1) % #values) + 1]
		end
	end

	local function len(x: number, y: number, z: number): number
		return math.sqrt(x * x + y * y + z * z)
	end

	local plan = BirdFlight.plan(10, -5, seq({ 0.3, 0.7, 0.5, 0.2, 0.9, 0.1, 0.6, 0.4 }))

	describe("D-429 鷹は遠くから入り、輪を回って去る", function()
		it(
			"始めと終わりは輪の外の離れた所にいる（そこでは見えていない：fade）",
			function()
				local x0, _, z0 = BirdFlight.at(plan, 0)
				local x1, _, z1 = BirdFlight.at(plan, plan.total)
				expect(len(x0 - plan.cx, 0, z0 - plan.cz) > plan.radius + 10).toBe(true)
				expect(len(x1 - plan.cx, 0, z1 - plan.cz) > plan.radius + 10).toBe(true)
			end
		)
		it("輪を回る間は中心から半径の距離にいて、内側へ傾いている", function()
			local mid = (plan.tIn + plan.tOut) / 2
			local x, _, z, _, _, bank = BirdFlight.at(plan, mid)
			local d = len(x - plan.cx, 0, z - plan.cz)
			expect(math.abs(d - plan.radius) < 1e-6).toBe(true)
			expect(bank).toBe(1)
		end)
		it("道の継ぎ目で位置が飛ばない（1フレームで速さより大きく動かない）", function()
			local dt = 1 / 60
			local px, py, pz = BirdFlight.at(plan, 0)
			local tt = dt
			while tt <= plan.total do
				local x, y, z = BirdFlight.at(plan, tt)
				local move = len(x - px, y - py, z - pz)
				expect(move < BirdFlight.SPEED * dt * 1.5 + 0.01).toBe(true)
				px, py, pz = x, y, z
				tt += dt
			end
		end)
		it("進む向きは長さ1で、傾きは 0〜1", function()
			for _, tt in { 0, plan.tIn - 0.5, plan.tIn + 1, plan.tOut + 1, plan.total } do
				local _, _, _, dx, dz, bank = BirdFlight.at(plan, tt)
				expect(math.abs(len(dx, 0, dz) - 1) < 1e-6).toBe(true)
				expect(bank >= 0 and bank <= 1).toBe(true)
			end
		end)
	end)

	describe("D-429 鷹はふだん滑空し、たまに数回だけ羽ばたく", function()
		it("入ってくるときは羽ばたき、輪の間にも羽ばたく回がある", function()
			expect(plan.bouts[1].at).toBe(0)
			local inside = 0
			for _, b in plan.bouts do
				if b.at > plan.tIn and b.at < plan.tOut then
					inside += 1
				end
			end
			expect(inside >= 1).toBe(true)
		end)
		it("羽ばたいていない間は浅い V 字（翼を少し上げる）で、体は浮かない", function()
			local b = plan.bouts[2]
			local gap = b.at - 1.2 -- 直前の羽ばたきが終わったあと
			local shoulder, _, heave = BirdFlight.wings(plan, gap)
			expect(shoulder > 0 and shoulder < BirdFlight.FLAP_AMP * 0.5).toBe(true)
			expect(heave).toBe(0)
		end)
		it("羽ばたく間は付け根が大きく上下する", function()
			local b = plan.bouts[2]
			local hi, lo = -math.huge, math.huge
			local tt = b.at
			while tt < b.at + b.beats / BirdFlight.FLAP_HZ do
				local s = BirdFlight.wings(plan, tt)
				hi = math.max(hi, s)
				lo = math.min(lo, s)
				tt += 0.01
			end
			expect(hi - lo > BirdFlight.FLAP_AMP).toBe(true)
		end)
	end)

	describe(
		"D-429 鷹は現れるときに少しずつ見え、カメラから離れる向きへ去りながら薄くなって消える",
		function()
			it("始めは見えず、輪を回る間は見え、終わりには消えている", function()
				expect(BirdFlight.fade(plan, 0)).toBe(0)
				expect(BirdFlight.fade(plan, (plan.tIn + plan.tOut) / 2)).toBe(1)
				expect(BirdFlight.fade(plan, plan.total)).toBe(0)
			end)
			it("去る向きはカメラから離れる向き", function()
				for _, away in { { 0, 1 }, { 1, 0 }, { -0.6, -0.8 } } do
					local p = BirdFlight.plan(0, 0, seq({ 0.3, 0.7, 0.5, 0.2, 0.9, 0.1, 0.6, 0.4 }), away[1], away[2])
					local _, _, _, dx, dz = BirdFlight.at(p, p.tOut + 1)
					expect(math.abs(dx - away[1]) < 1e-6 and math.abs(dz - away[2]) < 1e-6).toBe(true)
					expect(p.laps >= BirdFlight.LAPS_MIN).toBe(true)
				end
			end)
		end
	)
end
