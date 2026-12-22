--!strict
-- ギルドレベルの廃止（D-325）と、ギルドの分かれ道（D-326 ①）・旅の商人の数量限定の品（D-325 ③）・セーブの移行（v18 → v19）
local Chest = require("../src/core/Chest")
local Formulas = require("../src/core/Formulas")
local Game = require("../src/core/Game")
local ExpandInfo = require("../src/client/guild/ExpandInfo")
local HallInfo = require("../src/client/guild/HallInfo")
local MapEvent = require("../src/core/MapEvent")
local MasterData = require("../src/core/MasterData")
local Merchant = require("../src/core/Merchant")
local Migration = require("../src/core/Migration")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master(Fixtures.ungateEvents) -- 商人・レイドの動きは解放の条件なしで見る
	local K = master.K

	local function exec(s: any, cmd: any, now: number): any
		return Game.execute(s, cmd, { now = now, master = master, online = true })
	end
	local function merchantSlot(): number
		local slot = MapEvent.slotOf(T0, K)
		while MapEvent.eventAt(slot, master).kind ~= "merchant" do
			slot += 1
		end
		return slot
	end
	local function sendToMerchant(s: any, slot: number): any
		local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, MapEvent.startOf(slot, K))
		assert(r.ok, r.error)
		return Merchant.expeditionFor(s, slot)
	end
	local function supplyIndex(goods: { any }, itemId: string): number?
		for i, g in goods do
			if g.supply and g.supply.itemId == itemId then
				return i
			end
		end
		return nil
	end

	describe("D-325 ギルドレベルをなくす", function()
		it(
			"D-325 新しい状態にギルドLvはない。マスターデータに GuildLevels・guildExp* はない",
			function()
				local s = Game.newState(master, 1, T0)
				expect(s.guild).toBe(nil)
				expect(master.raw.GuildLevels).toBe(nil)
				expect(K.guildExpPerFloor).toBe(nil)
			end
		)
		it("D-325 拡張にギルドLvの条件を書くとマスターデータの検証で止まる", function()
			local d = Fixtures.clone(Data)
			d.Expansions[2].steps[1].guildLevel = 10
			local found = false
			for _, i in MasterData.validate(d) do
				if i.level == "error" and string.find(i.path, "guildLevel", 1, true) then
					found = true
				end
			end
			expect(found).toBe(true)
		end)
		it(
			"D-325 セーブの移行（v18 → v19）でギルドLvと集計を消し、買った拡張は残す",
			function()
				local s = Game.newState(master, 1, T0)
				s.version = 18
				s.guild = { level = 37, exp = 12 }
				s.stats.guildExpTotal = 999
				s.stats.ticketsFromGuild = 40
				s.expansions.rosterSize = 24
				Migration.migrate(s, master)
				expect(s.version).toBe(Migration.CURRENT)
				expect(s.guild).toBe(nil)
				expect(s.stats.guildExpTotal).toBe(nil)
				expect(s.stats.ticketsFromGuild).toBe(nil)
				expect(s.expansions.rosterSize).toBe(24)
			end
		)
	end)

	describe("D-325 ③ 旅の商人の数量限定の品", function()
		it(
			"D-325 装備のあとに並ぶ。装備の品ぞろえは変わらず、価格は基準のダンジョンの報酬のゴールドの物差し",
			function()
				local s = Game.newState(master, 1, T0)
				local slot = merchantSlot()
				local goods = Merchant.offers(s, slot, master)
				local seenSupply = false
				for _, g in goods do
					if g.supply then
						seenSupply = true
					else
						expect(seenSupply).toBe(false) -- 装備は先に並ぶ
					end
				end
				-- chance = 1 の行（チケット）は必ず並ぶ
				local row = nil
				for _, r in K.merchantSupplies do
					if r.chance >= 1 then
						row = r
					end
				end
				assert(row, "必ず並ぶ行がない")
				local i = supplyIndex(goods, row.itemId)
				expect(i ~= nil).toBe(true)
				local base = Chest.baseDungeon(s, master)
				expect(goods[i :: number].price).toBe(Formulas.rewardGold(base, row.goldMult, K))
			end
		)
		it(
			"D-325 D-328 在庫が残っているかぎり何度でも買え、売り切れたら買えない。アイテムが増え、ゴールドが減り、倉庫の枠は使わない",
			function()
				local s = Game.newState(master, 1, T0)
				s.gold = 10 ^ 9
				local slot = merchantSlot()
				local e = sendToMerchant(s, slot)
				local goods = Merchant.offers(s, slot, master)
				local i = supplyIndex(goods, "itm_slot_ticket") :: number
				local sup = goods[i].supply
				local times = sup.stock // sup.count
				expect(times >= 2).toBe(true) -- 何度でも買える在庫（D-328）
				local before = s.items.itm_slot_ticket or 0
				local function shownRow(now: number): any
					local q = Game.query.merchant(s, slot, now, master)
					for _, row in q.supplies do
						if row.itemIndex == i then
							return row
						end
					end
					return nil
				end
				expect(shownRow(e.arriveAt).stock).toBe(sup.stock)
				for n = 1, times do
					local r = exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = i }, e.arriveAt + n)
					expect(r.ok).toBe(true)
					expect(r.events[1].itemId).toBe("itm_slot_ticket")
					expect(s.items.itm_slot_ticket).toBe(before + sup.count * n)
					expect(s.gold).toBe(10 ^ 9 - goods[i].price * n)
					expect(shownRow(e.arriveAt + n).stock).toBe(sup.stock - sup.count * n)
				end
				expect(
					exec(s, { type = "BuyFromMerchant", eventSlot = slot, itemIndex = i }, e.arriveAt + times + 1).error
				).toBe("ALREADY_BOUGHT")
				local shown = shownRow(e.arriveAt + times + 1)
				expect(shown.stock).toBe(0)
				expect(shown.bought).toBe(true) -- 売り切れ
				local q = Game.query.merchant(s, slot, e.arriveAt + times + 1, master)
				for _, it2 in q.items do
					expect(it2.baseId ~= nil).toBe(true) -- items は装備だけ
				end
			end
		)
	end)

	describe("D-326 ① ギルドの分かれ道の TIPS と状態の札（HallInfo）", function()
		local base: HallInfo.Facts = {
			emptyParty = false,
			members = 7,
			rosterSize = 8,
			buyable = 0,
			visitorName = "Stargazer Lyra",
			visitorDaysLeft = 6,
			trainingCap = 20,
		}
		local function with(o: any): HallInfo.Facts
			local f = table.clone(base) :: any
			for k, v in o do
				f[k] = v
			end
			return f
		end
		it("D-326 TIPS は 新しいパーティ枠 → 満員 → 買える拡張 → 回り持ち の順", function()
			expect(HallInfo.tip(with({ emptyParty = true, members = 8, buyable = 1 }), 0)).toBe(
				"Your new party needs members. Hire someone!"
			)
			expect(HallInfo.tip(with({ members = 8, buyable = 1 }), 0)).toBe(
				"We're at our hero limit. Upgrades can make room."
			)
			expect(HallInfo.tip(with({ buyable = 2 }), 0)).toBe("An upgrade is ready. Check Upgrades!")
			local seen = {}
			for m = 0, 2 do
				seen[HallInfo.tip(base, m * 60)] = true
			end
			expect(seen["Stargazer Lyra joins more often this week."]).toBe(true)
			expect(seen["Gold can level up anyone, up to Max Lv 20."]).toBe(true)
			expect(seen["First clears of dungeons unlock new upgrades."]).toBe(true)
		end)
		it("D-499 控えがいない間は、パーティの席より多く雇えることを言う", function()
			local s = Game.newState(master, 1, T0)
			local limit = s.expansions.rosterSize
			local f = with({ members = 4, rosterSize = limit, seats = 4 })
			expect(HallInfo.tip(f, 0)).toBe(
				string.format("Hire up to %d heroes! Spares can wait here in the guild.", limit)
			)
			expect(HallInfo.tip(with({ members = 5, rosterSize = limit, seats = 4 }), 0)).toBe(HallInfo.tip(base, 0))
		end)
		it(
			"D-498 最初から10人まで所属でき、前のセーブも10人になる（買った拡張は下げない）",
			function()
				local s = Game.newState(master, 1, T0)
				expect(s.expansions.rosterSize).toBe(10)
				for _, c in { { 8, 10 }, { 12, 12 } } do
					local old = Game.newState(master, 1, T0)
					old.version = 30
					old.expansions.rosterSize = c[1]
					Migration.migrate(old, master)
					expect(old.expansions.rosterSize).toBe(c[2])
					expect(old.version).toBe(Migration.CURRENT)
				end
			end
		)
		it("D-499 拡張のどの種類にも説明がある", function()
			for _, kind in ExpandInfo.UPGRADE_KINDS do
				expect(ExpandInfo.DESC[kind] ~= nil).toBe(true)
			end
		end)
		it("D-326 TIPS は1行・12語まで（D-264）", function()
			for _, f in
				{
					with({ members = 4, rosterSize = 10, seats = 4 }),
					with({ emptyParty = true }),
					with({ members = 8 }),
					with({ buyable = 1 }),
					base,
				}
			do
				for m = 0, 2 do
					local words = 0
					for _ in string.gmatch(HallInfo.tip(f, m * 60), "%S+") do
						words += 1
					end
					expect(words <= 12).toBe(true)
				end
			end
		end)
		it(
			"D-326・D-264 状態の札：在籍（満員は警告）・訪問者の残り日数・練習場の上限に語・買える数と NEW",
			function()
				local st = HallInfo.status(base)
				expect(st.hire[1].text).toBe("Heroes 7 / 8")
				expect(st.hire[1].warn).toBe(false)
				expect(st.hire[2].text).toBe("Visitor 6 days left")
				expect(st.training[1].text).toBe("Up to Lv 20")
				expect(#st.upgrades).toBe(0)
				expect(st.upgradesNew).toBe(false)
				local full = HallInfo.status(with({ members = 8, buyable = 1, visitorDaysLeft = 1 }))
				expect(full.hire[1].warn).toBe(true)
				expect(full.hire[2].text).toBe("Visitor 1 day left")
				expect(full.upgrades[1].text).toBe("1 ready")
				expect(full.upgradesNew).toBe(true)
			end
		)
	end)
end
