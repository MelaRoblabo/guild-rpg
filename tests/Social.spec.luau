--!strict
-- M7b-4 後半（担当A）：今週の訪問者（D-158, D-170）、専用ギフト（D-165, D-174, D-177, D-185）、
-- フレンドボタンと紹介（D-157, D-180）、セーブの移行 v8 → 9
local serde = require("@lune/serde")

local Calendar = require("../src/core/Calendar")
local CommandText = require("../src/core/CommandText")
local ExclusiveGift = require("../src/core/ExclusiveGift")
local Expedition = require("../src/core/Expedition")
local Friend = require("../src/core/Friend")
local Game = require("../src/core/Game")
local Hiring = require("../src/core/Hiring")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local Protocol = require("../src/core/Protocol")
local Rebirth = require("../src/core/Rebirth")
local Rng = require("../src/core/Rng")
local Visitor = require("../src/core/Visitor")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC（木曜）
local DAY = 86400
local WEEK = 7 * DAY

-- テスト用の専用ギフト（本番の src/data には中身が決まるまで置かない：D-165）
local function withExclusive(d: any, opts: any?)
	local o = opts or {}
	table.insert(d.Gifts, {
		id = "gift_test_ex_chest",
		name = "テスト専用・宝箱",
		nameEn = "Test Gift",
		exclusive = true,
		partyEffect = { kind = "chestMult", value = o.chest or 2 },
	})
	table.insert(d.Gifts, {
		id = "gift_test_ex_travel",
		name = "テスト専用・移動",
		nameEn = "Test Gift",
		exclusive = true,
		effect = { kind = "statPct", stat = "agi", value = 0.1 },
		partyEffect = { kind = "travelMult", value = o.travel or 0.8 },
	})
	for _, u in d.Uniques do
		if u.id == "uni_garrett" then
			u.exclusiveGiftId = "gift_test_ex_chest"
		elseif u.id == "uni_lyra" then
			u.exclusiveGiftId = "gift_test_ex_travel"
		end
	end
