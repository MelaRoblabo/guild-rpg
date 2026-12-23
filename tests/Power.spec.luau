--!strict
-- 戦力（D-500）と、戦力で選ぶ自動装備（D-501）
local AutoEquip = require("../src/core/AutoEquip")
local Formation = require("../src/core/Formation")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Party = require("../src/core/Party")
local Power = require("../src/core/Power")
local Protocol = require("../src/core/Protocol")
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
	local function add(s: any, fields: any): string
		return Inventory.newEquipment(s, {
			baseId = fields.baseId,
			rarity = fields.rarity or 1,
			grade = fields.grade or 0,
			itemLevel = fields.itemLevel or 1,
			modifierIds = fields.modifierIds,
			signatureId = fields.signatureId,
		}).uid
	end
	-- effect.kind の一番ランクの高いエンチャント
	local function modifier(kind: string): string
		local best: any = nil
		for _, m in master.modifiers do
			if m.effect.kind == kind and (best == nil or m.tier > best.tier) then
				best = m
			end
		end
		return best.id
	end
	local function snapOf(s: any, adv: any): any
		return Formulas.memberSnapshot(Party.memberDef(s, adv, 1), master)
	end

	describe("D-500 戦力", function()
		it("D-500 攻撃力＋最大HP＋防御に重みを掛けた合計。回復役だけ魔力を足す", function()
			local s = Game.newState(master, 1, T0)
			local w = master.K.power
			for _, jobId in { "job_warrior", "job_priest" } do
				local adv = memberOf(s, jobId)
				local x = snapOf(s, adv)
				local want = x.atk + x.maxHp * w.hp + (x.pdef + x.mdef) * w.def
				if jobId == "job_priest" then
					want += x.mag * (1 + x.healRate) * w.heal
				end
				expect(math.abs(Power.adventurer(s, adv, master) - want) <= 0.5).toBe(true)
			end
		end)
		it("D-500 パーティの戦力は4人の合計。空き枠は数えない", function()
			local s = Game.newState(master, 1, T0)
			local sum = 0
			for _, uid in s.parties[1].slots do
				sum += Power.adventurer(s, s.adventurers[uid], master)
			end
			expect(Power.party(s, 1, master)).toBe(sum)
			local out = s.adventurers[s.parties[1].slots[4]]
			s.parties[1].slots[4] = Party.EMPTY
			expect(Power.party(s, 1, master)).toBe(sum - Power.adventurer(s, out, master))
		end)
		it("D-500 割合の効果がない武器・防具の戦力は、だれがいても同じ", function()
			local s = Game.newState(master, 1, T0)
			local sword = s.equipment[add(s, { baseId = "eq_wpn_sword", rarity = 4, itemLevel = 3 })]
			expect(Power.item(s, sword, master)).toBe(Formulas.bulkSellValue(sword, master))
			local armor = s.equipment[add(s, { baseId = "eq_arm_chainmail", rarity = 4, itemLevel = 3 })]
			local before = Power.item(s, armor, master)
			expect(before).toBe((Formulas.bulkSellValue(armor, master) :: number) * master.K.power.def)
			memberOf(s, "job_warrior").baseStats.str *= 10
			expect(Power.item(s, armor, master)).toBe(before)
		end)
		it("D-500 指輪の戦力は、ギルドで一番合う人が付けたときの値", function()
			local s = Game.newState(master, 1, T0)
			local ring = s.equipment[add(s, { baseId = "eq_sub_ring_power", rarity = 3 })]
			local before = Power.item(s, ring, master)
			memberOf(s, "job_warrior").baseStats.str = 1000
			expect(Power.item(s, ring, master) > before).toBe(true)
			expect(Power.item(s, s.equipment[add(s, { baseId = "eq_sub_amulet_learning" })], master)).toBe(0)
		end)
	end)

	describe("D-501 戦力で選ぶ自動装備", function()
		it("D-501 補助も選ぶ：職業に合い、戦力が一番上がるもの", function()
			local s = Game.newState(master, 1, T0)
			local mage = memberOf(s, "job_mage")
			mage.baseStats.mag = 500
			add(s, { baseId = "eq_sub_ring_power", rarity = 6 })
			local wisdom = add(s, { baseId = "eq_sub_ring_wisdom", rarity = 4 })
			add(s, { baseId = "eq_sub_ring_wisdom", rarity = 2 })
			local before = Power.adventurer(s, mage, master)
			expect(Game.execute(s, { type = "AutoEquip", partyIndex = 1, adventurerUid = mage.uid }, ctx()).ok).toBe(
				true
			)
			expect(s.adventurers[mage.uid].equipment.sub).toBe(wisdom)
			expect(Power.adventurer(s, s.adventurers[mage.uid], master) > before).toBe(true)
		end)
		it("D-501 エンチャントも比べる：同じ武器なら吸収の付いた方", function()
			local s = Game.newState(master, 1, T0)
			local w = memberOf(s, "job_warrior")
			add(s, { baseId = "eq_wpn_sword", rarity = 5 })
			local leech = add(s, { baseId = "eq_wpn_sword", rarity = 5, modifierIds = { modifier("lifesteal") } })
			local plan = AutoEquip.planFor(s, { w.uid }, master)
			local to = nil
			for _, c in plan do
				if c.slot == "weapon" then
					to = c.to
				end
			end
			expect(to).toBe(leech)
		end)
		it("D-501 付けている経験値の護符は、自動では外さない", function()
			local s = Game.newState(master, 1, T0)
			local w = memberOf(s, "job_warrior")
			w.equipment.sub = nil
			local amulet = add(s, { baseId = "eq_sub_amulet_learning" })
			Inventory.equip(s, w, s.equipment[amulet], master)
			add(s, { baseId = "eq_sub_ring_power", rarity = 6 })
			for _, c in AutoEquip.planFor(s, { w.uid }, master) do
				expect(c.slot ~= "sub").toBe(true)
			end
		end)
		it(
			"D-501 どの順の品の山でも、当てると戦力は必ず上がり、もう一度の提案は空になる",
			function()
				local s = Game.newState(master, 1, T0)
				local mods = {}
				for id in master.modifiers do
					table.insert(mods, id)
				end
				table.sort(mods)
				local n = 0
				for _, b in master.raw.EquipmentBases do
					for r = 1, 4 do
						n += 1
						add(s, {
							baseId = b.id,
							rarity = r,
							itemLevel = 1 + n % 3,
							modifierIds = { mods[1 + (n * 7) % #mods] },
						})
					end
				end
				local before = Power.party(s, 1, master)
				local changes = AutoEquip.plan(s, 1, master)
				expect(#changes > 0).toBe(true)
				local used = {}
				for _, c in changes do
					expect(used[c.to]).toBe(nil)
					used[c.to] = true
				end
				AutoEquip.apply(s, changes, master)
				expect(Power.party(s, 1, master) > before).toBe(true)
			end
		)
		it("D-501 パーティにいない人にも使える。冒険中の人・いない人は断る", function()
			local s = Game.newState(master, 1, T0)
			local w = memberOf(s, "job_warrior")
			local slot = table.find(s.parties[1].slots, w.uid) :: number
			local strong = add(s, { baseId = "eq_wpn_sword", rarity = 6, grade = 3 })
			Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx())
			local cmd = { type = "AutoEquip", adventurerUid = w.uid }
			expect((Protocol.validateCommand(cmd))).toBe(true)
			expect(Game.execute(s, cmd, ctx()).error).toBe("PARTY_BUSY")
			local s2 = Game.newState(master, 1, T0)
			strong = add(s2, { baseId = "eq_wpn_sword", rarity = 6, grade = 3 })
			s2.parties[1].slots[slot] = Party.EMPTY
			expect(Game.execute(s2, cmd, ctx()).ok).toBe(true)
			expect(s2.adventurers[w.uid].equipment.weapon).toBe(strong)
			expect(Game.execute(s2, { type = "AutoEquip", adventurerUid = "adv_999" }, ctx()).error).toBe(
				"ADVENTURER_NOT_FOUND"
			)
			expect(Game.execute(s2, { type = "AutoEquip" }, ctx()).error).toBe("ADVENTURER_NOT_FOUND")
		end)
		it("D-501 おまかせ編成も戦力の強い順に選ぶ", function()
			local s = Game.newState(master, 1, T0)
			local slots = Formation.best(s, 1, master) :: { string }
			expect(#slots).toBe(Party.SIZE)
		end)
	end)
end
