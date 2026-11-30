--!strict
-- ログインボーナスのカレンダー（D-155, D-169, D-332、docs/system/04_master_data.md §10、06章 §20）
-- ログインした日数で進む7日のカレンダー。途切れても戻らない。最初の7日（はじめての一巡）だけで、
-- 7日目を受け取ったら終わる（D-332：定着のための初心者向けの報酬。2週目からは留守番の上限・デイリーが戻る理由になる）。
-- days：1〜6日目の報酬（rewards の形は Quests と同じ。ゴールドは goldMult：D-190）。1日に1種類（D-332）。
--   宝箱は入れない（中身しだいで要らないものになる：D-332）。ゴールドは1日目と4日目に分ける（合計は D-332 の前と同じ係数229）
--   手鏡は3日目に2個（ライトが初めて転生する頃に手鏡に触れる）、ロケットは6日目に1個（ライトの初回踏破が間遠になる頃）
-- 7日目：Uniques の acquire = "login" のユニーク（loginOrder = 1 の1人だけ：D-332）。
--   ログイン用のユニークがいない・持っている（受け取り箱に届いている）ときは fallback

local LOGIN_CHEST = "special:login"

return {
	days = {
		{ goldMult = 115 }, -- 1日目：ゴールド
		{ items = { itm_slot_ticket = 25 } }, -- 2日目：チケット
		{ items = { itm_potion_appearance_change = 2 } }, -- 3日目：変身の手鏡
		{ goldMult = 114 }, -- 4日目：ゴールド
		{ items = { itm_slot_ticket = 25 } }, -- 5日目：チケット
		{ items = { itm_potion_appearance_keep = 1 } }, -- 6日目：形見のロケット
	},
	-- 7日目のユニークがいない・持っているとき：レアな宝箱＋チケット（D-155）。量は M7b-6
	fallback = {
		chests = { { pileKey = LOGIN_CHEST, rank = 3, count = 50 } },
		items = { itm_slot_ticket = 20 },
	},
}