end

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local exMaster = Fixtures.master(withExclusive)

	local function ctx(now: number, m: any?, friendCount: number?)
		return { now = now, master = m or master, online = true, friendCount = friendCount }
	end
	local function exec(s: any, cmd: any, now: number?, m: any?, friendCount: number?): any
		return Game.execute(s, cmd, ctx(now or T0, m, friendCount))
	end
	local function newState(seed: number?, m: any?)
		return Game.newState(m or master, seed or 1, T0)
	end
	local function errorsOf(mutate: (any) -> ()): string
		local d = Fixtures.clone(Data)
		mutate(d)
		local lines = {}
		for _, i in MasterData.validate(d) do
			if i.level == "error" then
				table.insert(lines, i.path .. " " .. i.message)
			end
		end
		return table.concat(lines, "\n")
	end
	local function has(s: string, part: string): boolean
		return string.find(s, part, 1, true) ~= nil
	end
	local function addUnique(s: any, uniqueId: string, m: any): any
		local u = m.uniques[uniqueId]
		local uid = `adv_{s.nextUid}`
		s.nextUid += 1
		local adv = Hiring.newAdventurer(uid, {
			uniqueId = u.id,
			name = u.name,
			gender = u.gender,
			appearanceId = u.appearanceId,
			jobId = u.jobId,
			giftIds = u.giftIds,
		}, u.baseStats, T0, m)
		s.adventurers[uid] = adv
		return adv
	end
	local function uniquesIn(cands: { any }): { string }
		local out = {}
		for _, c in cands do
			if c.kind == "unique" then
				table.insert(out, c.uniqueId)
			end
		end
		return out
	end

	describe("今週の訪問者（D-158, D-170、06章 §18）", function()
		it("D-158 D-170 週の番号と calendarSeed だけで決まる（全員共通）", function()
			local week = Calendar.weekIndex(T0)
			local a = Visitor.forWeek(week, master)
			local b = Visitor.forWeek(week, Fixtures.master())
			expect(a ~= nil).toBeTruthy()
			expect(a.id).toBe(b.id)
			-- プレイヤーの seed には関係しない
			expect(Game.query.weeklyVisitor(newState(1), T0, master).uniqueId).toBe(
				Game.query.weeklyVisitor(newState(99), T0, master).uniqueId
			)
		end)
		it("D-158 D-168 週の中では替わらず、月曜の区切りで替わる", function()
			local week = Calendar.weekIndex(T0)
			local monday = Calendar.nextWeekStart(T0) - WEEK
			local id = Visitor.forWeek(week, master).id
			for i = 0, 6 do
				expect(Visitor.forTime(monday + i * DAY + 3600, master).id).toBe(id)
			end
			expect(Calendar.weekIndex(Calendar.nextWeekStart(T0))).toBe(week + 1)
			expect(Calendar.weekIndex(Calendar.nextWeekStart(T0) - 1)).toBe(week)
			-- 何週も見れば別の人になる週がある
			local seen = {}
			local n = 0
			for w = week, week + 30 do
				local u = Visitor.forWeek(w, master).id
				if not seen[u] then
					seen[u] = true
					n += 1
				end
			end
			expect(n >= 2).toBeTruthy()
		end)
		it(
			"D-155 D-158 候補は visitor のユニークだけ（ログイン用・初回踏破は出ない）",
			function()
				local m = Fixtures.master(function(d)
					table.insert(d.Uniques, {
						id = "uni_test_login",
						name = "Test Login",
						gender = "f",
						appearanceId = "uni_lyra",
						jobId = "job_mage",
						baseStats = { str = 1, mag = 1, agi = 1, dex = 1, hp = 1 },
						giftIds = {},
						acquire = "login",
						loginOrder = 99,
						jobChange = "line",
					})
				end)
				local week = Calendar.weekIndex(T0)
				for w = week, week + 100 do
					expect(m.uniques[Visitor.forWeek(w, m).id].acquire).toBe("visitor")
				end
			end
		)
		it(
			"D-170 ① 今週の訪問者を別枠の確率で判定する（同じ雇用の2枠目には出ない）",
			function()
				local m = Fixtures.master(function(d)
					d.Constants.weeklyVisitorChance = 1
					d.Constants.specialVisitorChance = 0
				end)
				local weekly = Visitor.forTime(T0, m).id
				for seed = 1, 10 do
					local list = uniquesIn(Hiring.rollCandidates(newState(1, m), Rng.new(seed), m, T0))
					expect(list).toEqual({ weekly })
				end
			end
		)
		it("D-170 今週の訪問者を持っていれば①を飛ばす（乱数も引かない）", function()
			local function cands(weeklyChance: number): { any }
				local m = Fixtures.master(function(d)
					d.Constants.weeklyVisitorChance = weeklyChance
					d.Constants.specialVisitorChance = 0
				end)
				local s = newState(1, m)
				addUnique(s, Visitor.forTime(T0, m).id, m)
				return Hiring.rollCandidates(s, Rng.new(7), m, T0)
			end
			local a = cands(1)
			expect(#uniquesIn(a)).toBe(0)
			expect(a).toEqual(cands(0))
		end)
		it(
			"D-170 ② 特別な訪問者は、今週の人以外の持っていない visitor のユニークから選ぶ",
			function()
				local m = Fixtures.master(function(d)
					d.Constants.weeklyVisitorChance = 0
					d.Constants.specialVisitorChance = 1
				end)
				local weekly = Visitor.forTime(T0, m).id
				local seen = {}
				for seed = 1, 20 do
					for _, id in uniquesIn(Hiring.rollCandidates(newState(1, m), Rng.new(seed), m, T0)) do
						expect(id ~= weekly).toBeTruthy()
						expect(m.uniques[id].acquire).toBe("visitor")
						seen[id] = true
					end
				end
				expect(next(seen) ~= nil).toBeTruthy()
			end
		)
		it("D-170 雇用の開始（HireStart）は ctx.now の週の訪問者で判定する", function()
			local m = Fixtures.master(function(d)
				d.Constants.weeklyVisitorChance = 1
				d.Constants.specialVisitorChance = 0
			end)
			local s = newState(1, m)
			s.gold = 100000
			expect(exec(s, { type = "HireStart" }, T0, m).ok).toBeTruthy()
			expect(uniquesIn(s.hireSession.candidates)).toEqual({ Visitor.forTime(T0, m).id })
		end)
		it(
			"D-158 雇用画面のバナー用に、今週の訪問者・出現率・仲間済み・次の区切りを返す",
			function()
				local s = newState()
				local q = Game.query.weeklyVisitor(s, T0, master)
				expect(q.uniqueId).toBe(Visitor.forTime(T0, master).id)
				expect(q.chance).toBe(K.weeklyVisitorChance)
				expect(q.candidateSlots).toBe(s.expansions.candidateSlots)
				expect(q.owned).toBe(false)
				expect(q.nextWeekAt > T0 and q.nextWeekAt - T0 <= WEEK).toBeTruthy()
				addUnique(s, q.uniqueId, master)
				expect(Game.query.weeklyVisitor(s, T0, master).owned).toBe(true)
			end
		)
		it("D-194 今週の訪問者は visitor のユニークから均等に選ぶ", function()
			local list = master.visitorUniques
			expect(#list >= 2).toBeTruthy()
			local count: { [string]: number } = {}
			local weeks = 600 * #list
			local week = Calendar.weekIndex(T0)
			for w = week, week + weeks - 1 do
				local id = Visitor.forWeek(w, master).id
				count[id] = (count[id] or 0) + 1
			end
			local mean = weeks / #list
			for _, u in list do
				local n = count[u.id] or 0
				expect(n > mean * 0.85 and n < mean * 1.15).toBeTruthy()
			end
		end)
		it("D-158 weeklyVisitorChance は確率（0〜1）として検証する", function()
			expect(has(
				errorsOf(function(d)
					d.Constants.weeklyVisitorChance = 1.5
				end),
				"Constants.weeklyVisitorChance"
			)).toBeTruthy()
		end)
	end)

	describe("専用ギフト（D-165, D-174）", function()
		it("D-165 本番データには専用ギフトの行をまだ置かない（中身は未決）", function()
			for _, g in Data.Gifts do
				expect(g.exclusive).toBe(nil)
			end
			for _, u in Data.Uniques do
				expect(u.exclusiveGiftId).toBe(nil)
			end
		end)
		it("D-165 一般の抽選（雇用の初期ギフト）に出ない", function()
			for _, g in exMaster.giftList do
				expect(g.exclusive).toBe(nil)
			end
			local m = Fixtures.master(function(d)
				withExclusive(d)
				d.Constants.specialVisitorChance = 0
				d.Constants.weeklyVisitorChance = 0
			end)
			for seed = 1, 50 do
				for _, c in Hiring.rollCandidates(newState(1, m), Rng.new(seed), m, T0) do
					for _, g in c.giftIds do
						expect(m.gifts[g].exclusive).toBe(nil)
					end
				end
			end
		end)
		it("D-165 転生で増えるギフトの抽選にも出ない", function()
			local s = newState(1, exMaster)
			for seed = 1, 50 do
				local adv = Game._deepClone(s.adventurers.adv_1)
				adv.rebirthCount = K.rebirthGiftAddAt[1] - 1
				adv.giftIds = {}
				local added = Rebirth.apply(
					adv,
					{ inherited = adv.baseStats, newAppearanceId = adv.appearanceId },
					{ str = 0, mag = 0, agi = 0, dex = 0, hp = 0 },
					Rng.new(seed),
					exMaster
				)
				expect(added ~= nil).toBeTruthy()
				expect(exMaster.gifts[added :: string].exclusive).toBe(nil)
			end
		end)
		it("D-165 ユニークは加入すると専用ギフトを持つ（候補の表示にも出る）", function()
			local m = Fixtures.master(function(d)
				withExclusive(d)
				d.Constants.weeklyVisitorChance = 0
				d.Constants.specialVisitorChance = 1
			end)
			local s = newState(1, m)
			s.gold = 100000
			exec(s, { type = "HireStart" }, T0, m)
			local idx, cand = nil, nil
			for i, c in s.hireSession.candidates do
				if c.kind == "unique" then
					idx, cand = i, c
					break
				end
			end
			expect(cand ~= nil).toBeTruthy()
			local u = m.uniques[cand.uniqueId]
			expect(table.find(cand.giftIds, u.exclusiveGiftId) ~= nil).toBeTruthy()
			exec(s, { type = "HirePick", candidateIndex = idx }, T0, m)
			local r = exec(s, { type = "HireChoose", which = "current" }, T0, m)
			expect(r.ok).toBeTruthy()
			local adv = s.adventurers[r.events[1].uid]
			expect(adv.giftIds).toEqual(ExclusiveGift.uniqueGiftIds(u))
			expect(adv.giftIds[#adv.giftIds]).toBe(u.exclusiveGiftId)
		end)
		it(
			"D-165 D-174 マスターデータの検証（専用の印・持ち主は1人・枠・パーティ効果）",
			function()
				-- partyEffect は専用ギフトだけ
				expect(has(
					errorsOf(function(d)
						d.Gifts[1].partyEffect = { kind = "chestMult", value = 1.2 }
					end),
					"Gifts[1].partyEffect"
				)).toBeTruthy()
				-- 効果の種類は移動・宝箱だけ
				expect(has(
					errorsOf(function(d)
						withExclusive(d)
						d.Gifts[#d.Gifts].partyEffect = { kind = "expMult", value = 2 }
					end),
					"partyEffect.kind"
				)).toBeTruthy()
				-- 移動は 0〜1、宝箱は 1 以上
				expect(has(
					errorsOf(function(d)
						withExclusive(d, { travel = 1.5, chest = 0.5 })
					end),
					"partyEffect.value"
				)).toBeTruthy()
				-- exclusiveGiftId は専用ギフトを指す
				expect(has(
					errorsOf(function(d)
						d.Uniques[1].exclusiveGiftId = d.Gifts[1].id
					end),
					"Uniques[1].exclusiveGiftId"
				)).toBeTruthy()
				-- 持ち主は1人だけ
				expect(has(
					errorsOf(function(d)
						withExclusive(d)
						d.Uniques[3].exclusiveGiftId = "gift_test_ex_chest"
					end),
					"Uniques[3].exclusiveGiftId"
				)).toBeTruthy()
				-- giftIds と合わせて giftMax まで
				expect(has(
					errorsOf(function(d)
						withExclusive(d)
						d.Uniques[1].giftIds = { "gift_swift", "gift_lucky", "gift_sturdy", "gift_guide" }
					end),
					"giftMax"
				)).toBeTruthy()
				-- 専用ギフトは giftIds（一般の冒険者・ユニークの固定ギフト）に書かない
				expect(has(
					errorsOf(function(d)
						withExclusive(d)
						d.StarterSet.adventurers[1].giftIds = { "gift_test_ex_chest" }
					end),
					"StarterSet.adventurers[1].giftIds"
				)).toBeTruthy()
				-- テスト用の専用ギフトの形は通る（専用ギフトは weight・effect を省ける）
				expect(errorsOf(function(d)
					withExclusive(d)
				end)).toBe("")
			end
		)
		it("D-174 同じ効果はパーティ内で重ねない（一番大きい1つだけ）", function()
			local m = Fixtures.master(function(d)
				withExclusive(d, { chest = 1.5, travel = 0.8 })
				table.insert(d.Gifts, {
					id = "gift_test_ex_chest2",
					name = "テスト専用・宝箱2",
					nameEn = "Test Gift",
					exclusive = true,
					partyEffect = { kind = "chestMult", value = 1.2 },
				})
				table.insert(d.Gifts, {
					id = "gift_test_ex_travel2",
					name = "テスト専用・移動2",
					nameEn = "Test Gift",
					exclusive = true,
					partyEffect = { kind = "travelMult", value = 0.9 },
				})
				d.Uniques[3].exclusiveGiftId = "gift_test_ex_chest2"
			end)
			local pe = ExclusiveGift.partyEffects({
				{ giftIds = { "gift_test_ex_chest2", "gift_test_ex_travel2" } },
				{ giftIds = { "gift_test_ex_chest", "gift_test_ex_travel" } },
				{ giftIds = { "gift_test_ex_chest" } },
			}, m)
			expect(pe.chestMult).toBe(1.5)
			expect(pe.chestGiftId).toBe("gift_test_ex_chest")
			expect(pe.travelMult).toBe(0.8)
			expect(pe.travelGiftId).toBe("gift_test_ex_travel")
			expect(ExclusiveGift.partyEffects({ { giftIds = { "gift_lucky" } } }, m)).toEqual({
				travelMult = 1,
				chestMult = 1,
			})
		end)
		it(
			"D-174 D-173 D-471 移動は片道秒に掛け、宝箱は数に掛ける（途中ログインでも元の宝箱と一緒に持ち帰る）",
			function()
				local s = newState(1, exMaster)
				local base = Party.snapshots(s, 1, exMaster)
				local function simulate(seed: number, gifts: { string }?): any
					local members = base
					if gifts then
						members = Game._deepClone(base)
						for _, g in gifts do
							table.insert(members[1].giftIds, g)
						end
					end
					return Expedition.simulate(
						{ seed = seed, departAt = T0, dungeonId = "dng_graveyard", members = members },
						exMaster
					)
				end
				local seed = 1
				while #simulate(seed).rewards.chests == 0 do
					seed += 1
				end
				local a = simulate(seed)
				local b = simulate(seed, { "gift_test_ex_chest" }) -- ×2（整数なので乱数を引かない）
				expect(#b.rewards.chests).toBe(2 * #a.rewards.chests)
				expect(b.partyChests).toBe(#a.rewards.chests)
				expect(b.partyEffectGiftIds).toEqual({ "gift_test_ex_chest" })
				expect(a.partyChests).toBe(nil)
				expect(b.engineVersion).toBe(Expedition.ENGINE_VERSION)
				-- 増えた箱は元の箱の直後に同じランクで並ぶ（D-471）。元の箱の番号（partyChestSources）はその前の番号
				for k, c in a.rewards.chests do
					expect(b.rewards.chests[2 * k - 1].rank).toBe(c.rank)
					expect(b.rewards.chests[2 * k].rank).toBe(c.rank)
					expect(b.partyChestSources[k]).toBe(2 * k - 1)
				end
				-- 増えた箱は、元の箱を拾ったフロアの範囲に入る（探索の再生の宝箱の数にその場で出る：D-471）
				for k, f in a.floors do
					local fb = b.floors[k]
					local n = f.gained.chestTo - f.gained.chestFrom + 1
					expect(fb.gained.chestTo - fb.gained.chestFrom + 1).toBe(2 * n)
					if n > 0 then
						expect(fb.chestBonus).toEqual({ { kind = "party", giftId = "gift_test_ex_chest", count = n } })
					else
						expect(fb.chestBonus).toBe(nil)
					end
				end
				-- 途中ログイン（D-186）：持ち帰る元の宝箱の分だけ、増えた宝箱も持ち帰る
				for k = 1, #a.floors - 1 do
					local f = a.floors[k]
					local at = f.startOffset + f.duration
					expect(#Expedition.rewardsAt(b, at, K).rewards.chests).toBe(
						2 * #Expedition.rewardsAt(a, at, K).rewards.chests
					)
				end
				-- 移動
				local c = simulate(seed, { "gift_test_ex_travel" })
				expect(c.travelSeconds < a.travelSeconds).toBeTruthy()
				local d = simulate(seed, { "gift_test_ex_travel", "gift_test_ex_travel" })
				expect(d.travelSeconds).toBe(c.travelSeconds) -- 重ねない
			end
		)
		it("D-472 留守番の探索（noChestBonus）は宝箱を増やす効果を掛けない", function()
			local s = newState(1, exMaster)
			local members = Game._deepClone(Party.snapshots(s, 1, exMaster))
			table.insert(members[1].giftIds, "gift_test_ex_chest")
			local function simulate(seed: number, noBonus: boolean?, gift: boolean): any
				return Expedition.simulate({
					seed = seed,
					departAt = T0,
					dungeonId = "dng_graveyard",
					members = if gift then members else Party.snapshots(s, 1, exMaster),
					noChestBonus = noBonus,
				}, exMaster)
			end
			local seed = 1
			while #simulate(seed, nil, false).rewards.chests == 0 do
				seed += 1
			end
			local plain = simulate(seed, nil, false)
			local offline = simulate(seed, true, true)
			expect(#offline.rewards.chests).toBe(#plain.rewards.chests)
			expect(offline.partyChests).toBe(nil)
			for k, f in offline.floors do
				expect(f.chestBonus).toBe(nil)
				expect(f.gained.chestTo).toBe(plain.floors[k].gained.chestTo)
			end
			-- 効果は掛かる探索（オンライン）では増える
			expect(#simulate(seed, nil, true).rewards.chests).toBe(2 * #plain.rewards.chests)
		end)
	end)

	describe("フレンドの宝箱（D-157, D-430、06章 §20）", function()
		-- フレンドの宝箱が報酬の何箱分か。宝箱1つ＝装備1つ（D-479）なので、1箱は格ごとの数の箱で届く
		local function friendChests(s: any): number
			local drop = master.raw.LootTables.chest.dropCountByRank
			local n = 0
			for rank, c in s.chests[Friend.PILE] or {} do
				expect(c % drop[rank]).toBe(0)
				n += c // drop[rank]
			end
			return n
		end
		-- 時計をためる（同じサーバーにフレンドがいる想定で、オンラインの advance を進める）
		local function fill(s: any, now: number, friends: number?): number
			local later = now + K.friendRewardIntervalSeconds
			Game.advance(s, ctx(later, nil, friends or 1))
			return later
		end
		it(
			"D-430 押すと押したときのフレンドの数だけ special:friend の宝箱がその場で入る（5人まで・ゴールドなし）",
			function()
				for n = 1, 7 do
					local s = newState()
					local now = fill(s, T0, n)
					local gold = s.gold
					local r = exec(s, { type = "ClaimFriendReward" }, now, nil, n)
					expect(r.ok).toBeTruthy()
					local want = math.min(n, K.friendRewardMaxFriends) * K.friendRewardChestsPerFriend
					expect(friendChests(s)).toBe(want)
					expect(r.events[1].type).toBe("FriendReward")
					expect(r.events[1].friendCount).toBe(math.min(n, K.friendRewardMaxFriends))
					expect(s.gold).toBe(gold) -- ゴールドはやめた（D-430 ⑤）
					expect(#s.inbox).toBe(0) -- 受け取り箱には入れない
				end
				expect(K.friendRewardMaxFriends).toBe(5)
				expect(K.friendRewardIntervalSeconds).toBe(300)
				expect(Friend.chestCount(0, master)).toBe(0)
			end
		)
		it(
			"D-430 数は押したときの人数（たまる間に多くいても、押したときの人数）",
			function()
				local s = newState()
				local now = fill(s, T0, 4)
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 2).ok).toBeTruthy()
				expect(friendChests(s)).toBe(2 * K.friendRewardChestsPerFriend)
			end
		)
		it(
			"D-157 D-430 同じサーバーに友達がいなければ押せない（たまっていても）",
			function()
				local s = newState()
				local now = fill(s, T0, 1)
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 0).error).toBe("NO_FRIEND")
				expect(exec(s, { type = "ClaimFriendReward" }, now).error).toBe("NO_FRIEND")
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 1).ok).toBeTruthy()
			end
		)
		it(
			"D-430 時計はフレンドがいる間だけ進み、いないと止まって続きから。受け取れる間は貯めない",
			function()
				local s = newState()
				local iv = K.friendRewardIntervalSeconds
				expect(exec(s, { type = "ClaimFriendReward" }, T0, nil, 1).error).toBe("FRIEND_NOT_READY")
				Game.advance(s, ctx(T0 + 100, nil, 1))
				expect(s.friend.progress).toBe(100)
				Game.advance(s, ctx(T0 + 1000, nil, 0)) -- いない間は進まない
				expect(s.friend.progress).toBe(100)
				local ev = Game.advance(s, ctx(T0 + 1000 + iv - 101, nil, 1))
				expect(s.friend.progress).toBe(iv - 1)
				expect(exec(s, { type = "ClaimFriendReward" }, T0 + 1000 + iv - 101, nil, 1).error).toBe(
					"FRIEND_NOT_READY"
				)
				local ready = false
				for _, e in ev do
					ready = ready or e.type == "FriendRewardReady"
				end
				expect(ready).toBe(false)
				ev = Game.advance(s, ctx(T0 + 1000 + iv + 5000, nil, 1)) -- 長く空けても1回分だけ
				expect(s.friend.progress).toBe(iv)
				for _, e in ev do
					ready = ready or e.type == "FriendRewardReady"
				end
				expect(ready).toBe(true) -- 受け取れるようになった瞬間に知らせる（状態を送るきっかけ）
				local now = T0 + 1000 + iv + 5000
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 3).ok).toBeTruthy()
				expect(s.friend.progress).toBe(0)
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 3).error).toBe("FRIEND_NOT_READY")
			end
		)
		it("D-430 D-161 留守中（offline の advance）は数えない", function()
			local s = newState()
			Game.advance(s, { now = T0 + 3 * 3600, master = master, online = false, friendCount = 3 })
			expect(s.friend.progress).toBe(0)
		end)
		it(
			"D-157 D-168 1日の上限まで。上限の間は時計も進めない。日の区切りで戻る",
			function()
				local s = newState()
				local now = T0
				for _ = 1, K.friendRewardDailyCap do
					now = fill(s, now, 1)
					expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 1).ok).toBeTruthy()
				end
				expect(Calendar.dayIndex(now)).toBe(Calendar.dayIndex(T0)) -- 同じ日のうちに上限まで押せる値
				now = fill(s, now, 1)
				expect(s.friend.progress).toBe(0)
				expect(Game.query.friend(s, now, 1, master).blocker).toBe("DAILY_LIMIT")
				local tomorrow = Calendar.nextDayStart(now)
				Game.advance(s, ctx(tomorrow, nil, 1))
				now = fill(s, tomorrow, 1)
				expect(exec(s, { type = "ClaimFriendReward" }, now, nil, 1).ok).toBeTruthy()
				expect(s.friend.todayCount).toBe(1)
			end
		)
		it("D-430 画面用の見込み（Game.query.friend）", function()
			local s = newState()
			local q = Game.query.friend(s, T0, 7, master)
			expect(q.progress).toBe(0)
			expect(q.interval).toBe(K.friendRewardIntervalSeconds)
			expect(q.chests).toBe(K.friendRewardMaxFriends * K.friendRewardChestsPerFriend)
			expect(q.blocker).toBe("FRIEND_NOT_READY")
			expect(Game.query.friend(s, T0, 0, master).blocker).toBe("NO_FRIEND")
		end)
		it(
			"D-157 友達の数はクライアントから受け取らない（サーバーが ctx で渡す）",
			function()
				expect({ Protocol.validateCommand({ type = "ClaimFriendReward" }) }).toEqual({ true, nil })
				expect((Protocol.validateCommand({ type = "ClaimFriendReward", friendCount = 3 }))).toBe(false)
				expect(CommandText.parse("friend 2")).toEqual({ type = "ClaimFriendReward" })
				expect({ Protocol.validateCommand(CommandText.parse("friend") :: any) }).toEqual({ true, nil })
			end
		)
	end)

	-- 招待された人を進み具合（referralProgressCondition：転生回数の累計が count 回以上）に届かせる（D-192, D-195）
	local function reachProgress(s: any)
		s.stats.rebirths = K.referralProgressCondition.count
	end

	describe("紹介（D-157, D-180）", function()
		it("D-157 紹介の報酬はサーバー専用（クライアントからは受け付けない）", function()
			expect(Protocol.SERVER_ONLY.GrantReferral).toBe(true)
			expect((Protocol.validateCommand({ type = "GrantReferral", role = "invitee", userId = 1 }))).toBe(false)
		end)
		it("D-157 招待された側は1回だけ、受け取り箱へ", function()
			local s = newState()
			reachProgress(s) -- 進み具合に届いてから（D-192）
			local r = exec(s, { type = "GrantReferral", role = "invitee", userId = 10 })
			expect(r.ok).toBeTruthy()
			expect(#s.inbox).toBe(1)
			expect(s.inbox[1].source).toBe("referral")
			expect(exec(s, { type = "GrantReferral", role = "invitee", userId = 10 }).error).toBe("ALREADY_REWARDED")
			local tickets = s.items.itm_slot_ticket or 0
			expect(exec(s, { type = "ClaimInbox" }).ok).toBeTruthy()
			expect(s.items.itm_slot_ticket).toBe(tickets + K.referralRewards.invitee.items.itm_slot_ticket)
		end)
		it("D-157 D-168 招待した側は相手1人ごと・週の上限まで。週の区切りで戻る", function()
			local s = newState()
			for i = 1, K.referralWeeklyCap do
				expect(exec(s, { type = "GrantReferral", role = "inviter", userId = i }).ok).toBeTruthy()
			end
			expect(exec(s, { type = "GrantReferral", role = "inviter", userId = 1 }).error).toBe("ALREADY_REWARDED")
			expect(exec(s, { type = "GrantReferral", role = "inviter", userId = 100 }).error).toBe("WEEKLY_LIMIT")
			expect(#s.inbox).toBe(K.referralWeeklyCap)
			local nextWeek = Calendar.nextWeekStart(T0)
			expect(exec(s, { type = "GrantReferral", role = "inviter", userId = 100 }, nextWeek).ok).toBeTruthy()
		end)
		it(
			"D-180 届け物を受け取り箱へ入れる。同じ id の届け物は二度受け取らない",
			function()
				local s = newState()
				local d = { id = "referral:42", kind = "referral", fromUserId = 42, at = T0 }
				local changed, events = Game.grantDelivery(s, d, ctx(T0))
				expect(changed).toBe(true)
				expect(events[1].type).toBe("ReferralGranted")
				expect(#s.inbox).toBe(1)
				expect(s.referral.claimedDeliveries["referral:42"]).toBe(true)
				-- サーバーが届け物を消す前に落ちて、同じ届け物がもう一度来た
				local before = Game._deepClone(s)
				local again, events2 = Game.grantDelivery(s, d, ctx(T0 + 60))
				expect(again).toBe(false)
				expect(events2).toEqual({})
				expect(s).toEqual(before)
				-- 知らない種類・形の違うものは何もしない
				expect((Game.grantDelivery(s, { id = "x:1", kind = "nope", fromUserId = 1, at = T0 }, ctx(T0)))).toBe(
					false
				)
				expect((Game.grantDelivery(s, {} :: any, ctx(T0)))).toBe(false)
				expect(s).toEqual(before)
			end
		)
		it(
			"D-180 招待された側に「招待した人へ届けた」の印を持てる（同じ招待で2回届けない）",
			function()
				local s = newState()
				expect(Friend.inviterDelivered(s)).toBe(false)
				expect(Friend.markInviterDelivered(s)).toBe(true)
				expect(Friend.inviterDelivered(s)).toBe(true)
				expect(Friend.markInviterDelivered(s)).toBe(false)
			end
		)
		it(
			"D-192 D-195 Friend.referralProgressReached：転生回数の累計が referralProgressCondition.count 回以上で届く",
			function()
				expect(K.referralProgressCondition.kind).toBe("rebirthsTotal")
				local s = newState()
				expect(Friend.referralProgressReached(s, master)).toBe(false)
				s.adventurers[s.parties[1].slots[1]].level = 20 -- レベルだけでは届かない
				expect(Friend.referralProgressReached(s, master)).toBe(false)
				reachProgress(s)
				expect(Friend.referralProgressReached(s, master)).toBe(true)
				-- 回数の条件はマスターデータで変えられる。今いる冒険者の rebirthCount では数えない（D-195）
				local m2 = Fixtures.master(function(d)
					d.Constants.referralProgressCondition = { kind = "rebirthsTotal", count = 2 }
				end)
				local s2 = newState(1, m2)
				s2.adventurers[s2.parties[1].slots[1]].rebirthCount = 3
				expect(Friend.referralProgressReached(s2, m2)).toBe(false)
				s2.stats.rebirths = 1
				expect(Friend.referralProgressReached(s2, m2)).toBe(false)
				s2.stats.rebirths = 2
				expect(Friend.referralProgressReached(s2, m2)).toBe(true)
				-- 状態は変えない
				local before = Game._deepClone(s)
				Friend.referralProgressReached(s, master)
				expect(s).toEqual(before)
			end
		)
		it(
			"D-192 招待された側の報酬は進み具合に届くまで渡さない（PROGRESS_NOT_REACHED、状態は変えない）",
			function()
				local s = newState()
				local before = Game._deepClone(s)
				expect(exec(s, { type = "GrantReferral", role = "invitee", userId = 10 }).error).toBe(
					"PROGRESS_NOT_REACHED"
				)
				expect(s).toEqual(before)
				reachProgress(s)
				local r = exec(s, { type = "GrantReferral", role = "invitee", userId = 10 })
				expect(r.ok).toBeTruthy()
				expect(r.events[1].role).toBe("invitee")
				-- 中身はステータススロットチケット
				expect(s.inbox[1].rewards.items).toEqual(K.referralRewards.invitee.items)
				expect(K.referralRewards.invitee.items.itm_slot_ticket > 0).toBeTruthy()
				expect(K.referralRewards.inviter.items.itm_slot_ticket > 0).toBeTruthy()
			end
		)
		it("D-192 進み具合の条件はマスターデータで検証する", function()
			expect(has(
				errorsOf(function(d)
					d.Constants.referralProgressCondition = { kind = "guildLevel", count = 1 }
				end),
				"Constants.referralProgressCondition.kind"
			)).toBeTruthy()
			expect(has(
				errorsOf(function(d)
					d.Constants.referralProgressCondition = { kind = "rebirthsTotal", count = 0 }
				end),
				"Constants.referralProgressCondition.count"
			)).toBeTruthy()
			expect(has(
				errorsOf(function(d)
					d.Constants.referralProgressCondition = nil
				end),
				"Constants.referralProgressCondition"
			)).toBeTruthy()
		end)
	end)

	describe("セーブの移行 version 8 → 9（M7b-4 後半）", function()
		local function v8State(m: any): any
			local s = newState(1, m)
			s.version = 8
			s.friend, s.referral = nil, nil
			return s
		end
		it("D-157 D-180 フレンドボタン・紹介の状態を初期値で足す", function()
			local s = Migration.migrate(v8State(master), master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.friend).toEqual(Friend.newState())
			expect(s.referral).toEqual(Friend.newReferralState())
			-- 新規のセーブも同じ初期値
			local n = newState()
			expect(n.version).toBe(Migration.CURRENT)
			expect(n.friend).toEqual(Friend.newState())
			expect(n.referral).toEqual(Friend.newReferralState())
			-- JSON にして戻しても動く
			local decoded = serde.decode("json", serde.encode("json", s))
			expect(exec(decoded, { type = "ClaimFriendReward" }, T0, nil, 1).error).toBe("FRIEND_NOT_READY") -- D-430：時計は 0 から
		end)
		it(
			"D-177 D-185 既存のユニークに専用ギフトを足す。枠がいっぱいなら giftIds の先頭と入れ替える",
			function()
				local s = v8State(exMaster)
				local garrett = addUnique(s, "uni_garrett", exMaster)
				local lyra = addUnique(s, "uni_lyra", exMaster)
				-- 専用ギフトを持つ前の旧版の形にする
				garrett.giftIds = { "gift_sturdy", "gift_swift", "gift_lucky", "gift_guide" }
				lyra.giftIds = { "gift_lucky" }
				local general = s.adventurers.adv_1
				local generalGifts = table.clone(general.giftIds)
				Migration.migrate(s, exMaster)
				expect(s.adventurers[garrett.uid].giftIds).toEqual({
					"gift_test_ex_chest",
					"gift_swift",
					"gift_lucky",
					"gift_guide",
				})
				expect(s.adventurers[lyra.uid].giftIds).toEqual({ "gift_lucky", "gift_test_ex_travel" })
				expect(s.adventurers.adv_1.giftIds).toEqual(generalGifts)
			end
		)
		it("D-177 専用ギフトを持つユニークがいなければ何も変えない", function()
			local s = v8State(master)
			local adv = addUnique(s, "uni_garrett", master)
			local gifts = table.clone(adv.giftIds)
			Migration.migrate(s, master)
			expect(s.adventurers[adv.uid].giftIds).toEqual(gifts)
		end)
		it("D-177 移行には master が要る（無ければ何も変えずに失敗する）", function()
			local s = v8State(master)
			local before = Game._deepClone(s)
			expect(function()
				Migration.migrate(s)
			end).toThrow("master")
			expect(s).toEqual(before)
		end)
	end)
end
