--!strict
-- 管理者モード（D-306、11章 §9）。開発・確認のための道具で、プレイヤーのコマンド（Protocol）とは別の入口にする。
--   入口：ReplicatedStorage.Remotes.Admin（RemoteFunction）。{ op = "...", ... } を受けて { ok, result?, error? } を返す。
--   使える人（サーバーで毎回確かめる。端末からの申告は信じない）：
--     - Roblox Studio のテストプレイ（RunService:IsStudio()）
--     - Config.adminUserIds に登録したプレイヤー（ServerScriptService にあるので端末からは見えない）
--   それ以外の人の呼び出しは何もせず nil を返す（ボタンを出すかの問い合わせ hello 以外は警告を出す）。
--   Claude（Studio の MCP）からも、テストプレイ中の Client で Remotes.Admin:InvokeServer({ op = "setGold", gold = 99999 }) のように呼べる。
--
-- 操作（足すときは ops に1つ足し、端末の AdminTool にボタンを足す）：
--   hello                          管理者なら { gold? } を返す（端末が ⚙ ボタンを出すかを決める。読み込み前でも答え、gold は読み込み後だけ）
--   setGold { gold }               所持金を gold にする（0〜MAX_GOLD の整数）
--   resetData                      自分のデータを新規と同じ状態に戻す（乱数の元も引き直す）。すぐ保存する
--   forceEvent { kind }            今の時間帯にマップイベントを出す（"raid" / "rareDungeon"）。そのプレイヤーだけ（MapEvent.force）
--   forceSmith                     伝説の鍛冶屋を今の時間帯に出し、強化石を SMITH_STONES 個足す（公開の設定 smithOpen がオフでも出る。
--                                  解放の扱いにはしないので、自然に出ることはない：D-484）
--   readyRebirth                   パーティ1の先頭を上限レベルにし、見た目維持・変更ポーションを3個ずつ足す（転生の確かめ用：D-322）
--   addManuals                     職業の指南書（kind = "potion_job"）を全職1冊ずつ足す（転職の画面の確かめ用：D-449・D-450）
--   fillPost                       受け取り箱に見本の4件（Adventure・Raid・Friend・Login のユニーク）を入れる（Post の画面の確かめ用：D-356）
--   raidResult { defeated }        参加したレイドを終わらせる。defeated なら受け取り待ちの宝箱を2つ（討伐のウィンドウ）、でなければ倒せなかった（失敗の札）（D-356）
--   loginDue                       今日のログインボーナスをまだ受け取っていない状態に戻す（ホームの Login ボタンの確かめ用：D-356）
--   addPlaytime { minutes, fresh? } 今日のプレイ時間を minutes 分足し、届いた段を受け取れるようにする。fresh なら今日の分を0から（プレイ時間の画面の確かめ用：D-356）
--   loadState { json }             セーブ（state の JSON）に差し替える（MR-5 のテストプレイ用。自動プレイの途中の状態を読む）。
--                                  初めて差し替えるときだけ、今のセーブを DataStore の別の鍵（…_adminBackup）に控える。すぐ保存する。Claude（MCP）専用で ⚙ の面には出さない
--   restoreState                   控えたセーブに戻す（控えは消さない）。すぐ保存する
--   listAdventurers                冒険者の uid・名前・職・ユニーク・Lv の一覧（Claude（MCP）専用で ⚙ の面には出さない）
--   setMastered { uid, jobId }     冒険者に職の習得の印を付ける（上位ジョブへの転職の確かめ用：D-449・D-452）。Claude（MCP）専用
--   fakeFriends { count, left? }    同じサーバーにフレンドが count 人いることにする（0 で戻す）。left（秒）があればフレンドの宝箱の時計を
--                                  残り left 秒にする（Studio の1人の再生でフレンドの宝箱を確かめる用：D-430）。Claude（MCP）専用で ⚙ の面には出さない

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local MapEvent = require("@game/ReplicatedStorage/Core/MapEvent")
local Calendar = require("@game/ReplicatedStorage/Core/Calendar")
local Inbox = require("@game/ReplicatedStorage/Core/Inbox")
local Migration = require("@game/ReplicatedStorage/Core/Migration")
local Playtime = require("@game/ReplicatedStorage/Core/Playtime")
local Config = require("./Config")

local Admin = {}

local MAX_GOLD = 1e12 -- 所持金の上限（DataStore と表示が壊れない範囲）
local RATE_LIMIT = 5 -- 1人あたり1秒の上限
local EVENT_KINDS = { raid = "mev_raid", rareDungeon = "mev_rare_dungeon" } -- 出せるマップイベント（端末の語 → マスターデータの id）

local SMITH_STONES = 20 -- forceSmith で足す強化石（4回の来訪ぶん）

-- 管理者か（サーバーだけで判定する）
function Admin.isAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	return Config.adminUserIds[player.UserId] == true
end

type Op = (session: any, req: any, sessions: any) -> (any, string?)

local ops: { [string]: Op } = {}

