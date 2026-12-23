--!strict
local Appearance = require("../src/core/Appearance")
local Game = require("../src/core/Game")
local Hiring = require("../src/core/Hiring")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function ctx()
		return { now = T0, master = master, online = true }
	end

	local function newState(gold: number?)
		local s = Game.newState(master, 1, T0)
		s.gold = gold or 100000
		return s
	end

	local function exec(s: any, cmd: any)
		return Game.execute(s, cmd, ctx())
	end

	local function count(tbl: any): number
		local n = 0
		for _ in tbl do
			n += 1
		end
		return n
	end

	describe("雇用の開始（02章 §3）", function()
		it("Q-006 雇用費を払い、候補が候補枠の数だけ出る", function()
			local s = newState(1000)
			local r = exec(s, { type = "HireStart" })
			expect(r.ok).toBeTruthy()
			expect(s.gold).toBe(1000 - K.hireCost)
			expect(#s.hireSession.candidates).toBe(s.expansions.candidateSlots)
		end)
		it("お金が足りなければ始められない", function()
			local s = newState(K.hireCost - 1)
			expect(exec(s, { type = "HireStart" }).error).toBe("NOT_ENOUGH_GOLD")
		end)
		it("所属枠がいっぱいなら始められない", function()
			local s = newState()
			s.expansions.rosterSize = count(s.adventurers)
			expect(exec(s, { type = "HireStart" }).error).toBe("ROSTER_FULL")
		end)
		it("雇用の途中は二重に始められない", function()
			local s = newState()
			exec(s, { type = "HireStart" })
			expect(exec(s, { type = "HireStart" }).error).toBe("SESSION_EXISTS")
		end)
		it("D-050 / D-042 候補の見た目は性別・職業区分と一致し、レア職は出ない", function()
			local s = newState()
			for _ = 1, 50 do
				s.hireSession = nil
				exec(s, { type = "HireStart" })
				for _, c in s.hireSession.candidates do
					if c.kind == "general" then
						local a = master.appearances[c.appearanceId]
						expect(a.gender).toBe(c.gender)
						expect(a.outfitClass).toBe(master.jobs[c.jobId].outfitClass)
						expect(master.jobs[c.jobId].isRare).toBe(false)
						expect(#c.giftIds).toBe(1)
					end
				end
			end
		end)
	end)

	describe("面接と引き直し（02章 §3、Q-006）", function()
		local function started()
			local s = newState()
			exec(s, { type = "HireStart" })
			-- 一般の候補を選ぶ
			for i, c in s.hireSession.candidates do
				if c.kind == "general" then
					exec(s, { type = "HirePick", candidateIndex = i })
					return s
				end
			end
			error("一般の候補がいない")
		end

		it("Q-006 面接でステータスを抽選する（範囲内）", function()
			local s = started()
			local r = s.hireSession.currentRoll
			for _, k in { "str", "mag", "agi", "dex" } do
				expect(r[k]).toBeBetween(K.hireStatRange[k].min, K.hireStatRange[k].max)
			end
			expect(r.hp).toBeBetween(K.hireStatRange.hp.min, K.hireStatRange.hp.max)
		end)
		it("D-081 ステータスの範囲はギルドの成長に関係なく一定", function()
			local s = started()
			for _, d in master.dungeonList do
				s.clearedDungeons[d.id] = true
			end
			local rng = Rng.new(3)
			local maxStr = 0
			for _ = 1, 2000 do
				maxStr = math.max(maxStr, Hiring.rollStats(rng, master).str)
			end
			expect(maxStr).toBe(K.hireStatRange.str.max)
		end)
		it("面接する候補は1人だけ（選び直せない）", function()
			local s = started()
			expect(exec(s, { type = "HirePick", candidateIndex = 1 }).error).toBe("ALREADY_PICKED")
		end)
		it("Q-006 無料で3回引き直せ、4回目からチケットを消費する", function()
			local s = started()
			for _ = 1, K.hireFreeRerolls do
				expect(exec(s, { type = "HireReroll" }).ok).toBeTruthy()
			end
			expect(exec(s, { type = "HireReroll" }).error).toBe("NO_TICKET")
			s.items.itm_slot_ticket = 2
			expect(exec(s, { type = "HireReroll" }).ok).toBeTruthy()
			expect(s.items.itm_slot_ticket).toBe(1)
		end)
		it("引き直すと直前の結果が prev、新しい結果が cur になる", function()
			local s = started()
			local first = table.clone(s.hireSession.currentRoll)
			exec(s, { type = "HireReroll" })
			expect(s.hireSession.previousRoll).toEqual(first)
		end)
		it("prev を選ぶと前回の結果で雇用される", function()
			local s = started()
			local first = table.clone(s.hireSession.currentRoll)
			exec(s, { type = "HireReroll" })
			local before = count(s.adventurers)
			local r = exec(s, { type = "HireChoose", which = "previous" })
			expect(r.ok).toBeTruthy()
			expect(count(s.adventurers)).toBe(before + 1)
			local adv = s.adventurers[(r.events :: any)[1].uid]
			expect(adv.baseStats).toEqual(first)
			expect(adv.level).toBe(1)
			expect(adv.levelCap).toBe(K.levelCapInitial)
			expect(s.hireSession).toBe(nil)
		end)
		it(
			"D-266 雇った人は職業に合ったコモンの装備3点を付けて来る（倉庫の数は増えない）",
			function()
				local s = started()
				local usedBefore = Inventory.warehouseUsage(s)
				local r = exec(s, { type = "HireChoose", which = "current" })
				local adv = s.adventurers[(r.events :: any)[1].uid]
				local set = master.jobs[adv.jobId].hireEquipment
				for _, slot in { "weapon", "armor", "sub" } do
					local e = s.equipment[adv.equipment[slot]]
					expect(e.baseId).toBe(set[slot])
					expect(e.rarity).toBe(1)
					expect(e.grade).toBe(0)
					expect(e.itemLevel).toBe(1)
					expect(e.equippedBy).toBe(adv.uid)
				end
				expect(Inventory.warehouseUsage(s)).toBe(usedBefore)
			end
		)
		it("D-266 どの職業の初期装備も、その職業が付けられる品", function()
			for id, job in master.jobs do
				for _, baseId in job.hireEquipment do
					expect(Inventory.canEquip(id, baseId, master)).toBe(true)
				end
			end
		end)
		it("引き直す前は prev を選べない", function()
			local s = started()
			expect(exec(s, { type = "HireChoose", which = "previous" }).error).toBe("INVALID_CHOICE")
		end)
		it("やめると雇用費は戻らない", function()
			local s = newState(1000)
			exec(s, { type = "HireStart" })
			exec(s, { type = "HireCancel" })
			expect(s.gold).toBe(1000 - K.hireCost)
			expect(s.hireSession).toBe(nil)
		end)
	end)

	describe("求人票の引き直し（D-310）", function()
		local function names(s: any): string
			local out = {}
			for _, c in s.hireSession.candidates do
				table.insert(out, c.name .. ":" .. c.jobId)
			end
			return table.concat(out, ",")
		end
		it(
			"D-310 D-311 面接の前なら雇用費と同じ額を払って候補を全員引き直せる。面接の無料回数は減らない",
			function()
				local s = newState(3000)
				exec(s, { type = "HireStart" })
				local before = names(s)
				local r = exec(s, { type = "HireRerollCandidates" })
				expect(r.ok).toBe(true)
				expect(s.gold).toBe(3000 - K.hireCost - K.hireCost)
				expect(#s.hireSession.candidates).toBe(s.expansions.candidateSlots)
				expect(names(s) ~= before).toBe(true)
				expect(s.hireSession.freeRerollsLeft).toBe(K.hireFreeRerolls)
				expect(r.events[1].type).toBe("HireCandidatesRerolled")
			end
		)
		it("D-310 ゴールドが足りなければ引き直せず、候補も変わらない", function()
			local s = newState(K.hireCost + K.hireCost - 1)
			exec(s, { type = "HireStart" })
			local before = names(s)
			expect(exec(s, { type = "HireRerollCandidates" }).error).toBe("NOT_ENOUGH_GOLD")
			expect(names(s)).toBe(before)
			expect(s.gold).toBe(K.hireCost - 1)
		end)
		it(
			"D-310 候補を選んだ後（面接）と、雇用を始めていないときは引き直せない",
			function()
				local s = newState(1000)
				expect(exec(s, { type = "HireRerollCandidates" }).error).toBe("NO_SESSION")
				exec(s, { type = "HireStart" })
				exec(s, { type = "HirePick", candidateIndex = 1 })
				expect(exec(s, { type = "HireRerollCandidates" }).error).toBe("ALREADY_PICKED")
			end
		)
	end)

	describe("特別な訪問者（D-055）", function()
		it("ユニークはステータス固定で引き直せない。名前も変えられない", function()
			local m = Fixtures.master(function(d)
				d.Constants.specialVisitorChance = 1
			end)
			local s = Game.newState(m, 1, T0)
			s.gold = 100000
			Game.execute(s, { type = "HireStart" }, { now = T0, master = m, online = true })
			local c = s.hireSession.candidates[1]
			expect(c.kind).toBe("unique")
			Game.execute(s, { type = "HirePick", candidateIndex = 1 }, { now = T0, master = m, online = true })
			expect(s.hireSession.currentRoll).toEqual(m.uniques[c.uniqueId].baseStats)
			local r = Game.execute(s, { type = "HireReroll" }, { now = T0, master = m, online = true })
			expect(r.error).toBe("UNIQUE_FIXED_STATS")
			local r2 = Game.execute(
				s,
				{ type = "HireChoose", which = "current" },
				{ now = T0, master = m, online = true }
			)
			local uid = (r2.events :: any)[1].uid
			expect(s.adventurers[uid].uniqueId).toBe(c.uniqueId)
		end)
		it("同じユニークは候補に重複して出ない", function()
			local m = Fixtures.master(function(d)
				d.Constants.specialVisitorChance = 1
			end)
			local s = Game.newState(m, 2, T0)
			s.gold = 100000
			Game.execute(s, { type = "HireStart" }, { now = T0, master = m, online = true })
			local seen = {}
			for _, c in s.hireSession.candidates do
				if c.kind == "unique" then
					expect(seen[c.uniqueId]).toBe(nil)
					seen[c.uniqueId] = true
				end
			end
		end)
	end)

	describe("見た目と名前（D-050〜D-054）", function()
		it(
			"D-050・D-367 統計: 性別半々、美形12/普通53/ブサイク20/亜人15%（2万回、誤差±1.5%）",
			function()
				local rng = Rng.new(11)
				local g, l = { m = 0, f = 0 }, { bea = 0, nor = 0, ugl = 0, dem = 0 }
				local n = 20000
				for _ = 1, n do
					local a = Appearance.roll(nil, "phy", rng, master)
					g[a.gender] += 1
					l[a.looks] += 1
				end
				expect(g.m / n).toBeCloseTo(0.5, 0.015)
				expect(l.bea / n).toBeCloseTo(0.12, 0.015)
				expect(l.nor / n).toBeCloseTo(0.53, 0.015)
				expect(l.ugl / n).toBeCloseTo(0.20, 0.015)
				expect(l.dem / n).toBeCloseTo(0.15, 0.015)
			end
		)
		it("D-051 性別を固定でき、直前と同じ見た目は出ない", function()
			local rng = Rng.new(12)
			for _ = 1, 2000 do
				local a = Appearance.roll("f", "mag", rng, master, "chr_f_nor_mag_01")
				expect(a.gender).toBe("f")
				expect(a.appearanceId ~= "chr_f_nor_mag_01").toBeTruthy()
			end
		end)
		it("D-054 亜人は亜人用の名前リスト", function()
			local rng = Rng.new(13)
			for _ = 1, 200 do
				local name = Appearance.rollName("m", "dem", rng, master)
				expect(table.find(master.raw.Names.dem, name) ~= nil).toBeTruthy()
			end
		end)
		it("D-260 名前を引くとき、使ってほしくない名前は出ない", function()
			local rng = Rng.new(14)
			local list = master.raw.Names.m
			local taken = {}
			for i = 2, #list do
				taken[list[i]] = true -- 1つ目だけ残す
			end
			for _ = 1, 50 do
				expect(Appearance.rollName("m", "nor", rng, master, taken)).toBe(list[1])
			end
		end)
		it("D-260 同じ回の候補で名前が重ならない", function()
			local s = newState(1000)
			s.expansions.candidateSlots = 3
			for seed = 1, 300 do
				local cs = Hiring.rollCandidates(s, Rng.new(seed), master, T0)
				local seen = {}
				for _, c in cs do
					expect(seen[c.name]).toBe(nil)
					seen[c.name] = true
				end
			end
		end)
		it("D-510 在籍中の人の名前は候補に出ない。候補どうしも重ならない", function()
			local s = newState(1000)
			s.expansions.candidateSlots = 3
			local uid = s.parties[1].slots[1]
			local owned = {}
			for _, key in { "m", "f", "dem" } do
				for i, name in master.raw.Names[key] do
					if i > 6 then -- 6つだけ残す（最初の冒険者が使う分を除いても、候補3人が引ける数）
						local adv = table.clone(s.adventurers[uid])
						adv.name = name
						s.adventurers["test_" .. key .. i] = adv
						owned[name] = true
					end
				end
			end
			for _, adv in s.adventurers do
				owned[adv.name] = true
			end
			for seed = 1, 300 do
				local seen = {}
				for _, c in Hiring.rollCandidates(s, Rng.new(seed), master, T0) do
					expect(owned[c.name]).toBe(nil)
					expect(seen[c.name]).toBe(nil)
					seen[c.name] = true
				end
			end
		end)
		it("D-510 残りの名前がなければ、同じ回の候補とだけ重ねない", function()
			local rng = Rng.new(15)
			local list = master.raw.Names.m
			local owned, taken = {}, {}
			for i, name in list do
				owned[name] = true
				taken[name] = i > 1 or nil
			end
			for _ = 1, 50 do
				expect(Appearance.rollName("m", "nor", rng, master, taken, owned)).toBe(list[1])
			end
		end)
		it("D-510 名前は各80件で、全部のリストを通して重ならない", function()
			local seen = {}
			for _, key in { "m", "f", "dem" } do
				expect(#master.raw.Names[key]).toBe(80)
				for _, name in master.raw.Names[key] do
					expect(seen[name]).toBe(nil)
					seen[name] = true
				end
			end
		end)
	end)

	describe("解雇（Q-020）・名前の変更はない（D-324）", function()
		it("D-324 名前の変更（Rename）はない", function()
			local s = newState()
			local uid = s.parties[1].slots[1]
			local before = s.adventurers[uid].name
			expect(exec(s, { type = "Rename", adventurerUid = uid, name = "x" }).error).toBe("UNKNOWN_COMMAND")
			expect(s.adventurers[uid].name).toBe(before)
		end)
		it("Q-020 解雇すると装備は倉庫へ戻り、パーティの枠が空く", function()
			local s = newState()
			local uid = s.parties[1].slots[2]
			local weapon = s.adventurers[uid].equipment.weapon
			expect(exec(s, { type = "Dismiss", adventurerUid = uid }).ok).toBeTruthy()
			expect(s.adventurers[uid]).toBe(nil)
			expect(s.parties[1].slots[2]).toBe("")
			expect(s.equipment[weapon].equippedBy).toBe(nil)
		end)
		it("Q-020 保護中・探索中は解雇できない", function()
			local s = newState()
			local uid = s.parties[1].slots[1]
			exec(s, { type = "SetLock", uid = uid, locked = true })
			expect(exec(s, { type = "Dismiss", adventurerUid = uid }).error).toBe("ADVENTURER_LOCKED")
			exec(s, { type = "SetLock", uid = uid, locked = false })
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			expect(exec(s, { type = "Dismiss", adventurerUid = uid }).error).toBe("ADVENTURER_ON_EXPEDITION")
		end)
	end)

	describe("D-369 外した見た目", function()
		it("D-369 外した見た目は表になく、抽選にも出ない", function()
			for from, to in K.appearanceReplacements do
				expect(master.appearances[from]).toBe(nil)
				expect(master.appearances[to] ~= nil).toBeTruthy()
			end
			expect(master.appearances["chr_m_ugl_phy_18"]).toBe(nil)
			local rng = Rng.new(369)
			for _ = 1, 3000 do
				local a = Appearance.roll("m", "phy", rng, master, nil)
				expect(a.appearanceId ~= "chr_m_ugl_phy_18").toBeTruthy()
			end
		end)

		it(
			"D-369 v21 → v22：セーブの冒険者・候補・転生の途中に残った ID を同じカテゴリの置き換え先に替える",
			function()
				local s = newState()
				local uid = next(s.adventurers)
				s.adventurers[uid].appearanceId = "chr_m_ugl_phy_18"
				s.adventurers[uid].rebirthPending =
					{ appearance = { originalId = "chr_m_ugl_phy_18", currentId = "chr_m_ugl_phy_18" } }
				s.hireTest =
					{ candidates = { { appearanceId = "chr_m_ugl_phy_18" }, { appearanceId = "chr_m_ugl_phy_17" } } }
				s.version = 21
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				local to = K.appearanceReplacements.chr_m_ugl_phy_18
				expect(s.adventurers[uid].appearanceId).toBe(to)
				expect(s.adventurers[uid].rebirthPending.appearance.originalId).toBe(to)
				expect(s.adventurers[uid].rebirthPending.appearance.currentId).toBe(to)
				expect(s.hireTest.candidates[1].appearanceId).toBe(to)
				expect(s.hireTest.candidates[2].appearanceId).toBe("chr_m_ugl_phy_17") -- ほかの見た目はそのまま
				expect(Appearance.looksOf(to, master)).toBe("ugl")
			end
		)
	end)
end
