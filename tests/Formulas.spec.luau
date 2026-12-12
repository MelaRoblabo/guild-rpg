--!strict
local Formulas = require("../src/core/Formulas")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	describe("ダメージ", function()
		it("D-068 ダメージ＝攻撃力²÷(攻撃力＋防御)", function()
			expect(Formulas.damage(30, 10, K)).toBe(22)
		end)
		it("D-068 防御が攻撃力と同じなら半分", function()
			expect(Formulas.damage(50, 50, K)).toBe(25)
		end)
		it("D-068 防御0なら攻撃力そのまま、最低1", function()
			expect(Formulas.damage(40, 0, K)).toBe(40)
			expect(Formulas.damage(1, 1000, K)).toBe(1)
			expect(Formulas.damage(0, 0, K)).toBe(1)
		end)
		it("D-010 クリティカル率＝技巧/(技巧+200)", function()
			expect(Formulas.critRate(50, K)).toBeCloseTo(0.2)
		end)
		it("D-010 クリティカル率の上限30%", function()
			expect(Formulas.critRate(10000, K)).toBe(0.30)
		end)
		it("D-010 クリティカルは1.5倍（切り捨て）", function()
			expect(Formulas.critDamage(15, K)).toBe(22)
		end)
		it("D-425 連続行動の確率＝(俊敏÷基準の俊敏−1)×0.4", function()
			expect(Formulas.extraActionRate(125, 100, K)).toBeCloseTo(0.1)
			expect(Formulas.extraActionRate(150, 100, K)).toBeCloseTo(0.2)
		end)
		it("D-425 基準の俊敏以下なら連続行動しない・上限30%", function()
			expect(Formulas.extraActionRate(100, 100, K)).toBe(0)
			expect(Formulas.extraActionRate(40, 100, K)).toBe(0)
			expect(Formulas.extraActionRate(1000, 100, K)).toBe(0.30)
			expect(Formulas.extraActionRate(1000, nil, K)).toBe(0)
		end)
	end)

	describe("モンスター", function()
		it("D-003 戦闘フロアごとに+20%", function()
			expect(Formulas.monsterScale(1, K)).toBeCloseTo(1.0)
			expect(Formulas.monsterScale(2, K)).toBeCloseTo(1.2)
			expect(Formulas.monsterScale(3, K)).toBeCloseTo(1.4)
		end)
		it("D-003 パラメータと戦闘報酬に倍率を掛ける", function()
			local d = master.dungeons.dng_graveyard
			local s = Formulas.monsterStats(d, 3, K)
			expect(s.hp).toBe(math.floor(d.base.hp * 1.4))
			expect(s.gold).toBe(math.floor(d.battleReward.gold * 1.4))
		end)
	end)

	describe("メンバーの実効値", function()
		local function def(jobId: string, gifts: { string }?, equipment: any?)
			return {
				uid = "a",
				slot = 1,
				jobId = jobId,
				baseStats = { str = 20, mag = 30, agi = 10, dex = 10, hp = 50 },
				giftIds = gifts or {},
				equipment = equipment or {},
			}
		end

		it("D-037 物理攻撃職は腕力、魔法攻撃職は魔力", function()
			expect(Formulas.memberSnapshot(def("job_warrior"), master).atk).toBe(20)
			expect(Formulas.memberSnapshot(def("job_mage"), master).atk).toBe(30)
			expect(Formulas.memberSnapshot(def("job_priest"), master).atk).toBe(30)
			expect(Formulas.memberSnapshot(def("job_thief"), master).atk).toBe(20)
		end)
		it("D-047 攻撃力＝能力＋武器補正（ダンジョン補正なし）", function()
			local s = Formulas.memberSnapshot(
				def("job_warrior", nil, { weapon = { baseId = "eq_wpn_sword", rarity = 1, grade = 0 } }),
				master
			)
			-- 腕力 20 ＋ ロングソードの基本値（コモン・グレード0・アイテムレベル1 なので倍率1。D-345 で 42）
			expect(s.atk).toBe(20 + master.equipmentBases.eq_wpn_sword.atk)
			expect(master.equipmentBases.eq_wpn_sword.atk).toBe(42)
		end)
		it("Q-020 装備性能＝基本値×レアリティ係数×(1+0.1×グレード)", function()
			local s = Formulas.memberSnapshot(
				def("job_warrior", nil, { armor = { baseId = "eq_arm_chainmail", rarity = 3, grade = 2 } }),
				master
			)
			expect(s.pdef).toBe(math.floor(6 * 1.7 * 1.2))
		end)
		it(
			"D-345 力の指輪は腕力を割合で上げる（レアリティ・グレードは掛かる、アイテムレベルでは伸びない）",
			function()
				local ring = master.equipmentBases.eq_sub_ring_power
				expect(ring.stats).toBe(nil)
				expect(ring.statsPct.str).toBe(0.15)
				local inst = { baseId = "eq_sub_ring_power", rarity = 3, grade = 2, itemLevel = 7 }
				local pct = 0.15 * K.equipRarityMult[3] * (1 + K.equipGradeCoef * 2)
				expect(math.abs(Formulas.equipStatPct(inst, master).str - pct) < 1e-9).toBe(true)
				local s = Formulas.memberSnapshot(def("job_warrior", nil, { sub = inst }), master)
				expect(s.atk).toBe(math.floor(20 * (1 + pct)))
				-- アイテムレベルが違っても同じ
				local low = Formulas.memberSnapshot(
					def(
						"job_warrior",
						nil,
						{ sub = { baseId = "eq_sub_ring_power", rarity = 3, grade = 2, itemLevel = 1 } }
					),
					master
				)
				expect(low.atk).toBe(s.atk)
			end
		)
		it("D-345 指輪の割合は個体補正の上限（D-070 の +50%）の外で足す", function()
			local m = Fixtures.master(function(d)
				for _, g in d.Gifts do
					if g.id == "gift_swift" then
						g.effect.value = 0.9 -- 上限 +50% で切られる
					end
				end
			end)
			local inst = { baseId = "eq_sub_ring_wind", rarity = 1, grade = 0, itemLevel = 1 }
			local s = Formulas.memberSnapshot(def("job_warrior", { "gift_swift" }, { sub = inst }), m)
			-- 俊敏 10 × (1 ＋ 0.5（ギフト。上限で切る） ＋ 0.15（指輪）)
			expect(s.agi).toBe(math.floor(10 * (1 + 0.5 + 0.15)))
		end)
		it("D-008 防具が物理防御・魔法防御を持つ", function()
			local s = Formulas.memberSnapshot(
				def("job_mage", nil, { armor = { baseId = "eq_arm_robe", rarity = 1, grade = 0 } }),
				master
			)
			expect(s.pdef).toBe(1)
			expect(s.mdef).toBe(5)
		end)
		it("D-070 個体補正：頑健で最大HP+25%", function()
			expect(Formulas.memberSnapshot(def("job_warrior", { "gift_sturdy" }), master).maxHp).toBe(62)
		end)
		it("D-070 個体補正は1性能あたり+50%まで", function()
			local m = Fixtures.master(function(d)
				for _, g in d.Gifts do
					if g.id == "gift_swift" then
						g.effect.value = 0.9
					end
				end
			end)
			local s = Formulas.memberSnapshot(def("job_warrior", { "gift_swift" }), m)
			expect(s.agi).toBe(15)
		end)
		it("D-314 退魔の才は廃止（ギフトにない）", function()
			expect(master.gifts.gift_exorcist).toBe(nil)
		end)
		it(
			"D-313 種族に強いエンチャント：退魔（高ランク）でアンデッドへの攻撃力+18%",
			function()
				local s = Formulas.memberSnapshot(
					def("job_warrior", nil, {
						armor = { baseId = "eq_arm_leather", rarity = 1, grade = 0, modifierIds = { "mod_undead_3" } },
					}),
					master
				)
				expect(Formulas.attackAgainst(s, "undead")).toBe(math.floor(s.atk * 1.18))
				expect(Formulas.attackAgainst(s, "beast")).toBe(s.atk)
			end
		)
		it("D-060 D-313 癒しの（回復の低ランク）：回復量が上がる", function()
			local s = Formulas.memberSnapshot(
				def("job_priest", nil, {
					weapon = {
						baseId = "eq_wpn_mace",
						rarity = 1,
						grade = 0,
						modifierIds = { "mod_heal_1" },
					},
				}),
				master
			)
			expect(Formulas.healAmount(s, K)).toBe(math.floor(30 * 0.3 * 1.04)) -- D-313：回復の低ランク +4%
		end)
	end)

	describe("イベント・移動", function()
		it("D-017 罠の回避率＝技巧合計/(技巧合計＋罠Lv×K)", function()
			expect(Formulas.trapEvadeRate(30, 3, K)).toBeCloseTo(30 / (30 + 3 * K.trapK))
		end)
		it("D-067 罠ダメージは最大HP×20%（ダンジョンごとに上書き可）", function()
			expect(Formulas.trapDamage(100, { trapDamageRate = nil }, K)).toBe(20)
			expect(Formulas.trapDamage(100, { trapDamageRate = 0.3 }, K)).toBe(30)
		end)
		it("D-018 泉は最大HPの25%", function()
			expect(Formulas.fountainHeal(100, K)).toBe(25)
		end)
		it("D-085 宝箱ランクの「最低ランク＋上乗せ」式は廃止", function()
			-- D-085 で廃止（ダンジョンごとの出現率の表に変更）。Expedition.spec の宝箱の統計で確認する
			expect(Formulas.chestRank).toBe(nil)
		end)
		it("D-070 幸運の発動率は所持者数×30%、上限60%", function()
			expect(Formulas.luckyChance(1, K)).toBeCloseTo(0.30)
			expect(Formulas.luckyChance(4, K)).toBeCloseTo(0.60)
		end)
		it("D-069 / D-075 片道秒＝距離×10×clamp(基準俊敏÷平均俊敏, 0.8, 1.4)", function()
			local d = master.dungeons.dng_graveyard
			local slow = Formulas.travelSeconds({ Fixtures.snap({ agi = 1 }) }, d, K)
			local same = Formulas.travelSeconds({ Fixtures.snap({ agi = d.refAgi }) }, d, K)
			local fast = Formulas.travelSeconds({ Fixtures.snap({ agi = 100000 }) }, d, K)
			expect(slow).toBe(math.ceil(d.distance * 10 * 1.4))
			expect(same).toBe(math.ceil(d.distance * 10))
			expect(fast).toBe(math.ceil(d.distance * 10 * 0.8))
		end)
		it("D-070 道案内は対象地形で移動時間×0.7（重複しない）", function()
			local d = master.dungeons.dng_graveyard -- outdoor
			local guide = { terrainTag = "outdoor", value = 0.7, giftId = "gift_guide" }
			local sec, giftId = Formulas.travelSeconds({
				Fixtures.snap({ agi = d.refAgi, travel = { guide } }),
				Fixtures.snap({ agi = d.refAgi, travel = { guide } }),
			}, d, K)
			expect(sec).toBe(math.ceil(d.distance * 10 * 0.7))
			expect(giftId).toBe("gift_guide")
			local tower = master.dungeons.dng_tower -- indoor
			local sec2 = Formulas.travelSeconds({ Fixtures.snap({ agi = tower.refAgi, travel = { guide } }) }, tower, K)
			expect(sec2).toBe(math.ceil(tower.distance * 10))
		end)
		it("D-069 装備はアイテムレベルが1上がるごとに1.3倍", function()
			expect(Formulas.equipMult(1, 0, 3, K)).toBeCloseTo(1.69)
		end)
	end)
end
