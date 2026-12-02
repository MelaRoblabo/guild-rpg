--!strict
-- プレイ時間の画面とホームの札の計算（D-154・D-356）
local PlaytimeFlow = require("../src/client/hub/PlaytimeFlow")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local steps = master.playtimeRewards
	local n = #steps

	describe("PlaytimeFlow", function()
		it("D-356 道の塗りは前後の段の間のどこまで来たかで決める", function()
			expect(PlaytimeFlow.fill(0, steps)).toBe(0)
			expect(PlaytimeFlow.fill(steps[1].minutes * 60, steps)).toBe(1 / n)
			local mid = (steps[2].minutes + steps[3].minutes) / 2 * 60
			expect(math.abs(PlaytimeFlow.fill(mid, steps) - 2.5 / n) < 1e-9).toBe(true)
			expect(PlaytimeFlow.fill(steps[n].minutes * 60, steps)).toBe(1)
			expect(PlaytimeFlow.fill(99999, steps)).toBe(1)
		end)
		it("D-356 今の時間は秒まで出す。札の残りは分（1分未満は秒）", function()
			expect(PlaytimeFlow.clock(34 * 60 + 12)).toBe("34:12")
			expect(PlaytimeFlow.clock(3600 + 4 * 60 + 5)).toBe("1:04:05")
			expect(PlaytimeFlow.short(10 * 60 + 1)).toBe("11m")
			expect(PlaytimeFlow.short(45)).toBe("45s")
		end)
		it(
			"D-356 宝箱の絵は段で一番出やすいレアリティ。合わせた段では一番レアな段",
			function()
				local fake = {
					{ minutes = 5, rewards = { goldMult = 1 } },
					{
						minutes = 10,
						rewards = { chests = { { pileKey = "p", count = 1, rarityWeights = { 70, 20 } } } },
					},
					{
						minutes = 20,
						rewards = { chests = { { pileKey = "p", count = 1, rarityWeights = { 10, 30, 60 } } } },
					},
				}
				expect(PlaytimeFlow.chestRank(fake, 1, 1)).toBe(1)
				expect(PlaytimeFlow.chestRank(fake, 2, 2)).toBe(1)
				expect(PlaytimeFlow.chestRank(fake, 3, 3)).toBe(3)
				expect(PlaytimeFlow.chestRank(fake, 1, 3)).toBe(3)
			end
		)
		it("D-154 段の語", function()
			expect(PlaytimeFlow.stepLabel(5)).toBe("5m")
			expect(PlaytimeFlow.stepLabel(60)).toBe("1h")
			expect(PlaytimeFlow.stepLabel(90)).toBe("1h 30m")
		end)
		it(
			"D-356 主な絵は宝箱 → アイテム → ゴールド。受け取れる中身は段を合わせる",
			function()
				expect(PlaytimeFlow.pictureKey({ goldMult = 10 })).toBe("gold")
				expect(PlaytimeFlow.pictureKey({ goldMult = 10, items = { itm_slot_ticket = 1 } })).toBe(
					"itm_slot_ticket"
				)
				expect(PlaytimeFlow.pictureKey({ chests = { { pileKey = "special:playtime", count = 1 } } })).toBe(
					"chest"
				)
				local function goldOf(m: number): number
					return m * 100
				end
				local lines = PlaytimeFlow.sum(steps, 1, n, goldOf)
				local gold, chests = 0, 0
				for i = 1, n do
					local r = steps[i].rewards
					gold += goldOf(r.goldMult or 0)
					for _, c in r.chests or {} do
						chests += c.count
					end
				end
				expect(lines[1].kind).toBe("gold")
				expect(lines[1].n).toBe(gold)
				expect(lines[2].kind).toBe("chest")
				expect(lines[2].n).toBe(chests)
				expect(lines[3].id).toBe("itm_slot_ticket")
			end
		)
	end)
end
