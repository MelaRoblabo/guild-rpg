--!strict
-- コミュニティ（Roblox のグループ）に参加しているかを確かめる（D-462）。
--   参加の窓（GroupService:PromptJoinAsync）は端末が出す。お礼（ClaimCommunity）の前に、サーバーがここで確かめて ctx.inCommunity に入れる。
--   Player:IsInGroupAsync は最大60秒古いことがあるので、参加した直後でも分かる GroupService:GetGroupsAsync で見る（Roblox の案内）。
--   確かめられないとき（Roblox の不調）は参加していない扱い（お礼はあとで設定の画面から受け取れる）。

local GroupService = game:GetService("GroupService")

local Community = {}

function Community.isMember(userId: number, groupId: number): boolean
	local ok, groups = pcall(GroupService.GetGroupsAsync, GroupService, userId)
	if not ok or type(groups) ~= "table" then
		warn(`[Community] 参加しているかを確かめられなかった（{userId}）：{groups}`)
		return false
	end
	for _, g in groups do
		if type(g) == "table" and g.Id == groupId then
			return true
		end
	end
	return false
end

return Community
