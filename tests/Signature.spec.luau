--!strict
-- 特産品（D-411）：出方・固有の効果5種類・名前・開封演出の点・自動売却・検証
local AutoSell = require("../src/core/AutoSell")
local Chest = require("../src/core/Chest")
local ChestFx = require("../src/core/ChestFx")
local Combat = require("../src/core/Combat")
local EquipmentLook = require("../src/core/EquipmentLook")
local Events = require("../src/core/Events")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local MasterData = require("../src/core/MasterData")
local Raid = require("../src/core/Raid")
local Rng = require("../src/core/Rng")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local T0 = 1000

	local function newState()
		return Game.newState(master, 1, T0)
	end

	-- 特産品の確率だけを変えた master
	local function withChance(p: number): any
		return Fixtures.master(function(d)
			d.Constants.signatureChance = p
		end)
	end

	local function sigOf(kind: string): any
		for _, s in master.raw.Signatures do
			if s.effect.kind == kind then
				return s
			end
		end
		error("特産品がない: " .. kind)
	end

	local function snapWith(sig: any): any
		return Formulas.memberSnapshot({
			uid = "u1",
			slot = 1,
			jobId = "job_warrior",
			baseStats = { str = 20, mag = 5, agi = 15, dex = 15, hp = 60 },
			giftIds = {},
			equipment = {
				sub = { baseId = sig.baseId, rarity = 1, grade = 0, itemLevel = 1, signatureId = sig.id },
			},
		}, master)
	end

	describe("データ（D-411）", function()
		it("D-411 各ダンジョンに特産品が1〜2個、固有の効果は5種類とも使う", function()
			local per, kinds = {}, {}
			for _, s in master.raw.Signatures do
				per[s.dungeonId] = (per[s.dungeonId] or 0) + 1
				kinds[s.effect.kind] = true
			end
			for _, d in master.dungeonList do
				local n = per[d.id] or 0
				expect(n >= 1 and n <= 2).toBe(true)
			end
			for _, k in { "atkVsTagPct", "chestRankUp", "travelCut", "raidDamagePct", "bossDamageCut" } do
				expect(kinds[k]).toBe(true)
			end
		end)
		it("D-407 D-411 深層の特産品はボスの攻撃を防ぐ（16番目の走破を助ける）", function()
			for _, s in master.raw.Signatures do
				if master.dungeons[s.dungeonId].deepOf then
					expect(s.effect.kind).toBe("bossDamageCut")
				end
			end
		end)
		it("D-411 効果の種類・ダンジョン・基本・種族が不正なら検証で止める", function()
			local function errorsWith(mut: (any) -> ()): number
				local d = table.clone(Data)
				d.Signatures = table.clone(Data.Signatures)
				d.Signatures[1] = table.clone(Data.Signatures[1])
				mut(d.Signatures[1])
				local n = 0
				for _, issue in MasterData.validate(d) do
					if issue.level == "error" then
						n += 1
					end
				end
				return n
			end
			expect(errorsWith(function() end)).toBe(0)
			expect(errorsWith(function(r)
				r.effect = { kind = "nope", value = 1 }
			end) > 0).toBe(true)
			expect(errorsWith(function(r)
				r.dungeonId = "dng_nowhere"
			end) > 0).toBe(true)
			expect(errorsWith(function(r)
				r.baseId = "eq_nothing"
			end) > 0).toBe(true)
			expect(errorsWith(function(r)
				r.effect = { kind = "atkVsTagPct", tag = "robot", value = 0.4 }
			end) > 0).toBe(true)
		end)
	end)

	describe("出方（D-411）", function()
		it(
			"D-411 統計: 普通の山の箱の装備1個ごとに signatureChance で特産品になる（基本だけ替わる）",
			function()
				local m = withChance(0.25)
				local d = m.dungeons.dng_castle
				local rng = Rng.new(5)
				local n, hit = 0, 0
				for _ = 1, 1500 do
					local c = Chest.rollContents(2, d, rng, m, { signatures = m.signaturesByDungeon[d.id] })
					for _, e in c.equipment do
						n += 1
						expect(e.itemLevel).toBe(d.tier)
						expect(e.rarity).toBe(2)
						if e.signatureId then
							hit += 1
							local sig = m.signatures[e.signatureId]
							expect(sig.dungeonId).toBe(d.id)
							expect(e.baseId).toBe(sig.baseId)
						end
					end
				end
				expect(hit / n).toBeCloseTo(0.25, 0.03)
			end
		)
		it("D-411 本番の確率は Constants.signatureChance（仮 0.5%）", function()
			expect(K.signatureChance).toBe(0.005)
		end)
		it(
			"D-411 開けると普通の山からは出て、特別な山（レイド・レア）からは出ない",
			function()
				local m = withChance(1)
				local s = Game.newState(m, 1, T0)
				local rng = Rng.new(3)
				local res = Chest.open(s, { pileKey = "dng_castle", rank = 2 }, rng, m)
				for _, uid in res.equipmentUids do
					expect(s.equipment[uid].signatureId ~= nil).toBe(true)
				end
				for _, pile in { "special:raid", "special:rare:dng_castle" } do
					local r = Chest.open(s, { pileKey = pile, rank = 2 }, rng, m)
					for _, uid in r.equipmentUids do
						expect(s.equipment[uid].signatureId).toBe(nil)
					end
				end
			end
		)
	end)

	describe("固有の効果（D-411）", function()
		it(
			"D-411 種族への特効：その種族への攻撃力が上がる（個体補正の上限まで）",
			function()
				local sig = sigOf("atkVsTagPct")
				local snap = snapWith(sig)
				expect(snap.tagAtkRates[sig.effect.tag]).toBeCloseTo(
					math.min(sig.effect.value, K.personalBonusCap),
					1e-9
				)
				expect(Formulas.attackAgainst(snap, sig.effect.tag) > snap.atk).toBe(true)
			end
		)
		it("D-411 宝箱の格：持ち主の確率で1段上がる（表の一番上まで）", function()
			local sig = sigOf("chestRankUp")
			expect(snapWith(sig).chestRankUp).toBeCloseTo(sig.effect.value, 1e-9)
			local ctx = {
				members = { Fixtures.memberState({ chestRankUp = 1 }) },
				dungeon = table.clone(master.dungeons.dng_graveyard),
				rng = Rng.new(1),
				K = K,
				rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 },
				giftTriggers = {},
			}
			ctx.dungeon.chestRarityTable =
				{ { rank = 1, weight = 1 }, { rank = 2, weight = 0 }, { rank = 3, weight = 0.0001 } }
			for _ = 1, 200 do
				local r = Events.secureChest(ctx :: any)[1]
				expect(r == 2 or r == 3).toBe(true)
			end
			-- 一番上の格では上がらない
			ctx.dungeon.chestRarityTable = { { rank = 1, weight = 0 }, { rank = 2, weight = 1 } }
			expect(Events.secureChest(ctx :: any)[1]).toBe(2)
		end)
		it("D-411 片道の時間：パーティの一番大きい1つだけ減る", function()
			local sig = sigOf("travelCut")
			local d = master.dungeons.dng_castle
			local plain = Fixtures.snap({ agi = d.refAgi })
			local cut = Fixtures.snap({ agi = d.refAgi, travelCut = sig.effect.value })
			local t0 = Formulas.travelSeconds({ plain, plain }, d, K)
			local t1 = Formulas.travelSeconds({ cut, plain }, d, K)
			local t2 = Formulas.travelSeconds({ cut, cut }, d, K)
			local camp = d.campSeconds or 0
			expect(t1 - camp).toBe(math.ceil((t0 - camp) * (1 - sig.effect.value) - 1e-9))
			expect(t2).toBe(t1) -- 重ならない
			expect(snapWith(sig).travelCut).toBeCloseTo(sig.effect.value, 1e-9)
		end)
		it("D-411 レイドへのダメージ：持ち主の分だけ上がる", function()
			local sig = sigOf("raidDamagePct")
			local a = Fixtures.snap({ atk = 100 })
			local b = Fixtures.snap({ atk = 100, raidDamageRate = sig.effect.value })
			expect(Raid.damage({ a, a }, K)).toBe(math.floor(200 * K.raidDamagePerAtk))
			expect(Raid.damage({ a, b }, K)).toBe(math.floor((100 + 100 * (1 + sig.effect.value)) * K.raidDamagePerAtk))
			expect(snapWith(sig).raidDamageRate).toBeCloseTo(sig.effect.value, 1e-9)
		end)
		it("D-411 ボスの攻撃を防ぐ：ボスから受けるダメージだけ減る", function()
			local sig = sigOf("bossDamageCut")
			local function firstHit(boss: boolean, cut: number): number
				local members = { Fixtures.memberState({ maxHp = 100000, atk = 1, bossDamageCut = cut }) }
				local monster = Fixtures.monster({ hp = 100000, atk = 400, boss = boss })
				local r = Combat.run(members, monster, Rng.new(7), K)
				return r.turns[1].monster.amount
			end
			local full = firstHit(true, 0)
			expect(firstHit(true, sig.effect.value)).toBe(math.max(1, math.floor(full * (1 - sig.effect.value))))
			expect(firstHit(false, sig.effect.value)).toBe(firstHit(false, 0))
			expect(snapWith(sig).bossDamageCut).toBeCloseTo(sig.effect.value, 1e-9)
		end)
	end)

	describe("名前・演出・売却（D-411）", function()
		it(
			"D-411 D-505 名前は特産品の名前、開封演出の倍率に chestFxSignatureMult が掛かる",
			function()
				local sig = sigOf("travelCut")
				local plain = { baseId = sig.baseId, rarity = 2, grade = 0, itemLevel = 3 }
				local item = { baseId = sig.baseId, rarity = 2, grade = 0, itemLevel = 3, signatureId = sig.id }
				expect(EquipmentLook.nameEn(item, master)).toBe(sig.nameEn)
				expect(EquipmentLook.nameEn(plain, master) ~= sig.nameEn).toBe(true)
				local s = newState()
				expect(K.chestFxSignatureMult > 1).toBe(true)
				expect(ChestFx.ratio(s, item, master)).toBeCloseTo(
					ChestFx.ratio(s, plain, master) * K.chestFxSignatureMult,
					1e-9
				)
			end
		)
		it("D-411 D-504 特産品は線より下でも自動売却で売らない", function()
			local s = newState()
			local sig = sigOf("chestRankUp")
			local item = Inventory.newEquipment(
				s,
				{ baseId = sig.baseId, rarity = 1, grade = 0, itemLevel = 1, signatureId = sig.id }
			)
			local plain = Inventory.newEquipment(s, { baseId = sig.baseId, rarity = 1, grade = 0, itemLevel = 1 })
			local lines = { weapon = 1e9, armor = 1e9, sub = 1e9, utility = 1e9 } -- 両方とも線より下
			expect(item.signatureId).toBe(sig.id)
			expect(AutoSell.wants(s, item, lines, master)).toBe(false)
			expect(AutoSell.wants(s, plain, lines, master)).toBe(true)
		end)
	end)
end
