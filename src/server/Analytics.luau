--!strict
-- 計測を Roblox の AnalyticsService へ送る（D-387・D-390。設計 docs/reports/Analytics_design.md §2）
-- 記録を作るのは core の Analytics（純粋な変換）。ここは記録を Roblox の呼び出しに写して送るだけ。
--
--   Analytics.new(master) → sender
--   sender:arrive(player)／entryStage(player, payload)／depart(player)  入ってから抜けるまでの秒と場面（EntryEnded。セーブを待たない）
--   sender:join(session)                         入ったとき（Session journey の回の ID を作る）
--   sender:track(session, before, events, opts)  コマンド・時間の進みのあと（before＝core の Analytics.snapshot）
--   sender:leave(session)                        抜けたとき（SessionEnded）
--   sender:fromClient(session, name, payload)    端末からの知らせ（Track の RemoteEvent。Blocked・StoreViewed など）
--   sender:promptClosed(session, productId, bought)  Roblox の購入画面が閉じた（Purchases）
-- 経済の記録は、同じ種類を economyFlushSeconds だけまとめてから送る（長押しのトレーニングで1分の枠を使い切らないため）
--
-- Studio では Roblox が受け取らないので、送らずに出力へ書く（[Analytics] で始まる行。作った記録を目で確かめる用）。
-- 送る量は1分に「perMinuteBase + perMinutePerPlayer × 人数」まで（Roblox の上限）。超えた分は捨てて、1分ごとに数を warn する。

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Core = require("@game/ReplicatedStorage/Core/Analytics")

local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

local Analytics = {}
Analytics.__index = Analytics

function Analytics.new(master: any)
	local self = setmetatable({}, Analytics)
	self.master = master
	self.studio = RunService:IsStudio()
	self.windowStart = os.clock()
	self.sent = 0
	self.dropped = 0
	self.entries = {} -- [Player] = { at, stage, book }
	return self
end

-- 項目を CustomField01〜03 に写す。順番は表の fields の順（独自のイベント）。それ以外の記録は名前の順
local function customFields(record: any, master: any): { [string]: string }?
	local f = record.fields
	if f == nil or next(f) == nil then
		return nil
	end
	local order: { string }
	local def = record.kind == "custom" and master.analytics.customEvents[record.name]
	if def then
		order = def.fields
	else
		order = {}
		for k in f do
			table.insert(order, k)
		end
		table.sort(order)
	end
	local out = {}
	for i, k in order do
		if FIELD_KEYS[i] and f[k] ~= nil then
			out[FIELD_KEYS[i]] = tostring(f[k])
		end
	end
	return out
end

-- 1分の枠に入るか（Roblox の上限：1分に 120 + 20 × 同時の人数）
function Analytics.allow(self: any): boolean
	local S = self.master.analytics.send
	local now = os.clock()
	if now - self.windowStart >= 60 then
		if self.dropped > 0 then
			warn(`[Analytics] 上限を超えたので {self.dropped} 件を捨てた（直前の1分）`)
		end
		self.windowStart = now
		self.sent = 0
		self.dropped = 0
	end
	local limit = S.perMinuteBase + S.perMinutePerPlayer * #Players:GetPlayers()
	if self.sent >= limit then
		self.dropped += 1
		return false
	end
	self.sent += 1
	return true
end

local function describe(record: any): string
	local parts = {}
	for k, v in record do
		if k ~= "kind" and k ~= "fields" then
			table.insert(parts, `{k}={tostring(v)}`)
		end
	end
	for k, v in record.fields or {} do
		table.insert(parts, `{k}:{tostring(v)}`)
	end
	table.sort(parts)
	return `{record.kind} {table.concat(parts, " ")}`
end

