--!strict
-- 消費アイテムの入手先（D-328 商人のチケットの在庫、D-329 手鏡・ロケットの入手先、D-330 指南書は宝箱だけ）とセーブの移行（v19 → v20）
local Calendar = require("../src/core/Calendar")
local Events = require("../src/core/Events")
local Game = require("../src/core/Game")
local MapEvent = require("../src/core/MapEvent")
local MasterData = require("../src/core/MasterData")
local Merchant = require("../src/core/Merchant")
local Migration = require("../src/core/Migration")
local Rng = require("../src/core/Rng")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600
local MIRROR = "itm_potion_appearance_change"
local LOCKET = "itm_potion_appearance_keep"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master(Fixtures.ungateEvents) -- 商人・レイドの動きは解放の条件なしで見る
	-- 宝箱のイベント1回のその場の品（宝箱1つ＝装備1つにしたので、指南書・売却用は箱の外で入る：Events.rollExtras）
	local function eventItems(d: any, rng: any): any
		local rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 }
		Events.rollExtras({
			members = {},
			dungeon = d,
			rng = rng,
			K = master.K,
			rewards = rewards,
			giftTriggers = {},
			loot = master.raw.LootTables.chest,
		}, master.rarityCount)
		return rewards
	end
	local K = master.K

	local function ctx(now: number, m: any?): any
		return { now = now, master = m or master, online = true }
	end
	local function hasMirrorOrLocket(items: any?): boolean
		return items ~= nil and (items[MIRROR] ~= nil or items[LOCKET] ~= nil)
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
	-- 古い墓地へ出して、踏破で帰る seed の状態と帰還のイベントを返す
	local function firstClearRun(m: any): (any, { any })
		for seed = 1, 50 do
			local s = Game.newState(m, seed, T0)
			local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx(T0, m))
			assert(r.ok, r.error)
			local e = Game.query.expeditionOf(s, 1)
			if e.log.result == "clear" then
				local events = Game.advance(s, ctx(e.returnAt, m))
				return s, events
			end
		end
		error("50 seed で踏破できなかった")
	end

	describe("D-328 旅の商人のチケットは在庫制", function()
		it(
			"D-328 D-329 商人で売るのはチケットだけ（手鏡・ロケットは売らない）。在庫は1回の数以上",
			function()
				for _, row in K.merchantSupplies do
					expect(row.itemId ~= MIRROR and row.itemId ~= LOCKET).toBe(true)
					expect(row.stock >= row.count).toBe(true)
				end
			end
		)
		it("D-328 在庫が1回の数より少ないとマスターデータの検証で止まる", function()
			local d = Fixtures.clone(Data)
			d.Constants.merchantSupplies[1].stock = 0
			local found = false
			for _, i in MasterData.validate(d) do
				if i.level == "error" and string.find(i.path, "merchantSupplies", 1, true) then
					found = true
				end
			end
			expect(found).toBe(true)
		end)
		it("D-328 旧版（D-325）で true が入っている品の行は売り切れとして扱う", function()
			local s = Game.newState(master, 1, T0)
			s.gold = 10 ^ 9
			local slot = MapEvent.slotOf(T0, K)
			while MapEvent.eventAt(slot, master).kind ~= "merchant" do
				slot += 1
			end
			local r = Game.execute(
				s,
				{ type = "DispatchEvent", partyIndex = 1, eventSlot = slot },
				ctx(MapEvent.startOf(slot, K))
			)
			assert(r.ok, r.error)
			local e = Merchant.expeditionFor(s, slot)
			local goods = Merchant.offers(s, slot, master)
			local idx = nil
			for i, g in goods do
				if g.supply then
					idx = i
				end
			end
			assert(idx, "数量限定の品がない")
			e.bought[idx] = true
			expect(Merchant.supplyLeft(goods[idx], e.bought[idx])).toBe(0)
			expect(
				Game.execute(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = idx }, ctx(e.arriveAt)).error
			).toBe("ALREADY_BOUGHT")
		end)
	end)

	describe("D-329 手鏡・ロケットの入手先", function()
		it(
			"D-329 ダンジョンの初回踏破で手鏡・ロケットが1個ずつ入る（2回目の踏破では入らない）",
			function()
				local fc = K.firstClearRewards.items
				expect(fc[MIRROR]).toBe(1)
				expect(fc[LOCKET]).toBe(1)
				local s, events = firstClearRun(master)
				local ev = eventsOf(events, "FirstClear")[1]
				expect(ev.dungeonId).toBe("dng_graveyard")
				expect(ev.items[MIRROR]).toBe(1)
				expect(s.items[MIRROR]).toBe(1)
				expect(s.items[LOCKET]).toBe(1)
				-- オンラインの帰還なら、帰還の獲得に見せるための記録が付く。開けても二重には入らない
				expect(s.parties[1].haul.items[MIRROR]).toBe(1)
				expect(s.parties[1].haul.items[LOCKET]).toBe(1)
				local claimAt = ev.at
				local claim = Game.execute(s, { type = "ClaimHaul", partyIndex = 1 }, ctx(claimAt))
				expect(claim.ok).toBe(true)
				expect(claim.events[1].items[MIRROR]).toBe(1)
				expect(s.items[MIRROR]).toBe(1)
				expect(s.items[LOCKET]).toBe(1)
				-- 2回目の踏破：初回踏破の報酬は入らない
				for _ = 1, 30 do
					local now = s.lastSeenAt or T0
					local q = Game.query.expeditionOf(s, 1)
					if q then
						now = q.returnAt
						Game.advance(s, ctx(now))
					end
					local r =
						Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx(now))
					if not r.ok then
						break
					end
					local e = Game.query.expeditionOf(s, 1)
					local evs = Game.advance(s, ctx(e.returnAt))
					expect(#eventsOf(evs, "FirstClear")).toBe(0)
					if e.log.result == "clear" then
						break
					end
				end
				expect(s.items[MIRROR]).toBe(1)
				expect(s.items[LOCKET]).toBe(1)
			end
		)
		it(
			"D-329 手鏡はプレイ時間報酬の30分の段で1個（ほかの段には手鏡・ロケットはない）",
			function()
				local mirrors = 0
				for _, step in master.playtimeRewards do
					local items = step.rewards.items or {}
					if step.minutes == 30 then
						expect(items[MIRROR]).toBe(1)
					end
					mirrors += items[MIRROR] or 0
					expect(items[LOCKET]).toBe(nil)
				end
				expect(mirrors).toBe(1) -- 1日1個
			end
		)
		it(
			"D-434 D-332 クエスト：手鏡はデイリーの全部達成1・ウィークリーの量のお題1・全部達成3、ロケットは日数のお題1・全部達成2。デイリーのお題にはない。ログインボーナスは最初の7日に手鏡2・ロケット1",
			function()
				expect(K.questDailyBonus.items[MIRROR]).toBe(1)
				expect(K.questDailyBonus.items[LOCKET]).toBe(nil)
				expect(K.questWeeklyBonus.items[MIRROR]).toBe(3)
				expect(K.questWeeklyBonus.items[LOCKET]).toBe(2)
				for _, q in master.raw.Quests do
					local items = q.rewards.items or {}
					if q.period == "daily" then
						expect(hasMirrorOrLocket(items)).toBe(false)
					elseif q.kind == "dailyBonusDays" then
						expect(items[LOCKET]).toBe(1)
						expect(items[MIRROR]).toBe(nil)
					else
						expect(items[MIRROR]).toBe(1)
						expect(items[LOCKET]).toBe(nil)
					end
				end
				local mirrors, lockets = 0, 0
				for _, day in master.raw.LoginBonus.days do
					mirrors += (day.items or {})[MIRROR] or 0
					lockets += (day.items or {})[LOCKET] or 0
				end
				expect(mirrors).toBe(2)
				expect(lockets).toBe(1)
				expect(hasMirrorOrLocket(master.raw.LoginBonus.fallback.items)).toBe(false)
			end
		)
		it("D-329 D-330 宝箱のイベントから手鏡・ロケットは出ない（指南書だけ）", function()
			local d = master.dungeons.gdg_azure_tomb -- 指南書がまれに出るのは蒼き大墳墓（D-446）
			local rng = Rng.new(7)
			local manuals = 0
			for _ = 1, 20000 do
				local c = eventItems(d, rng)
				for itemId, n in c.items do
					expect(itemId ~= MIRROR and itemId ~= LOCKET).toBe(true)
					if string.sub(itemId, 1, 15) == "itm_potion_job_" then
						manuals += n
					end
				end
			end
			expect(manuals > 0).toBe(true)
		end)
		it(
			"D-446 職業の指南書は大型ダンジョンの宝箱のイベントだけから出る（通常のダンジョンからは出ない）",
			function()
				local rng = Rng.new(11)
				for _, d in master.dungeonList do
					for _ = 1, 3000 do
						local c = eventItems(d, rng)
						for itemId in c.items do
							expect(string.sub(itemId, 1, 15) == "itm_potion_job_").toBe(false)
						end
					end
				end
				-- 蒼き大墳墓の宝箱は8職すべてから出る。ほかの大型の箱からは出ない
				-- （世界樹は走破ごとの1冊、塔と時空の歪みは新しいジョブを決めてから足す）
				local tomb = master.dungeons.gdg_azure_tomb
				local seen: { [string]: boolean } = {}
				for _ = 1, 40000 do
					local c = eventItems(tomb, rng)
					for itemId in c.items do
						seen[itemId] = true
					end
				end
				-- 今の8職は全部出る。上位ジョブ（D-449）は大墳墓からは出ない（塔・時空の歪みの走破だけ）
				for _, j in master.raw.Jobs do
					local got = seen["itm_potion_job_" .. string.gsub(j.id, "^job_", "")] == true
					expect(got).toBe(not j.isUpper)
				end
				for _, id in { "gdg_cursed_world_tree", "gdg_fallen_angel_tower", "gdg_rift_of_time" } do
					for _ = 1, 3000 do
						local c = eventItems(master.dungeons[id], rng)
						for itemId in c.items do
							expect(string.sub(itemId, 1, 15) == "itm_potion_job_").toBe(false)
						end
					end
				end
			end
		)
		it(
			"D-448 蒼き大墳墓の宝箱のイベントの指南書は、基本職（重み3）がレア職（重み1）より出やすい",
			function()
				local tomb = master.dungeons.gdg_azure_tomb
				local basic = { warrior = true, thief = true, mage = true, priest = true }
				local rng = Rng.new(23)
				local nBasic, nRare = 0, 0
				for _ = 1, 60000 do
					local c = eventItems(tomb, rng)
					for itemId, n in c.items do
						local job = string.match(itemId, "^itm_potion_job_(.+)$")
						if job then
							if basic[job] then
								nBasic += n
							else
								nRare += n
							end
						end
					end
				end
				expect(nBasic + nRare > 200).toBe(true)
				expect(nBasic / (nBasic + nRare)).toBeCloseTo(0.75, 0.06)
			end
		)
		it(
			"D-329 D-413 レアダンジョンからの帰還で手鏡・ロケット。1日それぞれ dailyCap 個まで",
			function()
				-- 確率を1にして、上限だけを確かめる
				local m = Fixtures.master(function(dd)
					for _, row in dd.Constants.rareDungeonDrops do
						row.chance = 1
					end
				end)
				local caps = {}
				for _, row in m.K.rareDungeonDrops do
					expect(row.dailyCap >= 1).toBe(true)
					caps[row.itemId] = row.dailyCap
				end
				expect(caps[MIRROR] ~= nil and caps[LOCKET] ~= nil).toBe(true) -- 手鏡とロケット（D-413）
				local s = Game.newState(m, 1, T0)
				local slot = MapEvent.slotOf(T0, m.K)
				local drops = {}
				local day = nil
				local function countDrops(evs: { any })
					for _, ev in eventsOf(evs, "RareDrop") do
						if Calendar.dayIndex(ev.at) == day then
							drops[ev.itemId] = (drops[ev.itemId] or 0) + 1
						end
					end
				end
				for _ = 1, 400 do
					slot += 1
					if MapEvent.eventAt(slot, m).kind == "rareDungeon" then
						local at = MapEvent.startOf(slot, m.K)
						day = day or Calendar.dayIndex(at)
						if Calendar.dayIndex(at) ~= day then
							break
						end
						local q = Game.query.expeditionOf(s, 1)
						if q then
							if q.returnAt > at then
								continue
							end
							countDrops(Game.advance(s, ctx(q.returnAt, m)))
						end
						local r =
							Game.execute(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, ctx(at, m))
						if r.ok then
							local e = Game.query.expeditionOf(s, 1)
							countDrops(Game.advance(s, ctx(e.returnAt, m)))
						end
					end
				end
				for itemId, cap in caps do
					expect(drops[itemId]).toBe(cap) -- その日の分は上限まで（何回帰っても増えない）
				end
			end
		)
	end)

	describe("D-329 帰還の獲得の記録（手鏡・ロケット）", function()
		it(
			"D-329 開けないまま次の冒険へ出たら、記録は受け取り箱へ移さず消す（アイテムは手持ちのまま）",
			function()
				local s, events = firstClearRun(master)
				local now = eventsOf(events, "FirstClear")[1].at
				expect(s.parties[1].haul.items[MIRROR]).toBe(1)
				local inboxBefore = #s.inbox
				local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx(now))
				expect(r.ok).toBe(true)
				expect(s.parties[1].haul).toBe(nil)
				for i = inboxBefore + 1, #s.inbox do
					expect(hasMirrorOrLocket(s.inbox[i].rewards.items)).toBe(false)
				end
				expect(s.items[MIRROR]).toBe(1)
				expect(s.items[LOCKET]).toBe(1)
			end
		)
	end)

	describe("D-331 入手の導線のクエリ", function()
		it("D-331 ① プレイ時間のクエリは次の段の報酬も返す", function()
			local s = Game.newState(master, 1, T0)
			local q = Game.query.playtime(s, master)
			expect(q.nextMinutes).toBe(master.playtimeRewards[1].minutes)
			expect(q.nextRewards).toBe(master.playtimeRewards[1].rewards)
		end)
		it("D-331 ③ 初回踏破の報酬は踏破するまで返し、踏破したら nil", function()
			local s = Game.newState(master, 1, T0)
			expect(Game.query.firstClearReward(s, "dng_ruins", master)).toBe(K.firstClearRewards)
			s.clearedDungeons.dng_ruins = true
			expect(Game.query.firstClearReward(s, "dng_ruins", master)).toBe(nil)
		end)
		it(
			"D-331 ④ レアドロップのクエリは今日あと何個出うるかを返す（日が変われば戻る）",
			function()
				local s = Game.newState(master, 1, T0)
				local total, counts = 0, {}
				for _, row in K.rareDungeonDrops do
					total += row.dailyCap
					counts[row.itemId] = row.dailyCap
				end
				local q = Game.query.rareDrop(s, T0, master)
				expect(q.left).toBe(total)
				expect(q.items[MIRROR]).toBe(1)
				s.rareDrop = { day = Calendar.dayIndex(T0), counts = counts }
				q = Game.query.rareDrop(s, T0, master)
				expect(q.left).toBe(0)
				expect(next(q.items)).toBe(nil)
				expect(Game.query.rareDrop(s, Calendar.nextDayStart(T0), master).left).toBe(total)
			end
		)
	end)

	describe("D-329 セーブの移行（v19 → v20）", function()
		it("D-329 すでに踏破したダンジョン1つにつき、初回踏破の報酬を配る", function()
			local s = Game.newState(master, 1, T0)
			s.version = 19
			s.clearedDungeons = { dng_graveyard = true, dng_ruins = true, dng_unknown = true }
			s.items[MIRROR] = 2
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.items[MIRROR]).toBe(2 + 2) -- 知らないダンジョンの分は配らない
			expect(s.items[LOCKET]).toBe(2)
		end)
	end)
end
