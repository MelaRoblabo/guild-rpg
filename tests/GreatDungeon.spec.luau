--!strict
-- 大型ダンジョン（D-441〜D-444）：層・キャンプ・背負い袋・全滅・自動撤退・留守番・レリック
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local GreatDungeon = require("../src/core/GreatDungeon")
local Party = require("../src/core/Party")
local Protocol = require("../src/core/Protocol")
local Fixtures = require("./helpers/Fixtures")
local Inventory = require("../src/core/Inventory")
local PartyStatus = require("../src/client/hub/PartyStatus")
local Replay = require("../src/client/party/Replay")
local Stock = require("../src/client/warehouse/Stock")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC
local GID = "gdg_azure_tomb"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	-- 敵の強さを変えた本番データ（scale：基準値に掛ける倍率）
	local function masterWith(scale: number)
		return Fixtures.master(function(d)
			for _, g in d.GreatDungeons do
				for k, v in g.base do
					g.base[k] = math.max(1, v * scale)
				end
				g.trapLevel = 0
			end
		end)
	end
	local weak = masterWith(0.0001)
	local strong = masterWith(1000)

	local function ctx(now: number, m: any, online: boolean?)
		return { now = now, master = m, online = if online == nil then true else online }
	end
	local function newState(m: any)
		local s = Game.newState(m, 7, T0)
		for _, g in m.greatDungeonList do
			s.unlockedDungeons[g.id] = true
		end
		return s
	end
	local function eventsOf(list: { any }, ty: string): { any }
		local out = {}
		for _, e in list do
			if e.type == ty then
				table.insert(out, e)
			end
		end
		return out
	end
	local function dispatch(s: any, m: any, now: number, dungeonId: string?): any
		local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = dungeonId or GID }, ctx(now, m))
		expect(r.ok).toBe(true)
		return Game.query.expeditionOf(s, 1)
	end

	describe("GreatDungeon", function()
		it(
			"D-441 ③ 1層は戦闘・イベント・戦闘・イベント・中ボス。最後の層の最後は大ボス",
			function()
				local m = weak
				local d = m.dungeons[GID]
				local snaps = Party.snapshots(newState(m), 1, m)
				local log = Expedition.simulate({
					seed = 1,
					departAt = T0,
					dungeonId = GID,
					members = snaps,
					layer = { index = 2, battleIndex = 3, withTravel = false },
				}, m)
				expect(#log.floors).toBe(5)
				expect(log.floors[1].floor).toBe(6)
				local kinds = {}
				for _, f in log.floors do
					table.insert(kinds, f.kind)
				end
				expect(table.concat(kinds, ",")).toBe("battle,event,battle,event,battle")
				expect(log.floors[5].monsterId).toBe(d.midBosses[1].id)
				expect(log.travelSeconds).toBe(0)
				expect(log.battleIndexEnd).toBe(6)
				local last = Expedition.simulate({
					seed = 1,
					departAt = T0,
					dungeonId = GID,
					members = snaps,
					layer = { index = 4, battleIndex = 9, withTravel = false },
				}, m)
				expect(last.floors[5].floor).toBe(20)
				expect(last.floors[5].monsterId).toBe(d.bosses[1].id)
			end
		)

		it("D-441 ⑤ HP は前の層の終わりのまま（キャンプで回復しない）", function()
			local m = weak
			local snaps = Party.snapshots(newState(m), 1, m)
			local log = Expedition.simulate({
				seed = 1,
				departAt = T0,
				dungeonId = GID,
				members = snaps,
				layer = { index = 2, startHp = { 3, 3, 3, 3 }, battleIndex = 3, withTravel = false },
			}, m)
			for _, hp in log.floors[1].hpAfter do
				expect(hp <= 3).toBe(true)
			end
		end)

		it(
			"D-441 ④ 層を抜けるとキャンプで止まり、Go Deeper で次の層、Return で撤退して袋を持ち帰る",
			function()
				local m = weak
				local s = newState(m)
				local e = dispatch(s, m, T0)
				expect(e.great.layer).toBe(1)
				expect(e.great.layers).toBe(4)
				local ev = Game.advance(s, ctx(e.great.layerEndAt, m))
				expect(#eventsOf(ev, "GreatCamp")).toBe(1)
				expect(e.great.phase).toBe("camp")
				expect(GreatDungeon.isCamping(e, e.great.layerEndAt)).toBe(true)
				-- キャンプ中は帰らない
				Game.advance(s, ctx(e.great.layerEndAt + 60, m))
				expect(Game.query.expeditionOf(s, 1)).toBe(e)
				local now = e.great.layerEndAt + 60
				local r = Game.execute(s, { type = "GreatDeeper", partyIndex = 1 }, ctx(now, m))
				expect(r.ok).toBe(true)
				e = Game.query.expeditionOf(s, 1) -- Game.execute は状態を作り直すので引き直す
				expect(e.great.layer).toBe(2)
				Game.advance(s, ctx(e.great.layerEndAt, m))
				expect(e.great.phase).toBe("camp")
				local bagGold = e.great.bag.gold
				local bagChests = #e.great.bag.chests
				expect(bagChests > 0).toBe(true)
				local gold0 = s.gold
				now = e.great.layerEndAt + 1
				r = Game.execute(s, { type = "GreatReturn", partyIndex = 1 }, ctx(now, m))
				expect(r.ok).toBe(true)
				e = Game.query.expeditionOf(s, 1)
				expect(e.great.phase).toBe("returning")
				local ev2 = Game.advance(s, ctx(e.returnAt, m))
				local ret = eventsOf(ev2, "ExpeditionReturned")[1]
				expect(ret ~= nil).toBe(true)
				expect(ret.great.outcome).toBe("return")
				expect(ret.chests).toBe(bagChests)
				expect(s.gold - gold0 >= bagGold).toBe(true)
				expect(Game.query.expeditionOf(s, 1)).toBe(nil)
			end
		)

		it("D-442 ③ 全滅したら袋の中身を全部失う", function()
			local m = strong
			local s = newState(m)
			local e = dispatch(s, m, T0)
			local ev = Game.advance(s, ctx(e.great.layerEndAt, m))
			local back = eventsOf(ev, "GreatReturning")[1]
			expect(back.outcome).toBe("wipe")
			local gold0 = s.gold
			local ev2 = Game.advance(s, ctx(e.returnAt, m))
			local ret = eventsOf(ev2, "ExpeditionReturned")[1]
			expect(ret.chests).toBe(0)
			expect(ret.gold).toBe(0)
			expect(ret.great.lost).toBe(true)
			expect(s.gold).toBe(gold0)
		end)

		it("D-443 ① キャンプで30分応えないと自動で撤退する", function()
			local m = weak
			local s = newState(m)
			local e = dispatch(s, m, T0)
			Game.advance(s, ctx(e.great.layerEndAt, m))
			local ev = Game.advance(s, ctx(e.great.campUntil, m))
			expect(eventsOf(ev, "GreatReturning")[1].outcome).toBe("camp_timeout")
			expect(e.great.phase).toBe("returning")
		end)

		it(
			"D-443 ② ログアウトしたらキャンプのパーティはその時刻に撤退し、留守番で大型へは出ない",
			function()
				local m = weak
				local s = newState(m)
				local e = dispatch(s, m, T0)
				Game.advance(s, ctx(e.great.layerEndAt, m))
				local logout = e.great.layerEndAt + 10
				s.lastSavedAt = logout
				s.lastAdvancedAt = logout
				local ev = Game.advance(s, ctx(logout + 3600, m, false))
				local back = eventsOf(ev, "GreatReturning")[1]
				expect(back.outcome).toBe("logout")
				expect(back.at).toBe(logout)
				expect(#eventsOf(ev, "ExpeditionReturned") >= 1).toBe(true)
				for _, d in eventsOf(ev, "AutoDispatched") do
					expect(GreatDungeon.isGreat(d.dungeonId, m)).toBe(false)
				end
			end
		)

		it("D-443 ② 留守中に層を抜けたら、キャンプで待たずに撤退する", function()
			local m = weak
			local s = newState(m)
			local e = dispatch(s, m, T0)
			s.lastSavedAt = T0 + 1
			s.lastAdvancedAt = T0 + 1
			local ev = Game.advance(s, ctx(e.great.layerEndAt + 5, m, false))
			expect(#eventsOf(ev, "GreatCamp")).toBe(0)
			expect(eventsOf(ev, "GreatReturning")[1].outcome).toBe("logout")
		end)

		it("D-444 最後の層を初めて走破するとレリックが手に入り、2回目は出ない", function()
			local m = weak
			local s = newState(m)
			local function runAll(now: number): { any }
				local e = dispatch(s, m, now)
				local all = {}
				local guard = 0
				while e.great.phase ~= "returning" do
					guard += 1
					assert(guard < 50, "層が進まない")
					local ev = Game.advance(s, ctx(e.great.layerEndAt, m))
					for _, x in ev do
						table.insert(all, x)
					end
					if e.great.phase == "camp" then
						local r = Game.execute(s, { type = "GreatDeeper", partyIndex = 1 }, ctx(e.great.layerEndAt, m))
						expect(r.ok).toBe(true)
						e = Game.query.expeditionOf(s, 1)
					end
				end
				expect(e.great.outcome).toBe("clear")
				for _, x in Game.advance(s, ctx(e.returnAt, m)) do
					table.insert(all, x)
				end
				return all, e.returnAt
			end
			local ev1, back = runAll(T0)
			local got = eventsOf(ev1, "RelicObtained")
			expect(#got).toBe(1)
			expect(got[1].relicId).toBe("rel_mace_of_judgment")
			expect(s.equipment[got[1].uid].relicId).toBe("rel_mace_of_judgment")
			expect(s.equipment[got[1].uid].locked).toBe(true)
			expect(s.clearedDungeons[GID]).toBe(true)
			local ev2 = runAll(back + 1)
			expect(#eventsOf(ev2, "RelicObtained")).toBe(0)
		end)

		it(
			"D-448 呪われた世界樹は初回の走破で指南書を必ず1冊。以降は確率で、9回続けて外れたら次は必ず（撤退では出ない）",
			function()
				-- 確率を 0 にして、初回と確実枠だけで出ることを確かめる
				local m = Fixtures.master(function(d)
					for _, g in d.GreatDungeons do
						for k, v in g.base do
							g.base[k] = math.max(1, v * 0.0001)
						end
						g.trapLevel = 0
						if g.clearJobManuals then
							g.clearJobManuals.chance = 0
						end
					end
				end)
				local TREE = "gdg_cursed_world_tree"
				local pity = m.dungeons[TREE].clearJobManuals.pityMisses
				local rare = {
					itm_potion_job_bishop = true,
					itm_potion_job_sage = true,
					itm_potion_job_ninja = true,
					itm_potion_job_knight = true,
				}
				local function manualsOf(e: any): number
					local n = 0
					for id, k in e.log.rewards.items do
						if string.sub(id, 1, 15) == "itm_potion_job_" then
							expect(rare[id]).toBe(true)
							n += k
						end
					end
					return n
				end
				local s = newState(m)
				local now = T0
				local got = {}
				for _ = 1, 2 * (pity + 1) + 1 do
					local e = dispatch(s, m, now, TREE)
					local guard = 0
					while e.great.phase ~= "returning" do
						guard += 1
						assert(guard < 50, "層が進まない")
						Game.advance(s, ctx(e.great.layerEndAt, m))
						if e.great.phase == "camp" then
							Game.execute(s, { type = "GreatDeeper", partyIndex = 1 }, ctx(e.great.layerEndAt, m))
							e = Game.query.expeditionOf(s, 1)
						end
					end
					expect(e.great.outcome).toBe("clear")
					table.insert(got, manualsOf(e))
					Game.advance(s, ctx(e.returnAt, m))
					now = e.returnAt + 1
				end
				-- 1回目（初回）、pity+2 回目、2*pity+3 回目だけ出る
				for i, n in got do
					local hit = i == 1 or i == pity + 2 or i == 2 * pity + 3
					expect(n).toBe(if hit then 1 else 0)
				end
				-- 1層目で撤退したら出ない
				local e = dispatch(s, m, now, TREE)
				Game.advance(s, ctx(e.great.layerEndAt, m))
				expect(e.great.phase).toBe("camp")
				Game.execute(s, { type = "GreatReturn", partyIndex = 1 }, ctx(e.great.layerEndAt, m))
				e = Game.query.expeditionOf(s, 1)
				expect(manualsOf(e)).toBe(0)
			end
		)

		it("D-441 ⑦ 1つの大型に1パーティまで。D-443 ③ 大型は自動再派遣できない", function()
			local m = weak
			local s = newState(m)
			local p1 = s.parties[1]
			s.parties[2] = { index = 2, slots = Party.newSlots(), autoRepeat = nil }
			s.parties[2].slots[1] = p1.slots[4]
			p1.slots[4] = Party.EMPTY
			dispatch(s, m, T0)
			local r = Game.execute(s, { type = "Dispatch", partyIndex = 2, dungeonId = GID }, ctx(T0, m))
			expect(r.ok).toBe(false)
			expect(r.error).toBe("GREAT_OCCUPIED")
			local r2 = Game.execute(s, { type = "SetAutoRepeat", partyIndex = 2, dungeonId = GID }, ctx(T0, m))
			expect(r2.error).toBe("GREAT_NO_REPEAT")
		end)

		it(
			"D-444・D-478 レリックの回復は個体補正の上限の外、必ず2回攻撃、防御の割合",
			function()
				local K = weak.K
				local function snapWith(relicId: string, jobId: string, mm: any?)
					local m = mm or weak
					local relic = m.relics[relicId]
					return Formulas.memberSnapshot({
						uid = "a",
						slot = 1,
						jobId = jobId,
						level = 1,
						baseStats = { str = 10, mag = 10, agi = 10, dex = 10, hp = 100 },
						giftIds = {},
						equipment = {
							weapon = {
								baseId = relic.baseId,
								rarity = relic.rarity,
								grade = relic.grade,
								itemLevel = relic.itemLevel,
								relicId = relicId,
							},
						},
					}, m)
				end
				-- 上限の外：レリックの回復を上限より大きくした表で、上限で切られないこと（本番の値は上限より小さい）
				local over = Fixtures.master(function(d)
					for _, r in d.Relics do
						if r.id == "rel_mace_of_judgment" then
							r.effects = { { kind = "healPct", value = K.personalBonusCap + 0.1 } }
						end
					end
				end)
				expect(snapWith("rel_mace_of_judgment", "job_priest", over).healRate > K.personalBonusCap).toBe(true)
				local mace = weak.relics.rel_mace_of_judgment
				expect(math.abs(snapWith("rel_mace_of_judgment", "job_priest").healRate - mace.effects[1].value) < 1e-9).toBe(
					true
				)
				expect(snapWith("rel_lucifers_dagger", "job_thief").doubleHit).toBe(1)
				expect(snapWith("rel_yggdrasil", "job_mage").lifesteal).toBe(weak.relics.rel_yggdrasil.effects[1].value)
			end
		)

		it(
			"D-441 ④ 層の中もキャンプの間も、再生は行き先にいる（帰り道にならない）",
			function()
				local m = weak
				local s = newState(m)
				local e = dispatch(s, m, T0)
				Game.advance(s, ctx(e.great.layerEndAt, m))
				local now = e.great.layerEndAt + 600
				expect(Expedition.progressAt(e.log, now).phase).toBe("floor")
				local r = Game.execute(s, { type = "GreatDeeper", partyIndex = 1 }, ctx(now, m))
				expect(r.ok).toBe(true)
				e = Game.query.expeditionOf(s, 1)
				expect(Expedition.progressAt(e.log, now).phase).toBe("floor")
				expect(Expedition.progressAt(e.log, now).floorIndex).toBe(1)
				expect(#e.log.hpStart).toBe(#e.memberUids)
				Game.advance(s, ctx(e.great.layerEndAt + 1200, m))
				expect(Expedition.progressAt(e.log, e.great.layerEndAt + 1200).phase).toBe("floor")
			end
		)

		it(
			"D-441 大型ダンジョンの宝箱の山も宝箱の一覧に出る。D-444 レリックは保護されて自動・一括では売れない",
			function()
				local m = weak
				local s = newState(m)
				s.chests[GID] = { [1] = 2 }
				local found = false
				for _, row in Game.query.chestsByPile(s, m) do
					found = found or row.pileKey == GID
				end
				expect(found).toBe(true)
				local AutoSell = require("../src/core/AutoSell")
				local item = Inventory.newEquipment(
					s,
					{ baseId = "eq_wpn_mace", rarity = 1, grade = 0, itemLevel = 1, relicId = "rel_mace_of_judgment" }
				)
				expect(AutoSell.wants(item, AutoSell.score(item, m) * 1000, m)).toBe(false) -- 線よりずっと下でも（D-468）
				expect(Inventory.isWeakForBulkSell(s, item, m)).toBe(false)
			end
		)

		it(
			"D-441 ④ 画面の状態：層の中は帰る時刻なし、キャンプは Go Deeper を待つ（自動撤退までの秒）",
			function()
				local m = weak
				local s = newState(m)
				local e = dispatch(s, m, T0)
				local mid = T0 + e.log.travelSeconds + 1
				local st = PartyStatus.compute(e, mid, Expedition.progressAt, {}, nil)
				expect(st.state).toBe("exploring")
				expect(st.remaining).toBe(nil)
				expect(st.great.layer).toBe(1)
				Game.advance(s, ctx(e.great.layerEndAt, m))
				e = Game.query.expeditionOf(s, 1)
				local now = e.great.campUntil - 100
				local camp = PartyStatus.compute(e, now, Expedition.progressAt, {}, nil)
				expect(camp.state).toBe("exploring")
				expect(camp.greatCamp).toBe(true)
				expect(camp.campLeft).toBe(100)
			end
		)

		it("D-441 ⑤ 2層目の再生は持ち越した HP から始まる", function()
			local m = weak
			local s = newState(m)
			local e = dispatch(s, m, T0)
			Game.advance(s, ctx(e.great.layerEndAt, m))
			e = Game.query.expeditionOf(s, 1)
			e.great.hp[1] = 1 -- 持ち越した HP を目に見える値に
			local now = e.great.layerEndAt + 5
			Game.execute(s, { type = "GreatDeeper", partyIndex = 1 }, ctx(now, m))
			e = Game.query.expeditionOf(s, 1)
			local maxHp = {}
			for i in e.memberUids do
				maxHp[i] = 99999
			end
			local slots = {}
			for i in e.memberUids do
				slots[i] = i
			end
			local st = Replay.at(e.log, slots, maxHp, now, m.K)
			expect(st.hp[1] < 99999).toBe(true)
		end)

		it("D-352 D-441 大型ダンジョンの目安は層で出す（キャンプでは次の層）", function()
			local m = weak
			local s = newState(m)
			local r = Game.query.forecast(s, 1, GID, m, T0)
			expect(r ~= nil).toBe(true)
			expect((r :: any).grade).toBe("safe")
			local e = dispatch(s, m, T0)
			Game.advance(s, ctx(e.great.layerEndAt, m))
			local r2 = Game.query.forecast(s, 1, GID, m, e.great.layerEndAt + 1)
			expect((r2 :: any).grade).toBe("safe")
			local layer = GreatDungeon.forecastLayer(Game.query.expeditionOf(s, 1).great)
			expect(layer.index).toBe(2)
			expect(layer.withTravel).toBe(false)
			expect(GreatDungeon.topRankOfLayer(m.dungeons[GID], 2) ~= nil).toBe(true)
		end)

		it("D-444 レリックは倉庫の一括売却に入らない", function()
			local m = weak
			local s = newState(m)
			local uid = Inventory.newEquipment(
				s,
				{ baseId = "eq_wpn_mace", rarity = 1, grade = 0, itemLevel = 1, relicId = "rel_mace_of_judgment" }
			).uid
			local AutoSell = require("../src/core/AutoSell")
			local line = AutoSell.score(s.equipment[uid], m) * 1000 -- 線よりずっと下でも（D-468）
			local uids = Stock.bulkPlan(s, "weapon", function(item: any): boolean
				return AutoSell.wants(item, line, m)
			end, m, { value = Formulas.bulkSellValue, price = Inventory.equipmentSellPrice })
			expect(table.find(uids, uid)).toBe(nil)
		end)

		it("D-087 クライアントに送る袋の宝箱はランクを隠して数だけ", function()
			local m = weak
			local s = newState(m)
			local e = dispatch(s, m, T0)
			Game.advance(s, ctx(e.great.layerEndAt, m))
			local v = Protocol.view(s, m)
			local ve = v.expeditions[e.uid]
			expect(ve.great.bag.chests).toBe(nil)
			expect(ve.great.bag.chestCount).toBe(#e.great.bag.chests)
			expect(ve.great.snaps).toBe(nil)
			expect(e.great.snaps ~= nil).toBe(true) -- 状態はそのまま
		end)
	end)
end
