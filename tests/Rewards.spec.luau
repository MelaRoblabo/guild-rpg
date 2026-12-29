--!strict
-- 報酬（M7b-4 前半）：受け取り箱（D-164, D-176）、特別な宝箱（D-166, D-171, D-185）、クエスト（D-153, D-179）、
-- ログインボーナス（D-155, D-169）、プレイ時間（D-154）、セーブの移行 v7 → 8
local serde = require("@lune/serde")

local Calendar = require("../src/core/Calendar")
local Chest = require("../src/core/Chest")
local CommandText = require("../src/core/CommandText")
local Game = require("../src/core/Game")
local Hiring = require("../src/core/Hiring")
local Inbox = require("../src/core/Inbox")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Protocol = require("../src/core/Protocol")
local Quest = require("../src/core/Quest")
local Rng = require("../src/core/Rng")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC（木曜）
local DAY = 86400

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	-- 宝箱1つ＝装備1つ（D-479）：報酬の表の1箱は、格ごとの数（dropCountByRank）の箱で届く
	local drop = master.raw.LootTables.chest.dropCountByRank
	-- 山の箱が、報酬の表の何箱分か（各ランクの数は格ごとの数で割り切れる）
	local function oldBoxes(s: any, pileKey: string): number
		local n = 0
		for rank, c in s.chests[pileKey] or {} do
			expect(c % drop[rank]).toBe(0)
			n += c // drop[rank]
		end
		return n
	end
	local K = master.K
	local function pileTotal(s: any, pileKey: string): number
		local n = 0
		for _, c in s.chests[pileKey] or {} do
			n += c
		end
		return n
	end

	local function ctx(now: number, online: boolean?, m: any?)
		return { now = now, master = m or master, online = if online == nil then true else online }
	end
	local function exec(s: any, cmd: any, now: number?, m: any?): any
		return Game.execute(s, cmd, ctx(now or T0, true, m))
	end
	local function newState(seed: number?, m: any?)
		return Game.newState(m or master, seed or 1, T0)
	end
	local function rngOf(seed: number): () -> Rng.Rng
		return function()
			return Rng.new(seed)
		end
	end
	local function eventsOf(events: { any }, typ: string): { any }
		local out = {}
		for _, e in events do
			if e.type == typ then
				table.insert(out, e)
			end
		end
		return out
	end
	local function errorsOf(m: (any) -> ()): string
		local d = Fixtures.clone(Data)
		m(d)
		local lines = {}
		for _, i in MasterData.validate(d) do
			if i.level == "error" then
				table.insert(lines, i.path .. " " .. i.message)
			end
		end
		return table.concat(lines, "\n")
	end
	-- ログイン用のユニーク（acquire = "login"）を足したマスターデータ。中身は未決（Q-025）なのでテストだけで作る
	local function masterWithLoginUniques(n: number): any
		return Fixtures.master(function(d)
			-- 本番のログイン用のユニーク（D-334）は外し、テスト用だけにする
			for i = #d.Uniques, 1, -1 do
				if d.Uniques[i].acquire == "login" then
					d.Images.uniques[d.Uniques[i].appearanceId] = nil
					table.remove(d.Uniques, i)
				end
			end
			for i = 1, n do
				table.insert(d.Uniques, {
					id = `uni_test_login_{i}`,
					name = `Login {i}`,
					gender = "f",
					appearanceId = `uni_test_login_{i}`,
					jobId = "job_mage",
					baseStats = { str = 6, mag = 20, agi = 14, dex = 14, hp = 50 },
					giftIds = { "gift_lucky" },
					acquire = "login",
					loginOrder = i,
					jobChange = "line",
				})
			end
		end)
	end
	local function rosterCount(s: any): number
		local n = 0
		for _ in s.adventurers do
			n += 1
		end
		return n
	end
	local function fillRoster(s: any, m: any)
		while rosterCount(s) < s.expansions.rosterSize do
			local uid = `adv_{s.nextUid}`
			s.nextUid += 1
			s.adventurers[uid] = Hiring.newAdventurer(uid, {
				name = "x",
				gender = "m",
				appearanceId = "chr_m_nor_phy_01",
				jobId = "job_warrior",
				giftIds = {},
			}, { str = 1, mag = 1, agi = 1, dex = 1, hp = 20 }, T0, m)
		end
	end

	describe("受け取り箱（D-164, D-176）", function()
		it(
			"D-164 ゴールド・アイテム・宝箱をまとめて受け取る。宝箱は宝箱の山へ入る",
			function()
				local s = newState()
				-- ゴールドは係数（D-190）：まだどこも踏破していないので古い墓地の基準 × 1
				expect(master.dungeons.dng_graveyard.rewardGoldBase).toBe(100)
				Inbox.push(s, "quest", T0, {
					goldMult = 1,
					items = { itm_slot_ticket = 2 },
					chests = { { pileKey = "special:quest", rank = 2, count = 3 } },
				}, rngOf(1), master)
				Inbox.push(
					s,
					"playtime",
					T0,
					{ chests = { { pileKey = "special:playtime", count = 4 } } },
					rngOf(2),
					master
				)
				expect(#s.inbox).toBe(2)
				local gold0 = s.gold
				local r = exec(s, { type = "ClaimInbox" })
				expect(r.ok).toBeTruthy()
				expect(s.gold).toBe(gold0 + 100)
				expect(s.items.itm_slot_ticket).toBe(2)
				expect(Chest.count(s, "special:quest", 2)).toBe(3 * drop[2])
				expect(oldBoxes(s, "special:playtime")).toBe(4)
				expect(#s.inbox).toBe(0)
				local ev = r.events[1]
				expect(ev.type).toBe("InboxClaimed")
				expect(ev.gold).toBe(100)
				expect(ev.chests).toEqual({
					{ pileKey = "special:quest", count = 3 * drop[2] },
					{ pileKey = "special:playtime", count = Chest.pileTotal(s, "special:playtime") },
				})
				expect(ev.remaining).toBe(0)
			end
		)
		it("D-164 空の受け取り箱は INBOX_EMPTY（状態は変えない）", function()
			local s = newState()
			local before = Game._deepClone(s)
			expect(exec(s, { type = "ClaimInbox" }).error).toBe("INBOX_EMPTY")
			expect(s).toEqual(before)
		end)
		it(
			"D-166 rank を省いた宝箱は届いたときに表でランクを決め、山×ランクでまとめる",
			function()
				local s = newState()
				local e = Inbox.push(
					s,
					"quest",
					T0,
					{ chests = { { pileKey = "special:quest", count = 50 } } },
					rngOf(7),
					master
				)
				local total = 0
				local prev = 0
				for _, c in e.rewards.chests do
					expect(c.pileKey).toBe("special:quest")
					expect(c.rank > prev).toBeTruthy() -- ランクの低い順・重複なし
					expect(master.specialChests["special:quest"].rarityWeights[c.rank] > 0).toBeTruthy()
					prev = c.rank
					expect(c.count % drop[c.rank]).toBe(0)
					total += c.count // drop[c.rank]
				end
				expect(total).toBe(50)
				-- 同じ乱数なら同じ結果
				local s2 = newState()
				local e2 = Inbox.push(
					s2,
					"quest",
					T0,
					{ chests = { { pileKey = "special:quest", count = 50 } } },
					rngOf(7),
					master
				)
				expect(e2.rewards.chests).toEqual(e.rewards.chests)
			end
		)
		it(
			"D-356 宝箱の行に rarityWeights があれば、その行だけその表でランクを引く",
			function()
				local s = newState()
				local e = Inbox.push(
					s,
					"playtime",
					T0,
					{ chests = { { pileKey = "special:playtime", count = 60, rarityWeights = { 0, 0, 1, 1 } } } },
					rngOf(3),
					master
				)
				local total = 0
				for _, c in e.rewards.chests do
					expect(c.rank == 3 or c.rank == 4).toBe(true)
					expect(c.count % drop[c.rank]).toBe(0)
					total += c.count // drop[c.rank]
				end
				expect(total).toBe(60)
				-- 本番データ：後の段ほど一番出やすいレアリティが上がる（10分 < 30分 < 1時間 < 2時間）
				local modes = {}
				for _, step in master.playtimeRewards do
					for _, c in step.rewards.chests or {} do
						local best, bw = 0, -1
						for rank, w in c.rarityWeights or {} do
							if w > bw then
								best, bw = rank, w
							end
						end
						table.insert(modes, best)
					end
				end
				for i = 2, #modes do
					expect(modes[i] > modes[i - 1]).toBe(true)
				end
			end
		)
		it(
			"D-176 所属枠がいっぱいのユニークは受け取り箱に残し、ほかは受け取る。期限はない",
			function()
				local m = masterWithLoginUniques(1)
				local s = newState(1, m)
				Inbox.push(s, "login", T0, { goldMult = 0.5 }, rngOf(1), m, "uni_test_login_1") -- 100 × 0.5（D-190）
				fillRoster(s, m)
				local gold0 = s.gold
				local r = exec(s, { type = "ClaimInbox" }, T0, m)
				expect(r.ok).toBeTruthy()
				expect(s.gold).toBe(gold0 + 50)
				expect(#s.inbox).toBe(1)
				expect(s.inbox[1].rewards).toEqual({ uniqueId = "uni_test_login_1" })
				expect(r.events[1].blocked).toBe("ROSTER_FULL")
				expect(r.events[1].remaining).toBe(1)
				-- 何日たっても残る。枠が空けば受け取れる
				Game.advance(s, ctx(T0 + 30 * DAY, true, m))
				local found = false
				for _, e in s.inbox do
					found = found or e.rewards.uniqueId == "uni_test_login_1"
				end
				expect(found).toBeTruthy()
				s.expansions.rosterSize += 1
				local r2 = exec(s, { type = "ClaimInbox" }, T0 + 30 * DAY, m)
				expect(r2.ok).toBeTruthy()
				local joined = eventsOf(r2.events, "UniqueJoined")
				expect(#joined).toBe(1)
				expect(s.adventurers[joined[1].uid].uniqueId).toBe("uni_test_login_1")
				for _, e in s.inbox do
					expect(e.rewards.uniqueId).toBe(nil)
				end
			end
		)
		it("D-087 受け取り箱の要約・Protocol の要約に宝箱のランクを出さない", function()
			local s = newState()
			Inbox.push(
				s,
				"quest",
				T0,
				{ chests = { { pileKey = "special:quest", rank = 3, count = 2 } } },
				rngOf(1),
				master
			)
			local sum = Game.query.inbox(s)
			expect(sum[1].chests).toEqual({ { pileKey = "special:quest", count = 2 * drop[3] } })
			local v = Protocol.view(s, master)
			expect(string.find(serde.encode("json", v.inbox), "rank", 1, true)).toBe(nil)
			expect(Protocol.validateCommand({ type = "ClaimInbox" })).toBe(true)
			expect(CommandText.parse("claim")).toEqual({ type = "ClaimInbox" })
		end)
	end)

	describe("特別な宝箱（D-166, D-171, D-185）", function()
		it(
			"D-166 D-317 D-363 special:quest・login・playtime・raid の山を開けられる。演出は表の線でなく門と段で決まる",
			function()
				for _, key in { "special:quest", "special:login", "special:playtime", "special:raid" } do
					local s = newState()
					s.settings.autoSell.enabled = false
					Chest.add(s, key, 3, 1)
					Chest.add(s, key, 2, 1)
					local r = exec(s, { type = "OpenChests", pileKey = key })
					expect(r.ok).toBeTruthy()
					local ev = r.events[1]
					expect(ev.opened).toBe(2)
					expect(#ev.special + #ev.normal).toBe(2)
					for _, x in ev.special do
						expect(x.fxLevel >= 2).toBeTruthy() -- 小以上（D-363：1 は一覧の段）
					end
					for _, x in ev.normal do
						expect(x.fxLevel <= 1).toBeTruthy() -- 演出なしか一覧の段（D-363）
					end
					expect(ev.remaining).toBe(0)
				end
			end
		)
		it(
			"D-171 中身のアイテムレベルは開けたときに踏破している一番深いダンジョンの tier",
			function()
				local function openLevel(cleared: { string }): number
					local s = newState()
					s.settings.autoSell.enabled = false
					for _, id in cleared do
						s.clearedDungeons[id] = true
					end
					Chest.add(s, "special:quest", 1, 1)
					local r = exec(s, { type = "OpenChests", pileKey = "special:quest" })
					local x = r.events[1].normal[1] or r.events[1].special[1]
					return s.equipment[x.equipmentUids[1]].itemLevel
				end
				expect(openLevel({ "dng_graveyard" })).toBe(master.dungeons.dng_graveyard.tier)
				expect(openLevel({ "dng_graveyard", "dng_ruins", "dng_tower" })).toBe(master.dungeons.dng_tower.tier)
				-- 並びに関係なく tier の最大
				expect(openLevel({ "dng_tower", "dng_graveyard" })).toBe(master.dungeons.dng_tower.tier)
				-- まだどこも踏破していなければダンジョンの並びの先頭＝古い墓地（D-187）
				expect(openLevel({})).toBe(master.dungeonList[1].tier)
				-- 山は数だけを保存するので、届いた後に深く踏破すれば深い方で決まる
				local s = newState()
				s.settings.autoSell.enabled = false
				s.clearedDungeons.dng_graveyard = true
				Chest.add(s, "special:login", 1, 2)
				exec(s, { type = "OpenChests", pileKey = "special:login", count = 1 })
				s.clearedDungeons.dng_castle = true
				local r = exec(s, { type = "OpenChests", pileKey = "special:login", count = 1 })
				local x = r.events[1].normal[1] or r.events[1].special[1]
				expect(s.equipment[x.equipmentUids[1]].itemLevel).toBe(master.dungeons.dng_castle.tier)
			end
		)
		it(
			"D-171 D-185 レアダンジョンの山は相当するダンジョンの表とアイテムレベルで開ける",
			function()
				local s = newState()
				s.settings.autoSell.enabled = false
				Chest.add(s, "special:rare:dng_tower", 2, 1)
				Chest.add(s, "special:rare:dng_tower", 1, 1)
				local r = exec(s, { type = "OpenChests", pileKey = "special:rare:dng_tower" })
				expect(r.ok).toBeTruthy()
				local ev = r.events[1]
				expect(ev.opened).toBe(2)
				for _, list in { ev.normal, ev.special } do
					for _, x in list do
						for _, uid in x.equipmentUids do
							expect(s.equipment[uid].itemLevel).toBe(master.dungeons.dng_tower.tier)
						end
					end
				end
				expect(exec(s, { type = "OpenChests", pileKey = "special:rare:dng_nope" }).error).toBe("PILE_NOT_FOUND")
			end
		)
		it(
			"D-171 レアダンジョンの行は表を持たない（相当するダンジョンの表を使う）",
			function()
				expect(errorsOf(function(_d) end)).toBe("")
				local e3 = errorsOf(function(d)
					d.SpecialChests[1].rarityWeights = { 1 }
				end)
				expect(string.find(e3, "SpecialChests[1].rarityWeights", 1, true) ~= nil).toBeTruthy()
			end
		)
		it(
			"D-166 報酬の宝箱は表を持つ特別な宝箱の山だけ。売却用アイテムは報酬にしない",
			function()
				local e = errorsOf(function(d)
					d.Quests[1].rewards = { chests = { { pileKey = "dng_graveyard", count = 1 } } }
				end)
				expect(string.find(e, "Quests[1].rewards.chests[1].pileKey", 1, true) ~= nil).toBeTruthy()
				local e2 = errorsOf(function(d)
					d.LoginBonus.days[1] = { items = { itm_bone_fragment = 1 } }
				end)
				expect(string.find(e2, "LoginBonus.days[1].items", 1, true) ~= nil).toBeTruthy()
			end
		)
	end)

	describe("クエスト（D-153, D-179）", function()
		local function today(s: any)
			Game.advance(s, ctx(T0))
		end
		it(
			"D-153 D-434 デイリー3つ・ウィークリーは questWeeklyCount 個。重複なし、量は amountPerParty × パーティ数か amount",
			function()
				local s = newState()
				s.expansions.partySlots = 3
				today(s)
				expect(#s.quests.daily.entries).toBe(K.questDailyCount)
				expect(#s.quests.weekly.entries).toBe(K.questWeeklyCount)
				expect(s.quests.daily.dayIndex).toBe(Calendar.dayIndex(T0))
				expect(s.quests.weekly.weekIndex).toBe(Calendar.weekIndex(T0))
				for _, period in { "daily", "weekly" } do
					local seen = {}
					for _, e in s.quests[period].entries do
						local row = master.quests[e.questId]
						expect(row.period).toBe(period)
						expect(seen[e.questId]).toBe(nil)
						seen[e.questId] = true
						if row.kind == "dailyBonusDays" then
							-- 木曜（T0）は週の残りが4日（D-434 ②）
							expect(e.target).toBe(math.min(row.amount, 4))
						elseif row.amount then
							expect(e.target).toBe(row.amount)
						else
							expect(e.target).toBe(row.amountPerParty * 3)
						end
						expect(e.progress).toBe(0)
						expect(e.done).toBe(false)
					end
				end
			end
		)
		it("D-153 転生のお題はウィークリーだけ（検証）", function()
			for seed = 1, 40 do
				for _, e in Quest.draw({ seed = seed, expansions = { partySlots = 1 } }, "daily", 100 + seed, master) do
					expect(master.quests[e.questId].kind ~= "rebirths").toBeTruthy()
				end
			end
			local err = errorsOf(function(d)
				d.Quests[1].kind = "rebirths"
			end)
			expect(string.find(err, "Quests[1].kind", 1, true) ~= nil).toBeTruthy()
		end)
		it(
			"D-153 お題は calendarSeed・日の番号・プレイヤーで決まる（同じ日・同じ人は同じ）",
			function()
				local a = Quest.draw({ seed = 11, expansions = { partySlots = 1 } }, "daily", 500, master)
				local b = Quest.draw({ seed = 11, expansions = { partySlots = 1 } }, "daily", 500, master)
				expect(a).toEqual(b)
				-- 日・人・calendarSeed のどれかが違えば変わりうる
				local function differs(f: (number) -> { any }): boolean
					local first = f(1)
					for i = 2, 40 do
						if not Protocol.deepEqual(f(i), first) then
							return true
						end
					end
					return false
				end
				expect(differs(function(i)
					return Quest.draw({ seed = 11, expansions = { partySlots = 1 } }, "daily", 500 + i, master)
				end)).toBeTruthy()
				expect(differs(function(i)
					return Quest.draw({ seed = i, expansions = { partySlots = 1 } }, "daily", 500, master)
				end)).toBeTruthy()
				expect(differs(function(i)
					local m = Fixtures.master(function(d)
						d.Constants.calendarSeed = i
					end)
					return Quest.draw({ seed = 11, expansions = { partySlots = 1 } }, "daily", 500, m)
				end)).toBeTruthy()
				-- 乱数の回数（rngCounter）は使わない
				local s = newState()
				local counter = s.rngCounter
				Quest.refresh(s, T0, master)
				expect(s.rngCounter).toBe(counter)
			end
		)
		it(
			"D-153 日が変わったら入れ替え、同じ日は引き直さない。ウィークリーは週（月曜）まで続く",
			function()
				local s = newState()
				today(s)
				s.quests.daily.entries[1].progress = 1
				local weekly = Fixtures.clone(s.quests.weekly)
				Game.advance(s, ctx(T0 + 3600))
				expect(s.quests.daily.entries[1].progress).toBe(1) -- 同じ日は変わらない
				Game.advance(s, ctx(T0 + DAY))
				expect(s.quests.daily.dayIndex).toBe(Calendar.dayIndex(T0 + DAY))
				for _, e in s.quests.daily.entries do
					expect(e.progress).toBe(0)
				end
				expect(s.quests.weekly).toEqual(weekly) -- 木曜 → 金曜は同じ週
				Game.advance(s, ctx(T0 + 4 * DAY)) -- 2026-01-05 月曜
				expect(s.quests.weekly.weekIndex).toBe(weekly.weekIndex + 1)
			end
		)
		it(
			"D-179 探索の回数はオンライン中の出発で数える（Dispatch と自動再派遣）。留守番は数えない（D-161）",
			function()
				local s = newState()
				today(s)
				s.quests.daily.entries =
					{ { questId = "qst_daily_expeditions", target = 100, progress = 0, done = false } }
				s.quests.weekly.entries = {}
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				expect(s.quests.daily.entries[1].progress).toBe(1)
				exec(s, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = "dng_graveyard" })
				local e = Game.query.expeditionOf(s, 1)
				Game.advance(s, ctx(e.returnAt))
				expect(s.quests.daily.entries[1].progress).toBe(2) -- 自動再派遣の出発
				-- ログアウト中の留守番
				s.lastSavedAt = e.returnAt
				local before = s.quests.daily.entries[1].progress
				local events = Game.advance(s, ctx(e.returnAt + 3 * 3600, false))
				expect(#eventsOf(events, "AutoDispatched") > 0).toBeTruthy()
				expect(s.quests.daily.entries[1].progress).toBe(before)
			end
		)
		it("D-153 宝箱を開けた数・雇用・トレーニング・踏破・転生を数える", function()
			local s = newState()
			today(s)
			s.gold = 10 ^ 9
			s.quests.daily.entries = {
				{ questId = "qst_daily_chests", target = 100, progress = 0, done = false },
				{ questId = "qst_daily_hires", target = 100, progress = 0, done = false },
				{ questId = "qst_daily_trainings", target = 100, progress = 0, done = false },
				{ questId = "qst_daily_clears", target = 100, progress = 0, done = false },
			}
			s.quests.weekly.entries = { { questId = "qst_weekly_rebirths", target = 100, progress = 0, done = false } }
			Chest.add(s, "dng_graveyard", 1, 3)
			exec(s, { type = "OpenChests", pileKey = "dng_graveyard" })
			expect(s.quests.daily.entries[1].progress).toBe(3)
			exec(s, { type = "HireStart" })
			exec(s, { type = "HirePick", candidateIndex = 1 })
			exec(s, { type = "HireChoose", which = "current" })
			expect(s.quests.daily.entries[2].progress).toBe(1)
			local uid = s.parties[1].slots[1]
			exec(s, { type = "Train", adventurerUid = uid, sessions = 2 })
			expect(s.quests.daily.entries[3].progress).toBe(2)
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			local e = Game.query.expeditionOf(s, 1)
			e.log.result = "clear"
			Game.advance(s, ctx(e.returnAt))
			expect(s.quests.daily.entries[4].progress).toBe(1)
			-- 転生
			local adv = s.adventurers[uid]
			adv.level = adv.levelCap
			expect(exec(s, { type = "RebirthStart", adventurerUid = uid }, e.returnAt).ok).toBeTruthy()
			expect(exec(s, { type = "RebirthAppearanceChoose" }, e.returnAt).ok).toBeTruthy() -- D-322
			expect(exec(s, { type = "RebirthChoose", which = "current" }, e.returnAt).ok).toBeTruthy()
			expect(s.quests.weekly.entries[1].progress).toBe(1)
		end)
		it(
			"D-191 トレーニングは行った回数で数える（1コマンドの回数ぶん。ゴールドが尽きて止まったら実際の回数）",
			function()
				local s = newState()
				today(s)
				s.gold = 10 ^ 9
				s.quests.daily.entries =
					{ { questId = "qst_daily_trainings", target = 1000, progress = 0, done = false } }
				s.quests.weekly.entries = {}
				local uid = s.parties[1].slots[1]
				expect(exec(s, { type = "Train", adventurerUid = uid, sessions = 3 }).ok).toBeTruthy()
				expect(s.quests.daily.entries[1].progress).toBe(3)
				expect(exec(s, { type = "Train", adventurerUid = uid, sessions = 1 }).ok).toBeTruthy()
				expect(s.quests.daily.entries[1].progress).toBe(4)
				-- ゴールドが2回分しかなければ2回で止まり、2回と数える
				local adv = s.adventurers[uid]
				local c1 = Game.query.trainingSessionCost(adv.level, master)
				s.gold = c1 * 2 + (c1 - 1) -- 2回目以降にレベルが上がっても足りるとは限らないので、実際の回数で確かめる
				local r = exec(s, { type = "Train", adventurerUid = uid, sessions = 50 })
				expect(r.ok).toBeTruthy()
				local done = r.events[1].sessions
				expect(done < 50).toBeTruthy()
				expect(s.quests.daily.entries[1].progress).toBe(4 + done)
			end
		)
		it(
			"D-434 ① 雇用・トレーニング・転生のお題は、引いた時点で達成できる見込みがあるときだけ候補",
			function()
				local function kindsOf(s: any, period: any): { [string]: boolean }
					local out = {}
					for day = 1, 60 do
						for _, e in Quest.draw(s, period, 1000 + day, master) do
							out[master.quests[e.questId].kind] = true
						end
					end
					return out
				end
				local s = newState()
				today(s)
				-- パーティに空きがあり・上げられる・転生できる：どれも引かれうる
				s.expansions.rosterSize = 99
				s.expansions.partySlots = 6
				expect(kindsOf(s, "daily").hires).toBe(true)
				expect(kindsOf(s, "daily").trainings).toBe(true)
				expect(kindsOf(s, "weekly").rebirths).toBe(true)
				-- 所属枠がいっぱいなら雇用は出ない
				local n = 0
				for _ in s.adventurers do
					n += 1
				end
				s.expansions.rosterSize = n
				expect(kindsOf(s, "daily").hires).toBe(nil)
				-- 枠に空きがあっても、パーティを埋める人数がそろっていれば出ない（控えを増やすだけの雇用は求めない）
				s.expansions.rosterSize = 99
				s.expansions.partySlots = math.floor(n / 4)
				expect(kindsOf(s, "daily").hires).toBe(nil)
				-- 全員がトレーニングの上限なら出ない。全員が最後の転生を終えていれば転生は出ない
				for _, adv in s.adventurers do
					adv.levelCap = K.levelCapMax
					adv.level = K.levelCapMax
				end
				expect(kindsOf(s, "daily").trainings).toBe(nil)
				expect(kindsOf(s, "weekly").rebirths).toBe(nil)
				-- 数は減らない（ほかの候補で埋める）
				expect(#Quest.draw(s, "daily", 1, master)).toBe(K.questDailyCount)
				expect(#Quest.draw(s, "weekly", 1, master)).toBe(K.questWeeklyCount)
			end
		)
		it(
			"D-434 ② ウィークリーに日数のお題を毎回入れる。量は週の残りの日数まで",
			function()
				local s = newState()
				s.expansions.partySlots = 4
				local row = master.quests.qst_weekly_daily_days
				expect(row.fixed).toBe(true)
				-- 2026-01-05 は月曜（残り7日）、2026-01-08 は木曜（残り4日）、2026-01-10 は土曜（残り2日）
				for _, c in { { T0 + 4 * DAY, math.min(row.amount, 7) }, { T0 + 7 * DAY, 4 }, { T0 + 9 * DAY, 2 } } do
					local day = Calendar.dayIndex(c[1])
					local entries = Quest.draw(s, "weekly", Calendar.weekIndex(c[1]), master, day)
					local found = nil
					for _, e in entries do
						if e.questId == "qst_weekly_daily_days" then
							found = e
						end
					end
					expect(found ~= nil).toBeTruthy()
					expect((found :: any).target).toBe(c[2])
					expect(#entries).toBe(K.questWeeklyCount)
				end
				expect(Calendar.daysLeftInWeek(Calendar.dayIndex(T0 + 4 * DAY))).toBe(7)
				expect(Calendar.daysLeftInWeek(Calendar.dayIndex(T0 + 10 * DAY))).toBe(1) -- 日曜
			end
		)
		it("D-434 データから消えたお題が残るセーブは、その期間を引き直す", function()
			local s = newState()
			today(s)
			s.quests.weekly.entries = { { questId = "qst_weekly_gone", target = 3, progress = 1, done = false } }
			local daily = Fixtures.clone(s.quests.daily)
			Game.advance(s, ctx(T0 + 3600))
			expect(#s.quests.weekly.entries).toBe(K.questWeeklyCount)
			for _, e in s.quests.weekly.entries do
				expect(master.quests[e.questId] ~= nil).toBeTruthy()
			end
			expect(s.quests.daily).toEqual(daily) -- 消えたお題のない期間はそのまま
		end)
		it(
			"D-434 ② デイリーを全部達成したら、日数のお題が1つ進む（同じ日は1回）",
			function()
				local s = newState()
				today(s)
				s.quests.daily.entries = {
					{ questId = "qst_daily_expeditions", target = 1, progress = 0, done = false },
				}
				s.quests.weekly.entries = {
					{ questId = "qst_weekly_daily_days", target = 5, progress = 0, done = false },
				}
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				expect(s.quests.daily.bonusDone).toBe(true)
				expect(s.quests.weekly.entries[1].progress).toBe(1)
				-- 同じ日にもう一度出発しても増えない
				local e = Game.query.expeditionOf(s, 1)
				Game.advance(s, ctx(e.returnAt))
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, e.returnAt)
				expect(s.quests.weekly.entries[1].progress).toBe(1)
			end
		)
		it(
			"D-434 雇用のお題はパーティ数によらず amount。amount と amountPerParty は1つだけ（検証）",
			function()
				local s = newState()
				today(s)
				s.expansions.partySlots = 5
				s.expansions.rosterSize = 99
				local row = master.quests.qst_daily_hires
				expect(row.amount ~= nil).toBeTruthy()
				for day = 1, 60 do
					for _, e in Quest.draw(s, "daily", 2000 + day, master) do
						if e.questId == "qst_daily_hires" then
							expect(e.target).toBe(row.amount)
						end
					end
				end
				local e1 = errorsOf(function(d)
					d.Quests[1].amount = 3
				end)
				expect(string.find(e1, "Quests[1]", 1, true) ~= nil).toBeTruthy()
				local e2 = errorsOf(function(d)
					for _, q in d.Quests do
						if q.kind == "dailyBonusDays" then
							q.period = "daily"
						end
					end
				end)
				expect(string.find(e2, "日数のお題", 1, true) ~= nil).toBeTruthy()
				local e3 = errorsOf(function(d)
					d.Quests[1].requires = "nope"
				end)
				expect(string.find(e3, "Quests[1].requires", 1, true) ~= nil).toBeTruthy()
			end
		)
		it(
			"D-153 D-286 達成したら受け取れる印が付き、受け取り箱には入らない。全部達成でボーナス",
			function()
				local s = newState()
				today(s)
				s.inbox = {}
				s.quests.daily.entries = {
					{ questId = "qst_daily_expeditions", target = 1, progress = 0, done = false },
					{ questId = "qst_daily_chests", target = 2, progress = 0, done = false },
				}
				local r = exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				local done = eventsOf(r.events, "QuestCompleted")
				expect(#done).toBe(1)
				expect(done[1].questId).toBe("qst_daily_expeditions")
				expect(#s.inbox).toBe(0)
				expect(s.quests.daily.entries[1].done).toBe(true)
				expect(s.quests.daily.bonusDone).toBe(false)
				-- 達成済みは数えない（量を超えない）
				exec(s, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = nil })
				Chest.add(s, "dng_graveyard", 1, 5)
				local r2 = exec(s, { type = "OpenChests", pileKey = "dng_graveyard" })
				expect(s.quests.daily.entries[2].progress).toBe(2)
				expect(#eventsOf(r2.events, "QuestCompleted")).toBe(1)
				expect(#eventsOf(r2.events, "QuestBonus")).toBe(1)
				expect(s.quests.daily.bonusDone).toBe(true)
				expect(#s.inbox).toBe(0)
			end
		)
		it(
			"D-286 達成したお題をクエストの面で受け取ると、その場でゴールドが入る。二度は受け取れない",
			function()
				local s = newState()
				today(s)
				s.inbox = {}
				s.quests.daily.entries = {
					{ questId = "qst_daily_expeditions", target = 1, progress = 0, done = false },
				}
				local before = exec(s, { type = "ClaimQuest", period = "daily", questId = "qst_daily_expeditions" })
				expect(before.ok).toBe(false)
				expect(before.error).toBe("QUEST_NOT_DONE")
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				local g0 = s.gold
				local r = exec(s, { type = "ClaimQuest", period = "daily", questId = "qst_daily_expeditions" })
				expect(r.ok).toBe(true)
				-- ゴールドは基準のダンジョン（未踏破なので古い墓地）× goldMult（D-190）
				local want = math.floor(
					master.dungeons.dng_graveyard.rewardGoldBase * master.quests.qst_daily_expeditions.rewards.goldMult
				)
				expect(r.events[1].type).toBe("QuestClaimed")
				expect(r.events[1].rewards.gold).toBe(want)
				expect(s.gold - g0).toBe(want)
				expect(#s.inbox).toBe(0)
				local again = exec(s, { type = "ClaimQuest", period = "daily", questId = "qst_daily_expeditions" })
				expect(again.error).toBe("QUEST_ALREADY_CLAIMED")
				-- 全部達成（1件だけ）なのでボーナスも受け取れる
				local items0 = table.clone(s.items)
				local b = exec(s, { type = "ClaimQuestBonus", period = "daily" })
				expect(b.ok).toBe(true)
				for itemId, n in K.questDailyBonus.items or {} do
					expect((s.items[itemId] or 0) - (items0[itemId] or 0)).toBe(n)
				end
				expect(exec(s, { type = "ClaimQuestBonus", period = "daily" }).error).toBe("QUEST_ALREADY_CLAIMED")
			end
		)
		it(
			"D-356 受け取らないまま日が変わったお題とボーナスは破棄する（受け取り箱へ入れない）",
			function()
				local s = newState()
				today(s)
				s.inbox = {}
				s.quests.daily.entries = {
					{ questId = "qst_daily_expeditions", target = 1, progress = 1, done = true },
				}
				s.quests.daily.bonusDone = true
				s.quests.daily.dayIndex -= 1 -- 前の日のお題にする
				local gold0 = s.gold
				Game.advance(s, ctx(T0))
				expect(#s.inbox).toBe(0)
				expect(s.gold).toBe(gold0)
				expect(s.quests.daily.bonusDone).toBe(false)
				expect(s.quests.daily.entries[1].done).toBe(false)
			end
		)
		it("D-161 留守中の帰還（踏破）はクエストに数えない", function()
			local s = newState()
			today(s)
			s.quests.daily.entries = { { questId = "qst_daily_clears", target = 10, progress = 0, done = false } }
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			local e = Game.query.expeditionOf(s, 1)
			e.log.result = "clear"
			s.lastSavedAt = T0
			Game.advance(s, ctx(e.returnAt + 60, false))
			expect(s.quests.daily.entries[1].progress).toBe(0)
		end)
	end)

	describe("ログインボーナス（D-155, D-169）", function()
		it(
			"D-479 7日目の代わりの宝箱は、画面に出す数（Inbox.preview）と受け取る箱の数が同じ",
			function()
				local spec = master.loginBonus.fallback
				local shown = 0
				for _, c in Inbox.preview(spec, master).chests do
					shown += c.count
				end
				local want = 0
				for _, c in spec.chests do
					want += c.count * drop[c.rank]
				end
				expect(shown).toBe(want)
				local s = newState()
				local before = pileTotal(s, spec.chests[1].pileKey)
				Inbox.grant(s, spec, rngOf(1), master)
				expect(pileTotal(s, spec.chests[1].pileKey) - before).toBe(shown)
			end
		)
		local function claimLogin(s: any, now: number, m: any?): any
			return Game.execute(s, { type = "ClaimLogin" }, { now = now, master = m or master, online = true })
		end
		it(
			"D-155 D-356 その日の最初のオンラインの advance で知らせ、ClaimLogin でその場で受け取る。受け取り箱は通さない",
			function()
				local s = newState()
				local events = Game.advance(s, ctx(T0))
				local lb = eventsOf(events, "LoginBonus")
				expect(#lb).toBe(1)
				expect(lb[1].day).toBe(1)
				expect(#s.inbox).toBe(0)
				expect(Game.query.loginCalendar(s, T0, master).claimable).toBe(true)
				local gold0 = s.gold
				local r = claimLogin(s, T0)
				expect(r.ok).toBe(true)
				expect(r.events[1].type).toBe("LoginClaimed")
				expect(s.gold - gold0).toBe(
					math.floor(master.dungeons.dng_graveyard.rewardGoldBase * master.loginBonus.days[1].goldMult) -- D-190
				)
				expect(#s.inbox).toBe(0)
				expect(s.login.day).toBe(2)
				expect(s.login.lastDayIndex).toBe(Calendar.dayIndex(T0))
				-- 同じ日は二度受け取れない・知らせない
				expect(claimLogin(s, T0 + 60).error).toBe("NOTHING_TO_CLAIM")
				expect(#eventsOf(Game.advance(s, ctx(T0 + 3600)), "LoginBonus")).toBe(0)
				local cal = Game.query.loginCalendar(s, T0 + 3600, master)
				expect(cal.receivedToday).toBe(true)
				expect(cal.claimable).toBe(false)
				-- 明日の分が届く時刻（タイマー：D-335）
				expect(cal.nextAt).toBe(Calendar.nextDayStart(T0 + 3600))
			end
		)
		it(
			"D-155 D-356 端末の状態（受け取り箱は要約）でも、受け取り箱に件があるときにカレンダーを引ける",
			function()
				local s = newState()
				Inbox.push(s, "quest", T0, { goldMult = 1 }, function()
					return Rng.new(1)
				end, master)
				local v = Protocol.view(s, master)
				expect(v.inbox[1].rewards).toBe(nil) -- 要約の形
				local cal = Game.query.loginCalendar(v, T0, master)
				expect(cal.day).toBe(1)
				expect(cal.uniqueId).toBe("uni_sylwen")
				-- 7日目のユニークが受け取り箱に届いていれば、要約の形でも見つける（二重に配らない）
				Inbox.push(s, "login", T0, nil, function()
					return Rng.new(1)
				end, master, "uni_sylwen")
				local w = Protocol.view(s, master)
				expect(Inbox.hasUnique(w, "uni_sylwen")).toBe(true)
				expect(Inbox.hasUnique(s, "uni_sylwen")).toBe(true)
				expect(Inbox.hasUnique(w, "uni_other")).toBe(false)
			end
		)
		it(
			"D-356 受け取らなかった日は次の日に繰り越す（1日に進むのは1日分だけ）",
			function()
				local s = newState()
				Game.advance(s, ctx(T0)) -- 知らせたが受け取らない
				expect(s.login.day).toBe(1)
				local lb = eventsOf(Game.advance(s, ctx(T0 + DAY)), "LoginBonus")
				expect(#lb).toBe(1)
				expect(lb[1].day).toBe(1) -- 1日目のまま
				expect(claimLogin(s, T0 + DAY).ok).toBe(true)
				expect(s.login.day).toBe(2)
				expect(claimLogin(s, T0 + DAY + 60).error).toBe("NOTHING_TO_CLAIM")
			end
		)
		it("D-155 留守の計算（offline の advance）では知らせない", function()
			local s = newState()
			local evs = Game.advance(s, ctx(T0 + DAY, false))
			expect(#eventsOf(evs, "LoginBonus")).toBe(0)
			expect(s.login.lastDayIndex).toBe(-1)
			expect(#s.inbox).toBe(0)
		end)
		it(
			"D-155 D-332 途切れても戻らない。最初の7日だけで、7日目を受け取ったら後は進めない",
			function()
				local s = newState()
				local days = {}
				local now = T0
				for _ = 1, 8 do
					Game.advance(s, ctx(now))
					local r = claimLogin(s, now)
					if r.ok then
						table.insert(days, r.events[1].day)
					end
					now += 3 * DAY -- 2日空けても戻らない
				end
				expect(days).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
				expect(#eventsOf(Game.advance(s, ctx(now + DAY)), "LoginBonus")).toBe(0)
				expect(claimLogin(s, now + DAY).error).toBe("NOTHING_TO_CLAIM")
				local cal = Game.query.loginCalendar(s, now + DAY, master)
				expect(cal.finished).toBe(true)
				expect(cal.uniqueId).toBe(nil)
			end
		)
		it(
			"D-155 D-332 7日目はログイン用のユニーク（loginOrder の一番小さい1人だけ）。いなければレアな宝箱＋チケット",
			function()
				-- 本番データの7日目は Verdant Sylwen（D-334）。所属枠に空きがあればその場で加入（D-356）
				local s0 = newState()
				s0.login.day = 7
				Game.advance(s0, ctx(T0))
				local r0 = claimLogin(s0, T0)
				expect(r0.events[1].uniqueId).toBe("uni_sylwen")
				expect(Inbox.hasUnique(s0, "uni_sylwen")).toBe(true)
				-- ログイン用のユニークがいなければ fallback
				local m0 = masterWithLoginUniques(0)
				local s = newState(1, m0)
				s.login.day = 7
				Game.advance(s, ctx(T0, true, m0))
				local r = claimLogin(s, T0, m0)
				local got = r.events[1].rewards
				expect(r.events[1].uniqueId).toBe(nil)
				expect(got.items).toEqual(master.loginBonus.fallback.items)
				local fb = master.loginBonus.fallback.chests[1]
				expect(fb.pileKey).toBe("special:login")
				expect(fb.rank).toBe(3) -- レアな宝箱（D-155）
				expect(Chest.count(s, "special:login", 3)).toBe(fb.count * drop[3])
				-- ログイン用のユニークが2人いても、配るのは1人目だけ。7日目より後はもう配らない（D-332）
				local m = masterWithLoginUniques(2)
				local s2 = newState(1, m)
				local seen = {}
				local now = T0
				for _ = 1, 21 do
					Game.advance(s2, ctx(now, true, m))
					local cr = claimLogin(s2, now, m)
					if cr.ok and cr.events[1].day == 7 then
						table.insert(seen, cr.events[1].uniqueId or "fallback")
					end
					now += DAY
				end
				expect(seen).toEqual({ "uni_test_login_1" })
			end
		)
		it(
			"D-176 D-356 7日目のユニークは所属枠がいっぱいなら受け取り箱へ。持っているときは fallback",
			function()
				local m = masterWithLoginUniques(1)
				local s = newState(1, m)
				s.login.day = 7
				s.expansions.rosterSize = rosterCount(s) -- 空きなし
				Game.advance(s, ctx(T0, true, m))
				local r = claimLogin(s, T0, m)
				expect(r.ok).toBe(true)
				expect(r.events[1].inboxUid ~= nil).toBe(true)
				expect(s.inbox[#s.inbox].rewards.uniqueId).toBe("uni_test_login_1")
				expect(rosterCount(s)).toBe(4) -- まだ加入していない
				expect(Game.query.loginCalendar(s, T0, m).uniqueId).toBe(nil) -- 7日目を受け取ったら終わり（D-332）
				s.expansions.rosterSize += 1
				exec(s, { type = "ClaimInbox" }, T0, m)
				expect(Inbox.hasUnique(s, "uni_test_login_1")).toBe(true)
				-- 持っているユニークの周が来たら fallback
				local s2 = newState(1, m)
				local uid = `adv_{s2.nextUid}`
				s2.nextUid += 1
				s2.adventurers[uid] = Hiring.newAdventurer(uid, {
					uniqueId = "uni_test_login_1",
					name = "x",
					gender = "f",
					appearanceId = "a",
					jobId = "job_mage",
					giftIds = {},
				}, { str = 1, mag = 1, agi = 1, dex = 1, hp = 20 }, T0, m)
				s2.login.day = 7
				Game.advance(s2, ctx(T0, true, m))
				local r2 = claimLogin(s2, T0, m)
				expect(r2.events[1].uniqueId).toBe(nil)
				expect(r2.events[1].rewards.items).toEqual(m.loginBonus.fallback.items)
			end
		)
		it("D-332 1〜6日目は1日に1種類で、宝箱は入れない。ゴールドは2日に分ける", function()
			local goldDays = 0
			for _, r in master.loginBonus.days do
				local kinds = 0
				if r.goldMult then
					kinds += 1
					goldDays += 1
				end
				expect(r.chests).toBe(nil)
				for _ in r.items or {} do
					kinds += 1
				end
				expect(kinds).toBe(1)
			end
			expect(goldDays).toBe(2)
		end)
		it(
			"D-332 ログイン用のユニークが2人いるとマスターデータの検証で警告する",
			function()
				local d = Fixtures.clone(Data)
				for i = 1, 2 do
					table.insert(d.Uniques, {
						id = `uni_test_login_{i}`,
						name = `Login {i}`,
						gender = "f",
						appearanceId = `uni_test_login_{i}`,
						jobId = "job_mage",
						baseStats = { str = 6, mag = 20, agi = 14, dex = 14, hp = 50 },
						giftIds = { "gift_lucky" },
						acquire = "login",
						loginOrder = i,
						jobChange = "line",
					})
				end
				local warned = false
				for _, i in MasterData.validate(d) do
					if i.level == "warning" and string.find(i.path, "loginOrder", 1, true) then
						warned = true
					end
				end
				expect(warned).toBe(true)
			end
		)
		it("D-155 ログイン用のユニークは雇用（特別な訪問者）に出さない", function()
			local m = Fixtures.master(function(d)
				d.Constants.specialVisitorChance = 1
				for _, u in d.Uniques do
					if u.acquire == "visitor" then
						u.acquire = "login"
						u.loginOrder = #u.name -- 重ならない番号
					end
				end
			end)
			local s = newState(1, m)
			for seed = 1, 20 do
				for _, c in Hiring.rollCandidates(s, Rng.new(seed), m, T0) do
					expect(c.kind).toBe("general")
				end
			end
		end)
		it(
			"D-155 D-169 Uniques の acquire は visitor・firstClear:<dng>・login だけ。loginOrder は重ならない",
			function()
				local e = errorsOf(function(d)
					d.Uniques[1].acquire = "guildLevel:10"
				end)
				expect(string.find(e, "Uniques[1].acquire", 1, true) ~= nil).toBeTruthy()
				local e2 = errorsOf(function(d)
					d.Uniques[1].acquire = "login"
					d.Uniques[1].loginOrder = 1
					d.Uniques[2].acquire = "login"
					d.Uniques[2].loginOrder = 1
				end)
				expect(string.find(e2, "loginOrder", 1, true) ~= nil).toBeTruthy()
				local e3 = errorsOf(function(d)
					d.Uniques[3].acquire = "firstClear:dng_nope"
				end)
				expect(string.find(e3, "Uniques[3].acquire", 1, true) ~= nil).toBeTruthy()
			end
		)
	end)

	describe("プレイ時間（D-154）", function()
		it(
			"D-154 D-356 段階に届いたら受け取れるようにし（受け取り箱へ入れない）、ClaimPlaytime でまとめて受け取る",
			function()
				local s = newState()
				Game.advance(s, ctx(T0))
				s.inbox = {}
				local events = Game.advance(s, ctx(T0 + 5 * 60))
				local pr = eventsOf(events, "PlaytimeReward")
				expect(#pr).toBe(1)
				expect(pr[1].minutes).toBe(5)
				expect(s.playtime.seconds).toBe(300)
				expect(s.playtime.reachedSteps).toBe(1)
				expect(s.playtime.claimedSteps).toBe(0)
				expect(#s.inbox).toBe(0)
				expect(Game.query.playtime(s, master).claimable).toBe(1)
				-- まとめて進めば届いた段階を全部
				local events2 = Game.advance(s, ctx(T0 + 31 * 60))
				local mins = {}
				for _, e in eventsOf(events2, "PlaytimeReward") do
					table.insert(mins, e.minutes)
				end
				expect(mins).toEqual({ 10, 20, 30 })
				local r = Game.execute(s, { type = "ClaimPlaytime" }, ctx(T0 + 31 * 60))
				expect(r.ok).toBe(true)
				expect(r.events[1].minutes).toEqual({ 5, 10, 20, 30 })
				expect(s.playtime.claimedSteps).toBe(4)
				-- D-472：プレイ時間の宝箱は表の数ちょうど（宝箱を増やす効果は掛けない）
				local want = 0
				for i = 1, 4 do
					for _, c in master.playtimeRewards[i].rewards.chests or {} do
						want += c.count
					end
				end
				expect(want > 0).toBeTruthy()
				expect(oldBoxes(s, "special:playtime")).toBe(want)
				expect(#s.inbox).toBe(0)
				expect(Game.execute(s, { type = "ClaimPlaytime" }, ctx(T0 + 31 * 60)).error).toBe("NOTHING_TO_CLAIM")
			end
		)
		it(
			"D-479 プレイ時間の宝箱は日の区切りでランクと箱の数を決め、画面に出す数（要約の steps）と受け取る箱の数が同じ",
			function()
				local s = newState()
				Game.advance(s, ctx(T0))
				Game.advance(s, ctx(T0 + 60))
				expect(s.playtime.chestsDay).toBe(s.playtime.dayIndex)
				-- 画面は要約（ランクを隠した形：D-087）で数を出す
				local v = Protocol.view(s, master)
				expect(string.find(serde.encode("json", v.playtime), '"rank"', 1, true)).toBe(nil)
				local shown = 0
				for i = 1, 4 do
					for _, c in Game.query.playtime(v, master).steps[i].rewards.chests or {} do
						shown += c.count
					end
				end
				-- 表の数ではなく、格ごとの数を掛けた届く箱の数
				local rolled, old, want = 0, 0, 0
				for i = 1, 4 do
					for _, c in s.playtime.chests[i] do
						rolled += c.count
						expect(c.count % drop[c.rank]).toBe(0)
						old += c.count // drop[c.rank]
					end
					for _, c in master.playtimeRewards[i].rewards.chests or {} do
						want += c.count
					end
				end
				expect(shown).toBe(rolled)
				expect(old).toBe(want)
				expect(shown > want).toBe(true)
				local before = pileTotal(s, "special:playtime")
				Game.advance(s, ctx(T0 + 31 * 60))
				expect(Game.execute(s, { type = "ClaimPlaytime" }, ctx(T0 + 31 * 60)).ok).toBe(true)
				expect(pileTotal(s, "special:playtime") - before).toBe(shown)
				-- 同じ日は決め直さない・次の日に決め直す
				local saved = serde.encode("json", s.playtime.chests)
				Game.advance(s, ctx(T0 + 40 * 60))
				expect(serde.encode("json", s.playtime.chests)).toBe(saved)
				Game.advance(s, ctx(T0 + DAY + 60))
				expect(s.playtime.chestsDay).toBe(Calendar.dayIndex(T0 + DAY))
			end
		)
		it("D-154 1日2時間まで。それより先の段階はない", function()
			local s = newState()
			Game.advance(s, ctx(T0))
			Game.advance(s, ctx(T0 + 5 * 3600))
			expect(s.playtime.seconds).toBe(K.playtimeDailyCapSeconds)
			expect(s.playtime.reachedSteps).toBe(#master.playtimeRewards)
			expect(Game.query.playtime(s, master).nextMinutes).toBe(nil)
		end)
		it("D-356 受け取らなかった段は日の区切りで破棄する", function()
			local s = newState()
			Game.advance(s, ctx(T0))
			Game.advance(s, ctx(T0 + 31 * 60))
			expect(Game.query.playtime(s, master).claimable).toBe(4)
			local nextDay = Calendar.nextDayStart(T0 + 31 * 60) + 60
			Game.advance(s, ctx(nextDay))
			expect(Game.query.playtime(s, master).claimable).toBe(0)
			expect(#s.inbox).toBe(0)
		end)
		it(
			"D-154 留守の時間は数えない。ログイン直後の最初の advance も足さない。ログアウトではリセットしない",
			function()
				local s = newState()
				Game.advance(s, ctx(T0))
				Game.advance(s, ctx(T0 + 600))
				expect(s.playtime.seconds).toBe(600)
				s.lastSavedAt = T0 + 600 -- ログアウト
				Game.advance(s, ctx(T0 + 3 * 3600, false)) -- ログイン（留守の計算）
				expect(s.playtime.seconds).toBe(600)
				Game.advance(s, ctx(T0 + 3 * 3600)) -- ログイン直後の最初のオンラインの advance
				expect(s.playtime.seconds).toBe(600)
				Game.advance(s, ctx(T0 + 3 * 3600 + 60))
				expect(s.playtime.seconds).toBe(660)
			end
		)
		it("D-154 D-168 日の区切りで 0 に戻し、区切りより後の分だけ数える", function()
			local s = newState()
			Game.advance(s, ctx(T0 + DAY - 600, false)) -- 日の終わりにログイン
			Game.advance(s, ctx(T0 + DAY - 600))
			Game.advance(s, ctx(T0 + DAY - 300))
			expect(s.playtime.seconds).toBe(300)
			Game.advance(s, ctx(T0 + DAY + 120))
			expect(s.playtime.dayIndex).toBe(Calendar.dayIndex(T0 + DAY))
			expect(s.playtime.seconds).toBe(120)
			expect(s.playtime.claimedSteps).toBe(0)
		end)
	end)

	describe("セーブの移行 version 7 → 8（M7b-4）", function()
		it(
			"D-164 D-153 D-155 D-154 受け取り箱・クエスト・ログインボーナス・プレイ時間を初期値で足す",
			function()
				local s = newState()
				s.version = 7
				s.quests, s.login, s.playtime, s.inbox = nil, nil, nil, nil
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT) -- 7 → 8 → 以降の版（v8 → 9 は Social.spec、v9 → 10 は MapEvent.spec）
				expect(Migration.CURRENT >= 8).toBeTruthy()
				expect(s.quests).toEqual(Quest.newState())
				expect(s.login).toEqual({ lastDayIndex = -1, day = 1, cycle = 1 })
				expect(s.playtime.seconds).toBe(0)
				expect(s.playtime.claimedSteps).toBe(0)
				expect(s.inbox).toEqual({})
				-- 次のオンラインの advance で1日目・今日のクエスト
				Game.advance(s, ctx(T0))
				expect(Game.execute(s, { type = "ClaimLogin" }, ctx(T0)).ok).toBe(true) -- D-356
				expect(s.login.day).toBe(2)
				expect(#s.quests.daily.entries).toBe(K.questDailyCount)
				-- JSON にして戻しても動く
				local decoded = serde.decode("json", serde.encode("json", s))
				Game.advance(decoded, ctx(T0 + DAY))
				expect(Game.execute(decoded, { type = "ClaimLogin" }, ctx(T0 + DAY)).ok).toBe(true)
				expect(decoded.login.day).toBe(3)
			end
		)
		it("D-164 新規のセーブは version 8 の項目を初期値で持つ", function()
			local s = newState()
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.inbox).toEqual({})
			expect(s.login).toEqual({ lastDayIndex = -1, day = 1, cycle = 1 })
		end)
	end)
end
