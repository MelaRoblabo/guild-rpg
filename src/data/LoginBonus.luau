--!strict
-- ログインボーナスのカレンダー（D-155, D-169、docs/system/04_master_data.md §10、06章 §20）
-- ログインした日数で進む7日一巡（途切れても戻らない）。
-- days：1〜6日目の報酬（rewards の形は Quests と同じ。ゴールドは goldMult：D-190）。量は M7b-6 の自動プレイで入手先の配分（D-160）に合わせた（docs/reports/M7b6_balance.md）。
--   MB-6：D-319 の遊び方の型で、ゴールドと宝箱を約0.45倍にした（docs/reports/MB6_balance.md）
-- 指南書・手鏡・ロケットはログインから1日約4個（D-293・D-298。MB-5）。転職の指南書は職業ごとなので宝箱からだけ出す
-- 7日目：Uniques の acquire = "login" のユニークを loginOrder の順に1周に1人。
--   ログイン用のユニークがいない・その周のユニークを持っている（受け取り箱に届いている）・一巡した後は fallback
-- ログイン用のユニークの中身（誰か）は未決（Q-025）。Uniques に acquire = "login" の行はまだ置かない

local LOGIN_CHEST = "special:login"

return {
	days = {
		{
			goldMult = 54,
			items = { itm_slot_ticket = 5, itm_potion_appearance_change = 2, itm_potion_appearance_keep = 2 },
		}, -- 1日目（M7b-6。道具は MB-5）
		{
			goldMult = 18,
			chests = { { pileKey = LOGIN_CHEST, count = 225 } },
			items = { itm_slot_ticket = 5, itm_potion_appearance_change = 2, itm_potion_appearance_keep = 2 },
		}, -- 2日目
		{ items = { itm_slot_ticket = 20, itm_potion_appearance_change = 2, itm_potion_appearance_keep = 3 } }, -- 3日目
		{
			goldMult = 108,
			items = { itm_slot_ticket = 5, itm_potion_appearance_change = 2, itm_potion_appearance_keep = 2 },
		}, -- 4日目
		{
			goldMult = 22,
			items = { itm_slot_ticket = 5, itm_potion_appearance_change = 2, itm_potion_appearance_keep = 2 },
		}, -- 5日目
		{
			goldMult = 27,
			chests = { { pileKey = LOGIN_CHEST, count = 360 } },
			items = { itm_slot_ticket = 10, itm_potion_appearance_change = 3, itm_potion_appearance_keep = 3 },
		}, -- 6日目
	},
	-- 7日目のユニークがいない・持っている・一巡した後：レアな宝箱＋チケット（D-155）。量は M7b-6
	fallback = {
		chests = { { pileKey = LOGIN_CHEST, rank = 3, count = 50 } },
		items = { itm_slot_ticket = 20 },
	},
}
