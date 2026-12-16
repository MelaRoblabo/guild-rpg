--!strict
-- ジョブチェンジ・上位ジョブ（D-449）：育て直し・習得・上位ジョブの条件・特殊能力
local Combat = require("../src/core/Combat")
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Growth = require("../src/core/Growth")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local M = Fixtures.memberState

	local function exec(s: any, cmd: any): any
		return Game.execute(s, cmd, { now = T0, master = master, online = true })
	end
	-- 1人目（戦士）を最大の育成（転生8回・Lv100）にする
	local function maxed(): (any, string, any)
		local s = Game.newState(master, 1, T0)
		local uid = s.parties[1].slots[1]
		local adv = s.adventurers[uid]
		adv.rebirthCount = 8
		adv.levelCap = K.levelCapMax
		adv.level = K.levelCapMax - 1
		adv.exp = 10 ^ 12
		Growth.levelUpTo(adv, adv.levelCap, Rng.new(1), master)
		return s, uid, adv
	end

	describe("育て直しと習得（D-449）", function()
		it(
			"D-449 Lv100 に届いたら今の職を習得する（最大の育成に届いたときの職も習得）",
			function()
				local _, _, adv = maxed()
				expect(adv.level).toBe(K.levelCapMax)
				expect(adv.mastered.job_warrior).toBe(true)
			end
		)
		it(
			"D-449 最大の育成のあとの転職は Lv1 からの育て直し。能力値と習得はそのまま",
			function()
				local s, uid, adv = maxed()
				local stats = table.clone(adv.baseStats)
				s.items.itm_potion_job_knight = 1
				local r = exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" })
				expect(r.ok).toBe(true)
				expect(r.events[1].regrow).toBe(true)
				adv = s.adventurers[uid]
				expect(adv.level).toBe(1)
				expect(adv.exp).toBe(0)
				expect(adv.baseStats).toEqual(stats)
				expect(adv.mastered.job_warrior).toBe(true)
				expect(adv.mastered.job_knight).toBe(nil)
				-- また Lv100 まで育つと、その職も習得し、能力値は上に積まれる
				adv.exp = 10 ^ 12
				Growth.levelUpTo(adv, adv.levelCap, Rng.new(2), master)
				expect(adv.level).toBe(K.levelCapMax)
				expect(adv.mastered.job_knight).toBe(true)
				expect(adv.baseStats.str > stats.str).toBe(true)
			end
		)
		it("D-449 最大の育成の前の転職はレベルが戻らない（今のまま）", function()
			local s = Game.newState(master, 1, T0)
			local uid = s.parties[1].slots[1]
			local level = s.adventurers[uid].level
			s.items.itm_potion_job_knight = 1
			local r = exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" })
			expect(r.events[1].regrow).toBe(nil)
			expect(s.adventurers[uid].level).toBe(level)
		end)
		it(
			"D-449 習得した職の得意な能力値（成長の上位2項目）に masteryStatPct が乗る",
			function()
				local s, uid, adv = maxed()
				local def = Party.memberDef(s, adv, 1)
				def.equipment = {} :: any -- 装備とギフトの分を除いて、習得の分だけを見る
				def.giftIds = {}
				local with = Formulas.memberSnapshot(def, master)
				def.mastered = nil
				local without = Formulas.memberSnapshot(def, master)
				-- 戦士の習得は STR と HP
				expect(with.maxHp).toBe(math.floor(adv.baseStats.hp * (1 + K.masteryStatPct)))
				expect(without.maxHp).toBe(adv.baseStats.hp)
				expect(with.atk > without.atk).toBe(true)
				expect(with.agi).toBe(without.agi)
				local _ = uid
			end
		)
		it("D-449 Migration v26：Lv100 の冒険者は今の職を習得したことにする", function()
			local s = Game.newState(master, 1, T0)
			local uid = s.parties[1].slots[1]
			s.adventurers[uid].level = K.levelCapMax
			s.adventurers[uid].mastered = nil
			s.version = 25
			Migration.migrate(s, master)
			expect(s.version).toBe(26)
			expect(s.adventurers[uid].mastered.job_warrior).toBe(true)
			expect(s.adventurers[s.parties[1].slots[2]].mastered).toBe(nil)
		end)
	end)

	describe("上位ジョブ（D-449）", function()
		it("D-449 上位ジョブは同じ系統のレア職を習得していないとなれない", function()
			local s, uid, adv = maxed()
			s.items.itm_potion_job_guardian = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_guardian" }).error).toBe(
				"JOB_NOT_MASTERED"
			)
			adv.mastered.job_knight = true
			local r = exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_guardian" })
			expect(r.ok).toBe(true)
			expect(s.adventurers[uid].jobId).toBe("job_guardian")
			expect(s.items.itm_potion_job_guardian).toBe(0)
		end)
		it("D-449 上位ジョブの伸び方は同じ系統のレア職と同じ。雇用では出ない", function()
			for _, j in master.raw.Jobs do
				if j.isUpper then
					local req = master.jobs[j.requiresMastery]
					expect(req.isRare).toBe(true)
					expect(req.line).toBe(j.line)
					expect(j.growth).toEqual(req.growth)
					expect(j.hireWeight).toBe(0)
				end
			end
		end)
		it(
			"D-449 堕天使の塔は守護騎士・聖者、時空の歪みは暗殺者・大魔導士の指南書を走破で出す",
			function()
				local tower = master.dungeons.gdg_fallen_angel_tower.clearJobManuals
				local rift = master.dungeons.gdg_rift_of_time.clearJobManuals
				expect(tower.jobs).toEqual({ "job_guardian", "job_saint" })
				expect(rift.jobs).toEqual({ "job_assassin", "job_archmage" })
				for _, cm in { tower, rift } do
					expect(cm.chance).toBe(master.dungeons.gdg_cursed_world_tree.clearJobManuals.chance)
					expect(cm.pityMisses).toBe(master.dungeons.gdg_cursed_world_tree.clearJobManuals.pityMisses)
				end
			end
		)
	end)

	describe("特殊能力（D-449）", function()
		local function abilityOf(jobId: string): any
			return master.jobs[jobId].ability
		end
		it("D-449 大詠唱：戦闘の最初の攻撃が mult 倍、ボス・中ボスには bossMult 倍", function()
			local a = abilityOf("job_archmage")
			for _, boss in { false, true } do
				local members = { M({ slot = 1, atk = 20, ability = a }) }
				local r = Combat.run(members, Fixtures.monster({ hp = 100000, atk = 0, boss = boss }), Rng.new(1), K)
				local first, second = r.turns[1].actions[1], r.turns[2].actions[1]
				expect(first.opening).toBe(true)
				expect(second.opening).toBe(nil)
				expect(first.amount).toBe(math.floor(second.amount * (if boss then a.bossMult else a.mult)))
			end
		end)
		it("D-449 一撃：雑魚は一撃で倒せる。ボス・中ボスには効かない", function()
			local sure = { kind = "assassinate", chance = 1 }
			local r = Combat.run(
				{ M({ slot = 1, atk = 1, ability = sure }) },
				Fixtures.monster({ hp = 10 ^ 6 }),
				Rng.new(1),
				K
			)
			expect(r.outcome).toBe("win")
			expect(#r.turns).toBe(1)
			expect(r.turns[1].actions[1].assassinate).toBe(true)
			local b = Combat.run(
				{ M({ slot = 1, atk = 1, ability = sure }) },
				Fixtures.monster({ hp = 10 ^ 6, atk = 0, boss = true }),
				Rng.new(1),
				K
			)
			expect(b.turns[1].actions[1].assassinate).toBe(nil)
		end)
		it(
			"D-449 一撃以外の特殊能力は戦闘の乱数を引かない（暗殺者のいないパーティの結果は変わらない）",
			function()
				local function run(ability: any?): any
					local members =
						{ M({ slot = 1, atk = 3, dex = 50 }), M({ slot = 2, atk = 3, dex = 50, ability = ability }) }
					return Combat.run(members, Fixtures.monster({ hp = 200, atk = 5 }), Rng.new(9), K)
				end
				-- 戦闘では効かない能力（起こす）を持っていても、能力なしと同じ結果
				local a, b = run(nil), run({ kind = "revive", hpRate = 0.3 })
				expect(#a.turns).toBe(#b.turns)
				expect(a.outcome).toBe(b.outcome)
			end
		)
		it(
			"D-449 かばう：仲間が倒れるほどの攻撃を守護騎士が代わりに受け、damageMult 倍にする（戦闘1回に1度）",
			function()
				local a = abilityOf("job_guardian")
				local weak = M({ slot = 1, atk = 0, maxHp = 100 }, 1)
				local guard = M({ slot = 2, atk = 0, maxHp = 1000, aggro = 0.0001, ability = a })
				local r = Combat.run({ weak, guard }, Fixtures.monster({ hp = 10 ^ 6, atk = 40 }), Rng.new(1), K)
				local hit1 = r.turns[1].monster
				expect(hit1.cover).toBe(1)
				expect(hit1.target).toBe(2)
				expect(hit1.amount).toBe(math.max(1, math.floor(Formulas.damage(40, 0, K) * a.damageMult)))
				-- 2回目は守らない（戦闘1回に1度）
				local hit2 = r.turns[2].monster
				expect(hit2.cover).toBe(nil)
				expect(hit2.target).toBe(1)
			end
		)
		it(
			"D-449 起こす：戦闘に勝ったあと、戦闘不能の仲間を1人 hpRate で起こす（探索1回に1度）",
			function()
				local a = abilityOf("job_saint")
				local saint = Fixtures.snap({ uid = "s", slot = 1, atk = 10 ^ 7, maxHp = 1000, ability = a })
				local fallen = Fixtures.snap({ uid = "f", slot = 2, atk = 0, maxHp = 200 })
				local log = Expedition.simulate({
					seed = 3,
					departAt = 0,
					dungeonId = "gdg_azure_tomb",
					members = { saint, fallen },
					layer = { index = 2, startHp = { 1000, 0 }, battleIndex = 2, withTravel = false },
				}, master)
				local revives = 0
				for _, f in log.floors do
					if f.revive then
						revives += 1
						expect(f.revive.by).toBe(1)
						expect(f.revive.target).toBe(2)
						expect(f.revive.hp).toBe(math.floor(200 * a.hpRate))
					end
				end
				expect(revives).toBe(1)
				-- 聖者がいなければ起きない
				local plain = Fixtures.snap({ uid = "s", slot = 1, atk = 10 ^ 7, maxHp = 1000 })
				local log2 = Expedition.simulate({
					seed = 3,
					departAt = 0,
					dungeonId = "gdg_azure_tomb",
					members = { plain, fallen },
					layer = { index = 2, startHp = { 1000, 0 }, battleIndex = 2, withTravel = false },
				}, master)
				for _, f in log2.floors do
					expect(f.revive).toBe(nil)
				end
			end
		)
	end)
end
