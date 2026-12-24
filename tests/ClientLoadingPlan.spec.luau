--!strict
-- 読み込み画面（D-431）の数の部分
local LoadingPlan = require("../src/first/LoadingPlan")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local P = LoadingPlan

	describe(
		"D-431 読み込み画面の進み具合は本当の読み込みに合わせて、戻らずに進む",
		function()
			it("内訳は合わせて 1 で、全部そろうと 1 になる", function()
				expect(math.abs(P.CLIENT + P.ASSETS + P.DATA - 1) < 1e-9).toBe(true)
				expect(P.progress(10, 10, true)).toBe(1)
				expect(P.progress(0, 10, false)).toBe(P.CLIENT)
				expect(P.progress(5, 10, false) < P.progress(5, 10, true)).toBe(true)
				-- 読む物がなければ絵の分は済んだことにする
				expect(math.abs(P.progress(0, 0, false) - (P.CLIENT + P.ASSETS)) < 1e-9).toBe(true)
			end)
			it(
				"見せる値は本当の値へ寄り、戻らず、止まっていても次の段の手前で止まる",
				function()
					local s = 0
					for _ = 1, 600 do
						s = P.approach(s, 0.3, 0.85, 1 / 60)
					end
					expect(s > 0.3 and s <= 0.83 + 1e-9).toBe(true)
					local before = s
					s = P.approach(s, 0.1, 0.85, 1 / 60) -- 本当の値が小さく届いても戻らない
					expect(s >= before).toBe(true)
					for _ = 1, 6000 do
						s = P.approach(s, 0.3, 0.85, 1 / 60)
					end
					expect(s <= 0.83 + 1e-9).toBe(true)
				end
			)
			it("読み終わったら残りはすぐ満ちる", function()
				local s = 0.4
				local tt = 0
				while s < 1 and tt < 2 do
					s = P.fill(s, 1 / 60)
					tt += 1 / 60
				end
				expect(s).toBe(1)
				expect(tt < P.LOCK).toBe(true)
			end)
			it("目盛りは北から時計回りに、進み具合の分だけ灯る", function()
				expect(P.ticksLit(0)).toBe(0)
				expect(P.ticksLit(0.5)).toBe(P.TICKS / 2)
				expect(P.ticksLit(1)).toBe(P.TICKS)
				expect(P.tickAngle(1)).toBe(0)
				expect(P.tickAngle(P.TICKS / 4 + 1)).toBe(90)
				expect(P.isMajor(1) and P.isMajor(P.MAJOR_EVERY + 1)).toBe(true)
				expect(P.isMajor(2)).toBe(false)
			end)
		end
	)

	describe(
		"D-431 読み終わったら針が北で止まり、羅針盤のガラスが澄んで、窓が画面の外まで開く",
		function()
			it("針は揺れながら探し、読み終わると北で止まる", function()
				local moved = false
				for i = 0, 100 do
					if math.abs(P.needleSearch(i * 0.1)) > 10 then
						moved = true
					end
				end
				expect(moved).toBe(true)
				expect(math.abs(P.needleSettle(30, 0))).toBe(30)
				expect(math.abs(P.needleSettle(30, P.LOCK)) < 2).toBe(true)
			end)
			it(
				"窓は止める段では閉じたまま、澄む段で縁の内側まで、開く段で画面の対角の外まで広がる",
				function()
					local d, diag = 400, 1500
					expect(P.outro(0, d, diag).hole).toBe(0)
					expect(P.outro(P.LOCK * 0.9, d, diag).hole).toBe(0)
					local cleared = P.outro(P.LOCK + P.CLEAR, d, diag)
					expect(math.abs(cleared.hole - P.CLEAR_SHARE) < 1e-6).toBe(true)
					local last = P.outro(P.total(), d, diag)
					expect(last.done).toBe(true)
					expect(last.hole * d >= diag).toBe(true)
					-- 広がり続け、縮まない
					local prev = -1
					for i = 0, 100 do
						local h = P.outro(P.total() * i / 100, d, diag).hole
						expect(h >= prev - 1e-9).toBe(true)
						prev = h
					end
				end
			)
			it("窓が開き始める時に合図を出し、全体は 2 秒以内に終わる", function()
				expect(P.revealAt()).toBe(P.LOCK)
				expect(P.total() <= 2).toBe(true)
				expect(P.outro(P.revealAt() + 0.01, 400, 1500).hole > 0).toBe(true)
			end)
		end
	)

	describe(
		"D-482 写本（3D）は、読み込みが終わり、裏で描いた絵が落ち着いてから出す",
		function()
			local settle, drawn, smooth = P.WARM_SETTLE, P.WARM_DRAWN, P.WARM_SMOOTH
			it("落ち着くまでは羅針盤のまま待つ", function()
				expect(P.nextScreen(0, 10, 100, false)).toBe("wait")
				expect(P.nextScreen(settle, drawn - 0.1, smooth, false)).toBe("wait")
				expect(P.nextScreen(settle, drawn, smooth - 1, false)).toBe("wait")
				expect(P.nextScreen(settle, drawn, smooth, false)).toBe("book")
			end)
			it("落ち着かない・作れなかったときは、写本を出さずに地図へ入る", function()
				expect(P.nextScreen(P.WARM_GIVE_UP, 0, 0, false)).toBe("map")
				expect(P.nextScreen(P.WARM_GIVE_UP, 30, 3, false)).toBe("map")
				expect(P.nextScreen(0, 30, 100, true)).toBe("map")
				expect(P.WARM_GIVE_UP > P.WARM_SETTLE + P.WARM_DRAWN).toBe(true)
			end)
		end
	)
end
