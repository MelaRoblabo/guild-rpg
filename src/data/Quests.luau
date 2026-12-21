--!strict
-- クエストのお題（D-153, D-179、docs/system/04_master_data.md §9、06章 §15）
-- 各行：id, period（daily / weekly）, kind, amountPerParty か amount（固定）, rewards, requires?, fixed?
-- kind：expeditions（オンライン中の出発）/ chestsOpened（宝箱を開けた数）/ hires（雇用）/
--       trainings（トレーニングの回数）/ clears（踏破）/ rebirths（転生。weekly のみ）/
--       dailyBonusDays（デイリーを全部達成した日の数。weekly のみ：D-434 ②）
-- 量 = amount、なければ amountPerParty × 解放済みのパーティ数（06章 §15）。日数のお題は週の残りの日数まで
-- requires：引いた時点でこれを満たすときだけ候補に入れる（D-434 ①）
--   partyOpening（パーティを埋める人数に足りず、所属枠にも空きがある）/ trainable（トレーニングで上げられる冒険者がいる）/ rebirthable（まだ転生できる冒険者がいる）
-- fixed：抽選せず毎回入れる（数は questDailyCount / questWeeklyCount に含む）
--
-- 量の狙い（D-434）：ライト・コアを動かす。ヘビーは考えない（放っておいても毎日来る）。
--   デイリー：ライト（1日1回15分）がほぼ毎日全部済む量。自動プレイのライトの1日の行動の6〜7割
--     （1パーティあたり：探索 約10・踏破 約8・宝箱 60〜110。宝箱は留守番で積んだ分を開けるのも数える）
--   ウィークリー：週の残りの日に毎日来れば全部済む。日数のお題を毎回入れ、量のお題はライトの約6日分
-- rewards：{ goldMult?, items? = { [itemId] = 数 }, chests? = { { pileKey, count, rank? } } }（rank を省くと SpecialChests の表で抽選）
--   goldMult：ゴールドの係数。ゴールド = floor(踏破した一番深いダンジョンの rewardGoldBase × goldMult)（D-190、06章 §22）。
--             受け取り箱へ入れたときの踏破で決める。固定額のゴールドは置かない
-- 報酬は達成したときに受け取り箱へ入る（D-164）。全部達成のボーナスは Constants.questDailyBonus / questWeeklyBonus
-- 報酬のゴールド・チケットは M7b-6 の自動プレイで入手先の配分（D-160）に合わせた（docs/reports/M7b6_balance.md）
--   ゴールド・チケットはどのお題も同じ（期間ごと）

-- 報酬（D-434 ③）：手鏡はデイリーの全部達成・ウィークリーの量のお題で、ロケットはウィークリーの日数のお題と
-- 全部達成のボーナスで出す（D-329 を変更）。ゴールド・チケットは D-355・D-422 のまま
-- デイリーのお題1つの報酬（M7b-6）
local DAILY_REWARDS = {
	-- D-434 ⑤：ライト・コアがほぼ毎日・毎週全部済むようになったので、ゴールド ×0.38・チケット ×0.47（配分 D-160 に戻す）
	goldMult = 19, -- MB-6：13。D-355：宝箱 27 個の分を足して 13 → 31。D-422：ゴールドの配分で 31 → 50。D-434：50 → 19
	items = { itm_slot_ticket = 5 }, -- D-434 ⑤：11 → 5 -- MB-6：チケット 6 → 8。ロケットは外した（D-329）。D-333：ログインボーナスを最初の7日だけにした分を移した（8 → 11）
}
-- ウィークリーの量のお題1つの報酬（M7b-6）
local WEEKLY_REWARDS = {
	goldMult = 80, -- MB-6：54。D-355：宝箱 160 個の分を足して 54 → 131。D-422：131 → 210。D-434：210 → 80
	items = { itm_slot_ticket = 11, itm_potion_appearance_change = 1 }, -- チケット 24 → 11・手鏡1（D-434）
}
-- ウィークリーの日数のお題の報酬：戻ってくる日の目当てにロケット（D-434 ③）
local WEEKLY_DAYS_REWARDS = {
	goldMult = 80,
	items = { itm_slot_ticket = 11, itm_potion_appearance_keep = 1 },
}

return {
	-- デイリー（D-434：ライトの1日の行動の6〜7割）
	{
		id = "qst_daily_expeditions",
		period = "daily",
		kind = "expeditions",
		nameEn = "Send expeditions", -- D-233 ①
		amountPerParty = 6, -- D-434：10 → 6
		rewards = DAILY_REWARDS,
	},
	{
		id = "qst_daily_chests",
		period = "daily",
		kind = "chestsOpened",
		nameEn = "Open chests", -- D-233 ①
		amountPerParty = 120, -- D-434：10 → 40（留守番の宝箱も開ければ数える）。宝箱1つ＝装備1つで箱が約3倍になったので 40 → 120
		rewards = DAILY_REWARDS,
	},
	{
		id = "qst_daily_hires",
		period = "daily",
		kind = "hires",
		nameEn = "Hire Heroes", -- D-233 ①、D-434 ④
		amount = 1, -- D-434：パーティ数によらず1人（1パーティに1人は多すぎた）。パーティに空きがあるときだけ
		requires = "partyOpening",
		rewards = DAILY_REWARDS,
	},
	{
		id = "qst_daily_trainings",
		period = "daily",
		kind = "trainings",
		nameEn = "Train Heroes", -- D-233 ①、D-434 ④
		amountPerParty = 3, -- D-434：5 → 3
		requires = "trainable",
		rewards = DAILY_REWARDS,
	},
	{
		id = "qst_daily_clears",
		period = "daily",
		kind = "clears",
		nameEn = "Clear dungeons", -- D-233 ①
		amountPerParty = 5,
		rewards = DAILY_REWARDS,
	},
	-- ウィークリー（D-434：日数のお題を毎回入れ、残りを抽選。雇用・トレーニングは週の途中で達成できなくなるので外した）
	{
		id = "qst_weekly_daily_days",
		period = "weekly",
		kind = "dailyBonusDays",
		nameEn = "Days with Dailies Done", -- D-434 ②
		amount = 5, -- 週の残りの日数まで（週の途中で始めた人）
		fixed = true,
		rewards = WEEKLY_DAYS_REWARDS,
	},
	{
		id = "qst_weekly_expeditions",
		period = "weekly",
		kind = "expeditions",
		nameEn = "Send expeditions", -- D-233 ①
		amountPerParty = 60, -- D-434：50 → 60（ライトの約6日分）
		rewards = WEEKLY_REWARDS,
	},
	{
		id = "qst_weekly_chests",
		period = "weekly",
		kind = "chestsOpened",
		nameEn = "Open chests", -- D-233 ①
		amountPerParty = 1200, -- D-434：50 → 400（留守番の宝箱を含めたライトの約6日分）。宝箱1つ＝装備1つで 400 → 1200
		rewards = WEEKLY_REWARDS,
	},
	{
		id = "qst_weekly_clears",
		period = "weekly",
		kind = "clears",
		nameEn = "Clear dungeons", -- D-233 ①
		amountPerParty = 45, -- D-434：25 → 45
		rewards = WEEKLY_REWARDS,
	},
	{
		id = "qst_weekly_rebirths",
		period = "weekly",
		kind = "rebirths",
		nameEn = "Rebirth", -- D-233 ①
		amountPerParty = 1,
		requires = "rebirthable",
		rewards = WEEKLY_REWARDS,
	},
}
