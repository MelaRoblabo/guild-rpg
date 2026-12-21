--!strict
-- 時間の進み方：日替わりの特性（D-156, D-173）、留守番（D-161, D-172）、休息ボーナス（D-161, D-173）
local Calendar = require("../src/core/Calendar")
local DailyTrait = require("../src/core/DailyTrait")
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local Growth = require("../src/core/Growth")
local Inventory = require("../src/core/Inventory")
local Migration = require("../src/core/Migration")
local Party = require("../src/core/Party")
local ChestBonus = require("./helpers/ChestBonus")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC
local DAY = 86400

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function ctx(now: number, online: boolean?)
		return { now = now, master = master, online = if online == nil then true else online }
	end
	local function exec(s: any, cmd: any, now: number?): any
		return Game.execute(s, cmd, ctx(now or T0))
	end
	local function newState(seed: number?, now: number?)
		return Game.newState(master, seed or 1, now or T0)
	end
	local function onlyExpedition(s: any): any?
		for _, e in s.expeditions do
			return e
		end
		return nil
	end
	-- 古い墓地に特性が当たる最初の日（T0 の日から探す）
	local function dayWithGraveyardTrait(traitId: string?): (number, string)
		local start = Calendar.dayIndex(T0)
		for d = start, start + 2000 do
			for _, p in DailyTrait.forDay(d, master) do
				if p.dungeonId == "dng_graveyard" and (traitId == nil or p.traitId == traitId) then
					return d, p.traitId
				end
			end
		end
		error("見つからない")
	end
	local function snapsOf(s: any): { any }
		return Party.snapshots(s, 1, master)
	end

	describe("日替わりの特性（D-156, D-173、06章 §16）", function()
		it("D-156 帯ごとに1つ、帯の難度のダンジョンと特性が決まる（全員共通）", function()
			local day = Calendar.dayIndex(T0)
			local picks = DailyTrait.forDay(day, master)
			expect(#picks).toBe(#K.dailyTraitBands)
			for i, p in picks do
				local band = K.dailyTraitBands[i]
				local d = master.dungeons[p.dungeonId]
				expect(p.band).toBe(i)
				expect(d.tier >= band.min and d.tier <= band.max).toBeTruthy()
				expect(master.dailyTraits[p.traitId] ~= nil).toBeTruthy()
			end
			-- 状態に依存しない（日の番号と calendarSeed だけ）
			expect(DailyTrait.forDay(day, Fixtures.master())).toEqual(picks)
			-- 日が変われば変わりうる
			local distinct = {}
			local n = 0
			for d = day, day + 30 do
				local key = DailyTrait.forDay(d, master)[1].dungeonId .. DailyTrait.forDay(d, master)[1].traitId
				if not distinct[key] then
					distinct[key] = true
					n += 1
				end
			end
			expect(n >= 3).toBeTruthy()
		end)
		it("D-156 calendarSeed が違えば別の結果になる", function()
			local m2 = Fixtures.master(function(d)
				d.Constants.calendarSeed += 1
			end)
			local diff = 0
			for d = 0, 20 do
				local a, b = DailyTrait.forDay(20000 + d, master), DailyTrait.forDay(20000 + d, m2)
				for i = 1, #a do
					if a[i].dungeonId ~= b[i].dungeonId or a[i].traitId ~= b[i].traitId then
						diff += 1
					end
				end
			end
			expect(diff > 0).toBeTruthy()
		end)
		it("D-156 query で今日と明日の分を出す", function()
			local now = T0 + 5 * DAY + 123
			local q = Game.query.dailyTraits(now, master)
			expect(q.today).toEqual(DailyTrait.forDay(Calendar.dayIndex(now), master))
			expect(q.tomorrow).toEqual(DailyTrait.forDay(Calendar.dayIndex(now) + 1, master))
			expect(q.nextDayAt).toBe(T0 + 6 * DAY)
		end)
		it(
			"D-156 出発時刻の日の特性を探索に固定する（帰還が翌日でも変えない）",
			function()
				local day, traitId = dayWithGraveyardTrait()
				local departAt = (day + 1) * DAY - 5 -- その日の終わりの5秒前
				local s = newState(1, departAt)
				expect(exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, departAt).ok).toBeTruthy()
				local e = onlyExpedition(s)
				expect(e.dailyTraitId).toBe(traitId)
				expect(e.log.dailyTraitId).toBe(traitId)
				expect(Calendar.dayIndex(e.returnAt)).toBe(day + 1)
			end
		)
		it("D-156 特性が当たっていないダンジョン・日は特性なし", function()
			local day = Calendar.dayIndex(T0)
			local hit = {}
			for _, p in DailyTrait.forDay(day, master) do
				hit[p.dungeonId] = true
			end
			for _, d in master.dungeonList do
				if not hit[d.id] then
					expect(DailyTrait.traitIdFor(d.id, T0, master)).toBe(nil)
				end
			end
		end)
		it("D-156 自動再派遣は次の出発時刻（＝帰還時刻）の日の特性を当てる", function()
			local day = dayWithGraveyardTrait()
			local departAt = day * DAY - 10 -- 前の日の終わり
			local s = newState(1, departAt)
			exec(s, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = "dng_graveyard" }, departAt)
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }, departAt)
			local first = onlyExpedition(s)
			expect(first.dailyTraitId).toBe(DailyTrait.traitIdFor("dng_graveyard", departAt, master))
			Game.advance(s, ctx(first.returnAt))
			local second = onlyExpedition(s)
			expect(second.departAt).toBe(first.returnAt)
			expect(second.dailyTraitId).toBe(DailyTrait.traitIdFor("dng_graveyard", first.returnAt, master))
			expect(second.dailyTraitId ~= nil).toBeTruthy()
		end)
		it("D-173 攻撃力は攻撃区分が合う者だけ × (1 + value)。個体補正の上限の外", function()
			local phys = master.dailyTraits.dt_atk_physical
			local mag = master.dailyTraits.dt_atk_magic
			local warrior = Fixtures.snap({ atk = 100, attackType = "physical" })
			local mage = Fixtures.snap({ atk = 100, attackType = "magic" })
			expect(Formulas.traitAttack(warrior, phys)).toBe(math.floor(100 * (1 + phys.value)))
			expect(Formulas.traitAttack(mage, phys)).toBe(100)
			expect(Formulas.traitAttack(mage, mag)).toBe(math.floor(100 * (1 + mag.value)))
			expect(Formulas.traitAttack(warrior, nil)).toBe(100)
			-- 個体補正が上限まで掛かっている者にも、さらに掛かる
			local def = {
				uid = "a",
				slot = 1,
				jobId = "job_warrior",
				baseStats = { str = 100, mag = 0, agi = 10, dex = 10, hp = 100 },
				giftIds = { "gift_sturdy", "gift_sturdy", "gift_sturdy", "gift_sturdy" },
				equipment = {},
			}
			local snap = Formulas.memberSnapshot(def, master)
			expect(Formulas.traitAttack(snap, phys)).toBe(math.floor(snap.atk * (1 + phys.value)))
		end)
		it(
			"D-156 攻撃力の特性は戦闘に入る（同じシードで物理職の与ダメージが増える）",
			function()
				local s = newState()
				local snaps = snapsOf(s)
				local base = { seed = 7, departAt = T0, dungeonId = "dng_graveyard", members = snaps }
				local a = Expedition.simulate(base, master)
				local withTrait = table.clone(base)
				withTrait.dailyTraitId = "dt_atk_physical"
				local b = Expedition.simulate(withTrait, master)
				-- 最初の戦闘の1ターン目、物理職（隊列1の戦士）の与ダメージ
				local function firstAttack(log: any, slot: number): number
					for _, act in log.floors[1].turns[1].actions do
						if act.kind == "attack" and act.slot == slot then
							return act.amount
						end
					end
					error("攻撃がない")
				end
				expect(firstAttack(b, 1) > firstAttack(a, 1)).toBeTruthy()
				expect(b.travelSeconds).toBe(a.travelSeconds) -- 攻撃力の特性は移動に効かない
				expect(b.dailyTraitId).toBe("dt_atk_physical")
			end
		)
		it("D-156 移動時間の特性は片道秒に掛かる", function()
			local s = newState()
			local snaps = snapsOf(s)
			local d = master.dungeons.dng_graveyard
			local tr = master.dailyTraits.dt_travel
			local a = Expedition.simulate({ seed = 3, departAt = T0, dungeonId = d.id, members = snaps }, master)
			local b = Expedition.simulate(
				{ seed = 3, departAt = T0, dungeonId = d.id, members = snaps, dailyTraitId = tr.id },
				master
			)
			expect(b.travelSeconds).toBe(Formulas.travelSeconds(snaps, d, K, tr.value))
			expect(b.travelSeconds < a.travelSeconds).toBeTruthy()
			expect(b.totalSeconds).toBe(b.travelSeconds * 2 + b.replaySeconds)
		end)
		it(
			"D-173 宝箱の特性：1個ごとに (倍率 − 1) の確率で +1（端数の確率の切り上げ）",
			function()
				local s = newState()
				local snaps = snapsOf(s)
				local tr = master.dailyTraits.dt_chest
				local base, extra = 0, 0
				for seed = 1, 600 do
					local log = Expedition.simulate({
						seed = seed,
						departAt = T0,
						dungeonId = "dng_graveyard",
						members = snaps,
						dailyTraitId = tr.id,
					}, master)
					base += #log.rewards.chests - log.traitChests
					extra += log.traitChests
				end
				expect(extra / base).toBeCloseTo(tr.value - 1, 0.05)
			end
		)
		it(
			"D-173 宝箱の特性の整数部はそのまま増え、乱数を使わない部分は特性なしと同じ",
			function()
				local m2 = Fixtures.master(function(d)
					for _, r in d.DailyTraits do
						if r.id == "dt_chest" then
							r.value = 2
						end
					end
				end)
				local s = Game.newState(m2, 1, T0)
				local snaps = Party.snapshots(s, 1, m2)
				for seed = 1, 50 do
					local a = Expedition.simulate(
						{ seed = seed, departAt = T0, dungeonId = "dng_graveyard", members = snaps },
						m2
					)
					local b = Expedition.simulate({
						seed = seed,
						departAt = T0,
						dungeonId = "dng_graveyard",
						members = snaps,
						dailyTraitId = "dt_chest",
					}, m2)
					expect(#b.rewards.chests).toBe(2 * #a.rewards.chests)
					expect(b.result).toBe(a.result)
					expect(b.rewards.exp).toEqual(a.rewards.exp)
				end
			end
		)
		it("D-173 経験値の特性は帰還時に掛ける（経験値補正の上限の外）", function()
			local function play(traitId: string?): number
				local s = newState(5)
				local adv = s.adventurers[s.parties[1].slots[1]]
				adv.level, adv.levelCap, adv.exp = 19, 20, 0
				adv.giftIds = { "gift_glutton" }
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				local e = onlyExpedition(s)
				e.dailyTraitId = traitId
				local raw = e.log.rewards.exp[adv.uid]
				Game.advance(s, ctx(e.returnAt))
				local mult = Growth.expMultiplier(s.adventurers[adv.uid], master, s.equipment)
				expect(s.adventurers[adv.uid].exp).toBe(
					math.floor(raw * mult * (if traitId then master.dailyTraits[traitId].value else 1))
				)
				return s.adventurers[adv.uid].exp
			end
			expect(play("dt_exp") > play(nil)).toBeTruthy()
		end)
		it(
			"D-173 D-174 D-152 D-313 D-314 D-408 D-425 D-449 D-471 D-409 D-479 乱数の消費順を変えたので engineVersion は 10（宝箱1つ＝装備1つ。宝箱のイベントのその場の品を探索の乱数で引く）",
			function()
				expect(Expedition.ENGINE_VERSION).toBe(10)
				local s = newState()
				local log = Expedition.simulate(
					{ seed = 1, departAt = T0, dungeonId = "dng_graveyard", members = snapsOf(s) },
					master
				)
				expect(log.engineVersion).toBe(10)
			end
		)
	end)

	describe("留守番（D-161, D-172、06章 §13）", function()
		local function loggedOutWithRepeat(dungeonId: string?)
			local s = newState()
			local dng = dungeonId or "dng_graveyard"
			exec(s, { type = "SetAutoRepeat", partyIndex = 1, dungeonId = dng })
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = dng })
			s.lastSavedAt = T0 -- ログアウト（サーバーが保存のときに書く）
			return s
		end
		it(
			"D-161 D-472 自動再派遣のパーティは探索時間10倍で続き、4時間までに全員帰還して終わる",
			function()
				local s = loggedOutWithRepeat()
				local events = Game.advance(s, ctx(T0 + 10 * 3600, false))
				local dispatched, lastReturn = 0, 0
				for _, e in events do
					if e.type == "AutoDispatched" then
						dispatched += 1
						expect(e.offline).toBe(true)
						expect(e.returnAt <= T0 + K.offlineMaxSeconds).toBeTruthy()
					elseif e.type == "ExpeditionReturned" then
						lastReturn = math.max(lastReturn, e.at)
					end
				end
				expect(dispatched >= 1).toBeTruthy()
				expect(lastReturn <= T0 + K.offlineMaxSeconds).toBeTruthy()
				expect(onlyExpedition(s)).toBe(nil) -- 全員ギルドで待機
				expect(s.parties[1].autoRepeat ~= nil).toBeTruthy() -- 設定は残す
				expect(s.stats.offlineExpeditions).toBe(dispatched)
			end
		)
		it("D-161 留守番の探索は所要秒だけが offlineTimeMult 倍（報酬は同じ）", function()
			local s = loggedOutWithRepeat()
			local snaps = snapsOf(s)
			local a =
				Expedition.simulate({ seed = 9, departAt = T0, dungeonId = "dng_graveyard", members = snaps }, master)
			local b = Expedition.simulate(
				{ seed = 9, departAt = T0, dungeonId = "dng_graveyard", members = snaps, timeMult = K.offlineTimeMult },
				master
			)
			expect(b.totalSeconds).toBe(a.totalSeconds * K.offlineTimeMult)
			expect(b.travelSeconds).toBe(a.travelSeconds * K.offlineTimeMult)
			expect(b.rewards).toEqual(a.rewards)
			expect(b.floors[#b.floors].startOffset).toBe(a.floors[#a.floors].startOffset * K.offlineTimeMult)
		end)
		it("D-161 留守番の探索には offline の印を付ける", function()
			local s = loggedOutWithRepeat()
			local first = onlyExpedition(s)
			Game.advance(s, ctx(first.returnAt, false)) -- 最初の帰還の瞬間にログイン
			local offlineSeen = false
			for _, e in s.expeditions do
				offlineSeen = offlineSeen or e.offline == true
			end
			-- ログインの時点で帰っていない留守番は帰還済み（D-172）なので残らない
			expect(offlineSeen).toBe(false)
			-- 印は帰還イベントにも残る
			local s2 = loggedOutWithRepeat()
			local events = Game.advance(s2, ctx(T0 + 3 * 3600, false))
			local offlineReturns = 0
			for _, e in events do
				if e.type == "ExpeditionReturned" and e.offline then
					offlineReturns += 1
				end
			end
			expect(offlineReturns >= 1).toBeTruthy()
		end)
		it(
			"D-172 6時間より前にログインしたら、帰っていない留守番の探索はその時点で帰還させる",
			function()
				local s = loggedOutWithRepeat()
				local now = T0 + 1800
				local events = Game.advance(s, ctx(now, false))
				local atNow = 0
				for _, e in events do
					if e.type == "ExpeditionReturned" and e.at == now then
						atNow += 1
						expect(e.offline).toBe(true)
					end
				end
				expect(atNow).toBe(1)
				expect(onlyExpedition(s)).toBe(nil)
			end
		)
		it("D-172 留守中は倉庫がいっぱいでも止めない", function()
			local s = loggedOutWithRepeat()
			s.expansions.warehouseSize = 0
			local events = Game.advance(s, ctx(T0 + 3600, false))
			local dispatched, stopped = 0, false
			for _, e in events do
				dispatched += if e.type == "AutoDispatched" then 1 else 0
				stopped = stopped or e.type == "AutoRepeatStopped"
			end
			expect(dispatched >= 1).toBeTruthy()
			expect(stopped).toBe(false)
			expect(s.parties[1].autoRepeat ~= nil).toBeTruthy()
		end)
		it(
			"D-433 自動再派遣でないパーティも、最後の行き先に自動再派遣を付けていた前提で留守番の探索を続ける",
			function()
				local s = newState()
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				s.lastSavedAt = T0
				local events = Game.advance(s, ctx(T0 + 10 * 3600, false))
				local returns, dispatched = 0, 0
				for _, e in events do
					returns += if e.type == "ExpeditionReturned" then 1 else 0
					if e.type == "AutoDispatched" then
						dispatched += 1
						expect(e.offline).toBe(true)
						expect(e.dungeonId).toBe("dng_graveyard")
						expect(e.returnAt <= T0 + K.offlineMaxSeconds).toBeTruthy()
					end
				end
				expect(dispatched >= 1).toBeTruthy()
				expect(returns).toBe(dispatched + 1)
				expect(onlyExpedition(s)).toBe(nil) -- 全員ギルドで待機
				expect(s.parties[1].autoRepeat).toBe(nil) -- 自動再派遣の設定は変えない
			end
		)
		it(
			"D-433 ログアウトのときギルドで待っていたパーティも、留守の始まりに最後の行き先へ留守番に出る",
			function()
				local s = newState()
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				local first = onlyExpedition(s)
				Game.advance(s, ctx(first.returnAt)) -- オンラインで帰ってギルドで待機
				expect(onlyExpedition(s)).toBe(nil)
				local logout = first.returnAt + 60
				s.lastSavedAt = logout
				local events = Game.advance(s, ctx(logout + 3 * 3600, false))
				local firstDispatch = nil
				local chests = 0
				for _, e in events do
					if e.type == "AutoDispatched" and firstDispatch == nil then
						firstDispatch = e
					elseif e.type == "ExpeditionReturned" then
						chests += e.chests
					end
				end
				expect(firstDispatch ~= nil).toBe(true)
				expect(firstDispatch.at).toBe(logout)
				expect(firstDispatch.offline).toBe(true)
				expect(chests >= 1).toBeTruthy()
			end
		)
		it("D-433 一度も出ていないパーティは留守番に出ない", function()
			local s = newState()
			s.lastSavedAt = T0
			local events = Game.advance(s, ctx(T0 + 3 * 3600, false))
			for _, e in events do
				expect(e.type == "AutoDispatched").toBe(false)
			end
			expect(onlyExpedition(s)).toBe(nil)
		end)
		it("D-161 留守の始まりは lastSavedAt（6時間の枠もそこから数える）", function()
			local s = loggedOutWithRepeat()
			local first = onlyExpedition(s)
			Game.advance(s, ctx(first.returnAt)) -- オンラインで1回帰って自動再派遣
			local savedAt = first.returnAt + 5
			s.lastSavedAt = savedAt
			expect(Game.offlineStart(s)).toBe(savedAt)
			local events = Game.advance(s, ctx(savedAt + 10 * 3600, false))
			for _, e in events do
				if e.type == "AutoDispatched" then
					expect(e.returnAt <= savedAt + K.offlineMaxSeconds).toBeTruthy()
				end
			end
		end)
		it(
			"D-193 留守の始まりは max(lastSavedAt, lastAdvancedAt)。落ちて失われたオンラインの時間は留守として数える（二重にはならない）",
			function()
				local s = loggedOutWithRepeat()
				-- 最後に時間を進めた時刻が保存より後（保存のあともオンラインで進めた）なら、そこから
				Game.advance(s, ctx(T0 + 120))
				expect(s.lastAdvancedAt).toBe(T0 + 120)
				s.lastSavedAt = T0 + 60
				expect(Game.offlineStart(s)).toBe(T0 + 120)
				-- 保存が後なら保存の時刻から
				s.lastSavedAt = T0 + 300
				expect(Game.offlineStart(s)).toBe(T0 + 300)
				-- lastSavedAt がまだ書かれていなければ lastAdvancedAt
				s.lastSavedAt = nil
				expect(Game.offlineStart(s)).toBe(T0 + 120)
				-- サーバーが落ちた：最後の定期保存（T0 + 60）の状態から読み込むと、その後のオンラインの進みは失われ、
				-- 保存した時刻からを留守として計算する
				local saved = loggedOutWithRepeat()
				saved.lastSavedAt = T0 + 60
				saved.lastAdvancedAt = T0 + 60
				local login = T0 + 3600
				Game.advance(saved, ctx(login, false))
				expect(saved.lastAdvancedAt).toBe(login)
				expect(Game.offlineStart(saved)).toBe(login)
				-- 同じ時刻にもう一度留守の計算をしても、留守は 0（二重にならない）
				local again = Game.advance(saved, ctx(login, false))
				for _, ev in again do
					expect(ev.type == "ExpeditionReturned").toBe(false)
				end
			end
		)
		it(
			"D-161 留守中は雇用・転生・トレーニングをしない（状態が変わらない）",
			function()
				local s = loggedOutWithRepeat()
				exec(s, { type = "HireStart" })
				local hire = Fixtures.clone(s.hireSession)
				Game.advance(s, ctx(T0 + 3600, false))
				expect(s.hireSession).toEqual(hire)
				expect(s.rebirthSession).toBe(nil)
			end
		)
	end)

	describe("途中ログインの持ち帰り（D-186）", function()
		-- ログアウト中に出ている留守番の探索（古い墓地）を1つ作る
		local function withOfflineExpedition()
			local s = newState()
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			local e = onlyExpedition(s)
			e.offline = true
			s.lastSavedAt = T0
			return s, e
		end
		local function returned(events: { any }): any
			for _, ev in events do
				if ev.type == "ExpeditionReturned" then
					return ev
				end
			end
			error("帰還がない")
		end
		local function materialGold(items: { [string]: number }): number
			local g = 0
			for id, n in items do
				if master.items[id].kind == "sellable" then
					g += master.items[id].sellPrice * n
				end
			end
			return g
		end

		it("D-186 ログアウト直後にログインすると、ほとんど何も持ち帰らない", function()
			local s, e = withOfflineExpedition()
			local adv = s.adventurers[e.memberUids[1]]
			local exp0, level0, gold0 = adv.exp, adv.level, s.gold
			local ev = returned(Game.advance(s, ctx(T0 + 1, false)))
			expect(ev.interrupted).toBe(true)
			expect(ev.result).toBe("retreat")
			expect(ev.chests).toBe(0)
			expect(ev.gold).toBe(0)
			expect(s.gold).toBe(gold0)
			expect(s.adventurers[adv.uid].exp).toBe(exp0)
			expect(s.adventurers[adv.uid].level).toBe(level0)
			expect(s.clearedDungeons.dng_graveyard).toBe(nil) -- 踏破の扱いにしない
			expect(onlyExpedition(s)).toBe(nil) -- ギルドで待機
		end)
		it(
			"D-186 半分ほど進んだところでログインすると、そこまでのフロアの分だけ持ち帰る",
			function()
				local s, e = withOfflineExpedition()
				local log = e.log
				local k = #log.floors // 2
				local f = log.floors[k]
				local now = e.departAt + f.startOffset + f.duration
				expect(now < e.returnAt).toBeTruthy()
				local gold, chests, items = 0, 0, {}
				for i = 1, k do
					local g = log.floors[i].gained
					gold += g.gold
					chests += g.chestTo - g.chestFrom + 1
					for id, n in g.items do
						items[id] = (items[id] or 0) + n
					end
				end
				expect(chests < #log.rewards.chests).toBeTruthy() -- 確定宝箱などは入らない
				local gold0 = s.gold
				local events = Game.advance(s, ctx(now, false))
				local ev = returned(events)
				expect(ev.interrupted).toBe(true)
				expect(ev.result).toBe("retreat")
				expect(ev.reachedFloor).toBe(k)
				expect(ev.gold).toBe(gold)
				expect(ev.chests).toBe(chests)
				expect(s.chests.dng_graveyard ~= nil or chests == 0).toBeTruthy()
				local total = 0
				for _, n in s.chests.dng_graveyard or {} do
					total += n
				end
				expect(total).toBe(chests)
				expect(s.gold).toBe(gold0 + gold + materialGold(items))
				for _, x in events do
					expect(x.type ~= "FirstClear").toBeTruthy()
				end
			end
		)
		it("D-186 帰還の時刻を過ぎていれば、全部持ち帰る（踏破の報酬も）", function()
			local s, e = withOfflineExpedition()
			local log = e.log
			expect(log.result).toBe("clear")
			local events = Game.advance(s, ctx(e.returnAt + 10, false))
			local ev = returned(events)
			expect(ev.interrupted).toBe(nil)
			expect(ev.result).toBe("clear")
			expect(ev.chests).toBe(#log.rewards.chests)
			expect(ev.gold).toBe(log.rewards.gold)
			expect(s.clearedDungeons.dng_graveyard).toBe(true)
		end)
		it("D-186 全フロアを終えて帰りの移動中なら、ログのとおり全部", function()
			local s, e = withOfflineExpedition()
			local log = e.log
			local part = Expedition.rewardsAt(log, log.travelSeconds + log.replaySeconds, K)
			expect(part.interrupted).toBe(false)
			expect(part.result).toBe(log.result)
			expect(part.rewards).toEqual(log.rewards)
			local _ = s
		end)
		it("D-186 D-471 日替わりで増えた宝箱は、元の宝箱を持ち帰るときだけ", function()
			local s = newState()
			local snaps = snapsOf(s)
			for seed = 1, 40 do
				local log = Expedition.simulate({
					seed = seed,
					departAt = T0,
					dungeonId = "dng_graveyard",
					members = snaps,
					dailyTraitId = "dt_chest",
				}, master)
				local k = #log.floors // 2
				local f = log.floors[k]
				local part = Expedition.rewardsAt(log, f.startOffset + f.duration, K)
				-- 持ち帰るのは、終わったフロアの範囲の中の元の宝箱と、その直後に並ぶ増えた箱（D-471）
				local upto = log.floors[k].gained.chestTo
				local base = 0
				for _, i in ChestBonus.originals(log) do
					if i <= upto then
						base += 1
					end
				end
				local extra = 0
				for _, src in log.traitChestSources do
					if src <= upto then
						extra += 1
					end
				end
				expect(#part.rewards.chests).toBe(base + extra)
				for i = 1, upto do
					expect(part.rewards.chests[i].rank).toBe(log.rewards.chests[i].rank)
				end
			end
		end)
	end)

	describe("留守中の経験値（D-280。休息ボーナスは廃止）", function()
		local function playReturn(traitId: string?, glutton: boolean?, offline: boolean?): (any, any, number, number)
			local s = newState(5)
			local adv = s.adventurers[s.parties[1].slots[1]]
			adv.level, adv.levelCap, adv.exp = 19, 20, 0
			if glutton then
				adv.giftIds = { "gift_glutton" }
				local amulet = Inventory.newEquipment(
					s,
					{ baseId = "eq_sub_amulet_learning", rarity = 6, grade = 3, itemLevel = 1 }
				)
				exec(s, { type = "Unequip", adventurerUid = adv.uid, slot = "sub" })
				exec(s, { type = "Equip", adventurerUid = adv.uid, equipmentUid = amulet.uid })
			end
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			local e = onlyExpedition(s)
			e.dailyTraitId = traitId
			e.offline = if offline then true else nil
			local raw = e.log.rewards.exp[adv.uid]
			local gold0 = s.gold
			local events = Game.advance(s, ctx(e.returnAt))
			return s, events, raw, s.gold - gold0
		end
		it(
			"D-280 留守番の探索では冒険者の経験値を得ない（ゴールド・宝箱・ギルド経験値は入る）",
			function()
				local s, events, raw, gold = playReturn(nil, nil, true)
				local adv = s.adventurers[s.parties[1].slots[1]]
				expect(raw > 0).toBe(true)
				expect(adv.exp).toBe(0)
				expect(adv.level).toBe(19)
				local returned = events[1]
				expect(returned.type).toBe("ExpeditionReturned")
				expect(returned.offline).toBe(true)
				-- 入るゴールドは探索のゴールド＋素材のその場の売却（D-342 で素材を持ち帰る展開になった）
				expect(gold).toBe(returned.gold + (returned.itemsSoldGold or 0))
				for _, ev in events do
					expect(ev.type == "LevelUp").toBe(false)
				end
			end
		)
		it(
			"D-337 帰還でレベルが上がった人ごとに LevelUp（上がる前のレベル from と上がった後の level）",
			function()
				local s = newState(5)
				local adv = s.adventurers[s.parties[1].slots[1]]
				adv.level, adv.levelCap, adv.exp = 1, 20, 0
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				local e = onlyExpedition(s)
				local events = Game.advance(s, ctx(e.returnAt))
				local found = nil
				for _, ev in events do
					if ev.type == "LevelUp" and ev.uid == adv.uid then
						found = ev
					end
				end
				assert(found, "レベルが上がっていない")
				expect(found.from).toBe(1)
				expect(found.level).toBe(s.adventurers[adv.uid].level) -- advance の後の今の冒険者
				expect(found.level > found.from).toBe(true)
			end
		)
		it(
			"D-280 オンライン中の帰還は経験値 × 個人の補正だけ（休息ボーナスはない）",
			function()
				local s, events, raw = playReturn()
				local adv = s.adventurers[s.parties[1].slots[1]]
				expect(adv.exp).toBe(math.floor(raw * Growth.expMultiplier(adv, master, s.equipment)))
				expect(events[1].restBonus).toBe(nil)
			end
		)
		it(
			"D-173 修練の護符・日替わりは重ねて効く（日替わりは経験値補正の上限の外）",
			function()
				local s, _, raw = playReturn("dt_exp", true)
				local adv = s.adventurers[s.parties[1].slots[1]]
				local mult = Growth.expMultiplier(adv, master, s.equipment)
				expect(mult).toBeCloseTo(1 + K.expBonusCap)
				expect(adv.exp).toBe(math.floor(raw * mult * master.dailyTraits.dt_exp.value))
			end
		)
		it(
			"D-280 留守にしても休息ボーナスはたまらない（セーブに残りを持たない）",
			function()
				local s = newState()
				s.lastSavedAt = T0
				Game.advance(s, ctx(T0 + 2 * 3600, false))
				expect(s.restBonusSeconds).toBe(nil)
				expect(K.restBonusExpMult).toBe(nil)
			end
		)
	end)
	describe("セーブの移行 version 6 → 7（M7b-3）", function()
		it(
			"D-161 lastSavedAt に lastAdvancedAt を入れる。探索はそのまま（休息ボーナスは v13 で消える：D-280）",
			function()
				local s = newState()
				exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
				s.version = 6
				s.lastSavedAt = nil
				s.restBonusSeconds = nil
				s.lastAdvancedAt = T0 + 77
				local before = Fixtures.clone(s.expeditions)
				-- v29 → v30（宝箱1つ＝装備1つ）：出発済みの記録の箱には、帰還で何箱にするか（n）だけを書く
				for _, e in before do
					for _, c in e.log.rewards.chests do
						c.n = master.raw.LootTables.chest.dropCountByRank[c.rank]
					end
				end
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT) -- 6 → 7 → 8（v7 → 8 は Rewards.spec）
				expect(s.lastSavedAt).toBe(T0 + 77)
				expect(s.restBonusSeconds).toBe(nil)
				expect(s.expeditions).toEqual(before)
				local e = onlyExpedition(s)
				expect(e.offline).toBe(nil)
				expect(e.dailyTraitId).toBe(nil)
			end
		)
		it(
			"D-161 新しいセーブは lastSavedAt を持つ（休息ボーナスは持たない：D-280）",
			function()
				local s = newState()
				expect(s.lastSavedAt).toBe(T0)
				expect(s.restBonusSeconds).toBe(nil)
			end
		)
		it("D-280 version 12 → 13 で休息ボーナスの残りを消す", function()
			local s = newState()
			s.version = 12
			s.restBonusSeconds = 1234
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT) -- 13 のあと v13 → 14（D-286）も通る
			expect(s.restBonusSeconds).toBe(nil)
		end)
	end)
end