ops.setGold = function(session, req)
	local g = req.gold
	if type(g) ~= "number" or g ~= g or g ~= math.floor(g) or g < 0 or g > MAX_GOLD then
		return nil, "BAD_GOLD"
	end
	session.state.gold = g
	return { gold = g }
end

ops.resetData = function(session, _req, sessions)
	-- 新規プレイヤーと同じ作り方（PlayerSessions の新規と同じく、乱数の元はここで Random から引く）
	local seed = Random.new():NextInteger(1, 2 ^ 31 - 1)
	session.state = Game.newState(sessions.master, seed, os.time(), { tutorial = true }) -- チュートリアルから（D-372）
	return { gold = session.state.gold }
end

ops.readyRebirth = function(session)
	local st = session.state
	local uid = st.parties[1] and st.parties[1].slots[1]
	local adv = uid and st.adventurers[uid]
	if not adv then
		return nil, "NO_ADVENTURER"
	end
	adv.level = adv.levelCap
	st.items.itm_potion_appearance_keep = (st.items.itm_potion_appearance_keep or 0) + 3
	st.items.itm_potion_appearance_change = (st.items.itm_potion_appearance_change or 0) + 3
	return { uid = uid, level = adv.level }
end

ops.addManuals = function(session, _req, sessions)
	local n = 0
	for id, item in sessions.master.items do
		if item.kind == "potion_job" then
			session.state.items[id] = (session.state.items[id] or 0) + 1
			n += 1
		end
	end
	return { count = n }
end

ops.listAdventurers = function(session)
	local out = {}
	for uid, a in session.state.adventurers do
		table.insert(out, { uid = uid, name = a.name, jobId = a.jobId, uniqueId = a.uniqueId, level = a.level })
	end
	return out
end

ops.setMastered = function(session, req, sessions)
	local adv = type(req.uid) == "string" and session.state.adventurers[req.uid] or nil
	if adv == nil then
		return nil, "NO_ADVENTURER"
	end
	if type(req.jobId) ~= "string" or sessions.master.jobs[req.jobId] == nil then
		return nil, "BAD_JOB"
	end
	adv.mastered = adv.mastered or {}
	adv.mastered[req.jobId] = true
	return { uid = req.uid, jobId = req.jobId }
end

ops.fillPost = function(session, _req, sessions)
	local st, now, m = session.state, os.time(), sessions.master
	local function noRng(): any
		error("fillPost：乱数は使わない")
	end
	local pile = m.dungeonList[1].id
	Inbox.push(
		st,
		"expedition",
		now,
		{ chests = { { pileKey = pile, rank = 1, count = 12 }, { pileKey = pile, rank = 3, count = 2 } } },
		noRng,
		m
	)
	Inbox.push(st, "raid", now, { chests = { { pileKey = "special:raid", rank = 3, count = 1 } } }, noRng, m)
	Inbox.push(st, "referral", now, m.K.referralRewards.inviter, noRng, m)
	local u = m.loginUniques[1]
	if u then
		Inbox.push(st, "login", now, nil, noRng, m, u.id)
	end
	return { count = #st.inbox }
end

ops.addPlaytime = function(session, req, sessions)
	local m = req.minutes
	if type(m) ~= "number" or m ~= m or m <= 0 or m > 24 * 60 then
		return nil, "BAD_MINUTES"
	end
	local st, now = session.state, os.time()
	Playtime.advance(st, now, now, sessions.master, {}) -- 今日にそろえる
	if req.fresh == true then
		st.playtime.seconds, st.playtime.claimedSteps, st.playtime.reachedSteps = 0, 0, 0
	end
	st.playtime.seconds = math.min(st.playtime.seconds + math.floor(m * 60), sessions.master.K.playtimeDailyCapSeconds)
	Playtime.advance(st, now, now, sessions.master, {})
	return { seconds = st.playtime.seconds, reached = st.playtime.reachedSteps }
end

ops.loginDue = function(session)
	local L = session.state.login
	if L.cycle > 1 then
		return nil, "LOGIN_FINISHED"
	end
	local today = Calendar.dayIndex(os.time())
	L.lastDayIndex = today - 1
	L.notifiedDayIndex = today -- 知らせ直さない（カレンダーを自動では出さず、ボタンから開く）
	return { day = L.day }
end

ops.raidResult = function(session, req, sessions)
	local st, now = session.state, os.time()
	local slot = MapEvent.currentSlot(now, sessions.master, st) - 1 -- 過ぎた時間帯（マップには出ていない）
	st.raid = { eventSlot = slot, hp = 100, damage = 0, defeated = false, parties = { 1 }, arrived = 1 }
	if req.defeated == true then
		st.raid.damage, st.raid.defeated = 101, true
		st.raidPending = { eventSlot = slot, count = 2 }
	end
	return { eventSlot = slot }
end

-- 控えの鍵（ふだんのセーブの鍵に _adminBackup を付けたもの。同じ DataStore）
local function backupStore(): (DataStore, string)
	return DataStoreService:GetDataStore(Config.dataStoreName), Config.keyPrefix
end

ops.loadState = function(session, req, sessions)
	if type(req.json) ~= "string" then
		return nil, "BAD_JSON"
	end
	local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, req.json)
	if not okDecode or type(decoded) ~= "table" then
		return nil, "BAD_JSON"
	end
	local state = Migration.migrate(decoded, sessions.master)
	local store, prefix = backupStore()
	local key = prefix .. tostring(session.userId) .. "_adminBackup"
	if store:GetAsync(key) == nil then
		store:SetAsync(key, { state = session.state, savedAt = os.time() })
	end
	session.state = state
	return { gold = state.gold, version = state.version }
