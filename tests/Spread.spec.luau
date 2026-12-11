--!strict
-- 転生のばらけ（D-406）と拡張の条件（D-414）
local ExpandInfo = require("../src/client/guild/ExpandInfo")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Requirement = require("../src/core/Requirement")
local Types = require("../src/core/Types")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local T0 = 1000

	local function ctx(now: number, m: any?): any
		return { now = now, master = m or master, online = true }
	end

	local function errorCount(mut: (any) -> ()): number
		local d = Fixtures.clone(Data)
		mut(d)
		local n = 0
		for _, i in MasterData.validate(d) do
			if i.level == "error" then
				n += 1
			end
		end
		return n
	end

	describe("転生のばらけ（D-406）", function()
		it(
			"D-406 必要経験値に職業の倍率を掛ける（0.85〜1.15。上位職は元の職業 +0.05）",
			function()
				for _, j in master.raw.Jobs do
					expect(j.expMult >= 0.85 and j.expMult <= 1.15).toBe(true)
					local want = math.floor(K.expBase * 10 ^ K.expExponent * K.expCycleMult[1] * j.expMult)
					expect(Formulas.expToNext(10, K, 0, Formulas.jobExpMult(j.id, master))).toBe(want)
				end
				local line = {}
				for _, j in master.raw.Jobs do
					line[j.line] = line[j.line] or {}
					table.insert(line[j.line], j)
				end
				for _, js in line do
					if #js == 2 then
						local a, b = js[1], js[2]
						expect(math.abs(math.abs(a.expMult - b.expMult) - 0.05) < 1e-9).toBe(true)
					end
				end
				expect(Formulas.jobExpMult(nil, master)).toBe(1)
				expect(Formulas.expToNext(10, K, 0)).toBe(
					math.floor(K.expBase * 10 ^ K.expExponent * K.expCycleMult[1])
				)
			end
		)
		it(
			"D-406 最初の冒険者のレベルに差（Lv5・3・1）。能力は上がった分だけ職業の平均の伸びを足す",
			function()
				local s = Game.newState(master, 1, T0)
				local levels = {}
				for _, def in master.raw.StarterSet.adventurers do
					for _, a in s.adventurers do
						if a.name == def.name then
							local lv = def.level or 1
							table.insert(levels, a.level)
							expect(a.level).toBe(lv)
							local job = master.jobs[def.jobId]
							for _, k in Types.STAT_KEYS do
								expect(a.baseStats[k]).toBe(def.baseStats[k] + job.growth[k] * (lv - 1))
							end
						end
					end
				end
				table.sort(levels, function(x, y)
					return x > y
				end)
				expect(levels).toEqual({ 5, 3, 1 })
			end
		)
		it("D-406 最初のレベルはレベル上限の初期値までと検証で止める", function()
			expect(errorCount(function(d)
				d.StarterSet.adventurers[1].level = d.Constants.levelCapInitial + 1
			end) > 0).toBe(true)
			expect(errorCount(function(d)
				d.Jobs[1].expMult = nil
			end) > 0).toBe(true)
		end)
	end)

	describe("拡張の条件（D-414）", function()
		it("D-414 条件の種類：初回踏破・踏破の回数の累計・転生の回数の累計", function()
			local s = Game.newState(master, 1, T0)
			expect(s.totals).toEqual({ clears = 0, rebirths = 0 })
			expect(Requirement.met(s, nil)).toBe(true)
			expect(Requirement.met(s, { kind = "cleared", dungeonId = "dng_ruins" })).toBe(false)
			s.clearedDungeons.dng_ruins = true
			expect(Requirement.met(s, { kind = "cleared", dungeonId = "dng_ruins" })).toBe(true)
			local clears = { kind = "clears", count = 3 }
			expect(Requirement.met(s, clears)).toBe(false)
			Requirement.bump(s, "clears", 3)
			expect(Requirement.met(s, clears)).toBe(true)
			local reb = { kind = "rebirths", count = 2 }
			Requirement.bump(s, "rebirths")
			expect({ Requirement.progress(s, reb) }).toEqual({ 1, 2 })
			expect(Requirement.met(s, reb)).toBe(false)
		end)
		it("D-414 踏破して帰るたびに踏破の回数の累計が1増える", function()
			local s = Game.newState(master, 1, T0)
			expect(Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx(T0)).ok).toBe(
				true
			)
			local e = Game.query.expeditionOf(s, 1)
			local clear = e.log.result == "clear"
			Game.advance(s, ctx(e.returnAt))
			expect(s.totals.clears).toBe(if clear then 1 else 0)
		end)
		it(
			"D-414 累計の条件を満たさなければ買えない（REQUIREMENT_NOT_MET）。画面は「あと何回」",
			function()
				local m = Fixtures.master(function(d)
					d.Expansions[1].steps[1].requires = { kind = "clears", count = 5 }
				end)
				local s = Game.newState(m, 1, T0)
				s.gold = 10 ^ 9
				local id = m.raw.Expansions[1].id
				local r = Game.execute(s, { type = "BuyExpansion", expansionId = id }, ctx(T0, m))
				expect(r.error).toBe("REQUIREMENT_NOT_MET")
				s.totals.clears = 3
				local row = ExpandInfo.rows(s, m, { m.raw.Expansions[1].kind })[1]
				expect(row.canBuy).toBe(false)
				expect(row.needLeft).toBe(2)
				expect(row.needClear).toBe(nil)
				expect(ExpandInfo.blockReason(row, m)).toBe(string.format("Clear dungeons %d more times", 2))
				s.totals.clears = 5
				expect(ExpandInfo.rows(s, m, { m.raw.Expansions[1].kind })[1].canBuy).toBe(true)
				expect(Game.execute(s, { type = "BuyExpansion", expansionId = id }, ctx(T0, m)).ok).toBe(true)
			end
		)
		it("D-414 古い requiresClear・知らない種類は検証で止める", function()
			expect(errorCount(function(d)
				d.Expansions[1].steps[1].requiresClear = "dng_ruins"
			end) > 0).toBe(true)
			expect(errorCount(function(d)
				d.Expansions[1].steps[1].requires = { kind = "level", count = 3 }
			end) > 0).toBe(true)
			expect(errorCount(function(d)
				d.Expansions[1].steps[1].requires = { kind = "rebirths", count = 0 }
			end) > 0).toBe(true)
		end)
		it(
			"D-414 v23 → v24：踏破の回数は初回踏破したダンジョンの数から、転生は stats.rebirths から始める",
			function()
				local s = Game.newState(master, 1, T0)
				s.totals = nil
				s.clearedDungeons = { dng_graveyard = true, dng_ruins = true }
				s.stats.rebirths = 4
				s.version = 23
				Migration.migrate(s, master)
				expect(s.totals).toEqual({ clears = 2, rebirths = 4 })
			end
		)
	end)
end
