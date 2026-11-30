--!strict
-- 宝箱の開封の結果の内訳と、自動で閉じる条件（D-339）
local ResultSummary = require("../src/client/chest/ResultSummary")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	describe("D-339 開封の結果の内訳（ResultSummary）", function()
		it(
			"D-339 開けた数・レアリティごとの数・ゴールドの内訳・売った品・残した道具を足し込む",
			function()
				local s = ResultSummary.new()
				ResultSummary.add(s, {
					rank = 1,
					gold = 100,
					soldItemsGold = 20,
					autoSoldGold = 30,
					autoSold = { { baseId = "eq_wpn_sword", rarity = 1, grade = 1 } },
					items = {},
				})
				ResultSummary.add(s, { rank = 3, gold = 50, items = { itm_manual_mage = 1 } })
				ResultSummary.add(s, { rank = 1, gold = 5, items = { itm_manual_mage = 2 } })
				expect(s.opened).toBe(3)
				expect(ResultSummary.rankList(s)).toEqual({ { rank = 1, n = 2 }, { rank = 3, n = 1 } })
				expect(ResultSummary.topRank(s)).toBe(3)
				expect(s.goldFound).toBe(155)
				expect(s.goldMaterials).toBe(20)
				expect(s.goldAuto).toBe(30)
				expect(ResultSummary.gold(s)).toBe(205)
				expect(#s.sold).toBe(1)
				expect(s.kept.itm_manual_mage).toBe(3)
				-- 画面の Sell で入ったゴールドも合計に入る
				s.goldSell = 65
				expect(ResultSummary.gold(s)).toBe(270)
			end
		)
		it(
			"D-339 Equip できる品・Sell できる品・続けて開けられる宝箱のどれもなければ自動で閉じる。Sell が残れば閉じない",
			function()
				expect(ResultSummary.autoClose({ equipable = 0, sellable = 0, canOpen = false })).toBe(true)
				expect(ResultSummary.autoClose({ equipable = 1, sellable = 0, canOpen = false })).toBe(false)
				expect(ResultSummary.autoClose({ equipable = 0, sellable = 2, canOpen = false })).toBe(false)
				expect(ResultSummary.autoClose({ equipable = 0, sellable = 0, canOpen = true })).toBe(false)
			end
		)
	end)
end
