--!strict
-- 自動売却の線（D-504：戦力の線）と開封の束（D-350・D-351）
local AutoSell = require("../src/core/AutoSell")
local Power = require("../src/core/Power")
local Chest = require("../src/core/Chest")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()

	local function exec(s: any, cmd: any): any
		return Game.execute(s, cmd, { now = T0, master = master, online = true })
	end
	local function newState()
		local s = Game.newState(master, 1, T0)
		s.expansions.warehouseSize = 100000
		s.stats.firstChestOpenedAt = T0 -- 初回の確定の装備（D-246 ①）は FirstChest.spec で見る
		-- 開封の束の Keep を見るため、ほとんどの品を売る線にする（割合の範囲はコマンドでだけ見る）
		s.settings.autoSell.ratio = 1000
		return s
	end
	local function advOf(s: any, jobId: string): any
		for _, a in s.adventurers do
			if a.jobId == jobId then
				return a
			end
		end
		error("いない: " .. jobId)
	end
	local function item(s: any, baseId: string, rarity: number, modifierId: string?): any
		return Inventory.newEquipment(s, {
			baseId = baseId,
			rarity = rarity,
			grade = 0,
			itemLevel = 1,
			modifierIds = if modifierId then { modifierId } else nil,
		})
	end
	-- 束の品の数（倉庫にある・売った）
	local function counts(s: any): (number, number)
		local kept, sold = 0, 0
		for _, e in s.chestBatch.entries do
			if e.sold then
				sold += 1
			elseif s.equipment[e.uid] then
				kept += 1
			end
		end
		return kept, sold
	end

	-- 品をパーティの人に付ける（付けていた品は倉庫へ）
	local function wear(s: any, adv: any, slot: string, uid: string)
		local old = adv.equipment[slot]
		if old and s.equipment[old] then
			s.equipment[old].equippedBy = nil
		end
		adv.equipment[slot] = uid
		s.equipment[uid].equippedBy = adv.uid
	end
	describe("D-504 戦力の線", function()
		it("D-468 D-504 平均は、空いた枠と待機中の人を数えない", function()
			local s = newState()
			local party = s.parties[1]
			local members = {}
			for _, uid in party.slots do
				if uid ~= Party.EMPTY then
					table.insert(members, s.adventurers[uid])
				end
			end
			expect(#members >= 2).toBe(true)
			local function mean(advs: { any }): number
				local sum, n = 0, 0
				for _, adv in advs do
					local uid = adv.equipment.weapon
					if uid then
						sum += math.log(Power.item(s, s.equipment[uid], master))
						n += 1
					end
				end
				return math.exp(sum / n)
			end
			-- 1人目の武器をレジェンダリーに、2人目の武器を外す（空いた枠）
			s.equipment[members[1].equipment.weapon].rarity = 5
			s.equipment[members[2].equipment.weapon].equippedBy = nil
			members[2].equipment.weapon = nil
			expect(AutoSell.averages(s, master).weapon).toBeCloseTo(mean(members), 1e-6)
			-- パーティから外した人（待機中）の装備は数えない
			local out = members[#members]
			for i, uid in party.slots do
				if uid == out.uid then
					party.slots[i] = Party.EMPTY
				end
			end
			s.equipment[out.equipment.weapon].rarity = 6
			table.remove(members)
			expect(AutoSell.averages(s, master).weapon).toBeCloseTo(mean(members), 1e-6)
		end)
		-- どの枠でも同じ高さの線
		local function flat(v: number): any
			return { weapon = v, armor = v, sub = v, utility = v }
		end
		it("D-504 線 = 割合 × その枠の装備の戦力の幾何平均。割合 0 は売らない", function()
			local s = newState()
			local sum, n = 0, 0
			for _, uid in s.parties[1].slots do
				local adv = s.adventurers[uid]
				local item0 = adv and s.equipment[adv.equipment.weapon]
				if item0 then
					sum += math.log(Power.item(s, item0, master))
					n += 1
				end
			end
			local avg = math.exp(sum / n)
			expect(AutoSell.averages(s, master).weapon).toBeCloseTo(avg, 1e-6)
			expect(AutoSell.lines(s, 0.5, master).weapon).toBeCloseTo(0.5 * avg, 1e-6)
			expect(AutoSell.lines(s, 0, master)).toEqual(flat(0))
			-- 武器が育つと武器の線だけが上がる
			local armor = AutoSell.lines(s, 0.5, master).armor
			wear(s, advOf(s, "job_warrior"), "weapon", item(s, "eq_wpn_sword", 6).uid)
			expect(AutoSell.lines(s, 0.5, master).weapon > 0.5 * avg).toBe(true)
			expect(AutoSell.lines(s, 0.5, master).armor).toBeCloseTo(armor, 1e-6)
		end)
		it(
			"D-504 付けている品がない枠の線は、最低の品（コモン+0・アイテムレベル1）から出す",
			function()
				local s = newState()
				for _, p in s.parties do
					for i in p.slots do
						p.slots[i] = Party.EMPTY
					end
				end
				for _, lane in { "weapon", "armor", "sub" } do
					local v = AutoSell.averages(s, master)[lane]
					expect(v > 0 and v < 100).toBe(true)
				end
			end
		)
		it("D-504 戦力が線以下の品を売り、線より上は残す。線 0 なら売らない", function()
			local s = newState()
			local a = item(s, "eq_arm_leather", 2)
			local b = item(s, "eq_arm_leather", 4)
			local pa = Power.item(s, a, master)
			expect(AutoSell.wants(s, a, flat(pa), master)).toBe(true) -- ちょうど線の品も売る
			expect(AutoSell.wants(s, b, flat(pa), master)).toBe(false)
			expect(AutoSell.wants(s, a, flat(pa - 0.5), master)).toBe(false)
			expect(AutoSell.wants(s, a, flat(0), master)).toBe(false)
		end)
		it(
			"D-504 戦力に入らない補助（護符・風の指輪）は、レアリティとグレードで比べる",
			function()
				local s = newState()
				local lines = { weapon = 1e9, armor = 1e9, sub = 1e9, utility = 2 }
				expect(AutoSell.wants(s, item(s, "eq_sub_amulet_learning", 1), lines, master)).toBe(true)
				expect(AutoSell.wants(s, item(s, "eq_sub_ring_wind", 6), lines, master)).toBe(false)
			end
		)
		it(
			"D-504 線より下でも、保護中・装備中・商人で買った品・特産品・レリックは売らない",
			function()
				local s = newState()
				local lines = flat(1e9)
				local function make(field: string, value: any): any
					local e = item(s, "eq_arm_leather", 1)
					e[field] = value
					return e
				end
				for field, value in
					{
						locked = true,
						equippedBy = "adv_x",
						fromMerchant = true,
						signatureId = "sig_x",
						relicId = "rel_x",
					} :: any
				do
					expect(AutoSell.wants(s, make(field, value), lines, master)).toBe(false)
				end
				expect(AutoSell.wants(s, item(s, "eq_arm_leather", 1), lines, master)).toBe(true)
			end
		)
		it(
			"D-504 開けたときは設定の割合の線で売る（売った品は線以下、残した品は線より上）",
			function()
				local s = newState()
				s.equipment[advOf(s, "job_warrior").equipment.weapon].rarity = 6 -- 平均を上げる
				s.settings.autoSell.ratio = master.K.autoSellMaxRatio
				local lines = AutoSell.lines(s, s.settings.autoSell.ratio, master)
				Chest.add(s, "dng_ruins", 1, 40)
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 40, newBatch = true })
				for _, e in s.chestBatch.entries do
					local v, lane = AutoSell.rating(s, e.item, master)
					expect(e.sold).toBe(v <= lines[lane] + 1e-9 and not AutoSell.protected(e.item))
				end
			end
		)
	end)

	describe("D-504 スライドバー", function()
		local OFF = 0.06
		it("D-504 左端は 0（売らない）、右端は右端の割合。間は等間隔", function()
			local lo, hi = AutoSell.sliderRange(master)
			expect(hi).toBe(master.K.autoSellMaxRatio)
			expect(lo <= master.K.autoSellDefaultRatio).toBe(true)
			expect(AutoSell.ratioAt(0, lo, hi, OFF)).toBe(0)
			expect(AutoSell.ratioAt(OFF / 2, lo, hi, OFF)).toBe(0)
			expect(AutoSell.ratioAt(OFF, lo, hi, OFF)).toBeCloseTo(lo, 1e-9)
			expect(AutoSell.ratioAt(1, lo, hi, OFF)).toBeCloseTo(hi, 1e-9)
			expect(AutoSell.ratioAt(OFF + (1 - OFF) / 2, lo, hi, OFF)).toBeCloseTo((lo + hi) / 2, 1e-9)
			for _, r in { 0.1, 0.5, 1 } do
				expect(AutoSell.ratioAt(AutoSell.posOf(r, lo, hi, OFF), lo, hi, OFF)).toBeCloseTo(r, 1e-9)
			end
			expect(AutoSell.posOf(0, lo, hi, OFF)).toBe(0)
		end)
	end)

	describe("D-350 開封の束", function()
		it(
			"D-350 開けた品は売った・残したに関わらず束に入る。newBatch で前の束を捨てて始める",
			function()
				local s = newState()
				Chest.add(s, "dng_ruins", 2, 20)
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 10, newBatch = true })
				local n1 = #s.chestBatch.entries
				expect(n1 > 0).toBe(true)
				-- newBatch = false なら同じ束に足す（All で山を続けて開けるとき）
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 5, newBatch = false })
				local n2 = #s.chestBatch.entries
				expect(n2 > n1).toBe(true)
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 5, newBatch = true })
				expect(#s.chestBatch.entries < n2).toBe(true)
				-- 付けないコマンド（自動プレイなど）も新しい束にする（溜まり続けない）
				Chest.add(s, "dng_ruins", 2, 5)
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 5 })
				expect(#s.chestBatch.entries <= 5 * Chest.maxEquipmentPerChest(master)).toBe(true)
				exec(s, { type = "CloseChestBatch" })
				expect(s.chestBatch).toBe(nil)
			end
		)
		it(
			"D-351 Keep：自動売却した品を同じ uid で倉庫に戻し、売値ぶんのゴールドを引く",
			function()
				local s = newState()
				Chest.add(s, "dng_ruins", 2, 40)
				exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 40, newBatch = true })
				local target
				for _, e in s.chestBatch.entries do
					if e.sold then
						target = e
						break
					end
				end
				expect(target ~= nil).toBe(true)
				local gold0 = s.gold
				local _, sold0 = counts(s)
				local r = exec(s, { type = "KeepAutoSold", equipmentUid = target.uid })
				expect(r.ok).toBe(true)
				expect(s.equipment[target.uid] ~= nil).toBe(true)
				expect(s.equipment[target.uid].baseId).toBe(target.item.baseId)
				expect(s.gold).toBe(gold0 - target.price)
				local _, sold1 = counts(s)
				expect(sold1).toBe(sold0 - 1)
				-- 2回目は売っていないので戻せない
				expect(exec(s, { type = "KeepAutoSold", equipmentUid = target.uid }).error).toBe("NOT_SOLD")
			end
		)
		it("D-351 Keep：倉庫の空き・所持金が足りない、束にない品は戻せない", function()
			local s = newState()
			Chest.add(s, "dng_ruins", 2, 40)
			exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 40, newBatch = true })
			local target
			for _, e in s.chestBatch.entries do
				if e.sold then
					target = e
					break
				end
			end
			s.expansions.warehouseSize = Inventory.warehouseUsage(s)
			expect(exec(s, { type = "KeepAutoSold", equipmentUid = target.uid }).error).toBe("WAREHOUSE_FULL")
			s.expansions.warehouseSize = 100000
			s.gold = 0
			expect(exec(s, { type = "KeepAutoSold", equipmentUid = target.uid }).error).toBe("NOT_ENOUGH_GOLD")
			expect(exec(s, { type = "KeepAutoSold", equipmentUid = "eq_nothing" }).error).toBe("NOT_IN_BATCH")
			exec(s, { type = "CloseChestBatch" })
			expect(exec(s, { type = "KeepAutoSold", equipmentUid = target.uid }).error).toBe("NO_BATCH")
		end)
		it("D-351 束の数：倉庫に残した・装備した・売った品を数える", function()
			local s = newState()
			Chest.add(s, "dng_ruins", 2, 40)
			exec(s, { type = "OpenChests", pileKey = "dng_ruins", count = 40, newBatch = true })
			local kept0, sold0 = counts(s)
			local q = Game.query.chestBatch(s)
			expect(q.kept + q.equipped).toBe(kept0)
			expect(q.sold).toBe(sold0)
			local gold = 0
			for _, e in s.chestBatch.entries do
				if e.sold then
					gold += e.price
				end
			end
			expect(q.soldGold).toBe(gold)
		end)
	end)
	describe("D-468 セーブの移行", function()
		it(
			"D-468 v28 → v29：自動売却と Bulk Sell の古い設定は捨てて初期値の割合にする",
			function()
				local s = Game.newState(master, 1, T0)
				s.version = 28
				s.settings.autoSell = { enabled = false, maxRarity = 3, keepModified = true, sellWeaker = true }
				s.settings.listPrefs = {
					advSort = "attack",
					bulkSellRarityMask = 7,
					bulkSellEnchantMask = 1,
					bulkSellPlus = false,
				}
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.settings.autoSell).toEqual({ ratio = master.K.autoSellDefaultRatio })
				expect(s.settings.listPrefs.advSort).toBe("attack") -- 並べ方はそのまま
				expect(s.settings.listPrefs.bulkSellRarityMask).toBe(nil)
				expect(s.settings.listPrefs.bulkSellEnchantMask).toBe(nil)
				expect(s.settings.listPrefs.bulkSellPlus).toBe(nil)
				expect(Game.query.listPrefs(s, master).bulkSellRatio).toBe(master.K.autoSellDefaultRatio)
			end
		)
		it(
			"D-504 v31 → v32：保存した割合を今の初期値にそろえて直す。0（売らない）はそのまま",
			function()
				local function after(ratio: number, bulk: number): any
					local s = Game.newState(master, 1, T0)
					s.version = 31
					s.settings.autoSell = { ratio = ratio }
					s.settings.listPrefs = { bulkSellRatio = bulk }
					Migration.migrate(s, master)
					return s.settings
				end
				local K = master.K
				local a = after(0.6667, 0)
				expect(a.autoSell.ratio).toBe(K.autoSellDefaultRatio)
				expect(a.listPrefs.bulkSellRatio).toBe(0)
				local b = after(1.15, 1 / 3)
				expect(b.autoSell.ratio).toBe(K.autoSellMaxRatio)
				expect(b.listPrefs.bulkSellRatio).toBeCloseTo(K.autoSellDefaultRatio / 2, 1e-9)
			end
		)
		it("D-350 D-468 v20 からの移行も今の形（割合）になる", function()
			local s = Game.newState(master, 1, T0)
			s.version = 20
			s.settings.autoSell = { enabled = true, maxRarity = 2, keepModified = true }
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.settings.autoSell).toEqual({ ratio = master.K.autoSellDefaultRatio })
		end)
	end)
end
