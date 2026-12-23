--!strict
-- Robux の購入（D-458）：購入の付与と二度渡さない記録、初回限定、ゲームパス（速度2倍・VIP）、
-- トレーニングチケット、通信（サーバー専用の命令・送らない記録）、セーブの移行
local Calendar = require("../src/core/Calendar")
local Game = require("../src/core/Game")
local MapEvent = require("../src/core/MapEvent")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Protocol = require("../src/core/Protocol")
local Shop = require("../src/core/Shop")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC
local LOCKET = "itm_potion_appearance_keep"
local MIRROR = "itm_potion_appearance_change"
local TICKET = "itm_slot_ticket"
local TRAIN = "itm_training_ticket"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local K = master.K

	local function ctx(now: number?): any
		return { now = now or T0, master = master, online = true }
	end
	local function exec(s: any, cmd: any, now: number?): any
		return Game.execute(s, cmd, ctx(now))
	end
	local function newState(seed: number?): any
		return Game.newState(master, seed or 1, T0)
	end
	local function grant(s: any, productId: string, purchaseId: string): any
		return exec(s, { type = "GrantPurchase", productId = productId, purchaseId = purchaseId })
	end
	local function errorsOf(m: (any) -> ()): string
		local d = Fixtures.clone(Data)
		m(d)
		local lines = {}
		for _, i in MasterData.validate(d) do
			if i.level == "error" then
				table.insert(lines, i.path .. " " .. i.message)
			end
		end
		return table.concat(lines, "\n")
	end

	describe(
		"広告を見たお礼（ロケット1個。持っている数が0のときだけ・1日1回）",
		function()
			-- Roblox の番号によらず確かめるため、番号を決めた表を使う
			local function adMaster(): any
				local d = Fixtures.clone(Data)
				d.Products.ad.robloxId = 1
				return MasterData.load(d)
			end
			local function adGrant(s: any, m: any, id: string, now: number): any
				return Game.execute(
					s,
					{ type = "GrantPurchase", productId = "prd_locket_one", purchaseId = id, ad = true },
					{ now = now, master = m, online = true }
				)
			end
			it("D-512 広告：Roblox の商品がない間は見られない", function()
				local d = Fixtures.clone(Data)
				d.Products.ad.robloxId = 0
				expect(Shop.adReady(newState(), T0, MasterData.load(d))).toBe(false)
			end)
			it(
				"D-512 広告：0個のときだけ見られ、見たらその日はもう見られない。次の日はまた見られる",
				function()
					local m, s = adMaster(), newState()
					s.items[LOCKET] = 1
					expect(Shop.adReady(s, T0, m)).toBe(false)
					s.items[LOCKET] = 0
					expect(Shop.adReady(s, T0, m)).toBe(true)
					local r = adGrant(s, m, "ad1", T0)
					expect(r.ok).toBe(true)
					expect(r.events[1].type).toBe("AdRewarded")
					expect(s.items[LOCKET]).toBe(1)
					s.items[LOCKET] = 0
					expect(Shop.adReady(s, T0 + 60, m)).toBe(false)
					expect(Shop.adReady(s, Calendar.nextDayStart(T0), m)).toBe(true)
				end
			)
			it(
				"D-512 広告：Robux を払った記録にはしない。同じ受け取りは二度渡さない",
				function()
					local m, s = adMaster(), newState()
					adGrant(s, m, "ad1", T0)
					expect(s.stats.robuxSpent or 0).toBe(0)
					expect(s.stats.purchases or 0).toBe(0)
					expect(adGrant(s, m, "ad1", T0).error).toBe("ALREADY_GRANTED")
					expect(s.items[LOCKET]).toBe(1)
				end
			)
			it("D-512 広告：同じ品を Robux で買っても、今日の広告の分は減らない", function()
				local m, s = adMaster(), newState()
				Game.execute(
					s,
					{ type = "GrantPurchase", productId = "prd_locket_one", purchaseId = "p1" },
					{ now = T0, master = m, online = true }
				)
				expect(s.stats.purchases).toBe(1)
				s.items[LOCKET] = 0
				expect(Shop.adReady(s, T0, m)).toBe(true)
			end)
			it("D-512 広告：抽選に使う品（手鏡・チケット）はお礼にできない", function()
				local e = errorsOf(function(d)
					d.Products.ad.items = { [MIRROR] = 3 }
				end)
				expect(string.find(e, "Products.ad.items", 1, true) ~= nil).toBe(true)
			end)
			it("D-512 広告：端末は渡す命令を送れない", function()
				expect((Protocol.validateCommand({ type = "GrantPurchase", productId = "prd_locket_one", ad = true }))).toBe(
					false
				)
			end)
		end
	)

	describe("D-458 品と値段", function()
		it("D-458 初回限定・通常の品・ゲームパスの値段と中身が決定のとおり", function()
			local want = {
				prd_locket_first = { 9, LOCKET, 3 },
				prd_ticket_first = { 9, TICKET, 100 },
				prd_mirror_first = { 9, MIRROR, 10 },
				prd_locket = { 79, LOCKET, 3 },
				prd_mirror = { 59, MIRROR, 10 },
				prd_ticket = { 59, TICKET, 100 },
				prd_training = { 30, TRAIN, 10 },
			}
			for id, w in want do
				local p = master.products[id]
				expect(p ~= nil).toBe(true)
				expect(p.price).toBe(w[1])
				expect(p.items[w[2]]).toBe(w[3])
			end
			expect(master.passes.pass_speed2x.price).toBe(79)
			expect(master.passes.pass_vip.price).toBe(249)
			expect(master.passes.pass_vip.effects.speed2x).toBe(true)
			expect(master.shop.vipDaily[LOCKET]).toBe(1)
			expect(master.shop.vipDaily[MIRROR]).toBe(3)
			expect(master.shop.vipDaily[TICKET]).toBe(20)
			expect(master.shop.vipDaily[TRAIN]).toBe(20)
		end)
		it(
			"D-458 ⑤ 手鏡・チケットの品は抽選の印（random）、ロケット・トレーニングは付かない",
			function()
				for _, p in master.raw.Products.products do
					local random = p.items[MIRROR] ~= nil or p.items[TICKET] ~= nil
					expect(p.random == true).toBe(random)
				end
			end
		)
		it("D-458 商品の表の誤りはマスターデータの検証で止まる", function()
			expect(string.find(
				errorsOf(function(d)
					d.Products.products[1].items = { itm_nothing = 1 }
				end),
				"Products.products[1].items",
				1,
				true
			) ~= nil).toBe(true)
			expect(string.find(
				errorsOf(function(d)
					d.Products.products[1].regularId = "prd_none"
				end),
				"regularId",
				1,
				true
			) ~= nil).toBe(true)
			expect(string.find(
				errorsOf(function(d)
					d.Products.passes[1].effects = { fly = true }
				end),
				"effects.fly",
				1,
				true
			) ~= nil).toBe(true)
		end)
	end)

	describe("D-458 購入の付与", function()
		it("D-458 買った物が入り、同じ購入の番号は二度渡さない", function()
			local s = newState()
			local r = grant(s, "prd_locket", "p-1")
			expect(r.ok).toBe(true)
			expect(r.events[1].type).toBe("PurchaseGranted")
			expect(s.items[LOCKET]).toBe(3)
			local again = grant(s, "prd_locket", "p-1")
			expect(again.ok).toBe(false)
			expect(again.error).toBe("ALREADY_GRANTED")
			expect(s.items[LOCKET]).toBe(3)
			expect(grant(s, "prd_locket", "p-2").ok).toBe(true)
			expect(s.items[LOCKET]).toBe(6)
		end)
		it("D-458 初回限定は買ったら記録する（画面はもう勧めない）", function()
			local s = newState()
			expect(Shop.boughtFirstTime(s, "prd_locket_first")).toBe(false)
			expect(grant(s, "prd_locket_first", "p-1").ok).toBe(true)
			expect(Shop.boughtFirstTime(s, "prd_locket_first")).toBe(true)
			expect(s.items[LOCKET]).toBe(3)
		end)
		it("D-458 ない商品・空の購入の番号は渡さない", function()
			local s = newState()
			expect(grant(s, "prd_none", "p-1").error).toBe("PRODUCT_NOT_FOUND")
			expect(grant(s, "prd_locket", "").error).toBe("INVALID_PURCHASE")
		end)
		it("D-458 覚える購入の番号は receiptMemory まで（古い順に忘れる）", function()
			local s = newState()
			local n = master.shop.receiptMemory
			for i = 1, n + 5 do
				expect(grant(s, "prd_training", "p-" .. i).ok).toBe(true)
			end
			expect(#s.shop.receiptOrder).toBe(n)
			expect(s.shop.receipts["p-1"]).toBe(nil)
			expect(s.shop.receipts["p-" .. (n + 5)]).toBe(true)
			expect(s.items[TRAIN]).toBe(10 * (n + 5))
		end)
	end)

	describe("D-458 ゲームパス", function()
		it("D-458 ⑥ 速度2倍はダンジョンへの片道を travelMult 倍にする", function()
			local a, b = newState(3), newState(3)
			expect(exec(b, { type = "SetPass", passId = "pass_speed2x", owned = true }).ok).toBe(true)
			expect(exec(a, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }).ok).toBe(true)
			expect(exec(b, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" }).ok).toBe(true)
			local ta = Game.query.expeditionOf(a, 1).log.travelSeconds
			local tb = Game.query.expeditionOf(b, 1).log.travelSeconds
			expect(math.abs(tb - ta * master.shop.travelMult) < 1e-6).toBe(true)
		end)
		it("D-458 ⑥ VIP にも速度2倍が入っている", function()
			local s = newState()
			exec(s, { type = "SetPass", passId = "pass_vip", owned = true })
			expect(Shop.travelMult(s, master)).toBe(master.shop.travelMult)
		end)
		it(
			"D-458 ⑥ 速度2倍はマップイベント（レアダンジョン）の移動には効かない",
			function()
				local slot = MapEvent.slotOf(T0, K)
				while MapEvent.eventAt(slot, master).kind ~= "rareDungeon" do
					slot += 1
				end
				local at = MapEvent.startOf(slot, K)
				local a, b = newState(5), newState(5)
				exec(b, { type = "SetPass", passId = "pass_speed2x", owned = true }, at)
				expect(exec(a, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
				expect(exec(b, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, at).ok).toBe(true)
				expect(Game.query.expeditionOf(b, 1).log.travelSeconds).toBe(
					Game.query.expeditionOf(a, 1).log.travelSeconds
				)
			end
		)
		it(
			"D-458 パスを手放した（持っていない）と書けば効かなくなる。ないパスは PASS_NOT_FOUND",
			function()
				local s = newState()
				exec(s, { type = "SetPass", passId = "pass_speed2x", owned = true })
				exec(s, { type = "SetPass", passId = "pass_speed2x", owned = false })
				expect(Shop.travelMult(s, master)).toBe(nil)
				expect(exec(s, { type = "SetPass", passId = "pass_none", owned = true }).error).toBe("PASS_NOT_FOUND")
			end
		)
		it("D-458 ① VIP の毎日の受け取りは1日1回。VIP でなければ受け取れない", function()
			local s = newState()
			expect(exec(s, { type = "ClaimVip" }).error).toBe("NOT_VIP")
			exec(s, { type = "SetPass", passId = "pass_vip", owned = true })
			expect(Shop.vipReady(s, T0, master)).toBe(true)
			local r = exec(s, { type = "ClaimVip" })
			expect(r.ok).toBe(true)
			for id, n in master.shop.vipDaily do
				expect(s.items[id]).toBe(n)
			end
			expect(Shop.vipReady(s, T0 + 60, master)).toBe(false)
			expect(exec(s, { type = "ClaimVip" }, T0 + 60).error).toBe("ALREADY_CLAIMED")
			local tomorrow = Calendar.nextDayStart(T0)
			expect(exec(s, { type = "ClaimVip" }, tomorrow).ok).toBe(true)
			expect(s.items[LOCKET]).toBe(2 * master.shop.vipDaily[LOCKET])
		end)
	end)

	describe("D-458 ④ トレーニングチケット", function()
		it("D-458 ④ チケットで行うとゴールドを使わず、1回に1枚使う", function()
			local s = newState()
			local uid = s.parties[1].slots[1]
			s.items[TRAIN] = 2
			local gold = s.gold
			local r = exec(s, { type = "Train", adventurerUid = uid, sessions = 5, useTicket = true })
			expect(r.ok).toBe(true)
			expect(r.events[1].sessions).toBe(2)
			expect(r.events[1].tickets).toBe(2)
			expect(s.gold).toBe(gold)
			expect(s.items[TRAIN]).toBe(0)
			expect(exec(s, { type = "Train", adventurerUid = uid, sessions = 1, useTicket = true }).error).toBe(
				"NO_TRAINING_TICKET"
			)
		end)
	end)

	describe("D-458 勧めの窓", function()
		it("D-458 勧めの窓は最初の接続では出さず、1日1回まで", function()
			local s = newState()
			s.loginTimes = { 100 }
			expect(Shop.offerAllowed(s, T0)).toBe(false)
			expect(exec(s, { type = "MarkOffer" }).error).toBe("NOT_DUE")
			expect(Protocol.view(s, master).returning).toBe(false)
			table.insert(s.loginTimes, 200)
			expect(Protocol.view(s, master).returning).toBe(true)
			expect(Shop.offerAllowed(s, T0)).toBe(true)
			expect(exec(s, { type = "MarkOffer" }).ok).toBe(true)
			expect(Shop.offerAllowed(s, T0 + 60)).toBe(false)
			expect(exec(s, { type = "MarkOffer" }, T0 + 60).error).toBe("NOT_DUE")
			expect(Shop.offerAllowed(s, Calendar.nextDayStart(T0))).toBe(true)
		end)
	end)

	describe("D-458 通信とセーブ", function()
		it(
			"D-458 購入の付与・パスの記録はクライアントから受け付けない。VIP の受け取りは受け付ける",
			function()
				expect(
					(Protocol.validateCommand({ type = "GrantPurchase", productId = "prd_locket", purchaseId = "x" }))
				).toBe(false)
				expect((Protocol.validateCommand({ type = "SetPass", passId = "pass_vip", owned = true }))).toBe(false)
				expect((Protocol.validateCommand({ type = "ClaimVip" }))).toBe(true)
				expect(
					(Protocol.validateCommand({ type = "Train", adventurerUid = "a1", sessions = 1, useTicket = true }))
				).toBe(true)
			end
		)
		it(
			"D-458 受け取り済みの購入の番号はクライアントに送らない。最初の転生かは送る",
			function()
				local s = newState()
				grant(s, "prd_locket_first", "p-1")
				local v = Protocol.view(s, master)
				expect(v.shop.receipts).toBe(nil)
				expect(v.shop.receiptOrder).toBe(nil)
				expect(v.shop.firstTime.prd_locket_first).toBe(true)
				expect(v.firstRebirth).toBe(true)
			end
		)
		it("D-458 Migration v26 → v27：購入の記録を足す", function()
			local s = newState()
			s.shop = nil
			s.version = 26
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(type(s.shop.receipts)).toBe("table")
			expect(grant(s, "prd_locket", "p-1").ok).toBe(true)
		end)
	end)
end
