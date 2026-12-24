--!strict
-- 通信（11章 §4、D-101・D-103）
--   Command（RemoteFunction）：コマンドを受けて検証 → advance → execute。Sync は全体と連番を返す
--   Query（RemoteFunction）：読み取り専用の問い合わせ。状態の要約で隠している乱数の元（seed）から作るもの（旅の商人の品：D-152）を
--     サーバーで計算して返す。状態は変えない
--   StateChanged（RemoteEvent）：参加時は全体、以後は前回送った要約との差分と連番
--   定期の時間経過：帰還・自動再派遣が起きたら差分を送る
--   サーバーの都合で状態を変えたとき（紹介の報酬など：reason = "server"）も差分を送る
--   Track（RemoteEvent）：端末からの計測の知らせ（D-390 Blocked）。状態は変えない。値は core の Analytics.fromClient が候補と照らす
--   コマンド・時間経過のあと、出来事を計測に渡す（sessions.analytics：D-387）

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnalyticsCore = require("@game/ReplicatedStorage/Core/Analytics")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Protocol = require("@game/ReplicatedStorage/Core/Protocol")
local Config = require("./Config")
local Ads = require("./Ads")
local Badges = require("./Badges")
local Community = require("./Community")

local Network = {}

local function concat(a: { any }, b: { any }): { any }
	local out = table.clone(a)
	for _, x in b do
		table.insert(out, x)
	end
	return out
end

