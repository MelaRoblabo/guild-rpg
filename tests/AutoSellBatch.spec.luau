--!strict
-- 自動売却の線と開封の束（D-350）：結果の画面で線を動かすと、今回開けた品をその場で倉庫とゴールドに振り分け直す
local AutoSell = require("../src/core/AutoSell")
local Chest = require("../src/core/Chest")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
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
	local function settings(o: any): any
		return {
			enabled = if o.enabled == nil then true else o.enabled,
			maxRarity = o.maxRarity or 2,
			keepModified = if o.keepModified == nil then true else o.keepModified,
			sellWeaker = o.sellWeaker == true,
		}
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

	describe("D-350 売るかの判定", function()
		it(
			"D-350 線（maxRarity）以下を売り、線より上は残す。線が一番左（enabled = false）なら売らない",
			function()
				local s = newState()
				local a, b = item(s, "eq_arm_leather", 2), item(s, "eq_arm_leather", 3)
				expect(AutoSell.wants(s, a, settings({ maxRarity = 2 }), master)).toBe(true)
				expect(AutoSell.wants(s, b, settings({ maxRarity = 2 }), master)).toBe(false)
				expect(AutoSell.wants(s, b, settings({ maxRarity = 3 }), master)).toBe(true)
				expect(AutoSell.wants(s, a, settings({ enabled = false }), master)).toBe(false)
			end
		)
		it(
			"D-350 エンチャント（中ランク以上）を残すがオンなら、線の下でも弱くても残す",
			function()
				local s = newState()
				local mid = item(s, "eq_arm_leather", 1, "mod_str_2")
				local low = item(s, "eq_arm_leather", 1, "mod_str_1")
				expect(AutoSell.wants(s, mid, settings({ sellWeaker = true }), master)).toBe(false)
				expect(AutoSell.wants(s, low, settings({}), master)).toBe(true) -- 低ランクは残さない（D-313 ③）
				expect(AutoSell.wants(s, mid, settings({ keepModified = false }), master)).toBe(true)
			end
		)
		it(
			"D-350 弱い品も売るがオンなら、線より上でも付けられる全員の今の装備より弱い品を売る（D-175 と同じ判定）",
			function()
				local s = newState()
				local warrior = advOf(s, "job_warrior")
				s.equipment[warrior.equipment.weapon].rarity = 5 -- 戦士の剣をレジェンダリーに
				local rareSword = item(s, "eq_wpn_sword", 3)
				expect(AutoSell.wants(s, rareSword, settings({ sellWeaker = false }), master)).toBe(false)
				expect(AutoSell.wants(s, rareSword, settings({ sellWeaker = true }), master)).toBe(true)
				expect(Inventory.isWeakForBulkSell(s, rareSword, master)).toBe(true)
			end
		)
		it("D-350 保護中・装備中・商人で買った品は売らない", function()
			local s = newState()
			local a = item(s, "eq_arm_leather", 1)
			a.locked = true
			local b = item(s, "eq_arm_leather", 1)
			b.fromMerchant = true
			expect(AutoSell.wants(s, a, settings({}), master)).toBe(false)
			expect(AutoSell.wants(s, b, settings({}), master)).toBe(false)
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
	describe("D-350 セーブの移行", function()
		it("D-350 v20 → v21：自動売却に sellWeaker（初期はオン）を足す", function()
			local s = Game.newState(master, 1, T0)
			s.version = 20
			s.settings.autoSell.sellWeaker = nil
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.settings.autoSell.sellWeaker).toBe(true)
		end)
	end)
end
