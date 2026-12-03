--!strict
-- レイドの終わりの判定（D-356）
local RaidFlow = require("../src/client/hub/RaidFlow")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	describe("RaidFlow", function()
		it("D-356 参加していないレイドは何も出さない", function()
			expect(RaidFlow.outcome(nil, {})).toBe(nil)
			expect(RaidFlow.outcome({ eventSlot = 3, parties = {}, arrived = 0, defeated = false }, {})).toBe(nil)
		end)
		it("D-356 討伐したら defeated", function()
			expect(RaidFlow.outcome({ eventSlot = 3, parties = { 1 }, arrived = 1, defeated = true }, { [3] = true })).toBe(
				"defeated"
			)
		end)
		it(
			"D-356 マップに出ている間・サーバーが到着を入れる前はまだ続いている",
			function()
				local r = { eventSlot = 3, parties = { 1, 2 }, arrived = 1, defeated = false }
				expect(RaidFlow.outcome(r, { [3] = true })).toBe("ongoing")
				expect(RaidFlow.outcome(r, {})).toBe("ongoing")
			end
		)
		it("D-356 3分間が過ぎ、全パーティが着いて倒せなければ failed", function()
			local r = { eventSlot = 3, parties = { 1, 2 }, arrived = 2, defeated = false }
			expect(RaidFlow.outcome(r, {})).toBe("failed")
			expect(RaidFlow.outcome(r, { [4] = true })).toBe("failed")
		end)
	end)
end
