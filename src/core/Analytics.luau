--!strict
-- 出来事を計測の記録に変える（D-387・D-390。設計 docs/reports/Analytics_design.md §3、手引き §4）
-- 送るのはサーバー（src/server/Analytics：MA-2）。ここは Roblox API を使わない純粋な変換で、Lune でテストする。
--
-- 使い方（サーバー）：
--   local before = Analytics.snapshot(state)
--   …Game.execute / Game.advance…
--   local records = Analytics.collect(before, state, events, master, { now, command?, session? })
--   入ったとき Analytics.onJoin、抜けたとき Analytics.onLeave、端末からの知らせは Analytics.fromClient。
--
-- 記録の形（kind ごと）：
--   onboarding  { step, name, fields }
--   funnel      { funnel, step, name, key, fields? }     key＝回の ID のもと（サーバーが人の ID を前に付ける）
--   journey     { journey, node, session? }               session＝その回の ID（session の journey だけ）
--   progression { status = "start"|"complete"|"fail", path, level, levelName }
--   economy     { flow = "source"|"sink", currency, amount, balance, transaction, sku }
--   economy の通貨は Gold と economy.items のアイテム。サーバーは mergeEconomy でまとめてから送る
--   custom      { name, fields, value? }                  fields＝{ [項目名] = 文字 }。value＝数（ないときは 1。DungeonResult は回数：D-391）
--
-- セーブに足すもの：state.analytics = { once = { [鍵] = true } }。1人1回の記録（FirstDay の分かれ道・初めて自分で送り出した）を
-- 二度送らないための印。collect と onJoin が書く（古いセーブにはないので、ないときは作る）。

local Game = require("./Game")
local Party = require("./Party")
local Preferences = require("./Preferences")

local Analytics = {}

export type Snapshot = {
	gold: number,
	chapter: number,
	tutorialDone: boolean,
	rebirths: number,
	items: { [string]: number },
}

export type Session = { key: string, sent: { [string]: boolean } }

export type Options = {
	now: number,
	command: any?, -- 実行したコマンド（時間が進んだだけなら nil）
	session: Session?, -- その回の Session journey の印（サーバーが持つ。セーブしない）
	forecast: string?, -- 自分で送り出すコマンドの直前の目安の段（Analytics.forecastBefore。RiskyDispatch に使う）
}

-- 帯：list は下限の昇順。v が入る帯を「下限-次の下限」（最後は「下限+」）の文字で返す
function Analytics.band(list: { number }, v: number): string
	local idx = 1
	for i, lo in list do
		if v >= lo then
			idx = i
		end
	end
	local lo = list[idx]
	local hi = list[idx + 1]
	return if hi then `{lo}-{hi}` else `{lo}+`
end

function Analytics.snapshot(state: any): Snapshot
	local t = state.tutorial
	return {
		gold = state.gold or 0,
		chapter = if t then t.chapter or 0 else 0,
		tutorialDone = t == nil or t.done == true,
		rebirths = (state.stats and state.stats.rebirths) or 0,
		items = table.clone(state.items or {}),
	}
end

local function marks(state: any): { [string]: boolean }
	state.analytics = state.analytics or {}
	state.analytics.once = state.analytics.once or {}
	return state.analytics.once
end

local function isNormalDungeon(id: string?, master: any): (boolean, number)
	if id == nil then
		return false, 0
	end
	for i, d in master.dungeonList do
		if d.id == id then
			return true, i
		end
	end
	return false, 0
end

local function stepOf(steps: { string }, name: string): number
	return table.find(steps, name) or 0
end

