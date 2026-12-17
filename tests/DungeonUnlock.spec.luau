--!strict
-- ダンジョンの解放（Q-026・D-279）：踏破での無料解放は残し、前のダンジョンが解放済みならゴールドで先に解放できる
local Game = require("../src/core/Game")
local Fixtures = require("./helpers/Fixtures")
local MasterData = require("../src/core/MasterData")
local Data = require("../src/data")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()

	local function ctx(now: number)
		return { now = now, master = master, online = true }
	end
	local function newState(): any
		return Game.newState(master, 1, T0)
	end
	local list = master.dungeonList
	local first, second, third = list[1], list[2], list[3]

	local function unlock(s: any, id: string): any
		return Game.execute(s, { type = "UnlockDungeon", dungeonId = id }, ctx(T0))
	end

	describe("D-279 ゴールドで先に解放する", function()
		it(
			"D-279 D-407 2番目以降のダンジョンには解放の金額がある（1番目は最初から解放。深層はゴールドで解放できない）",
			function()
				expect(first.unlockGold).toBe(nil)
				for i = 2, #list do
					expect(list[i].unlockAfterClear).toBe(list[i - 1].id)
					if (list[i] :: any).deepOf then
						expect(list[i].unlockGold).toBe(nil)
					else
						expect((list[i].unlockGold or 0) > 0).toBe(true)
					end
				end
			end
		)
		it(
			"D-279 前のダンジョンが解放済みなら、踏破の前でも unlockGold を払って解放する",
			function()
				local s = newState()
				expect(s.unlockedDungeons[second.id]).toBe(nil)
				s.gold = second.unlockGold + 7
				local r = unlock(s, second.id)
				expect(r.ok).toBe(true)
				expect(s.unlockedDungeons[second.id]).toBe(true)
				expect(s.gold).toBe(7)
				expect(s.clearedDungeons[first.id]).toBe(nil)
				expect(r.events[1].type).toBe("DungeonUnlocked")
				expect(r.events[1].dungeonId).toBe(second.id)
				expect(r.events[1].gold).toBe(second.unlockGold)
			end
		)
		it("D-279 ゴールドが足りなければ解放しない（NOT_ENOUGH_GOLD）", function()
			local s = newState()
			s.gold = second.unlockGold - 1
			local r = unlock(s, second.id)
			expect(r.ok).toBe(false)
			expect(r.error).toBe("NOT_ENOUGH_GOLD")
			expect(s.unlockedDungeons[second.id]).toBe(nil)
			expect(s.gold).toBe(second.unlockGold - 1)
		end)
		it("D-279 前のダンジョンが未解放なら解放しない（DUNGEON_PREV_LOCKED）", function()
			local s = newState()
			s.gold = 10 ^ 9
			local r = unlock(s, third.id)
			expect(r.ok).toBe(false)
			expect(r.error).toBe("DUNGEON_PREV_LOCKED")
			expect(s.gold).toBe(10 ^ 9)
		end)
		it(
			"D-279 解放済みはもう一度解放できない・ないダンジョンは DUNGEON_NOT_FOUND",
			function()
				local s = newState()
				s.gold = 10 ^ 9
				expect(unlock(s, first.id).error).toBe("DUNGEON_ALREADY_UNLOCKED")
				expect(unlock(s, "dng_nowhere").error).toBe("DUNGEON_NOT_FOUND")
			end
		)
		it("D-279 先に解放したダンジョンへそのまま出発できる", function()
			local s = newState()
			s.gold = second.unlockGold
			unlock(s, second.id)
			local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = second.id }, ctx(T0))
			expect(r.ok).toBe(true)
		end)
	end)

	describe("D-456 大型ダンジョンは見せ場が重ならないよう2回目の踏破で開く", function()
		it(
			"D-456 初回踏破で次の普通のダンジョンも開く3つは unlockClears 2、時空の歪みは初回踏破",
			function()
				local normalAfter = {}
				for _, d in master.dungeonList do
					if d.unlockAfterClear then
						normalAfter[d.unlockAfterClear] = true
					end
				end
				for _, g in master.greatDungeonList do
					if normalAfter[g.unlockAfterClear] then
						expect(g.unlockClears).toBe(2)
					else
						expect(g.unlockClears or 1).toBe(1)
					end
				end
			end
		)
		it("D-456 unlockClears は 1 か 2", function()
			local d = Fixtures.clone(Data)
			d.GreatDungeons[1].unlockClears = 3
			local found = false
			for _, i in MasterData.validate(d) do
				found = found or (i.level == "error" and string.find(i.path, "unlockClears", 1, true) ~= nil)
			end
			expect(found).toBe(true)
		end)
		it("D-456 初回踏破では開かず、もう一度踏破したら開く", function()
			-- 古い墓地の踏破で開く形にした表で試す（初めから踏破できるダンジョン）
			local d = Fixtures.clone(Data)
			d.GreatDungeons[1].unlockAfterClear = first.id
			d.GreatDungeons[1].unlockClears = 2
			local m = MasterData.load(d)
			local gid = d.GreatDungeons[1].id
			local function c(now: number): any
				return { now = now, master = m, online = true }
			end
			local s, now = nil, T0
			for seed = 1, 50 do
				s = Game.newState(m, seed, T0)
				local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = first.id }, c(T0))
				assert(r.ok, r.error)
				local e = Game.query.expeditionOf(s, 1)
				if e.log.result == "clear" then
					now = e.returnAt
					Game.advance(s, c(now))
					break
				end
				s = nil
			end
			assert(s, "50 seed で踏破できなかった")
			expect(s.clearedDungeons[first.id]).toBe(true)
			expect(s.unlockedDungeons[gid]).toBe(nil)
			local unlockedAt = nil
			for _ = 1, 30 do
				local r = Game.execute(s, { type = "Dispatch", partyIndex = 1, dungeonId = first.id }, c(now))
				assert(r.ok, r.error)
				local e = Game.query.expeditionOf(s, 1)
				now = e.returnAt
				local evs = Game.advance(s, c(now))
				if e.log.result == "clear" then
					for _, ev in evs do
						if ev.type == "DungeonUnlocked" and ev.dungeonId == gid then
							unlockedAt = ev.at
						end
					end
					break
				end
			end
			expect(unlockedAt ~= nil).toBe(true)
			expect(s.unlockedDungeons[gid]).toBe(true)
		end)
	end)
end
