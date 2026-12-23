--!strict
local AutoSell = require("../src/core/AutoSell")
local Chest = require("../src/core/Chest")
local Game = require("../src/core/Game")
local Protocol = require("../src/core/Protocol")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()

	local function ctx(now: number?)
		return { now = now or T0, master = master, online = true }
	end
	local function exec(s: any, cmd: any)
		return Game.execute(s, cmd, ctx())
	end

	describe("拡張（08章 §4、D-075）", function()
		it(
			"D-075 パーティ枠はダンジョンの踏破とゴールドが必要。買うとパーティが増える",
			function()
				local s = Game.newState(master, 1, T0)
				s.gold = 10 ^ 9
				expect(exec(s, { type = "BuyExpansion", expansionId = "exp_party" }).error).toBe("DUNGEON_NOT_CLEARED")
				s.clearedDungeons.dng_ruins = true
				expect(exec(s, { type = "BuyExpansion", expansionId = "exp_party" }).ok).toBeTruthy()
				expect(#s.parties).toBe(2)
				expect(s.parties[2].slots).toEqual({ "", "", "", "" })
			end
		)
		it(
			"D-325 パーティ枠以外の拡張も、条件はダンジョンの初回踏破（ギルドLvは廃止）",
			function()
				local s = Game.newState(master, 1, T0)
				s.gold = 10 ^ 9
				local step = master.expansions.exp_candidate.steps[1]
				expect(exec(s, { type = "BuyExpansion", expansionId = "exp_candidate" }).error).toBe(
					"DUNGEON_NOT_CLEARED"
				)
				s.clearedDungeons[step.requires.dungeonId] = true
				expect(exec(s, { type = "BuyExpansion", expansionId = "exp_candidate" }).ok).toBeTruthy()
				expect(s.expansions.candidateSlots).toBe(step.value)
			end
		)
		it(
			"D-325 D-414 拡張の全段に解放の条件（初回踏破か転生の累計）があり、ギルドLvの条件はない",
			function()
				for _, e in master.raw.Expansions do
					for _, st in e.steps do
						local kind = st.requires.kind
						expect(kind == "cleared" or kind == "rebirths").toBeTruthy()
						if kind == "cleared" then
							expect(master.dungeons[st.requires.dungeonId] ~= nil).toBeTruthy()
						end
						expect((st :: any).guildLevel).toBe(nil)
						expect((st :: any).requiresClear).toBe(nil)
					end
				end
			end
		)
		it(
			"D-420 転生の累計の条件は、同じ拡張の中で後の段ほど大きい（下がらない）",
			function()
				local used = 0
				for _, e in master.raw.Expansions do
					local last = 0
					for _, st in e.steps do
						if st.requires.kind == "rebirths" then
							expect(st.requires.count >= last).toBeTruthy()
							last = st.requires.count
							used += 1
						end
					end
				end
				expect(used > 0).toBeTruthy()
			end
		)
		it("ゴールドが足りなければ買えず、買えば減る", function()
			local s = Game.newState(master, 1, T0)
			s.clearedDungeons[master.expansions.exp_warehouse.steps[1].requires.dungeonId] = true
			s.gold = 0
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_warehouse" }).error).toBe("NOT_ENOUGH_GOLD")
			local step = master.expansions.exp_warehouse.steps[1]
			s.gold = step.gold
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_warehouse" }).ok).toBeTruthy()
			expect(s.gold).toBe(0)
			expect(s.expansions.warehouseSize).toBe(step.value)
		end)
		it("最後まで買うと EXPANSION_MAXED", function()
			local s = Game.newState(master, 1, T0)
			for _, d in master.dungeonList do
				s.clearedDungeons[d.id] = true
			end
			s.totals = { clears = 10 ^ 6, rebirths = 10 ^ 6 } -- D-420：転生の累計の条件も満たす
			s.gold = 10 ^ 12
			for _ in master.expansions.exp_candidate.steps do
				expect(exec(s, { type = "BuyExpansion", expansionId = "exp_candidate" }).ok).toBeTruthy()
			end
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_candidate" }).error).toBe("EXPANSION_MAXED")
		end)
	end)

	describe("D-468 自動売却（06章 §17）", function()
		local function withChests(n: number, rank: number)
			local s = Game.newState(master, 1, T0)
			s.expansions.warehouseSize = 100000
			for _ = 1, n do
				Chest.add(s, "dng_ruins", rank, 1)
			end
			-- 初めて開ける宝箱の確定の装備（D-246 ①）は FirstChest.spec で見る。ここは普通の宝箱の決まりだけを見る
			s.stats.firstChestOpenedAt = T0
			-- パーティの人の装備をレジェンダリーにして平均を上げる（線より下の品が出るように）
			for _, e in s.equipment do
				if e.equippedBy ~= nil then
					e.rarity = 5
				end
			end
			return s
		end
		it("D-504 戦力が線以下の装備は開封時に売り、線より上は残す", function()
			local s = withChests(50, 1)
			expect(exec(s, { type = "SetAutoSell", ratio = master.K.autoSellMaxRatio }).ok).toBe(true)
			local lines = AutoSell.lines(s, s.settings.autoSell.ratio, master)
			local gold0 = s.gold
			exec(s, { type = "OpenChests", pileKey = "dng_ruins" })
			local sold, kept = 0, 0
			for _, entry in s.chestBatch.entries do
				if entry.sold then
					sold += 1
					local v, lane = AutoSell.rating(s, entry.item, master)
					expect(v <= lines[lane] + 1e-9).toBe(true)
				else
					kept += 1
					local e = entry.item
					local v, lane = AutoSell.rating(s, e, master)
					expect(v > lines[lane] or AutoSell.protected(e)).toBe(true)
				end
			end
			expect(sold > 0).toBe(true)
			expect(s.gold > gold0).toBeTruthy()
		end)
		it("D-468 割合 0 なら売らない", function()
			local s = withChests(10, 1)
			expect(exec(s, { type = "SetAutoSell", ratio = 0 }).ok).toBe(true)
			exec(s, { type = "OpenChests", pileKey = "dng_ruins" })
			for _, entry in s.chestBatch.entries do
				expect(entry.sold).toBe(false)
			end
		end)
		it(
			"D-468 割合は 0〜右端（autoSellMaxRatio）。外れた値は断り、設定を変えない",
			function()
				local s = withChests(1, 1)
				local before = s.settings.autoSell.ratio
				expect(exec(s, { type = "SetAutoSell", ratio = master.K.autoSellMaxRatio + 0.01 }).error).toBe(
					"INVALID_RATIO"
				)
				expect(exec(s, { type = "SetAutoSell", ratio = -0.5 }).error).toBe("INVALID_RATIO")
				expect(s.settings.autoSell.ratio).toBe(before)
			end
		)
	end)

	describe("設定（D-117・D-237 ③）", function()
		it("D-237 ③ 保存がなければ初期値、送った項目だけ変わる", function()
			local s = Game.newState(master, 1, T0)
			local p = Game.query.preferences(s, master)
			expect(p.musicVolume).toBe(master.raw.StarterSet.preferences.musicVolume)
			expect(p.chestAnimation).toBe(true)
			expect(exec(s, { type = "SetSettings", musicVolume = 3, cutIns = false }).ok).toBe(true)
			p = Game.query.preferences(s, master)
			expect(p.musicVolume).toBe(3)
			expect(p.cutIns).toBe(false)
			expect(p.chestAnimation).toBe(true)
		end)
		it(
			"D-371 他プレイヤーの馬車の設定はなく、セーブに残った otherCarts は読まずに次の保存で消える",
			function()
				local s = Game.newState(master, 1, T0)
				s.settings = { prefs = { otherCarts = false, cutIns = false } }
				local p = Game.query.preferences(s, master)
				expect(p.otherCarts).toBe(nil)
				expect(p.cutIns).toBe(false)
				expect((Protocol.validateCommand({ type = "SetSettings", otherCarts = true }))).toBe(false)
				expect(exec(s, { type = "SetSettings", musicVolume = 2 }).ok).toBe(true)
				expect(s.settings.prefs.otherCarts).toBe(nil)
				expect(s.settings.prefs.cutIns).toBe(false)
			end
		)
		it("D-377 受付嬢の声の音量とオンオフを保存する（初期は音量8・オン）", function()
			local s = Game.newState(master, 1, T0)
			local p = Game.query.preferences(s, master)
			expect(p.voiceVolume).toBe(master.raw.StarterSet.preferences.voiceVolume)
			expect(p.voice).toBe(true)
			expect(exec(s, { type = "SetSettings", voiceVolume = 4, voice = false }).ok).toBe(true)
			p = Game.query.preferences(s, master)
			expect(p.voiceVolume).toBe(4)
			expect(p.voice).toBe(false)
			expect(p.musicVolume).toBe(master.raw.StarterSet.preferences.musicVolume)
			expect(exec(s, { type = "SetSettings", voiceVolume = master.K.volumeSteps + 1 }).error).toBe(
				"INVALID_VOLUME"
			)
		end)
		it("D-377 声の設定がない古いセーブは初期値（オン）で読む", function()
			local s = Game.newState(master, 1, T0)
			s.settings = { prefs = { musicVolume = 3 } }
			local p = Game.query.preferences(s, master)
			expect(p.voice).toBe(true)
			expect(p.voiceVolume).toBe(master.raw.StarterSet.preferences.voiceVolume)
		end)
		it("音量は 0〜volumeSteps", function()
			local s = Game.newState(master, 1, T0)
			expect(exec(s, { type = "SetSettings", soundVolume = master.K.volumeSteps + 1 }).error).toBe(
				"INVALID_VOLUME"
			)
		end)
	end)

	describe("一覧の並べ方と Bulk Sell の線（D-117・D-231 ⑮・D-468）", function()
		it(
			"D-231 ⑮ D-468 保存がなければ初期値（Lv の高い順・レアリティの高い順・Bulk Sell の線は自動売却と同じ初期値の割合）",
			function()
				local s = Game.newState(master, 1, T0)
				local p = Game.query.listPrefs(s, master)
				expect(p.advSort).toBe("level")
				expect(p.advDesc).toBe(true)
				expect(p.whSort).toBe("rarity")
				expect(p.bulkSellRatio).toBe(master.K.autoSellDefaultRatio)
			end
		)
		it("D-468 前の版の入切（レアリティ・エンチャント・プラス）は読まない", function()
			local s = Game.newState(master, 1, T0)
			s.settings = { listPrefs = { bulkSellMaxRarity = 2, bulkSellRarityMask = 3, bulkSellPlus = false } }
			local p = Game.query.listPrefs(s, master)
			expect(p.bulkSellRatio).toBe(master.K.autoSellDefaultRatio)
			expect(p.bulkSellRarityMask).toBe(nil)
			expect(p.bulkSellPlus).toBe(nil)
		end)
		it(
			"D-117 D-468 送った項目だけ変わり、保存される。Bulk Sell の割合は自動売却と別",
			function()
				local s = Game.newState(master, 1, T0)
				expect(exec(s, { type = "SetListPrefs", advSort = "attack", advDesc = false }).ok).toBe(true)
				expect(exec(s, { type = "SetListPrefs", bulkSellRatio = 0.5 }).ok).toBe(true)
				local p = Game.query.listPrefs(s, master)
				expect(p.advSort).toBe("attack")
				expect(p.advDesc).toBe(false)
				expect(p.whSort).toBe("rarity")
				expect(p.bulkSellRatio).toBe(0.5)
				expect(s.settings.listPrefs.bulkSellRatio).toBe(0.5)
				expect(s.settings.autoSell.ratio).toBe(master.K.autoSellDefaultRatio)
			end
		)
		it("不正な並べ替え・割合は断る", function()
			local s = Game.newState(master, 1, T0)
			expect(exec(s, { type = "SetListPrefs", whSort = "level" }).error).toBe("INVALID_SORT")
			expect(exec(s, { type = "SetListPrefs", bulkSellRatio = master.K.autoSellMaxRatio + 1 }).error).toBe(
				"INVALID_RATIO"
			)
			expect(s.settings.listPrefs).toBe(nil)
		end)
	end)

	describe("ユニークの初回踏破報酬（02章 §2）", function()
		it(
			"D-169 初回踏破のユニーク（acquire = firstClear:<ダンジョン>）は、そのダンジョンの初回踏破で1回だけ加入する",
			function()
				-- 本番のデータには今は初回踏破のユニークがいない（Silver Bran は 2026-12-06 に外した）ので、テストだけで付ける
				local fcMaster = Fixtures.master(function(d)
					for _, u in d.Uniques do
						if u.id == "uni_bran" then
							u.acquire = "firstClear:dng_castle"
						end
					end
				end)
				local function fcCtx(now: number)
					return { now = now, master = fcMaster, online = true }
				end
				local s = Game.newState(fcMaster, 1, T0)
				local events = {}
				-- 踏破した探索を直接作る
				s.expeditions.ex_test = {
					uid = "ex_test",
					partyIndex = 1,
					dungeonId = "dng_castle",
					seed = 1,
					departAt = T0,
					returnAt = T0 + 10,
					memberUids = {},
					log = {
						result = "clear",
						rewards = { exp = {}, gold = 0, chests = {}, items = {}, floorsCleared = 13 },
					},
				}
				for _, e in Game.advance(s, fcCtx(T0 + 10)) do
					table.insert(events, e)
				end
				local joined = 0
				for _, e in events do
					if e.type == "UniqueJoined" then
						joined += 1
						expect(e.uniqueId).toBe("uni_bran")
					end
				end
				expect(joined).toBe(1)
			end
		)
	end)
end
