--!strict
-- 自動装備（D-120・D-231 ⑨・D-235 ③、06章 §24）
local AutoEquip = require("../src/core/AutoEquip")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local function ctx()
		return { now = T0, master = master, online = true }
	end
	local function memberOf(s: any, jobId: string): any
		for _, uid in s.parties[1].slots do
			local a = s.adventurers[uid]
			if a and a.jobId == jobId then
				return a
			end
		end
		error("いない: " .. jobId)
	end
	local function add(s: any, baseId: string, rarity: number, grade: number?): string
		return Inventory.newEquipment(s, { baseId = baseId, rarity = rarity, grade = grade or 0, itemLevel = 1 }).uid
	end

	describe("D-231 ⑨ 重み（AutoEquip.weights）", function()
		it("一度も出ていなければ物理と魔法を半々", function()
			local p, m = AutoEquip.weights(nil, master)
			expect(p).toBe(0.5)
			expect(m).toBe(0.5)
		end)
		it(
			"最後の行き先のモンスターの出現の重みで分ける（呪われた修道院は物理6：魔法4）",
			function()
				local p, m = AutoEquip.weights("dng_abbey", master)
				expect(math.abs(p - 0.6) < 1e-9).toBe(true)
				expect(math.abs(m - 0.4) < 1e-9).toBe(true)
			end
		)
	end)

	describe("D-120 提案と適用（AutoEquip.plan・AutoEquip 命令）", function()
		it(
			"D-120 倉庫に強い武器があれば提案し、命令で付け替える（前の装備は倉庫へ）",
			function()
				local s = Game.newState(master, 1, T0)
				local w = memberOf(s, "job_warrior")
				local old = w.equipment.weapon
				local strong = add(s, "eq_wpn_sword", 6, 3)
				local plan = Game.query.autoEquipPlan(s, 1, master)
				local found = false
				for _, c in plan do
					if c.advUid == w.uid and c.slot == "weapon" then
						expect(c.to).toBe(strong)
						expect(c.from).toBe(old)
						found = true
					end
				end
				expect(found).toBe(true)
				local r = Game.execute(s, { type = "AutoEquip", partyIndex = 1 }, ctx())
				expect(r.ok).toBe(true)
				expect(s.adventurers[w.uid].equipment.weapon).toBe(strong)
				expect(s.equipment[old].equippedBy).toBe(nil)
			end
		)
		it(
			"D-501 防具は戦力（物理防御＋魔法防御）で比べる。最後の行き先には左右されない",
			function()
				local s = Game.newState(master, 1, T0)
				local w = memberOf(s, "job_warrior")
				local cur = s.equipment[w.equipment.armor]
				local better = add(s, cur.baseId, 6, 3)
				s.parties[1].lastDungeonId = "dng_tower"
				local plan = AutoEquip.plan(s, 1, master)
				local armorChange = nil
				for _, c in plan do
					if c.advUid == w.uid and c.slot == "armor" then
						armorChange = c
					end
				end
				expect(armorChange ~= nil and armorChange.to == better).toBe(true)
			end
		)
		it(
			"D-501 主な効果が職業に合わない指輪は、戦力が上がっても選ばない（魔法使いの力の指輪など）",
			function()
				local s = Game.newState(master, 1, T0)
				local mage, warrior = memberOf(s, "job_mage"), memberOf(s, "job_warrior")
				-- 吸収つきの力の指輪：魔法使いが付けても戦力は上がるが、主な効果の腕力は役に立たない
				local str = add(s, "eq_sub_ring_power", 6, 3)
				local amulet = add(s, "eq_sub_amulet_learning", 6, 3)
				for _, m in master.raw.Modifiers do
					if m.effect.kind == "lifesteal" and m.tier == 3 then
						s.equipment[str].modifierIds = { m.id }
						s.equipment[amulet].modifierIds = { m.id }
					end
				end
				expect(#s.equipment[str].modifierIds).toBe(1)
				local stock = AutoEquip.stock(s, master)
				expect((AutoEquip.choose(s, mage, stock, {}, master)).sub).toBe(nil)
				expect((AutoEquip.choose(s, warrior, stock, {}, master)).sub).toBe(str)
			end
		)
		it(
			"D-501 職業に合わない指輪を付けていたら、合う品に替える。合う品がなければそのまま",
			function()
				local s = Game.newState(master, 1, T0)
				local mage = memberOf(s, "job_mage")
				local str = add(s, "eq_sub_ring_power", 6, 3)
				for _, m in master.raw.Modifiers do
					if m.effect.kind == "lifesteal" and m.tier == 3 then
						s.equipment[str].modifierIds = { m.id }
					end
				end
				local old = mage.equipment.sub
				if old then
					s.equipment[old] = nil
					mage.equipment.sub = nil
				end
				expect(Inventory.equip(s, mage, s.equipment[str], master)).toBe(nil)
				expect((AutoEquip.choose(s, mage, AutoEquip.stock(s, master), {}, master)).sub).toBe(nil)
				local wis = add(s, "eq_sub_ring_wisdom", 1)
				expect((AutoEquip.choose(s, mage, AutoEquip.stock(s, master), {}, master)).sub).toBe(wis)
			end
		)
		it("D-120 1つの品を2人に配らない。他の人が付けている品は使わない", function()
			local s = Game.newState(master, 1, T0)
			add(s, "eq_wpn_staff", 6, 3)
			local plan = AutoEquip.plan(s, 1, master)
			local used = {}
			for _, c in plan do
				expect(used[c.to]).toBe(nil)
				used[c.to] = true
				expect(s.equipment[c.to].equippedBy).toBe(nil)
			end
		end)
		it("付け替えるものがなければ断る。探索中のパーティは断る", function()
			local s = Game.newState(master, 1, T0)
			expect(Game.execute(s, { type = "AutoEquip", partyIndex = 1 }, ctx()).error).toBe("NOTHING_TO_CHANGE")
			add(s, "eq_wpn_sword", 6, 3)
			local d = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx())
			expect(d.ok).toBe(true)
			expect(Game.execute(s, { type = "AutoEquip", partyIndex = 1 }, ctx()).error).toBe("PARTY_BUSY")
		end)
		it("D-266 adventurerUid を渡すと、その人の分だけ付け替える", function()
			local s = Game.newState(master, 1, T0)
			local w = memberOf(s, "job_warrior")
			local mage = memberOf(s, "job_mage")
			local strongSword = add(s, "eq_wpn_sword", 6, 3)
			local strongStaff = add(s, "eq_wpn_staff", 6, 3)
			local r = Game.execute(s, { type = "AutoEquip", partyIndex = 1, adventurerUid = mage.uid }, ctx())
			expect(r.ok).toBe(true)
			expect(s.adventurers[mage.uid].equipment.weapon).toBe(strongStaff)
			expect(s.adventurers[w.uid].equipment.weapon ~= strongSword).toBe(true)
			expect(s.equipment[strongSword].equippedBy).toBe(nil)
		end)
		it("D-266 パーティにいない人を指すと断る", function()
			local s = Game.newState(master, 1, T0)
			add(s, "eq_wpn_sword", 6, 3)
			local r = Game.execute(s, { type = "AutoEquip", partyIndex = 1, adventurerUid = "adv_999" }, ctx())
			expect(r.error).toBe("ADVENTURER_NOT_IN_PARTY")
		end)
	end)
end