function Network.start(sessions: any)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local commandRemote = remotes:WaitForChild("Command") :: RemoteFunction
	local stateRemote = remotes:WaitForChild("StateChanged") :: RemoteEvent
	local queryRemote = remotes:WaitForChild("Query") :: RemoteFunction
	local trackRemote = remotes:WaitForChild("Track") :: RemoteEvent

	local badges = Badges.new(sessions)

	-- 端末からの計測の知らせ（D-390）。状態は変えない
	trackRemote.OnServerEvent:Connect(function(player: Player, name: any, payload: any)
		if name == "Loading" then -- 読み込み画面の場面。セーブを読み終える前にも届く
			sessions.analytics:entryStage(player, payload)
			return
		end
		local session = sessions:get(player)
		if session and name == "WorldSeen" then -- 宝箱の演出を見終わった（バッジを付けてよい合図）
			badges:sync(session)
		elseif session then
			sessions.analytics:fromClient(session, name, payload)
		end
	end)

	-- 読み取り専用の問い合わせ（seed を渡さずに、seed から作るものだけを返す）
	queryRemote.OnServerInvoke = function(player: Player, q: any): any
		local session = sessions:get(player)
		if session == nil or type(q) ~= "table" then
			return nil
		end
		if q.kind == "merchant" and type(q.eventSlot) == "number" then
			local ok, r = pcall(Game.query.merchant, session.state, q.eventSlot, os.time(), sessions:masterOf(session))
			return if ok then r else nil
		end
		-- レイドのボスの HP も seed から作る（D-152）。出発済みのダメージは要約の raid にある
		if q.kind == "raid" and type(q.eventSlot) == "number" then
			local ok, r = pcall(Game.query.raid, session.state, q.eventSlot, sessions:masterOf(session))
			return if ok then r else nil
		end
		return nil
	end

	-- 状態を通知する。load は全体、それ以外は差分（変化も events もなければ送らない）
	local function push(session: any, reason: string, events: { any })
		local view = Protocol.view(session.state, sessions:masterOf(session))
		local redacted = Protocol.redactEvents(events)
		if reason == "load" or session.lastView == nil then
			session.seq += 1
			session.lastView = view
			stateRemote:FireClient(session.player, {
				reason = "load",
				seq = session.seq,
				view = view,
				events = redacted,
				serverTime = os.time(),
				overrides = session.overrides, -- A/B テストの上書き（D-389）。端末も同じ値で表示を計算する
			})
			return
		end
		local patch = Protocol.diff(session.lastView, view)
		if #patch == 0 and #redacted == 0 then
			return
		end
		local baseSeq = session.seq
		session.seq += 1
		session.lastView = view
		stateRemote:FireClient(session.player, {
			reason = reason,
			seq = session.seq,
			baseSeq = baseSeq,
			patch = patch,
			events = redacted,
			serverTime = os.time(),
		})
	end

	sessions.onLoaded = function(session: any, offlineEvents: { any })
		push(session, "load", offlineEvents)
		badges:sync(session) -- 前に見た分・付けそこねた分
	end
	sessions.onChanged = function(session: any, events: { any })
		push(session, "server", events)
	end
	-- 管理者モード（D-306）で状態を変えたとき。データの初期化（full）は全体を送り直す
	sessions.onAdminChanged = function(session: any, full: boolean)
		if full then
			session.lastView = nil
		end
		push(session, if full then "load" else "server", {})
	end

	-- 送りすぎの制限（1人あたり1秒に commandRateLimit 回）
	local function rateLimited(session: any): boolean
		local now = os.clock()
		local kept = {}
		for _, t in session.commandTimes do
			if now - t < 1 then
				table.insert(kept, t)
			end
		end
		session.commandTimes = kept
		if #kept >= Config.commandRateLimit then
			return true
		end
		table.insert(kept, now)
		return false
	end

	commandRemote.OnServerInvoke = function(player: Player, command: any): any
		local session = sessions:get(player)
		if session == nil then
			return { ok = false, error = "NOT_READY" }
		end
		if rateLimited(session) then
			return { ok = false, error = "RATE_LIMITED" }
		end
		if type(command) == "table" and command.type == "Sync" then
			return { ok = true, seq = session.seq, view = session.lastView, overrides = session.overrides }
		end
		-- 広告を見る（D-512）：見ている間（最長30秒ほど）待つので、ほかのコマンドを止めないよう順番を取らない
		if type(command) == "table" and command.type == "WatchAd" then
			return Ads.watch(player, session, sessions:masterOf(session))
		end
		local valid, reason = Protocol.validateCommand(command)
		if not valid then
			return { ok = false, error = "BAD_REQUEST", detail = reason }
		end
		-- コミュニティ参加のお礼（D-462）：参加しているかを Roblox に確かめておく（待ちが入るので、順番を取る前に）
		local inCommunity: boolean? = nil
		if command.type == "ClaimCommunity" then
			inCommunity = Community.isMember(player.UserId, sessions:masterOf(session).engage.communityGroupId)
		end
		-- 1人のコマンドは1つずつ処理する（11章 §4.4）
		while session.busy do
			task.wait()
		end
		if sessions:get(player) ~= session then
			return { ok = false, error = "NOT_READY" }
		end
		session.busy = true
		local ok, resultOrErr = pcall(function()
			-- 同じサーバーにいる友達の数を ctx.friendCount に入れる（D-157。ClaimFriendReward が読む）
			local ctx = sessions:ctxFor(session, true)
			ctx.inCommunity = inCommunity
			local before = AnalyticsCore.snapshot(session.state)
			local advanced = Game.advance(session.state, ctx)
			local forecast = AnalyticsCore.forecastBefore(session.state, command, ctx.master, ctx.now) -- D-390 RiskyDispatch
			local result = Game.execute(session.state, command, ctx)
			return { advanced = advanced, result = result, before = before, forecast = forecast }
		end)
		session.busy = false
		if not ok then
			warn(`[Network] コマンドの処理でエラー（{player.UserId}、{command.type}）：{resultOrErr}`)
			return { ok = false, error = "SERVER_ERROR" }
		end

		local result = resultOrErr.result
		local events = concat(resultOrErr.advanced, result.events or {})
		push(session, "command", events)
		-- 計測（D-387）。うまくいかなかったコマンドも、時間が進んだ分の出来事は送る
		sessions.analytics:track(session, resultOrErr.before, events, {
			command = if result.ok then command else nil,
			forecast = resultOrErr.forecast,
		})
		sessions:checkReferral(session) -- 紹介の進み具合に届いたか（D-192）
		-- seq：このコマンドの後の状態の番号。クライアントはここまで届くのを待つ（sendAndWait）
		return {
			ok = result.ok,
			error = result.error,
			events = Protocol.redactEvents(result.events or {}),
			seq = session.seq,
		}
	end

	-- 定期の時間経過（11章 §2）
	task.spawn(function()
		while true do
			task.wait(Config.advanceIntervalSeconds)
			for _, session in sessions.sessions do
				if not session.busy then
					session.busy = true
					local before = AnalyticsCore.snapshot(session.state)
					local ok, eventsOrErr = pcall(Game.advance, session.state, sessions:ctxFor(session, true))
					session.busy = false
					if not ok then
						warn(`[Network] 時間経過の処理でエラー（{session.userId}）：{eventsOrErr}`)
					elseif #eventsOrErr > 0 then
						push(session, "advance", eventsOrErr)
						sessions.analytics:track(session, before, eventsOrErr) -- 計測（D-387）
						sessions:checkReferral(session) -- 紹介の進み具合に届いたか（D-192）
					end
				end
			end
		end
	end)
end

return Network
