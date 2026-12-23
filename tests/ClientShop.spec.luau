--!strict
-- ショップの品の一覧（D-458・D-459）と、有料の抽選の品の確率の表（D-458 ⑤）
local FreeSources = require("../src/client/shop/FreeSources")
local Game = require("../src/core/Game")
local MasterData = require("../src/core/MasterData")
local Data = require("../src/data")
local Odds = require("../src/core/Odds")
local Protocol = require("../src/core/Protocol")
local StoreList = require("../src/client/shop/StoreList")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function viewOf(s: any): any
		return Protocol.view(s, master)
	end
	local function ids(list: { any }): { [string]: any }
		local out = {}
		for _, e in list do
			out[e.id] = e
		end
		return out
	end

	describe("D-458 ショップの品の一覧", function()
		it("D-458 初回限定はまだ買っていないものだけ並べ、通常の値段を添える", function()
			local s = Game.newState(master, 1, T0)
			local list = ids(StoreList.entries(viewOf(s), master, 0, false))
			expect(list.prd_locket_first.regularPrice).toBe(79)
			Game.execute(
				s,
				{ type = "GrantPurchase", productId = "prd_locket_first", purchaseId = "p1" },
				{ now = T0, master = master, online = true }
			)
			list = ids(StoreList.entries(viewOf(s), master, 0, false))
			expect(list.prd_locket_first).toBe(nil)
			expect(list.prd_locket ~= nil).toBe(true)
		end)
		it("D-458 ⑤ 有料の抽選を買えない人には手鏡・チケットの品を並べない", function()
			local s = Game.newState(master, 1, T0)
			local list = ids(StoreList.entries(viewOf(s), master, 0, true))
			expect(list.prd_mirror).toBe(nil)
			expect(list.prd_ticket_first).toBe(nil)
			expect(list.prd_locket_first ~= nil).toBe(true)
			expect(list.prd_training ~= nil).toBe(true)
			expect(StoreList.offerFor("itm_slot_ticket", viewOf(s), master, 0, true)).toBe(nil)
		end)
		it("D-458 足りない瞬間の入口は初回限定を先に、買ったあとは通常の品", function()
			local s = Game.newState(master, 1, T0)
			expect((StoreList.offerFor("itm_potion_appearance_keep", viewOf(s), master, 0, false) :: any).id).toBe(
				"prd_locket_first"
			)
			Game.execute(
				s,
				{ type = "GrantPurchase", productId = "prd_locket_first", purchaseId = "p1" },
				{ now = T0, master = master, online = true }
			)
			expect((StoreList.offerFor("itm_potion_appearance_keep", viewOf(s), master, 0, false) :: any).id).toBe(
				"prd_locket"
			)
		end)
		it(
			"D-458 VIP を持っていて今日まだ受け取っていなければ vipReady。Roblox の商品がなければ買えない",
			function()
				local s = Game.newState(master, 1, T0)
				Game.execute(
					s,
					{ type = "SetPass", passId = "pass_vip", owned = true },
					{ now = T0, master = master, online = true }
				)
				local vip = ids(StoreList.entries(viewOf(s), master, 5, false)).pass_vip
				expect(vip.owned).toBe(true)
				expect(vip.vipReady).toBe(true)
				expect(vip.ready).toBe(master.passes.pass_vip.robloxId > 0)
			end
		)
	end)

	describe("D-513 無料の入手先（FreeSources）と広告のお礼の品", function()
		local function sources(itemId: string, change: ((any) -> ())?): { [string]: any }
			local s = Game.newState(master, 1, T0)
			if change then
				change(s)
			end
			local out = {}
			for _, x in FreeSources.of(itemId, viewOf(s), Game.query.quests(s, master), master) do
				out[x.kind] = x
			end
			return out
		end
		it(
			"D-329・D-434 ロケットはウィークリーと初回踏破、手鏡はデイリーとプレイ時間30分も",
			function()
				local l = sources("itm_potion_appearance_keep")
				expect(l.weekly ~= nil and l.firstClear ~= nil).toBe(true)
				expect(l.daily).toBe(nil)
				expect(l.playtime).toBe(nil)
				local m = sources("itm_potion_appearance_change")
				expect(m.daily ~= nil and m.weekly ~= nil).toBe(true)
				expect(m.playtime.minutes).toBe(30)
				expect(sources("itm_slot_ticket").merchant ~= nil).toBe(true)
			end
		)
		it("D-513 もう済んだ道は left が false", function()
			local x = sources("itm_potion_appearance_change", function(s)
				s.quests.daily.bonusClaimed = true
				for _, d in Data.Dungeons do
					s.clearedDungeons[d.id] = true
				end
			end)
			expect(x.daily.left).toBe(false)
			expect(x.firstClear.left).toBe(false)
			expect(x.weekly.left).toBe(true)
		end)
		it(
			"D-512 ロケット1個の品は Roblox の商品ができてから並び、足りないときの入口は3個のまま",
			function()
				local d = Fixtures.clone(Data)
				d.Products.ad.robloxId = 0
				local s = Game.newState(master, 1, T0)
				expect(ids(StoreList.entries(viewOf(s), MasterData.load(d), 0, false)).prd_locket_one).toBe(nil)
				d.Products.ad.robloxId = 1
				local m = MasterData.load(d)
				expect(ids(StoreList.entries(viewOf(s), m, 0, false)).prd_locket_one.count).toBe(1)
				expect((StoreList.regularFor("itm_potion_appearance_keep", viewOf(s), m, 0, false) :: any).id).toBe(
					"prd_locket"
				)
			end
		)
	end)

	describe("D-458 本番と開発版のエクスペリエンス（2026-12-21 本番を分けた）", function()
		it(
			"D-458 本番の宇宙では商品・パスの番号を本番のもの（robloxIdProd）にし、ほかの宇宙ではそのまま",
			function()
				local U = Data.Products.universes
				local prod = MasterData.load(MasterData.forUniverse(Data, U.prod))
				for _, row in Data.Products.products do
					expect(prod.products[row.id].robloxId).toBe(row.robloxIdProd)
					expect(row.robloxIdProd > 0).toBe(true) -- 本番でも全部買える（2026-12-21 に作った）
					expect(row.robloxIdProd ~= row.robloxId).toBe(true)
				end
				for _, row in Data.Products.passes do
					expect(prod.passes[row.id].robloxId).toBe(row.robloxIdProd)
					expect(row.robloxIdProd > 0).toBe(true) -- 本番でも全部買える（2026-12-21 に作った）
					expect(row.robloxIdProd ~= row.robloxId).toBe(true)
				end
				local ad = Data.Products.ad -- 広告のお礼の品（ロケット1個）
				expect(prod.shop.ad.robloxId).toBe(ad.robloxIdProd)
				expect(prod.products[ad.id].robloxId).toBe(ad.robloxIdProd)
				expect(ad.robloxIdProd > 0 and ad.robloxIdProd ~= ad.robloxId).toBe(true)
				for _, gameId in { U.dev, 0 } do
					expect(MasterData.forUniverse(Data, gameId)).toBe(Data)
				end
				-- 元のデータは書き換えない
				expect(Data.Products.products[1].robloxId > 0).toBe(true)
			end
		)
	end)

	describe("D-458 ⑤ 確率の表", function()
		it("D-458 ⑤ 顔のタイプの確率は合計 100%", function()
			local sum = 0
			for _, w in Odds.mirror(K) do
				sum += w.chance
			end
			expect(math.abs(sum - 1) < 1e-9).toBe(true)
		end)
		it(
			"D-458 ⑤ 雇用の Great・Amazing の確率は線の説明どおり（約12.2%・約1.8%：D-404）",
			function()
				local h = Odds.hire(K)
				expect(math.abs(h.great - 0.122) < 0.005).toBe(true)
				expect(math.abs(h.amazing - 0.018) < 0.003).toBe(true)
				expect(h.stats[1].each).toBe(1 / 40)
			end
		)
		it(
			"D-458 ⑤ 転生のボーナスの確率は回数が進むほど上限に届きにくい（偏りが強くなる）",
			function()
				local rows = Odds.rebirth(K)
				for _, r in rows do
					expect(r.chances[1] > r.chances[2]).toBe(true)
					expect(r.chances[2] > r.chances[3]).toBe(true)
				end
				expect(math.abs(Odds.rebirthAtLeast(0, 1, K) - 1) < 1e-9).toBe(true)
			end
		)
	end)
end
