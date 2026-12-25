--!strict
-- 別の世界の開封演出の初出し（ChestFxWorlds。06章 §25d。D-518・D-522・D-523）
local Chest = require("../src/core/Chest")
local ChestFx = require("../src/core/ChestFx")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
local Protocol = require("../src/core/Protocol")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1_800_000_000
local CASTLE = "dng_castle"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local top = ChestFx.maxLevel(master.K)

	local worlds = master.chestFxWorlds.worlds
	local T = master.chestFxWorlds

	-- n つ目までの演出を見て、次の初出しの時刻に届き、静かな時間も過ぎた状態（深さは古城の踏破まで）
	local function state(seed: number, seenCount: number?): any
		local s = Game.newState(master, seed, T0)
		s.stats.firstChestOpenedAt = T0
		for _, d in master.dungeonList do
			s.clearedDungeons[d.id] = true
			s.unlockedDungeons[d.id] = true
			if d.id == CASTLE then
				break
			end
		end
		local n = seenCount or 0
		for i = 1, n do
			s.chestWorlds.seen[worlds[i].id] = true
		end
		if worlds[n + 1] then
			s.chestWorlds.playedSeconds = worlds[n + 1].minutes * 60
		end
		return s
	end
	local function pendingId(s: any): string?
		local w = ChestFx.pendingWorld(s, master)
		return if w then w.id else nil
	end
	local function open(s: any, pile: string, count: number, newBatch: boolean?): any
		Chest.add(s, pile, 1, count)
		local r = Game.execute(
			s,
			{ type = "OpenChests", pileKey = pile, count = count, newBatch = newBatch },
			{ now = T0, master = master, online = true }
		)
		assert(r.ok, r.error)
		return r.events[1]
	end
	local function worldsOf(e: any): { any }
		local out = {}
		for _, r in e.special do
			if r.fxScript and r.fxScript.world then
				table.insert(out, r)
			end
		end
		return out
	end

	describe("別の世界の開封演出の初出し", function()
		it("D-522・D-533 時刻に届いた最初の開封で、必ず最大の段で1回見せる", function()
			for seed = 1, 12 do
				local s = state(seed)
				local e = open(s, CASTLE, 5)
				local list = worldsOf(e)
				expect(#list).toBe(1)
				local r = list[1]
				expect(r.fxScript.world).toBe("meadow")
				expect(r.fxScript.worldFirst).toBe(true)
				expect(r.fxLevel).toBe(top)
				expect(s.chestWorlds.seen.meadow).toBe(true)
				-- 品は、誰かの戦力がはっきり上がる武器で、グレードは上乗せしたあと。レアリティは表の一番上を超えない
				local item = s.equipment[r.fxUid]
				expect(master.equipmentBases[item.baseId].slot).toBe("weapon")
				expect(ChestFx.bestGainRate(s, item, master) >= T.first.weaponMinGain).toBeTruthy()
				expect(item.grade >= T.gradeUp).toBeTruthy()
				expect(e.special[#e.special]).toBe(r) -- この回の最後に明かす
				expect(item.rarity <= master.chestFxWorlds.first.maxRarity).toBeTruthy()
				expect(item.itemLevel).toBe(master.dungeons[CASTLE].tier)
			end
		end)
		it("D-533 強くなる武器がなければ、枠を問わず最大の演出に届く品にする", function()
			local s = state(3)
			for _, uid in s.parties[1].slots do
				local adv = s.adventurers[uid]
				if adv then
					for _, b in master.raw.EquipmentBases do
						if b.slot == "weapon" and Inventory.fitsJob(adv.jobId, b.id, master) then
							local e =
								Inventory.newEquipment(s, { baseId = b.id, rarity = 6, grade = 6, itemLevel = 16 })
							adv.equipment.weapon = e.uid
							e.equippedBy = adv.uid
							break
						end
					end
				end
			end
			local list = worldsOf(open(s, CASTLE, 1))
			expect(#list).toBe(1)
			local item = s.equipment[list[1].fxUid]
			expect(master.equipmentBases[item.baseId].slot ~= "weapon").toBeTruthy()
			expect(ChestFx.level(ChestFx.ratio(s, item, master), master.K)).toBe(top)
			expect(item.grade >= T.gradeUp).toBeTruthy()
		end)
		it("D-533 2回目からの品もグレードを上乗せし、束の写しと売値も合わせる", function()
			expect(ChestFx.worldGrade(0, master)).toBe(T.gradeUp)
			expect(ChestFx.worldGrade(master.K.smith.maxGrade, master)).toBe(master.K.smith.maxGrade)
			local shown = 0
			for seed = 1, 30 do
				-- 同じ種で、特別な演出が出る状態と、まだ間隔があいていない状態を比べる
				local function run(ready: boolean): (any, any)
					local s = state(seed, #worlds)
					s.settings.autoSell.ratio = 0
					s.chestWorlds.playedSeconds = 100 * 3600
					s.chestWorlds.shownAt = s.chestWorlds.playedSeconds - (if ready then T.repeatMinutes * 60 else 0)
					Chest.add(s, CASTLE, 4, 60)
					return s, open(s, CASTLE, 60)
				end
				local s, e = run(true)
				local list = worldsOf(e)
				if #list == 1 then
					shown += 1
					local plain = run(false)
					local uid = list[1].fxUid
					local item = s.equipment[uid]
					expect(list[1].fxScript.worldFirst).toBe(false)
					expect(item.grade).toBe(ChestFx.worldGrade(plain.equipment[uid].grade, master))
					local found = false
					for _, x in s.chestBatch.entries do
						if x.uid == uid then
							found = true
							expect(x.item.grade).toBe(item.grade)
							expect(x.price).toBe(Inventory.equipmentSellPrice(item, master))
						end
					end
					expect(found).toBe(true)
				end
			end
			expect(shown > 0).toBeTruthy()
		end)
		it("D-522 8種とも、表の時刻に届いた次の開封で、順番に必ず1回見せる", function()
			expect(#worlds).toBe(8)
			for n = 0, #worlds - 1 do
				for seed = 1, 3 do
					local s = state(seed, n)
					s.chestWorlds.playedSeconds -= 1
					expect(pendingId(s)).toBe(nil)
					s.chestWorlds.playedSeconds += 1
					expect(pendingId(s)).toBe(worlds[n + 1].id)
					local list = worldsOf(open(s, CASTLE, 5))
					expect(#list).toBe(1)
					expect(list[1].fxScript.world).toBe(worlds[n + 1].id)
					expect(list[1].fxScript.worldFirst).toBe(true)
					expect(pendingId(s)).toBe(nil)
				end
			end
		end)
		it("D-522 大きな出来事の直後は待ち、静かになるか、待つ上限で見せる", function()
			local w = worlds[2]
			local s = state(1, 1)
			ChestFx.markEvent(s)
			expect(pendingId(s)).toBe(nil)
			ChestFx.addPlayed(s, T.quietMinutes * 60)
			expect(pendingId(s)).toBe(w.id)
			-- 出来事が続いても、待つ上限を過ぎたら見せる
			s.chestWorlds.playedSeconds = (w.minutes + w.wait) * 60
			ChestFx.markEvent(s)
			expect(pendingId(s)).toBe(w.id)
		end)
		it(
			"D-522 初出しどうしは必ず間をあける（長く遊んだ人にも続けて出さない）",
			function()
				local s = state(2)
				s.chestWorlds.playedSeconds = 100 * 3600
				expect(worldsOf(open(s, CASTLE, 5))[1].fxScript.world).toBe(worlds[1].id)
				expect(pendingId(s)).toBe(nil)
				ChestFx.addPlayed(s, T.gapMinutes * 60 - 1)
				expect(pendingId(s)).toBe(nil)
				ChestFx.addPlayed(s, 1)
				expect(pendingId(s)).toBe(worlds[2].id)
			end
		)
		it("D-522 初回踏破と転生を、大きな出来事として記録する", function()
			local s = Game.newState(master, 1, T0)
			ChestFx.addPlayed(s, 500)
			local uid = s.parties[1].slots[1]
			s.adventurers[uid].level = s.adventurers[uid].levelCap
			s.gold = 10 ^ 9
			for _, cmd in
				{
					{ type = "RebirthStart", adventurerUid = uid },
					{ type = "RebirthAppearanceChoose" },
					{ type = "RebirthChoose", which = "current" },
				} :: { any }
			do
				local r = Game.execute(s, cmd, { now = T0, master = master, online = true })
				assert(r.ok, r.error)
			end
			expect(s.chestWorlds.quietFrom).toBe(s.chestWorlds.playedSeconds)
			expect(s.chestWorlds.quietFrom >= 500).toBeTruthy()

			local cleared = false
			for seed = 1, 50 do
				local s2 = Game.newState(master, seed, T0)
				ChestFx.addPlayed(s2, 500)
				local ctx = { now = T0, master = master, online = true }
				expect(Game.execute(s2, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, ctx).ok).toBe(
					true
				)
				local e = Game.query.expeditionOf(s2, 1)
				if e.log.result == "clear" then
					Game.advance(s2, { now = e.returnAt, master = master, online = true })
					expect(s2.chestWorlds.quietFrom >= 500).toBeTruthy()
					cleared = true
					break
				end
			end
			expect(cleared).toBe(true)
		end)
		it("D-522 遊んだ時間はオンラインの間だけ数える", function()
			local s = Game.newState(master, 8, T0)
			local before = s.chestWorlds.playedSeconds
			Game.advance(s, { now = T0 + 60, master = master, online = true })
			expect(s.chestWorlds.playedSeconds).toBe(before + 60)
			Game.advance(s, { now = T0 + 8 * 3600, master = master, online = false })
			expect(s.chestWorlds.playedSeconds).toBe(before + 60)
		end)
		it(
			"D-522 踏破した一番深い所よりずっと浅い山では差し替えず、記録もしない",
			function()
				local s = state(3)
				for _, d in master.dungeonList do
					s.clearedDungeons[d.id] = true
				end
				local src = Chest.pileSource("dng_graveyard", s, master) :: any
				expect(Chest.worldItem(s, src, {}, Rng.new(1), master)).toBe(nil)
				expect(next(s.chestWorlds.seen)).toBe(nil)
			end
		)
		it("D-522 絵と音は、見た演出と、もうすぐ初出しの演出だけを先に読む", function()
			local s = state(4, 1)
			s.chestWorlds.playedSeconds = (worlds[2].minutes - T.warmMinutes) * 60 - 1
			expect(#ChestFx.warmWorlds(s, master)).toBe(1)
			ChestFx.addPlayed(s, 1)
			local list = ChestFx.warmWorlds(s, master)
			expect(#list).toBe(2)
			expect(list[2].id).toBe(worlds[2].id)
		end)
		it("D-518・D-246 初めて開ける宝箱では差し替えない（次へ持ち越す）", function()
			local s = state(4)
			s.stats.firstChestOpenedAt = nil
			open(s, CASTLE, 1)
			expect(s.chestWorlds.seen.meadow).toBe(nil)
			expect(#worldsOf(open(s, CASTLE, 1))).toBe(1)
		end)
		it(
			"D-523 2回目からは、前の別の世界の演出から30分たった次の最大で必ず流し、直前と同じものを続けない。同じ束では1回だけ",
			function()
				local s = state(5)
				local rng = Rng.new(9)
				local id, first = ChestFx.takeWorld(s, rng, master)
				expect(id).toBe("meadow")
				expect(first).toBe(true)
				-- 1種しか見ていなければ、30分たつとそれをもう一度（海はまだ早い時刻のまま）
				s.chestWorlds.shownAt = s.chestWorlds.playedSeconds - T.repeatMinutes * 60
				expect(ChestFx.takeWorld(s, rng, master)).toBe("meadow")
				for _, w in worlds do
					s.chestWorlds.seen[w.id] = true
				end
				local prev = s.chestWorlds.last
				for _ = 1, 20 do
					-- 30分までは、いつもの最大の演出（時計は進み直さない）
					expect(ChestFx.takeWorld(s, rng, master)).toBe(nil)
					ChestFx.addPlayed(s, T.repeatMinutes * 60 - 1)
					expect(ChestFx.takeWorld(s, rng, master)).toBe(nil)
					ChestFx.addPlayed(s, 1)
					local nextId, again = ChestFx.takeWorld(s, rng, master)
					expect(again).toBe(false)
					expect(nextId ~= nil and nextId ~= prev).toBeTruthy()
					prev = nextId
				end
				local s2 = state(6)
				expect(#worldsOf(open(s2, CASTLE, 3))).toBe(1)
				expect(s2.chestBatch.world).toBe(true)
				s2.chestWorlds.seen = {}
				s2.chestWorlds.shownAt = nil -- もう一度未見にしても、続きの山では出さない
				expect(#worldsOf(open(s2, CASTLE, 3, false))).toBe(0)
			end
		)
		it("D-518・D-522 version 32 → 34 で記録と時計を足し、画面にも届く", function()
			local s = state(7)
			s.chestWorlds = nil
			s.version = 32
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.chestWorlds.playedSeconds).toBe(0)
			expect(pendingId(s)).toBe(nil)
			ChestFx.addPlayed(s, worlds[1].minutes * 60 + T.quietMinutes * 60)
			expect(pendingId(s)).toBe(worlds[1].id)
			local v = Protocol.view(s, master)
			expect(#ChestFx.warmWorlds(v, master)).toBe(1)
			-- 前の版で見た演出は、見たまま残る
			local s2 = state(7, 2)
			s2.chestWorlds = { seen = s2.chestWorlds.seen, last = "ocean" }
			s2.version = 33
			Migration.migrate(s2, master)
			expect((ChestFx.nextWorld(s2, master) :: any).id).toBe(worlds[3].id)
		end)
		it("D-522 表の間違い（時刻の順・重複）を検査で止める", function()
			local ok = pcall(Fixtures.master, function(d: any)
				d.ChestFxWorlds.worlds[2].minutes = d.ChestFxWorlds.worlds[1].minutes
			end)
			expect(ok).toBe(false)
			local ok2 = pcall(Fixtures.master, function(d: any)
				d.ChestFxWorlds.worlds[2].id = d.ChestFxWorlds.worlds[1].id
			end)
			expect(ok2).toBe(false)
		end)
	end)
end