end

ops.restoreState = function(session, _req, sessions)
	local store, prefix = backupStore()
	local rec = store:GetAsync(prefix .. tostring(session.userId) .. "_adminBackup")
	if type(rec) ~= "table" or type(rec.state) ~= "table" then
		return nil, "NO_BACKUP"
	end
	session.state = Migration.migrate(rec.state, sessions.master)
	return { gold = session.state.gold }
end

ops.fakeFriends = function(session, req, sessions)
	local n = req.count
	if type(n) ~= "number" or n ~= n or n < 0 or n > 8 then
		return nil, "BAD_COUNT"
	end
	sessions.friends:setFake(session.userId, math.floor(n))
	if type(req.left) == "number" and req.left == req.left then
		local iv = sessions.master.K.friendRewardIntervalSeconds
		session.state.friend.progress = math.clamp(iv - req.left, 0, iv)
	end
	return { count = sessions.friends:count(session.userId), progress = session.state.friend.progress }
end

ops.forceEvent = function(session, req, sessions)
	local kindId = if type(req.kind) == "string" then EVENT_KINDS[req.kind] else nil
	if kindId == nil then
		return nil, "BAD_KIND"
	end
	local ev = MapEvent.force(session.state, kindId, os.time(), sessions.master)
	return { kind = ev.kind, eventSlot = ev.eventSlot, closeAt = ev.closeAt, placeId = ev.placeId }
end

ops.forceSmith = function(session, _req, sessions)
	local st, m = session.state, sessions.master
	local S = m.K.smith
	local ev = MapEvent.force(st, S.kindId, os.time(), m)
	st.items[S.stoneItemId] = (st.items[S.stoneItemId] or 0) + SMITH_STONES
	return { eventSlot = ev.eventSlot, closeAt = ev.closeAt, placeId = ev.placeId, stones = st.items[S.stoneItemId] }
end

-- sessions：PlayerSessions。変えたあとは sessions.onAdminChanged(session, full) で端末へ知らせる（Network が入れる）
function Admin.start(sessions: any)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Admin") :: RemoteFunction
	local calls: { [number]: { number } } = {}

	local function rateLimited(userId: number): boolean
		local now = os.clock()
		local kept = {}
		for _, t in calls[userId] or {} do
			if now - t < 1 then
				table.insert(kept, t)
			end
		end
		if #kept >= RATE_LIMIT then
			calls[userId] = kept
			return true
		end
		table.insert(kept, now)
		calls[userId] = kept
		return false
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		calls[player.UserId] = nil
	end)

	remote.OnServerInvoke = function(player: Player, req: any): any
		local op = if type(req) == "table" and type(req.op) == "string" then req.op else nil
		if not Admin.isAdmin(player) then
			if op ~= "hello" then
				warn(`[Admin] 権限のない呼び出しを拒否（{player.UserId}、{tostring(op)}）`)
			end
			return nil
		end
		if op == "hello" then
			local s = sessions:get(player)
			return { ok = true, result = { gold = if s then s.state.gold else nil } }
		end
		local fn = if op then ops[op] else nil
		if fn == nil then
			return { ok = false, error = "BAD_REQUEST" }
		end
		if rateLimited(player.UserId) then
			return { ok = false, error = "RATE_LIMITED" }
		end
		local session = sessions:get(player)
		if session == nil then
			return { ok = false, error = "NOT_READY" }
		end
		-- コマンド・時間経過と重ねない（Network と同じ busy を使う）
		while session.busy do
			task.wait()
		end
		if sessions:get(player) ~= session then
			return { ok = false, error = "NOT_READY" }
		end
		session.busy = true
		local ok, result, err = pcall(fn, session, req, sessions)
		session.busy = false
		if not ok then
			warn(`[Admin] {op} でエラー（{player.UserId}）：{result}`)
			return { ok = false, error = "SERVER_ERROR" }
		end
		if err then
			return { ok = false, error = err }
		end
		print(`[Admin] {player.Name}（{player.UserId}）が {op} を実行`)
		local full = op == "resetData" or op == "loadState" or op == "restoreState"
		if full then
			sessions:saveNow(session)
		end
		if sessions.onAdminChanged then
			sessions.onAdminChanged(session, full)
		end
		return { ok = true, result = result }
	end
end

return Admin
