--!strict
-- 伝説の鍛冶屋の画面の中身（D-484・D-485。src/client/event/SmithView）
local Formulas = require("../src/core/Formulas")
local Smith = require("../src/core/Smith")
local PartyStatus = require("../src/client/hub/PartyStatus")
local SmithView = require("../src/client/event/SmithView")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local deps = {
		equipMult = Formulas.equipMult,
		relicAtkMult = Formulas.relicAtkMult,
		statPct = Formulas.equipStatPct,
		expPct = Formulas.equipExpPct,
	}
	local function sword(uid: string, rarity: number, grade: number, by: string?): any
		return { uid = uid, baseId = "eq_wpn_sword", rarity = rarity, grade = grade, itemLevel = 1, equippedBy = by }
	end

	describe("D-484 鍛冶屋の画面の一覧（SmithView.rows）", function()
		local view = {
			parties = { { index = 1, slots = { "a2", "", "a1" } } },
			adventurers = {
				a1 = { uid = "a1", equipment = { weapon = "e1" } },
				a2 = { uid = "a2", equipment = { sub = "e3", weapon = "e2" } },
				a0 = { uid = "a0", equipment = { weapon = "e4" } },
			},
			equipment = {
				e1 = sword("e1", 1, 0, "a1"),
				e2 = sword("e2", 1, 0, "a2"),
				e3 = sword("e3", 1, 0, "a2"),
				e4 = sword("e4", 6, 0, "a0"),
				w1 = sword("w1", 2, 3),
				w2 = sword("w2", 4, 0),
				w3 = sword("w3", 2, 5),
			},
		}
		local function uids(tab: string): string
			local out = {}
			for _, r in SmithView.rows(view, tab) do
				table.insert(out, r.uid)
			end
			return table.concat(out, ",")
		end
		it(
			"D-484 身につけている装備はパーティの隊列順、パーティにいない人は最後",
			function()
				expect(uids("equipped")).toBe("e2,e3,e1,e4")
			end
		)
		it("D-484 倉庫の装備はレアリティ・グレードの高い順", function()
			expect(uids("inventory")).toBe("w2,w3,w1")
		end)
	end)

	describe("D-484 鍛冶屋へ向かったパーティの状態（PartyStatus）", function()
		it("D-484 向かっている間は着くまでの残り、とどまっている間は残りなし", function()
			local e = {
				smith = true,
				arriveAt = 160,
				returnAt = 2000,
				dungeonId = "dng_ruins",
				log = { departAt = 100, travelSeconds = 60, replaySeconds = 0, totalSeconds = 1900, floors = {} },
			}
			local function at(phase: string, now: number): any
				return PartyStatus.compute(e, now, function()
					return { phase = phase, ratio = 0.5 } :: any
				end, {})
			end
			local coming = at("outbound", 130)
			expect(coming.smith).toBe(true)
			expect(coming.merchant).toBe(false)
			expect(coming.state).toBe("moving")
			expect(coming.remaining).toBe(30)
			local here = at("floor", 200)
			expect(here.state).toBe("exploring")
			expect(here.remaining).toBe(nil)
		end)
	end)

	describe("D-485 鍛冶の見込みの表示", function()
		it("D-485 今の値と1つ上の値は装備の計算式と同じ", function()
			local item = sword("x", 5, 2)
			local v: any = SmithView.value(item, master, deps)
			local up = table.clone(item)
			up.grade = 3
			expect(v.key).toBe("ATK")
			expect(v.now).toBe(Formulas.bulkSellValue(item, master))
			expect(v.next).toBe(Formulas.bulkSellValue(up, master))
		end)
		it(
			"D-485 すべての基本アイテムで値が出て、上限のグレードでは次の値がない",
			function()
				for id in master.equipmentBases do
					local v: any = SmithView.value({ baseId = id, rarity = 5, grade = 2, itemLevel = 5 }, master, deps)
					expect(v ~= nil and v.next >= v.now and v.now > 0).toBe(true)
				end
				local v: any = SmithView.value(sword("x", 5, master.K.smith.maxGrade), master, deps)
				expect(v.next).toBe(nil)
			end
		)
		it("D-485 割合はどのグレードでも合計 100% で、見積もりと同じ", function()
			for g = 0, master.K.smith.maxGrade - 1 do
				local q = Smith.quote(sword("x", 3, g), master)
				local p = SmithView.percents(q)
				expect(p.great + p.success + p.fail + p.down).toBe(100)
				expect(math.abs(p.fail / 100 - q.fail) < 0.006).toBe(true)
			end
		end)
		it(
			"D-484 打てない理由は、移動中 → 回数切れ → 上限 → 強化石 → ゴールドの順に1つ",
			function()
				local item = sword("x", 1, 0)
				local q = Smith.quote(item, master)
				local here = { phase = "here", left = 5 }
				expect(SmithView.blocked({ phase = "coming", left = 5 }, item, q, 0, 0)).toBe("onTheWay")
				expect(SmithView.blocked({ phase = "here", left = 0 }, item, q, 0, 0)).toBe("leaving")
				expect(SmithView.blocked(here, nil, nil, 0, 0)).toBe("noItem")
				expect(SmithView.blocked(here, item, nil, 0, 0)).toBe("gradeMax")
				expect(SmithView.blocked(here, item, q, 0, 0)).toBe("stones")
				expect(SmithView.blocked(here, item, q, q.gold - 1, 1)).toBe("gold")
				expect(SmithView.blocked(here, item, q, q.gold, 1)).toBe(nil)
			end
		)
	end)
end