-- 記録を作る道具（1回の collect / onJoin / onLeave の中で使う）
local function builder(state: any, master: any, opts: Options)
	local A = master.analytics
	local out: { any } = {}
	local once = marks(state)
	local b = {}

	function b.custom(name: string, fields: { [string]: string }?)
		table.insert(out, { kind = "custom", name = name, fields = fields or {} })
	end

	function b.funnel(funnel: string, name: string, key: string, fields: { [string]: string }?)
		local step = stepOf(A.funnels[funnel], name)
		if step > 0 then
			table.insert(
				out,
				{ kind = "funnel", funnel = funnel, step = step, name = name, key = key, fields = fields }
			)
		end
	end

	-- チュートリアルのあとのファネル（1人1回）。前の段が済んでいるときだけ次の段を送る
	function b.after(name: string, fields: { [string]: string }?)
		local steps = A.funnels.AfterTutorial
		local step = stepOf(steps, name)
		if once["after:" .. name] or (step > 1 and not once["after:" .. steps[step - 1]]) then
			return
		end
		once["after:" .. name] = true
		b.funnel("AfterTutorial", name, "after", fields)
	end

	-- 始めてからの日の帯
	function b.days(): string
		return Analytics.band(A.bands.daysSinceStart, math.max(0, opts.now - (state.createdAt or opts.now)) / 86400)
	end

	-- Robux の購入（商品・ゲームパス）。何回目かは、受け取った購入の数と持っているパスの数から
	function b.purchased(productId: string)
		local shop = state.shop or {}
		local n = #(shop.receiptOrder or {})
		for _ in shop.passes or {} do
			n += 1
		end
		b.custom("Purchased", {
			product = productId,
			order = Analytics.band(A.bands.purchases, math.max(1, n)),
			days = b.days(),
		})
	end

	function b.onboarding(name: string)
		for i, s in A.onboarding do
			if s.name == name then
				local secs = math.max(0, opts.now - (state.createdAt or opts.now))
				table.insert(out, {
					kind = "onboarding",
					step = i,
					name = name,
					fields = { seconds = Analytics.band(A.bands.onboardingSeconds, secs) },
				})
				return
			end
		end
	end

	-- FirstDay（1人1回）。段1（チュートリアルを終えた）を送った人だけ、ほかの分かれ道も送る（古いセーブは数えない）
	function b.firstDay(node: string)
		local key = "FirstDay:" .. node
		if once[key] then
			return
		end
		local stage1 = A.journeys.FirstDay.stages[1]
		if not table.find(stage1, node) and not once["FirstDay:start"] then
			return
		end
		once[key] = true
		if table.find(stage1, node) then
			once["FirstDay:start"] = true
		end
		table.insert(out, { kind = "journey", journey = "FirstDay", node = node })
	end

	-- Session（遊ぶたび。同じ回で同じ分かれ道は一度だけ）
	function b.session(node: string)
		local s = opts.session
		if s == nil or s.sent[node] then
			return
		end
		s.sent[node] = true
		table.insert(out, { kind = "journey", journey = "Session", node = node, session = s.key })
	end

	function b.progression(status: string, dungeonId: string)
		local ok, level = isNormalDungeon(dungeonId, master)
		if ok then
			table.insert(out, {
				kind = "progression",
				status = status,
				path = A.progressionPath,
				level = level,
				levelName = dungeonId,
			})
		end
	end

	b.out = out
	b.once = once
	return b
end

