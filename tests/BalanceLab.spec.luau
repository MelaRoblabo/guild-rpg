--!strict
-- バランスの実験室（tools/balance/lab.py が使う記録）：供給と消費（Flow）・節目と日ごとの記録（Record）
local Data = require("../src/data")
local MasterData = require("../src/core/MasterData")
local Days = require("../tools/autoplay/Days")
local Flow = require("../tools/autoplay/Flow")
local Policy = require("../tools/autoplay/Policy")
local Record = require("../tools/balance/Record")
local Schedule = require("../tools/autoplay/Schedule")

return function(suite)
	local describe, it, expect = suite.describe, suite.it, suite.expect
	local master = MasterData.load(Data)

	describe("供給と消費の記録（Flow）", function()
		it(
			"増えた分を入り、減った分を出として理由ごとに数え、売るだけの素材は数えない",
			function()
				local f = Flow.new(master)
				local state = { gold = 100, items = { itm_slot_ticket = 3, itm_bone_fragment = 5 } }
				local before = Flow.snapshot(f, state)
				expect(before.ticket).toBe(3)
				expect(before.sellable).toBe(nil)
				state.gold = 40
				state.items.itm_slot_ticket = 5
				Flow.record(f, before, state, "HireStart")
				Flow.failed(f, "Train", "NOT_ENOUGH_GOLD")
				Flow.failed(f, "Train", "NO_SESSION")
				local d = Flow.takeDay(f)
				expect(d.out.gold.HireStart).toBe(60)
				expect(d["in"].ticket.HireStart).toBe(2)
				expect(d.short.Train).toBe(1)
				expect(Flow.takeDay(f).out.gold).toBe(nil)
			end
		)

		it("D-451 自動プレイの出入りの合計が、持ち高の増減と合う", function()
			Policy.use("greedy")
			Policy.configure(Schedule.behavior)
			Policy.configure({ great = false })
			local f = Flow.new(master)
			local rec = Record.new(master)
			local days = 2
			Days.run({
				profile = "light",
				days = days,
				seed = 1,
				quiet = true,
				flow = f,
				trace = Record.trace(rec),
				onDayEnd = function(state: any, day: number)
					Record.day(rec, state, day, Flow.takeDay(f), Flow.snapshot(f, state))
				end,
			}, master)
			Policy.setFlow(nil)
			local out = Record.finish(rec)
			expect(#out.days).toBe(days)
			local function net(d: any): number
				local n = 0
				for _, v in d.flow["in"].gold or {} do
					n += v
				end
				for _, v in d.flow.out.gold or {} do
					n -= v
				end
				return n
			end
			expect(out.days[2].stock.gold - out.days[1].stock.gold).toBe(net(out.days[2]))
			expect(#out.marks > 0).toBe(true)
			expect(out.days[2].onl).toBe(2 * 15 * 60)
		end)
	end)

	describe("節目の記録（Record）", function()
		it("遊んだ時間の累計は留守の間は進まず、同じ節目は最初の1回だけ残す", function()
			local rec = Record.new(master)
			local feed = Record.trace(rec)
			local id = master.dungeonList[1].id
			feed({ type = "Login", at = 1000 }, true)
			feed({ type = "Logout", at = 1600 }, true)
			feed({ type = "Login", at = 90000 }, true)
			feed({ type = "FirstClear", at = 90060, dungeonId = id }, true)
			feed({ type = "FirstClear", at = 90090, dungeonId = id }, true)
			feed({ type = "LevelUp", at = 90100, level = 23 }, true)
			local marks = Record.finish(rec).marks
			expect(#marks).toBe(3)
			expect(marks[1].key).toBe("clear:" .. id)
			expect(marks[1].onl).toBe(660)
			expect(marks[2].key).toBe("level:10")
			expect(marks[3].key).toBe("level:20")
		end)
	end)
end
