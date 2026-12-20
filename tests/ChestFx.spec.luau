--!strict
-- 開封演出の出し分け（D-317・D-318・D-364、06章 §25）
local Chest = require("../src/core/Chest")
local ChestFx = require("../src/core/ChestFx")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local MasterData = require("../src/core/MasterData")
local Party = require("../src/core/Party")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function ctx()
		return { now = T0, master = master, online = true }
	end
	-- パーティ1の先頭の冒険者と、その人の今の武器
	local function leader(s: any): any
		return s.adventurers[s.parties[1].slots[1]]
	end
	local function weaponOf(s: any, adv: any): any
		return s.equipment[adv.equipment.weapon]
	end
	local function mustEquip(s: any, adv: any, item: any, m: any)
		local err = Inventory.equip(s, adv, item, m)
		assert(err == nil, tostring(err))
	end
	local function newItem(s: any, baseId: string, rarity: number, grade: number, level: number, mod: string?): any
		return Inventory.newEquipment(s, {
			baseId = baseId,
			rarity = rarity,
			grade = grade,
			itemLevel = level,
			modifierIds = if mod then { mod } else nil,
		})
	end
	-- パーティの全員の武器を、同じ基本・同じ強さの品に付け替える
	local function equipAll(s: any, rarity: number, level: number)
		for _, uid in s.parties[1].slots do
			local adv = s.adventurers[uid]
			if adv then
				local cur = weaponOf(s, adv)
				if cur then
					local it2 = newItem(s, cur.baseId, rarity, 0, level)
					mustEquip(s, adv, it2, master)
				end
			end
		end
	end
	local function modOf(kind: string, tier: number): string
		for id, m in master.modifiers do
			if m.effect.kind == kind and m.tier == tier then
				return id
			end
		end
		error("no modifier " .. kind)
	end

	describe("D-317 価値点", function()
		it("D-317 強さの点は10点でアイテムレベル1つ分（性能の倍率の比）", function()
			local a = ChestFx.strength(1, 0, 1, K)
			local b = ChestFx.strength(1, 0, 2, K)
			expect(a).toBeCloseTo(0, 1e-9)
			expect(b - a).toBeCloseTo(K.chestFxScorePerTier, 1e-9)
			-- レアリティ・グレードも倍率どおり（差が同じなら強さの比も同じ）
			local r = ChestFx.strength(3, 0, 1, K)
			expect(r).toBeCloseTo(
				K.chestFxScorePerTier * math.log(K.equipRarityMult[3]) / math.log(K.equipTierMult),
				1e-9
			)
			local g = ChestFx.strength(1, 2, 1, K)
			expect(g).toBeCloseTo(
				K.chestFxScorePerTier * math.log(1 + 2 * K.equipGradeCoef) / math.log(K.equipTierMult),
				1e-9
			)
		end)
		it(
			"D-317 エンチャントの点は効果の種類×ランクの表。行の fxScore があればそれ",
			function()
				expect(ChestFx.enchantScore(nil, master)).toBe(0)
				expect(ChestFx.enchantScore(modOf("statPct", 3), master)).toBe(K.chestFxEnchantScore.statPct[3])
				expect(ChestFx.enchantScore(modOf("lifesteal", 3), master)).toBe(K.chestFxEnchantScore.lifesteal[3])
				expect(
					ChestFx.enchantScore(modOf("lifesteal", 3), master)
						> ChestFx.enchantScore(modOf("statPct", 3), master)
				).toBe(true)
				local m2 = Fixtures.master(function(d)
					d.Modifiers[1].fxScore = 99
				end)
				expect(ChestFx.enchantScore(m2.raw.Modifiers[1].id, m2)).toBe(99)
			end
		)
		it(
			"D-317 高ランクの吸収のエピックは、エンチャントなしのミシックより価値点が高い（Lv12）",
			function()
				local leech = { rarity = 4, grade = 0, itemLevel = 12, modifierIds = { modOf("lifesteal", 3) } }
				local plain = { rarity = 6, grade = 0, itemLevel = 12 }
				expect(ChestFx.value(leech, master) > ChestFx.value(plain, master)).toBe(true)
			end
		)
	end)

	describe("D-317 門（使えるか）", function()
		it(
			"D-317 D-364 基準点は全パーティの今の装備の中央値。空いた枠と最低装備より弱い品は最低装備の点で数える",
			function()
				local s = Game.newState(master, 1, T0)
				local floor = ChestFx.floor({ dungeon = master.dungeons.dng_castle }, master)
				expect(floor).toBeCloseTo(ChestFx.strength(1, 0, master.dungeons.dng_castle.tier, K), 1e-9)
				local base = ChestFx.baselines(s, master, floor)
				local vals = {}
				for _, p in s.parties do
					for _, uid in p.slots do
						local adv = if uid ~= Party.EMPTY then s.adventurers[uid] else nil
						if adv then
							local w = adv.equipment.weapon
							local v = if w then ChestFx.value(s.equipment[w], master) else floor
							table.insert(vals, math.max(v, floor))
						end
					end
				end
				table.sort(vals)
				local n = #vals
				local med = if n % 2 == 1 then vals[(n + 1) // 2] else (vals[n // 2] + vals[n // 2 + 1]) / 2
				expect(base.weapon).toBeCloseTo(med, 1e-9)
				-- 誰も付けていなければ、どの枠も最低装備の点（序盤の下駄）
				local empty = Game.newState(master, 1, T0)
				for _, adv in empty.adventurers do
					for slot, uid in adv.equipment do
						empty.equipment[uid].equippedBy = nil
						adv.equipment[slot] = nil
					end
				end
				expect(ChestFx.baselines(empty, master, floor).weapon).toBeCloseTo(floor, 1e-9)
				expect(ChestFx.baselines(empty, master).weapon).toBe(0)
			end
		)
		it(
			"D-317 新しく入った装備なしの人がいても、基準点を超えない品は門を通らない",
			function()
				local s = Game.newState(master, 1, T0)
				equipAll(s, 3, 3) -- 全員がレア Lv3 の武器
				local adv = leader(s)
				local baseId = weaponOf(s, adv).baseId
				-- 装備なしの人をパーティに入れる（その職業の人を複製して武器を外す）
				local newcomer = table.clone(adv)
				newcomer.uid = "adv_newcomer"
				newcomer.equipment = {}
				s.adventurers[newcomer.uid] = newcomer
				local p = s.parties[1]
				local placed = false
				for i, uid in p.slots do
					if uid == Party.EMPTY then
						p.slots[i] = newcomer.uid
						placed = true
						break
					end
				end
				if not placed then
					p.slots[#p.slots] = newcomer.uid
				end
				local bl = ChestFx.baselines(s, master)
				local weak = newItem(s, baseId, 2, 0, 3) -- 装備なしの人には強くなるが、基準点より下
				expect(ChestFx.passes(s, weak, bl, master)).toBe(false)
				local good = newItem(s, baseId, 4, 0, 3) -- 基準点より上
				expect(ChestFx.passes(s, good, bl, master)).toBe(true)
			end
		)
		it(
			"D-317 基準点を超えても、付けられる人の今の装備より弱ければ門を通らない",
			function()
				local s = Game.newState(master, 1, T0)
				equipAll(s, 2, 3)
				local adv = leader(s)
				local baseId = weaponOf(s, adv).baseId
				-- 付けられる人全員の武器をとても強くし、ほかの人の分で基準点を下げたまま比べる
				for _, uid in s.parties[1].slots do
					local a = s.adventurers[uid]
					if a and Inventory.canEquip(a.jobId, baseId, master) then
						mustEquip(s, a, newItem(s, baseId, 6, 3, 12), master)
					end
				end
				local bl = { weapon = 0, armor = 0, sub = 0 }
				local item = newItem(s, baseId, 3, 0, 3)
				expect(ChestFx.passes(s, item, bl, master)).toBe(false)
			end
		)
	end)

	describe("D-402 段（凄さの数字の比）", function()
		it(
			"D-402 凄さの数字の比の桁の線で段が決まり、どの線にも届かなければ一覧",
			function()
				local m = K.chestFxLevelDigits
				expect(#m).toBe(4) -- 線は4本：小・中・大・最大
				expect(ChestFx.level(0, K)).toBe(ChestFx.LIST)
				expect(ChestFx.level(m[1] - 0.01, K)).toBe(ChestFx.LIST)
				expect(ChestFx.level(m[1], K)).toBe(ChestFx.SMALL)
				expect(ChestFx.level(m[2], K)).toBe(ChestFx.MEDIUM)
				expect(ChestFx.level(m[3], K)).toBe(ChestFx.BIG)
				expect(ChestFx.level(m[4], K)).toBe(ChestFx.MAX)
				expect(ChestFx.level(m[4] * 10, K)).toBe(ChestFx.MAX)
				expect(ChestFx.maxLevel(K)).toBe(ChestFx.MAX)
			end
		)
		it(
			"D-402 段を決める桁は、凄さの数字をダンジョンの一番下の品の数字で割った比の桁",
			function()
				local s = Game.newState(master, 1, T0)
				local baseId = weaponOf(s, leader(s)).baseId
				local mod = nil
				for id in master.modifiers do
					mod = id
					break
				end
				for _, lv in { 1, 6, 12 } do
					local item = newItem(s, baseId, 4, 2, lv, mod)
					local bottom = newItem(s, baseId, 1, 0, lv)
					local ratio = math.log10(ChestFx.odds(item, master) / ChestFx.odds(bottom, master))
					-- 1/N は四捨五入するので、比の桁は小さな幅で合えばよい
					expect(math.abs(ChestFx.oddsDigits(item, master) - ratio) < 0.01).toBe(true)
				end
				-- ダンジョン（アイテムレベル）では変わらない
				expect(ChestFx.oddsDigits(newItem(s, baseId, 4, 2, 1), master)).toBe(
					ChestFx.oddsDigits(newItem(s, baseId, 4, 2, 12), master)
				)
			end
		)
		local function resOf(items: { any }): any
			local uids = {}
			for _, it2 in items do
				table.insert(uids, it2.uid)
			end
			return { equipmentUids = uids }
		end
		it(
			"D-364 D-402 同じ開封の中では、同じ枠の品を強い順に、良くなる人へ1人ずつ割り当てる（余った品は門を通らない。段は比の桁）",
			function()
				local s = Game.newState(master, 1, T0)
				equipAll(s, 1, 1)
				local adv = leader(s)
				local baseId = weaponOf(s, adv).baseId
				local users = 0
				for _, p in s.parties do
					for _, uid in p.slots do
						local a = if uid ~= Party.EMPTY then s.adventurers[uid] else nil
						if a and Inventory.canEquip(a.jobId, baseId, master) then
							users += 1
						end
					end
				end
				local fx = { baselines = ChestFx.baselines(s, master, 0), floor = 0 }
				-- 付けられる人の数より1つ多く、同じ強い武器を別々の箱で出す
				local results = {}
				for _ = 1, users + 1 do
					table.insert(results, resOf({ newItem(s, baseId, 4, 0, 3) }))
				end
				ChestFx.assign(s, results, fx, master)
				local passed = 0
				for _, r in results do
					if r.fxLevel > ChestFx.NONE then
						passed += 1
						expect(r.fxMargin).toBeCloseTo(ChestFx.oddsDigits(s.equipment[r.fxUid], master), 1e-9)
						expect(r.fxLevel).toBe(ChestFx.level(r.fxMargin, K))
					else
						expect(r.fxUid).toBe(nil)
					end
				end
				expect(passed).toBe(users)
				expect(results[#results].fxLevel).toBe(ChestFx.NONE) -- 同じ強さなら開けた順で、最後の箱が余る
			end
		)
		it(
			"D-402 同じ箱に複数あれば、凄さの数字の比の桁が一番大きい品で段を決める",
			function()
				local s = Game.newState(master, 1, T0)
				equipAll(s, 1, 1)
				local baseId = weaponOf(s, leader(s)).baseId
				local fx = { baselines = ChestFx.baselines(s, master, 0), floor = 0 }
				local weak, strong = newItem(s, baseId, 2, 0, 2), newItem(s, baseId, 6, 0, 6)
				local r = resOf({ weak, strong })
				ChestFx.assign(s, { r }, fx, master)
				expect(r.fxUid).toBe(strong.uid)
				expect(r.fxMargin).toBeCloseTo(ChestFx.oddsDigits(strong, master), 1e-9)
				expect(r.fxLevel).toBe(ChestFx.level(ChestFx.oddsDigits(strong, master), K))
			end
		)
	end)

	describe("D-318 漏れ防止", function()
		it(
			"D-364 D-402 どの宝箱の山でも最低装備（基準点の下駄）が出せ、山の一番良い品は最大の段に届く",
			function()
				local s = Game.newState(master, 1, T0)
				local keys = {}
				for _, d in master.dungeonList do
					table.insert(keys, d.id)
					table.insert(keys, Chest.RARE_PREFIX .. d.id)
				end
				for key, row in master.specialChests do
					if row.rarityTable then
						table.insert(keys, key)
					end
				end
				expect(#keys > 2 * #master.dungeonList).toBe(true)
				for _, key in keys do
					local src = Chest.pileSource(key, s, master)
					expect(src ~= nil).toBe(true)
					local floor = ChestFx.floor(src, master)
					expect(floor >= 0).toBe(true)
					-- 一番良い品（その山のミシック+3）は、何も付けていない人の基準点（最低装備）を上回り（門の①）、段は最大
					local best = ChestFx.strength(master.rarityCount, 3, (src :: any).dungeon.tier, K)
					expect(best > floor).toBe(true)
					local top = { baseId = master.raw.EquipmentBases[1].id, rarity = master.rarityCount, grade = 3 }
					expect(ChestFx.level(ChestFx.oddsDigits(top, master), K)).toBe(ChestFx.MAX)
				end
			end
		)
		it("D-318 エンチャントの行を足すと、表を直さなくても価値点に入る", function()
			local m2 = Fixtures.master(function(d)
				local row = table.clone(d.Modifiers[#d.Modifiers])
				row.id = "mod_test_new"
				row.family = "testfam"
				row.tier = 3
				row.effect = { kind = "lifesteal", value = 0.5 }
				table.insert(d.Modifiers, row)
			end)
			expect(ChestFx.enchantScore("mod_test_new", m2)).toBe(K.chestFxEnchantScore.lifesteal[3])
			expect(table.find(m2.modifiersByTier[3], "mod_test_new") ~= nil).toBe(true)
		end)
		it(
			"D-318 新しい効果の種類を足したのに点を決めていなければ検査で止まる",
			function()
				local d = Fixtures.clone(require("../src/data"))
				d.Constants.chestFxEnchantScore.thorns = { 5, 15 } -- 高ランクの点がない
				local found = false
				for _, i in MasterData.validate(d) do
					if i.level == "error" and string.find(i.message or "", "開封演出の点がない", 1, true) then
						found = true
					end
				end
				expect(found).toBe(true)
			end
		)
	end)

	describe("D-317 開封", function()
		it(
			"D-317 パーティがとても強い装備なら、普通の宝箱は演出なしの一覧だけ",
			function()
				local s = Game.newState(master, 3, T0)
				s.settings.autoSell.ratio = 0
				s.stats.firstChestOpenedAt = T0 -- 初回の確定の装備を入れない
				for _, uid in s.parties[1].slots do
					local adv = s.adventurers[uid]
					if adv then
						for _, slot in Inventory.SLOTS do
							local cur = if adv.equipment[slot] then s.equipment[adv.equipment[slot]] else nil
							if cur then
								mustEquip(s, adv, newItem(s, cur.baseId, 6, 3, 12, modOf("undying", 3)), master)
							end
						end
					end
				end
				Chest.add(s, "dng_graveyard", 1, 30)
				local r = Game.execute(s, { type = "OpenChests", pileKey = "dng_graveyard" }, ctx())
				expect(r.ok).toBe(true)
				expect(#r.events[1].special).toBe(0)
				expect(#r.events[1].normal).toBe(30)
			end
		)
		it(
			"D-317 D-246 初めての開封の確定の装備は少なくとも小で見せる。fxUid は開けた品",
			function()
				for seed = 1, 10 do
					local s = Game.newState(master, seed, T0)
					Chest.add(s, "dng_graveyard", 1, 1)
					local r = Game.execute(s, { type = "OpenChests", pileKey = "dng_graveyard", count = 1 }, ctx())
					local res = r.events[1].special[1]
					expect(res ~= nil).toBe(true)
					expect(res.fxLevel >= ChestFx.SMALL).toBe(true)
					expect(table.find(res.equipmentUids, res.fxUid) ~= nil).toBe(true)
				end
			end
		)
	end)

	describe("D-321 演出の台本（正直さ D-141）", function()
		it(
			"D-321 D-141 確定演出は最大だけ、封印4つは大以上だけ、昇格は実際の格で止まり降格しない",
			function()
				local maxLevel = ChestFx.maxLevel(K)
				local seenLock, seenFour = false, false
				for level = ChestFx.SMALL, maxLevel do
					for rank = 1, master.rarityCount do
						for seed = 1, 60 do
							local sc = ChestFx.script(
								level,
								rank,
								seed % 4,
								ChestFx.scriptRng(seed, level * 100 + rank),
								master
							)
							assert(sc, "script")
							expect(sc.level).toBe(level)
							expect(sc.rank).toBe(rank)
							expect(sc.climbFrom >= 1 and sc.climbFrom <= rank).toBe(true)
							if sc.lock then
								expect(level).toBe(maxLevel)
								seenLock = true
							end
							if sc.seals >= 4 then
								expect(level >= ChestFx.BIG).toBe(true)
								seenFour = true
							end
							expect(sc.seals >= 1 and sc.seals <= 4).toBe(true)
							expect(sc.holdFrom == sc.hold or sc.holdFrom == sc.hold - 1).toBe(true)
							expect(sc.holdFrom >= 0).toBe(true)
							expect(sc.chance).toBe(level >= ChestFx.BIG)
						end
					end
				end
				expect(seenLock).toBe(true)
				expect(seenFour).toBe(true)
				expect(ChestFx.script(0, 3, 0, ChestFx.scriptRng(1, 1), master)).toBe(nil)
				expect(ChestFx.script(ChestFx.LIST, 3, 0, ChestFx.scriptRng(1, 1), master)).toBe(nil) -- D-363
			end
		)
		it("D-321 D-141 確定演出・封印4つを下の段に置いた表は検査で止まる", function()
			local d = Fixtures.clone(require("../src/data"))
			d.ChestFxScripts.levels[3].lock = 0.1
			d.ChestFxScripts.levels[2].seals = { { v = 4, weight = 1 } }
			local paths = {}
			for _, i in MasterData.validate(d) do
				if i.level == "error" then
					paths[i.path] = true
				end
			end
			expect(paths["ChestFxScripts.levels[3].lock"]).toBe(true)
			expect(paths["ChestFxScripts.levels[2].seals[1].v"]).toBe(true)
		end)
		it(
			"D-321 開封の結果：演出つきの箱は段の合った台本を持ち、束には先読み・群予告が付く",
			function()
				local s = Game.newState(master, 5, T0)
				s.settings.autoSell.ratio = 0
				Chest.add(s, "dng_castle", 4, 30)
				local r = Game.execute(s, { type = "OpenChests", pileKey = "dng_castle" }, ctx())
				local ev = r.events[1]
				expect(type(ev.fxBatch)).toBe("table")
				expect(type(ev.fxBatch.foreshadow)).toBe("boolean")
				for _, x in ev.special do
					expect(x.fxScript ~= nil).toBe(true)
					expect(x.fxScript.level).toBe(x.fxLevel)
					expect(x.fxScript.rank).toBe(s.equipment[x.fxUid].rarity)
				end
				for _, x in ev.normal do
					expect(x.fxScript).toBe(nil)
				end
			end
		)
		it(
			"D-321 台本の乱数は中身の抽選の並びを変えない（同じ seed なら台本があってもなくても同じ品）",
			function()
				local function openWith(m: any): { any }
					local s = Game.newState(m, 9, T0)
					s.settings.autoSell.ratio = 0
					Chest.add(s, "dng_castle", 3, 10)
					local r = Game.execute(
						s,
						{ type = "OpenChests", pileKey = "dng_castle" },
						{ now = T0, master = m, online = true }
					)
					local out = {}
					for _, list in { r.events[1].normal, r.events[1].special } do
						for _, x in list do
							for _, uid in x.equipmentUids do
								local e = s.equipment[uid]
								table.insert(
									out,
									`{uid}:{e.baseId}:{e.rarity}:{e.grade}:{if e.modifierIds
										then table.concat(e.modifierIds, ",")
										else "-"}`
								)
							end
						end
					end
					table.sort(out)
					return out
				end
				-- 演出が出ない表（どの段も確率0・重みは同じ）と比べても、中身は同じ
				local plain = Fixtures.master(function(d)
					for _, row in d.ChestFxScripts.levels do
						row.omen = 0
						row.holdChange = 0
					end
				end)
				expect(openWith(master)).toEqual(openWith(plain))
			end
		)
	end)

	describe("D-470 宝箱が並ぶ場面の光と確変", function()
		it(
			"D-470 並ぶ場面の光はふつう holdFrom、確変なら弱い光 1。本当の光 hold・段は変えない",
			function()
				local seen = {}
				for lv = ChestFx.SMALL, ChestFx.maxLevel(K) do
					local sleepers, n = 0, 400
					for seed = 1, n do
						local sc = ChestFx.script(lv, 4, 0, ChestFx.scriptRng(seed, lv), master) :: any
						expect(sc.lineup == sc.holdFrom or sc.lineup == 1).toBe(true)
						expect(sc.lineup <= sc.holdFrom).toBe(true) -- 実際より強くは見せない（D-141）
						expect(sc.level).toBe(lv)
						if sc.lineup ~= sc.holdFrom then
							sleepers += 1
							expect(sc.hold > 1).toBe(true)
						end
					end
					seen[lv] = sleepers / n
				end
				local rows = master.chestFxScripts.levels
				expect(seen[ChestFx.SMALL]).toBe(0) -- 小では確変しない
				expect(seen[ChestFx.maxLevel(K)] > 0).toBe(true)
				expect(seen[ChestFx.maxLevel(K)] < (rows[ChestFx.maxLevel(K)].sleeper or 0) + 0.06).toBe(true)
			end
		)
		it("D-470 確変の確率が 0 なら、並ぶ場面の光は必ず holdFrom", function()
			local m = Fixtures.master(function(d)
				for _, row in d.ChestFxScripts.levels do
					row.sleeper = 0
				end
			end)
			for lv = ChestFx.SMALL, ChestFx.maxLevel(m.K) do
				for seed = 1, 100 do
					local sc = ChestFx.script(lv, 3, 0, ChestFx.scriptRng(seed, lv), m) :: any
					expect(sc.lineup).toBe(sc.holdFrom)
				end
			end
		end)
	end)

	describe("D-363 一覧の段（宝箱一覧の GUI だけ。3D の舞台へ行かない）", function()
		it("D-363 一覧の段は 3D を使わず、台本も束の先読み・群予告も出ない", function()
			expect(ChestFx.uses3D(ChestFx.NONE)).toBe(false)
			expect(ChestFx.uses3D(ChestFx.LIST)).toBe(false)
			for lv = ChestFx.SMALL, ChestFx.maxLevel(K) do
				expect(ChestFx.uses3D(lv)).toBe(true)
			end
			for seed = 1, 50 do
				local b = ChestFx.batchScript(ChestFx.LIST, ChestFx.scriptRng(seed, -1), master)
				expect(b.foreshadow).toBe(false)
				expect(b.swarm).toBe(false)
			end
		end)
		it(
			"D-363 開封：一覧の段の箱は effect = false で一覧（normal）に入り、台本を持たず、レア演出の上限に数えない",
			function()
				local seen = 0
				for seed = 1, 6 do
					local s = Game.newState(master, seed, T0)
					s.settings.autoSell.ratio = 0
					s.stats.firstChestOpenedAt = T0 -- 初回の確定の装備を入れない
					Chest.add(s, "dng_castle", 2, 100)
					local r = Game.execute(s, { type = "OpenChests", pileKey = "dng_castle" }, ctx())
					expect(r.ok).toBe(true)
					local ev = r.events[1]
					expect(#ev.special <= K.chestFxMaxReveal).toBe(true)
					for _, x in ev.special do
						expect(x.fxLevel >= ChestFx.SMALL).toBe(true)
						expect(x.fxScript ~= nil).toBe(true)
					end
					for _, x in ev.normal do
						expect(x.effect).toBe(false)
						expect(x.fxScript).toBe(nil)
						if x.fxLevel == ChestFx.LIST then
							seen += 1
							expect(table.find(x.equipmentUids, x.fxUid) ~= nil).toBe(true) -- 光らせる元の品は開けた品
						end
					end
				end
				expect(seen > 0).toBe(true)
			end
		)
		it(
			"D-363 D-402 段の線を足すと、台本の表と束の表もその数だけ要る（検査で止まる）",
			function()
				local d = Fixtures.clone(require("../src/data"))
				table.insert(d.Constants.chestFxLevelDigits, 99)
				local paths = {}
				for _, i in MasterData.validate(d) do
					if i.level == "error" then
						paths[i.path] = true
					end
				end
				expect(paths["ChestFxScripts.levels"]).toBe(true)
				expect(paths["ChestFxScripts.batch.foreshadow"]).toBe(true)
			end
		)
	end)

	describe("D-340 レア演出は1回の開封で最大5回", function()
		local function res(order: number, level: number, margin: number): any
			return { order = order, fxLevel = level, fxMargin = margin, effect = true, fxScript = {} }
		end
		it(
			"D-340 D-364 一番派手な5つを残して低い順に開け、弱いほうは演出なしの一覧へ（開けた順に並べ直す）",
			function()
				local special = {
					res(1, 1, 11),
					res(2, 1, 20),
					res(3, 2, 66),
					res(4, 1, 12.5),
					res(5, 3, 500),
					res(6, 2, 100),
					res(7, 1, 14),
				}
				table.sort(special, ChestFx.revealOrder)
				local normal = { { order = 8, effect = false } }
				ChestFx.capReveal(special, normal, 5)
				expect(#special).toBe(5)
				local orders = {}
				for _, r in special do
					table.insert(orders, r.order)
				end
				-- 段の低い順・同じ段は上回った点の小さい順（D-364）。一番弱い2つ（段1の 11・12.5）は外れる
				expect(orders).toEqual({ 7, 2, 3, 6, 5 })
				expect(#normal).toBe(3)
				expect(normal[1].order).toBe(1)
				expect(normal[2].order).toBe(4)
				expect(normal[3].order).toBe(8)
				expect(normal[1].effect).toBe(false)
				expect(normal[1].fxScript).toBe(nil)
				expect(normal[1].fxLevel).toBe(0)
			end
		)
		it("D-340 5つ以下ならそのまま。上限はマスターデータ（chestFxMaxReveal）", function()
			local special = { res(1, 1, 10), res(2, 2, 30) }
			local normal = {}
			ChestFx.capReveal(special, normal, K.chestFxMaxReveal)
			expect(#special).toBe(2)
			expect(#normal).toBe(0)
			expect(K.chestFxMaxReveal).toBe(5)
		end)
	end)
end
