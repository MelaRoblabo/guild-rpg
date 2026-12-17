--!strict
-- ジョブチェンジ・上位ジョブ（D-449・D-450）：職ごとの上限レベル・習得・上位ジョブの条件・特殊能力
local Combat = require("../src/core/Combat")
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local GreatDungeon = require("../src/core/GreatDungeon")
local Growth = require("../src/core/Growth")
local Migration = require("../src/core/Migration")
local Rebirth = require("../src/core/Rebirth")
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
	-- 1人目（戦士）を、職と転生回数を決めて上限レベルまで上げる
	local function at(jobId: string, rebirthCount: number, level: number?): (any, string, any)
		local s = Game.newState(master, 1, T0)
		local uid = s.parties[1].slots[1]
		local adv = s.adventurers[uid]
		adv.jobId = jobId
		adv.rebirthCount = rebirthCount
		Growth.syncLevelCap(adv, master)
		adv.level = level or adv.levelCap
		Growth.markMastery(adv, master)
		return s, uid, adv
	end

	describe("職ごとの上限レベル（D-450）", function()
		it(
			"D-450 上限レベルは転生の上限と職の上限の小さい方（基本職80・レア職90・上位ジョブ100）",
			function()
				expect(K.jobLevelCap).toEqual({ base = 80, rare = 90, upper = 100 })
				for jobId, cap in { job_warrior = 80, job_knight = 90, job_guardian = 100 } do
					local _, _, adv = at(jobId, 8)
					expect(adv.levelCap).toBe(cap)
					local _, _, early = at(jobId, 2)
					expect(early.levelCap).toBe(K.levelCapInitial + 2 * K.levelCapPerRebirth)
				end
			end
		)
		it(
			"D-450 転職してもレベルは戻らず、上限レベルだけが新しい職の上限になる",
			function()
				local s, uid, adv = at("job_warrior", 8)
				local stats = table.clone(adv.baseStats)
				expect(adv.level).toBe(80)
				s.items.itm_potion_job_knight = 1
				local r = exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" })
				expect(r.ok).toBe(true)
				expect(r.events[1].regrow).toBe(nil)
				adv = s.adventurers[uid]
				expect(adv.level).toBe(80)
				expect(adv.levelCap).toBe(90)
				expect(adv.baseStats).toEqual(stats)
				-- レア職の上限まで育つ
				adv.exp = 10 ^ 12
				Growth.levelUpTo(adv, adv.levelCap, Rng.new(2), master)
				expect(adv.level).toBe(90)
				expect(adv.mastered.job_knight).toBe(true)
			end
		)
		it(
			"D-450 上限の低い職へ転職しても、レベルは下げない（それ以上は育たない）",
			function()
				local s, uid, adv = at("job_knight", 8)
				expect(adv.level).toBe(90)
				s.items.itm_potion_job_warrior = 1
				expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_warrior" }).ok).toBe(true)
				adv = s.adventurers[uid]
				expect(adv.level).toBe(90)
				expect(adv.levelCap).toBe(80)
				expect(#Growth.addExp(adv, 10 ^ 9, Rng.new(1), master)).toBe(0)
			end
		)
		it(
			"D-450 職の上限レベルに届いたら習得（記録だけ）。届く前は習得しない",
			function()
				local _, _, adv = at("job_warrior", 8, 79)
				expect(adv.mastered).toBe(nil)
				adv.exp = 10 ^ 12
				Growth.levelUpTo(adv, adv.levelCap, Rng.new(1), master)
				expect(adv.level).toBe(80)
				expect(adv.mastered.job_warrior).toBe(true)
			end
		)
		it("D-450 職の上限レベルに届いていると、転職するまで転生できない", function()
			-- 転生6回（上限80）で戦士 Lv80：転生しても上限が伸びない
			local s, uid, adv = at("job_warrior", 6)
			expect(adv.level).toBe(80)
			expect(Rebirth.canRebirth(adv, master)).toBe("JOB_LEVEL_CAP")
			-- 転生5回（上限70）なら、転生で上限が80に伸びるのでできる
			local _, _, early = at("job_warrior", 5)
			expect(Rebirth.canRebirth(early, master)).toBe(nil)
			-- ナイトに転職すると転生できる。転生後の上限は90
			s.items.itm_potion_job_knight = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" }).ok).toBe(true)
			adv = s.adventurers[uid]
			expect(adv.levelCap).toBe(80)
			expect(Rebirth.canRebirth(adv, master)).toBe(nil)
			adv.rebirthCount += 1
			Growth.syncLevelCap(adv, master)
			expect(adv.levelCap).toBe(90)
		end)
		it("D-450 転職できないユニーク（固有職）は上限 Lv100", function()
			local uniqueId = nil
			for id, u in master.uniques do
				if u.jobChange == "none" then
					uniqueId = id
					break
				end
			end
			assert(uniqueId, "転職できないユニークがいない")
			local adv = { uniqueId = uniqueId, jobId = master.uniques[uniqueId].jobId, rebirthCount = 8 }
			expect(Growth.jobLevelCap(adv, master)).toBe(K.levelCapMax)
			Growth.syncLevelCap(adv, master)
			expect((adv :: any).levelCap).toBe(K.levelCapMax)
		end)
		it(
			"D-450 Migration v26：上限レベルを職の上限にそろえ、届いている職は習得。レベルは下げない",
			function()
				local s = Game.newState(master, 1, T0)
				local uid = s.parties[1].slots[1]
				local adv = s.adventurers[uid]
				adv.rebirthCount, adv.levelCap, adv.level = 8, K.levelCapMax, K.levelCapMax
				s.version = 25
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT) -- v26 のあとの移行（D-458 の v27）も通る
				expect(adv.level).toBe(K.levelCapMax)
				expect(adv.levelCap).toBe(80)
				expect(adv.mastered.job_warrior).toBe(true)
				expect(s.adventurers[s.parties[1].slots[2]].mastered).toBe(nil)
			end
		)
	end)

	describe("上位ジョブ（D-449）", function()
		it("D-449 上位ジョブは同じ系統のレア職を習得していないとなれない", function()
			local s, uid, adv = at("job_knight", 8, 89)
			s.items.itm_potion_job_guardian = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_guardian" }).error).toBe(
				"JOB_NOT_MASTERED"
			)
			adv.exp = 10 ^ 12
			Growth.levelUpTo(adv, adv.levelCap, Rng.new(1), master) -- ナイトの上限 Lv90 で習得
			expect(adv.mastered.job_knight).toBe(true)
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
			"D-449 起こす：戦闘に勝ったあと、戦闘不能の仲間を1人 hpRate で起こす（探索1回に1度。大型も挑戦1回に1度）",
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
				expect(log.reviveUsedEnd).toBe(true)
				-- 大型ダンジョンでは挑戦1回に1度：前の層で使っていたら、この層では起こさない
				local used = Expedition.simulate({
					seed = 3,
					departAt = 0,
					dungeonId = "gdg_azure_tomb",
					members = { saint, fallen },
					layer = { index = 2, startHp = { 1000, 0 }, battleIndex = 2, withTravel = false, reviveUsed = true },
				}, master)
				for _, f in used.floors do
					expect(f.revive).toBe(nil)
				end
				expect(used.reviveUsedEnd).toBe(true) -- 使った印はそのまま次の層へ
				-- 次の層へ持ち越す（目安の層にも渡す）
				local g = { phase = "camp", layer = 2, hp = { 1000, 0 }, battleIndex = 4, reviveUsed = true }
				expect(GreatDungeon.forecastLayer(g).reviveUsed).toBe(true)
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
