--!strict
-- クエストの画面の見せ方（D-233）
local Calendar = require("../src/core/Calendar")
local QuestView = require("../src/client/quest/QuestView")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local deps = { nextDayStart = Calendar.nextDayStart, nextWeekStart = Calendar.nextWeekStart }

	describe("D-233 ② 区切りまでの残り時間", function()
		it("Daily は時間、Weekly は日、1時間を切ったら分", function()
			local dayStart = Calendar.dayStart(1_800_000_000)
			local now = dayStart + 10 * 3600 -- 区切りまで14時間
			expect(QuestView.left("daily", now, deps)).toBe("14h")
			expect(QuestView.left("daily", dayStart + 86400 - 600, deps)).toBe("10m")
			local w = QuestView.left("weekly", now, deps)
			expect(string.sub(w, -1) == "d" or string.sub(w, -1) == "h").toBe(true)
		end)
	end)

	describe("D-233 ④ 行の報酬の札", function()
		it("宝箱があれば宝箱の数", function()
			local r = QuestView.mainReward({ chests = { { pileKey = "special:quest", count = 5 } }, goldMult = 10 })
			expect(r ~= nil and r.kind == "chest").toBe(true)
			expect((r :: any).n).toBe(5)
		end)
		it("D-355 クエストは宝箱を出さず、行の札はゴールド（チケットより先）", function()
			local row = master.quests["qst_daily_expeditions"]
			expect(row.rewards.chests == nil or #row.rewards.chests == 0).toBe(true)
			local r = QuestView.mainReward(row.rewards)
			expect(r ~= nil and r.kind == "gold").toBe(true)
			expect((r :: any).n).toBe(row.rewards.goldMult)
		end)
		it("D-355 全部達成のボーナスも宝箱を出さない", function()
			for _, b in { master.K.questDailyBonus, master.K.questWeeklyBonus } do
				expect(b.chests == nil or #b.chests == 0).toBe(true)
				expect(b.goldMult > 0).toBe(true)
			end
		end)
	end)
	describe("D-250 ⑦ 転生のクエストの鍵の行", function()
		it("転生できる冒険者がいなく、進みもなければ鍵", function()
			expect(QuestView.locked("rebirths", { done = false, progress = 0 }, false)).toBe(true)
		end)
		it("転生できる冒険者がいれば鍵にしない", function()
			expect(QuestView.locked("rebirths", { done = false, progress = 0 }, true)).toBe(false)
		end)
		it("進みがあるか済んでいれば鍵にしない", function()
			expect(QuestView.locked("rebirths", { done = false, progress = 1 }, false)).toBe(false)
			expect(QuestView.locked("rebirths", { done = true, progress = 1 }, false)).toBe(false)
		end)
		it("転生以外の行は鍵にしない", function()
			expect(QuestView.locked("clears", { done = false, progress = 0 }, false)).toBe(false)
		end)
	end)
end
