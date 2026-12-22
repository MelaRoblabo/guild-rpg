--!strict
-- 端末からの計測の知らせ（D-390 Blocked。設計 docs/reports/Analytics_playbook.md §4）
-- 灰色のボタンを押して「押せない理由」を出したときに、理由の種類と何をしようとしたかをサーバーへ知らせる。
-- 送るのは Track の RemoteEvent だけ。値はサーバー（core の Analytics.fromClient）が Data/Analytics の clientValues と照らし、
-- 候補にない値は捨てる。ここでは文言を送らない（種類だけ）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Words = require("./ui/Words")

local Track = {}

export type Blocked = { reason: string, target: string }

local remote: RemoteEvent? = nil
local function getRemote(): RemoteEvent?
	if remote == nil then
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		local r = folder and folder:FindFirstChild("Track")
		if r and r:IsA("RemoteEvent") then
			remote = r
		end
	end
	return remote
end

-- reason：gold・warehouse・condition・busy。target：unlock・expansion・hire・rebirth・train・dispatch・merchant・smith
function Track.blocked(reason: string, target: string)
	local r = getRemote()
	if r then
		r:FireServer("Blocked", { reason = reason, target = target })
	end
end

-- 押せない理由の文言から種類を決める（お金・出かけ中・それ以外の条件）
function Track.reasonOf(text: string?): string
	local R = Words.reason :: any
	if text == R.notEnoughGold then
		return "gold"
	elseif text == R.trainAway or text == R.allOut or text == R.partyOnTheWay then
		return "busy"
	end
	return "condition"
end

return Track
