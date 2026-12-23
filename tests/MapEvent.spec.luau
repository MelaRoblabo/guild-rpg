--!strict
-- マップイベント（M7b-4 後半・担当B）：時間帯（D-152）、レアダンジョン（D-152, D-171, D-185）、
-- レイドボス（D-152, D-179, D-164）、旅の商人（D-152, D-167, D-175, D-179）、留守中（D-161）、セーブの移行
local serde = require("@lune/serde")

local Chest = require("../src/core/Chest")
local CommandText = require("../src/core/CommandText")
local DailyTrait = require("../src/core/DailyTrait")
local EquipmentLook = require("../src/core/EquipmentLook")
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Hiring = require("../src/core/Hiring")
local Inventory = require("../src/core/Inventory")
local MapEvent = require("../src/core/MapEvent")
local MasterData = require("../src/core/MasterData")
local Merchant = require("../src/core/Merchant")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local Power = require("../src/core/Power")
local Protocol = require("../src/core/Protocol")
local Raid = require("../src/core/Raid")
local Data = require("../src/data")
local ChestBonus = require("./helpers/ChestBonus")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	-- 報酬の1箱が、格ごとの数の箱（宝箱1つ＝装備1つ：D-479）で何箱分入ったか。各ランクの数は格ごとの数で割り切れる
	local function oldBoxes(s: any, pileKey: string): number
		local drop = Fixtures.master().raw.LootTables.chest.dropCountByRank
		local n = 0
		for rank, c in s.chests[pileKey] or {} do
			expect(c % drop[rank]).toBe(0)
			n += c // drop[rank]
		end
		return n
	end
	local master = Fixtures.master(Fixtures.ungateEvents) -- 商人・レイドの動きは解放の条件なしで見る
	local K = master.K

	local function ctx(now: number, online: boolean?, m: any?)
		return { now = now, master = m or master, online = if online == nil then true else online }
	end
	local function exec(s: any, cmd: any, now: number, m: any?): any
		return Game.execute(s, cmd, ctx(now, true, m))
	end
	local function newState(seed: number?, m: any?)
		return Game.newState(m or master, seed or 1, T0)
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
	-- T0 以降で最初の、その種類の時間帯
	local function findSlot(kind: string, m: any?): number
		local mm = m or master
		local slot = MapEvent.slotOf(T0, mm.K)
		while MapEvent.eventAt(slot, mm).kind ~= kind do
			slot += 1
		end
		return slot
	end
	-- レイドのダメージが入り終わる時刻（D-423：着いて、ボスとの戦闘を最後のターンまで流し終わった時刻。倒せばもっと早い）
	local function hitBy(at: number, m: any): number
		return at + m.K.raidTravelSeconds + m.K.raidBattleTurns * m.K.replaySecondsPerTurn
	end
	local function startOf(slot: number): number
		return MapEvent.startOf(slot, K)
	end
	-- パーティ1を商人へ送り、その派遣の記録を返す（D-274）
	local function sendToMerchant(s: any, slot: number, at: number?): any
		local r = Game.execute(
			s,
			{ type = "DispatchEvent", partyIndex = 1, eventSlot = slot },
			{ now = at or MapEvent.startOf(slot, K), master = master, online = true }
		)
		assert(r.ok, r.error)
		return Merchant.expeditionFor(s, slot)
	end
	-- パーティ2を足し、新しく雇った4人を入れる
	local function addParty(s: any, m: any?)
		local mm = m or master
		local i = #s.parties + 1
		s.parties[i] = { index = i, slots = Party.newSlots(), autoRepeat = nil }
		s.expansions.partySlots = i
		for slot = 1, 4 do
			local uid = `adv_{s.nextUid}`
			s.nextUid += 1
			s.adventurers[uid] = Hiring.newAdventurer(uid, {
				name = "x",
				gender = "m",
				appearanceId = "chr_m_nor_phy_01",
				jobId = "job_warrior",
				giftIds = {},
			}, { str = 20, mag = 1, agi = 10, dex = 5, hp = 60 }, T0, mm)
			s.parties[i].slots[slot] = uid
		end
		return i
	end
	local function clearUpTo(s: any, n: number)
		for i = 1, n do
			s.clearedDungeons[master.dungeonList[i].id] = true
			s.unlockedDungeons[master.dungeonList[i].id] = true
		end
	end
	local function pileTotal(s: any, pileKey: string): number
		local n = 0
		for _, c in s.chests[pileKey] or {} do
			n += c
		end
		return n
	end
	-- 受け取り箱のうちレイドの件（ログインボーナスなども届くので分ける）
	local function raidInbox(s: any): { any }
		local out = {}
		for _, entry in s.inbox do
			if entry.source == "raid" then
				table.insert(out, entry)
			end
		end
		return out
	end
	local function expeditionOf(s: any, partyIndex: number): any
		return Game.query.expeditionOf(s, partyIndex)
	end

	describe("D-480 商人・レイドの解放（序盤は出さない）", function()
		local gated = Fixtures.master()
		local function firstSlot(kind: string): number
			local slot = MapEvent.slotOf(T0, gated.K)
			while MapEvent.eventAt(slot, gated).kind ~= kind do
				slot += 1
			end
			return slot
		end
		local function gateOf(kind: string): string
			for _, k in gated.raw.MapEvents.kinds do
				if k.kind == kind then
					return k.unlockAfterDungeon
				end
			end
			error(kind)
		end
		it("D-480 商人は罠の遺跡、レイドは騎士の古城の踏破から（データ）", function()
			expect(gateOf("merchant")).toBe("dng_ruins")
			expect(gateOf("raid")).toBe("dng_castle")
			expect(gated.dungeons.dng_ruins.tier).toBe(2)
			expect(gated.dungeons.dng_castle.tier).toBe(4)
		end)
		for _, kind in { "merchant", "raid" } do
			it(
				`D-480 {kind}：解放のダンジョンを踏破するまではその時間帯はイベントなし。出発・購入もできない`,
				function()
					local slot = firstSlot(kind)
					local s = Game.newState(gated, 1, T0)
					local ev = MapEvent.eventAt(slot, gated, s)
					expect(ev.kind).toBe("none")
					expect(MapEvent.check(slot, kind, MapEvent.startOf(slot, gated.K) + 1, gated, s)).toBe(
						"EVENT_NOT_ACTIVE"
					)
					local r = Game.execute(
						s,
						{ type = "DispatchEvent", partyIndex = 1, eventSlot = slot },
						{ now = MapEvent.startOf(slot, gated.K) + 1, master = gated, online = true }
					)
					expect(r.ok).toBe(false)
					-- 1つ手前のダンジョンまででは、まだ出ない
					local need = gated.dungeons[gateOf(kind)]
					for _, d in gated.dungeonList do
						if d.tier < need.tier then
							s.clearedDungeons[d.id] = true
						end
					end
					expect(MapEvent.eventAt(slot, gated, s).kind).toBe("none")
					s.clearedDungeons[need.id] = true
					expect(MapEvent.eventAt(slot, gated, s).kind).toBe(kind)
					expect(MapEvent.check(slot, kind, MapEvent.startOf(slot, gated.K) + 1, gated, s)).toBe(nil)
				end
			)
		end
		it(
			"D-480 レアダンジョンは最初から出る。管理者が出したイベント（D-306）は解放に関係なく出る",
			function()
				local s = Game.newState(gated, 1, T0)
				local slot = firstSlot("rareDungeon")
				expect(MapEvent.eventAt(slot, gated, s).kind).toBe("rareDungeon")
				local now = MapEvent.startOf(firstSlot("raid"), gated.K) + 5
				local ev = MapEvent.force(s, "mev_merchant", now, gated)
				expect(ev.kind).toBe("merchant")
			end
		)
		it("D-480 予告（status.next）も解放していない種類は出さない", function()
			local s = Game.newState(gated, 1, T0)
			local slot = firstSlot("merchant")
			local now = MapEvent.startOf(slot, gated.K) - 30
			local st = MapEvent.status(now, gated, s)
			expect(st.next.kind).toBe("none")
		end)
	end)

	describe("マップイベントの時間帯（D-152、06章 §12）", function()
		it("D-152 5分ごとに1つ。出発できるのは出てから3分間、1分前に予告", function()
			local slot = MapEvent.slotOf(T0 + 10, K)
			expect(slot).toBe(math.floor((T0 + 10) / K.mapEventIntervalSeconds))
			local q = Game.query.mapEvent(startOf(slot) + 10, master)
			expect(q.current.eventSlot).toBe(slot)
			expect(q.current.open).toBe(true)
			expect(q.current.closesIn).toBe(K.mapEventWindowSeconds - 10)
			expect(q.next).toBe(nil) -- 予告の前
			expect(q.nextAt).toBe(startOf(slot + 1))
			-- 3分を過ぎたら締め切り、残り1分で次の予告
			local q2 = Game.query.mapEvent(startOf(slot) + K.mapEventWindowSeconds, master)
			expect(q2.current.open).toBe(false)
			expect(q2.current.closesIn).toBe(0)
			expect(q2.next).toBe(nil)
			local q3 = Game.query.mapEvent(startOf(slot + 1) - K.mapEventNoticeSeconds, master)
			expect(q3.next.eventSlot).toBe(slot + 1)
			expect(q3.next.startsIn).toBe(K.mapEventNoticeSeconds)
			expect(q3.next.kind).toBe(MapEvent.eventAt(slot + 1, master).kind)
		end)
		it(
			"D-152 種類・場所・時刻は calendarSeed と時間帯の番号で全員共通（プレイヤーの seed に依らない）",
			function()
				local slot = MapEvent.slotOf(T0, K)
				for i = 0, 20 do
					local a = MapEvent.eventAt(slot + i, master)
					local b = MapEvent.eventAt(slot + i, master)
					expect(a).toEqual(b)
					expect(master.mapEventKinds[a.kindId] ~= nil).toBe(true)
				end
				-- calendarSeed を変えると並びが変わる
				local other = Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Constants.calendarSeed = 12345
				end)
				local same = 0
				for i = 0, 40 do
					if MapEvent.eventAt(slot + i, master).kind == MapEvent.eventAt(slot + i, other).kind then
						same += 1
					end
				end
				expect(same < 41).toBe(true)
			end
		)
		it("D-152 3種類（レアダンジョン・レイドボス・旅の商人）がどれも出る", function()
			local seen = {}
			local slot = MapEvent.slotOf(T0, K)
			for i = 0, 200 do
				seen[MapEvent.eventAt(slot + i, master).kind] = true
			end
			expect(seen.rareDungeon).toBe(true)
			expect(seen.raid).toBe(true)
			expect(seen.merchant).toBe(true)
		end)
		it("D-152 種類の割合が 0 の種類は出ない", function()
			local m = Fixtures.master(function(d)
				Fixtures.ungateEvents(d)
				for _, e in d.Constants.mapEventKindWeights do
					e.weight = if e.id == "mev_merchant" then 1 else 0
				end
			end)
			local slot = MapEvent.slotOf(T0, m.K)
			for i = 0, 30 do
				expect(MapEvent.eventAt(slot + i, m).kind).toBe("merchant")
			end
		end)
	end)

	describe("DispatchEvent の受付（D-152, D-179）", function()
		it(
			"D-152 締め切り後・過ぎた時間帯は EVENT_WINDOW_CLOSED、まだの時間帯は EVENT_NOT_ACTIVE（D-274：商人へは出発できる）",
			function()
				local slot = findSlot("rareDungeon")
				local s = newState()
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot) - 1).error).toBe(
					"EVENT_NOT_ACTIVE"
				)
				expect(
					exec(
						s,
						{ type = "DispatchEvent", partyIndex = 1, eventSlot = slot },
						startOf(slot) + K.mapEventWindowSeconds
					).error
				).toBe("EVENT_WINDOW_CLOSED")
				expect(
					exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot + 1) + 1).error
				).toBe("EVENT_WINDOW_CLOSED")
				local m = findSlot("merchant")
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = m }, startOf(m) - 1).error).toBe(
					"EVENT_NOT_ACTIVE"
				)
				-- 締め切りの1秒前は出発できる
				expect(
					exec(
						s,
						{ type = "DispatchEvent", partyIndex = 1, eventSlot = slot },
						startOf(slot) + K.mapEventWindowSeconds - 1
					).ok
				).toBe(true)
			end
		)
		it("D-152 探索中・空のパーティは出発できない", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			expect(exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, startOf(slot)).ok).toBe(
				true
			)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).error).toBe(
				"PARTY_BUSY"
			)
			local s2 = newState()
			s2.parties[1].slots = Party.newSlots()
			expect(exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).error).toBe(
				"PARTY_EMPTY"
			)
		end)
	end)

	describe("レアダンジョン（D-152, D-171, D-185）", function()
		it(
			"D-152 D-171 強さは踏破済みの一番深いダンジョン、宝箱の山は1段上の special:rare",
			function()
				local s = newState()
				expect(MapEvent.rareDungeonTarget(s, master)).toEqual({
					dungeonId = "dng_graveyard",
					pileKey = "special:rare:dng_graveyard",
				}) -- まだどこも踏破していなければ古い墓地（D-187）
				clearUpTo(s, 2)
				expect(MapEvent.rareDungeonTarget(s, master)).toEqual({
					dungeonId = "dng_ruins",
					pileKey = "special:rare:dng_tower",
				})
			end
		)
		it(
			"D-185 D-407 天空の玉座の後は深層の山。最後のダンジョンを踏破した後は相当ダンジョンも最後のまま",
			function()
				local s = newState()
				clearUpTo(s, 12)
				expect(MapEvent.rareDungeonTarget(s, master)).toEqual({
					dungeonId = "dng_sky_throne",
					pileKey = "special:rare:dng_deep_iron_fortress",
				})
				clearUpTo(s, #master.dungeonList)
				local last = master.dungeonList[#master.dungeonList].id
				expect(MapEvent.rareDungeonTarget(s, master)).toEqual({
					dungeonId = last,
					pileKey = "special:rare:" .. last,
				})
			end
		)
		it("D-152 出発し、宝箱は special:rare の山に入る。日替わりの特性は当てない", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			clearUpTo(s, 1)
			local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot) + 5)
			expect(r.ok).toBe(true)
			local ev = eventsOf(r.events, "EventDispatched")[1]
			expect(ev.kind).toBe("rareDungeon")
			expect(ev.pileKey).toBe("special:rare:dng_ruins")
			local e = expeditionOf(s, 1)
			expect(e.dungeonId).toBe("dng_graveyard")
			expect(e.eventSlot).toBe(slot)
			expect(e.dailyTraitId).toBe(nil)
			expect(e.log.chestMult).toBe(K.rareDungeonChestMult)
			local n = #e.log.rewards.chests
			Game.advance(s, ctx(e.returnAt))
			exec(s, { type = "ClaimHaul", partyIndex = 1 }, e.returnAt) -- パーティが持つ宝箱を山へ（D-302）
			expect(Chest.pileTotal(s, "special:rare:dng_ruins")).toBe(n)
			expect(Chest.pileTotal(s, "dng_graveyard")).toBe(0)
		end)
		it(
			"D-304 祠が地図に出ているのは、出発できる間と、パーティが帰り道に入るまで（曲の切り替えに使う）",
			function()
				local slot = findSlot("rareDungeon")
				local s = newState()
				clearUpTo(s, 1)
				local function slots(now: number): { number }
					local out = {}
					for _, x in Game.query.rarePresence(s, now, master) do
						table.insert(out, x.eventSlot)
					end
					return out
				end
				expect(slots(startOf(slot))[1]).toBe(slot)
				local closeAt = Game.query.mapEventAt(slot, master, s).closeAt
				expect(#slots(closeAt)).toBe(0) -- 誰も送っていなければ、締め切りで消える
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, closeAt - 1)
				local e = expeditionOf(s, 1)
				local leaves = e.returnAt - e.log.travelSeconds
				expect(leaves > closeAt).toBe(true)
				expect(slots(leaves - 1)[1]).toBe(slot) -- 締め切りの後も、中にいる間は出ている
				for _, x in slots(leaves) do
					expect(x ~= slot).toBe(true) -- 帰り道に入ったら消える
				end
			end
		)
		it(
			"D-152 D-173 D-471 宝箱の数は rareDungeonChestMult 倍（端数は確率で切り上げ）。倍率があってもなくても元の箱と本体の乱数は同じ",
			function()
				local s = newState()
				local snaps = Party.snapshots(s, 1, master)
				local base, more, total = 0, 0, 0
				for seed = 1, 200 do
					local input = { seed = seed, departAt = T0, dungeonId = "dng_graveyard", members = snaps }
					local plain = Expedition.simulate(input, master)
					local withMult = table.clone(input)
					withMult.chestMult = 1.5
					local rare = Expedition.simulate(withMult, master)
					-- 増やす前の宝箱は同じ（倍率の判定は別の乱数の流れ：D-471）。増えた箱は元の箱の直後で同じランク
					local ranks = {}
					for _, c in plain.rewards.chests do
						table.insert(ranks, c.rank)
					end
					expect(ChestBonus.originalRanks(rare)).toEqual(ranks)
					expect(rare.result).toBe(plain.result)
					expect(rare.rewards.exp).toEqual(plain.rewards.exp)
					local extra = ChestBonus.extraBySource(rare)
					for src, n in extra do
						for k = 1, n do
							expect(rare.rewards.chests[src + k].rank).toBe(rare.rewards.chests[src].rank)
						end
					end
					expect(#rare.rewards.chests).toBe(#plain.rewards.chests + (rare.eventChests or 0))
					expect(#rare.eventChestSources).toBe(rare.eventChests)
					base += #plain.rewards.chests
					more += rare.eventChests or 0
					total += #rare.rewards.chests
					expect(plain.eventChests).toBe(nil)
				end
				-- 1個あたり 50% で +1
				expect(more / base > 0.4 and more / base < 0.6).toBe(true)
				expect(total).toBe(base + more)
				-- 2倍なら必ずちょうど2倍
				local log2 = Expedition.simulate(
					{ seed = 3, departAt = T0, dungeonId = "dng_graveyard", members = snaps, chestMult = 2 },
					master
				)
				expect(log2.eventChests * 2).toBe(#log2.rewards.chests)
			end
		)
		it("D-152 1パーティ1回まで。別のパーティは出発できる", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			local p2 = addParty(s)
			local at = startOf(slot)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
			-- 同じパーティは同じ時間帯に2回目は出られない（探索中より先に判定する）
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at + 1).error).toBe(
				"EVENT_ALREADY_JOINED"
			)
			expect(exec(s, { type = "DispatchEvent", partyIndex = p2, eventSlot = slot }, at + 1).ok).toBe(true)
			expect(s.rareDungeonSlots["1"]).toBe(slot)
			-- 次のレアダンジョンの時間帯では、古い分は捨てられてまた出られる
			local slot2 = slot + 1
			while MapEvent.eventAt(slot2, master).kind ~= "rareDungeon" do
				slot2 += 1
			end
			local s2 = newState()
			s2.rareDungeonSlots = { ["1"] = slot }
			expect(exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot2 }, startOf(slot2)).ok).toBe(
				true
			)
			expect(s2.rareDungeonSlots).toEqual({ ["1"] = slot2 })
		end)
		it("D-152 同じ時間帯に2回目は EVENT_ALREADY_JOINED", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			s.rareDungeonSlots = { ["1"] = slot }
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).error).toBe(
				"EVENT_ALREADY_JOINED"
			)
		end)
		it("D-152 出発したパーティはイベントが消えても最後まで探索する", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			local at = startOf(slot) + K.mapEventWindowSeconds - 1
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
			local e = expeditionOf(s, 1)
			expect(e.returnAt > MapEvent.closeOf(slot, K)).toBe(true)
			Game.advance(s, ctx(MapEvent.closeOf(slot, K) + 1))
			expect(expeditionOf(s, 1) ~= nil).toBe(true)
			local ev = eventsOf(Game.advance(s, ctx(e.returnAt)), "ExpeditionReturned")[1]
			expect(ev.eventSlot).toBe(slot)
			expect(ev.pileKey).toBe("special:rare:dng_graveyard")
		end)
		it("D-179 DispatchEvent もクエストの探索の回数に数える", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			Game.advance(s, ctx(startOf(slot)))
			local before = {}
			for i, q in s.quests.daily.entries do
				before[i] = q.progress
			end
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).ok).toBe(true)
			for i, q in s.quests.daily.entries do
				local row = master.quests[q.questId]
				if row.kind == "expeditions" then
					expect(q.progress).toBe(before[i] + 1)
				else
					expect(q.progress).toBe(before[i])
				end
			end
		end)
		it("D-171 ないダンジョンのレアダンジョンの山は開けられない", function()
			local s = newState(1)
			Chest.add(s, "special:rare:dng_nowhere", 1, 3)
			expect(exec(s, { type = "OpenChests", pileKey = "special:rare:dng_nowhere" }).error).toBe("PILE_NOT_FOUND")
		end)
	end)

	describe("レアダンジョンの片道（D-399）", function()
		it(
			"D-399 片道は水晶の祠の場所の距離で出し、強さのダンジョンの距離・キャンプは使わない",
			function()
				-- 強さのダンジョン（古い墓地）に遠い距離とキャンプを持たせても、片道は祠の場所の距離のまま
				local m = Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Dungeons[1].distance = 20
					d.Dungeons[1].campSeconds = 30
				end)
				local slot = findSlot("rareDungeon", m)
				local s = newState(nil, m)
				local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot) + 5, m)
				expect(r.ok).toBe(true)
				local e = expeditionOf(s, 1)
				expect(e.dungeonId).toBe("dng_graveyard")
				local place = MapEvent.eventAt(slot, m).placeId
				local road = table.clone(m.dungeons.dng_graveyard)
				road.distance = MapEvent.placeDistance(place, m)
				road.campSeconds = nil
				local snaps = Party.snapshots(s, 1, m)
				expect(e.log.travelSeconds).toBe((Formulas.travelSeconds(snaps, road, m.K)))
				expect(e.log.campSeconds).toBe(nil)
				expect(e.log.totalSeconds).toBe(e.log.travelSeconds * 2 + e.log.replaySeconds)
				expect(Game.query.rareDungeon(s, slot, m).distance).toBe(road.distance)
			end
		)
		it("D-399 道のりを差し替えても戦闘・宝箱は同じ（時間だけずれる）", function()
			local s = newState()
			local snaps = Party.snapshots(s, 1, master)
			local input = { seed = 3, departAt = T0, dungeonId = "dng_graveyard", members = snaps }
			local plain = Expedition.simulate(input, master)
			local near = table.clone(input)
			near.travelDistance = 0.5
			local a = Expedition.simulate(near, master)
			expect(a.result).toBe(plain.result)
			expect(#a.floors).toBe(#plain.floors)
			expect(#a.rewards.chests).toBe(#plain.rewards.chests)
			expect(a.travelSeconds < plain.travelSeconds).toBe(true)
			expect(a.floors[1].startOffset).toBe(plain.floors[1].startOffset - (plain.travelSeconds - a.travelSeconds))
		end)
	end)

	describe("レイドボス（D-152, D-179, D-164）", function()
		-- HP を決めやすくしたマスターデータ
		local function raidMaster(hpMult: number): any
			return Fixtures.master(function(d)
				Fixtures.ungateEvents(d)
				d.Constants.raidHpMult = hpMult
				d.Constants.raidHpSpread = { min = 1, max = 1 }
			end)
		end
		it(
			"D-152 HP はプレイヤーごと（seed と時間帯）。式は仮：一番深い踏破ダンジョンの base.hp × 倍率 × ばらつき",
			function()
				local slot = findSlot("raid")
				local a, b = newState(1), newState(2)
				local hpA = Raid.hp(a, slot, master)
				expect(Raid.hp(a, slot, master)).toBe(hpA)
				local d = master.dungeonList[1]
				expect(hpA >= math.floor(d.base.hp * K.raidHpMult * K.raidHpSpread.min)).toBe(true)
				expect(hpA <= math.floor(d.base.hp * K.raidHpMult * K.raidHpSpread.max)).toBe(true)
				local differs = false
				for i = 0, 10 do
					differs = differs or Raid.hp(a, slot + i, master) ~= Raid.hp(b, slot + i, master)
				end
				expect(differs).toBe(true)
				local m = raidMaster(2)
				clearUpTo(a, 3)
				expect(Raid.hp(a, slot, m)).toBe(math.floor(master.dungeonList[3].base.hp * 2))
			end
		)
		it(
			"D-152 ダメージは出発時に計算し（全員の攻撃力の合計 × raidDamagePerAtk）、到着時刻に入れる",
			function()
				local m = raidMaster(100)
				local slot = findSlot("raid", m)
				local s = newState(1, m)
				local snaps = Party.snapshots(s, 1, m)
				local atk = 0
				for _, sn in snaps do
					atk += sn.atk
				end
				local at = startOf(slot) + 3
				local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				expect(r.ok).toBe(true)
				local e = expeditionOf(s, 1)
				expect(e.raidDamage).toBe(math.floor(atk * m.K.raidDamagePerAtk))
				expect(e.arriveAt).toBe(at + m.K.raidTravelSeconds)
				-- D-423：着いてからボスとの戦闘を流し、流し終わった時刻にダメージを入れる。帰りはその分遅れる
				expect(e.log.replaySeconds).toBe(m.K.raidBattleTurns * m.K.replaySecondsPerTurn) -- 倒せない HP なので最後のターンまで
				expect(Raid.hitAt(e)).toBe(e.arriveAt + e.log.replaySeconds)
				expect(e.returnAt).toBe(at + m.K.raidTravelSeconds * 2 + e.log.replaySeconds)
				-- 出発後に装備を外しても、ダメージは変わらない（結果は出発時に決まる）
				local adv = s.adventurers[s.parties[1].slots[1]]
				adv.equipment.weapon = nil
				Game.advance(s, ctx(Raid.hitAt(e) - 1, true, m))
				expect(s.raid.damage).toBe(0)
				local evs = Game.advance(s, ctx(Raid.hitAt(e), true, m))
				expect(s.raid.damage).toBe(e.raidDamage)
				expect(eventsOf(evs, "RaidHit")[1].damage).toBe(e.raidDamage)
				expect(s.raid.defeated).toBe(false)
				expect(#raidInbox(s)).toBe(0) -- 討伐できなければ宝箱はない
				Game.advance(s, ctx(e.returnAt, true, m))
				expect(expeditionOf(s, 1)).toBe(nil)
			end
		)
		it(
			"D-179 合計が HP を超えたら討伐。参加したパーティごとにレアな宝箱を1つ受け取り箱へ",
			function()
				local m0 = raidMaster(1)
				local slot = findSlot("raid", m0)
				local s0 = newState(1, m0)
				local p2 = addParty(s0, m0)
				local d1 = Raid.damage(Party.snapshots(s0, 1, m0), m0.K)
				local d2 = Raid.damage(Party.snapshots(s0, p2, m0), m0.K)
				-- 1パーティでは届かず、2パーティで超える HP にする
				local hp = math.max(d1, d2) + 1
				local m = Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Constants.raidHpMult = hp / d.Dungeons[1].base.hp
					d.Constants.raidHpSpread = { min = 1, max = 1 }
				end)
				local s = newState(1, m)
				addParty(s, m)
				expect(Raid.hp(s, slot, m) <= d1 + d2 - 1).toBe(true)
				local at = startOf(slot)
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m).ok).toBe(true)
				expect(exec(s, { type = "DispatchEvent", partyIndex = p2, eventSlot = slot }, at + 30, m).ok).toBe(true)
				-- 同じパーティは2回出られない
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at + 31, m).error).toBe(
					"EVENT_ALREADY_JOINED"
				)
				local evs = Game.advance(s, ctx(hitBy(at, m), true, m))
				expect(s.raid.defeated).toBe(false)
				expect(#raidInbox(s)).toBe(0)
				evs = Game.advance(s, ctx(hitBy(at + 30, m), true, m))
				expect(s.raid.defeated).toBe(true)
				expect(#eventsOf(evs, "RaidDefeated")).toBe(1)
				local rr = eventsOf(evs, "RaidReward")
				expect(#rr).toBe(1) -- 討伐の時点で着いていた2パーティ分を1回で知らせる
				expect(rr[1].count).toBe(2)
				-- D-356：オンライン中は受け取り箱へ入れず、受け取り待ちにためてウィンドウで受け取る
				expect(#raidInbox(s)).toBe(0)
				expect(s.raidPending.count).toBe(2)
				local claimed = exec(s, { type = "ClaimRaidReward" }, at + 200, m)
				expect(claimed.ok).toBe(true)
				expect(oldBoxes(s, "special:raid")).toBe(2) -- 1パーティ1箱分（格ごとの数の箱：宝箱1つ＝装備1つ）
				expect(s.raidPending).toBe(nil)
				expect(exec(s, { type = "ClaimRaidReward" }, at + 201, m).error).toBe("NOTHING_TO_CLAIM")
			end
		)
		it(
			"D-479 レイドの宝箱は届いたときにランクと箱の数を決め、ウィンドウに出す数と受け取る箱の数が同じ（ランクは要約に出さない）",
			function()
				for _, claim in { true, false } do
					local m = raidMaster(0.01)
					local slot = findSlot("raid", m)
					local s = newState(1, m)
					local p2 = addParty(s, m)
					local at = startOf(slot)
					exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
					exec(s, { type = "DispatchEvent", partyIndex = p2, eventSlot = slot }, at + 30, m)
					Game.advance(s, ctx(hitBy(at + 30, m), true, m))
					expect(s.raidPending.count).toBe(2)
					local v = Protocol.view(s, m)
					expect(string.find(serde.encode("json", v.raidPending.chests), '"rank"', 1, true)).toBe(nil)
					local shown = 0
					for _, c in v.raidPending.chests do
						shown += c.count
					end
					expect(oldBoxes(s, "special:raid")).toBe(0)
					local before = pileTotal(s, "special:raid")
					if claim then
						expect(exec(s, { type = "ClaimRaidReward" }, at + 200, m).ok).toBe(true)
					else
						expect(exec(s, { type = "DismissRaidReward" }, at + 200, m).ok).toBe(true)
						expect(#raidInbox(s)).toBe(1) -- 決めた箱は1件にまとめる
						exec(s, { type = "ClaimInbox" }, at + 201, m)
					end
					expect(pileTotal(s, "special:raid") - before).toBe(shown)
					expect(oldBoxes(s, "special:raid")).toBe(2)
				end
			end
		)
		it("D-179 討伐の後に到着したパーティにも宝箱が1つ", function()
			local m = raidMaster(0.01)
			local slot = findSlot("raid", m)
			local s = newState(1, m)
			local p2 = addParty(s, m)
			local at = startOf(slot)
			exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
			Game.advance(s, ctx(hitBy(at, m), true, m))
			expect(s.raid.defeated).toBe(true)
			expect(s.raidPending.count).toBe(1)
			expect(exec(s, { type = "DispatchEvent", partyIndex = p2, eventSlot = slot }, at + 100, m).ok).toBe(true)
			local evs = Game.advance(s, ctx(hitBy(at + 100, m), true, m))
			expect(#eventsOf(evs, "RaidDefeated")).toBe(0)
			expect(s.raidPending.count).toBe(2)
		end)
		it(
			"D-412 倒したら段位が1上がり、倒せなければ据え置き。宝箱は倒した段位の表で引く",
			function()
				local m = raidMaster(0.01)
				local slot = findSlot("raid", m)
				local s = newState(1, m)
				expect(Raid.rank(s)).toBe(1)
				s.raidRank = 10
				local at = startOf(slot)
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				expect(s.raid.rank).toBe(10)
				local evs = Game.advance(s, ctx(hitBy(at, m), true, m))
				local d = eventsOf(evs, "RaidDefeated")[1]
				expect(d.rank).toBe(10)
				expect(d.nextRank).toBe(11)
				expect(s.raidRank).toBe(11)
				expect(s.raidPending.rank).toBe(10)
				expect(exec(s, { type = "ClaimRaidReward" }, at + 200, m).ok).toBe(true)
				expect(oldBoxes(s, "special:raid")).toBe(1)
				-- 倒せない：据え置き
				local hard = raidMaster(1000)
				local slot2 = findSlot("raid", hard)
				local s2 = newState(1, hard)
				s2.raidRank = 4
				local at2 = startOf(slot2)
				exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot2 }, at2, hard)
				Game.advance(s2, ctx(hitBy(at2, hard), true, hard))
				expect(s2.raid.defeated).toBe(false)
				expect(s2.raidRank).toBe(4)
			end
		)
		it("D-412 HP は段位ごとに × raidRankHpMult。query は段位を返す", function()
			local m = raidMaster(2)
			local slot = findSlot("raid", m)
			local s = newState(1, m)
			local base = master.dungeonList[1].base.hp
			expect(Raid.hp(s, slot, m)).toBe(math.floor(base * 2))
			s.raidRank = 3
			expect(Raid.hp(s, slot, m)).toBe(math.floor(base * 2 * m.K.raidRankHpMult ^ 2))
			expect(Game.query.raid(s, slot, m).rank).toBe(3)
		end)
		it("D-412 宝箱の表：段位1は今の表、7段目は段位10から・8段目は段位20から", function()
			local row = master.specialChests["special:raid"]
			expect(Chest.raidWeights(1, master)).toBe(row.rarityWeights)
			expect((Chest.raidWeights(9, master)[7] or 0)).toBe(0)
			expect(Chest.raidWeights(10, master)[7] > 0).toBe(true)
			expect((Chest.raidWeights(19, master)[8] or 0)).toBe(0)
			expect(Chest.raidWeights(20, master)[8] > 0).toBe(true)
			expect(Raid.chestSpec(20, 2, master).chests[1].rarityWeights).toBe(Chest.raidWeights(20, master))
		end)
		it(
			"D-412 宝箱のアイテムレベル：最後に倒した段位の raidRankItemLevelEvery ごとに1つ深い（最後のダンジョンまで）",
			function()
				local s = newState()
				local list = master.dungeonList
				local every = K.raidRankItemLevelEvery
				expect(Chest.raidDungeon(s, master)).toBe(list[1])
				s.raidRank = every + 1 -- 最後に倒したのは every 段位
				expect(Chest.raidDungeon(s, master)).toBe(list[1])
				s.raidRank = every + 2
				expect(Chest.raidDungeon(s, master)).toBe(list[2])
				clearUpTo(s, 3)
				expect(Chest.raidDungeon(s, master)).toBe(list[4])
				expect((Chest.pileSource("special:raid", s, master) :: any).dungeon).toBe(list[4])
				s.raidRank = 10000
				expect(Chest.raidDungeon(s, master)).toBe(list[#list])
				expect((Chest.pileSource("special:raid", s, master) :: any).rarityWeights).toBe(
					Chest.raidWeights(9999, master)
				)
			end
		)
		it(
			"D-413 統計: レアダンジョンは種類の重み 1（レイド 1・商人 6 の中で約1/8）。宝箱の倍率は3",
			function()
				local n, rare = 4000, 0
				local slot = MapEvent.slotOf(T0, K)
				for i = 1, n do
					if MapEvent.eventAt(slot + i, master).kind == "rareDungeon" then
						rare += 1
					end
				end
				local total = 0
				for _, w in K.mapEventKindWeights do
					total += w.weight
				end
				expect(K.mapEventKindWeights[1].id).toBe("mev_rare_dungeon")
				expect(K.mapEventKindWeights[1].weight).toBe(1)
				expect(rare / n).toBeCloseTo(1 / total, 0.03)
				expect(K.rareDungeonChestMult).toBe(3)
			end
		)
		it(
			"D-356 レイドの報酬：受け取らずに閉じたら受け取り箱へ。受け取らずにゲームを離れても受け取り箱へ",
			function()
				local m = raidMaster(0.01)
				local slot = findSlot("raid", m)
				local s = newState(1, m)
				local at = startOf(slot)
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				Game.advance(s, ctx(hitBy(at, m), true, m))
				expect(s.raidPending.count).toBe(1)
				local r = exec(s, { type = "DismissRaidReward" }, at + 120, m)
				expect(r.ok).toBe(true)
				expect(s.raidPending).toBe(nil)
				expect(#raidInbox(s)).toBe(1)
				-- 受け取り待ちのままゲームを離れた：次のログイン（留守の計算）で受け取り箱へ
				local s2 = newState(1, m)
				exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				Game.advance(s2, ctx(hitBy(at, m), true, m))
				s2.lastSavedAt = hitBy(at, m)
				Game.advance(s2, ctx(at + 3600, false, m))
				expect(s2.raidPending).toBe(nil)
				expect(#raidInbox(s2)).toBe(1)
			end
		)
		it(
			"D-152 レイドの状態は今の時間帯の分だけ。query は今の時間帯の HP の見込みを返す",
			function()
				local slot = findSlot("raid")
				local s = newState()
				s.raid = { eventSlot = slot - 1, hp = 1, damage = 5, defeated = true, parties = { 1 }, arrived = 1 }
				local q = Game.query.raid(s, slot, master)
				expect(q.damage).toBe(0)
				expect(q.defeated).toBe(false)
				expect(q.hp).toBe(Raid.hp(s, slot, master))
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).ok).toBe(
					true
				)
				expect(s.raid.eventSlot).toBe(slot)
				expect(s.raid.parties).toEqual({ 1 })
				expect(Game.query.raid(s, findSlot("merchant"), master)).toBe(nil)
			end
		)
		it(
			"D-423 ボスとの戦闘の記録：攻撃の合計は出発時のダメージ。攻撃力の割合で分け、ボスは誰も倒さない。乱数は使わない",
			function()
				local m = raidMaster(100)
				local slot = findSlot("raid", m)
				local s = newState(1, m)
				local counter = s.rngCounter
				local at = startOf(slot)
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				expect(s.rngCounter).toBe(counter)
				local e = expeditionOf(s, 1)
				local log = e.log
				expect(#log.floors).toBe(1)
				local f = log.floors[1]
				expect(f.kind).toBe("battle")
				expect(f.monsterId).toBe(m.K.raidBossMonsterId)
				expect(f.startOffset).toBe(m.K.raidTravelSeconds)
				expect(f.monsterStats.hp).toBe(s.raid.hp) -- 出発時の残り（まだ誰も入れていない）
				expect(#f.turns).toBe(m.K.raidBattleTurns)
				expect(f.outcome).toBe("timeout")
				local snaps = Party.snapshots(s, 1, m)
				local bySlot, total = {}, 0
				for _, turn in f.turns do
					for _, a in turn.actions do
						bySlot[a.slot] = (bySlot[a.slot] or 0) + a.amount
						total += a.amount
					end
				end
				expect(total).toBe(e.raidDamage)
				expect(f.turns[#f.turns].monsterHp).toBe(s.raid.hp - e.raidDamage)
				-- 攻撃力の多い人ほど多く削る
				table.sort(snaps, function(a, b)
					return a.atk > b.atk
				end)
				expect(bySlot[snaps[1].slot] >= bySlot[snaps[#snaps].slot]).toBe(true)
				for i, hp in f.hpAfter do
					expect(hp >= 1).toBe(true)
					expect(hp < Party.snapshots(s, 1, m)[i].maxHp).toBe(true) -- 1回は殴られる（6ターン・4人）
				end
			end
		)
		it(
			"D-423 残りの HP を削りきったら、そのターンで倒れて戦闘が終わる（そのぶん早く入る）",
			function()
				local m = raidMaster(0.01)
				local slot = findSlot("raid", m)
				local s = newState(1, m)
				local at = startOf(slot)
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m)
				local e = expeditionOf(s, 1)
				local f = e.log.floors[1]
				expect(f.outcome).toBe("win")
				expect(f.turns[#f.turns].monsterHp).toBe(0)
				expect(#f.turns < m.K.raidBattleTurns).toBe(true)
				expect(e.log.replaySeconds).toBe(#f.turns * m.K.replaySecondsPerTurn)
				Game.advance(s, ctx(Raid.hitAt(e), true, m))
				expect(s.raid.defeated).toBe(true)
			end
		)
		it("D-152 レイドの帰還は踏破に数えず、宝箱の山にも入れない", function()
			local slot = findSlot("raid")
			local s = newState()
			local at = startOf(slot)
			exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at)
			local e = expeditionOf(s, 1)
			local evs = Game.advance(s, ctx(e.returnAt))
			expect(#eventsOf(evs, "RaidReturned")).toBe(1)
			expect(#eventsOf(evs, "ExpeditionReturned")).toBe(0)
			expect(next(s.clearedDungeons)).toBe(nil)
			expect(Chest.total(s)).toBe(0)
		end)
	end)

	describe("旅の商人（D-152, D-167, D-175, D-179）", function()
		it(
			"D-152 品はプレイヤーごとに3〜5点。同じ seed・時間帯なら同じ（rngCounter を進めない）",
			function()
				local slot = findSlot("merchant")
				local s = newState(1)
				local counter = s.rngCounter
				local g = Merchant.goods(s, slot, master)
				expect(#g >= K.merchantItemCount.min and #g <= K.merchantItemCount.max).toBe(true)
				expect(Merchant.goods(s, slot, master)).toEqual(g)
				expect(s.rngCounter).toBe(counter)
				local differs = false
				for seed = 2, 6 do
					differs = differs or not Protocol.deepEqual(Merchant.goods(newState(seed), slot, master), g)
				end
				expect(differs).toBe(true)
			end
		)
		it(
			"D-152 アイテムレベル・レアリティは踏破済みの範囲まで。量を管理している品は売らない",
			function()
				local s = newState(7)
				clearUpTo(s, 3)
				local maxTier = master.dungeonList[3].tier
				local maxRarity = #master.dungeonList[3].chestRarityWeights
				local slot = MapEvent.slotOf(T0, K)
				for i = 0, 60 do
					for _, g in Merchant.goods(s, slot + i, master) do
						expect(g.item.itemLevel <= maxTier).toBe(true)
						expect(g.item.rarity <= maxRarity).toBe(true)
						expect(master.equipmentBases[g.item.baseId] ~= nil).toBe(true) -- 装備だけ
						expect(s.clearedDungeons[g.dungeonId]).toBe(true)
					end
				end
			end
		)
		it(
			"D-202 品は踏破した一番深いダンジョンとその1つ浅いダンジョンから引く（踏破が1つならそれ、未踏破なら古い墓地）",
			function()
				local list = master.dungeonList
				local slot = MapEvent.slotOf(T0, K)
				-- 未踏破：古い墓地だけ
				local s0 = newState(3)
				expect(Merchant.currentDungeonIds(s0, master)).toEqual({ list[1].id })
				-- 踏破が1つ：そのダンジョンだけ
				local s1 = newState(3)
				clearUpTo(s1, 1)
				expect(Merchant.currentDungeonIds(s1, master)).toEqual({ list[1].id })
				-- 6つ踏破：5番目と6番目だけ（並び順）
				local s6 = newState(3)
				clearUpTo(s6, 6)
				expect(K.merchantDungeonCount).toBe(2)
				expect(Merchant.currentDungeonIds(s6, master)).toEqual({ list[5].id, list[6].id })
				local seen = {}
				for i = 0, 80 do
					for _, g in Merchant.goods(s6, slot + i, master) do
						seen[g.dungeonId] = true
						expect(g.dungeonId == list[5].id or g.dungeonId == list[6].id).toBe(true)
						expect(g.item.rarity > 1).toBe(true) -- コモンは出ない（D-189）
					end
				end
				expect(seen[list[5].id] and seen[list[6].id]).toBe(true) -- どちらからも出る
				-- 飛び飛びに踏破していても、踏破済みの深い方から2つ
				local sg = newState(3)
				sg.clearedDungeons[list[1].id] = true
				sg.clearedDungeons[list[3].id] = true
				sg.clearedDungeons[list[7].id] = true
				expect(Merchant.currentDungeonIds(sg, master)).toEqual({ list[3].id, list[7].id })
			end
		)
		it(
			"D-474 D-505 商人の少し良い品（merchantUpgrade）：品ぞろえに必ず1品、平均より良い品がある（たいていは平均×min〜max）。ほかの品は変えない",
			function()
				local list = master.dungeonList
				local s = newState(11)
				clearUpTo(s, 6)
				local slot = MapEvent.slotOf(T0, K)
				local U = K.merchantUpgrade
				-- 平均を固定する（派遣したときに写した値）：6番目のダンジョンのレア+0 が真ん中に来る値
				local avgs = Merchant.powerAverages(s, master)
				for slotName, baseId in { weapon = "eq_wpn_sword", armor = "eq_arm_leather", sub = "eq_sub_buckler" } do
					local mid = { baseId = baseId, rarity = 3, grade = 0, itemLevel = list[6].tier }
					avgs[slotName] = Power.base(mid, master) / ((U.min + U.max) / 2)
				end
				local fake = { merchant = true, eventSlot = 0, dungeonIds = Merchant.currentDungeonIds(s, master) }
				s.expeditions.fake_merchant = fake
				local inRangeSlots = 0
				for i = 0, 40 do
					fake.eventSlot = slot + i
					fake.powerAverages = nil -- 写す前の版の記録：入れ替えない
					local plain = Merchant.goods(s, slot + i, master)
					fake.powerAverages = avgs
					local g = Merchant.goods(s, slot + i, master)
					expect(#g).toBe(#plain)
					local hit, better = 0, 0
					for k, x in g do
						local r = Power.base(x.item, master) / avgs[master.equipmentBases[x.item.baseId].slot]
						if r >= U.min and r <= U.max then
							hit += 1
						end
						if r > 1 then
							better += 1
						end
						if k < #g then
							expect(x).toEqual(plain[k]) -- 入れ替えるのは最後の品だけ
						end
					end
					expect(better >= 1).toBe(true)
					if hit >= 1 then
						inRangeSlots += 1
					end
				end
				expect(inRangeSlots >= 30).toBe(true) -- 41 の時間帯のうち、たいていは範囲に入る
				s.expeditions.fake_merchant = nil
			end
		)
		it("D-202 merchantDungeonCount は1以上の整数（検証）", function()
			local ok = pcall(function()
				Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Constants.merchantDungeonCount = 0
				end)
			end)
			expect(ok).toBe(false)
		end)
		it(
			"D-152 D-313 価格は売却額 × merchantPriceMult、グレード・エンチャントのランクで上がる",
			function()
				local item = { baseId = "eq_wpn_sword", rarity = 2, grade = 2, itemLevel = 3 }
				local sell = Inventory.equipmentSellPrice(item, master)
				expect(Merchant.price(item, master)).toBe(
					math.floor(sell * K.merchantPriceMult * (1 + K.merchantGradeCoef * 2))
				)
				local modded = table.clone(item)
				modded.modifierIds = { "mod_undead_2" }
				expect(Merchant.price(modded, master)).toBe(
					math.floor(
						sell * K.merchantPriceMult * (1 + K.merchantGradeCoef * 2) * (1 + K.merchantModifierCoef[2])
					)
				)
				expect(Merchant.price(modded, master) > Merchant.price(item, master)).toBe(true)
				local high = table.clone(item)
				high.modifierIds = { "mod_undead_3" }
				expect(Merchant.price(high, master) > Merchant.price(modded, master)).toBe(true)
			end
		)
		it(
			"D-152 D-175 D-274 買った装備は fromMerchant で倉庫へ。購入済みは派遣の記録に持ち、2回は買えない",
			function()
				local slot = findSlot("merchant")
				local s = newState()
				s.gold = 10 ^ 9
				local g = Merchant.goods(s, slot, master)
				local e = sendToMerchant(s, slot)
				local r = exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt)
				expect(r.ok).toBe(true)
				local ev = eventsOf(r.events, "MerchantBought")[1]
				local eq = s.equipment[ev.equipmentUid]
				expect(eq.fromMerchant).toBe(true)
				expect(eq.baseId).toBe(g[1].item.baseId)
				expect(eq.rarity).toBe(g[1].item.rarity)
				expect(s.gold).toBe(10 ^ 9 - g[1].price)
				local cur = Merchant.expeditionFor(s, slot)
				expect(cur.bought[1]).toBe(true)
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt + 1).error).toBe(
					"ALREADY_BOUGHT"
				)
				local q = Game.query.merchant(s, slot, e.arriveAt + 1, master)
				expect(q.items[1].bought).toBe(true)
				expect(q.items[2].bought).toBe(false)
				expect(q.open).toBe(true)
				expect(q.partyIndex).toBe(1)
				-- 一括売却で売らない（D-175）
				expect(Inventory.isWeakForBulkSell(s, eq, master)).toBe(false)
			end
		)
		it(
			"D-426 商人の品の見た目の種類は棚に並んだときに決まり、買っても変わらない",
			function()
				local slot = findSlot("merchant")
				local s = newState()
				s.gold = 10 ^ 9
				local g = Merchant.goods(s, slot, master)
				local e = sendToMerchant(s, slot)
				for i, row in g do
					expect(row.item.look).toBe((slot + i) % K.equipLookVariants + 1)
					local r = exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = i }, e.arriveAt)
					expect(r.ok).toBe(true)
					local eq = s.equipment[eventsOf(r.events, "MerchantBought")[1].equipmentUid]
					expect(eq.look).toBe(row.item.look)
					expect(EquipmentLook.nameEn(eq, master)).toBe(EquipmentLook.nameEn(row.item, master))
				end
			end
		)
		it(
			"D-274 買えるのはパーティが商人のところにいる間だけ（3分間を過ぎていてもよい。Leave の後は買えない）",
			function()
				local slot = findSlot("merchant")
				local s = newState()
				s.gold = 10 ^ 9
				-- パーティを送っていない
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, startOf(slot)).error).toBe(
					"MERCHANT_NO_PARTY"
				)
				-- 向かっている途中
				local e = sendToMerchant(s, slot, startOf(slot) + K.mapEventWindowSeconds - 1)
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt - 1).error).toBe(
					"MERCHANT_NO_PARTY"
				)
				-- 着いた（3分間は過ぎている）
				expect(e.arriveAt > startOf(slot) + K.mapEventWindowSeconds).toBe(true)
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt).ok).toBe(true)
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 99 }, e.arriveAt).error).toBe(
					"ITEM_NOT_FOUND"
				)
				-- Leave の後
				expect(exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt + 5).ok).toBe(true)
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 2 }, e.arriveAt + 5).error).toBe(
					"MERCHANT_NO_PARTY"
				)
				-- 商人でない時間帯
				local raid = findSlot("raid")
				expect(exec(s, { type = "BuyFromMerchant", eventSlot = raid, itemIndex = 1 }, startOf(raid)).error).toBe(
					"EVENT_NOT_ACTIVE"
				)
			end
		)
		it("D-152 お金が足りない・倉庫がいっぱいなら買えない", function()
			local slot = findSlot("merchant")
			local s = newState()
			local e = sendToMerchant(s, slot)
			s.gold = 0
			expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt).error).toBe(
				"NOT_ENOUGH_GOLD"
			)
			s.gold = 10 ^ 9
			s.expansions.warehouseSize = Inventory.warehouseUsage(s)
			expect(exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = 1 }, e.arriveAt).error).toBe(
				"WAREHOUSE_FULL"
			)
		end)
		it("D-274 派遣した後に新しく踏破しても、品ぞろえは変わらない", function()
			local slot = findSlot("merchant")
			local s = newState()
			local before = Merchant.goods(s, slot, master)
			sendToMerchant(s, slot)
			clearUpTo(s, 5)
			expect(Merchant.goods(s, slot, master)).toEqual(before)
		end)
		it(
			"D-274 片道秒は場所の距離 × travelSecondsPerDistance（切り上げ）。Leave から片道秒で帰り、MerchantReturned",
			function()
				local slot = findSlot("merchant")
				local s = newState()
				local place = MapEvent.eventAt(slot, master).placeId
				local dist = 0
				for _, pl in master.mapEventPlaces do
					if pl.id == place then
						dist = pl.distance
					end
				end
				local travel = math.ceil(dist * K.travelSecondsPerDistance)
				local at = startOf(slot) + 3
				local e = sendToMerchant(s, slot, at)
				expect(e.arriveAt).toBe(at + travel)
				expect(e.placeId).toBe(place)
				expect(Merchant.travelSeconds(place, master)).toBe(travel)
				-- 着く前は Leave できない
				expect(exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt - 1).error).toBe(
					"MERCHANT_NOT_ARRIVED"
				)
				local r = exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt + 20)
				expect(r.ok).toBe(true)
				local cur = Merchant.expeditionFor(s, slot)
				expect(cur.returnAt).toBe(e.arriveAt + 20 + travel)
				expect(cur.log.totalSeconds).toBe(travel * 2 + 20)
				expect(Expedition.progressAt(cur.log, e.arriveAt + 21).phase).toBe("inbound")
				local evs = Game.advance(s, ctx(cur.returnAt))
				expect(#eventsOf(evs, "MerchantReturned")).toBe(1)
				expect(Merchant.expeditionFor(s, slot)).toBe(nil)
				expect(Party.isBusy(s, 1)).toBe(false)
				-- 待機中のパーティは Leave できない
				expect(exec(s, { type = "LeaveMerchant", partyIndex = 1 }, cur.returnAt + 1).error).toBe(
					"MERCHANT_NO_PARTY"
				)
			end
		)
		it("D-274 1つの商人に送れるのは1パーティだけ（帰ってきた後も）", function()
			local slot = findSlot("merchant")
			local s = newState()
			addParty(s)
			local e = sendToMerchant(s, slot)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 2, eventSlot = slot }, startOf(slot) + 1).error).toBe(
				"EVENT_ALREADY_JOINED"
			)
			exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt)
			local back = Merchant.expeditionFor(s, slot).returnAt
			Game.advance(s, ctx(back))
			expect(back < startOf(slot) + K.mapEventWindowSeconds).toBe(true)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 2, eventSlot = slot }, back + 1).error).toBe(
				"EVENT_ALREADY_JOINED"
			)
		end)
		it("D-274 Leave を押さなければ merchantStayMaxSeconds で帰り始める", function()
			local slot = findSlot("merchant")
			local s = newState()
			local e = sendToMerchant(s, slot)
			local travel = e.log.travelSeconds
			expect(e.returnAt).toBe(e.arriveAt + K.merchantStayMaxSeconds + travel)
			expect(Merchant.isHere(e, e.arriveAt + K.merchantStayMaxSeconds - 1, K)).toBe(true)
			expect(Merchant.isHere(e, e.arriveAt + K.merchantStayMaxSeconds, K)).toBe(false)
			local evs = Game.advance(s, ctx(e.returnAt))
			expect(#eventsOf(evs, "MerchantReturned")).toBe(1)
		end)
		it(
			"D-274 ログアウトしたら、ログアウトの時刻（まだ着いていなければ着いた時刻）に帰り始める",
			function()
				local slot = findSlot("merchant")
				-- とどまっている間にログアウト
				local s = newState()
				local e = sendToMerchant(s, slot)
				local travel = e.log.travelSeconds
				s.lastAdvancedAt = e.arriveAt + 30
				s.lastSavedAt = e.arriveAt + 30
				local evs = Game.advance(s, ctx(e.arriveAt + 3600, false))
				local back = eventsOf(evs, "MerchantReturned")[1]
				expect(back.at).toBe(e.arriveAt + 30 + travel)
				-- 向かっている途中にログアウト
				local s2 = newState()
				local e2 = sendToMerchant(s2, slot)
				s2.lastAdvancedAt = e2.departAt + 1
				s2.lastSavedAt = e2.departAt + 1
				local evs2 = Game.advance(s2, ctx(e2.arriveAt + 3600, false))
				expect(eventsOf(evs2, "MerchantReturned")[1].at).toBe(e2.arriveAt + travel)
			end
		)
		it(
			"D-274 マップの商人：向かうパーティを待つ（3分間）→ 向かっている → 着いている → Leave で去る。送らなければ3分間で去る",
			function()
				local slot = findSlot("merchant")
				local s = newState()
				local at = startOf(slot)
				local p0 = Merchant.presence(s, at + 1, master)
				expect(#p0).toBe(1)
				expect(p0[1].phase).toBe("open")
				expect(p0[1].closesIn).toBe(K.mapEventWindowSeconds - 1)
				-- 送らなければ3分間で去る
				expect(#Merchant.presence(s, at + K.mapEventWindowSeconds, master)).toBe(0)
				-- 送る
				local e = sendToMerchant(s, slot, at + K.mapEventWindowSeconds - 1)
				local p1 = Merchant.presence(s, e.arriveAt - 1, master)
				expect(p1[1].phase).toBe("coming")
				expect(p1[1].partyIndex).toBe(1)
				expect(p1[1].arriveIn).toBe(1)
				local p2 = Merchant.presence(s, e.arriveAt + 100, master)
				expect(p2[1].phase).toBe("here")
				exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt + 100)
				expect(#Merchant.presence(s, e.arriveAt + 100, master)).toBe(0)
			end
		)
	end)

	describe("マップのレイドボス（D-275）", function()
		it(
			"D-275 出発できる3分間は出ている。過ぎても向かっているパーティが着くまでは出ている。討伐したら出さない",
			function()
				local slot = findSlot("raid")
				local s = newState()
				local at = startOf(slot)
				local p0 = Raid.presence(s, at + 1, master)
				expect(#p0).toBe(1)
				expect(p0[1].phase).toBe("open")
				expect(p0[1].placeId).toBe(MapEvent.eventAt(slot, master).placeId)
				expect(p0[1].closesIn).toBe(K.mapEventWindowSeconds - 1)
				-- 誰も出ていなければ3分間で去る
				expect(#Raid.presence(s, at + K.mapEventWindowSeconds, master)).toBe(0)
				-- 締め切りの直前に出発：着くまでは出ている
				local leave = at + K.mapEventWindowSeconds - 1
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, leave)
				local p1 = Raid.presence(s, leave + 5, master)
				expect(p1[1].phase).toBe("closed")
				expect(p1[1].coming).toEqual({ 1 })
				-- D-423：着いてからボスとの戦闘を流し終わるまでも出ている（戦っているパーティ）
				local e = expeditionOf(s, 1)
				local p2 = Raid.presence(s, e.arriveAt, master)
				expect(p2[1].coming).toEqual({})
				expect(p2[1].fighting).toEqual({ 1 })
				expect(p2[1].backIn).toBe(e.returnAt - e.arriveAt)
				expect(#Raid.presence(s, Raid.hitAt(e), master)).toBe(0)
				-- 討伐したら出さない
				local s2 = newState()
				exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at)
				s2.raid.defeated = true
				expect(#Raid.presence(s2, at + 2, master)).toBe(0)
			end
		)
	end)

	describe("宝箱を増やす効果・レアダンジョン・レイドの細部（D-187）", function()
		-- 日替わり chestMult・専用ギフトのパーティ効果 chestMult を置いたマスターデータ（専用ギフトは本番に置かない：D-165）
		local function chestMaster(traitValue: number, giftValue: number): any
			return Fixtures.master(function(d)
				Fixtures.ungateEvents(d)
				for _, row in d.DailyTraits do
					if row.id == "dt_chest" then
						row.value = traitValue
					end
				end
				table.insert(d.Gifts, {
					id = "gift_test_ex_chest",
					name = "テスト専用・宝箱",
					nameEn = "Test Gift",
					exclusive = true,
					partyEffect = { kind = "chestMult", value = giftValue },
				})
				for _, u in d.Uniques do
					if u.id == "uni_garrett" then
						u.exclusiveGiftId = "gift_test_ex_chest"
					end
				end
			end)
		end
		local function simulate(m: any, seed: number, opts: any): any
			local s = newState(1, m)
			local members = Game._deepClone(Party.snapshots(s, 1, m))
			if opts.gift then
				table.insert(members[1].giftIds, "gift_test_ex_chest")
			end
			return Expedition.simulate({
				seed = seed,
				departAt = T0,
				dungeonId = "dng_graveyard",
				members = members,
				dailyTraitId = if opts.trait then "dt_chest" else nil,
				chestMult = opts.event,
			}, m)
		end
		it(
			"D-187 ① D-471 3つの倍率（日替わり→専用ギフト→レアダンジョン）は元の宝箱に掛けて足し合わせる（掛け合わせない）",
			function()
				local m = chestMaster(2, 2)
				local seed = 1
				while #simulate(m, seed, {}).rewards.chests == 0 do
					seed += 1
				end
				local plain = simulate(m, seed, {})
				local all = simulate(m, seed, { trait = true, gift = true, event = 2 })
				local base = #plain.rewards.chests
				-- 増えた分は 1 + 1 + 1（足し合わせ）。掛け合わせなら 2 × 2 × 2 = 8 倍になる
				expect(all.traitChests).toBe(base)
				expect(all.partyChests).toBe(base)
				expect(all.eventChests).toBe(base)
				expect(#all.rewards.chests).toBe(4 * base)
				-- 増える前の宝箱は同じ。増えた分は元の宝箱の直後に「日替わり → 専用ギフト → レアダンジョン」の順で並び、
				-- 元の宝箱（rewards.chests の何番目か）を指す（D-471）
				local originals = ChestBonus.originals(all)
				expect(#originals).toBe(base)
				for k, i in originals do
					expect(all.rewards.chests[i].rank).toBe(plain.rewards.chests[k].rank)
					-- ×2 が3つなので、元の箱 i の直後の3個は i から増えた箱（日替わり・専用ギフト・レアダンジョンの順）
					expect(all.traitChestSources[k]).toBe(i)
					expect(all.partyChestSources[k]).toBe(i)
					expect(all.eventChestSources[k]).toBe(i)
					for j = 1, 3 do
						expect(all.rewards.chests[i + j].rank).toBe(plain.rewards.chests[k].rank)
					end
					expect(originals[k + 1] or (#all.rewards.chests + 1)).toBe(i + 4)
				end
				-- 端数（1.5）でも、増えた分の期待値は 0.5 + 0.5 + 0.5（どれも元の宝箱に掛ける）
				local m2 = chestMaster(1.5, 1.5)
				local b, extra = 0, 0
				for sd = 1, 300 do
					local p = simulate(m2, sd, {})
					local a = simulate(m2, sd, { trait = true, gift = true, event = 1.5 })
					b += #p.rewards.chests
					extra += #a.rewards.chests - #p.rewards.chests
					expect((a.traitChests or 0) <= #p.rewards.chests).toBe(true)
					expect((a.partyChests or 0) <= #p.rewards.chests).toBe(true)
					expect((a.eventChests or 0) <= #p.rewards.chests).toBe(true)
				end
				expect(extra / b > 1.3 and extra / b < 1.7).toBe(true)
			end
		)
		it(
			"D-187 D-186 D-471 3つの倍率を同時に掛けても、途中ログイン（rewardsAt）では元の宝箱を持ち帰るときだけ増えた分も持ち帰る",
			function()
				local m = chestMaster(2, 2)
				local seed = 1
				while true do
					local p = simulate(m, seed, {})
					-- 途中のフロアに宝箱があり、踏破の確定宝箱もある探索を選ぶ
					if p.result == "clear" and #p.rewards.chests > #(p.clearChestRanks or {}) then
						break
					end
					seed += 1
				end
				local plain = simulate(m, seed, {})
				local all = simulate(m, seed, { trait = true, gift = true, event = 2 })
				for k = 0, #plain.floors - 1 do
					local at = if k == 0 then 0 else plain.floors[k].startOffset + plain.floors[k].duration
					local p = Expedition.rewardsAt(plain, at, K)
					local a = Expedition.rewardsAt(all, at, K)
					expect(a.interrupted).toBe(true)
					expect(#a.rewards.chests).toBe(4 * #p.rewards.chests)
					-- 持ち帰る増えた分は、持ち帰る元の宝箱と同じランク
					local count: { [number]: number } = {}
					for _, c in p.rewards.chests do
						count[c.rank] = (count[c.rank] or 0) + 4
					end
					for _, c in a.rewards.chests do
						count[c.rank] -= 1
					end
					for _, n in count do
						expect(n).toBe(0)
					end
				end
				-- 全フロアを終えていればログのとおり全部（踏破の確定宝箱と、その増えた分も）
				local last = all.floors[#all.floors]
				local full = Expedition.rewardsAt(all, last.startOffset + last.duration, K)
				expect(full.interrupted).toBe(false)
				expect(#full.rewards.chests).toBe(#all.rewards.chests)
			end
		)
		it(
			"D-471 増えた箱は拾ったフロアの範囲に入り、フロアのログに効果ごとの数（専用ギフトは giftId）を残す",
			function()
				local m = chestMaster(1.5, 2)
				local checked, clears = 0, 0
				for seed = 1, 60 do
					local plain = simulate(m, seed, {})
					local all = simulate(m, seed, { trait = true, gift = true, event = 1.5 })
					local extra = ChestBonus.extraBySource(all)
					local sum = { trait = 0, party = 0, event = 0 }
					for k, f in all.floors do
						local p = plain.floors[k].gained
						local g = f.gained
						-- 元の箱の数は同じ。範囲の中の増えた箱の数 ＝ フロアのログの数の合計
						local originals, extras = 0, 0
						local i = g.chestFrom
						while i <= g.chestTo do
							originals += 1
							extras += extra[i] or 0
							i += 1 + (extra[i] or 0)
						end
						expect(i).toBe(g.chestTo + 1) -- 増えた箱がフロアの範囲をはみ出さない
						expect(originals).toBe(p.chestTo - p.chestFrom + 1)
						local logged = 0
						local order = {}
						for _, b in f.chestBonus or {} do
							expect(b.count > 0).toBe(true)
							expect(b.giftId).toBe(if b.kind == "party" then "gift_test_ex_chest" else nil)
							logged += b.count
							sum[b.kind] += b.count
							table.insert(order, b.kind)
						end
						expect(logged).toBe(extras)
						-- 効果の並びは「日替わり → 専用ギフト → レアダンジョン」の順（出てきたものだけ）
						local rankOf = { trait = 1, party = 2, event = 3 }
						for j = 2, #order do
							expect(rankOf[order[j - 1]] < rankOf[order[j]]).toBe(true)
						end
						if extras > 0 then
							checked += 1
						end
					end
					-- 踏破の確定宝箱から増えた箱は、最後のフロアの範囲の後ろ（確定宝箱の直後）で clearChestBonus に残す
					if all.result == "clear" then
						clears += 1
						-- 確定宝箱も格ごとの数の箱が落ちる（宝箱1つ＝装備1つ）。元の箱ごとに、その直後に増えた箱が並ぶ
						local clearAt = all.floors[#all.floors].gained.chestTo + 1
						local n = 0
						for _, b in all.clearChestBonus or {} do
							sum[b.kind] += b.count
							n += b.count
						end
						local originals, extras = 0, 0
						local i = clearAt
						while i <= #all.rewards.chests do
							originals += 1
							extras += extra[i] or 0
							i += 1 + (extra[i] or 0)
						end
						expect(i).toBe(#all.rewards.chests + 1)
						expect(originals).toBe(#plain.rewards.chests - plain.floors[#plain.floors].gained.chestTo)
						expect(extras).toBe(n)
					else
						expect(all.clearChestBonus).toBe(nil)
					end
					-- フロアと確定宝箱のログの合計は、探索全体の数（traitChests など）と同じ
					expect(sum.trait).toBe(all.traitChests)
					expect(sum.party).toBe(all.partyChests)
					expect(sum.event).toBe(all.eventChests)
				end
				expect(checked > 0).toBe(true)
				expect(clears > 0).toBe(true)
			end
		)
		it(
			"D-471 D-186 v8 までのログ（増えた箱が rewards.chests の後ろにまとまる）も、途中ログインで元の箱と一緒に持ち帰る",
			function()
				local function floor(at: number, from: number, to: number): any
					return {
						floor = at,
						kind = "event",
						startOffset = (at - 1) * 10,
						duration = 10,
						hpAfter = {},
						giftTriggers = {},
						gained = { exp = {}, gold = 0, items = {}, chestFrom = from, chestTo = to },
					}
				end
				local log: any = {
					engineVersion = 8,
					result = "clear",
					reachedFloor = 2,
					floors = { floor(1, 1, 1), floor(2, 2, 2) },
					-- 元の箱 2 個（ランク 3・5）の後ろに、日替わりで増えた箱（元は 1）とレアダンジョンで増えた箱（元は 2）
					rewards = {
						exp = {},
						gold = 0,
						items = {},
						floorsCleared = 2,
						chests = { { rank = 3 }, { rank = 5 }, { rank = 3 }, { rank = 5 } },
					},
					traitChestSources = { 1 },
					eventChestSources = { 2 },
				}
				local part = Expedition.rewardsAt(log, 10, K)
				expect(part.interrupted).toBe(true)
				expect(part.rewards.chests).toEqual({ { rank = 3 }, { rank = 3 } })
			end
		)
		it(
			"D-187 ② レアダンジョンの宝箱のアイテムレベルは相当ダンジョン（1段上）のもの",
			function()
				local m = Fixtures.master()
				local s = newState(1, m)
				s.settings.autoSell.enabled = false
				clearUpTo(s, 2) -- 一番深い踏破は罠の遺跡（tier 2）、相当ダンジョンは封印の塔（tier 3）
				expect(MapEvent.rareDungeonTarget(s, m).pileKey).toBe("special:rare:dng_tower")
				Chest.add(s, "special:rare:dng_tower", 1, 3)
				local r = exec(s, { type = "OpenChests", pileKey = "special:rare:dng_tower" }, T0, m)
				expect(r.ok).toBe(true)
				local n = 0
				for _, list in { r.events[1].normal, r.events[1].special } do
					for _, opened in list do
						for _, uid in opened.equipmentUids do
							expect(s.equipment[uid].itemLevel).toBe(m.dungeons.dng_tower.tier)
							n += 1
						end
					end
				end
				expect(n > 0).toBe(true)
			end
		)
		it(
			"D-187 ③ まだどこも踏破していなければ、特別な宝箱・レアダンジョン・レイド・商人は古い墓地を基準にする",
			function()
				local s = newState()
				expect(master.dungeonList[1].id).toBe("dng_graveyard")
				expect(Chest.baseDungeon(s, master).id).toBe("dng_graveyard")
				expect(Chest.pileSource("special:quest", s, master).dungeon.id).toBe("dng_graveyard")
				expect(MapEvent.rareDungeonTarget(s, master)).toEqual({
					dungeonId = "dng_graveyard",
					pileKey = "special:rare:dng_graveyard",
				})
				local m = Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Constants.raidHpSpread = { min = 1, max = 1 }
				end)
				expect(Raid.hp(newState(1, m), findSlot("raid", m), m)).toBe(
					math.floor(m.dungeons.dng_graveyard.base.hp * m.K.raidHpMult)
				)
				local slot = findSlot("merchant")
				for i = 0, 20 do
					for _, g in Merchant.goods(s, slot + i, master) do
						expect(g.dungeonId).toBe("dng_graveyard")
						expect(g.item.itemLevel).toBe(master.dungeons.dng_graveyard.tier)
					end
				end
				-- 踏破すれば一番深い踏破ダンジョン
				clearUpTo(s, 3)
				expect(Chest.baseDungeon(s, master).id).toBe(master.dungeonList[3].id)
			end
		)
		it("D-187 ④ レアダンジョンには日替わりの特性を当てない", function()
			-- 古い墓地に特性が当たっている日のレアダンジョンの時間帯を探す
			local slot = MapEvent.slotOf(T0, K)
			while
				MapEvent.eventAt(slot, master).kind ~= "rareDungeon"
				or DailyTrait.traitIdFor("dng_graveyard", startOf(slot), master) == nil
			do
				slot += 1
			end
			local s = newState()
			local at = startOf(slot)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
			local e = expeditionOf(s, 1)
			expect(e.dungeonId).toBe("dng_graveyard")
			expect(e.dailyTraitId).toBe(nil)
			expect(e.log.dailyTraitId).toBe(nil)
			expect(e.log.traitChests).toBe(nil)
			-- 同じ時刻の普通の出発には当たる
			local s2 = newState()
			expect(exec(s2, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, at).ok).toBe(true)
			expect(expeditionOf(s2, 1).dailyTraitId ~= nil).toBe(true)
		end)
		it(
			"D-187 ⑤ レイドへの参加は1パーティ1回まで（帰ってきても同じ時間帯には出られない）",
			function()
				local slot = findSlot("raid")
				local s = newState()
				local at = startOf(slot)
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
				local e = expeditionOf(s, 1)
				expect(e.returnAt < MapEvent.closeOf(slot, K)).toBe(true) -- 3分間のうちに帰ってくる
				Game.advance(s, ctx(e.returnAt))
				expect(expeditionOf(s, 1)).toBe(nil)
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, e.returnAt).error).toBe(
					"EVENT_ALREADY_JOINED"
				)
				expect(s.raid.parties).toEqual({ 1 })
			end
		)
	end)

	describe("クエストの踏破（D-191）", function()
		local function clearsQuest(s: any)
			s.quests.daily.entries = { { questId = "qst_daily_clears", target = 100, progress = 0, done = false } }
			s.quests.weekly.entries = {}
		end
		it("D-191 レアダンジョンの踏破はクエストの「踏破」に数える", function()
			local slot = findSlot("rareDungeon")
			local s = newState()
			local at = startOf(slot)
			Game.advance(s, ctx(at))
			clearsQuest(s)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
			local e = expeditionOf(s, 1)
			e.log.result = "clear"
			Game.advance(s, ctx(e.returnAt))
			expect(s.quests.daily.entries[1].progress).toBe(1)
		end)
		it("D-191 レイドはクエストの「踏破」に数えない", function()
			local m = Fixtures.master(function(d)
				Fixtures.ungateEvents(d)
				d.Constants.raidHpMult = 0.01 -- 討伐する
			end)
			local slot = findSlot("raid", m)
			local s = newState(1, m)
			local at = startOf(slot)
			Game.advance(s, ctx(at, true, m))
			clearsQuest(s)
			expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at, m).ok).toBe(true)
			local e = expeditionOf(s, 1)
			Game.advance(s, ctx(e.returnAt, true, m))
			expect(s.raid.defeated).toBe(true)
			expect(s.quests.daily.entries[1].progress).toBe(0)
		end)
	end)

	describe("旅の商人の品のレアリティ（D-189）", function()
		it("D-189 そのダンジョンの宝箱の表からコモンを除いて引く", function()
			local s = newState(3)
			clearUpTo(s, 3)
			local slot = MapEvent.slotOf(T0, K)
			local seen: { [number]: boolean } = {}
			for i = 0, 80 do
				for _, g in Merchant.goods(s, slot + i, master) do
					expect(g.item.rarity >= 2).toBe(true)
					-- 宝箱で出る範囲は超えない
					expect(g.item.rarity <= #master.dungeons[g.dungeonId].chestRarityWeights).toBe(true)
					expect(master.dungeons[g.dungeonId].chestRarityWeights[g.item.rarity] > 0).toBe(true)
					seen[g.item.rarity] = true
				end
			end
			expect(seen[2]).toBe(true)
			expect(seen[3]).toBe(true) -- 罠の遺跡・封印の塔のレア
			-- 表はコモンを除いた行（重みは D-204 の倍率を掛けたもの）
			local bias = K.merchantRarityBias
			expect(Merchant.rarityTable(master.dungeons.dng_tower, K)).toEqual({
				{ rank = 2, weight = 16 },
				{ rank = 3, weight = 10 * bias },
				{ rank = 4, weight = 2 * bias ^ 2 },
			})
			-- 古い墓地もコモンを除いた行（D-188 の表：78/12/10）
			expect(Merchant.rarityTable(master.dungeons.dng_graveyard, K)).toEqual({
				{ rank = 2, weight = 12 },
				{ rank = 3, weight = 10 * bias },
			})
		end)
		it("D-189 コモンしかない表のときはコモンを使う", function()
			local only = { chestRarityTable = { { rank = 1, weight = 100 } } }
			expect(Merchant.rarityTable(only, K)).toEqual({ { rank = 1, weight = 100 } })
		end)
		it("D-204 上位のレアリティほど重く、宝箱の表にないレアリティは出ない", function()
			expect(K.merchantRarityBias >= 1).toBe(true)
			-- 倍率 1 なら宝箱の表（コモン抜き）と同じ重み
			local m1 = Fixtures.master(function(d)
				Fixtures.ungateEvents(d)
				d.Constants.merchantRarityBias = 1
			end)
			expect(Merchant.rarityTable(m1.dungeons.dng_tower, m1.K)).toEqual({
				{ rank = 2, weight = 16 },
				{ rank = 3, weight = 10 },
				{ rank = 4, weight = 2 },
			})
			-- 倍率を上げると上位の割合が増える。出る rank は宝箱の表と同じ
			local function topShare(m: any): number
				local total, top = 0, 0
				local list = Merchant.rarityTable(m.dungeons.dng_sky_throne, m.K)
				for _, e in list do
					total += e.weight
					if e.rank >= 5 then
						top += e.weight
					end
				end
				return top / total
			end
			expect(topShare(master) > topShare(m1)).toBe(true)
			local ranks = {}
			for _, e in Merchant.rarityTable(master.dungeons.dng_sky_throne, K) do
				table.insert(ranks, e.rank)
			end
			local chestRanks = {}
			for _, e in master.dungeons.dng_sky_throne.chestRarityTable do
				if e.rank > 1 then
					table.insert(chestRanks, e.rank)
				end
			end
			expect(ranks).toEqual(chestRanks)
			-- 1 未満は検証で止める（下位を重くしない）
			local ok = pcall(function()
				Fixtures.master(function(d)
					Fixtures.ungateEvents(d)
					d.Constants.merchantRarityBias = 0.5
				end)
			end)
			expect(ok).toBe(false)
		end)
	end)

	describe("留守中（D-161）", function()
		it(
			"D-161 留守番の自動再派遣はマップイベントに出ない。出発済みのレイドのダメージは入る",
			function()
				local slot = findSlot("raid")
				local s = newState()
				local at = startOf(slot)
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at)
				s.parties[1].autoRepeat = { dungeonId = "dng_graveyard" }
				s.lastSavedAt = at + 1
				Game.advance(s, ctx(at + 3 * 3600, false))
				expect(s.raid.arrived).toBe(1)
				for _, e in s.expeditions do
					expect(e.eventSlot).toBe(nil)
					expect(e.offline).toBe(true)
				end
				expect(s.merchant).toBe(nil)
			end
		)
	end)

	describe("通信・テキスト（D-152）", function()
		it("D-152 Protocol は DispatchEvent・BuyFromMerchant の形を検証する", function()
			expect((Protocol.validateCommand({ type = "DispatchEvent", partyIndex = 1, eventSlot = 5900000 }))).toBe(
				true
			)
			expect((Protocol.validateCommand({ type = "BuyFromMerchant", eventSlot = 5900000, itemIndex = 2 }))).toBe(
				true
			)
			expect((Protocol.validateCommand({ type = "DispatchEvent", partyIndex = 1 }))).toBe(false)
			expect((Protocol.validateCommand({ type = "BuyFromMerchant", eventSlot = 1.5, itemIndex = 1 }))).toBe(false)
			expect((Protocol.validateCommand({ type = "LeaveMerchant", partyIndex = 1 }))).toBe(true) -- D-274
			expect((Protocol.validateCommand({ type = "LeaveMerchant" }))).toBe(false)
		end)
		it("D-152 CommandText：eventgo <n> [時間帯]・buy <番号> [時間帯]", function()
			expect(CommandText.parse("eventgo 2 100")).toEqual({
				type = "DispatchEvent",
				partyIndex = 2,
				eventSlot = 100,
			})
			expect(CommandText.parse("eventgo 1")).toEqual({ type = "DispatchEvent", partyIndex = 1 })
			expect(CommandText.parse("buy 3")).toEqual({ type = "BuyFromMerchant", itemIndex = 3 })
			expect(CommandText.parse("leave 2")).toEqual({ type = "LeaveMerchant", partyIndex = 2 }) -- D-274
		end)
		it("D-152 Protocol.view は商人・レイドの状態を JSON にして送れる", function()
			local slot = findSlot("raid")
			local s = newState()
			exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot))
			local v = Protocol.view(s, master)
			expect(v.raid.eventSlot).toBe(slot)
			local decoded = serde.decode("json", serde.encode("json", s))
			Game.advance(decoded, ctx(startOf(slot) + 1000))
			expect(decoded.raid.arrived).toBe(1)
		end)
	end)

	describe("セーブの移行 version 9 → 10（M7b-4 後半・担当B）", function()
		it(
			"D-152 D-175 旧版のセーブはイベントの状態なし・商人の印なしのまま今の版になる",
			function()
				local s = newState()
				s.version = Migration.CURRENT - 1
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.merchant).toBe(nil)
				expect(s.raid).toBe(nil)
				expect(s.rareDungeonSlots).toBe(nil)
				for _, e in s.equipment do
					expect(e.fromMerchant).toBe(nil)
				end
				-- 移行後もイベントに出られる
				local slot = findSlot("rareDungeon")
				expect(exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, startOf(slot)).ok).toBe(
					true
				)
			end
		)
	end)

	describe("マスターデータの検証（D-152）", function()
		it("D-152 種類の割合は MapEvents の種類を指す", function()
			expect(string.find(
				errorsOf(function(d)
					d.Constants.mapEventKindWeights[1].id = "mev_nope"
				end),
				"mapEventKindWeights",
				1,
				true
			) ~= nil).toBe(true)
		end)
		it("D-152 レイドの到着が次の時間帯に重なる設定は止める", function()
			expect(string.find(
				errorsOf(function(d)
					d.Constants.raidTravelSeconds = 200
				end),
				"raidTravelSeconds",
				1,
				true
			) ~= nil).toBe(true)
		end)
		it(
			"D-423 ボスとの戦闘を足すとダメージが次の時間帯に重なる設定は止める。レイドボスのモンスターは表にある",
			function()
				expect(string.find(
					errorsOf(function(d)
						d.Constants.raidTravelSeconds = 115
						d.Constants.raidBattleTurns = 10
					end),
					"raidTravelSeconds",
					1,
					true
				) ~= nil).toBe(true)
				expect(string.find(
					errorsOf(function(d)
						d.Constants.raidBossMonsterId = "mon_nothing"
					end),
					"raidBossMonsterId",
					1,
					true
				) ~= nil).toBe(true)
			end
		)
		it("D-152 場所の一覧は1行以上", function()
			expect(string.find(
				errorsOf(function(d)
					d.MapEvents.places = {}
				end),
				"MapEvents.places",
				1,
				true
			) ~= nil).toBe(true)
		end)
	end)

	describe("管理者が出すイベント（D-306）", function()
		it(
			"D-306 今の時間帯を上書きし、今から3分間だけ出発できる。state を渡さなければ全員共通のまま",
			function()
				local s = newState()
				local slot = findSlot("merchant")
				local now = startOf(slot) + 250 -- 全員共通の3分間はもう過ぎている
				local ev = MapEvent.force(s, "mev_raid", now, master)
				expect(ev.kind).toBe("raid")
				expect(ev.eventSlot).toBe(slot)
				local st = Game.query.mapEvent(now, master, s)
				expect(st.current.kind).toBe("raid")
				expect(st.current.open).toBe(true)
				expect(st.current.closesIn).toBe(K.mapEventWindowSeconds)
				expect(Game.query.mapEvent(now, master).current.kind).toBe("merchant")
			end
		)
		it(
			"D-306 次の時間帯に入っても、締め切りまでは管理者のイベントが今のイベント。締め切ったら出発できない",
			function()
				local s = newState()
				local slot = findSlot("merchant")
				local now = startOf(slot) + 250
				MapEvent.force(s, "mev_rare_dungeon", now, master)
				local later = startOf(slot + 1) + 10
				expect(later < now + K.mapEventWindowSeconds).toBe(true)
				expect(Game.query.mapEvent(later, master, s).current.eventSlot).toBe(slot)
				expect(MapEvent.check(slot, "rareDungeon", later, master, s)).toBe(nil)
				local closed = now + K.mapEventWindowSeconds
				expect(MapEvent.check(slot, "rareDungeon", closed, master, s)).toBe("EVENT_WINDOW_CLOSED")
				expect(Game.query.mapEvent(closed, master, s).current.eventSlot).toBe(MapEvent.slotOf(closed, K))
			end
		)
		it("D-306 出したレアダンジョン・レイドへ出発できる", function()
			local s = newState()
			local slot = findSlot("merchant")
			local now = startOf(slot) + 200
			MapEvent.force(s, "mev_rare_dungeon", now, master)
			local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, now + 5)
			expect(r.ok).toBe(true)
			expect(eventsOf(r.events, "EventDispatched")[1].kind).toBe("rareDungeon")
			local s2 = newState(2)
			MapEvent.force(s2, "mev_raid", now, master)
			local r2 = exec(s2, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, now + 5)
			expect(r2.ok).toBe(true)
			expect(eventsOf(r2.events, "EventDispatched")[1].kind).toBe("raid")
			expect(#Raid.presence(s2, now + 5, master)).toBe(1)
		end)
		it("D-306 同じ時間帯に出し直すと、その時間帯の参加の記録を消す", function()
			local s = newState()
			local slot = findSlot("merchant")
			local now = startOf(slot) + 30
			MapEvent.force(s, "mev_rare_dungeon", now, master)
			s.rareDungeonSlots = { ["1"] = slot, ["2"] = slot - 1 }
			MapEvent.force(s, "mev_rare_dungeon", now + 10, master)
			expect(s.rareDungeonSlots["1"]).toBe(nil)
			expect(s.rareDungeonSlots["2"]).toBe(slot - 1)
		end)
	end)
end