-- コマンド・時間の進みのあとに呼ぶ。before＝そのまえの snapshot
function Analytics.collect(before: Snapshot, state: any, events: { any }, master: any, opts: Options): { any }
	local A = master.analytics
	local b = builder(state, master, opts)
	local cmd = opts.command
	local stats = state.stats or {}
	local t = state.tutorial
	local caveId = master.tutorial and master.tutorial.dungeon and master.tutorial.dungeon.id

	-- オンボーディング：章が進んだ分
	local after = if t then t.chapter or 0 else 0
	-- 普通のダンジョンの帰還の結果を、ダンジョンと結果ごとにまとめる（D-391）
	local results: { [string]: number } = {}
	local resultOrder: { string } = {}
	-- 出来事の側で入りを記録したアイテムの数（下の所持数の差から引く）
	local granted: { [string]: number } = {}
	if not before.tutorialDone then
		for _, s in A.onboarding do
			if s.chapter and s.chapter > before.chapter and s.chapter <= after then
				b.onboarding(s.name)
			end
		end
	end

	for _, ev in events do
		local ty = ev.type
		if
			(ty == "PurchaseGranted" or ty == "VipClaimed" or ty == "CommunityRewarded" or ty == "AdRewarded")
			and type(ev.items) == "table"
		then
			-- Robux で買った品・VIP の毎日の品（D-458 M9-4）・コミュニティ参加のお礼（D-462）：
			-- アイテムごとに入りを1つ（通貨はアイテムの ID）
			local E = A.economy
			local ids = {}
			for itemId in ev.items do
				table.insert(ids, itemId)
			end
			table.sort(ids)
			for _, itemId in ids do
				granted[itemId] = (granted[itemId] or 0) + ev.items[itemId]
				table.insert(b.out, {
					kind = "economy",
					flow = "source",
					currency = itemId,
					amount = ev.items[itemId],
					balance = (state.items or {})[itemId] or 0,
					transaction = if ty == "PurchaseGranted"
						then E.purchase
						elseif ty == "VipClaimed" then E.vipDaily
						elseif ty == "AdRewarded" then E.ad
						else E.community,
					sku = if ty == "PurchaseGranted"
						then tostring(ev.productId)
						elseif ty == "VipClaimed" then E.vipSku
						elseif ty == "AdRewarded" then E.adSku
						else E.communitySku,
				})
			end
		end
		if ty == "PurchaseGranted" then
			b.purchased(tostring(ev.productId))
		elseif ty == "PassOwned" then
			b.purchased(tostring(ev.passId))
		elseif ty == "FirstClear" then
			if ev.dungeonId ~= caveId then
				b.custom("FirstClear", {
					dungeon = tostring(ev.dungeonId),
					days = b.days(),
					rebirths = Analytics.band(A.bands.rebirths, stats.rebirths or 0),
				})
			end
		elseif ty == "GreatReturning" then
			b.custom("GreatReturned", {
				dungeon = tostring(ev.dungeonId),
				layer = tostring(ev.layer),
				outcome = tostring(ev.outcome),
			})
		elseif ty == "Forged" then
			b.custom("Forged", {
				result = tostring(ev.result),
				level = Analytics.band(A.bands.forgeLevel, ev.from or 0),
			})
		elseif ty == "TutorialDone" then
			-- Skip した人は段を送らない（送ると、通っていない途中の段まで済んだと数えられる）
			local how = if ev.skipped then "skip" else "done"
			if not ev.skipped then
				b.onboarding("TutorialDone")
			end
			b.after("Ended", { how = how })
			b.funnel("Stay", "Ended", "stay", { how = how })
			b.custom("TutorialEnded", {
				seconds = Analytics.band(
					A.bands.onboardingSeconds,
					math.max(0, opts.now - (state.createdAt or opts.now))
				),
				how = how,
			})
			if ev.skipped then
				b.custom("TutorialSkipped", { chapter = tostring(before.chapter) })
				b.firstDay("TutorialSkipped")
			else
				b.firstDay("TutorialDone")
			end
		elseif ty == "Dispatched" or ty == "AutoDispatched" then
			local isCave = ev.dungeonId == caveId
			if not isCave then
				b.progression("start", ev.dungeonId)
			end
			if ty == "Dispatched" then
				b.session("Dispatched")
				local risky = opts.forecast and A.riskyForecasts[opts.forecast]
				if risky and cmd and cmd.type == "Dispatch" and isNormalDungeon(ev.dungeonId, master) then
					b.custom("RiskyDispatch", { forecast = risky, dungeon = ev.dungeonId })
				end
				if not isCave and (t == nil or t.done) then
					b.firstDay("OwnDispatch")
					b.after("SentAgain")
					b.after("OwnDispatch")
					if b.once["FirstDay:start"] and not b.once["onb:FirstOwnDispatch"] then
						b.once["onb:FirstOwnDispatch"] = true
						if not (t and t.skipped) then
							b.onboarding("FirstOwnDispatch")
						end
					end
				end
			end
		elseif ty == "ExpeditionReturned" then
			if ev.dungeonId ~= caveId then
				local clear = ev.result == "clear"
				b.progression(if clear then "complete" else "fail", ev.dungeonId)
				if isNormalDungeon(ev.dungeonId, master) then
					local rk = `{ev.dungeonId}|{if clear then "clear" else "retreat"}`
					if results[rk] == nil then
						results[rk] = 0
						table.insert(resultOrder, rk)
					end
					results[rk] += 1
					b.firstDay(if clear then "Cleared" else "Retreated")
					b.after("Returned")
					if not clear then
						b.custom("Retreated", {
							dungeon = ev.dungeonId,
							floor = Analytics.band(A.bands.floors, ev.reachedFloor or 1),
						})
					end
				end
			end
		elseif ty == "HireStarted" then
			b.funnel("Hire", "Started", `hire-{stats.hireStarted or 0}`)
		elseif ty == "StatsRolled" and cmd and cmd.type == "HirePick" then
			b.funnel("Hire", "Picked", `hire-{stats.hireStarted or 0}`)
		elseif ty == "Hired" then
			b.funnel("Hire", "Hired", `hire-{stats.hireStarted or 0}`)
			b.firstDay("Hired")
			b.session("Hired")
		elseif ty == "RebirthStarted" then
			b.funnel("Rebirth", "Started", `rebirth-{before.rebirths}`)
		elseif ty == "RebirthAppearanceChosen" then
			b.funnel("Rebirth", "AppearanceChosen", `rebirth-{before.rebirths}`)
		elseif ty == "Reborn" then
			b.funnel("Rebirth", "Reborn", `rebirth-{before.rebirths}`)
			b.firstDay("Reborn")
			b.session("Rebirth")
		elseif ty == "EventDispatched" then
			b.session("EventJoined")
			if ev.kind == "merchant" then
				b.funnel("Merchant", "Visited", `merchant-{stats.merchantDispatches or 0}`)
			elseif ev.kind == "raid" then
				b.custom("RaidJoined")
			elseif ev.kind == "rareDungeon" then
				b.custom("RareDungeonEntered")
			end
		elseif ty == "MerchantBought" then
			b.funnel("Merchant", "Bought", `merchant-{stats.merchantDispatches or 0}`)
		elseif ty == "ChestsOpened" then
			b.funnel("ChestOpen", "Opened", `chest-{stats.chestsOpened or 0}`)
			b.firstDay("OpenedChests")
			b.after("ChestOpened")
			b.session("OpenedChests")
			if ev.stoppedBy == "WAREHOUSE_FULL" then
				b.custom("WarehouseFull", { where = "chests" })
			end
		elseif ty == "AutoEquipped" then
			if (ev.changes or 0) > 0 then
				b.funnel("ChestOpen", "Equipped", `chest-{stats.chestsOpened or 0}`)
				b.firstDay("Equipped")
			end
		elseif ty == "AutoRepeatStopped" then
			b.custom("AutoRepeatStopped", { reason = tostring(ev.reason) })
			if ev.reason == "WAREHOUSE_FULL" then
				b.custom("WarehouseFull", { where = "autoRepeat" })
			end
		elseif ty == "DungeonUnlocked" then
			b.firstDay("NewDungeon")
		elseif ty == "Expanded" then
			b.firstDay("Expanded")
			if ev.expansionId == "exp_party" then
				b.firstDay("SecondParty")
			end
		elseif ty == "QuestClaimed" then
			b.firstDay("QuestClaimed")
		elseif ty == "QuestCompleted" then
			local q = master.quests[ev.questId]
			local period = state.quests and state.quests[ev.period]
			local done = 0
			for _, e in (period and period.entries) or {} do
				if e.done then
					done += 1
				end
			end
			b.custom("QuestCompleted", {
				period = tostring(ev.period),
				kind = if q then q.kind else "unknown",
				order = tostring(done),
			})
		elseif ty == "PlaytimeClaimed" then
			b.session("ClaimedPlaytime")
			-- まとめて受け取る（D-356）ので、minutes は受け取った段の分の一覧。段ごとに1件送る
			for _, minutes in ev.minutes or {} do
				b.custom("PlaytimeClaimed", { minutes = tostring(minutes) })
			end
		elseif ty == "LoginClaimed" then
			b.session("ClaimedLogin")
			b.custom("LoginClaimed", { day = tostring(ev.day or 0) })
		elseif ty == "HaulClaimed" then
			b.session("ClaimedHaul")
			b.custom("HaulClaimed", { runs = Analytics.band(A.bands.runs, ev.runs or 1) })
		elseif ty == "LevelUp" then
			local adv = state.adventurers and state.adventurers[ev.uid]
			if adv and adv.levelCap and ev.level >= adv.levelCap and (ev.from or 0) < adv.levelCap then
				b.custom("LevelCapReached", {
					days = b.days(),
					rebirths = tostring(adv.rebirthCount or 0),
				})
				b.firstDay("LevelCap")
			end
		elseif ty == "JobChanged" then
			b.custom("JobChanged", { from = tostring(ev.from), to = tostring(ev.to) })
		elseif ty == "Dismissed" then
			local n = 0
			for _ in state.adventurers or {} do
				n += 1
			end
			b.custom("Dismissed", { roster = Analytics.band(A.bands.roster, n) })
		elseif ty == "NotifyPromptMarked" then
			b.custom("NotifyPrompt", { stage = tostring(ev.stage) })
		end
	end

	-- 出来事のないコマンド
	if cmd then
		if cmd.type == "Equip" then
			b.funnel("ChestOpen", "Equipped", `chest-{stats.chestsOpened or 0}`)
			b.firstDay("Equipped")
		elseif cmd.type == "SetAutoRepeat" and cmd.dungeonId ~= nil then
			b.firstDay("AutoRepeatOn")
		elseif cmd.type == "HintSeen" then
			b.custom("HintShown", { hint = tostring(cmd.id) })
		elseif cmd.type == "SetSettings" then
			for _, k in Preferences.VOLUMES do
				if type(cmd[k]) == "number" then
					b.custom("SettingsChanged", { key = k, value = Analytics.band(A.bands.volume, cmd[k]) })
				end
			end
			for _, k in Preferences.SWITCHES do
				if cmd[k] ~= nil then
					b.custom("SettingsChanged", { key = k, value = if cmd[k] == true then "on" else "off" })
				end
			end
		end
	end

	-- 帰還の結果（D-391）：ダンジョンと結果ごとに1つ、値に回数
	for _, rk in resultOrder do
		local dungeon, result = string.match(rk, "^(.*)|(%a+)$")
		table.insert(b.out, {
			kind = "custom",
			name = "DungeonResult",
			fields = { dungeon = dungeon :: string, result = result :: string },
			value = results[rk],
		})
	end

	-- 経済：所持金が変わったら入りか出を1つ
	local delta = (state.gold or 0) - before.gold
	if delta ~= 0 then
		local E = A.economy
		local transaction = if cmd then E.byCommand[cmd.type] or E.other else E.advance
		table.insert(b.out, {
			kind = "economy",
			flow = if delta > 0 then "source" else "sink",
			currency = E.currency,
			amount = math.abs(delta),
			balance = state.gold or 0,
			transaction = transaction,
			sku = if cmd then tostring(cmd.type) else "Expedition",
		})
	end

	-- 経済：数えるアイテムの所持数が変わった分（購入・VIP・参加のお礼は上で記録済み）。使った数が需要になる
	for _, itemId in A.economy.items do
		local now = (state.items or {})[itemId] or 0
		local d = now - (before.items[itemId] or 0) - (granted[itemId] or 0)
		if d ~= 0 then
			local E = A.economy
			table.insert(b.out, {
				kind = "economy",
				flow = if d > 0 then "source" else "sink",
				currency = itemId,
				amount = math.abs(d),
				balance = now,
				transaction = if cmd then E.byCommand[cmd.type] or E.other else E.advance,
				sku = if cmd then tostring(cmd.type) else "Expedition",
			})
		end
	end

	return b.out
