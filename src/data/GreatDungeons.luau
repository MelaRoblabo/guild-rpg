--!strict
-- 大型ダンジョン（D-441）。5フロアを1層とし、層を抜けるたびにキャンプで Go Deeper／Return を選ぶ
--   Dungeons（深さの順の一覧・calibrate が作る）とは別の表。ID の表（master.dungeons）には入れ、一覧（dungeonList）には入れない
--   項目は Dungeons と同じ。足したもの：
--     layerFloors             ：1層のフロア数（5。戦闘・イベント・戦闘・イベント・中ボス）
--     midBosses               ：層の最後の中ボス（最後の層の最後は bosses）
--     layerChestRarityWeights ：層ごとの宝箱のレアリティの重み（深い層ほど良い：D-441 ④）。chestRarityWeights は1層目と同じ
--     unlockAfterClear        ：このダンジョンを初回踏破すると解放（ユーザーの指示）
--     unlockClears            ：何回目の踏破で解放するか（1 か 2。省略は 1）。2 は初回踏破のあと、もう一度踏破したとき。
--                               初回踏破で次の普通のダンジョンも開くとき、見せ場が同時に重ならないようにずらす（D-456）
--     jobPotionTargets        ：宝箱（レア以上）からまれに出る職業の指南書の職業と重み（D-446・D-448。書かなければ出ない）
--     jobPotionChance         ：レア以上の宝箱1つあたり、指南書が出る確率（D-448）
--     clearJobManuals         ：最後の層まで走破したときの指南書（D-448）。jobs の中から1冊を袋に入れる。
--                               初回の走破は必ず、以降は chance の確率。pityMisses 回続けて外れたら次の走破は必ず
-- 数値（層の数・敵の強さ・重み）はすべて仮。シミュレーションで合わせる（docs/reports/GreatDungeon_design.md §7）
-- 敵は今あるモンスターを仮に使う（大型ダンジョンの専用の敵は要確認）

