--!strict
-- ダンジョンへの移動：馬車はどこへも同じ速さ（D-343）と、道の途中のキャンプ（D-344）
local Data = require("../src/data")
local Expedition = require("../src/core/Expedition")
local Formulas = require("../src/core/Formulas")
local MasterData = require("../src/core/MasterData")
local OtherCarts = require("../src/client/world/OtherCarts")
local PartyStatus = require("../src/client/hub/PartyStatus")
local Templates = require("../tools/sim/DungeonTemplates")
local Fixtures = require("./helpers/Fixtures")

local function members(master: any): { any }
	local out = {}
	for i, jobId in { "job_warrior", "job_thief", "job_mage", "job_priest" } do
		local base = { str = 20, mag = 20, agi = 20, dex = 20, hp = 60 }
		table.insert(
			out,
			Formulas.memberSnapshot(
				{ uid = "m" .. i, slot = i, jobId = jobId, baseStats = base, giftIds = {}, equipment = {} },
				master
			)
		)
	end
	return out
end

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	describe("D-343 馬車はどのダンジョンへも同じ速さ", function()
		it(
			"D-343 distance は地図の距離（mapStuds）÷ 16（商人・マップイベントの場所と同じ）",
			function()
				for i, tpl in Templates do
					local d = Data.Dungeons[i]
					expect(d.id).toBe(tpl.id)
					expect(math.abs(d.distance - tpl.mapStuds / 16) < 0.006).toBe(true)
				end
			end
		)
		it(
			"D-343 想定の速さ（スタッド ÷ 移動の秒）はどのダンジョンでも 1.6 前後（差は 5% 以内）",
			function()
				local K = Data.Constants
				local lo, hi = math.huge, 0
				for i, tpl in Templates do
					local speed = tpl.mapStuds / (Data.Dungeons[i].distance * K.travelSecondsPerDistance)
					lo, hi = math.min(lo, speed), math.max(hi, speed)
				end
				expect(lo > 1.6 * 0.975 and hi < 1.6 * 1.025).toBe(true)
			end
		)
		it("D-343 所要時間の目標（timeTarget）はテンプレートに置かない", function()
			for _, tpl in Templates do
				expect((tpl :: any).timeTarget).toBe(nil)
			end
		end)
	end)

	describe("D-344 道の途中のキャンプ", function()
		-- 古い墓地に 20 秒のキャンプを足したデータ
		local master = Fixtures.master(function(d)
			d.Dungeons[1].campSeconds = 20
		end)
		local plain = Fixtures.master()
		local function run(m: any, timeMult: number?)
			return Expedition.simulate({
				seed = 7,
				departAt = 1000,
				dungeonId = "dng_graveyard",
				members = members(m),
				timeMult = timeMult,
			}, m)
		end

		it("D-344 片道の秒にキャンプの秒を足す。所要＝片道×2＋再生のまま", function()
			local a, b = run(master), run(plain)
			expect(a.campSeconds).toBe(20)
			expect(b.campSeconds).toBe(nil)
			expect(a.travelSeconds).toBe(b.travelSeconds + 20)
			expect(a.totalSeconds).toBe(a.travelSeconds * 2 + a.replaySeconds)
			-- 戦闘・報酬は変わらない（乱数の順は同じ）
			expect(a.result).toBe(b.result)
			expect(#a.floors).toBe(#b.floors)
			expect(a.floors[1].startOffset).toBe(b.floors[1].startOffset + 20)
		end)
		it(
			"D-344 俊敏・日替わりなどの倍率は移動の分だけに掛け、キャンプには掛けない",
			function()
				local d = master.dungeons.dng_graveyard
				local snaps = members(master)
				local moving = Formulas.travelSeconds(snaps, plain.dungeons.dng_graveyard, plain.K, 0.5)
				expect(Formulas.travelSeconds(snaps, d, master.K, 0.5)).toBe(moving + 20)
			end
		)
		it(
			"D-344 馬車は道の真ん中で止まる：行きも帰りも、半分進んでキャンプ → 残りを進む",
			function()
				local log = run(master)
				local move = log.travelSeconds - 20
				local p1 = Expedition.progressAt(log, 1000 + move / 4)
				expect(p1.phase).toBe("outbound")
				expect(p1.camping).toBe(nil)
				expect(math.abs(p1.ratio - 0.25) < 1e-9).toBe(true)
				local p2 = Expedition.progressAt(log, 1000 + move / 2 + 10)
				expect(p2.camping).toBe(true)
				expect(p2.ratio).toBe(0.5)
				local p3 = Expedition.progressAt(log, 1000 + move / 2 + 20 + move / 4)
				expect(p3.camping).toBe(nil)
				expect(math.abs(p3.ratio - 0.75) < 1e-9).toBe(true)
				local back = 1000 + log.travelSeconds + log.replaySeconds
				local p4 = Expedition.progressAt(log, back + move / 2 + 5)
				expect(p4.phase).toBe("inbound")
				expect(p4.camping).toBe(true)
				expect(p4.ratio).toBe(0.5)
			end
		)
		it("D-344 キャンプがなければ今までどおり一定の速さで進む", function()
			local along, camping = Expedition.legAlong(30, 100, nil)
			expect(along).toBe(0.3)
			expect(camping).toBe(false)
		end)
		it("D-344 留守番（D-161）の時間の倍率はキャンプにも掛かる", function()
			local a = run(master, 10)
			expect(a.campSeconds).toBe(200)
		end)
		it("D-344 他のプレイヤーの馬車も同じところで止まる（OtherCarts）", function()
			local p = { departAt = 1000, travelSeconds = 100, campSeconds = 20, totalSeconds = 500 }
			local a = OtherCarts.position(p, 1020) :: any
			expect(a.state).toBe("moving")
			expect(a.along).toBe(0.25)
			local b = OtherCarts.position(p, 1050) :: any
			expect(b.camping).toBe(true)
			expect(b.along).toBe(0.5)
			local c = OtherCarts.position(p, 1450) :: any
			expect(c.state).toBe("returning")
			expect(c.camping).toBe(true)
			expect(c.along).toBe(0.5)
		end)
		it("D-344 パーティの状態にキャンプ中を出す（馬車の上の印）", function()
			local e = {
				dungeonId = "dng_graveyard",
				returnAt = 1260,
				collected = false,
				log = {
					departAt = 1000,
					travelSeconds = 100,
					campSeconds = 20,
					replaySeconds = 60,
					totalSeconds = 260,
					floors = {},
				},
			}
			local max = { 100, 100, 100, 100 }
			local s = PartyStatus.compute(e, 1050, Expedition.progressAt, max, 0.3)
			expect(s.state).toBe("moving")
			expect(s.camping).toBe(true)
			expect(PartyStatus.compute(e, 1010, Expedition.progressAt, max, 0.3).camping).toBe(false)
		end)
		it("D-344 キャンプは魔界の門 30秒・天空の玉座 45秒（ほかはなし）", function()
			for _, d in Data.Dungeons do
				local want = if d.id == "dng_demon_gate" then 30 elseif d.id == "dng_sky_throne" then 45 else nil
				expect(d.campSeconds).toBe(want)
			end
		end)
		it("D-344 キャンプの秒が負なら検証で止める", function()
			local d = Fixtures.clone(Data)
			d.Dungeons[1].campSeconds = -1
			expect(function()
				MasterData.load(d)
			end).toThrow("campSeconds")
		end)
	end)
end
