--!strict
-- 装備の見た目（D-254・D-426）
local EquipmentLook = require("../src/core/EquipmentLook")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()

	describe("D-254 装備の名前と絵は段とレアリティで変わる", function()
		it("剣は段を2つずつまとめた素材の名前になる", function()
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 1, rarity = 1 }, master)).toBe(
				"Iron Sword"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 2, rarity = 3 }, master)).toBe(
				"Iron Sword"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 5, rarity = 2 }, master)).toBe(
				"Mithril Sword"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 12, rarity = 1 }, master)).toBe(
				"Celestial Sword"
			)
		end)
		it("エピック以上は銘入りになる", function()
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 5, rarity = 4 }, master)).toBe(
				"Azure Thunder"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_wpn_sword", itemLevel = 12, rarity = 6 }, master)).toBe(
				"Godslayer"
			)
		end)
		it("指輪・護符は4段ずつまとめ、銘入りはない", function()
			expect(EquipmentLook.nameEn({ baseId = "eq_sub_ring_power", itemLevel = 4, rarity = 6 }, master)).toBe(
				"Ring of Power"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_sub_ring_power", itemLevel = 5, rarity = 1 }, master)).toBe(
				"Ring of Might"
			)
			expect(EquipmentLook.nameEn({ baseId = "eq_sub_amulet_learning", itemLevel = 12, rarity = 1 }, master)).toBe(
				"Amulet of Enlightenment"
			)
		end)
		it("アイテムレベルのない古い品は段1として扱う", function()
			expect(EquipmentLook.nameEn({ baseId = "eq_arm_chainmail", rarity = 1 }, master)).toBe("Chainmail")
		end)
		it("見た目には画像のアセットIDがある", function()
			local img = EquipmentLook.image({ baseId = "eq_wpn_staff", itemLevel = 3, rarity = 1 }, master)
			expect(img ~= nil and string.match(img, "^rbxassetid://%d+$") ~= nil).toBe(true)
		end)
	end)
	describe("D-426 同じ段に見た目が3種あり、品ごとに決まって変わらない", function()
		local function item(uid: string?, itemLevel: number, rarity: number, look: number?): any
			return { uid = uid, baseId = "eq_wpn_sword", itemLevel = itemLevel, rarity = rarity, look = look }
		end
		it("種類は通し番号 N から N mod 3 + 1 で決まる（乱数は使わない）", function()
			expect(EquipmentLook.variant(item("eq_3", 1, 1), master)).toBe(1)
			expect(EquipmentLook.variant(item("eq_1", 1, 1), master)).toBe(2)
			expect(EquipmentLook.variant(item("eq_2", 1, 1), master)).toBe(3)
			expect(EquipmentLook.nameEn(item("eq_3", 1, 1), master)).toBe("Iron Sword")
			expect(EquipmentLook.nameEn(item("eq_1", 1, 1), master)).toBe("Iron Falchion")
			expect(EquipmentLook.nameEn(item("eq_2", 1, 1), master)).toBe("Iron Broadsword")
		end)
		it("品が look を持っていれば（旅の商人の品）それを使う", function()
			expect(EquipmentLook.nameEn(item("eq_3", 1, 1, 2), master)).toBe("Iron Falchion")
			expect(EquipmentLook.nameEn(item(nil, 1, 1, 3), master)).toBe("Iron Broadsword")
		end)
		it("uid も look もない品は種類1", function()
			expect(EquipmentLook.nameEn(item(nil, 1, 1), master)).toBe("Iron Sword")
		end)
		it("銘入りも種類ごとに別の銘になる", function()
			expect(EquipmentLook.nameEn(item("eq_3", 1, 4), master)).toBe("Wolffang")
			expect(EquipmentLook.nameEn(item("eq_1", 1, 4), master)).toBe("Tuskcleaver")
			expect(EquipmentLook.nameEn(item("eq_2", 1, 4), master)).toBe("Hawkwing")
		end)
		it(
			"段7（ダンジョン13〜14）はオリハルコン、段8（15〜16）は星鍛え。深層はいちばん上の段",
			function()
				expect(EquipmentLook.nameEn(item("eq_3", 13, 1), master)).toBe("Orichalcum Sword")
				expect(EquipmentLook.nameEn(item("eq_1", 16, 1), master)).toBe("Starforged Falchion")
				expect(EquipmentLook.nameEn(item("eq_3", 20, 1), master)).toBe("Starforged Sword")
				expect(EquipmentLook.nameEn(item("eq_2", 15, 6), master)).toBe("Nova Edge")
			end
		)
		it("指輪・護符は段4（13〜16）を足し、種類で形の語が変わる", function()
			local ring = { uid = "eq_3", baseId = "eq_sub_ring_power", itemLevel = 13, rarity = 1 }
			expect(EquipmentLook.nameEn(ring, master)).toBe("Ring of the Titan")
			ring.uid = "eq_1"
			expect(EquipmentLook.nameEn(ring, master)).toBe("Band of the Titan")
			local amulet = { uid = "eq_2", baseId = "eq_sub_amulet_learning", itemLevel = 1, rarity = 1 }
			expect(EquipmentLook.nameEn(amulet, master)).toBe("Talisman of Learning")
		end)
		it(
			"どの基本アイテム×段×種類（銘入りも）にも見た目の行があり、絵がある",
			function()
				local missing = {}
				for _, b in master.raw.EquipmentBases do
					local acc = b.kind == "accessory"
					local bands = if acc then 4 else 8
					for band = 1, bands do
						for v = 1, master.K.equipLookVariants do
							for _, named in (if acc then { false } else { false, true }) :: { boolean } do
								local slot = master.equipmentLooks[b.id][band]
								local look = slot and slot[if named then "named" else "normal"][v]
								if look == nil or master.images.equipment[look.id] == nil then
									table.insert(missing, `{b.id}:{band}:{v}:{named}`)
								end
							end
						end
					end
				end
				expect(missing).toEqual({})
			end
		)
	end)
end
