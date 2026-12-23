--!strict
-- 宝箱を少なく・重く（D-408）と、宝箱のレア度の考え方（D-409）：箱の格・天井。基本は等確率（D-439・D-440）
local Chest = require("../src/core/Chest")
local Events = require("../src/core/Events")
local ChestFx = require("../src/core/ChestFx")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K
	local L = master.raw.LootTables.chest
	local T0 = 1000

	local function newState()
		return Game.newState(master, 1, T0)
	end

	-- パーティ1の人の今の装備を、とても強い品にする（古い墓地の品では誰も強くならない）
	local function strongGear(s: any)
		for _, uid in s.parties[1].slots do
			local adv = s.adventurers[uid]
			if adv then
				for _, eUid in adv.equipment do
					local e = s.equipment[eUid]
					e.rarity, e.grade, e.itemLevel = master.rarityCount, 3, 12
				end
			end
		end
	end

	local function openOne(s: any, rng: Rng.Rng): any
		local source = Chest.pileSource("dng_graveyard", s, master)
		local base = ChestFx.context(s, source, master).baselines
		return Chest.open(s, { pileKey = "dng_graveyard", rank = 1 }, rng, master, base), base
	end

	describe("箱の格（D-409 ①）", function()
		it("D-409 D-479 宝箱1つに装備1つ。箱の中にゴールド・アイテムは入らない", function()
			local d = master.dungeons.gdg_azure_tomb -- 指南書が出る大型ダンジョンでも箱には入らない
			local rng = Rng.new(1)
			for rank = 1, master.rarityCount do
				for _ = 1, 20 do
					local c = Chest.rollContents(rank, d, rng, master)
					expect(#c.equipment).toBe(1)
					expect(c.gold).toBe(0)
					expect(next(c.items)).toBe(nil)
				end
			end
			expect(Chest.maxEquipmentPerChest(master)).toBe(1)
		end)
		it(
			"D-409 D-479 宝箱のイベント1回で、格ごとの数（dropCountByRank）の同じランクの箱が落ちる",
			function()
				local d = master.dungeons.dng_graveyard
				for rank = 1, master.rarityCount do
					local rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 }
					local calls = 0
					local ranks = Events.secureChest({
						members = {},
						dungeon = {
							chestRarityTable = { { rank = rank, weight = 1 } },
							battleReward = d.battleReward,
							sellableItems = d.sellableItems,
						},
						rng = Rng.new(rank),
						K = K,
						rewards = rewards,
						giftTriggers = {},
						onChest = function()
							calls += 1
						end,
						loot = L,
					})
					expect(#ranks).toBe(L.dropCountByRank[rank])
					expect(#rewards.chests).toBe(L.dropCountByRank[rank])
					expect(calls).toBe(L.dropCountByRank[rank]) -- 増やす効果（D-471）は落ちた箱1つごとに掛かる
					for _, c in rewards.chests do
						expect(c.rank).toBe(rank)
					end
				end
			end
		)
		it(
			"D-409 D-479 宝箱のイベントのその場で、売却用アイテムかゴールドが1つ入る（箱の外）",
			function()
				local d = master.dungeons.dng_ruins
				local rng = Rng.new(5)
				local golds, materials = 0, 0
				for _ = 1, 4000 do
					local rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 0 }
					Events.rollExtras(
						{ members = {}, dungeon = d, rng = rng, K = K, rewards = rewards, giftTriggers = {}, loot = L },
						2
					)
					local n = 0
					for id, c in rewards.items do
						expect(master.items[id].kind).toBe("sellable")
						n += c
					end
					if rewards.gold > 0 then
						expect(rewards.gold).toBe(math.floor(d.battleReward.gold * L.goldMult * K.sellRarityMult[2]))
						golds += 1
					end
					expect(n + (if rewards.gold > 0 then 1 else 0)).toBe(1)
					materials += n
				end
				local total, wGold = 0, 0
				for _, w in L.extraWeights do
					total += w.weight
					if w.id == "gold" then
						wGold += w.weight
					end
				end
				expect(golds / 4000).toBeCloseTo(wGold / total, 0.03)
				expect(materials / 4000).toBeCloseTo(1 - wGold / total, 0.03)
			end
		)
		it("D-409 統計: 装備1個ごとに確率どおり1段上のレアリティになる", function()
			local d = master.dungeons.dng_graveyard
			local rng = Rng.new(2)
			local n, up = 0, 0
			for _ = 1, 8000 do
				for _, e in Chest.rollContents(1, d, rng, master, { maxRank = 2 }).equipment do
					n += 1
					if e.rarity == 2 then
						up += 1
					else
						expect(e.rarity).toBe(1)
					end
				end
			end
			expect(up / n).toBeCloseTo(L.rarityUpChanceByRank[1], 0.01)
		end)
		it("D-409 1段上は表の一番上まで（maxRank を超えない）", function()
			local d = master.dungeons.dng_graveyard
			local rng = Rng.new(3)
			for _ = 1, 500 do
				for _, e in Chest.rollContents(2, d, rng, master, { maxRank = 2 }).equipment do
					expect(e.rarity).toBe(2)
				end
			end
			expect(Chest.topRank({ 5, 3, 0, 0 })).toBe(2)
			expect(Chest.topRank({ 0, 0, 1 })).toBe(3)
		end)
		it("D-408 開封では山の表の一番上まで1段上がる", function()
			local s = newState()
			local top = Chest.topRank(master.dungeons.dng_graveyard.chestRarityWeights)
			local rng = Rng.new(4)
			local seen = {}
			for _ = 1, 300 do
				local res = Chest.open(s, { pileKey = "dng_graveyard", rank = top }, rng, master)
				for _, uid in res.equipmentUids do
					seen[s.equipment[uid].rarity] = true
				end
			end
			expect(seen[top]).toBe(true)
			expect(seen[top + 1]).toBe(nil)
		end)
	end)

	describe("基本は等確率（D-439。D-409 ③の種類の寄せをやめた）", function()
		it(
			"D-439 統計: 宝箱の基本は13種から等確率で、部位の割合は種類の数どおり",
			function()
				local d = master.dungeons.dng_graveyard
				local rng = Rng.new(5)
				local counts, n = {}, 0
				for _ = 1, 6000 do
					for _, e in Chest.rollContents(1, d, rng, master).equipment do
						counts[e.baseId] = (counts[e.baseId] or 0) + 1
						n += 1
					end
				end
				local bases = master.raw.EquipmentBases
				for _, b in bases do
					expect((counts[b.id] or 0) / n).toBeCloseTo(1 / #bases, 0.01)
				end
			end
		)
		it("D-439 所属の職業の人数で基本の出方が変わらない", function()
			local function share(s: any): number
				local rng = Rng.new(11)
				local acc, n = 0, 0
				for _ = 1, 1500 do
					s.loot.dry = 0 -- 天井（D-409 ②）は別に確かめる。ここでは寄せが入らないようにする
					local source = Chest.pileSource("dng_graveyard", s, master)
					local base = ChestFx.context(s, source, master).baselines
					local r = Chest.open(s, { pileKey = "dng_graveyard", rank = 1 }, rng, master, base)
					for _, uid in r.equipmentUids do
						if master.equipmentBases[s.equipment[uid].baseId].kind == "accessory" then
							acc += 1
						end
						n += 1
						s.equipment[uid] = nil
					end
				end
				return acc / n
			end
			local s1 = newState() -- 戦士・盗賊・魔法使い・僧侶 各1人
			strongGear(s1)
			local s2 = newState()
			strongGear(s2)
			-- 戦士を8人足しても、剣や指輪の出方は変わらない（同じシードなら同じ結果）
			local any = s2.adventurers[s2.parties[1].slots[1]]
			for i = 1, 8 do
				local copy = table.clone(any)
				copy.uid = "adv_copy" .. i
				copy.jobId = "job_warrior"
				copy.equipment = {}
				s2.adventurers[copy.uid] = copy
			end
			local a, b = share(s1), share(s2)
			expect(a).toBeCloseTo(4 / #master.raw.EquipmentBases, 0.02)
			expect(b).toBeCloseTo(a, 0.02)
		end)
	end)

	describe("天井の基本は等確率（D-440）", function()
		local function pityShares(s: any): ({ [string]: number }, number)
			local rng = Rng.new(21)
			local source = Chest.pileSource("dng_graveyard", s, master)
			local base = ChestFx.context(s, source, master).baselines
			local counts, n = {}, 0
			for _ = 1, 6500 do
				local e = Chest.pityItem(s, 1, master.dungeons.dng_graveyard, base, rng, master)
				counts[e.baseId] = (counts[e.baseId] or 0) + 1
				n += 1
			end
			return counts, n
		end
		it(
			"D-440 D-505 統計: パーティの誰かの職業に合い、戦力に入る基本から等確率（人数で重ならない）",
			function()
				local s = newState() -- 戦士・盗賊・魔法使い・僧侶 各1人：風の指輪と修練の護符のほかすべてが候補
				strongGear(s)
				local counts, n = pityShares(s)
				local total = #master.raw.EquipmentBases - 2
				for _, b in master.raw.EquipmentBases do
					if b.id == "eq_sub_ring_wind" or b.id == "eq_sub_amulet_learning" then
						expect(counts[b.id]).toBe(nil)
					else
						expect((counts[b.id] or 0) / n).toBeCloseTo(1 / total, 0.013)
					end
				end
			end
		)
		it(
			"D-440 D-505 統計: パーティが戦士だけなら、戦士に合い戦力に入る基本だけから等確率",
			function()
				local s = newState()
				strongGear(s)
				for _, uid in s.parties[1].slots do
					local adv = s.adventurers[uid]
					if adv then
						adv.jobId = "job_warrior"
					end
				end
				local counts, n = pityShares(s)
				local allowed = 0
				for _, b in master.raw.EquipmentBases do
					if Inventory.fitsJob("job_warrior", b.id, master) then
						allowed += 1
					else
						expect(counts[b.id]).toBe(nil)
					end
				end
				for _, c in counts do
					expect(c / n).toBeCloseTo(1 / allowed, 0.015)
				end
			end
		)
	end)

	describe("天井（D-409 ②）", function()
		it("D-409 今より強くなる品が出なければ数え、出れば 0 に戻す", function()
			local s = newState()
			strongGear(s)
			local rng = Rng.new(6)
			for i = 1, 5 do
				openOne(s, rng)
				expect(s.loot.dry).toBe(i)
			end
			-- 弱い装備に戻すと、すぐに強くなる品が出る（コモン+0 より上の品）
			local s2 = newState()
			s2.loot.dry = 3
			local hit = false
			for _ = 1, 20 do
				local res, base = openOne(s2, rng)
				for _, uid in res.equipmentUids do
					if ChestFx.passes(s2, s2.equipment[uid], base, master) then
						hit = true
					end
				end
				if hit then
					expect(s2.loot.dry).toBe(0)
					break
				end
			end
			expect(hit).toBe(true)
		end)
		it("D-409 lootPityChests 箱続けて出なければ、次の箱で寄せる", function()
			local s = newState()
			strongGear(s)
			local rng = Rng.new(7)
			for _ = 1, K.lootPityChests do
				expect(openOne(s, rng).pity).toBe(false)
			end
			expect(s.loot.dry).toBe(K.lootPityChests)
			expect(openOne(s, rng).pity).toBe(true) -- 古い墓地の品では誰も強くならないので、寄せても数は 0 に戻らない
			expect(s.loot.dry).toBe(K.lootPityChests + 1)
		end)
		it("D-409 寄せた品はパーティの誰かが付けられ、強くなれるなら門を通る", function()
			local s = newState()
			local rng = Rng.new(8)
			for _ = 1, 30 do
				s.loot.dry = K.lootPityChests
				local res, base = openOne(s, rng)
				expect(res.pity).toBe(true)
				local item = s.equipment[res.equipmentUids[1]]
				expect(ChestFx.passes(s, item, base, master)).toBe(true)
				expect(s.loot.dry).toBe(0)
			end
		end)
	end)

	describe("深層とレアリティ7・8段目（D-407）", function()
		it(
			"D-407 深層は成長のダンジョンの後に4つ並び、元のダンジョンがあり、ゴールドで解放できない",
			function()
				local list = master.dungeonList
				local deep = {}
				for i, d in list do
					if d.deepOf then
						table.insert(deep, i)
						expect(master.dungeons[d.deepOf]).toBeTruthy()
						expect(master.dungeons[d.deepOf].deepOf).toBe(nil)
						expect(d.unlockGold).toBe(nil)
						expect(d.tier).toBe(i)
					end
				end
				expect(#deep).toBe(4)
				expect(deep[1]).toBe(#list - 3)
				expect(list[deep[1]].unlockAfterClear).toBe("dng_sky_throne")
			end
		)
		it("D-407 7・8段目は深層の表だけに出る", function()
			expect(master.rarityCount).toBe(8)
			for _, d in master.dungeonList do
				for r = 7, #d.chestRarityWeights do
					if d.chestRarityWeights[r] > 0 then
						expect(d.deepOf ~= nil).toBe(true)
					end
				end
			end
			-- 深層でない表に置くと検証で止める
			local ok = pcall(function()
				Fixtures.master(function(d)
					d.Dungeons[12].chestRarityWeights = { 1, 12, 30, 32, 15, 9, 1 }
				end)
			end)
			expect(ok).toBe(false)
		end)
		it("D-407 天空の玉座の格6の箱は7段目へ上がらない（表の一番上まで）", function()
			local s = newState()
			local rng = Rng.new(9)
			for _ = 1, 300 do
				local res = Chest.open(s, { pileKey = "dng_sky_throne", rank = 6 }, rng, master)
				for _, uid in res.equipmentUids do
					expect(s.equipment[uid].rarity).toBe(6)
				end
			end
		end)
	end)

	describe("セーブの移行（D-409）", function()
		it("D-409 v23 → v24 で天井の数を足す", function()
			local s = newState()
			s.loot = nil
			s.version = 23
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.loot).toEqual({ dry = 0 })
		end)
		it("D-412 D-413 v23 → v24 でレイドの段位を1に、レアドロップを品ごとの数に", function()
			local s = newState()
			s.raidRank = nil
			s.rareDrop = { day = 5, count = 1 }
			s.version = 23
			Migration.migrate(s, master)
			expect(s.raidRank).toBe(1)
			expect(s.rareDrop).toEqual({ day = 5, counts = { itm_potion_appearance_change = 1 } })
			expect(newState().raidRank).toBe(1)
		end)
	end)
end
