--!strict
-- お気に入り登録・コミュニティ参加を勧める（D-462。docs/reports/Favorite_community_plan.md）
--   お気に入り：チュートリアルのあと、オンラインの帰還が master.engage.favoriteReturns 回に届いたら聞く（初日の慣れてきたころ）。
--     Later なら、次の接続でもう1回（favoriteAsks 回まで）。お礼はない（したかどうかを確かめられない）。
--   コミュニティ：転生の比べる画面で、無料の引き直しを使い切ったときに入口を出す（転生ごとに1回と数え、communityAsks 回まで）。
--     参加したらお礼 communityReward を1人1回だけ渡す。参加しているかはサーバーが Roblox に確かめて ctx で渡す（core は Roblox を呼ばない）。
--     いいねは確かめられないので、お礼は参加だけで決める。設定の画面からはいつでも受け取れる。
-- 状態を持たない（関数の集合）。state.engage はなければここで作る（古いセーブにはない）。

local Inventory = require("./Inventory")

local Engage = {}

function Engage.newState(): any
	return {
		returns = 0, -- チュートリアルのあとのオンラインの帰還の回数（favoriteReturns まで数える）
		sessions = 0, -- 接続の回数（読み込みのたびに +1）
		favoriteAsked = 0, -- お気に入りを聞いた回数
		favoriteAskedSession = nil, -- 最後に聞いた接続の番号
		communityShown = 0, -- コミュニティの入口を出した転生の数
		communityShownRebirth = nil, -- 最後に出した転生（それまでの転生の回数）
		communityRewarded = false, -- お礼を渡したか
	}
end

function Engage.of(state: any): any
	if type(state.engage) ~= "table" then
		state.engage = Engage.newState()
	end
	return state.engage
end

local function tutorialDone(state: any): boolean
	return state.tutorial == nil or state.tutorial.done == true
end

local function rebirthsSoFar(state: any): number
	return (state.stats and state.stats.rebirths) or 0
end

-- 読み込み（ログイン）のたびに1回（サーバー）
function Engage.onLogin(state: any)
	local e = Engage.of(state)
	e.sessions += 1
end

-- オンラインの帰還のたびに（チュートリアルの冒険とチュートリアル中は数えない）
function Engage.onReturn(state: any, master: any)
	if not tutorialDone(state) then
		return
	end
	local e = Engage.of(state)
	if e.returns < master.engage.favoriteReturns then
		e.returns += 1
	end
end

-- お気に入りを今聞くか
function Engage.favoriteDue(state: any, master: any): boolean
	if not tutorialDone(state) then
		return false
	end
	local e = state.engage
	if type(e) ~= "table" then
		return false
	end
	local K = master.engage
	if e.favoriteAsked == 0 then
		return e.returns >= K.favoriteReturns
	end
	return e.favoriteAsked < K.favoriteAsks and e.sessions > (e.favoriteAskedSession or math.huge)
end

-- お気に入りを聞いた記録（Favorite・Later のどちらでも）
function Engage.markFavorite(state: any, master: any): string?
	if not Engage.favoriteDue(state, master) then
		return "NOT_DUE"
	end
	local e = Engage.of(state)
	e.favoriteAsked += 1
	e.favoriteAskedSession = e.sessions
	return nil
end

-- 転生の比べる画面にコミュニティの入口を出してよいか（無料の引き直しを使い切ったかは画面が見る）
function Engage.communityOffer(state: any, master: any): boolean
	if state.rebirthSession == nil then
		return false
	end
	local e = state.engage
	if type(e) ~= "table" then
		return master.engage.communityAsks > 0
	end
	if e.communityRewarded then
		return false
	end
	return e.communityShown < master.engage.communityAsks or e.communityShownRebirth == rebirthsSoFar(state)
end

-- 入口を出した記録。同じ転生の中で何度出しても1回と数える
function Engage.markCommunity(state: any, master: any): string?
	if not Engage.communityOffer(state, master) then
		return "NOT_DUE"
	end
	local e = Engage.of(state)
	local now = rebirthsSoFar(state)
	if e.communityShownRebirth ~= now then
		e.communityShown += 1
		e.communityShownRebirth = now
	end
	return nil
end

-- お礼を受け取れるか（まだ受け取っていない）
function Engage.communityClaimable(state: any): boolean
	local e = state.engage
	return not (type(e) == "table" and e.communityRewarded == true)
end

-- お礼を渡す。inCommunity はサーバーが Roblox に確かめた結果
function Engage.claimCommunity(state: any, inCommunity: boolean, now: number, master: any): (any?, string?)
	if not Engage.communityClaimable(state) then
		return nil, "ALREADY_CLAIMED"
	end
	if not inCommunity then
		return nil, "NOT_MEMBER"
	end
	local e = Engage.of(state)
	e.communityRewarded = true
	local items = master.engage.communityReward
	local ids = {}
	for id in items do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		Inventory.gainItem(state, id, items[id], master)
	end
	return { type = "CommunityRewarded", at = now, items = table.clone(items) }, nil
end

return Engage
