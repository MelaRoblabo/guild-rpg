--!strict
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Migration = require("../src/core/Migration")
local Rebirth = require("../src/core/Rebirth")
local Rng = require("../src/core/Rng")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function ctx()
		return { now = T0, master = master, online = true }
	end
	local function exec(s: any, cmd: any)
		return Game.execute(s, cmd, ctx())
	end

	-- 隊列1の冒険者を上限レベルにした状態
	local function atCap(seed: number?)
		local s = Game.newState(master, seed or 1, T0)
		local uid = s.parties[1].slots[1]
		local adv = s.adventurers[uid]
		adv.level = adv.levelCap
		adv.baseStats = { str = 100, mag = 20, agi = 40, dex = 30, hp = 200 }
		s.gold = 10 ^ 9 -- 転生費用（D-080）
		return s, uid, adv
	end

	-- 転生を始めて、顔の段を今の顔で終える（D-322）
	local function startToStats(s: any, uid: string)
		expect(exec(s, { type = "RebirthStart", adventurerUid = uid }).ok).toBeTruthy()
		expect(exec(s, { type = "RebirthAppearanceChoose" }).ok).toBeTruthy()
	end

	describe("D-497 転生にいちばん近い冒険者", function()
		it("D-497 上限レベルまでの残りがいちばん少ない人を選ぶ", function()
			local s = Game.newState(master, 1, T0)
			for _, adv in s.adventurers do
				adv.level = 1
			end
			local uid = s.parties[1].slots[2]
			s.adventurers[uid].level = s.adventurers[uid].levelCap - 2
			expect(Rebirth.closest(s, master)).toBe(uid)
		end)

		it("D-497 上限に届いても転生できない人は選ばない。誰もいなければ nil", function()
			local s, uid, adv = atCap()
			expect(Rebirth.closest(s, master)).toBe(uid)
			adv.levelCap = K.levelCapMax
			adv.level = K.levelCapMax
			expect(Rebirth.closest(s, master) ~= uid).toBe(true)
			for _, a in s.adventurers do
				a.levelCap = K.levelCapMax
			end
			expect(Rebirth.closest(s, master)).toBe(nil)
		end)
	end)

	describe("転生の開始（07章 §2、D-071）", function()
		it("D-071 上限レベルに達していないと転生できない", function()
			local s = Game.newState(master, 1, T0)
			expect(exec(s, { type = "RebirthStart", adventurerUid = s.parties[1].slots[1] }).error).toBe(
				"LEVEL_NOT_AT_CAP"
			)
		end)
		it("D-080 転生には転生回数に応じたゴールドが要る", function()
			local s, uid, adv = atCap()
			adv.rebirthCount = 2
			adv.levelCap = K.levelCapInitial + 2 * K.levelCapPerRebirth
			adv.level = adv.levelCap
			local cost = K.rebirthCost[3]
			s.gold = cost - 1
			expect(exec(s, { type = "RebirthStart", adventurerUid = uid }).error).toBe("NOT_ENOUGH_GOLD")
			s.gold = cost
			expect(exec(s, { type = "RebirthStart", adventurerUid = uid }).ok).toBeTruthy()
			expect(s.gold).toBe(0)
		end)
		it("D-071 上限100では転生できない", function()
			local s, uid, adv = atCap()
			adv.levelCap = K.levelCapMax
			adv.level = K.levelCapMax
			expect(exec(s, { type = "RebirthStart", adventurerUid = uid }).error).toBe("MAX_REBIRTH")
		end)
		it(
			"D-051 D-322 始めるときに性別・服装を固定して新しい顔を引き、確定で入れ替える",
			function()
				for seed = 1, 30 do
					local s, uid, adv = atCap(seed)
					local before = adv.appearanceId
					exec(s, { type = "RebirthStart", adventurerUid = uid })
					local a = s.rebirthSession.appearance
					expect(s.rebirthSession.stage).toBe("appearance")
					expect(a.originalId).toBe(before)
					expect(a.currentId ~= before).toBeTruthy() -- 直前と同じは出ない
					expect(master.appearances[a.currentId].gender).toBe(adv.gender)
					expect(master.appearances[a.currentId].outfitClass).toBe(master.jobs[adv.jobId].outfitClass)
					expect(s.adventurers[uid].appearanceId).toBe(before) -- 確定までは変わらない
					local newId = a.currentId
					exec(s, { type = "RebirthAppearanceChoose" })
					expect(s.rebirthSession.stage).toBe("stats")
					exec(s, { type = "RebirthChoose", which = "current" })
					expect(s.adventurers[uid].appearanceId).toBe(newId)
				end
			end
		)
		it("D-322 顔の段の間は能力の引き直し・確定ができない", function()
			local s, uid = atCap()
			exec(s, { type = "RebirthStart", adventurerUid = uid })
			expect(exec(s, { type = "RebirthReroll" }).error).toBe("APPEARANCE_NOT_CHOSEN")
			expect(exec(s, { type = "RebirthChoose", which = "current" }).error).toBe("APPEARANCE_NOT_CHOSEN")
			exec(s, { type = "RebirthAppearanceChoose" })
			expect(exec(s, { type = "RebirthAppearanceReroll" }).error).toBe("NOT_APPEARANCE_STAGE")
			expect(exec(s, { type = "RebirthAppearanceChoose" }).error).toBe("NOT_APPEARANCE_STAGE")
		end)
		it(
			"D-322 顔を残すには見た目維持ポーションが要り、1個使って今の顔のまま",
			function()
				local s, uid, adv = atCap()
				local before = adv.appearanceId
				expect(exec(s, { type = "RebirthStart", adventurerUid = uid, keepAppearance = true }).error).toBe(
					"NO_POTION"
				)
				expect(s.rebirthSession).toBe(nil)
				s.items.itm_potion_appearance_keep = 1
				expect(exec(s, { type = "RebirthStart", adventurerUid = uid, keepAppearance = true }).ok).toBeTruthy()
				expect(s.items.itm_potion_appearance_keep).toBe(0)
				expect(s.rebirthSession.appearance.currentId).toBe(before)
				expect(s.rebirthSession.appearance.kept).toBe(true)
				exec(s, { type = "RebirthAppearanceChoose" })
				exec(s, { type = "RebirthChoose", which = "current" })
				expect(s.adventurers[uid].appearanceId).toBe(before)
			end
		)
		it(
			"D-322 顔の引き直しは見た目変更ポーションを1個使い、今の顔を置き換える（前に引いた顔には戻せない）",
			function()
				local s, uid = atCap()
				local original = s.adventurers[uid].appearanceId
				exec(s, { type = "RebirthStart", adventurerUid = uid })
				expect(exec(s, { type = "RebirthAppearanceReroll" }).error).toBe("NO_POTION")
				s.items.itm_potion_appearance_change = 3
				for _ = 1, 3 do
					local before = s.rebirthSession.appearance.currentId
					expect(exec(s, { type = "RebirthAppearanceReroll" }).ok).toBeTruthy()
					local a = s.rebirthSession.appearance
					expect(a.currentId ~= before).toBeTruthy()
					expect(a.previousId).toBe(nil) -- 前に引いた顔は残さない
					expect(a.originalId).toBe(original) -- 比べる顔は常に転生前の顔
				end
				expect(s.items.itm_potion_appearance_change).toBe(0)
				local now = s.rebirthSession.appearance.currentId
				exec(s, { type = "RebirthAppearanceChoose", which = "previous" }) -- 古い形の which は無視して今の顔
				exec(s, { type = "RebirthChoose", which = "current" })
				expect(s.adventurers[uid].appearanceId).toBe(now)
			end
		)
		it(
			"D-322 旧版の途中のセッション（段の印なし）は能力の段として続き、新しい見た目で確定する",
			function()
				local s, uid = atCap()
				local before = s.adventurers[uid].appearanceId
				exec(s, { type = "RebirthStart", adventurerUid = uid })
				local r = s.rebirthSession
				r.stage, r.appearance, r.giftRolled, r.giftId = nil, nil, nil, nil -- D-230 の版の形
				expect(exec(s, { type = "RebirthReroll" }).ok).toBeTruthy()
				expect(exec(s, { type = "RebirthChoose", which = "current" }).ok).toBeTruthy()
				expect(s.adventurers[uid].appearanceId ~= before).toBeTruthy()
			end
		)
		it(
			"D-322 v16→v17 の移行で、確定の後の見た目の選択が残っていたら新しい見た目のまま閉じる",
			function()
				local s, uid = atCap()
				local now = s.adventurers[uid].appearanceId
				s.version = 16
				s.rebirthAppearance = { adventurerUid = uid, previousId = "x", currentId = now }
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.rebirthAppearance).toBe(nil)
				expect(s.adventurers[uid].appearanceId).toBe(now)
			end
		)
		it(
			"D-230 旧版の途中のセッション（見た目を決め済み）はその見た目で確定する",
			function()
				local s, uid = atCap()
				exec(s, { type = "RebirthStart", adventurerUid = uid })
				local r = s.rebirthSession
				r.stage, r.appearance = nil, nil
				r.newAppearanceId = s.adventurers[uid].appearanceId -- 旧版で維持ポーションを使った状態
				local kept = s.adventurers[uid].appearanceId
				exec(s, { type = "RebirthChoose", which = "current" })
				expect(s.adventurers[uid].appearanceId).toBe(kept)
			end
		)
		it("転生の途中はそのパーティを派遣できない", function()
			local s, uid = atCap()
			exec(s, { type = "RebirthStart", adventurerUid = uid })
			expect(exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }).error).toBe(
				"ADVENTURER_IN_REBIRTH"
			)
		end)
	end)

	describe("転生スロット（D-072、Q-009、D-086）", function()
		it("Q-009 引き継ぎは素の値の1/2（切り捨て）", function()
			local s, uid = atCap()
			exec(s, { type = "RebirthStart", adventurerUid = uid })
			expect(s.rebirthSession.inherited).toEqual({ str = 50, mag = 10, agi = 20, dex = 15, hp = 100 })
		end)
		it("D-072 加算分は 0〜転生前の値×30%", function()
			local rng = Rng.new(1)
			local base = { str = 100, mag = 20, agi = 40, dex = 30, hp = 200 }
			for _ = 1, 2000 do
				local b = Rebirth.rollBonus(base, 1, rng, master)
				expect(b.str).toBeBetween(0, 30)
				expect(b.hp).toBeBetween(0, 60)
			end
		end)
		it("D-072 統計: 後半の転生ほど大きな値が出にくい（平均＝上限/(p+1)）", function()
			local rng = Rng.new(2)
			local n = 20000
			for _, count in { 1, 8 } do
				local sum = 0
				for _ = 1, n do
					sum += Formulas.rollRebirthBonus(1000, count, rng, K)
				end
				local p = Formulas.rebirthBonusSkew(count, K)
				expect(sum / n).toBeCloseTo(300 / (p + 1), 6)
			end
		end)
		it("Q-009 無料3回、その後はチケット（2回目以降の転生）", function()
			local s, uid = atCap()
			s.stats.rebirths = 1 -- 最初の転生は D-458 で 10 回
			startToStats(s, uid)
			for _ = 1, K.rebirthFreeRerolls do
				expect(exec(s, { type = "RebirthReroll" }).ok).toBeTruthy()
			end
			expect(exec(s, { type = "RebirthReroll" }).error).toBe("NO_TICKET")
			s.items.itm_slot_ticket = 1
			expect(exec(s, { type = "RebirthReroll" }).ok).toBeTruthy()
			expect(s.items.itm_slot_ticket).toBe(0)
		end)
		it("D-458 最初の転生だけ無料の引き直しが firstRebirthFreeRerolls 回", function()
			local s, uid = atCap()
			expect(s.stats.rebirths or 0).toBe(0)
			startToStats(s, uid)
			expect(s.rebirthSession.freeRerollsLeft).toBe(K.firstRebirthFreeRerolls)
			expect(K.firstRebirthFreeRerolls).toBe(10)
			for _ = 1, K.firstRebirthFreeRerolls do
				expect(exec(s, { type = "RebirthReroll" }).ok).toBeTruthy()
			end
			expect(exec(s, { type = "RebirthReroll" }).error).toBe("NO_TICKET")
		end)
		it(
			"D-086 引き直すと直前の結果だけが比較用に残る（良い方は自動で残らない）",
			function()
				local s, uid = atCap()
				s.items.itm_slot_ticket = 30
				startToStats(s, uid)
				for _ = 1, 30 do
					local before = s.rebirthSession.currentBonus
					exec(s, { type = "RebirthReroll" })
					expect(s.rebirthSession.previousBonus).toEqual(before)
				end
			end
		)
		it("D-086 良い結果を残すには、その場で採用するしかない", function()
			local s, uid = atCap()
			s.items.itm_slot_ticket = 10
			startToStats(s, uid)
			local first = s.rebirthSession.currentBonus
			exec(s, { type = "RebirthReroll" })
			exec(s, { type = "RebirthReroll" })
			local r = s.rebirthSession
			expect(r.previousBonus == first or r.currentBonus == first).toBe(false)
		end)
	end)

	describe("転生の確定（07章 §2、D-024、D-071）", function()
		it("D-071 Lv1・上限+10・転生回数+1・値＝引き継ぎ＋加算", function()
			local s, uid, adv = atCap()
			startToStats(s, uid)
			local r = s.rebirthSession
			local expected = {}
			for k, v in r.inherited do
				expected[k] = v + r.currentBonus[k]
			end
			local res = exec(s, { type = "RebirthChoose", which = "current" })
			expect(res.ok).toBeTruthy()
			adv = s.adventurers[uid]
			expect(adv.level).toBe(1)
			expect(adv.levelCap).toBe(K.levelCapInitial + K.levelCapPerRebirth)
			expect(adv.rebirthCount).toBe(1)
			expect(adv.baseStats).toEqual(expected)
			expect((res.events :: any)[1].appearanceId).toBe(adv.appearanceId)
			expect(s.rebirthSession).toBe(nil)
		end)
		it(
			"D-024 D-322 2回目の転生でギフトが1つ増える。始めるときに引き、顔を引き直しても変わらない",
			function()
				local s, uid, adv = atCap()
				local before = #adv.giftIds
				exec(s, { type = "RebirthStart", adventurerUid = uid })
				expect(s.rebirthSession.giftId).toBe(nil) -- 1回目は増えない
				exec(s, { type = "RebirthAppearanceChoose" })
				exec(s, { type = "RebirthChoose", which = "current" })
				adv = s.adventurers[uid]
				expect(#adv.giftIds).toBe(before)
				adv.level = adv.levelCap
				s.items.itm_potion_appearance_change = 2
				exec(s, { type = "RebirthStart", adventurerUid = uid })
				local giftId = s.rebirthSession.giftId
				expect(giftId ~= nil).toBeTruthy()
				expect(table.find(adv.giftIds, giftId)).toBe(nil)
				expect(#adv.giftIds).toBe(before) -- 確定までは増えない
				exec(s, { type = "RebirthAppearanceReroll" })
				exec(s, { type = "RebirthAppearanceReroll" })
				expect(s.rebirthSession.giftId).toBe(giftId)
				exec(s, { type = "RebirthAppearanceChoose" })
				local r = exec(s, { type = "RebirthChoose", which = "current" })
				adv = s.adventurers[uid]
				expect(#adv.giftIds).toBe(before + 1)
				expect(adv.giftIds[#adv.giftIds]).toBe(giftId)
				expect((r.events :: any)[1].giftAdded).toBe(giftId)
			end
		)
		it("D-071 転生後は周回の倍率で必要経験値が変わる", function()
			expect(Formulas.expToNext(10, K, 3)).toBe(math.floor(100 * 10 ^ 1.5 * K.expCycleMult[4]))
		end)
		it("D-322 ユニークは顔が固定（引き直せず、維持ポーションも使わない）", function()
			local s = Game.newState(master, 1, T0)
			local uid = s.parties[1].slots[1]
			local adv = s.adventurers[uid]
			adv.uniqueId = "uni_garrett"
			adv.appearanceId = "uni_garrett"
			adv.level = adv.levelCap
			s.gold = 10 ^ 9
			s.items.itm_potion_appearance_keep = 1
			s.items.itm_potion_appearance_change = 1
			exec(s, { type = "RebirthStart", adventurerUid = uid, keepAppearance = true })
			expect(s.rebirthSession.appearance.currentId).toBe("uni_garrett")
			expect(exec(s, { type = "RebirthAppearanceReroll" }).error).toBe("UNIQUE_CANNOT_CHANGE")
			exec(s, { type = "RebirthAppearanceChoose" })
			exec(s, { type = "RebirthChoose", which = "current" })
			expect(s.adventurers[uid].appearanceId).toBe("uni_garrett")
			expect(s.items.itm_potion_appearance_keep).toBe(1)
			expect(s.items.itm_potion_appearance_change).toBe(1)
		end)
	end)

	describe("転職（03章 §4、D-045、D-052）", function()
		local function setup()
			local s = Game.newState(master, 1, T0)
			local uid = s.parties[1].slots[1] -- 戦士
			return s, uid, s.adventurers[uid]
		end
		it("転職ポーションが必要で、使うと1個減る", function()
			local s, uid, adv = setup()
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" }).error).toBe("NO_POTION")
			s.items.itm_potion_job_knight = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" }).ok).toBeTruthy()
			adv = s.adventurers[uid]
			expect(adv.jobId).toBe("job_knight")
			expect(s.items.itm_potion_job_knight).toBe(0)
		end)
		it("同じ職業には転職できない", function()
			local s, uid = setup()
			s.items.itm_potion_job_warrior = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_warrior" }).error).toBe("SAME_JOB")
		end)
		it("D-052 見た目・レベル・ステータスは維持し、装備できない品は倉庫へ", function()
			local s, uid, adv = setup()
			local app, level, stats = adv.appearanceId, adv.level, table.clone(adv.baseStats)
			local sword = adv.equipment.weapon
			s.items.itm_potion_job_mage = 1
			local r = exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_mage" })
			expect(r.ok).toBeTruthy()
			adv = s.adventurers[uid]
			expect(adv.appearanceId).toBe(app)
			expect(adv.level).toBe(level)
			expect(adv.baseStats).toEqual(stats)
			expect(adv.equipment.weapon).toBe(nil)
			expect(s.equipment[sword].equippedBy).toBe(nil)
		end)
		it("D-045 転職後のレベルアップは新しい職業の成長", function()
			local s, uid, adv = setup()
			s.items.itm_potion_job_mage = 1
			exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_mage" })
			adv = s.adventurers[uid]
			local before = adv.baseStats.mag
			require("../src/core/Growth").addExp(adv, 100000, Rng.new(1), master)
			local levels = adv.level - 1
			expect(adv.baseStats.mag - before >= levels * 4).toBeTruthy()
		end)
		it("ユニーク：固有職業は転職不可、それ以外は同じ系統内のみ", function()
			local s, uid, adv = setup()
			s.items.itm_potion_job_knight = 1
			s.items.itm_potion_job_mage = 1
			adv.uniqueId = "uni_garrett" -- jobChange = line（戦士系）
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_mage" }).error).toBe(
				"UNIQUE_JOB_RESTRICTED"
			)
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_knight" }).ok).toBeTruthy()
			adv = s.adventurers[uid]
			adv.uniqueId = "uni_bran" -- jobChange = none
			s.items.itm_potion_job_warrior = 1
			expect(exec(s, { type = "ChangeJob", adventurerUid = uid, jobId = "job_warrior" }).error).toBe(
				"UNIQUE_JOB_RESTRICTED"
			)
		end)
	end)

	describe("見た目の変更は転生だけ（D-324）", function()
		it(
			"D-324 転生以外で見た目を変える命令はなく、見た目変更ポーションも減らない",
			function()
				local s = Game.newState(master, 1, T0)
				local uid = s.parties[1].slots[1]
				local app = s.adventurers[uid].appearanceId
				s.items.itm_potion_appearance_change = 1
				expect(exec(s, { type = "ChangeAppearance", adventurerUid = uid }).error).toBe("UNKNOWN_COMMAND")
				expect(exec(s, { type = "ChangeAppearanceChoose", which = "current" }).error).toBe("UNKNOWN_COMMAND")
				expect(s.items.itm_potion_appearance_change).toBe(1)
				expect(s.adventurers[uid].appearanceId).toBe(app)
			end
		)
		it(
			"D-324 v17→v18 の移行で、途中の見た目変更は今の見た目のまま閉じ、ポーションを1個戻す",
			function()
				local s = Game.newState(master, 1, T0)
				local uid = s.parties[1].slots[1]
				local app = s.adventurers[uid].appearanceId
				s.version = 17
				s.items.itm_potion_appearance_change = 0
				s.appearanceSession = { adventurerUid = uid, previousId = app, currentId = "x" }
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.appearanceSession).toBe(nil)
				expect(s.items.itm_potion_appearance_change).toBe(1)
				expect(s.adventurers[uid].appearanceId).toBe(app)
			end
		)
	end)
end
