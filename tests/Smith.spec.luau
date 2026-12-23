--!strict
-- トレーニング場7段階（D-483）、伝説の鍛冶屋（D-484・D-485）、強化石（D-486）、線の平均（D-487）
local AutoSell = require("../src/core/AutoSell")
local Power = require("../src/core/Power")
local CommandText = require("../src/core/CommandText")
local Game = require("../src/core/Game")
local Inventory = require("../src/core/Inventory")
local MapEvent = require("../src/core/MapEvent")
local MasterData = require("../src/core/MasterData")
local Merchant = require("../src/core/Merchant")
local Protocol = require("../src/core/Protocol")
local Raid = require("../src/core/Raid")
local Rng = require("../src/core/Rng")
local Smith = require("../src/core/Smith")
local Training = require("../src/core/Training")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC
local STONE = "itm_forge_stone"
local GATE = "dng_demon_gate"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master(function(d)
		d.Constants.smithOpen = true
	end)
	local K = master.K
	local S = K.smith

	local function ctx(now: number, m: any?): any
		return { now = now, master = m or master, online = true }
	end
	local function exec(s: any, cmd: any, now: number): any
		return Game.execute(s, cmd, ctx(now))
	end
	local function eventsOf(events: { any }, typ: string): { any }
		local out = {}
		for _, e in events do
			if e.type == typ then
				table.insert(out, e)
			end
		end
		return out
	end
	-- 魔界の門を踏破して、鍛冶屋を解放した状態
	local function opened(seed: number?): any
		local s = Game.newState(master, seed or 1, T0)
		for _, d in master.dungeonList do
			s.clearedDungeons[d.id] = true
			if d.id == GATE then
				break
			end
		end
		Game.advance(s, ctx(T0))
		return s
	end
	local slot0 = MapEvent.slotOf(T0, K)
	local function startOf(slot: number): number
		return MapEvent.startOf(slot, K)
	end
	-- 鍛冶屋にパーティ1が着いた状態。着いた時刻を返す
	local function atSmith(seed: number?): (any, any)
		local s = opened(seed)
		local r = exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot0 + 1 }, startOf(slot0 + 1))
		assert(r.ok, r.error)
		return s, Smith.expeditionFor(s, slot0 + 1)
	end
	local function newItem(s: any, rarity: number, grade: number): any
		return Inventory.newEquipment(
			s,
			{ baseId = master.raw.EquipmentBases[1].id, rarity = rarity, grade = grade, itemLevel = 1 }
		)
	end
	-- 決まった値だけを返す乱数
	local function fixed(u: number): () -> Rng.Rng
		return function()
			return ({
				float = function()
					return u
				end,
			} :: any) :: Rng.Rng
		end
	end

	describe("D-483 トレーニング場", function()
		it("D-483 7段階で、上限は 10・20・30・40・50・65・80", function()
			local caps = {}
			for i, f in K.trainingFacility do
				caps[i] = f.levelCap
			end
			expect(caps).toEqual({ 10, 20, 30, 40, 50, 65, 80 })
			local s = Game.newState(master, 1, T0)
			s.expansions.trainingLevel = 7
			expect(Training.levelCap({ levelCap = 100 }, s, master)).toBe(80)
			expect(Training.levelCap({ levelCap = 70 }, s, master)).toBe(70)
		end)
		it("D-483 6段目は鋼鉄の要塞・深層、7段目は竜の巣・深層の踏破で開く", function()
			local s = Game.newState(master, 1, T0)
			s.expansions.trainingLevel = 5
			s.gold = 200000000
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_training" }, T0).ok).toBe(false)
			s.clearedDungeons.dng_deep_iron_fortress = true
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_training" }, T0).ok).toBe(true)
			expect(s.gold).toBe(150000000)
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_training" }, T0).ok).toBe(false)
			s.clearedDungeons.dng_deep_dragon_nest = true
			expect(exec(s, { type = "BuyExpansion", expansionId = "exp_training" }, T0).ok).toBe(true)
			expect(s.gold).toBe(50000000)
			expect(s.expansions.trainingLevel).toBe(7)
		end)
	end)

	describe("D-484 解放と出方", function()
		it("D-484 魔界の門の踏破で1回だけ解放し、強化石を5個渡す", function()
			local s = Game.newState(master, 1, T0)
			expect(#eventsOf(Game.advance(s, ctx(T0)), "SmithUnlocked")).toBe(0)
			expect(s.smith).toBe(nil)
			s.clearedDungeons[GATE] = true
			expect(#eventsOf(Game.advance(s, ctx(T0 + 1)), "SmithUnlocked")).toBe(1)
			expect(s.items[STONE]).toBe(5)
			expect(#eventsOf(Game.advance(s, ctx(T0 + 2)), "SmithUnlocked")).toBe(0)
			expect(s.items[STONE]).toBe(5)
		end)
		it("D-484 smithOpen が false の間は解放されず、強化石も並ばない", function()
			local shipped = Fixtures.master(function(d)
				d.Constants.smithOpen = false
			end)
			local s = Game.newState(shipped, 1, T0)
			s.clearedDungeons[GATE] = true
			Game.advance(s, ctx(T0, shipped))
			expect(s.smith).toBe(nil)
			expect(s.items[STONE] or 0).toBe(0)
			for slot = slot0, slot0 + 100 do
				expect(MapEvent.eventAt(slot, shipped, s).kind ~= "smith").toBe(true)
				for _, g in Merchant.offers(s, slot, shipped) do
					expect(g.supply == nil or g.supply.itemId ~= STONE).toBe(true)
				end
			end
		end)
		it(
			"D-484 管理者が出した鍛冶屋（D-306）は、公開前・解放前でも送って打てて、解放の扱いにはならない",
			function()
				local shipped = Fixtures.master(function(d)
					d.Constants.smithOpen = false
				end)
				local s = Game.newState(shipped, 1, T0)
				local item = newItem(s, 1, 0)
				local now = T0 + 10
				for visit = 1, 2 do -- 帰ってきたあと、もう一度出して送れる
					expect(MapEvent.force(s, "mev_smith", now, shipped).kind).toBe("smith")
					s.gold, s.items[STONE] = 1000000, 20
					local slot = s.forcedEvent.eventSlot
					local c = ctx(now, shipped)
					expect(Game.execute(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot }, c).ok).toBe(
						true
					)
					local e: any = Smith.expeditionFor(s, slot)
					Game.advance(s, ctx(e.arriveAt, shipped))
					expect(Smith.presence(s, e.arriveAt, shipped)[1].phase).toBe("here")
					for _ = 1, S.forgesPerVisit do
						item.grade = 0
						local cmd = { type = "Forge", partyIndex = 1, equipmentUid = item.uid }
						expect(Game.execute(s, cmd, ctx(e.arriveAt, shipped)).ok).toBe(true)
					end
					expect(s.items[STONE]).toBe(20 - S.forgesPerVisit)
					Game.advance(s, ctx(e.returnAt, shipped))
					expect(#s.expeditions).toBe(0)
					expect(s.smith).toBe(nil)
					now = e.returnAt + visit
				end
			end
		)
		it("D-306 解放した人にも、同じ時間帯に出し直してもう一度送れる", function()
			local s, e = atSmith()
			Game.execute(s, { type = "LeaveSmith", partyIndex = 1 }, ctx(e.arriveAt))
			Game.advance(s, ctx(e.arriveAt))
			s.expeditions = {}
			expect(Smith.sent(s, e.eventSlot)).toBe(true)
			MapEvent.force(s, "mev_smith", startOf(e.eventSlot) + 1, master)
			expect(Smith.sent(s, e.eventSlot)).toBe(false)
			expect(s.smith.eventSlot ~= nil).toBe(true)
		end)
		it(
			"D-484 解放した時間帯は替えず、次の時間帯に必ず出し、送るまで3つごとに出す",
			function()
				local s = opened()
				expect(MapEvent.eventAt(slot0, master, s).kind ~= "smith").toBe(true)
				for i = 0, 5 do
					expect(MapEvent.eventAt(slot0 + 1 + i * 3, master, s).kind).toBe("smith")
				end
				-- 解放していない人・全員共通の抽選は変わらない
				expect(MapEvent.eventAt(slot0 + 1, master).kind ~= "smith").toBe(true)
			end
		)
		it("D-484 一度送った後は約1/9。ほかの時間帯の種類と場所は変えない", function()
			local s = opened()
			s.smith.eventSlot = slot0 + 1
			expect(MapEvent.eventAt(slot0 + 1, master, s).kind).toBe("smith")
			local plain = Game.newState(master, 1, T0)
			plain.clearedDungeons = s.clearedDungeons
			local n = 0
			for slot = slot0 + 2, slot0 + 9001 do
				local a, b = MapEvent.eventAt(slot, master, s), MapEvent.eventAt(slot, master, plain)
				expect(a.placeId).toBe(b.placeId)
				if a.kind == "smith" then
					n += 1
				else
					expect(a.kind).toBe(b.kind)
				end
			end
			expect(n > 850 and n < 1150).toBe(true)
		end)
		it("D-484 1つの鍛冶屋に1パーティ。着くまで・帰った後は鍛冶ができない", function()
			local s, e = atSmith()
			local item = newItem(s, 1, 0)
			s.gold = 10000000
			local cmd = { type = "Forge", partyIndex = 1, equipmentUid = item.uid }
			expect(exec(s, cmd, e.arriveAt - 1).error).toBe("SMITH_NOT_ARRIVED")
			expect(exec(s, { type = "Forge", partyIndex = 1, equipmentUid = "eq_none" }, e.arriveAt).error).toBe(
				"ITEM_NOT_FOUND"
			)
			expect(exec(s, { type = "LeaveMerchant", partyIndex = 1 }, e.arriveAt).ok).toBe(false)
			expect(exec(s, { type = "LeaveSmith", partyIndex = 1 }, e.arriveAt).ok).toBe(true)
			expect(exec(s, cmd, e.arriveAt).error).toBe("SMITH_NO_PARTY")
			expect(#eventsOf(Game.advance(s, ctx(e.returnAt)), "SmithReturned")).toBe(1)
			expect(
				exec(s, { type = "DispatchEvent", partyIndex = 1, eventSlot = slot0 + 1 }, startOf(slot0 + 1) + 1).error
			).toBe("EVENT_ALREADY_JOINED")
		end)
		it("D-484 5回行うと去り、パーティは帰り始める", function()
			local s, e = atSmith()
			s.gold = 100000000
			s.items[STONE] = 20
			for i = 1, 5 do
				local r =
					exec(s, { type = "Forge", partyIndex = 1, equipmentUid = newItem(s, 1, 0).uid }, e.arriveAt + i)
				expect(r.ok).toBe(true)
				expect(eventsOf(r.events, "Forged")[1].left).toBe(5 - i)
			end
			expect((Smith.expeditionFor(s, slot0 + 1) :: any).leaveAt).toBe(e.arriveAt + 5)
			expect(#Smith.presence(s, e.arriveAt + 5, master)).toBe(0)
			local r = exec(s, { type = "Forge", partyIndex = 1, equipmentUid = newItem(s, 1, 0).uid }, e.arriveAt + 6)
			expect(r.error).toBe("SMITH_NO_PARTY")
			expect(s.items[STONE]).toBe(15)
		end)
		it("D-484 ログアウトしたら帰り始める", function()
			local s, e = atSmith()
			s.lastAdvancedAt = e.arriveAt + 10
			s.lastSavedAt = e.arriveAt + 10
			local evs = Game.advance(s, { now = e.arriveAt + 5000, master = master, online = false } :: any)
			expect(#eventsOf(evs, "SmithReturned")).toBe(1)
			expect(eventsOf(evs, "SmithReturned")[1].at).toBe(e.arriveAt + 10 + e.log.travelSeconds)
		end)
	end)

	describe("D-485 鍛冶", function()
		it(
			"D-485 費用はレアリティとグレードで決まり、アイテムレベルは関係ない",
			function()
				expect(Smith.quote({ rarity = 1, grade = 0, itemLevel = 1 }, master).gold).toBe(2000)
				expect(Smith.quote({ rarity = 5, grade = 3, itemLevel = 9 }, master).gold).toBe(180000)
				expect(Smith.quote({ rarity = 8, grade = 5, itemLevel = 1 }, master).gold).toBe(12000000)
				expect(Smith.quote({ rarity = 8, grade = 5, itemLevel = 16 }, master).gold).toBe(12000000)
				expect(Smith.quote({ rarity = 1, grade = 6, itemLevel = 1 }, master)).toBe(nil)
			end
		)
		it(
			"D-485 大失敗 −1・大成功 +2・成功 +1・失敗はそのまま。どれも費用と石は減る",
			function()
				local s = opened()
				-- +2 → +3：大失敗 4%・大成功 6%・成功 50%
				for _, c in
					{ { 0.039, "down", 1 }, { 0.041, "great", 4 }, { 0.101, "success", 3 }, { 0.601, "fail", 2 } }
				do
					local item = newItem(s, 1, 2)
					s.gold, s.items[STONE] = 10000, 3
					local err, r = Smith.forge(s, item, fixed(c[1] :: number), master)
					expect(err).toBe(nil)
					expect(r.result).toBe(c[2])
					expect(item.grade).toBe(c[3])
					expect(s.gold).toBe(6000)
					expect(s.items[STONE]).toBe(2)
				end
			end
		)
		it("D-485 上のグレードほど成功しにくく、+6 を超えない", function()
			for g = 2, 6 do
				expect(S.odds[g].success < S.odds[g - 1].success).toBe(true)
				expect(S.odds[g].down > S.odds[g - 1].down).toBe(true)
			end
			local s = opened()
			s.gold, s.items[STONE] = 1000000, 9
			local item = newItem(s, 1, 4)
			Smith.forge(s, item, fixed(0.081), master) -- 大成功で +6
			expect(item.grade).toBe(6)
			expect((Smith.forge(s, item, fixed(0.5), master))).toBe("GRADE_MAX")
		end)
		it("D-485 石・ゴールドが足りなければ何も減らない", function()
			local s = opened()
			local item = newItem(s, 1, 0)
			s.gold, s.items[STONE] = 1999, 1
			expect((Smith.forge(s, item, fixed(0.5), master))).toBe("NOT_ENOUGH_GOLD")
			s.gold, s.items[STONE] = 2000, 0
			expect((Smith.forge(s, item, fixed(0.5), master))).toBe("NOT_ENOUGH_STONES")
			expect(s.gold).toBe(2000)
			expect(item.grade).toBe(0)
		end)
		it("D-485 固定シードの割合が表と合う", function()
			local s = opened()
			local rng = Rng.new(7)
			local n = { success = 0, great = 0, down = 0, fail = 0 } :: { [string]: number }
			s.gold, s.items[STONE] = 1e12, 20000
			for _ = 1, 20000 do
				local _, r = Smith.forge(s, { rarity = 1, grade = 3 }, function()
					return rng
				end, master)
				n[r.result] += 1
			end
			expect(n.success / 20000).toBeCloseTo(0.35, 0.02)
			expect(n.great / 20000).toBeCloseTo(0.05, 0.01)
			expect(n.down / 20000).toBeCloseTo(0.06, 0.01)
		end)
		it("D-485 マスターデータの検証：確率の合計・数・抽選の表に入れない", function()
			local function errors(m: (any) -> ()): string
				local d = Fixtures.clone(Data)
				m(d)
				local out = {}
				for _, i in MasterData.validate(d) do
					if i.level == "error" then
						table.insert(out, i.path)
					end
				end
				return table.concat(out, "\n")
			end
			expect(errors(function(d)
				d.Constants.smith.odds[1].success = 0.95
			end)).toBe("Constants.smith.odds[1]")
			expect(errors(function(d)
				table.remove(d.Constants.smith.gradeMult)
			end)).toBe("Constants.smith.gradeMult")
			expect(errors(function(d)
				table.insert(d.Constants.mapEventKindWeights, { id = "mev_smith", weight = 1 })
			end)).toBe("Constants.mapEventKindWeights[4].id")
		end)
		it("D-484・D-485 コマンドの形", function()
			expect((Protocol.validateCommand({ type = "Forge", partyIndex = 1, equipmentUid = "eq_1" }))).toBe(true)
			expect((Protocol.validateCommand({ type = "Forge", partyIndex = 1 }))).toBe(false)
			expect((Protocol.validateCommand({ type = "LeaveSmith", partyIndex = 1 }))).toBe(true)
			expect(CommandText.parse("forge 1 eq_3")).toEqual({ type = "Forge", partyIndex = 1, equipmentUid = "eq_3" })
			expect(CommandText.parse("leavesmith 2")).toEqual({ type = "LeaveSmith", partyIndex = 2 })
		end)
	end)

	describe("D-486 強化石", function()
		-- ボスの HP を決めて、パーティのダメージを順に入れる。各回で得た石の数を返す
		local function raid(s: any, hp: number, damages: { number }): { number }
			s.raid =
				{ eventSlot = 1, rank = 1, hp = hp, damage = 0, defeated = false, parties = {}, arrived = 0 } :: any
			local rng = Rng.new(1)
			local out = {}
			for i, d in damages do
				local before = s.items[STONE] or 0
				local evs = {}
				Raid.arrive(s, { eventSlot = 1, partyIndex = i, raidDamage = d, arriveAt = T0 }, function()
					return rng
				end, master, evs, true)
				local got = (s.items[STONE] or 0) - before
				expect(eventsOf(evs, "RaidHit")[1].stones or 0).toBe(got)
				table.insert(out, got)
			end
			return out
		end
		it("D-486 倒せなくても参加で2個。パーティの数では増えない", function()
			expect(raid(opened(), 1000, { 1, 1, 1 })).toEqual({ 2, 0, 0 })
		end)
		it("D-486 倒すと3個を足す（1度だけ）", function()
			expect(raid(opened(), 10, { 5, 6, 5 })).toEqual({ 2, 3, 0 })
			expect(raid(opened(), 10, { 11 })).toEqual({ 5 })
		end)
		it("D-486 鍛冶屋を解放する前は手に入らない", function()
			expect(raid(Game.newState(master, 1, T0), 10, { 11 })).toEqual({ 0 })
		end)
		it(
			"D-486 旅の商人に約30%で3個並び、解放の前後でほかの品の並びは変わらない",
			function()
				local s = opened()
				local plain = Game.newState(master, 1, T0)
				plain.clearedDungeons = s.clearedDungeons
				local n = 0
				for slot = 1, 1000 do
					local a, b = Merchant.offers(s, slot, master), Merchant.offers(plain, slot, master)
					local last = a[#a]
					if last.supply and last.supply.itemId == STONE then
						n += 1
						expect(last.supply.stock).toBe(3)
						expect(last.price).toBe(math.floor(master.dungeons[GATE].rewardGoldBase * 30))
						table.remove(a)
					end
					expect(#a).toBe(#b)
					expect(a[1].price).toBe(b[1].price)
				end
				expect(n > 250 and n < 350).toBe(true)
			end
		)
		it("D-486 強化石は売れない（アイテムとして持つ）", function()
			expect(master.items[STONE].kind).toBe("forge_stone")
			expect(master.items[STONE].sellPrice).toBe(0)
		end)
	end)

	it("D-487 線の平均は鍛冶で上げた分を除く。商人の基準には含める", function()
		local s = opened()
		local before = AutoSell.averages(s, master).weapon
		local merchantBefore = Merchant.powerAverages(s, master).weapon
		s.gold, s.items[STONE] = 1e9, 99
		local uid = s.parties[1].slots[1]
		local item = s.equipment[s.adventurers[uid].equipment.weapon]
		local power = Power.item(s, item, master)
		Smith.forge(s, item, fixed(0.5), master)
		Smith.forge(s, item, fixed(0.5), master)
		expect(item.grade).toBe(2)
		expect(item.forged).toBe(2)
		expect(AutoSell.averages(s, master).weapon).toBeCloseTo(before, 1e-9)
		expect(Merchant.powerAverages(s, master).weapon > merchantBefore).toBe(true)
		expect(Power.item(s, item, master) > power).toBe(true) -- 品そのものは今のグレード
		-- 大失敗で元より下がった品は、今のグレードで数える
		item.grade, item.forged = 1, nil
		local atOne = AutoSell.averages(s, master).weapon
		Smith.forge(s, item, fixed(0), master)
		expect(item.grade).toBe(0)
		expect(AutoSell.averages(s, master).weapon < atOne).toBe(true)
	end)
end