end

-- 入ったとき（サーバーがセッションを始めたあと）
function Analytics.onJoin(state: any, master: any, now: number, session: Session?): { any }
	local b = builder(state, master, { now = now, session = session })
	local t = state.tutorial
	if t and not t.done and (t.chapter or 0) == 0 then
		b.onboarding("Arrived")
		b.funnel("Entry", "Arrived", "entry")
	end
	b.session("Joined")
	return b.out
end

-- 抜けたとき（D-390 §4 の SessionEnded）。doing＝そのときの状態（サーバーが分かる範囲）
function Analytics.onLeave(state: any, master: any, now: number, sessionStartedAt: number): { any }
	local A = master.analytics
	local b = builder(state, master, { now = now })
	local minutes = math.max(0, now - sessionStartedAt) / 60
	local t = state.tutorial
	local progress
	if t and not t.done then
		progress = `tutorial{t.chapter or 0}`
	elseif not b.once["onb:FirstOwnDispatch"] and b.once["FirstDay:start"] then
		progress = "beforeOwnDispatch"
	else
		local days = math.max(0, now - (state.createdAt or now)) / 86400
		progress = if days < 1 then "day1" else "day2plus"
	end
	local doing
	if t and not t.done then
		doing = "tutorial"
	elseif state.hireSession then
		doing = "hiring"
	elseif state.rebirthSession then
		doing = "rebirth"
	else
		local waiting, out = 0, 0
		for _, p in state.parties or {} do
			local members = not Party.isEmpty(p)
			local busy = false
			for _, e in state.expeditions or {} do
				if e.partyIndex == p.index then
					busy = true
					break
				end
			end
			if busy then
				out += 1
			elseif members then
				waiting += 1
			end
		end
		doing = if waiting == 0 and out > 0 then "allOut" else "partyWaiting"
	end
	b.custom("SessionEnded", {
		minutes = Analytics.band(A.bands.sessionMinutes, minutes),
		progress = progress,
		doing = doing,
	})
	return b.out
