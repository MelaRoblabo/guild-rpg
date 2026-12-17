--!strict
-- コミュニティに参加してお礼を受け取る（D-462）。転生の比べる画面の入口と、設定の画面の行から呼ぶ。
--   1. Roblox の参加の窓（GroupService:PromptJoinAsync。端末専用）を出す。
--   2. 参加した・前から参加していたら ClaimCommunity を送る。参加しているかはサーバーが Roblox に確かめる（core は渡すだけ）。
--   3. お礼は獲得の演出（Offer.start が CommunityRewarded を見せる）。参加しなかった・承認待ちは理由の吹き出し（D-264）。

local GroupService = game:GetService("GroupService")

local Motion = require("../ui/Motion")
local Session = require("../Session")
local Words = require("../ui/Words")
local master = require("../Master")

local CommunityJoin = {}

local busy = false

-- 参加の窓を出して、参加していたらお礼を受け取る。受け取れたら true
function CommunityJoin.run(anchor: GuiObject): boolean
	if busy then
		return false
	end
	busy = true
	local groupId = master.engage.communityGroupId
	local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, groupId)
	if not ok then
		warn(`[CommunityJoin] 参加の窓を出せなかった：{status}`)
	end
	local joined = ok
		and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember)
	-- 窓を出せなかったときも、前から参加している人はお礼を受け取れる（サーバーが確かめる）
	local result = false
	if joined or not ok then
		local r = Session.sendAndWait({ type = "ClaimCommunity" })
		result = r ~= nil and r.ok == true
		if not result and r and r.error == "NOT_MEMBER" then
			Motion.reason(anchor, Words.reason.notJoined)
		end
	elseif status == Enum.GroupMembershipStatus.JoinRequestPending then
		Motion.reason(anchor, Words.reason.joinPending)
	else
		Motion.reason(anchor, Words.reason.notJoined)
	end
	busy = false
	return result
end

return CommunityJoin
