--!strict
-- お気に入り登録・コミュニティ参加を勧める（D-462。docs/reports/Favorite_community_plan.md）
--   favoriteReturns：お気に入りを初めて聞くのは、チュートリアルのあとのオンラインの帰還がこの回数に届いたとき（初日の慣れてきたころ）
--   favoriteAsks：お気に入りを聞く回数の上限（Later なら次の接続でもう1回）
--   communityGroupId：コミュニティ（Roblox のグループ）の番号
--   communityAsks：転生の比べる画面でコミュニティの入口を出す回数の上限（転生ごとに1回と数える）
--   communityReward：コミュニティに参加した人へのお礼（1人1回。参加はサーバーが確かめる）{ [アイテムID] = 数 }

return {
	favoriteReturns = 3,
	favoriteAsks = 2,
	communityGroupId = 377268203,
	communityAsks = 2,
	communityReward = { itm_slot_ticket = 20 },
}
