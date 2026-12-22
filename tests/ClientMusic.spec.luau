--!strict
-- BGM の曲の決め方（D-392。src/client/audio/MusicPlan）
local MusicPlan = require("../src/client/audio/MusicPlan")
local Fixtures = require("./helpers/Fixtures")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local M = Fixtures.master().music

	-- pick は決まった番号を順に返す（なくなったら1）
	local function newPlan(picks: { number }?): any
		local list = picks or { 1 }
		local i = 0
		return MusicPlan.new(M, function(n: number): number
			i += 1
			return math.min(list[i] or 1, n)
		end)
	end
	local function map(p: any, extra: any?): any
		local input = { inGuild = false, raid = nil, merchant = nil, ended = nil }
		for k, v in extra or {} do
			(input :: any)[k] = v
		end
		return p:step(input)
	end

	describe("D-392 メインの曲", function()
		it(
			"D-392 通常の画面ではメインの曲。終わるたびにランダムで次の曲を頭から",
			function()
				local p = newPlan({ 1, 2 })
				expect(map(p).track).toBe(M.main[1])
				local nx = map(p, { ended = M.main[1] })
				expect(nx.track).toBe(M.main[2])
				expect(nx.fromStart).toBe(true)
			end
		)
	end)

	describe("D-392 ギルド", function()
		it("D-392 ギルドを開いている間はギルドの曲、閉じたらメインの続きから", function()
			local p = newPlan()
			map(p)
			local g = map(p, { inGuild = true })
			expect(g.track).toBe(M.guild)
			expect(g.fromStart).toBe(true)
			expect(map(p, { inGuild = true }).fromStart).toBe(false) -- 開いている間は流しっぱなし
			local back = map(p)
			expect(back.track).toBe(M.main[1])
			expect(back.fromStart).toBe(false)
		end)
		it("D-392 ギルドの曲が終わったら頭からもう一度", function()
			local p = newPlan()
			map(p, { inGuild = true })
			local again = map(p, { inGuild = true, ended = M.guild })
			expect(again.track).toBe(M.guild)
			expect(again.fromStart).toBe(true)
		end)
	end)

	describe("D-392 レイドボス・旅の商人", function()
		it(
			"D-392 現れたらその曲を1回、終わったらメインへ（まだ地図にいても繰り返さない）",
			function()
				local p = newPlan()
				map(p)
				local r = map(p, { raid = 5 })
				expect(r.track).toBe(M.raid)
				expect(r.fromStart).toBe(true)
				expect(map(p, { raid = 5 }).track).toBe(M.raid) -- 最後まで
				expect(map(p, { raid = 5, ended = M.raid }).track).toBe(M.main[1])
				expect(map(p, { raid = 5 }).track).toBe(M.main[1])
			end
		)
		it("D-392 商人も同じ。次の時間帯にまた現れたらもう一度流す", function()
			local p = newPlan()
			map(p)
			expect(map(p, { merchant = 3 }).track).toBe(M.merchant)
			map(p, { merchant = 3, ended = M.merchant })
			map(p) -- 去った
			expect(map(p, { merchant = 4 }).track).toBe(M.merchant)
		end)
		it(
			"D-484 鍛冶屋も同じ。現れたら1回、終わったらメインへ。商人と重なったら商人が先",
			function()
				local p = newPlan()
				map(p)
				local s = map(p, { smith = 3 })
				expect(s.track).toBe(M.smith)
				expect(s.fromStart).toBe(true)
				expect(map(p, { smith = 3 }).track).toBe(M.smith) -- 最後まで
				expect(map(p, { smith = 3, ended = M.smith }).track).toBe(M.main[1])
				expect(map(p, { smith = 3 }).track).toBe(M.main[1]) -- まだ地図にいても繰り返さない
				map(p) -- 去った
				expect(map(p, { merchant = 5, smith = 6 }).track).toBe(M.merchant)
				expect(map(p, { merchant = 5, smith = 6, ended = M.merchant }).track).toBe(M.smith)
				map(p, { inGuild = true, smith = 6 })
				expect(map(p, { smith = 6 }).track).toBe(M.main[1]) -- ギルドから戻っても、もう一度は流さない
			end
		)
		it(
			"D-484 商人の曲の途中で商人が去って鍛冶屋が現れたら、すぐ鍛冶屋の曲へ。次がいなければ最後まで",
			function()
				local p = newPlan()
				map(p)
				map(p, { merchant = 3 })
				expect(map(p).track).toBe(M.merchant) -- 去っても、次がいなければ最後まで
				local s = map(p, { smith = 3 })
				expect(s.track).toBe(M.smith)
				expect(s.fromStart).toBe(true)
				expect(map(p, { smith = 3, ended = M.smith }).track).toBe(M.main[1])
			end
		)
		it(
			"D-490 レアダンジョンも同じ。現れたら1回、終わったらメインへ。重なったら最後",
			function()
				local p = newPlan()
				map(p)
				local r = map(p, { rareDungeon = 3 })
				expect(r.track).toBe(M.rareDungeon)
				expect(r.fromStart).toBe(true)
				expect(map(p, { rareDungeon = 3 }).track).toBe(M.rareDungeon) -- 最後まで
				expect(map(p, { rareDungeon = 3, ended = M.rareDungeon }).track).toBe(M.main[1])
				expect(map(p, { rareDungeon = 3 }).track).toBe(M.main[1]) -- まだ地図にあっても繰り返さない
				map(p) -- 去った
				expect(map(p, { smith = 5, rareDungeon = 6 }).track).toBe(M.smith)
				expect(map(p, { rareDungeon = 6 }).track).toBe(M.rareDungeon) -- 鍛冶屋が去れば、待たずに切り替える
			end
		)
		it(
			"D-490 新しいほうが先に去って前の時間帯に戻っても、もう一度は流さない",
			function()
				local p = newPlan()
				map(p)
				map(p, { rareDungeon = 3 })
				map(p, { rareDungeon = 3, ended = M.rareDungeon })
				expect(map(p, { rareDungeon = 4 }).track).toBe(M.rareDungeon)
				map(p, { rareDungeon = 4, ended = M.rareDungeon })
				expect(map(p, { rareDungeon = 3 }).track).toBe(M.main[1])
			end
		)
		it(
			"D-392 商人がまだ地図にいる間は、レイドが現れても商人の曲を最後まで",
			function()
				local p = newPlan()
				map(p)
				map(p, { merchant = 3 })
				expect(map(p, { merchant = 3, raid = 4 }).track).toBe(M.merchant)
				expect(map(p, { merchant = 3, raid = 4, ended = M.merchant }).track).toBe(M.raid)
			end
		)
		it("D-392 両方なら先にレイド、終わったら商人", function()
			local p = newPlan()
			map(p)
			expect(map(p, { raid = 7, merchant = 7 }).track).toBe(M.raid)
			expect(map(p, { raid = 7, merchant = 7, ended = M.raid }).track).toBe(M.merchant)
		end)
		it(
			"D-392 ギルドを開いている間に現れたら、閉じたときにまだ地図にいれば流す",
			function()
				local p = newPlan()
				map(p)
				expect(map(p, { inGuild = true, raid = 2 }).track).toBe(M.guild)
				expect(map(p, { raid = 2 }).track).toBe(M.raid)
			end
		)
		it("D-392 ギルドを開いている間に去ったら流さない", function()
			local p = newPlan()
			map(p)
			map(p, { inGuild = true, merchant = 2 })
			map(p, { inGuild = true })
			expect(map(p).track).toBe(M.main[1])
		end)
		it(
			"D-392 イベントの曲の途中でギルドを開いて戻っても、もう一度は流さない",
			function()
				local p = newPlan()
				map(p)
				map(p, { raid = 9 })
				map(p, { inGuild = true, raid = 9 })
				expect(map(p, { raid = 9 }).track).toBe(M.main[1])
			end
		)
	end)
end
