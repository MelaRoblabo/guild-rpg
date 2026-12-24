--!strict
-- 宝箱の演出のバッジ（ChestFx.badgesFor、ChestFxWorlds の badgeId。06章 §25d。D-519）
local ChestFx = require("../src/core/ChestFx")
local Data = require("../src/data")
local MasterData = require("../src/core/MasterData")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	local function withIds(d: any)
		for i, w in d.ChestFxWorlds.worlds do
			w.badgeId = 100 + i
			w.badgeIdProd = 200 + i
		end
		d.ChestFxWorlds.allBadge.badgeId = 100
		d.ChestFxWorlds.allBadge.badgeIdProd = 200
	end
	local function seen(...: string): any
		local s = { chestWorlds = { seen = {} } }
		for _, id in { ... } do
			s.chestWorlds.seen[id] = true
		end
		return s
	end

	describe("宝箱の演出のバッジ", function()
		it("D-519 見た演出の番号だけを返す。番号が 0・表にない鍵は返さない", function()
			local master = Fixtures.master(withIds)
			expect(#ChestFx.badgesFor(seen(), master)).toBe(0)
			local ids = ChestFx.badgesFor(seen("ocean", "none"), master)
			expect(#ids).toBe(1)
			expect(ids[1]).toBe(102)
			local none = Fixtures.master(function(d: any)
				withIds(d)
				d.ChestFxWorlds.worlds[2].badgeId = 0
			end)
			expect(#ChestFx.badgesFor(seen("ocean"), none)).toBe(0)
		end)
		it(
			"8種すべてのバッジは、8種がそろうまで付かない（表がまだ8行ないときも）",
			function()
				local master = Fixtures.master(withIds)
				local requires = master.chestFxWorlds.allBadge.requires
				expect(#requires).toBe(8)
				local made = {}
				for _, w in master.chestFxWorlds.worlds do
					table.insert(made, w.id)
				end
				if #made < 8 then
					expect(table.find(ChestFx.badgesFor(seen(table.unpack(made)), master), 100)).toBe(nil)
				end
				expect(table.find(ChestFx.badgesFor(seen(table.unpack(requires)), master), 100) ~= nil).toBeTruthy()
			end
		)
		it("D-519 本番では本番の番号に替わり、元の表は変わらない", function()
			local data = table.clone(Data) :: any
			data.ChestFxWorlds = {
				worlds = { { id = "meadow", afterClear = "dng_castle", badgeId = 11, badgeIdProd = 21 } },
				allBadge = { badgeId = 12, badgeIdProd = 22, requires = { "meadow" } },
				first = Data.ChestFxWorlds.first,
			}
			local prod = MasterData.forUniverse(data, Data.Products.universes.prod)
			expect(prod.ChestFxWorlds.worlds[1].badgeId).toBe(21)
			expect(prod.ChestFxWorlds.allBadge.badgeId).toBe(22)
			expect(data.ChestFxWorlds.worlds[1].badgeId).toBe(11)
			expect(MasterData.forUniverse(data, Data.Products.universes.dev)).toBe(data)
		end)
		it("D-519 番号の重複・条件の書きもれを検査で止める", function()
			local dup = pcall(Fixtures.master, function(d: any)
				withIds(d)
				d.ChestFxWorlds.worlds[2].badgeId = 101
			end)
			expect(dup).toBe(false)
			local missing = pcall(Fixtures.master, function(d: any)
				table.remove(d.ChestFxWorlds.allBadge.requires, 1)
			end)
			expect(missing).toBe(false)
		end)
	end)
end