-- 記録1つを Roblox へ。回の ID は人の ID を前に付けて、ほかの人と重ならないようにする
function Analytics.sendOne(self: any, player: Player, record: any)
	if not self:allow() then
		return
	end
	if self.studio then
		print(`[Analytics] {player.Name} {describe(record)}`)
		return
	end
	local fields = customFields(record, self.master)
	local uid = tostring(player.UserId)
	local kind = record.kind
	if kind == "onboarding" then
		AnalyticsService:LogOnboardingFunnelStepEvent(player, record.step, record.name, fields)
	elseif kind == "funnel" then
		AnalyticsService:LogFunnelStepEvent(
			player,
			record.funnel,
			`{uid}-{record.key}`,
			record.step,
			record.name,
			fields
		)
	elseif kind == "journey" then
		-- 1人1回の journey は人ごとに決まった ID、遊ぶたびの journey は回の ID
		local sid = if record.session then `{uid}-{record.session}` else `{uid}-{record.journey}`
		AnalyticsService:LogJourneyEvent(player, record.journey, record.node, sid, fields)
	elseif kind == "progression" then
		if record.status == "start" then
			AnalyticsService:LogProgressionStartEvent(player, record.path, record.level, record.levelName, fields)
		elseif record.status == "complete" then
			AnalyticsService:LogProgressionCompleteEvent(player, record.path, record.level, record.levelName, fields)
		else
			AnalyticsService:LogProgressionFailEvent(player, record.path, record.level, record.levelName, fields)
		end
	elseif kind == "economy" then
		local flow = if record.flow == "source"
			then Enum.AnalyticsEconomyFlowType.Source
			else Enum.AnalyticsEconomyFlowType.Sink
		local tx = (Enum.AnalyticsEconomyTransactionType :: any)[record.transaction]
		AnalyticsService:LogEconomyEvent(
			player,
			flow,
			record.currency,
			record.amount,
			record.balance,
			if tx then tx.Name else record.transaction,
			record.sku,
			fields
		)
	elseif kind == "custom" then
		AnalyticsService:LogCustomEvent(player, record.name, record.value or 1, fields)
	end
end

-- 記録の一覧を送る。1つ失敗してもほかは送る（計測の失敗でゲームを止めない）
function Analytics.send(self: any, player: Player, records: { any })
	for _, r in records do
		local ok, err = pcall(self.sendOne, self, player, r)
		if not ok then
			warn(`[Analytics] 送れなかった（{r.kind} {tostring(r.name or r.node or r.levelName)}）：{err}`)
		end
	end
end

-- 入った（セーブを読む前）
function Analytics.arrive(self: any, player: Player)
	if self.entries[player] == nil then
		self.entries[player] = { at = os.clock(), stage = self.master.analytics.entryStages[1], book = false }
	end
end

-- 端末の読み込み画面が次の場面へ進んだ（Track の Loading）
function Analytics.entryStage(self: any, player: Player, payload: any)
	local e = self.entries[player]
	local stage = e and type(payload) == "table" and Core.entryStage(e.stage, payload.stage, self.master)
	if stage then
		e.stage = stage
		e.book = e.book or stage == "book"
		self:mapReached(player)
	end
end

