--!strict
-- チュートリアル（D-372〜D-380。叩き案 docs/reports/Tutorial_plot_draft.md §10 の見張りのテスト）
local Expedition = require("../src/core/Expedition")
local Game = require("../src/core/Game")
local Growth = require("../src/core/Growth")
local JobChange = require("../src/core/JobChange")
local Hiring = require("../src/core/Hiring")
local Inventory = require("../src/core/Inventory")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local Tutorial = require("../src/core/Tutorial")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local TU = master.tutorial
	local CAVE = TU.dungeon.id
	local K = master.K

	local function newPlayer(seed: number?): any
		return Game.newState(master, seed or 1, T0, { tutorial = true })
	end
	local function run(s: any, cmd: any, now: number?): any
		return Game.execute(s, cmd, { now = now or T0, master = master, online = true })
	end
	local function advance(s: any, now: number, online: boolean?): { any }
		return Game.advance(s, { now = now, master = master, online = online ~= false })
	end
	local function onlyExpedition(s: any): any
		local found = nil
		for _, e in s.expeditions do
			found = e
		end
		return found
	end
	-- 雇える人を4人目（隊列4番）に入れる。stats は全項目の値、giftIds はギフト
	local function addFourth(s: any, jobId: string, stats: any, giftIds: { string }): string
		local uid = "adv_test4"
		local cand =
			{ name = "Test", gender = "m", appearanceId = "chr_m_nor_phy_01", jobId = jobId, giftIds = giftIds }
		local adv = Hiring.newAdventurer(uid, cand, stats, T0, master)
		s.adventurers[uid] = adv
		for _, slot in Inventory.SLOTS do
			local e = Inventory.newEquipment(
				s,
				{ baseId = master.jobs[jobId].hireEquipment[slot], rarity = 1, grade = 0, itemLevel = 1 }
			)
			Inventory.equip(s, adv, e, master)
		end
		s.parties[1].slots[4] = uid
		return uid
	end
	local function statsAt(which: string): any
		local out = {}
		for key, r in K.hireStatRange do
			out[key] = if which == "min" then r.min else r.max
		end
		return out
	end
	local function hireableJobs(): { string }
		local out = {}
		for _, j in master.raw.Jobs do
			if j.hireWeight > 0 then
				table.insert(out, j.id)
			end
		end
		return out
	end
	local function simulateCave(s: any, attempt: number, seed: number): any
		return Expedition.simulate({
			seed = seed,
			departAt = T0,
			dungeonId = CAVE,
			members = Party.snapshots(s, 1, master),
			bossMult = TU.attempts[math.min(attempt, #TU.attempts)].bossMult,
		}, master)
	end

	describe("D-373 見捨てられた洞窟はダンジョンの一覧に入らない", function()
		it("D-373 洞窟はダンジョンの一覧に入らず、ID では引ける", function()
			for _, d in master.dungeonList do
				expect(d.id ~= CAVE).toBe(true)
			end
			expect(master.dungeons[CAVE] ~= nil).toBe(true)
			expect(#master.dungeonList).toBe(#master.raw.Dungeons)
		end)
		it("D-373 解放の表・新しい状態に洞窟は入らない", function()
			local s = newPlayer()
			expect(s.unlockedDungeons[CAVE]).toBe(nil)
			expect(s.unlockedDungeons.dng_graveyard).toBe(true) -- 古い墓地はセーブ上は開いたまま（D-375）
		end)
		it("D-373 洞窟の片道は俊敏・ギフトにかかわらず固定", function()
			local s = newPlayer()
			addFourth(s, "job_thief", { str = 40, mag = 40, agi = 40, dex = 40, hp = 80 }, { "gift_swift" })
			local log = simulateCave(s, 2, 1)
			expect(log.travelSeconds).toBe(TU.dungeon.travelSeconds)
		end)
		it("D-373 洞窟の偶数階は決まったイベント（宝箱）", function()
			local s = newPlayer()
			for seed = 1, 20 do
				local log = simulateCave(s, 1, seed)
				for _, f in log.floors do
					if f.kind == "event" then
						expect(f.event).toBe(TU.dungeon.floorEvents[f.floor])
					end
				end
			end
		end)
	end)

	describe("D-374 洞窟の結果は回ごとのボスの倍率で確実にする", function()
		it(
			"D-374 1回目は初期の3人では必ず負けるが、ボスまで行き宝箱2個と雇用費に届くゴールドを持ち帰る",
			function()
				local s = newPlayer()
				expect(Party.memberCount(s.parties[1])).toBe(3)
				for seed = 1, 1000 do
					local log = simulateCave(s, 1, seed)
					expect(log.result).toBe("retreat")
					expect(log.reachedFloor).toBe(TU.dungeon.floors)
					expect(#log.rewards.chests >= 2).toBe(true)
					expect(s.gold + log.rewards.gold >= K.hireCost).toBe(true)
				end
			end
		)
		it(
			"D-374 2回目は雇える全職業の能力の最低・最高（ギフトなし）を入れても必ず勝つ",
			function()
				for _, jobId in hireableJobs() do
					for _, which in { "min", "max" } do
						local s = newPlayer()
						addFourth(s, jobId, statsAt(which), {})
						for seed = 1, 300 do
							local log = simulateCave(s, 2, seed)
							if log.result ~= "clear" then
								error(`{jobId} {which} seed {seed} で負けた`)
							end
						end
					end
				end
			end
		)
		it("D-374 2回目は能力が最低の人に一般のギフトを1つずつ付けても必ず勝つ", function()
			for _, jobId in hireableJobs() do
				for _, g in master.giftList do
					local s = newPlayer()
					addFourth(s, jobId, statsAt("min"), { g.id })
					for seed = 1, 30 do
						local log = simulateCave(s, 2, seed)
						if log.result ~= "clear" then
							error(`{jobId} {g.id} seed {seed} で負けた`)
						end
					end
				end
			end
		end)
		it("D-374 3回目以降は最後の行（2回目の強さ）を使う", function()
			local s = newPlayer()
			s.tutorial.attempt = 2
			local n, row = Tutorial.nextAttempt(s, master)
			expect(n).toBe(3)
			expect(row).toBe(TU.attempts[#TU.attempts])
		end)
		it(
			"D-374 ③ 送り出しの目安はその回の強さで出し、結果と合う（1回目 Hard か Hopeless、2回目 Safe）",
			function()
				local s = newPlayer()
				local f1 = Game.query.forecast(s, 1, CAVE, master, T0)
				expect(f1.grade == "hard" or f1.grade == "hopeless").toBe(true)
				s.tutorial.attempt = 1
				for _, jobId in hireableJobs() do
					addFourth(s, jobId, statsAt("min"), {})
					expect(Game.query.forecast(s, 1, CAVE, master, T0).grade).toBe("safe")
				end
			end
		)
	end)

	describe("D-373 ⑤ チュートリアルの冒険は何にも数えない", function()
		it(
			"D-373 2回まわしても、クエスト・初回踏破・踏破の記録・最後の行き先が変わらず、宝箱は古い墓地の山に入る",
			function()
				local s = newPlayer()
				advance(s, T0) -- 今日のクエストを作る
				local questsBefore = Fixtures.clone(s.quests)
				local r1 = run(s, { type = "Dispatch", partyIndex = 1, dungeonId = CAVE })
				expect(r1.ok).toBe(true)
				local e1 = onlyExpedition(s)
				expect(e1.tutorial).toBe(1)
				expect(Expedition.isTutorial(e1)).toBe(true)
				expect(s.tutorial.chapter).toBe(2)
				local ev1 = advance(s, e1.returnAt)
				expect(s.tutorial.chapter).toBe(3)
				expect(s.parties[1].haul.chests.dng_graveyard ~= nil).toBe(true)
				-- 4人目を入れて2回目
				addFourth(s, "job_warrior", statsAt("min"), {})
				s.tutorial.hired = true
				local r2 = run(s, { type = "Dispatch", partyIndex = 1, dungeonId = CAVE }, e1.returnAt)
				expect(r2.ok).toBe(true)
				local e2 = onlyExpedition(s)
				expect(e2.tutorial).toBe(2)
				local ev2 = advance(s, e2.returnAt)
				expect(s.tutorial.cleared).toBe(true)
				expect(s.tutorial.chapter).toBe(8)
				expect(s.clearedDungeons[CAVE]).toBe(nil)
				expect(s.parties[1].lastDungeonId).toBe(nil)
				for _, ev in { ev1, ev2 } do
					for _, x in ev do
						expect(x.type ~= "FirstClear" and x.type ~= "UniqueJoined").toBe(true)
					end
				end
				expect(Fixtures.clone(s.quests)).toEqual(questsBefore)
			end
		)
		it(
			"D-373 自動再派遣は使えない（チュートリアル中）・洞窟は解放の表にないので選べない",
			function()
				local s = newPlayer()
				local r = run(s, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = "dng_graveyard" })
				expect(r.error).toBe("TUTORIAL_ACTIVE")
				local done = Game.newState(master, 1, T0)
				expect(run(done, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = CAVE }).error).toBe(
					"DUNGEON_LOCKED"
				)
			end
		)
	end)

	describe("D-375 チュートリアル中の出発の制限", function()
		it(
			"D-375 ① チュートリアル中は洞窟以外へ出発できず、マップイベントにも出せない",
			function()
				local s = newPlayer()
				expect(run(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }).error).toBe(
					"TUTORIAL_ACTIVE"
				)
				expect(run(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = 1 }).error).toBe("TUTORIAL_ACTIVE")
			end
		)
		it("D-375 ① 2回目は4人そろわないと出発できない", function()
			local s = newPlayer()
			s.tutorial.attempt = 1
			expect(run(s, { type = "Dispatch", partyIndex = 1, dungeonId = CAVE }).error).toBe("NEED_MORE_MEMBERS")
		end)
		it("D-375 ① 済んだら洞窟へは出発できない", function()
			local s = Game.newState(master, 1, T0)
			expect(run(s, { type = "Dispatch", partyIndex = 1, dungeonId = CAVE }).error).toBe("DUNGEON_LOCKED")
		end)
	end)

	describe("D-376 初期の3人とスキップ", function()
		it("D-376 新しいプレイヤーは3人（盗賊・魔法使い・僧侶）から始まる", function()
			local s = newPlayer()
			local jobs = {}
			for _, uid in s.parties[1].slots do
				if uid ~= Party.EMPTY then
					table.insert(jobs, s.adventurers[uid].jobId)
				end
			end
			expect(jobs).toEqual({ "job_thief", "job_mage", "job_priest" })
			expect(s.gold).toBe(master.raw.StarterSet.gold)
			expect(s.tutorial.done).toBe(false)
		end)
		it(
			"D-376 チュートリアルなしで作る状態は、先頭に戦士の Aldo がいて済んだ扱い",
			function()
				local s = Game.newState(master, 1, T0)
				local first = s.adventurers[s.parties[1].slots[1]]
				expect(first.name).toBe(TU.skipReinforcement.name)
				expect(first.jobId).toBe("job_warrior")
				expect(Party.memberCount(s.parties[1])).toBe(4)
				expect(s.tutorial.done).toBe(true)
			end
		)
		it(
			"D-376 ③ 雇う前にスキップしたら Aldo がパーティの先頭に加わり、古い墓地へ出発できる",
			function()
				local s = newPlayer()
				local r = run(s, { type = "TutorialSkip" })
				expect(r.ok).toBe(true)
				expect(s.tutorial.done).toBe(true)
				expect(s.tutorial.skipped).toBe(true)
				local first = s.adventurers[s.parties[1].slots[1]]
				expect(first.name).toBe(TU.skipReinforcement.name)
				expect(Party.memberCount(s.parties[1])).toBe(4)
				expect(run(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }).ok).toBe(true)
			end
		)
		it("D-376 ③ 雇った後にスキップしたら Aldo は加わらない", function()
			local s = newPlayer()
			s.tutorial.hired = true
			local before = 0
			for _ in s.adventurers do
				before += 1
			end
			expect(run(s, { type = "TutorialSkip" }).ok).toBe(true)
			local after = 0
			for _ in s.adventurers do
				after += 1
			end
			expect(after).toBe(before)
			expect(run(s, { type = "TutorialSkip" }).error).toBe("TUTORIAL_DONE")
		end)
		it(
			"D-376 ④ 既存のセーブは移行でチュートリアル済みにし、冒険者の数は変えない",
			function()
				local s = Game.newState(master, 1, T0)
				s.tutorial = nil
				s.version = 22
				local count = 0
				for _ in s.adventurers do
					count += 1
				end
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.tutorial.done).toBe(true)
				local after = 0
				for _ in s.adventurers do
					after += 1
				end
				expect(after).toBe(count)
			end
		)
	end)

	describe("D-372 章の進み", function()
		it(
			"D-372 ⑤ チュートリアル中に雇ったら（面接を経ても訪問者でも同じ窓口）章が進む",
			function()
				local s = newPlayer()
				s.gold = K.hireCost
				expect(run(s, { type = "HireStart" }).ok).toBe(true)
				expect(run(s, { type = "HirePick", candidateIndex = 1 }).ok).toBe(true)
				expect(run(s, { type = "HireChoose", which = "current" }).ok).toBe(true)
				expect(s.tutorial.hired).toBe(true)
				expect(s.tutorial.chapter).toBe(5)
			end
		)
		it(
			"D-435 ① 雇う前のチュートリアル中は雇用をやめられない（雇ったあと・済んだあとはやめられる）",
			function()
				local s = newPlayer()
				s.tutorial.chapter = 5
				s.gold = K.hireCost
				expect(run(s, { type = "HireStart" }).ok).toBe(true)
				local r = run(s, { type = "HireCancel" })
				expect(r.ok).toBe(false)
				expect(r.error).toBe("TUTORIAL_ACTIVE")
				expect(s.hireSession ~= nil).toBe(true)
				s.tutorial.hired = true
				expect(run(s, { type = "HireCancel" }).ok).toBe(true)
				local done = Game.newState(master, 1, T0)
				done.gold = K.hireCost
				expect(run(done, { type = "HireStart" }).ok).toBe(true)
				expect(run(done, { type = "HireCancel" }).ok).toBe(true)
			end
		)
		it(
			"D-435 ② 雇う章で雇用費に届かず雇えないときは、雇用費まで補う（1回だけ・条件の外では補わない）",
			function()
				local s = newPlayer()
				s.tutorial.chapter = 5
				s.gold = 32
				local events = advance(s, T0 + 1)
				expect(s.gold).toBe(K.hireCost)
				local found = nil
				for _, e in events do
					if e.type == "TutorialGoldTopUp" then
						found = e
					end
				end
				expect(found ~= nil and found.gold == K.hireCost - 32).toBe(true)
				expect(#advance(s, T0 + 2)).toBe(0)
				expect(run(s, { type = "HireStart" }).ok).toBe(true) -- これで雇える
				-- 補わない：雇用の途中・雇う章より前・雇ったあと・済んだあと
				for _, case in { "session", "before", "hired", "done" } do
					local x = newPlayer()
					x.tutorial.chapter = 5
					x.gold = 0
					if case == "session" then
						x.gold = K.hireCost
						run(x, { type = "HireStart" })
					elseif case == "before" then
						x.tutorial.chapter = 4
					elseif case == "hired" then
						x.tutorial.hired = true
					else
						x.tutorial.done = true
					end
					local before = x.gold
					advance(x, T0 + 1)
					expect(x.gold).toBe(before)
				end
			end
		)
		it("D-372 画面からの章は戻らず、締めは洞窟を踏破したあとだけ", function()
			local s = newPlayer()
			expect(run(s, { type = "TutorialStep", chapter = 4 }).ok).toBe(true)
			expect(run(s, { type = "TutorialStep", chapter = 1 }).ok).toBe(true)
			expect(s.tutorial.chapter).toBe(4)
			expect(run(s, { type = "TutorialStep", chapter = TU.doneChapter }).error).toBe("NOT_CLEARED")
			s.tutorial.cleared = true
			local r = run(s, { type = "TutorialStep", chapter = TU.doneChapter })
			expect(r.ok).toBe(true)
			expect(s.tutorial.done).toBe(true)
			expect(r.events[1].type).toBe("TutorialDone")
		end)
	end)

	describe("D-385 受付嬢の表情は4つ", function()
		it("D-385 ボスにやられて戻った行と危ない所を選んだ案内は心配の顔", function()
			local faces = {}
			for _, l in master.tutorial.lines do
				faces[l.id] = l.face
			end
			for _, h in master.tutorial.hints do
				faces[h.id] = h.face
			end
			expect(faces.tut_09).toBe("worried")
			expect(faces.hint_05).toBe("worried")
		end)
		it("D-385 決まっていない表情は検証で止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Tutorial.lines[1].face = "angry"
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found
					or (
						string.find(i.path, "lines", 1, true) ~= nil
						and string.find(i.path, ".face", 1, true) ~= nil
						and i.level == "error"
					)
			end
			expect(found).toBe(true)
		end)
	end)

	describe("D-377・D-384 文は7言語", function()
		it("D-384 言語はインドネシア語を足した7つ", function()
			expect(table.concat(master.raw.Tutorial.languages, ",")).toBe("en,es,pt,fr,de,id,ja")
		end)
		it("D-384 インドネシア語の文が欠けると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Tutorial.text.hint_06.id = nil
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found or (i.path == "Tutorial.text.hint_06.id" and i.level == "error")
			end
			expect(found).toBe(true)
		end)
		it(
			"D-377 今のデータは検証を通る（全部の行に7言語の文、英語は12語以内）",
			function()
				local issues = MasterData.validate(master.raw)
				for _, i in issues do
					expect(string.find(i.path, "^Tutorial") == nil).toBe(true)
				end
			end
		)
		it("D-377 文が1言語でも欠けると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Tutorial.text.tut_01.ja = nil
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found or (i.path == "Tutorial.text.tut_01.ja" and i.level == "error")
			end
			expect(found).toBe(true)
		end)
		it("D-264 英語が12語を超えると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Tutorial.text.tut_01.en = "one two three four five six seven eight nine ten eleven twelve thirteen"
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found or (i.path == "Tutorial.text.tut_01.en" and i.level == "error")
			end
			expect(found).toBe(true)
		end)
		it("D-373 洞窟をダンジョンの一覧に入れると止まる", function()
			local raw = Fixtures.clone(master.raw)
			table.insert(raw.Dungeons, Fixtures.clone(raw.Tutorial.dungeon))
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found or (i.path == "Tutorial.dungeon.id" and i.level == "error")
			end
			expect(found).toBe(true)
		end)
	end)

	describe("D-378 割り込みの窓口", function()
		it("D-378 通知の許可はチュートリアルの後に出す", function()
			local s = newPlayer()
			s.stats.firstReturnAt = T0
			expect(Game.query.notifyPromptDue(s)).toBe(nil)
			s.tutorial.done = true
			expect(Game.query.notifyPromptDue(s)).toBe("firstReturn")
		end)
	end)

	describe("D-379 あとの案内", function()
		local function donePlayer(): any
			local s = newPlayer()
			s.tutorial.done = true
			return s
		end
		it("D-379 出し終えた案内は記録し、二度目も成功する", function()
			local s = donePlayer()
			expect(Tutorial.hintSeen(s, "hint_01")).toBe(false)
			expect(run(s, { type = "HintSeen", id = "hint_01" }).ok).toBe(true)
			expect(Tutorial.hintSeen(s, "hint_01")).toBe(true)
			expect(run(s, { type = "HintSeen", id = "hint_01" }).ok).toBe(true)
		end)
		it("D-379 チュートリアル中と、ない案内は断る", function()
			local s = newPlayer()
			expect(run(s, { type = "HintSeen", id = "hint_01" }).error).toBe("TUTORIAL_ACTIVE")
			s.tutorial.done = true
			expect(run(s, { type = "HintSeen", id = "hint_02" }).error).toBe("HINT_NOT_FOUND")
			expect(run(s, { type = "HintSeen", id = "hint_04" }).error).toBe("HINT_NOT_FOUND") -- D-455 で廃止
		end)
		it(
			"D-383 Lv の上限の案内は転生の案内にまとめた（levelCapReached の行はない）",
			function()
				for _, h in TU.hints do
					expect(h.trigger == "levelCapReached").toBe(false)
				end
			end
		)
		it("D-383 2つ目のパーティ枠は、条件のダンジョンを踏破し値段に届いたら", function()
			local s = donePlayer()
			local step = master.expansions.exp_party.steps[1]
			s.gold = step.gold
			expect(Tutorial.stateTriggers(s, master).partySlotAvailable).toBe(nil)
			s.clearedDungeons[step.requires.dungeonId] = true
			expect(Tutorial.stateTriggers(s, master).partySlotAvailable).toBe(true)
			s.gold = step.gold - 1
			expect(Tutorial.stateTriggers(s, master).partySlotAvailable).toBe(nil)
			s.gold = step.gold
			s.expansions.partySlots = 2
			expect(Tutorial.stateTriggers(s, master).partySlotAvailable).toBe(nil)
		end)
		it("D-383 転生の案内は Lv の上限に届いた人がいたら", function()
			local s = donePlayer()
			expect(Tutorial.stateTriggers(s, master).rebirthReady).toBe(nil)
			local uid = s.parties[1].slots[1]
			s.adventurers[uid].level = s.adventurers[uid].levelCap
			expect(Tutorial.stateTriggers(s, master).rebirthReady).toBe(true)
		end)
		it("D-383 倉庫の案内は使用が hintWarehouseRatio 以上で", function()
			local s = donePlayer()
			local base = Inventory.warehouseUsage(s)
			local size = base + 10
			s.expansions.warehouseSize = size
			local need = math.ceil(size * TU.hintWarehouseRatio) - base
			for _ = 1, need - 1 do
				Inventory.newEquipment(s, { baseId = "eq_wpn_sword", rarity = 1, grade = 0, itemLevel = 1 })
			end
			expect(Tutorial.stateTriggers(s, master).warehouseNearlyFull).toBe(nil)
			Inventory.newEquipment(s, { baseId = "eq_wpn_sword", rarity = 1, grade = 0, itemLevel = 1 })
			expect(Tutorial.stateTriggers(s, master).warehouseNearlyFull).toBe(true)
		end)
	end)

	describe("D-455 途中から出てくる物の案内", function()
		local function donePlayer(): any
			local s = newPlayer()
			s.tutorial.done = true
			return s
		end
		local function firstAdv(s: any): any
			return s.adventurers[s.parties[1].slots[1]]
		end
		it(
			"D-455 種類を問わないマップイベントの案内（hint_04）はなく、レイドとレアダンジョンに分けた",
			function()
				local triggers = {}
				for _, h in TU.hints do
					expect(h.id == "hint_04").toBe(false)
					triggers[h.trigger] = h.id
				end
				expect(triggers.mapEventAppeared).toBe(nil)
				expect(triggers.raidAppeared).toBe("hint_14")
				expect(triggers.rareDungeonAppeared).toBe("hint_15")
			end
		)
		it(
			"D-484 鍛冶屋の案内は、初めて現れたときと、鍛冶の面を初めて開いたとき",
			function()
				local triggers = {}
				for _, h in TU.hints do
					triggers[h.trigger] = h.id
				end
				expect(triggers.smithAppeared).toBe("hint_17")
				expect(triggers.smithOpened).toBe("hint_18")
			end
		)
		it("D-455 大型ダンジョンの案内は3行を会話の枠で続けて出す", function()
			for _, h in TU.hints do
				if h.trigger == "greatDungeonUnlocked" then
					expect(h.id).toBe("hint_07")
					expect(#h.talk).toBe(2)
					expect(h.talk[1].id).toBe("hint_08")
					expect(h.talk[2].id).toBe("hint_09")
				else
					expect(h.talk).toBe(nil)
				end
			end
		end)
		it("D-455 続けて出す行の文が欠けると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Tutorial.text.hint_09.ja = nil
			local found = false
			for _, i in MasterData.validate(raw) do
				found = found or (i.path == "Tutorial.text.hint_09.ja" and i.level == "error")
			end
			expect(found).toBe(true)
		end)
		it("D-455 大型ダンジョンが1つでも開いたら", function()
			local s = donePlayer()
			expect(Tutorial.stateTriggers(s, master).greatDungeonUnlocked).toBe(nil)
			s.unlockedDungeons[master.greatDungeonList[1].id] = true
			expect(Tutorial.stateTriggers(s, master).greatDungeonUnlocked).toBe(true)
		end)
		it(
			"D-455 職業の上限レベルで転生できない人がいたら（転生できる人は転生の案内）",
			function()
				local s = donePlayer()
				local adv = firstAdv(s)
				local jobCap = Growth.jobLevelCap(adv, master)
				local n = 0
				while Growth.rebirthLevelCap(n, K) < jobCap do
					n += 1
				end
				adv.rebirthCount = n
				Growth.syncLevelCap(adv, master)
				adv.level = adv.levelCap
				local tr = Tutorial.stateTriggers(s, master)
				expect(tr.jobLevelCapReached).toBe(true)
				expect(tr.rebirthReady).toBe(nil)
				adv.rebirthCount = 0
				Growth.syncLevelCap(adv, master)
				adv.level = adv.levelCap
				tr = Tutorial.stateTriggers(s, master)
				expect(tr.jobLevelCapReached).toBe(nil)
				expect(tr.rebirthReady).toBe(true)
			end
		)
		it("D-455 指南書とロケットは1つでも持ったら", function()
			local s = donePlayer()
			local tr = Tutorial.stateTriggers(s, master)
			expect(tr.jobManualObtained).toBe(nil)
			expect(tr.locketObtained).toBe(nil)
			s.items["itm_potion_job_warrior"] = 1
			s.items["itm_potion_appearance_keep"] = 1
			tr = Tutorial.stateTriggers(s, master)
			expect(tr.jobManualObtained).toBe(true)
			expect(tr.locketObtained).toBe(true)
			s.items["itm_potion_job_warrior"] = 0
			expect(Tutorial.stateTriggers(s, master).jobManualObtained).toBe(nil)
		end)
		it("D-455 上位ジョブは、習得済みでその指南書を持っているときだけ", function()
			local s = donePlayer()
			local upper = master.jobs.job_guardian
			local potion = JobChange.potionId("job_guardian")
			s.items[potion] = 1
			expect(Tutorial.stateTriggers(s, master).upperJobAvailable).toBe(nil) -- 誰も習得していない
			local adv = firstAdv(s)
			adv.mastered = adv.mastered or {}
			adv.mastered[upper.requiresMastery] = true
			expect(Tutorial.stateTriggers(s, master).upperJobAvailable).toBe(true)
			s.items[potion] = 0
			expect(Tutorial.stateTriggers(s, master).upperJobAvailable).toBe(nil) -- 指南書がない
		end)
	end)
	describe("D-481 チュートリアルの求人には美形を1人入れる", function()
		local Appearance = require("../src/core/Appearance")
		local Rng = require("../src/core/Rng")
		local function beaCount(cands: { any }): number
			local n = 0
			for _, c in cands do
				if Appearance.looksOf(c.appearanceId, master) == K.tutorialHireLooks then
					n += 1
				end
			end
			return n
		end
		it(
			"D-481 チュートリアル中は、どの種でも候補に美形が1人以上いる。名前は重ならない",
			function()
				for seed = 1, 200 do
					local s = newPlayer(seed)
					local cands = Hiring.rollCandidates(s, Rng.new(seed), master, T0)
					expect(beaCount(cands) >= 1).toBe(true)
					local names = {}
					for _, c in cands do
						expect(names[c.name]).toBe(nil)
						names[c.name] = true
						local a = master.appearances[c.appearanceId] or nil
						if c.kind == "general" and a then
							expect(a.gender).toBe(c.gender)
							expect(a.outfitClass).toBe(master.jobs[c.jobId].outfitClass)
						end
					end
				end
			end
		)
		it(
			"D-481 チュートリアルが済んだ後は、美形を足さない（ふつうの割合のまま）",
			function()
				local without = 0
				for seed = 1, 200 do
					local s = Game.newState(master, seed, T0)
					if beaCount(Hiring.rollCandidates(s, Rng.new(seed), master, T0)) == 0 then
						without += 1
					end
				end
				expect(without > 0).toBe(true)
			end
		)
		it("D-481 雇用の開始（HireStart）でも、チュートリアル中は美形が1人以上", function()
			for seed = 1, 30 do
				local s = newPlayer(seed)
				s.gold = 10_000
				local r = run(s, { type = "HireStart" })
				expect(r.ok).toBe(true)
				expect(beaCount(s.hireSession.candidates) >= 1).toBe(true)
			end
		end)
	end)
end
