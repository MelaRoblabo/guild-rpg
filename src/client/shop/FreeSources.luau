--!strict
-- 品の無料の入手先の一覧（転生の顔の画面・倉庫の詳細で出す：D-513）。Roblox の API を使わない（Lune でテストする）
--   マスターデータの報酬の表から作るので、報酬を変えれば画面も変わる。
--   left：今の期間にまだもらえるか（クエストの全部達成を受け取り済み・今日のプレイ時間の段が済んだら false）

local FreeSources = {}

export type Source = {
	kind: "daily" | "weekly" | "playtime" | "firstClear" | "merchant",
	left: boolean,
	done: number?, -- クエスト：済んだお題の数
	total: number?,
	minutes: number?, -- プレイ時間の段
}

local function has(rewards: any, itemId: string): boolean
	return rewards ~= nil and rewards.items ~= nil and (rewards.items[itemId] or 0) > 0
end

-- quests：Game.query.quests の結果
function FreeSources.of(itemId: string, view: any, quests: any, master: any): { Source }
	local K, raw = master.K, master.raw
	local out: { Source } = {}
	for _, period in { "daily", "weekly" } do
		local found = has(if period == "daily" then K.questDailyBonus else K.questWeeklyBonus, itemId)
		for _, row in raw.Quests do
			found = found or (row.period == period and has(row.rewards, itemId))
		end
		if found then
			local book, done = quests[period], 0
			for _, e in book.entries do
				if e.done then
					done += 1
				end
			end
			table.insert(out, {
				kind = period :: any,
				left = not book.bonusClaimed,
				done = done,
				total = #book.entries,
			})
		end
	end
	for i, step in raw.PlaytimeRewards do
		if has(step.rewards, itemId) then
			table.insert(out, {
				kind = "playtime",
				left = (view.playtime and view.playtime.claimedSteps or 0) < i,
				minutes = step.minutes,
			})
			break -- 最初の段だけ見せる
		end
	end
	if has(K.firstClearRewards, itemId) then
		local left = false
		for _, d in raw.Dungeons do
			left = left or not view.clearedDungeons[d.id]
		end
		table.insert(out, { kind = "firstClear", left = left })
	end
	for _, s in K.merchantSupplies do
		if s.itemId == itemId then
			table.insert(out, { kind = "merchant", left = true })
			break
		end
	end
	return out
end

return FreeSources