end

-- 入ってからの場面を進める（端末の知らせ）。候補にない値と、後ろへ戻る知らせは nil
function Analytics.entryStage(current: string, stage: any, master: any): string?
	local list = master.analytics.entryStages
	local i = if type(stage) == "string" then table.find(list, stage) else nil
	return if i and i > (table.find(list, current) or 0) then stage else nil
end

-- 新しい人が、読み込み画面を終えて地図に着いた（Entry の最後の段）
function Analytics.mapReached(master: any): any
	local steps = master.analytics.funnels.Entry
	return { kind = "funnel", funnel = "Entry", step = #steps, name = steps[#steps], key = "entry" }
end

-- チュートリアルが終わった回で、入ってから stayMinutes[i] 分たった（Stay の i+1 段目）
function Analytics.stayed(i: number, master: any): any
	return { kind = "funnel", funnel = "Stay", step = i + 1, name = master.analytics.funnels.Stay[i + 1], key = "stay" }
end

-- 抜けたとき、入ってからの秒と場面（EntryEnded）。セーブの状態は使わない（読み終える前に抜けた人も数えるため）
function Analytics.entryEnded(seconds: number, stage: string, sawBook: boolean, master: any): any
	return {
		kind = "custom",
		name = "EntryEnded",
		fields = {
			seconds = Analytics.band(master.analytics.bands.entrySeconds, math.max(0, seconds)),
			stage = stage,
			style = if sawBook then "book" else "compass",
		},
	}
end

-- 自分で送り出すコマンド（Dispatch）の直前の目安の段（D-390 RiskyDispatch）。普通のダンジョンだけ。ほかは nil
-- サーバーが Game.execute の直前（advance のあと）に呼び、collect の opts.forecast に渡す
function Analytics.forecastBefore(state: any, command: any, master: any, now: number): string?
	if type(command) ~= "table" or command.type ~= "Dispatch" or not isNormalDungeon(command.dungeonId, master) then
		return nil
	end
	local ok, r = pcall(Game.query.forecast, state, command.partyIndex, command.dungeonId, master, now)
	if ok and r then
		return r.grade
	end
	return nil
end

-- 端末からの知らせ（Blocked：Track の RemoteEvent）。値が候補にないときは nil（送らない）
function Analytics.fromClient(name: string, payload: any, master: any): any?
	local A = master.analytics
	local def = A.customEvents[name]
	if def == nil or def.from ~= "client" or type(payload) ~= "table" then
		return nil
	end
	local allowed = A.clientValues[name] or {}
	local fields: { [string]: string } = {}
	for _, f in def.fields do
		local v = payload[f]
		if type(v) ~= "string" then
			return nil
		end
		if f == "dungeon" then
			if not isNormalDungeon(v, master) then
				return nil
			end
		elseif f == "product" then
			if master.products[v] == nil and master.passes[v] == nil then
				return nil
			end
		elseif allowed[f] == nil or not table.find(allowed[f], v) then
			return nil
		end
		fields[f] = v
	end
	return { kind = "custom", name = name, fields = fields }
end

-- 経済の記録を、同じ通貨・向き・取引・品ごとに1つへまとめる（pending に足す。残高は最後の値）。
-- サーバーが economyFlushSeconds ごとに pending を送って空にする
function Analytics.mergeEconomy(pending: { any }, record: any)
	for _, p in pending do
		if
			p.currency == record.currency
			and p.flow == record.flow
			and p.transaction == record.transaction
			and p.sku == record.sku
		then
			p.amount += record.amount
			p.balance = record.balance
			return
		end
	end
	table.insert(pending, table.clone(record))
end

export type Store = { visit: number, step: number, place: string }

-- Robux の入口のファネル（Purchase）。store はサーバーがその回だけ覚える。見るたび・買い終えたあとの次の1回から、新しい回にする
function Analytics.storeStep(store: Store, name: string, sessionKey: string, master: any): any
	local step = stepOf(master.analytics.funnels.Purchase, name)
	if step == 1 or store.visit == 0 or (step == 2 and store.step >= 3) then
		store.visit += 1
	end
	store.step = step
	-- 送る ID は「人の ID-この鍵」で50文字まで（Roblox の上限。超えると記録されない）。回の ID（GUID 36文字）は先だけ使う
	local short = string.sub((string.gsub(sessionKey, "-", "")), 1, 16)
	return { kind = "funnel", funnel = "Purchase", step = step, name = name, key = `buy-{short}-{store.visit}` }
end

-- 購入画面が閉じた（サーバーの PromptProductPurchaseFinished・PromptGamePassPurchaseFinished）
function Analytics.storeClosed(
	store: Store,
	productId: string,
	bought: boolean,
	sessionKey: string,
	master: any
): { any }
	local out: { any } = {
		{
			kind = "custom",
			name = "StoreClosed",
			fields = {
				place = store.place,
				product = productId,
				result = if bought then "bought" else "cancelled",
			},
		},
	}
	if bought then
		table.insert(out, Analytics.storeStep(store, "Bought", sessionKey, master))
	end
	return out
end

return Analytics
