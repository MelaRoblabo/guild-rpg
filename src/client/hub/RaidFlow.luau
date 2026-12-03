--!strict
-- レイドの終わりの判定（D-356。画面用の純粋な計算）
--   outcome：要約の raid（参加した時間帯のレイド）と、マップに出ているレイドの時間帯（Game.query.raidPresence）から、
--     "defeated"（討伐した）・"failed"（3分間が過ぎ、出発した全パーティが着いたのに倒せなかった）・"ongoing"（まだ続いている）・nil（参加していない）
--   着いたかは要約の arrived（サーバーで数えた到着の数）で見る。時刻だけで見ると、サーバーが到着を入れる前に「失敗」と出てしまう

local RaidFlow = {}

function RaidFlow.outcome(raid: any?, presentSlots: { [number]: boolean }): string?
	if raid == nil or #(raid.parties or {}) == 0 then
		return nil
	end
	if raid.defeated then
		return "defeated"
	end
	if presentSlots[raid.eventSlot] then
		return "ongoing" -- 出発できる間か、向かっているパーティがいる
	end
	if (raid.arrived or 0) < #raid.parties then
		return "ongoing" -- 着いた時刻は過ぎたが、サーバーがまだダメージを入れていない
	end
	return "failed"
end

return RaidFlow
