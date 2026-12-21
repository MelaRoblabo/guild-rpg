--!strict
-- 凄さの数字「1/N」（D-400・06章 §25c）
local ChestFx = require("../src/core/ChestFx")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local O = master.K.chestOdds
	local bases = master.raw.EquipmentBases

	local function item(fields: any): any
		local e = { baseId = bases[1].id, rarity = 1, grade = 0, itemLevel = 1 }
		for k, v in fields do
			e[k] = v
		end
		return e
	end
	-- エンチャントのうち、点が一番高いもの・低いもの
	local function modByScore(highest: boolean): string
		local best, bestScore = nil, nil
		for id in master.modifiers do
			local sc = ChestFx.enchantScore(id, master)
			if bestScore == nil or (highest and sc > bestScore) or (not highest and sc < bestScore) then
				best, bestScore = id, sc
			end
		end
		return best :: string
	end

	describe("D-400 凄さの数字", function()
		it("D-400 一番下の品（アイテムレベル1・コモン・+0・なし）は 10^baseDigits", function()
			expect(ChestFx.odds(item({}), master)).toBe(math.floor(10 ^ O.baseDigits + 0.5))
		end)

		it("D-400 式どおりに桁の点を足す", function()
			local mod = modByScore(true)
			local e = item({ itemLevel = 6, rarity = 4, grade = 2, modifierIds = { mod } })
			local digits = O.baseDigits
				+ O.perItemLevel * 5
				+ O.perRarity * 3
				+ O.perGrade * 2
				+ O.perEnchantPoint * ChestFx.enchantScore(mod, master)
			expect(ChestFx.odds(e, master)).toBe(math.floor(10 ^ digits + 0.5))
		end)

		it("D-400 後のダンジョンほど数字が大きい", function()
			local prev = 0
			for lv = 1, #master.dungeonList do
				local n = ChestFx.odds(item({ itemLevel = lv }), master)
				expect(n > prev).toBe(true)
				prev = n
			end
		end)

		it(
			"D-400 効く順：ダンジョン全体 > レアリティ全体 > グレード全体 > エンチャント全体",
			function()
				local function span(a: any, b: any): number
					return ChestFx.odds(item(b), master) / ChestFx.odds(item(a), master)
				end
				local dungeon = span({ itemLevel = 1 }, { itemLevel = #master.dungeonList })
				local rarity = span({ rarity = 1 }, { rarity = master.rarityCount })
				local grade = span({ grade = 0 }, { grade = 3 })
				local enchant = span({ modifierIds = { modByScore(false) } }, { modifierIds = { modByScore(true) } })
				expect(dungeon > rarity).toBe(true)
				expect(rarity > grade).toBe(true)
				expect(grade > enchant).toBe(true)
			end
		)

		it("D-400 装備の種類では変わらない（scoreDigits のない種類どうし）", function()
			local plain = {}
			for _, b in bases do
				if b.scoreDigits == nil then
					table.insert(plain, b)
				end
			end
			expect(#plain >= 2).toBe(true)
			local a = ChestFx.odds(item({ baseId = plain[1].id, rarity = 3, grade = 1 }), master)
			local b = ChestFx.odds(item({ baseId = plain[#plain].id, rarity = 3, grade = 1 }), master)
			expect(a).toBe(b)
		end)

		it(
			"D-475 指輪・護符は戦闘への貢献に合わせて桁を下げる（scoreDigits。装備スコアと演出の段の両方）",
			function()
				local ref = item({ rarity = 3, grade = 0, itemLevel = 5 })
				local refDigits = ChestFx.oddsDigits(ref, master)
				local n = 0
				for _, b in bases do
					if b.scoreDigits then
						n += 1
						expect(b.scoreDigits <= 0).toBe(true)
						local e = item({ baseId = b.id, rarity = 3, grade = 0, itemLevel = 5 })
						local want = O.baseDigits + O.perItemLevel * 4 + O.perRarity * 2 + b.scoreDigits
						expect(ChestFx.odds(e, master)).toBe(math.floor(10 ^ want + 0.5))
						expect(math.abs(ChestFx.oddsDigits(e, master) - (refDigits + b.scoreDigits)) < 1e-9).toBe(true)
					end
				end
				expect(n).toBe(4) -- 力・知恵・風の指輪と修練の護符
				-- 力の指輪は1段下のレアリティの武器と同じ数字。風の指輪・修練の護符は2段下
				local power = master.equipmentBases.eq_sub_ring_power
				expect(power.scoreDigits).toBe(-O.perRarity)
				expect(master.equipmentBases.eq_sub_ring_wind.scoreDigits).toBe(-2 * O.perRarity)
				expect(master.equipmentBases.eq_sub_amulet_learning.scoreDigits).toBe(-2 * O.perRarity)
				expect(master.equipmentBases.eq_sub_buckler.scoreDigits).toBe(nil) -- バックラーは防具並みなので下げない
			end
		)

		it("D-400 効果の大きいエンチャントほど数字が大きい", function()
			local low = ChestFx.odds(item({ modifierIds = { modByScore(false) } }), master)
			local high = ChestFx.odds(item({ modifierIds = { modByScore(true) } }), master)
			local none = ChestFx.odds(item({}), master)
			expect(high > low).toBe(true)
			expect(low >= none).toBe(true)
		end)
	end)
end
