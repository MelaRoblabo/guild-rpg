--!strict
-- エンチャントの作り直し（D-313）とギフトの追加（D-314）
local AutoSell = require("../src/core/AutoSell")
local Chest = require("../src/core/Chest")
local ChestFx = require("../src/core/ChestFx")
local Combat = require("../src/core/Combat")
local Events = require("../src/core/Events")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Merchant = require("../src/core/Merchant")
local Migration = require("../src/core/Migration")
local Rng = require("../src/core/Rng")
local Training = require("../src/core/Training")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local M = Fixtures.memberState

	local function def(jobId: string, gifts: { string }?, equipment: any?)
		return {
			uid = "a",
			slot = 1,
			jobId = jobId,
			baseStats = { str = 100, mag = 100, agi = 100, dex = 100, hp = 100 },
			giftIds = gifts or {},
			equipment = equipment or {},
		}
	end
	local function armor(modifierId: string?)
		return {
			baseId = "eq_arm_chainmail",
			rarity = 1,
			grade = 0,
			itemLevel = 1,
			modifierIds = if modifierId then { modifierId } else nil,
		}
	end

	describe("D-313 エンチャントの表", function()
		it("D-313 系統ごとに低・中・高の3段。不屈だけは高ランクだけ", function()
			local tiers: { [string]: { number } } = {}
			for _, m in master.raw.Modifiers do
				tiers[m.family] = tiers[m.family] or {}
				table.insert(tiers[m.family], m.tier)
			end
			local n = 0
			for family, list in tiers do
				n += 1
				if family == "undying" then
					expect(list).toEqual({ 3 })
				else
					expect(list).toEqual({ 1, 2, 3 })
				end
			end
			expect(n).toBe(20)
			expect(#master.modifiersByTier[1]).toBe(19)
			expect(#master.modifiersByTier[2]).toBe(19)
			expect(#master.modifiersByTier[3]).toBe(20)
		end)
		it(
			"D-313 D-346 腕力・魔力は +3/10/17%、ほかの能力・HP は +2/6/10%、防御・種族・回復は +4/10/18%",
			function()
				expect(master.modifiers.mod_str_1.effect.value).toBe(0.03)
				expect(master.modifiers.mod_mag_3.effect.value).toBe(0.17)
				expect(master.modifiers.mod_dex_1.effect.value).toBe(0.02)
				expect(master.modifiers.mod_hp_3.effect.value).toBe(0.10)
				expect(master.modifiers.mod_pdef_2.effect.value).toBe(0.10)
				expect(master.modifiers.mod_dragon_3.effect.value).toBe(0.18)
				expect(master.modifiers.mod_heal_1.effect.value).toBe(0.04)
			end
		)
		it("D-315 どのエンチャントにも画面に出す効果の1行がある", function()
			for _, m in master.raw.Modifiers do
				expect(type(m.descEn) == "string" and #m.descEn > 0).toBe(true)
			end
			expect(master.modifiers.mod_str_1.descEn).toBe("STR +3%")
		end)
		it(
			"D-313 D-410 統計: 数はレアリティの表どおり、1つごとのランクは表どおり。最初のダンジョンからも高ランクが出る（4万個、誤差±1%）",
			function()
				local d = master.dungeons.dng_graveyard
				local rng = Rng.new(7)
				local N = 40000
				for _, rarity in { 1, master.rarityCount } do
					local countSeen = {}
					local tiers = { 0, 0, 0 }
					local total = 0
					for _ = 1, N do
						local item = Chest.rollEquipment(rarity, d, rng, master)
						local ids = item.modifierIds or {}
						countSeen[#ids] = (countSeen[#ids] or 0) + 1
						local families = {}
						for _, id in ids do
							local m = master.modifiers[id]
							expect(families[m.family]).toBe(nil) -- 同じ系統は重ねない（D-410）
							families[m.family] = true
							tiers[m.tier] += 1
							total += 1
						end
						expect(item.modifierValue).toBe(nil) -- 値は段ごとに1つなので品に持たない
					end
					for _, e in K.enchantCountWeights[rarity] do
						expect(math.abs((countSeen[e.count] or 0) / N - e.weight) < 0.01).toBe(true)
					end
					for _, e in K.enchantTierWeights do
						expect(math.abs(tiers[e.tier] / total - e.weight) < 0.01).toBe(true)
					end
				end
			end
		)
	end)

	describe("D-313 エンチャントの効き方", function()
		it(
			"D-313 D-346 能力の割合：STR +17% は個体補正（ギフトと合わせて +50% まで）",
			function()
				local s = Formulas.memberSnapshot(def("job_warrior", nil, { armor = armor("mod_str_3") }), master)
				local base = Formulas.memberSnapshot(def("job_warrior", nil, { armor = armor() }), master)
				expect(s.atk - base.atk).toBe(17)
			end
		)
		it("D-410 エンチャントが複数つけば効果は全部足す", function()
			local two = armor("mod_str_3")
			two.modifierIds = { "mod_str_3", "mod_pdef_3" }
			local s = Formulas.memberSnapshot(def("job_warrior", nil, { armor = two }), master)
			local base = Formulas.memberSnapshot(def("job_warrior", nil, { armor = armor() }), master)
			expect(s.atk - base.atk).toBe(17)
			expect(s.pdef).toBe(math.floor(base.pdef * 1.18))
		end)
		it(
			"D-410 価値点・凄さの数字はエンチャントの点の合計。名前と演出は一番ランクの高いもの",
			function()
				local one = armor("mod_str_1")
				local two = armor("mod_str_1")
				two.modifierIds = { "mod_str_1", "mod_pdef_3" }
				expect(ChestFx.enchantTotal(two, master)).toBe(
					ChestFx.enchantScore("mod_str_1", master) + ChestFx.enchantScore("mod_pdef_3", master)
				)
				expect(ChestFx.value(two, master) > ChestFx.value(one, master)).toBe(true)
				expect(ChestFx.odds(two, master) > ChestFx.odds(one, master)).toBe(true)
				expect(Inventory.topModifier(two, master).id).toBe("mod_pdef_3")
				expect(Inventory.enchantTier(two, master)).toBe(3)
				expect(Inventory.enchantTier(armor(), master)).toBe(0)
			end
		)
		it(
			"D-410 D-468 自動売却はエンチャントの点の合計が入った装備スコアで線と比べる（ランクでは決めない）",
			function()
				local s = Game.newState(master, 1, T0)
				local low = Inventory.newEquipment(s, armor("mod_str_1"))
				local mixed = Inventory.newEquipment(s, armor("mod_str_1"))
				mixed.modifierIds = { "mod_str_1", "mod_agi_2" }
				local a, b = AutoSell.score(low, master), AutoSell.score(mixed, master)
				expect(b > a).toBe(true)
				local line = (a + b) / 2
				expect(AutoSell.wants(low, line, master)).toBe(true)
				expect(AutoSell.wants(mixed, line, master)).toBe(false)
			end
		)
		it("D-313 防御の割合：装備の物理防御の合計に +18%", function()
			local s = Formulas.memberSnapshot(def("job_warrior", nil, { armor = armor("mod_pdef_3") }), master)
			local base = Formulas.memberSnapshot(def("job_warrior", nil, { armor = armor() }), master)
			expect(s.pdef).toBe(math.floor(base.pdef * 1.18))
			expect(s.mdef).toBe(base.mdef)
		end)
		it("D-313 会心：クリティカルの倍率に足す", function()
			expect(Formulas.critDamage(100, K, 0.30)).toBe(math.floor(100 * (K.critMult + 0.30)))
		end)
		it("D-313 挑発・隠密：狙われやすさに掛ける（統計 10万回）", function()
			local members = {
				M({ slot = 1 }),
				M({ slot = 2, aggro = 2.0 }),
			}
			local rng = Rng.new(3)
			local hits = { 0, 0 }
			local N = 100000
			for _ = 1, N do
				hits[Combat.pickTarget(members, rng, K).slot] += 1
			end
			local w1, w2 = K.hitWeights[1], K.hitWeights[2] * 2
			expect(math.abs(hits[2] / N - w2 / (w1 + w2)) < 0.01).toBe(true)
		end)
		it(
			"D-313 2回攻撃：確率でその手番にもう1回攻撃する（もう1回では判定しない）",
			function()
				local r = Combat.run(
					{ M({ atk = 10, doubleHit = 1 }) },
					Fixtures.monster({ hp = 10000, atk = 0 }),
					Rng.new(1),
					K
				)
				local first = r.turns[1].actions
				expect(#first).toBe(2)
				expect(first[2].double).toBe(true)
			end
		)
		it("D-313 吸収：与えたダメージの割合だけ HP が戻る", function()
			local m = M({ atk = 100, lifesteal = 0.5 }, 10)
			local r = Combat.run({ m }, Fixtures.monster({ hp = 10000, atk = 0 }), Rng.new(1), K)
			local a = r.turns[1].actions[1]
			expect(a.leech).toBe(math.min(math.floor(a.amount * 0.5), 100 - 10))
		end)
		it("D-313 反撃：受けたダメージの割合を返し、それで倒せる", function()
			local r = Combat.run(
				{ M({ atk = 1, thorns = 1, maxHp = 10000 }) },
				Fixtures.monster({ hp = 30, atk = 40, pdef = 10000 }),
				Rng.new(1),
				K
			)
			expect(r.outcome).toBe("win")
			expect(r.turns[1].monster.thorns > 0).toBe(true)
		end)
		it("D-313 反撃で倒しても、生き残りがいなければ全滅（勝ちにしない）", function()
			local r = Combat.run(
				{ M({ atk = 1, thorns = 1, maxHp = 10 }) },
				Fixtures.monster({ hp = 30, atk = 40, pdef = 10000 }),
				Rng.new(1),
				K
			)
			expect(r.outcome).toBe("wipe")
		end)
		it("D-313 不屈：探索1回に1度だけ、倒れる攻撃を HP 1 で耐える", function()
			local m = M({ atk = 1, undying = true, maxHp = 10 })
			local r = Combat.run({ m }, Fixtures.monster({ hp = 10000, atk = 100, pdef = 10000 }), Rng.new(1), K)
			expect(r.turns[1].monster.undying).toBe(true)
			expect(r.outcome).toBe("wipe")
			expect(m.undyingUsed).toBe(true)
		end)
	end)

	describe("D-314 ギフト", function()
		it("D-314 退魔の才は廃止し、ギフトは16種", function()
			expect(master.gifts.gift_exorcist).toBe(nil)
			expect(#master.giftList).toBe(16)
			for _, g in master.giftList do
				expect(type(g.descEn) == "string" and #g.descEn > 0).toBe(true) -- D-315
			end
		end)
		it("D-314 夜目：屋内のダンジョンで片道 ×0.7（屋外では効かない）", function()
			local snap = Formulas.memberSnapshot(def("job_warrior", { "gift_nighteye" }), master)
			local plain = Formulas.memberSnapshot(def("job_warrior"), master)
			local indoor, outdoor = master.dungeons.dng_tower, master.dungeons.dng_graveyard
			-- 端数を切り上げる前の片道秒に ×0.7 を掛ける（切り上げた秒に掛けると、距離によって1秒ずれる）
			local speed = math.clamp(indoor.refAgi / plain.agi, K.travelSpeedMin, K.travelSpeedMax)
			local raw = indoor.distance * K.travelSecondsPerDistance * speed
			expect(Formulas.travelSeconds({ plain }, indoor, K)).toBe(math.ceil(raw))
			expect(Formulas.travelSeconds({ snap }, indoor, K)).toBe(math.ceil(raw * 0.7))
			expect(Formulas.travelSeconds({ snap }, indoor, K) < Formulas.travelSeconds({ plain }, indoor, K)).toBe(
				true
			)
			expect(Formulas.travelSeconds({ snap }, outdoor, K)).toBe(Formulas.travelSeconds({ plain }, outdoor, K))
		end)
		it("D-314 泉の加護 ×1.5・見切り ×0.75（パーティで重ならない）", function()
			expect(Formulas.fountainHeal(100, K, 1.5)).toBe(math.floor(100 * K.fountainHealRate * 1.5))
			expect(Formulas.trapDamage(100, {}, K, 0.75)).toBe(math.floor(100 * K.trapDamageRate * 0.75))
			local snap = Formulas.memberSnapshot(def("job_warrior", { "gift_spring", "gift_trapwise" }), master)
			expect(snap.fountainMult).toBe(1.5)
			expect(snap.trapDamageMult).toBe(0.75)
		end)
		it("D-314 火事場：HP が 30% 未満のときだけ攻撃力 +20%", function()
			local s = Formulas.memberSnapshot(def("job_warrior", { "gift_laststand" }), master)
			expect(Formulas.attackAgainst(s, "beast", 0.5, K)).toBe(s.atk)
			expect(Formulas.attackAgainst(s, "beast", 0.2, K)).toBe(math.floor(s.atk * 1.2))
		end)
		it(
			"D-314 宝探し：持つ人がいると、ランクをもう一度引いて高い方にすることがある",
			function()
				local d = master.dungeons.dng_graveyard
				local function avg(snap: any): number
					local rng = Rng.new(11)
					local sum, N = 0, 20000
					for _ = 1, N do
						local ctx: any = {
							members = { { slot = 1, snap = snap, hp = 100 } },
							dungeon = d,
							rng = rng,
							K = K,
							rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 },
							giftTriggers = {},
						}
						sum += Events.secureChest(ctx)[1]
					end
					return sum / N
				end
				local hunter = Fixtures.snap({ chestUpgrade = { chance = 1, cap = 1 } })
				expect(avg(hunter) > avg(Fixtures.snap({}))).toBe(true)
			end
		)
		it("D-314 目利き：素材の売却額に掛ける", function()
			local s = Game.newState(master, 1, T0)
			local itemId = "itm_old_gear"
			local before = s.gold
			local g = Inventory.gainItem(s, itemId, 10, master, 1.15)
			expect(g).toBe(math.floor(master.items[itemId].sellPrice * 10 * 1.15))
			expect(s.gold - before).toBe(g)
		end)
		it("D-314 早熟：トレーニングの1回の経験値 +25%", function()
			local s = Game.newState(master, 1, T0)
			local base = Training.facility(s, master).expPerSession
			expect(Training.gain({ giftIds = { "gift_prodigy" } }, s, master)).toBe(math.floor(base * 1.25))
			expect(Training.gain({ giftIds = {} }, s, master)).toBe(base)
		end)
		it(
			"D-314 大器晩成：転生の加算分の偏り p に ×0.85（同じ乱数なら大きく出る）",
			function()
				local a = Formulas.rollRebirthBonus(100, 1, Rng.new(5), K)
				local b = Formulas.rollRebirthBonus(100, 1, Rng.new(5), K, 0.85)
				expect(b >= a).toBe(true)
				expect(Formulas.giftValue({ "gift_latebloomer" }, "rebirthSkewMult", master)).toBe(0.85)
			end
		)
		it("D-314 値切り上手：商人へ行ったパーティにいれば価格 −10%", function()
			local item = { baseId = "eq_wpn_sword", rarity = 2, grade = 0, itemLevel = 1 }
			expect(Merchant.price(item, master, 0.10)).toBe(math.floor(Merchant.price(item, master) * 0.9 + 1e-9))
		end)
	end)

	describe("D-313 売却・セーブ", function()
		it(
			"D-313 D-314 セーブ v15 → v16：エンチャントは低ランクへ読み替え、退魔の才は頑健へ（頑健持ちは外すだけ）",
			function()
				local s = Game.newState(master, 1, T0)
				s.version = 15
				s.equipment.eq_x = {
					uid = "eq_x",
					baseId = "eq_wpn_sword",
					rarity = 1,
					grade = 0,
					itemLevel = 1,
					modifierId = "mod_swift",
					modifierValue = 5,
				}
				s.adventurers.adv_a = { uid = "adv_a", giftIds = { "gift_exorcist" } }
				s.adventurers.adv_b = { uid = "adv_b", giftIds = { "gift_sturdy", "gift_exorcist" } }
				s.settings.listPrefs = { bulkSellEnchanted = true }
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.equipment.eq_x.modifierIds).toEqual({ "mod_agi_1" }) -- v23 → v24 で並びに（D-410）
				expect(s.equipment.eq_x.modifierId).toBe(nil)
				expect(s.equipment.eq_x.modifierValue).toBe(nil)
				expect(s.adventurers.adv_a.giftIds).toEqual({ "gift_sturdy" })
				expect(s.adventurers.adv_b.giftIds).toEqual({ "gift_sturdy" })
				-- D-313 ③ の bulkSellEnchantMask は v28 → v29 で捨てる（D-468：Bulk Sell は線1本）
				expect(s.settings.listPrefs.bulkSellEnchantMask).toBe(nil)
				expect(s.settings.listPrefs.bulkSellEnchanted).toBe(nil)
			end
		)
	end)
end
