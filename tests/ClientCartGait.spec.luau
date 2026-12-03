--!strict
-- 馬車の馬の歩様と車輪（D-358）
local CartGait = require("../src/client/world/CartGait")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local LEN = 0.7 -- 脚の長さ（見本の脚と同じくらい）

	local function near(a: number, b: number, eps: number?): boolean
		return math.abs(a - b) <= (eps or 1e-6)
	end

	describe("D-358 速歩：対角の脚がそろって出る", function()
		it("左前と右後ろ、右前と左後ろが同じ角度・高さで動く", function()
			for _, dist in { 0, 0.13, 0.4, 0.77, 1.5 } do
				local a1, l1 = CartGait.legPose("LegFL", dist, LEN, 0)
				local a2, l2 = CartGait.legPose("LegHR", dist, LEN, 0)
				expect(near(a1, a2)).toBe(true)
				expect(near(l1, l2)).toBe(true)
				local b1, m1 = CartGait.legPose("LegFR", dist, LEN, 0)
				local b2, m2 = CartGait.legPose("LegHL", dist, LEN, 0)
				expect(near(b1, b2)).toBe(true)
				expect(near(m1, m2)).toBe(true)
			end
		end)
		it("2組は半周期ずれる（片方が着いている間、もう片方は浮いている）", function()
			local dist = CartGait.STRIDE * 0.2
			local _, liftA = CartGait.legPose("LegFL", dist, LEN, 0)
			local _, liftB = CartGait.legPose("LegFR", dist, LEN, 0)
			expect(liftA).toBe(0)
			expect(liftB > 0).toBe(true)
		end)
	end)

	describe("D-358 脚の位相は進んだ距離で進む（蹄が滑らない）", function()
		it("地面に着いている間、蹄の水平の動きは進んだ距離と同じ", function()
			-- 着いた瞬間から離れる瞬間まで：蹄は脚の付け根から見て len·sin(角度) だけ後ろへ動く
			local stance = CartGait.STRIDE * CartGait.DUTY
			local a0 = CartGait.leg(0, 0, LEN)
			local a1 = CartGait.leg(stance - 1e-9, 0, LEN)
			local moved = LEN * (math.sin(math.rad(a0)) - math.sin(math.rad(a1)))
			expect(near(moved, stance, 1e-6)).toBe(true)
		end)
		it("1周期進むと同じ姿に戻る", function()
			local a, l = CartGait.leg(0.3, 0, LEN)
			local b, m = CartGait.leg(0.3 + CartGait.STRIDE, 0, LEN)
			expect(near(a, b)).toBe(true)
			expect(near(l, m)).toBe(true)
		end)
	end)

	describe("D-358 車輪は 進んだ距離 ÷ 半径 で回る", function()
		it("半径 0.4 で 2π×0.4 進むと1回転", function()
			expect(near(math.abs(CartGait.wheel(2 * math.pi * 0.4, 0.4)), 2 * math.pi)).toBe(true)
		end)
		it("行きと帰りを通して距離は増え続ける（帰りで逆回転しない）", function()
			local L = 30
			expect(CartGait.distance(0.5, false, L)).toBe(15)
			expect(CartGait.distance(1, false, L)).toBe(30)
			expect(CartGait.distance(1, true, L)).toBe(30)
			expect(CartGait.distance(0.25, true, L)).toBe(52.5)
		end)
	end)

	describe("D-358・D-344 キャンプ中は待機", function()
		it("待機では脚を振らない（左後ろ脚だけ休めて前へ）", function()
			for _, dist in { 0, 0.3, 0.6 } do
				local a, l = CartGait.legPose("LegFL", dist, LEN, 1)
				expect(a).toBe(0)
				expect(l).toBe(0)
				local h = CartGait.legPose("LegHL", dist, LEN, 1)
				expect(h).toBe(CartGait.REST_LEG)
			end
		end)
		it("ときどき首を下げて草を食む（移動中は食まない）", function()
			local down = CartGait.GRAZE_DOWN + CartGait.GRAZE_HOLD / 2
			local neckIdle = CartGait.neckHead(0, down, 1)
			expect(neckIdle < -math.rad(30)).toBe(true)
			local neckWalk = CartGait.neckHead(0, down, 0)
			expect(math.abs(neckWalk) <= CartGait.NOD).toBe(true)
			local up = CartGait.GRAZE_PERIOD - 0.5
			expect(CartGait.graze(up)).toBe(0)
		end)
		it("移動と待機は BLEND_TIME 秒かけて切り替える", function()
			local half = CartGait.blend(0, 1, CartGait.BLEND_TIME / 2)
			expect(near(half, 0.5)).toBe(true)
			expect(CartGait.blend(half, 1, 10)).toBe(1)
			expect(CartGait.blend(1, 0, 10)).toBe(0)
		end)
	end)
end