-- 新しい人が地図に着いていれば Entry の最後の段を送る（着いた知らせと join のどちらが先でもよい。1回だけ）
function Analytics.mapReached(self: any, player: Player)
	local e = self.entries[player]
	local stages = self.master.analytics.entryStages
	if e and e.new and not e.mapSent and e.stage == stages[#stages] then
		e.mapSent = true
		self:send(player, { Core.mapReached(self.master) })
	end
end

-- チュートリアルが終わった：入ってから stayMinutes 分のあとも遊んでいたら Stay の段を送る
function Analytics.watchStay(self: any, session: any, a: any)
	local e = self.entries[session.player]
	local elapsed = if e then os.clock() - e.at else 0
	for i, minutes in self.master.analytics.stayMinutes do
		task.delay(math.max(0, minutes * 60 - elapsed), function()
			if session.analytics == a then -- 抜けたら送らない
				self:send(session.player, { Core.stayed(i, self.master) })
			end
		end)
	end
end

-- 抜けた（セーブを読み終えていなくても送る）
function Analytics.depart(self: any, player: Player)
	local e = self.entries[player]
	if e then
		self.entries[player] = nil
		self:send(player, { Core.entryEnded(os.clock() - e.at, e.stage, e.book, self.master) })
	end
end

function Analytics.join(self: any, session: any)
	session.analytics = {
		journey = { key = HttpService:GenerateGUID(false), sent = {} },
		startedAt = os.time(),
		clientTimes = {},
		economy = {}, -- まとめている経済の記録（Core.mergeEconomy）
		store = { visit = 0, step = 0, place = "unknown" }, -- Robux の入口のファネル（Core.storeStep）
	}
	local ok, records = pcall(Core.onJoin, session.state, self.master, os.time(), session.analytics.journey)
	if ok then
		self:send(session.player, records)
		local e = self.entries[session.player]
		for _, r in records do
			if e and r.kind == "funnel" and r.funnel == "Entry" then
				e.new = true
				self:mapReached(session.player)
			end
		end
	else
		warn(`[Analytics] 入ったときの記録を作れなかった（{session.userId}）：{records}`)
	end
end

-- まとめた経済の記録を送って空にする
function Analytics.flushEconomy(self: any, session: any, a: any)
	local list = a.economy
	a.economy = {}
	a.flushing = false
	self:send(session.player, list)
end

-- 経済の記録はまとめ、ほかはすぐ送る
function Analytics.dispatch(self: any, session: any, a: any, records: { any })
	local now = {}
	for _, r in records do
		if r.kind == "economy" then
			Core.mergeEconomy(a.economy, r)
		else
			table.insert(now, r)
		end
	end
	self:send(session.player, now)
	for _, r in now do
		if r.kind == "funnel" and r.funnel == "Stay" then
			self:watchStay(session, a)
		end
	end
	if #a.economy > 0 and not a.flushing then
		a.flushing = true
		task.delay(self.master.analytics.send.economyFlushSeconds, function()
			if session.analytics == a then -- 抜けたあとは leave が送り終えている
				self:flushEconomy(session, a)
			end
		end)
	end
end

-- opts：{ command?, forecast? }（forecast は Core.forecastBefore を Game.execute の直前に呼んだ値）
function Analytics.track(self: any, session: any, before: any, events: { any }, opts: any?)
	local a = session.analytics
	if a == nil then
		return
	end
	local o = opts or {}
	local ok, records = pcall(Core.collect, before, session.state, events, self.master, {
		now = os.time(),
		command = o.command,
		session = a.journey,
		forecast = o.forecast,
	})
	if ok then
		self:dispatch(session, a, records)
	else
		warn(`[Analytics] 記録を作れなかった（{session.userId}）：{records}`)
	end
end

function Analytics.leave(self: any, session: any)
	local a = session.analytics
	if a == nil then
		return
	end
	session.analytics = nil
	self:flushEconomy(session, a)
	local ok, records = pcall(Core.onLeave, session.state, self.master, os.time(), a.startedAt)
	if ok then
		self:send(session.player, records)
	else
		warn(`[Analytics] 抜けたときの記録を作れなかった（{session.userId}）：{records}`)
	end
end

-- 端末からの知らせ。1人1分に clientPerMinute 回まで。値は core が候補と照らす（候補にない値は捨てる）
function Analytics.fromClient(self: any, session: any, name: any, payload: any)
	local a = session.analytics
	if a == nil or type(name) ~= "string" then
		return
	end
	local now = os.clock()
	local kept = {}
	for _, t in a.clientTimes do
		if now - t < 60 then
			table.insert(kept, t)
		end
	end
	a.clientTimes = kept
	if #kept >= self.master.analytics.send.clientPerMinute then
		return
	end
	table.insert(kept, now)
	local record = Core.fromClient(name, payload, self.master)
	if record then
		self:send(session.player, { record })
		if name == "StoreViewed" or name == "StorePrompted" then
			a.store.place = record.fields.place
			local step = if name == "StoreViewed" then "Viewed" else "Prompted"
			self:send(session.player, { Core.storeStep(a.store, step, a.journey.key, self.master) })
		end
	end
end

-- Roblox の購入画面が閉じた。買ったか、やめたか
function Analytics.promptClosed(self: any, session: any, productId: string, bought: boolean)
	local a = session.analytics
	if a then
		self:send(session.player, Core.storeClosed(a.store, productId, bought, a.journey.key, self.master))
	end
end

return Analytics
