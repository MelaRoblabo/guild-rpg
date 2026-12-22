--!strict
-- 拡張（ゲーム仕様書08章 §4、Q-018 仮採用、D-071）
-- steps は順に購入する。value＝購入後の値、gold＝費用、requires＝解放の条件（D-414。src/core/Requirement）：
--   { kind = "cleared", dungeonId }＝そのダンジョンの初回踏破 / { kind = "clears", count }＝踏破の回数の累計 /
--   { kind = "rebirths", count }＝転生した回数の累計。
-- D-420：5〜11番目の初回踏破で開いていた段は、転生の累計（ギルド全員の合計）に替えた。1〜4番目と12番目からは初回踏破のまま
-- D-489：累計は 3・6・10・15・20・25・30。大きい回数は果てしなく見えるので小さくし、足切りは主にゴールドで行う
-- パーティ枠は所要時間÷パーティ数≒30秒になる時点で開く（D-075）。ほかの段とダンジョンの対応は仮（D-325。バランスの側で確かめて決める）
-- trainingLevel＝トレーニング場（D-077。各レベルの効果は Constants.trainingFacility）
-- 金額は仮。tools/autoplay の実測で調整する（docs/reports/M5_economy.md）

return {
	{
		id = "exp_party",
		name = "パーティ枠",
		nameEn = "Party Slot",
		kind = "partySlots",
		steps = {
			{ value = 2, gold = 3000, requires = { kind = "cleared", dungeonId = "dng_ruins" } },
			{ value = 3, gold = 30000, requires = { kind = "rebirths", count = 3 } },
			{ value = 4, gold = 300000, requires = { kind = "rebirths", count = 15 } },
			{ value = 5, gold = 3000000, requires = { kind = "rebirths", count = 30 } },
		},
	},
	{
		id = "exp_candidate",
		name = "雇用候補枠",
		nameEn = "Candidate Slot",
		kind = "candidateSlots",
		steps = {
			{ value = 4, gold = 10000, requires = { kind = "cleared", dungeonId = "dng_castle" } },
			{ value = 5, gold = 150000, requires = { kind = "rebirths", count = 10 } },
			{ value = 6, gold = 1500000, requires = { kind = "rebirths", count = 25 } },
		},
	},
	{
		id = "exp_roster",
		name = "所属枠",
		nameEn = "Roster Slot",
		kind = "rosterSize",
		steps = {
			{ value = 12, gold = 2000, requires = { kind = "cleared", dungeonId = "dng_graveyard" } },
			{ value = 16, gold = 8000, requires = { kind = "cleared", dungeonId = "dng_tower" } },
			{ value = 20, gold = 40000, requires = { kind = "rebirths", count = 3 } },
			{ value = 24, gold = 150000, requires = { kind = "rebirths", count = 10 } },
			{ value = 28, gold = 500000, requires = { kind = "rebirths", count = 20 } },
			{ value = 32, gold = 1200000, requires = { kind = "rebirths", count = 25 } },
			{ value = 36, gold = 2500000, requires = { kind = "rebirths", count = 30 } },
			{ value = 40, gold = 5000000, requires = { kind = "cleared", dungeonId = "dng_sky_throne" } },
		},
	},
	{
		id = "exp_warehouse",
		name = "倉庫",
		nameEn = "Inventory",
		kind = "warehouseSize",
		steps = {
			{ value = 400, gold = 10000, requires = { kind = "cleared", dungeonId = "dng_ruins" } }, -- D-091：解錠技術の廃止分を上乗せ
			{ value = 500, gold = 30000, requires = { kind = "cleared", dungeonId = "dng_castle" } },
			{ value = 600, gold = 120000, requires = { kind = "rebirths", count = 6 } },
			{ value = 700, gold = 400000, requires = { kind = "rebirths", count = 15 } },
			{ value = 800, gold = 1000000, requires = { kind = "rebirths", count = 25 } },
			{ value = 900, gold = 2500000, requires = { kind = "rebirths", count = 30 } },
			{ value = 1000, gold = 5000000, requires = { kind = "cleared", dungeonId = "dng_sky_throne" } },
		},
	},
	{
		id = "exp_training",
		name = "トレーニング場",
		nameEn = "Training Grounds",
		kind = "trainingLevel",
		steps = {
			-- D-091：解錠技術（D-088、廃止）の費用を上乗せ
			{ value = 2, gold = 70000, requires = { kind = "cleared", dungeonId = "dng_castle" } },
			{ value = 3, gold = 600000, requires = { kind = "rebirths", count = 10 } },
			{ value = 4, gold = 4500000, requires = { kind = "rebirths", count = 25 } },
			{ value = 5, gold = 25000000, requires = { kind = "cleared", dungeonId = "dng_sky_throne" } },
			-- D-483（費用・条件は決定：2026-12-22）
			{ value = 6, gold = 50000000, requires = { kind = "cleared", dungeonId = "dng_deep_iron_fortress" } },
			{ value = 7, gold = 100000000, requires = { kind = "cleared", dungeonId = "dng_deep_dragon_nest" } },
		},
	},
}
