--!strict
-- 宝箱の演出のバッジ（ChestFxWorlds の badgeId）。BadgeService を呼ぶのはここだけ。
--   - どれを付けるかは core の ChestFx.badgesFor が、保存された「見た記録」から決める。端末の合図は「今付けてよい」だけを表す。
--   - 付けた記録は保存しない。持っているかは Roblox に聞く。付けそこねた分は、次に入ったときに拾う（自分で消した人にも、また付く）。
--   - 失敗してもゲームは止めない。画面にも出さない。

local BadgeService = game:GetService("BadgeService")

local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Config = require("./Config")

local Badges = {}
Badges.__index = Badges

type Job = { done: { [number]: boolean }, checked: boolean, busy: boolean, again: boolean }

function Badges.new(sessions: any)
	local self = setmetatable({}, Badges)
	self.sessions = sessions
	-- 接続ごとの記録（抜けたら消える）。done：もう付いている、またはこの接続の間はやり直さない
	self.jobs = setmetatable({}, { __mode = "k" }) :: { [any]: Job }
	self.enabled = {} :: { [number]: boolean } -- 有効だと確かめたバッジ（サーバーごと）
	return self
end

-- 失敗したら、間をあけてやり直す。抜けていたらやめる
local function retry(alive: () -> boolean, call: () -> any): (boolean, any)
	local ok, result = pcall(call)
	for _, seconds in Config.badgeRetrySeconds do
		if ok then
			break
		end
		task.wait(seconds)
		if not alive() then
			return false, "left"
		end
		ok, result = pcall(call)
	end
	return ok, result
end

local function work(self: any, session: any, job: Job)
	local function alive(): boolean
		return self.sessions:get(session.player) == session
	end
	local ids = ChestFx.badgesFor(session.state, self.sessions:masterOf(session))
	if #ids == 0 then
		return
	end
	-- 前に付いた分は、接続につき1回だけまとめて調べる
	if not job.checked then
		local ok, owned = retry(alive, function()
			return BadgeService:GetUserBadgesAsync(session.userId, ids)
		end)
		if not ok then
			return
		end
		job.checked = true
		for _, b in owned do
			job.done[b.BadgeId] = true
		end
	end
	for _, id in ids do
		if job.done[id] then
			continue
		end
		if not self.enabled[id] then
			local ok, info = retry(alive, function()
				return BadgeService:GetBadgeInfoAsync(id)
			end)
			if not ok or not info.IsEnabled then
				continue -- まだ公開していないバッジ
			end
			self.enabled[id] = true
		end
		if not alive() then
			return
		end
		local ok, result = retry(alive, function()
			return BadgeService:AwardBadgeAsync(session.userId, id)
		end)
		if ok then
			job.done[id] = true
			if not result then
				warn(`[Badges] 付けられなかった（{session.userId}、{id}）`)
			end
		elseif alive() then
			warn(`[Badges] 付ける処理でエラー（{session.userId}、{id}）：{result}`)
		end
	end
end

-- 見た記録にあって、まだ持っていないバッジを付ける。入ったときと、演出を見終わったときに呼ぶ
function Badges.sync(self: any, session: any)
	if not Config.badgeUniverses[game.GameId] or next(session.state.chestWorlds.seen) == nil then
		return
	end
	local job: Job = self.jobs[session]
	if job == nil then
		job = { done = {}, checked = false, busy = false, again = false }
		self.jobs[session] = job
	end
	if job.busy then
		job.again = true -- 処理中に次の合図が来たら、終わってからもう一度見る
		return
	end
	job.busy = true
	task.spawn(function()
		repeat
			job.again = false
			local ok, err = pcall(work, self, session, job)
			if not ok then
				warn(`[Badges] エラー（{session.userId}）：{err}`)
			end
		until not job.again
		job.busy = false
	end)
end

return Badges
