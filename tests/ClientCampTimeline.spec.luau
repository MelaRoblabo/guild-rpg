--!strict
-- 道の途中のキャンプの段取り（D-362）
local CampTimeline = require("../src/client/world/CampTimeline")
local Expedition = require("../src/core/Expedition")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function near(a: number, b: number): boolean
		return math.abs(a - b) <= 1e-6
	end

	describe("CampTimeline", function()
		it(
			"D-362 組み立てと片付けの長さは決まっていて、長いキャンプは料理だけが伸びる",
			function()
				local a = CampTimeline.windows(30)
				local b = CampTimeline.windows(45)
				for _, name in { "stop", "poles", "canvas", "logs", "stones", "ignite" } do
					expect(near(a[name].from, b[name].from)).toBe(true)
					expect(near(a[name].to, b[name].to)).toBe(true)
				end
				expect(near(a.ignite.to, 10)).toBe(true)
				expect(near(a.cook.to, 24)).toBe(true)
				expect(near(b.cook.to, 39)).toBe(true)
				expect(near(a.go.to, 30)).toBe(true)
				expect(near(b.go.to, 45)).toBe(true)
				expect(near(b.cook.to - b.cook.from, (a.cook.to - a.cook.from) + 15)).toBe(true)
			end
		)

		it("D-362 場面は切れ目なく順に並び、完成は料理の最後", function()
			local w = CampTimeline.windows(30)
			local order =
				{ "stop", "poles", "canvas", "logs", "stones", "ignite", "cook", "out", "clean", "strike", "go" }
			for i = 2, #order do
				expect(near(w[order[i - 1]].to, w[order[i]].from)).toBe(true)
			end
			expect(near(w.done.to, w.cook.to)).toBe(true)
			expect(w.done.from > w.cook.from).toBe(true)
		end)

		it("D-362 組み立てと片付けより短いキャンプは全体を同じ割合で縮める", function()
			local w = CampTimeline.windows(8)
			expect(near(w.go.to, 8)).toBe(true)
			expect(near(w.cook.to - w.cook.from, 0)).toBe(true)
			expect(near(w.poles.to - w.poles.from, 2.5 * 8 / 16)).toBe(true)
		end)

		it("D-362 進みは場面の前は 0、後は 1、途中は割合", function()
			local p = CampTimeline.at(1.75, 30) -- 骨組み（0.5〜3）の半分
			expect(p.stop).toBe(1)
			expect(near(p.poles, 0.5)).toBe(true)
			expect(p.canvas).toBe(0)
			local q = CampTimeline.at(30, 30)
			expect(q.strike).toBe(1)
			expect(q.go).toBe(1)
		end)

		it(
			"D-362 キャンプの経過秒は Expedition.legAlong のキャンプ中と一致する（行きも帰りも）",
			function()
				local log = {
					departAt = 1000,
					travelSeconds = 90,
					replaySeconds = 40,
					totalSeconds = 220,
					campSeconds = 30,
					floors = {},
				}
				for _, now in { 1000, 1029, 1030, 1045, 1059.9, 1060, 1100, 1160, 1161, 1189, 1190, 1220 } do
					local e, c = CampTimeline.elapsed(log, now)
					local pr = Expedition.progressAt(log :: any, now)
					expect(c).toBe(30)
					expect(e ~= nil).toBe(pr.camping == true)
					if e then
						expect(e >= 0 and e < 30).toBe(true)
					end
				end
				expect(near((CampTimeline.elapsed(log, 1045)) :: number, 15)).toBe(true)
				expect(near((CampTimeline.elapsed(log, 1175)) :: number, 15)).toBe(true) -- 帰り：1130 から 30 秒走って止まる
			end
		)

		it("D-362 キャンプのない遠征は nil", function()
			local e =
				CampTimeline.elapsed({ departAt = 0, travelSeconds = 60, replaySeconds = 10, totalSeconds = 130 }, 30)
			expect(e).toBe(nil)
		end)
	end)
end