return {
	{
		id = "gdg_azure_tomb",
		name = "蒼き大墳墓",
		nameEn = "Azure Great Tomb",
		tier = 6,
		floors = 20, -- 4層
		layerFloors = 5,
		distance = 4.29, -- 地図の Great01 まで 68.7 スタッド ÷ 16（D-343）
		refAgi = 90,
		terrainTags = { "indoor" },
		base = { hp = 1830, atk = 32, pdef = 27, mdef = 27 }, -- 仮：水没神殿の 0.9 倍
		monsters = {
			{ id = "mon_skeleton", weight = 3 },
			{ id = "mon_ghoul", weight = 3 },
			{ id = "mon_wraith", weight = 2 },
			{ id = "mon_drowned_sailor", weight = 2 },
		},
		midBosses = { { id = "mon_bone_lord", weight = 1 } },
		bosses = { { id = "mon_abbot_lich", weight = 1 } },
		trapLevel = 4,
		chestRarityWeights = { 50, 28, 12, 9, 1 },
		layerChestRarityWeights = {
			{ 50, 28, 12, 9, 1 },
			{ 35, 32, 18, 12, 3 },
			{ 20, 32, 25, 17, 6 },
			{ 10, 28, 30, 22, 10 },
		},
		battleReward = { exp = 1100, gold = 70 },
		rewardGoldBase = 460,
		sellableItems = { { id = "itm_tide_pearl", weight = 1 } },
		-- D-448：基本職（重み3）を出やすく、レア職（重み1）はたまに
		jobPotionTargets = {
			{ id = "job_warrior", weight = 3 },
			{ id = "job_thief", weight = 3 },
			{ id = "job_mage", weight = 3 },
			{ id = "job_priest", weight = 3 },
			{ id = "job_knight", weight = 1 },
			{ id = "job_ninja", weight = 1 },
			{ id = "job_sage", weight = 1 },
			{ id = "job_bishop", weight = 1 },
		},
		jobPotionChance = 0.04, -- D-448：0.012 → 0.04（1日10〜30分で基本職が0.6〜1.8冊の見込み）
		unlockAfterClear = "dng_sunken_temple",
		unlockClears = 2, -- 初回踏破では霧の大森林が開くので、2回目の踏破で（D-456）
	},
	{
		id = "gdg_cursed_world_tree",
		name = "呪われた世界樹",
		nameEn = "Cursed World Tree",
		tier = 10,
		floors = 25, -- 5層
		layerFloors = 5,
		distance = 4.42, -- 地図の Great02 まで 70.7 スタッド ÷ 16（D-343）
		refAgi = 260,
		terrainTags = { "outdoor" },
		base = { hp = 6070, atk = 108, pdef = 359, mdef = 45 }, -- 仮：鋼鉄の要塞の 0.9 倍
		monsters = {
			{ id = "mon_treant", weight = 4 },
			{ id = "mon_mist_sprite", weight = 3 },
			{ id = "mon_dire_wolf", weight = 3 },
		},
		midBosses = { { id = "mon_ancient_bear", weight = 1 } },
		bosses = { { id = "mon_treant", weight = 1 } },
		trapLevel = 12,
		chestRarityWeights = { 12, 30, 30, 15, 11, 2 },
		layerChestRarityWeights = {
			{ 12, 30, 30, 15, 11, 2 },
			{ 6, 24, 32, 20, 14, 4 },
			{ 2, 18, 30, 25, 18, 7 },
			{ 0, 12, 28, 28, 22, 10 },
			{ 0, 6, 22, 30, 28, 14 },
		},
		battleReward = { exp = 1300, gold = 310 },
		rewardGoldBase = 2050,
		sellableItems = { { id = "itm_steel_cog", weight = 1 } },
		-- D-448：初回の走破で必ず1冊、以降は走破ごとに20%。9回続けて外れたら10回目は必ず
		clearJobManuals = {
			jobs = { "job_bishop", "job_sage", "job_ninja", "job_knight" },
			chance = 0.2,
			pityMisses = 9,
		},
		unlockAfterClear = "dng_iron_fortress",
		unlockClears = 2, -- 初回踏破では竜の巣が開くので、2回目の踏破で（D-456）
	},
	{
		id = "gdg_fallen_angel_tower",
		name = "堕天使の塔",
		nameEn = "Tower of the Fallen Angel",
		tier = 14,
		floors = 30, -- 6層
		layerFloors = 5,
		distance = 4.61, -- 地図の Great03 まで 73.7 スタッド ÷ 16（D-343）
		refAgi = 406,
		terrainTags = { "indoor" },
		base = { hp = 12260, atk = 218, pdef = 726, mdef = 91 }, -- 仮：鋼鉄の要塞・深層の 0.9 倍
		monsters = {
			{ id = "mon_gargoyle", weight = 3 },
			{ id = "mon_demon_knight", weight = 3 },
			{ id = "mon_abyss_caster", weight = 2 },
			{ id = "mon_storm_spirit", weight = 2 },
		},
		midBosses = { { id = "mon_gate_keeper", weight = 1 } },
		bosses = { { id = "mon_fallen_seraph", weight = 1 } },
		trapLevel = 19,
		chestRarityWeights = { 0, 8, 28, 36, 14, 13, 15 },
		layerChestRarityWeights = {
			{ 0, 8, 28, 36, 14, 13, 15 },
			{ 0, 5, 24, 34, 17, 16, 19, 1 },
			{ 0, 3, 20, 32, 19, 18, 23, 3 },
			{ 0, 2, 16, 30, 20, 20, 26, 5 },
			{ 0, 1, 12, 27, 21, 22, 29, 8 },
			{ 0, 0, 8, 24, 22, 24, 32, 12 },
		},
		battleReward = { exp = 2300, gold = 1350 },
		rewardGoldBase = 9000,
		sellableItems = { { id = "itm_sky_feather", weight = 1 } },
		-- D-449：上位ジョブの指南書。出方は世界樹と同じ（D-448：初回の走破で必ず・以降20%・9回外れたら必ず）
		clearJobManuals = {
			jobs = { "job_guardian", "job_saint" },
			chance = 0.2,
			pityMisses = 9,
		},
		unlockAfterClear = "dng_deep_iron_fortress",
		unlockClears = 2, -- 初回踏破では竜の巣・深層が開くので、2回目の踏破で（D-456）
	},
	{
		id = "gdg_rift_of_time",
		name = "時空の歪み",
		nameEn = "Rift of Time",
		tier = 16,
		floors = 40, -- 8層（エンド：D-441 ②）
		layerFloors = 5,
		distance = 5.03, -- 地図の Great04 まで 80.4 スタッド ÷ 16（D-343）
		refAgi = 406,
		terrainTags = { "outdoor" },
		base = { hp = 25837, atk = 370, pdef = 418, mdef = 418 }, -- D-447：前の値（天空の玉座・深層の 0.9 倍）の 0.75 倍 → D-450：最大の育成が上位ジョブ Lv100 になったので、その 1.3 倍（tools/sim/jobchange.luau）
		monsters = {
			{ id = "mon_sky_sentinel", weight = 3 },
			{ id = "mon_storm_spirit", weight = 3 },
			{ id = "mon_abyss_caster", weight = 2 },
			{ id = "mon_hellhound", weight = 2 },
		},
		midBosses = { { id = "mon_elder_dragon", weight = 1 } },
		bosses = { { id = "mon_sky_tyrant", weight = 1 } },
		trapLevel = 20,
		chestRarityWeights = { 0, 6, 26, 38, 15, 13, 30, 12 },
		layerChestRarityWeights = {
			{ 0, 6, 26, 38, 15, 13, 30, 12 },
			{ 0, 5, 23, 36, 16, 14, 32, 14 },
			{ 0, 4, 20, 34, 17, 15, 34, 16 },
			{ 0, 3, 17, 32, 18, 16, 36, 18 },
			{ 0, 2, 14, 30, 19, 17, 38, 20 },
			{ 0, 1, 11, 28, 20, 18, 40, 22 },
			{ 0, 0, 8, 26, 21, 19, 42, 24 },
			{ 0, 0, 5, 24, 22, 20, 44, 26 },
		},
		battleReward = { exp = 2300, gold = 4100 },
		rewardGoldBase = 27500,
		sellableItems = { { id = "itm_sky_feather", weight = 1 } },
		-- D-449：上位ジョブの指南書。出方は世界樹と同じ（D-448：初回の走破で必ず・以降20%・9回外れたら必ず）
		clearJobManuals = {
			jobs = { "job_assassin", "job_archmage" },
			chance = 0.2,
			pityMisses = 9,
		},
		unlockAfterClear = "dng_deep_sky_throne",
	},
}
