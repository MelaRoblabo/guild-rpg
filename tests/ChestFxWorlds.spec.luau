--!strict
-- 別の世界の開封演出の解放（ChestFxWorlds。06章 §25d。D-518）
local Chest = require("../src/core/Chest")
local ChestFx = require("../src/core/ChestFx")
local Game = require("../src/core/Game")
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

	-- 古城を踏破し、初めての開封も済んだ状態
	local function state(seed: number, last: string?): any
		local s = Game.newState(master, seed, T0)
		s.stats.firstChestOpenedAt = T0
		for _, d in master.dungeonList do
			s.clearedDungeons[d.id] = true
			s.unlockedDungeons[d.id] = true
			if d.id == (last or CASTLE) then
				break
			end
		end
		return s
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

	describe("別の世界の開封演出の解放", function()
		it("D-518 解放後の最初の開封で、必ず最大の品と一緒に1回見せる", function()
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
				-- D-141：見せかけでなく、本当に最大に届く品。表の一番上を超えない
				local item = s.equipment[r.fxUid]
				expect(ChestFx.level(ChestFx.ratio(s, item, master), master.K)).toBe(top)
				expect(item.rarity <= master.chestFxWorlds.first.maxRarity).toBeTruthy()
				expect(item.itemLevel).toBe(master.dungeons[CASTLE].tier)
			end
		end)
		it(
			"D-518 世界樹は霧の大森林の踏破で解放し、森より浅い山では見せずに持ち越す",
			function()
				local FOREST = "dng_mist_forest"
				expect(#ChestFx.unlockedWorlds(state(1, "dng_sunken_temple"), master)).toBe(2)
				for seed = 1, 6 do
					local s = state(seed, FOREST)
					s.chestWorlds.seen.meadow = true
					s.chestWorlds.seen.ocean = true
					expect((ChestFx.pendingWorld(s, master) :: any).id).toBe("worldtree")
					open(s, CASTLE, 5)
					expect(s.chestWorlds.seen.worldtree).toBe(nil)
					local list = worldsOf(open(s, FOREST, 5))
					expect(#list).toBe(1)
					expect(list[1].fxScript.world).toBe("worldtree")
					expect(list[1].fxScript.worldFirst).toBe(true)
				end
				-- どれも未見なら、表の順に1本ずつ
				local s = state(9, FOREST)
				expect(worldsOf(open(s, FOREST, 5))[1].fxScript.world).toBe("meadow")
				expect(worldsOf(open(s, FOREST, 5))[1].fxScript.world).toBe("ocean")
				expect(worldsOf(open(s, FOREST, 5))[1].fxScript.world).toBe("worldtree")
			end
		)
		it(
			"D-518 からくり宝箱は地下大迷宮の踏破で解放し、迷宮の宝箱で必ず1回見せる",
			function()
				local MAZE = "dng_labyrinth"
				for seed = 1, 6 do
					local s = state(seed, MAZE)
					for _, id in { "meadow", "ocean", "worldtree" } do
						s.chestWorlds.seen[id] = true
					end
					expect((ChestFx.pendingWorld(s, master) :: any).id).toBe("clockwork")
					open(s, "dng_mist_forest", 5)
					expect(s.chestWorlds.seen.clockwork).toBe(nil)
					local list = worldsOf(open(s, MAZE, 5))
					expect(#list).toBe(1)
					expect(list[1].fxScript.world).toBe("clockwork")
					expect(list[1].fxScript.worldFirst).toBe(true)
				end
			end
		)
		it(
			"D-518 天を貫く光の柱は呪われた修道院の踏破で解放し、修道院の宝箱で必ず1回見せる",
			function()
				local ABBEY = "dng_abbey"
				for seed = 1, 6 do
					local s = state(seed, ABBEY)
					for _, id in { "meadow", "ocean", "worldtree", "clockwork" } do
						s.chestWorlds.seen[id] = true
					end
					expect((ChestFx.pendingWorld(s, master) :: any).id).toBe("pillar")
					open(s, "dng_labyrinth", 5)
					expect(s.chestWorlds.seen.pillar).toBe(nil)
					local list = worldsOf(open(s, ABBEY, 5))
					expect(#list).toBe(1)
					expect(list[1].fxScript.world).toBe("pillar")
					expect(list[1].fxScript.worldFirst).toBe(true)
				end
			end
		)
		it("D-518 海は水没神殿の踏破で解放し、神殿の宝箱で必ず1回見せる", function()
			local TEMPLE = "dng_sunken_temple"
			for seed = 1, 6 do
				local s = state(seed, TEMPLE)
				s.chestWorlds.seen.meadow = true
				expect((ChestFx.pendingWorld(s, master) :: any).id).toBe("ocean")
				open(s, CASTLE, 5)
				expect(s.chestWorlds.seen.ocean).toBe(nil)
				local list = worldsOf(open(s, TEMPLE, 5))
				expect(#list).toBe(1)
				expect(list[1].fxScript.world).toBe("ocean")
				expect(list[1].fxScript.worldFirst).toBe(true)
			end
		end)
		it("D-518 解放の前・浅い山では差し替えず、記録もしない", function()
			local s = state(3)
			s.clearedDungeons[CASTLE] = nil
			expect(ChestFx.pendingWorld(s, master)).toBe(nil)
			expect(#worldsOf(open(s, CASTLE, 5))).toBe(0)
			local s2 = state(3)
			local src = Chest.pileSource("dng_graveyard", s2, master) :: any
			local world = ChestFx.pendingWorld(s2, master)
			expect(Chest.worldItem(s2, world, src, {}, Rng.new(1), master)).toBe(nil)
			expect(s2.chestWorlds.seen.meadow).toBe(nil)
		end)
		it("D-518・D-246 初めて開ける宝箱では差し替えない（次へ持ち越す）", function()
			local s = state(4)
			s.stats.firstChestOpenedAt = nil
			open(s, CASTLE, 1)
			expect(s.chestWorlds.seen.meadow).toBe(nil)
			expect(#worldsOf(open(s, CASTLE, 1))).toBe(1)
		end)
		it("D-518 2回目からは直前と同じ演出を続けない。同じ束では1回だけ", function()
			local s = state(5)
			local rng = Rng.new(9)
			local id, first = ChestFx.takeWorld(s, rng, master)
			expect(id).toBe("meadow")
			expect(first).toBe(true)
			local prev = id
			for _ = 1, 20 do
				local nextId, again = ChestFx.takeWorld(s, rng, master)
				expect(again).toBe(false)
				expect(nextId ~= prev).toBeTruthy()
				prev = nextId
			end
			local s2 = state(6)
			expect(#worldsOf(open(s2, CASTLE, 3))).toBe(1)
			expect(s2.chestBatch.world).toBe(true)
			s2.chestWorlds = { seen = {}, last = nil } -- もう一度未見にしても、続きの山では出さない
			expect(#worldsOf(open(s2, CASTLE, 3, false))).toBe(0)
		end)
		it("D-518 version 32 → 33 で記録を足し、画面にも届く", function()
			local s = state(7)
			s.chestWorlds = nil
			s.version = 32
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect((ChestFx.pendingWorld(s, master) :: any).id).toBe("meadow")
			local v = Protocol.view(s, master)
			expect(#ChestFx.unlockedWorlds(v, master)).toBe(1)
		end)
		it("D-518 表の間違い（ないダンジョン・重複）を検査で止める", function()
			local ok = pcall(Fixtures.master, function(d: any)
				d.ChestFxWorlds.worlds[1].afterClear = "dng_none"
			end)
			expect(ok).toBe(false)
		end)
	end)
end
