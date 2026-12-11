--!strict
-- 進み方の計測（MR-1。tools/balance/Progress.luau）：転生の分布・節目の間隔・装備の更新・顔の道具・やることがなくなる日
local Data = require("../src/data")
local MasterData = require("../src/core/MasterData")
local Judge = require("../tools/balance/Judge")
local Metrics = require("../tools/balance/Metrics")
local Progress = require("../tools/balance/Progress")
local Settings = require("../tools/balance/Settings")

local DAY = 86400
local BASE = 1000000 -- 1日目の 0時（ツールの時計の代わり）

local function clone(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = clone(x)
	end
	return out
end

-- 1日1回（10時から60分）ログインする記録を作る。events[d] はその日のログイン中に流す出来事（ログインからの秒, 出来事）
local function play(days: number, events: { [number]: { { number | any } } }?): Progress.Collector
	local c = Progress.new()
	local feed = Progress.collector(c)
	for d = 1, days do
		local login = BASE + (d - 1) * DAY + 10 * 3600
		feed({ type = "Login", at = login }, true)
		for _, e in (events and events[d]) or {} do
			local ev = clone(e[2])
			ev.at = login + (e[1] :: number)
			feed(ev, true)
		end
		feed({ type = "Logout", at = login + 3600 }, true)
	end
	return c
end

local function upgrade(sec: number, ratio: number): { any }
	return { sec, { type = "Command", command = "Equip", extra = { oldScore = 100, newScore = 100 * ratio } } }
end

local function result(days: number, rows: { any }?): any
	return {
		dayBase = BASE,
		firstLogin = BASE + 10 * 3600,
		reachedAt = nil,
		full = { finishedDays = days, dayRows = rows or {} },
	}
end

local MASTER = { dungeonList = { { id = "dng_a" }, { id = "dng_last" } } }

return function(suite)
	local describe, it, expect = suite.describe, suite.it, suite.expect

	describe("装備の更新とやることがなくなる日", function()
		it(
			"D-405 移動平均が1回未満のまま最後まで続く最初の日（記録が足りなければ分からない）",
			function()
				-- 1〜3日目は多い、4日目から少ない（3日の移動平均）
				expect(Progress.quietDay({ 5, 4, 3, 0, 1, 0, 1, 0 }, 3)).toBe(4)
				-- 最後の窓が1以上なら、まだ静かになっていない
				expect(Progress.quietDay({ 5, 0, 0, 0, 0, 2, 2 }, 3)).toBe(nil)
				-- 記録が窓より短いと分からない
				expect(Progress.quietDay({ 0, 0 }, 3)).toBe(nil)
			end
		)
		it(
			"D-405 やることがなくなる日は、最後のダンジョンの初回踏破と装備の更新が静かになる日の遅い方",
			function()
				local events = {}
				for d = 1, 4 do
					events[d] = {}
					for k = 1, 8 do
						table.insert(events[d], upgrade(k * 60, 1.2))
					end
				end
				-- 最後のダンジョン（並びの最後）を6日目に初回踏破
				events[6] = { { 300, { type = "FirstClear", dungeonId = "dng_last" } } }
				local c = play(14, events)
				local out = Progress.finish(c, result(14), MASTER, Settings)
				expect(out.upgradeQuietDay).toBe(4) -- 5日目（経過4日）から更新なし
				expect(out.lastDungeonClearDay).toBeCloseTo(5 + 300 / DAY, 1e-9)
				expect(out.daysToDone).toBeCloseTo(5 + 300 / DAY, 1e-9)
				-- 最後のダンジョンを踏破していなければ未到達
				local c2 = play(14, { [1] = { upgrade(60, 1.2) } })
				expect(Progress.finish(c2, result(14), MASTER, Settings).daysToDone).toBe(nil)
			end
		)
		it("D-405 1回の遊びあたりの更新の回数と、×1.1以上・×1.3以上の割合", function()
			local c = play(2, { [1] = { upgrade(10, 1.05), upgrade(20, 1.2), upgrade(30, 1.5) }, [2] = {} })
			local out = Progress.finish(c, result(2), MASTER, Settings)
			expect(out.upgradesPerPlayLogin).toBeCloseTo(1.5, 1e-9)
			expect(out.upgradesPerLogin["更新のある遊びの割合"]).toBeCloseTo(0.5, 1e-9)
			expect(out.upgradesPerLogin["幅 ×1.1 以上の割合"]).toBeCloseTo(2 / 3, 1e-9)
			expect(out.upgradesPerLogin["幅 ×1.3 以上の割合"]).toBeCloseTo(1 / 3, 1e-9)
			-- 前の装備がない枠に付けたもの・点が下がるものは更新に数えない
			local c2 = play(1, {
				[1] = {
					{ 10, { type = "Command", command = "Equip", extra = { oldScore = nil, newScore = 50 } } },
					{ 20, { type = "Command", command = "Equip", extra = { oldScore = 100, newScore = 90 } } },
				},
			})
			expect(#c2.upgrades).toBe(0)
		end)
	end)

	describe("転生の分布と節目", function()
		it(
			"D-405 転生の k 回目ごとの先頭・中央値・先頭と5人目の差（オンライン時間）",
			function()
				local evs = {}
				for i = 1, 5 do
					table.insert(evs, { i * 600, { type = "Reborn", uid = `a{i}`, rebirthCount = 1 } })
				end
				table.insert(evs, { 3000, { type = "Reborn", uid = "a1", rebirthCount = 2 } })
				local c = play(1, { [1] = evs })
				local out = Progress.finish(c, result(1), MASTER, Settings)
				expect(out.rebirth1LeadOnlineH).toBeCloseTo(600 / 3600, 1e-9)
				expect(out.rebirthSpread["1回目 中央値（h）"]).toBeCloseTo(1800 / 3600, 1e-9)
				expect(out.rebirthSpread["1回目 先頭と5人目の差（分）"]).toBeCloseTo(40, 1e-9)
				expect(out.rebirth2LeadOnlineH).toBeCloseTo(3000 / 3600, 1e-9)
				expect(out.rebirth3LeadOnlineH).toBe(nil)
			end
		)
		it("D-405 1日目に3回目の転生に届いた人数（2日目は数えない）", function()
			local c = play(2, {
				[1] = {
					{ 100, { type = "Reborn", uid = "a", rebirthCount = 3 } },
					{ 200, { type = "Reborn", uid = "a", rebirthCount = 4 } },
					{ 300, { type = "Reborn", uid = "b", rebirthCount = 3 } },
				},
				[2] = { { 100, { type = "Reborn", uid = "c", rebirthCount = 3 } } },
			})
			expect(Progress.finish(c, result(2), MASTER, Settings).day1ThirdRebirthCount).toBe(2)
		end)
		it("D-405 区間の節目の数と、区間の端も含めた節目のない一番長い間", function()
			local n, gap = Progress.window({ 300, 600, 1500, 2000 }, 0, 1800)
			expect(n).toBe(3)
			expect(gap).toBeCloseTo(15, 1e-9) -- 600 → 1500
			local n2, gap2 = Progress.window({}, 1800, 7200)
			expect(n2).toBe(0)
			expect(gap2).toBeCloseTo(90, 1e-9)
		end)
		it(
			"D-405 留守の間の節目は次のログインの時刻（オンライン時間）に数える",
			function()
				local c = Progress.new()
				local feed = Progress.collector(c)
				feed({ type = "Login", at = 0 }, true)
				feed({ type = "DungeonUnlocked", at = 100, dungeonId = "x" }, true)
				feed({ type = "Logout", at = 600 }, true)
				feed({ type = "Reborn", at = 5000, uid = "a", rebirthCount = 1 }, false) -- 留守（記録上はありえないが数え方の確認）
				feed({ type = "Login", at = 9000 }, true)
				expect(#c.milestones).toBe(2)
				expect(c.milestones[1].onl).toBe(100)
				expect(c.milestones[2].onl).toBe(600)
				expect(c.sessions[2].milestones).toBe(1)
			end
		)
	end)

	describe("顔の道具", function()
		it("D-405 初めて足りなくなる日と、2日目以降の入手 ÷ 転生の回数", function()
			local rows = {
				{
					day = 1,
					mirrorsGained = 3,
					locketsGained = 2,
					mirrorsHeld = 1,
					locketsHeld = 0,
					rebirths = 4,
					face = { lockets = 2, mirrors = 2, short = 0 },
				},
				{
					day = 2,
					mirrorsGained = 1,
					locketsGained = 1,
					mirrorsHeld = 0,
					locketsHeld = 0,
					rebirths = 12,
					face = { lockets = 3, mirrors = 4, short = 5 },
				},
				{
					day = 3,
					mirrorsGained = 1,
					locketsGained = 1,
					mirrorsHeld = 0,
					locketsHeld = 0,
					rebirths = 20,
					face = { lockets = 4, mirrors = 5, short = 11 },
				},
			}
			local c = play(3)
			local out = Progress.finish(c, result(3, rows), MASTER, Settings)
			expect(out.faceItemsFirstShortDay).toBe(2)
			expect(out.faceItemsSupplyRatio).toBeCloseTo(4 / 16, 1e-9)
			expect(out.faceItemsByDay["d002 不足"]).toBe(5)
			expect(out.faceItemsByDay["d002 使用"]).toBe(3)
			expect(out.faceItemsByDay["d001 残り"]).toBe(1)
			-- 回した間に足りなくならなければ「回した日数 + 1」
			rows[2].face.short, rows[3].face.short = 0, 0
			expect(Progress.finish(c, result(3, rows), MASTER, Settings).faceItemsFirstShortDay).toBe(4)
		end)
	end)

	describe("目標の表と判定", function()
		it("D-405 進み方の指標は成績表で計算できる", function()
			for _, name in Progress.METRICS do
				expect(Metrics.autoplay[name] ~= nil).toBe(true)
			end
		end)
		it("D-405 observe は合否を出さず、値を並べる", function()
			local t = { id = "bal_x", name = "x", decision = "D-405", metric = "upgradesPerLogin", judge = "observe" }
			local one = Judge.judge(t, "core", Judge.aggregate({ 1.5, 2.5 }, 2), nil, nil)
			expect(one.status).toBe("observe")
			local named = Judge.judge(t, "core", Judge.aggregate({ { a = 1, b = 2 }, { a = 3, b = 4 } }, 2), nil, nil)
			expect(named.status).toBe("observe")
			expect(#named.details).toBe(2)
		end)
		it(
			"D-405 目標の表：暦日数はやることがなくなる日で判定し、人に近い型（player）を使える",
			function()
				local metrics = {}
				for _, row in Data.BalanceTargets.targets do
					metrics[row.metric] = row
				end
				expect(metrics.daysToMaxGrowth).toBe(nil)
				local done = metrics.daysToDone
				expect(done.byProfile.light).toBe(94)
				expect(done.byProfile.core).toBe(30)
				expect(done.byProfile.heavy).toBe(10)
				expect(done.tol).toBe(0.10)
				expect(metrics.rebirth1LeadOnlineH.profiles[1]).toBe("player")
				-- 検証：observe と player は通り、未知の型・判定は失敗
				expect(#MasterData.validate(Data)).toBe(0)
				local bad = clone(Data)
				bad.BalanceTargets.targets[1].profiles = { "nobody" }
				expect(#MasterData.validate(bad) > 0).toBe(true)
			end
		)
	end)
end
