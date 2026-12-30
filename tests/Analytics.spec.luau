--!strict
-- 計測の変換（D-387・D-390。設計 docs/reports/Analytics_design.md §3、手引き docs/reports/Analytics_playbook.md §4）
local Analytics = require("../src/core/Analytics")
local Game = require("../src/core/Game")
local MasterData = require("../src/core/MasterData")
local Fixtures = require("./helpers/Fixtures")
local Journeys = require("../tools/analytics/Journeys")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local A = master.analytics
	local CAVE = master.tutorial.dungeon.id
	local FIRST = master.dungeonList[1].id

	local function newPlayer(): any
		return Game.newState(master, 1, T0, { tutorial = true })
	end
	local function oldPlayer(): any
		return Game.newState(master, 1, T0) -- チュートリアルなし（古いセーブと同じ）
	end
	local function run(s: any, cmd: any, now: number?): any
		return Game.execute(s, cmd, { now = now or T0, master = master, online = true })
	end
	local function ofKind(records: { any }, kind: string): { any }
		local out = {}
		for _, r in records do
			if r.kind == kind then
				table.insert(out, r)
			end
		end
		return out
	end
	local function find(records: { any }, pred: (any) -> boolean): any?
		for _, r in records do
			if pred(r) then
				return r
			end
		end
		return nil
	end
	local function hasError(raw: any, prefix: string): boolean
		for _, i in MasterData.validate(raw) do
			if i.level == "error" and string.sub(i.path, 1, #prefix) == prefix then
				return true
			end
		end
		return false
	end

	describe("D-387 計測の表は Roblox の上限に収まる", function()
		it("D-387 今の表は検証を通る", function()
			for _, i in MasterData.validate(master.raw) do
				expect(string.find(i.path, "^Analytics") == nil).toBe(true)
			end
		end)
		it("D-387 独自のイベントが上限（100）を超えると止まる", function()
			local raw = Fixtures.clone(master.raw)
			for i = 1, 100 do
				raw.Analytics.customEvents["Extra" .. i] = { fields = {} }
			end
			expect(hasError(raw, "Analytics.customEvents")).toBe(true)
		end)
		it("D-387 独自のイベントの項目が3つを超えると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Analytics.customEvents.Retreated.fields = { "a", "b", "c", "d" }
			expect(hasError(raw, "Analytics.customEvents.Retreated")).toBe(true)
		end)
		it("D-387 Journeys の段が10を超えると止まる", function()
			local raw = Fixtures.clone(master.raw)
			for i = 1, 4 do
				table.insert(raw.Analytics.journeys.FirstDay.stages, { "Extra" .. i })
			end
			expect(hasError(raw, "Analytics.journeys.FirstDay")).toBe(true)
		end)
		it("D-387 ファネルはオンボーディングと合わせて10本まで", function()
			local raw = Fixtures.clone(master.raw)
			for i = 1, 6 do
				raw.Analytics.funnels["Extra" .. i] = { "A", "B" }
			end
			expect(hasError(raw, "Analytics.funnels")).toBe(true)
		end)
		it("D-387 名前に使えない文字があると止まる", function()
			local raw = Fixtures.clone(master.raw)
			raw.Analytics.funnels.Hire[1] = "Started now"
			expect(hasError(raw, "Analytics.funnels.Hire")).toBe(true)
		end)
	end)

	describe("D-387 帯", function()
		it("D-387 下限の帯に丸め、最後は「下限+」", function()
			expect(Analytics.band({ 0, 30, 60 }, 0)).toBe("0-30")
			expect(Analytics.band({ 0, 30, 60 }, 45)).toBe("30-60")
			expect(Analytics.band({ 0, 30, 60 }, 999)).toBe("60+")
			expect(Analytics.band({ 1, 4, 7 }, 0)).toBe("1-4") -- 下限より小さいときは最初の帯
		end)
	end)

	describe("D-387 ① オンボーディング", function()
		it("D-387 着任のまま入ると Arrived（入ってからの秒の帯つき：D-390）", function()
			local s = newPlayer()
			local r = Analytics.onJoin(s, master, T0 + 10, nil)
			local o = ofKind(r, "onboarding")
			expect(#o).toBe(1)
			expect(o[1].name).toBe("Arrived")
			expect(o[1].step).toBe(1)
			expect(o[1].fields.seconds).toBe("0-30")
		end)
		it("D-387 章が進んだ分の段を送る（飛んだ章も順に）", function()
			local s = newPlayer()
			local before = Analytics.snapshot(s)
			s.tutorial.chapter = 4
			local o = ofKind(Analytics.collect(before, s, {}, master, { now = T0 + 200 }), "onboarding")
			expect(#o).toBe(3)
			expect(o[1].name).toBe("CaveAppeared")
			expect(o[2].name).toBe("FirstReturn")
			expect(o[3].name).toBe("FirstChestOpened")
			expect(o[3].fields.seconds).toBe("120-300")
		end)
		it(
			"D-387 Skip すると TutorialSkipped（章）・FirstDay の段1。TutorialDone の段は送らない（D-534）",
			function()
				local s = newPlayer()
				local before = Analytics.snapshot(s)
				local res = run(s, { type = "TutorialSkip" })
				expect(res.ok).toBe(true)
				local r =
					Analytics.collect(before, s, res.events, master, { now = T0, command = { type = "TutorialSkip" } })
				expect(find(r, function(x)
					return x.kind == "onboarding" -- 送ると、通っていない途中の段まで済んだと数えられる
				end)).toBe(nil)
				local skip = find(r, function(x)
					return x.kind == "custom" and x.name == "TutorialSkipped"
				end)
				expect(skip and skip.fields.chapter).toBe("0")
				expect(find(r, function(x)
					return x.kind == "journey" and x.journey == "FirstDay" and x.node == "TutorialSkipped"
				end) ~= nil).toBe(true)
			end
		)
		it(
			"D-387 チュートリアルのあと、初めて自分で送り出したときだけ FirstOwnDispatch",
			function()
				local s = newPlayer()
				local b0 = Analytics.snapshot(s)
				s.tutorial.done = true -- 最後までやった
				local done = { { type = "TutorialDone", at = T0, skipped = false } }
				local r0 = Analytics.collect(b0, s, done, master, { now = T0 })
				expect(find(r0, function(x)
					return x.kind == "onboarding" and x.name == "TutorialDone"
				end) ~= nil).toBe(true)
				local ev = { { type = "Dispatched", at = T0, partyIndex = 1, dungeonId = FIRST } }
				local r1 = Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0 + 5 })
				local r2 = Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0 + 9 })
				local function count(r: { any }): number
					local n = 0
					for _, x in r do
						if x.kind == "onboarding" and x.name == "FirstOwnDispatch" then
							n += 1
						end
					end
					return n
				end
				expect(count(r1)).toBe(1)
				expect(count(r2)).toBe(0)
			end
		)
	end)

	describe("D-534 最後までやった人と Skip した人を分ける", function()
		-- 終わり方 → 送った AfterTutorial の段の名前の並び。onb＝オンボーディングの段の数
		local function play(skip: boolean, steps: { any }): (any, { string }, number)
			local s = newPlayer()
			local before = Analytics.snapshot(s)
			local evs
			if skip then
				evs = run(s, { type = "TutorialSkip" }).events
			else
				s.tutorial.done = true
				evs = { { type = "TutorialDone", at = T0, skipped = false } }
			end
			local first = Analytics.collect(before, s, evs, master, { now = T0 })
			local names, onb = {}, 0
			local function add(r: { any })
				for _, x in r do
					if x.kind == "funnel" and x.funnel == "AfterTutorial" then
						table.insert(names, x.name)
					elseif x.kind == "onboarding" then
						onb += 1
					end
				end
			end
			add(first)
			for _, ev in steps do
				add(Analytics.collect(Analytics.snapshot(s), s, { ev }, master, { now = T0 }))
			end
			return first, names, onb
		end
		local send = { type = "Dispatched", at = T0, partyIndex = 1, dungeonId = FIRST }
		local back = {
			type = "ExpeditionReturned",
			at = T0,
			partyIndex = 1,
			dungeonId = FIRST,
			result = "clear",
			reachedFloor = 10,
		}
		local open = { type = "ChestsOpened", at = T0, pileKey = FIRST, opened = 1 }
		it(
			"D-534 終わり方（done か skip）を、2つのファネルの最初の段の項目に入れる",
			function()
				for _, how in { "done", "skip" } do
					local first = play(how == "skip", {})
					for _, name in { "AfterTutorial", "Stay" } do
						local r = find(first, function(x)
							return x.kind == "funnel" and x.funnel == name
						end)
						expect(r.step).toBe(1)
						expect(r.fields.how).toBe(how)
					end
				end
			end
		)
		it(
			"D-534 前の段が済むまで次の段を送らず、同じ段は二度送らない。Skip した人はオンボーディングの段を送らない",
			function()
				-- 送り出す前の開封・帰る前の2回目の出発は数えない
				local events = { open, send, send, open, back, send, open, send, send }
				for _, skip in { false, true } do
					local _, names, onb = play(skip, events)
					expect(table.concat(names, ",")).toBe("Ended,OwnDispatch,Returned,ChestOpened,SentAgain")
					expect(onb).toBe(if skip then 0 else 2) -- TutorialDone と FirstOwnDispatch
				end
			end
		)
		it(
			"D-534 この計測より前にチュートリアルを終えた人は、途中の段から数えない",
			function()
				local s = oldPlayer()
				expect(find(Analytics.collect(Analytics.snapshot(s), s, { send }, master, { now = T0 }), function(x)
					return x.funnel == "AfterTutorial"
				end)).toBe(nil)
			end
		)
		it(
			"D-534 入った・地図に着いた（Entry）は新しい人だけ。残った時間（Stay）の段は表の分の順",
			function()
				local function entry(s: any): any
					return find(Analytics.onJoin(s, master, T0, nil), function(x)
						return x.funnel == "Entry"
					end)
				end
				expect(entry(newPlayer()).name).toBe("Arrived")
				expect(entry(oldPlayer())).toBe(nil)
				expect(Analytics.mapReached(master).name).toBe("MapReached")
				expect(Analytics.mapReached(master).step).toBe(2)
				for i, minutes in master.analytics.stayMinutes do
					local r = Analytics.stayed(i, master)
					expect(r.step).toBe(i + 1)
					expect(r.name).toBe(`Min{minutes}`)
				end
				local raw = Fixtures.clone(master.raw)
				raw.Analytics.stayMinutes = { 5 }
				expect(hasError(raw, "Analytics.stayMinutes")).toBe(true)
			end
		)
	end)

	describe("D-387 ③ Journeys", function()
		it("D-387 FirstDay は1人1回（印はセーブの analytics.once）", function()
			local s = newPlayer()
			local res = run(s, { type = "TutorialSkip" })
			Analytics.collect(Analytics.snapshot(s), s, res.events, master, { now = T0 })
			local ev = { { type = "ChestsOpened", at = T0, pileKey = FIRST, opened = 1 } }
			local r1 = ofKind(Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0 }), "journey")
			local r2 = ofKind(Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0 }), "journey")
			expect(#r1).toBe(1)
			expect(r1[1].node).toBe("OpenedChests")
			expect(#r2).toBe(0)
			expect(s.analytics.once["FirstDay:OpenedChests"]).toBe(true)
		end)
		it("D-387 チュートリアルを通っていない古いセーブは FirstDay を数えない", function()
			local s = oldPlayer()
			local ev = { { type = "Dispatched", at = T0, partyIndex = 1, dungeonId = FIRST } }
			local r = Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0 })
			expect(find(r, function(x)
				return x.kind == "journey" and x.journey == "FirstDay"
			end)).toBe(nil)
			expect(find(r, function(x)
				return x.kind == "onboarding"
			end)).toBe(nil)
		end)
		it("D-387 Session は同じ回で同じ分かれ道を一度だけ", function()
			local s = oldPlayer()
			local session = { key = "s1", sent = {} }
			local j = ofKind(Analytics.onJoin(s, master, T0, session), "journey")
			expect(j[1].node).toBe("Joined")
			expect(j[1].session).toBe("s1")
			local ev = { { type = "Dispatched", at = T0, partyIndex = 1, dungeonId = FIRST } }
			local r1 = ofKind(
				Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0, session = session }),
				"journey"
			)
			local r2 = ofKind(
				Analytics.collect(Analytics.snapshot(s), s, ev, master, { now = T0, session = session }),
				"journey"
			)
			expect(#r1).toBe(1)
			expect(r1[1].node).toBe("Dispatched")
			expect(#r2).toBe(0)
		end)
	end)

	describe("D-387 ④ 進行", function()
		it(
			"D-387 普通のダンジョンの出発・撤退（撤退の階の帯つき）、洞窟は数えない",
			function()
				local s = oldPlayer()
				local r = Analytics.collect(Analytics.snapshot(s), s, {
					{ type = "Dispatched", at = T0, partyIndex = 1, dungeonId = FIRST },
					{ type = "Dispatched", at = T0, partyIndex = 2, dungeonId = CAVE },
					{
						type = "ExpeditionReturned",
						at = T0,
						partyIndex = 1,
						dungeonId = FIRST,
						result = "retreat",
						reachedFloor = 5,
					},
				}, master, { now = T0 })
				local p = ofKind(r, "progression")
				expect(#p).toBe(2)
				expect(p[1].status).toBe("start")
				expect(p[1].level).toBe(1)
				expect(p[1].levelName).toBe(FIRST)
				expect(p[2].status).toBe("fail")
				local ret = find(r, function(x)
					return x.kind == "custom" and x.name == "Retreated"
				end)
				expect(ret and ret.fields.floor).toBe("4-7")
			end
		)
		it("D-387 踏破は complete", function()
			local s = oldPlayer()
			local r = Analytics.collect(Analytics.snapshot(s), s, {
				{
					type = "ExpeditionReturned",
					at = T0,
					partyIndex = 1,
					dungeonId = FIRST,
					result = "clear",
					reachedFloor = 9,
				},
			}, master, { now = T0 })
			expect(ofKind(r, "progression")[1].status).toBe("complete")
		end)
	end)

	describe("D-387 ② 流れのファネル", function()
		it("D-387 雇用は同じ回の ID で Started → Picked → Hired", function()
			local s = oldPlayer()
			s.stats.hireStarted = 2
			local snap = Analytics.snapshot(s)
			local r = {}
			for _, x in Analytics.collect(snap, s, { { type = "HireStarted", at = T0 } }, master, { now = T0 }) do
				table.insert(r, x)
			end
			for _, x in
				Analytics.collect(
					snap,
					s,
					{ { type = "StatsRolled", at = T0 } },
					master,
					{ now = T0, command = { type = "HirePick" } }
				)
			do
				table.insert(r, x)
			end
			for _, x in Analytics.collect(snap, s, { { type = "Hired", at = T0, uid = "u" } }, master, { now = T0 }) do
				table.insert(r, x)
			end
			local f = ofKind(r, "funnel")
			expect(#f).toBe(3)
			expect(f[1].step).toBe(1)
			expect(f[2].step).toBe(2)
			expect(f[3].step).toBe(3)
			expect(f[1].key).toBe("hire-2")
			expect(f[3].key).toBe("hire-2")
		end)
		it("D-387 引き直し（HireReroll）の能力は Picked にしない", function()
			local s = oldPlayer()
			local r = Analytics.collect(
				Analytics.snapshot(s),
				s,
				{ { type = "StatsRolled", at = T0 } },
				master,
				{ now = T0, command = { type = "HireReroll" } }
			)
			expect(#ofKind(r, "funnel")).toBe(0)
		end)
	end)

	describe("D-387 ⑥ プレイ時間の報酬", function()
		it("D-387 D-356 まとめて受け取った段は、段の分ごとに1件ずつ送る", function()
			local s = oldPlayer()
			local r = Analytics.collect(
				Analytics.snapshot(s),
				s,
				{ { type = "PlaytimeClaimed", at = T0, minutes = { 5, 15 } } },
				master,
				{ now = T0 }
			)
			local got = {}
			for _, x in r do
				if x.kind == "custom" and x.name == "PlaytimeClaimed" then
					table.insert(got, x.fields.minutes)
				end
			end
			expect(table.concat(got, ",")).toBe("5,15")
		end)
	end)

	describe("D-387 ⑤ 経済", function()
		it("D-387 コマンドで所持金が増えたら入り（取引の種類とコマンド名）", function()
			local s = oldPlayer()
			local before = Analytics.snapshot(s)
			s.gold += 150
			local e =
				ofKind(Analytics.collect(before, s, {}, master, { now = T0, command = { type = "Sell" } }), "economy")
			expect(#e).toBe(1)
			expect(e[1].flow).toBe("source")
			expect(e[1].amount).toBe(150)
			expect(e[1].balance).toBe(s.gold)
			expect(e[1].transaction).toBe("Gameplay")
			expect(e[1].sku).toBe("Sell")
		end)
		it("D-387 減ったら出、時間が進んで増えたら Expedition", function()
			local s = oldPlayer()
			local b1 = Analytics.snapshot(s)
			s.gold -= 100
			local e1 = ofKind(
				Analytics.collect(b1, s, {}, master, { now = T0, command = { type = "BuyExpansion" } }),
				"economy"
			)
			expect(e1[1].flow).toBe("sink")
			expect(e1[1].transaction).toBe("Shop")
			local b2 = Analytics.snapshot(s)
			s.gold += 40
			local e2 = ofKind(Analytics.collect(b2, s, {}, master, { now = T0 }), "economy")
			expect(e2[1].sku).toBe("Expedition")
			expect(e2[1].transaction).toBe("Gameplay")
		end)
		it(
			"D-458 Robux で買った品は、アイテムごとに IAP の入り（品の名前は商品の ID）",
			function()
				local s = oldPlayer()
				local before = Analytics.snapshot(s)
				local r = Game.execute(
					s,
					{ type = "GrantPurchase", productId = "prd_locket_first", purchaseId = "p1" },
					{ now = T0, master = master, online = true }
				)
				expect(r.ok).toBe(true)
				local e = ofKind(Analytics.collect(before, s, r.events, master, { now = T0 }), "economy")
				expect(#e).toBe(1)
				expect(e[1].currency).toBe("itm_potion_appearance_keep")
				expect(e[1].amount).toBe(3)
				expect(e[1].balance).toBe(s.items.itm_potion_appearance_keep)
				expect(e[1].transaction).toBe("IAP")
				expect(e[1].sku).toBe("prd_locket_first")
			end
		)
		it(
			"D-512 広告を見たお礼は TimedReward の入り（RewardedAd）で、購入には数えない",
			function()
				local s = oldPlayer()
				local before = Analytics.snapshot(s)
				local r = Game.execute(
					s,
					{ type = "GrantPurchase", productId = "prd_locket_one", purchaseId = "ad1", ad = true },
					{ now = T0, master = master, online = true }
				)
				local records = Analytics.collect(before, s, r.events, master, { now = T0 })
				local e = ofKind(records, "economy")
				expect(#e).toBe(1)
				expect(e[1].currency).toBe("itm_potion_appearance_keep")
				expect(e[1].amount).toBe(1)
				expect(e[1].transaction).toBe("TimedReward")
				expect(e[1].sku).toBe("RewardedAd")
				for _, c in ofKind(records, "custom") do
					expect(c.name ~= "Purchased").toBe(true)
				end
			end
		)
		it("D-458 VIP の毎日の品は TimedReward の入り（VipDaily）", function()
			local s = oldPlayer()
			Game.execute(
				s,
				{ type = "SetPass", passId = "pass_vip", owned = true },
				{ now = T0, master = master, online = true }
			)
			local before = Analytics.snapshot(s)
			local r = Game.execute(s, { type = "ClaimVip" }, { now = T0, master = master, online = true })
			expect(r.ok).toBe(true)
			local e = ofKind(Analytics.collect(before, s, r.events, master, { now = T0 }), "economy")
			expect(#e).toBe(4)
			for _, x in e do
				expect(x.transaction).toBe("TimedReward")
				expect(x.sku).toBe("VipDaily")
			end
		end)
		it(
			"D-458 売っているアイテムを使ったら出、もらったら入り（購入の分は二重に数えない）",
			function()
				local s = oldPlayer()
				s.items.itm_slot_ticket = 5
				local before = Analytics.snapshot(s)
				s.items.itm_slot_ticket = 4
				local e = ofKind(
					Analytics.collect(before, s, {}, master, { now = T0, command = { type = "HireReroll" } }),
					"economy"
				)
				expect(#e).toBe(1)
				expect(e[1].flow).toBe("sink")
				expect(e[1].currency).toBe("itm_slot_ticket")
				expect(e[1].amount).toBe(1)
				expect(e[1].sku).toBe("HireReroll")
			end
		)
		it(
			"D-458 売る物・配る物が数えるアイテムにないと検証で止まる。通貨は10種類まで",
			function()
				local raw = Fixtures.clone(master.raw)
				table.remove(raw.Analytics.economy.items, 1)
				expect(hasError(raw, "Analytics.economy.items")).toBe(true)
				raw = Fixtures.clone(master.raw)
				for i = 1, 10 do
					table.insert(raw.Analytics.economy.items, raw.Items[i].id)
				end
				expect(hasError(raw, "Analytics.economy.items")).toBe(true)
			end
		)
		it("D-387 経済の記録は同じ種類を1つにまとめる（残高は最後の値）", function()
			local function rec(sku: string, amount: number, balance: number): any
				return {
					kind = "economy",
					flow = "sink",
					currency = "Gold",
					amount = amount,
					balance = balance,
					transaction = "Shop",
					sku = sku,
				}
			end
			local pending = {}
			for _, r in { rec("Train", 10, 90), rec("Train", 20, 70), rec("HireStart", 5, 65) } do
				Analytics.mergeEconomy(pending, r)
			end
			expect(#pending).toBe(2)
			expect(pending[1].amount).toBe(30)
			expect(pending[1].balance).toBe(70)
		end)
		it("D-387 所持金が変わらなければ送らない", function()
			local s = oldPlayer()
			expect(#ofKind(Analytics.collect(Analytics.snapshot(s), s, {}, master, { now = T0 }), "economy")).toBe(0)
		end)
	end)

	describe("D-387 ⑥・D-390 独自のイベント", function()
		it("D-390 抜けたときの SessionEnded（遊んだ分・進み・状態）", function()
			local s = newPlayer()
			local r = Analytics.onLeave(s, master, T0 + 200, T0)
			local e = r[1]
			expect(e.name).toBe("SessionEnded")
			expect(e.fields.minutes).toBe("1-5")
			expect(e.fields.progress).toBe("tutorial0")
			expect(e.fields.doing).toBe("tutorial")
		end)
		it("D-515 入ってから抜けるまでの秒と場面（EntryEnded）", function()
			local e = Analytics.entryEnded(19.9, "book", true, master)
			expect(e.name).toBe("EntryEnded")
			expect(e.fields.seconds).toBe("10-20")
			expect(e.fields.stage).toBe("book")
			expect(e.fields.style).toBe("book")
			expect(Analytics.entryEnded(20, "map", false, master).fields.seconds).toBe("20-30")
			expect(Analytics.entryEnded(3, "compass", false, master).fields.style).toBe("compass")
		end)
		it("D-515 場面は前へだけ進み、候補にない知らせは捨てる", function()
			expect(Analytics.entryStage("compass", "book", master)).toBe("book")
			expect(Analytics.entryStage("compass", "map", master)).toBe("map")
			expect(Analytics.entryStage("map", "book", master)).toBe(nil)
			expect(Analytics.entryStage("compass", "x", master)).toBe(nil)
			expect(Analytics.entryStage("compass", 1, master)).toBe(nil)
		end)
		it("D-390 チュートリアルのあと、全員が出ているときは allOut", function()
			local s = oldPlayer()
			s.expeditions["e1"] = { uid = "e1", partyIndex = 1 }
			local e = Analytics.onLeave(s, master, T0 + 3 * 86400, T0 + 3 * 86400 - 40 * 60)[1]
			expect(e.fields.minutes).toBe("30-60")
			expect(e.fields.progress).toBe("day2plus")
			expect(e.fields.doing).toBe("allOut")
		end)
		it("D-390 設定を変えたら項目ごとに SettingsChanged（音量は帯）", function()
			local s = oldPlayer()
			local r = Analytics.collect(Analytics.snapshot(s), s, {}, master, {
				now = T0,
				command = { type = "SetSettings", voiceVolume = 0, voice = false },
			})
			local vol = find(r, function(x)
				return x.name == "SettingsChanged" and x.fields.key == "voiceVolume"
			end)
			local sw = find(r, function(x)
				return x.name == "SettingsChanged" and x.fields.key == "voice"
			end)
			expect(vol and vol.fields.value).toBe("0-1")
			expect(sw and sw.fields.value).toBe("off")
		end)
		it("D-390 上限に着いたとき LevelCapReached（始めてからの日・転生の回数）", function()
			local s = oldPlayer()
			local uid = next(s.adventurers)
			local adv = s.adventurers[uid]
			local r = Analytics.collect(Analytics.snapshot(s), s, {
				{ type = "LevelUp", at = T0, uid = uid, level = adv.levelCap, from = adv.levelCap - 1 },
			}, master, { now = T0 + 2.5 * 86400 })
			local e = find(r, function(x)
				return x.name == "LevelCapReached"
			end)
			expect(e and e.fields.days).toBe("2-3")
			expect(e and e.fields.rebirths).toBe("0")
		end)
		it("D-390 送る独自のイベントは表にある名前・項目だけ", function()
			local s = newPlayer()
			local res = run(s, { type = "TutorialSkip" })
			local all = Analytics.collect(Analytics.snapshot(s), s, res.events, master, { now = T0 })
			for _, x in Analytics.onLeave(s, master, T0 + 60, T0) do
				table.insert(all, x)
			end
			for _, x in all do
				if x.kind == "custom" then
					local def = A.customEvents[x.name]
					expect(def ~= nil).toBe(true)
					for k in x.fields do
						expect(table.find(def.fields, k) ~= nil).toBe(true)
					end
				end
			end
		end)
	end)

	describe("D-390 端末からの知らせ", function()
		it("D-390 候補にある値だけ記録にする", function()
			local ok = Analytics.fromClient("Blocked", { reason = "gold", target = "unlock" }, master)
			expect(ok and ok.name).toBe("Blocked")
			expect(Analytics.fromClient("Blocked", { reason = "hack", target = "unlock" }, master)).toBe(nil)
			expect(Analytics.fromClient("Retreated", { dungeon = FIRST, floor = "1-4" }, master)).toBe(nil) -- 端末から送れない
		end)
		it("D-390 RiskyDispatch は端末から送れない（サーバーが目安から判定する）", function()
			expect(Analytics.fromClient("RiskyDispatch", { forecast = "Hard", dungeon = FIRST }, master)).toBe(nil)
		end)
	end)

	describe("D-458 課金の計測", function()
		it(
			"D-458 購入は、品・その人の何回目か・始めてからの日を送る（商品とゲームパス）",
			function()
				local s = oldPlayer()
				local function buy(cmd: any): any
					local before = Analytics.snapshot(s)
					local r = run(s, cmd)
					return find(Analytics.collect(before, s, r.events, master, { now = T0 }), function(x)
						return x.name == "Purchased"
					end)
				end
				local a = buy({ type = "GrantPurchase", productId = "prd_locket_first", purchaseId = "p1" })
				expect(a.fields.product).toBe("prd_locket_first")
				expect(a.fields.order).toBe("1-2")
				expect(a.fields.days).toBe("0-1")
				local b = buy({ type = "SetPass", passId = "pass_vip", owned = true })
				expect(b.fields.product).toBe("pass_vip")
				expect(b.fields.order).toBe("2-3")
			end
		)
		it("D-458 端末からの StorePrompted は、入口と品が表にあるものだけ", function()
			local ok = Analytics.fromClient("StorePrompted", { place = "shop", product = "pass_vip" }, master)
			expect(ok.fields.product).toBe("pass_vip")
			expect(Analytics.fromClient("StorePrompted", { place = "shop", product = "x" }, master)).toBe(nil)
			expect(Analytics.fromClient("StorePrompted", { place = "x", product = "pass_vip" }, master)).toBe(nil)
			expect(
				Analytics.fromClient("StoreClosed", { place = "shop", product = "pass_vip", result = "bought" }, master)
			).toBe(nil)
			expect(Analytics.fromClient("InvitePrompted", {}, master) ~= nil).toBe(true)
		end)
		it("D-458 見た → 開いた → 買った は同じ回、次に見たら新しい回", function()
			local store = { visit = 0, step = 0, place = "shop" }
			local v = Analytics.storeStep(store, "Viewed", "k", master)
			local p = Analytics.storeStep(store, "Prompted", "k", master)
			local closed = Analytics.storeClosed(store, "pass_vip", true, "k", master)
			expect(v.step).toBe(1)
			expect(p.key).toBe(v.key)
			expect(closed[1].fields.result).toBe("bought")
			expect(closed[2].step).toBe(3)
			expect(closed[2].key).toBe(v.key)
			expect(Analytics.storeStep(store, "Prompted", "k", master).key ~= v.key).toBe(true)
			expect(#Analytics.storeClosed(store, "pass_vip", false, "k", master)).toBe(1)
		end)
		it(
			"D-387 D-458 購入のファネルの ID は、人の ID を付けても50文字に収まる（Roblox の上限）",
			function()
				local guid = "43dda160-a836-4852-b159-559aaf8ef0da"
				local store = { visit = 99999, step = 0, place = "shop" }
				local key = Analytics.storeStep(store, "Viewed", guid, master).key
				expect(#`12268339211-{key}` <= 50).toBe(true)
				-- 回が違えば別の ID
				local other = Analytics.storeStep(
					{ visit = 99999, step = 0, place = "shop" },
					"Viewed",
					"53dda160-a836-4852-b159-559aaf8ef0da",
					master
				).key
				expect(other ~= key).toBe(true)
			end
		)
		it("D-390 チュートリアルの終わりに、秒の帯と終わり方を送る", function()
			local s = newPlayer()
			local before = Analytics.snapshot(s)
			local r = run(s, { type = "TutorialSkip" }, T0 + 400)
			local e = find(Analytics.collect(before, s, r.events, master, { now = T0 + 400 }), function(x)
				return x.name == "TutorialEnded"
			end)
			expect(e.fields.how).toBe("skip")
			expect(e.fields.seconds).toBe("300-600")
		end)
	end)

	describe("D-390 危ない所へ送り出した（RiskyDispatch）", function()
		local function dispatched(forecast: string?, dungeonId: string, cmdType: string?): { any }
			local s = oldPlayer()
			local before = Analytics.snapshot(s)
			return Analytics.collect(
				before,
				s,
				{
					{ type = "Dispatched", at = T0, partyIndex = 1, dungeonId = dungeonId },
				},
				master,
				{
					now = T0,
					command = { type = cmdType or "Dispatch", partyIndex = 1, dungeonId = dungeonId },
					forecast = forecast,
				}
			)
		end
		local function risky(r: { any }): any?
			return find(r, function(x)
				return x.kind == "custom" and x.name == "RiskyDispatch"
			end)
		end
		it("D-390 目安が hard・hopeless のときだけ、段とダンジョンを送る", function()
			local r = risky(dispatched("hopeless", FIRST))
			expect(r and r.fields.forecast).toBe("Hopeless")
			expect(r and r.fields.dungeon).toBe(FIRST)
			expect(risky(dispatched("hard", FIRST)) ~= nil).toBe(true)
			expect(risky(dispatched("fair", FIRST))).toBe(nil)
			expect(risky(dispatched(nil, FIRST))).toBe(nil)
		end)
		it("D-390 洞窟・自分のコマンドでない出発は送らない", function()
			expect(risky(dispatched("hopeless", CAVE))).toBe(nil)
			expect(risky(dispatched("hopeless", FIRST, "ClaimHaul"))).toBe(nil)
		end)
		it("D-390 forecastBefore は Dispatch の普通のダンジョンだけ段を返す", function()
			local s = oldPlayer()
			local g = Analytics.forecastBefore(s, { type = "Dispatch", partyIndex = 1, dungeonId = FIRST }, master, T0)
			expect(A.riskyForecasts[g :: any] ~= nil or g == "safe" or g == "fair").toBe(true)
			expect(Analytics.forecastBefore(s, { type = "Dispatch", partyIndex = 1, dungeonId = CAVE }, master, T0)).toBe(
				nil
			)
			expect(Analytics.forecastBefore(s, { type = "Sell" }, master, T0)).toBe(nil)
		end)
	end)
	describe("D-387 ③ JourneysConfig は表から作る", function()
		it("D-387 段の番号は1から続き、分かれ道は表のとおり", function()
			local cfg = Journeys.build(A)
			for name, j in A.journeys do
				local e = cfg.entries[name]
				expect(e ~= nil).toBe(true)
				expect(#e.stages).toBe(#j.stages)
				for i, st in e.stages do
					expect(st.stage_index).toBe(i)
					expect(#st.nodes).toBe(#j.stages[i])
					for k, n in st.nodes do
						expect(n.node_name).toBe(j.stages[i][k])
					end
				end
			end
		end)
	end)
	describe("D-391 ダンジョンの結果（DungeonResult）", function()
		it(
			"D-391 普通のダンジョンの帰還を、ダンジョンと結果ごとに1つにまとめ、値に回数を入れる",
			function()
				local s = oldPlayer()
				local before = Analytics.snapshot(s)
				local function ret(dungeonId: string, result: string): any
					return {
						type = "ExpeditionReturned",
						at = T0,
						partyIndex = 1,
						dungeonId = dungeonId,
						result = result,
						reachedFloor = 3,
					}
				end
				local r = Analytics.collect(before, s, {
					ret(FIRST, "retreat"),
					ret(FIRST, "clear"),
					ret(FIRST, "retreat"),
					ret(CAVE, "retreat"),
				}, master, { now = T0 })
				local got = {}
				for _, x in r do
					if x.kind == "custom" and x.name == "DungeonResult" then
						got[`{x.fields.dungeon}|{x.fields.result}`] = x.value
					end
				end
				expect(got[FIRST .. "|retreat"]).toBe(2)
				expect(got[FIRST .. "|clear"]).toBe(1)
				expect(got[CAVE .. "|retreat"]).toBe(nil) -- 洞窟は数えない
			end
		)
		it("D-391 帰還がなければ送らない", function()
			local s = oldPlayer()
			local r = Analytics.collect(Analytics.snapshot(s), s, {}, master, { now = T0 })
			expect(find(r, function(x)
				return x.name == "DungeonResult"
			end)).toBe(nil)
		end)
	end)
end
