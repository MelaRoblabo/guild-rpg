--!strict
-- 拡張（ゲーム仕様書08章 §4、Q-018 仮採用、D-071）
-- steps は順に購入する。value＝購入後の値、gold＝費用、requires＝解放の条件（D-414。src/core/Requirement）：
--   { kind = "cleared", dungeonId }＝そのダンジョンの初回踏破 / { kind = "clears", count }＝踏破の回数の累計 /
--   { kind = "rebirths", count }＝転生した回数の累計。今はすべて初回踏破のまま（D-325 の対応。累計の値は MR-3 で決める）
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
			{ value = 3, gold = 30000, requires = { kind = "cleared", dungeonId = "dng_sunken_temple" } },
			{ value = 4, gold = 300000, requires = { kind = "cleared", dungeonId = "dng_abbey" } },
			{ value = 5, gold = 3000000, requires = { kind = "cleared", dungeonId = "dng_demon_gate" } },
		},
	},
	{
		id = "exp_candidate",
		name = "雇用候補枠",
		nameEn = "Candidate Slot",
		kind = "candidateSlots",
		steps = {
			{ value = 4, gold = 10000, requires = { kind = "cleared", dungeonId = "dng_castle" } },
			{ value = 5, gold = 150000, requires = { kind = "cleared", dungeonId = "dng_labyrinth" } },
			{ value = 6, gold = 1500000, requires = { kind = "cleared", dungeonId = "dng_dragon_nest" } },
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
			{ value = 20, gold = 40000, requires = { kind = "cleared", dungeonId = "dng_sunken_temple" } },
			{ value = 24, gold = 150000, requires = { kind = "cleared", dungeonId = "dng_labyrinth" } },
			{ value = 28, gold = 500000, requires = { kind = "cleared", dungeonId = "dng_iron_fortress" } },
			{ value = 32, gold = 1200000, requires = { kind = "cleared", dungeonId = "dng_dragon_nest" } },
			{ value = 36, gold = 2500000, requires = { kind = "cleared", dungeonId = "dng_demon_gate" } },
			{ value = 40, gold = 5000000, requires = { kind = "cleared", dungeonId = "dng_sky_throne" } },
		},
	},
	{
		id = "exp_warehouse",
		name = "倉庫",
		nameEn = "Warehouse",
		kind = "warehouseSize",
		steps = {
			{ value = 400, gold = 10000, requires = { kind = "cleared", dungeonId = "dng_ruins" } }, -- D-091：解錠技術の廃止分を上乗せ
			{ value = 500, gold = 30000, requires = { kind = "cleared", dungeonId = "dng_castle" } },
			{ value = 600, gold = 120000, requires = { kind = "cleared", dungeonId = "dng_mist_forest" } },
			{ value = 700, gold = 400000, requires = { kind = "cleared", dungeonId = "dng_abbey" } },
			{ value = 800, gold = 1000000, requires = { kind = "cleared", dungeonId = "dng_dragon_nest" } },
			{ value = 900, gold = 2500000, requires = { kind = "cleared", dungeonId = "dng_demon_gate" } },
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
			{ value = 3, gold = 600000, requires = { kind = "cleared", dungeonId = "dng_labyrinth" } },
			{ value = 4, gold = 4500000, requires = { kind = "cleared", dungeonId = "dng_dragon_nest" } },
			{ value = 5, gold = 25000000, requires = { kind = "cleared", dungeonId = "dng_sky_throne" } },
		},
	},
}
