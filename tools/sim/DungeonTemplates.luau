--!strict
-- ダンジョンの設計テンプレート（D-068：ダンジョンを増やす、D-069：転生まで見据えたバランス）
-- tools/sim/calibrate.luau がこれを読み、強さ・距離・罠レベル・経験値をシミュレーションで決めて
-- src/data/Dungeons.luau を生成する。数値を手で直したいときは、ここの目標値を変えて再生成する。
--
-- stage        : 想定パーティの段階（tools/sim/Stages.luau の番号）
-- targetClear  : 想定パーティでの踏破率の目標
-- mapStuds     : 3D の地図（Studio の MAP Object.Guild と DungeonNN の中心）の、ギルドの街からの直線距離（スタッド）。
--                馬車はどのダンジョンへも同じ速さで走る（D-343）：distance = mapStuds ÷ STUDS_PER_DISTANCE（calibrate）。
--                地図でダンジョンを動かしたら、ここを測り直して calibrate を再実行する。
--                以前の所要秒の目標（timeTarget：D-069・D-075・D-098）は廃止。所要秒は距離とフロアの結果になる
-- campSeconds  : 片道ごとに道の途中で馬車が止まってキャンプする秒（D-344。省略時 0）。馬車の速さを変えずに時間を足す
-- ratios       : モンスター基準値の比率（hp・atk・pdef・mdef）。全体の大きさは calibrate が決める
-- trapEvade    : 想定パーティの罠回避率の目標
-- strengthMult : 強さを決めたあとに base（hp・atk・pdef・mdef）へ掛ける倍率（D-403。省略時 1）。経験値は掛ける前の強さで決める。
--                5つ目（水没神殿）の強さの伸び（HP×攻撃 ×2.4）が飛び出していたので、5つ目を ×1.4 相当（1.4÷1.55）にし、
--                不足分を6〜11つ目に等比で配った（s_i = (1.4/1.55)^((12−i)/7)。12個目は1）。この分、想定パーティの踏破率は60%より高い
-- chestRarityWeights : 宝箱のレアリティの出現率（%）。[1]=コモン …（D-085）。深いほど少しずつ上位が増える。
--                     書いていない上位のレアリティは0。レアリティを増やしたら必要なダンジョンに足す
--                     開封演出は表で決めない（D-317：今の装備との比べ方と、この表の中での上位割合で決まる）。
--                     表は以前の演出率の基準に合わせて作り直したもの（D-188）：各レアリティ以上が出る割合は深いほど増える（または同じ）
-- deepOf      : 深層（13〜16番目：D-407）。元のダンジョンの ID。深層はシミュレーションで決めず、成長の最後のダンジョン
--               （深層でない一番後ろ。天空の玉座）の値から作る：
--                 base ＝ ratios × 最後のダンジョンの大きさ × deepMult、経験値・罠レベル・基準俊敏は最後のダンジョンと同じ
--                 （成長はここで伸ばさない：レベル上限・転生回数は今のまま）。距離・キャンプは元のダンジョンの地図の場所
--               ゴールドの先取り解放（unlockGold）はない。値は仮（MR-3 で自動プレイの装備から合わせる）
-- deepMult    : 深層の強さの倍率（最後のダンジョンに対して）
-- rewardGoldBase : 報酬のゴールドの基準額（D-190, D-198）。報酬のゴールド = floor(基準のダンジョンの rewardGoldBase × 係数)
--                     （06章 §22）。仮の値は各ダンジョンの battleReward.gold に比例させ、古い墓地を 100 にした（M7b-6 で合わせ込む）

-- D-342：普通の戦闘が3〜5ターンになるよう、hp を以前の3倍・atk を0.6倍にした（装備の差を「手数が減る」形で見せる）
-- D-345：武器を攻撃力の5割・指輪を割合にして戦闘が約2割短くなったので、hp をさらに約1.13倍・atk を約0.885倍にして長さを保つ
local BAL = { hp = 27, atk = 0.48, pdef = 0.4, mdef = 0.4 }
local ARMORED = { hp = 27, atk = 0.48, pdef = 1.0, mdef = 0.3 }
local ARCANE = { hp = 27, atk = 0.48, pdef = 0.3, mdef = 1.0 }
local BEAST = { hp = 24, atk = 0.58, pdef = 0.3, mdef = 0.3 }
local DRAGON = { hp = 37, atk = 0.53, pdef = 0.6, mdef = 0.6 }
-- D-097：魔法・物理への強さをはっきりさせる（M6 の編成比較で封印の塔は魔法、鋼鉄の要塞は物理が有利すぎた）
local ARCANE_STRONG = { hp = 27, atk = 0.48, pdef = 0.2, mdef = 1.6 }
local ARMORED_STRONG = { hp = 27, atk = 0.48, pdef = 1.6, mdef = 0.2 }

return {
	{
		id = "dng_graveyard",
		name = "古い墓地",
		nameEn = "Old Graveyard",
		stage = 1,
		targetClear = 0.97, -- 最初のダンジョンは確実に宝箱を持ち帰れること（01章）
		mapStuds = 27.5, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 7,
		terrainTags = { "outdoor" },
		ratios = BAL,
		trapEvade = 0.8,
		monsters = {
			{ id = "mon_skeleton", weight = 3 },
			{ id = "mon_ghost", weight = 3 },
			{ id = "mon_ghoul", weight = 2 },
			{ id = "mon_giant_rat", weight = 2 },
		},
		bosses = { { id = "mon_bone_lord", weight = 1 } },
		chestRarityWeights = { 78, 12, 10 },
		rewardGoldBase = 100, -- 仮（M7b-6）
		sellableItems = { { id = "itm_bone_fragment", weight = 1 } },
		jobPotionTargets = { "job_priest", "job_bishop" },
	},
	{
		id = "dng_ruins",
		unlockGold = 1000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "罠の遺跡",
		nameEn = "Trapped Ruins",
		stage = 2,
		mapStuds = 35.8, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 9,
		terrainTags = { "outdoor" },
		ratios = BEAST,
		trapEvade = 0.45, -- 罠の多いダンジョン
		trapDamageRate = 0.30,
		monsters = {
			{ id = "mon_ruin_wolf", weight = 4 },
			{ id = "mon_clay_golem", weight = 4 },
			{ id = "mon_imp", weight = 2 },
		},
		bosses = { { id = "mon_stone_guardian", weight = 1 } },
		chestRarityWeights = { 75, 13, 12 },
		rewardGoldBase = 150, -- 仮（M7b-6）
		sellableItems = { { id = "itm_old_gear", weight = 1 } },
		jobPotionTargets = { "job_thief", "job_ninja" },
	},
	{
		id = "dng_tower",
		unlockGold = 3000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "封印の塔",
		nameEn = "Sealed Tower",
		stage = 3,
		mapStuds = 33.1, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 11,
		terrainTags = { "indoor" },
		ratios = ARCANE_STRONG,
		monsters = {
			{ id = "mon_wisp", weight = 4 },
			{ id = "mon_gargoyle", weight = 3 },
			{ id = "mon_shade_sorcerer", weight = 3 },
		},
		bosses = { { id = "mon_sealed_archmage", weight = 1 } },
		chestRarityWeights = { 72, 16, 10, 2 },
		rewardGoldBase = 210, -- 仮（M7b-6）
		sellableItems = { { id = "itm_magic_shard", weight = 1 } },
		jobPotionTargets = { "job_mage", "job_sage" },
	},
	{
		id = "dng_castle",
		unlockGold = 8000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "騎士の古城",
		nameEn = "Knight's Castle",
		stage = 4,
		mapStuds = 44.8, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 13,
		terrainTags = { "indoor" },
		ratios = ARMORED,
		monsters = {
			{ id = "mon_cursed_knight", weight = 5 },
			{ id = "mon_armored_hound", weight = 4 },
			{ id = "mon_dark_chaplain", weight = 1 },
		},
		bosses = { { id = "mon_fallen_lord", weight = 1 } },
		chestRarityWeights = { 62, 16, 12, 10 },
		rewardGoldBase = 310, -- 仮（M7b-6）
		sellableItems = { { id = "itm_knight_crest", weight = 1 } },
		jobPotionTargets = { "job_warrior", "job_knight" },
	},
	{
		id = "dng_sunken_temple",
		unlockGold = 20000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "水没神殿",
		nameEn = "Sunken Temple",
		stage = 5,
		strengthMult = 0.90323, -- D-403
		mapStuds = 50.9, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 13,
		terrainTags = { "indoor" },
		ratios = BAL,
		monsters = {
			{ id = "mon_merfolk_raider", weight = 3 },
			{ id = "mon_drowned_sailor", weight = 2 },
			{ id = "mon_sea_witch", weight = 5 },
		},
		bosses = { { id = "mon_tide_priestess", weight = 1 } },
		chestRarityWeights = { 50, 28, 12, 9, 1 },
		rewardGoldBase = 440, -- 仮（M7b-6）
		sellableItems = { { id = "itm_tide_pearl", weight = 1 } },
		jobPotionTargets = { "job_mage", "job_sage" },
	},
	{
		id = "dng_mist_forest",
		unlockGold = 50000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "霧の大森林",
		nameEn = "Misty Forest",
		stage = 6,
		strengthMult = 0.91646, -- D-403
		mapStuds = 71.7, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 15,
		terrainTags = { "outdoor" },
		ratios = BEAST,
		monsters = {
			{ id = "mon_dire_wolf", weight = 5 },
			{ id = "mon_treant", weight = 3 },
			{ id = "mon_mist_sprite", weight = 2 },
		},
		bosses = { { id = "mon_ancient_bear", weight = 1 } },
		chestRarityWeights = { 40, 32, 15, 11, 2 },
		rewardGoldBase = 640, -- 仮（M7b-6）
		sellableItems = { { id = "itm_amber_sap", weight = 1 } },
		jobPotionTargets = { "job_thief", "job_ninja" },
	},
	{
		id = "dng_labyrinth",
		unlockGold = 120000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "地下大迷宮",
		nameEn = "Underground Labyrinth",
		stage = 7,
		strengthMult = 0.92987, -- D-403
		mapStuds = 72.1, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 15,
		terrainTags = { "indoor" },
		ratios = BAL,
		trapEvade = 0.45,
		trapDamageRate = 0.30,
		monsters = {
			{ id = "mon_labyrinth_bull", weight = 4 },
			{ id = "mon_mimic", weight = 3 },
			{ id = "mon_deep_sorcerer", weight = 3 },
		},
		bosses = { { id = "mon_labyrinth_warden", weight = 1 } },
		chestRarityWeights = { 35, 36, 15, 11, 3 },
		rewardGoldBase = 930, -- 仮（M7b-6）
		sellableItems = { { id = "itm_labyrinth_coin", weight = 1 } },
		jobPotionTargets = { "job_warrior", "job_knight" },
	},
	{
		id = "dng_abbey",
		unlockGold = 300000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "呪われた修道院",
		nameEn = "Cursed Abbey",
		stage = 8,
		strengthMult = 0.94350, -- D-403
		mapStuds = 67.1, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 17,
		terrainTags = { "indoor" },
		ratios = ARCANE,
		monsters = {
			{ id = "mon_fallen_monk", weight = 4 },
			{ id = "mon_wraith", weight = 4 },
			{ id = "mon_gargoyle", weight = 2 },
		},
		bosses = { { id = "mon_abbot_lich", weight = 1 } },
		chestRarityWeights = { 20, 33, 25, 12, 9, 1 },
		rewardGoldBase = 1350, -- 仮（M7b-6）
		sellableItems = { { id = "itm_holy_relic", weight = 1 } },
		jobPotionTargets = { "job_priest", "job_bishop" },
	},
	{
		id = "dng_iron_fortress",
		unlockGold = 700000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "鋼鉄の要塞",
		nameEn = "Iron Fortress",
		stage = 9,
		strengthMult = 0.95732, -- D-403
		mapStuds = 55.4, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 17,
		terrainTags = { "indoor" },
		ratios = ARMORED_STRONG,
		monsters = {
			{ id = "mon_iron_golem", weight = 4 },
			{ id = "mon_clockwork_soldier", weight = 4 },
			{ id = "mon_arcane_turret", weight = 2 },
		},
		bosses = { { id = "mon_fortress_colossus", weight = 1 } },
		chestRarityWeights = { 12, 30, 30, 15, 11, 2 },
		rewardGoldBase = 1950, -- 仮（M7b-6）
		sellableItems = { { id = "itm_steel_cog", weight = 1 } },
		jobPotionTargets = { "job_warrior", "job_knight" },
	},
	{
		id = "dng_dragon_nest",
		unlockGold = 1500000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "竜の巣",
		nameEn = "Dragon's Nest",
		stage = 10,
		strengthMult = 0.97134, -- D-403
		mapStuds = 92.4, -- 3D の地図でギルドの街からの直線距離（D-343）
		floors = 19,
		terrainTags = { "outdoor" },
		ratios = DRAGON,
		monsters = {
			{ id = "mon_drake", weight = 4 },
			{ id = "mon_wyvern", weight = 3 },
			{ id = "mon_dragon_cultist", weight = 3 },
		},
		bosses = { { id = "mon_elder_dragon", weight = 1 } },
		chestRarityWeights = { 9, 32, 31, 14, 11, 3 },
		rewardGoldBase = 2830, -- 仮（M7b-6）
		sellableItems = { { id = "itm_dragon_scale", weight = 1 } },
		jobPotionTargets = { "job_mage", "job_sage" },
	},
	{
		id = "dng_demon_gate",
		unlockGold = 3000000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "魔界の門",
		nameEn = "Demon Gate",
		stage = 11,
		strengthMult = 0.98557, -- D-403
		mapStuds = 99.3, -- 3D の地図でギルドの街からの直線距離（D-343）
		campSeconds = 30, -- 片道ごとに道の途中でキャンプ（D-344。終盤は所要 約245秒を保つ：D-098）
		floors = 19,
		terrainTags = { "indoor" },
		ratios = ARCANE,
		monsters = {
			{ id = "mon_demon_knight", weight = 3 },
			{ id = "mon_hellhound", weight = 2 },
			{ id = "mon_abyss_caster", weight = 5 },
		},
		bosses = { { id = "mon_gate_keeper", weight = 1 } },
		chestRarityWeights = { 6, 31, 34, 14, 10, 5 },
		rewardGoldBase = 4110, -- 仮（M7b-6）
		sellableItems = { { id = "itm_demon_horn", weight = 1 } },
		jobPotionTargets = { "job_thief", "job_ninja" },
	},
	{
		id = "dng_sky_throne",
		unlockGold = 6000000, -- 踏破の前にゴールドで解放する金額（仮。D-279）
		name = "天空の玉座",
		nameEn = "Sky Throne",
		stage = 12,
		mapStuds = 86.7, -- 3D の地図でギルドの街からの直線距離（D-343）
		campSeconds = 45, -- 片道ごとに道の途中でキャンプ（D-344。所要 約270秒を保つ：D-098）
		floors = 21,
		terrainTags = { "outdoor" },
		ratios = DRAGON,
		monsters = {
			{ id = "mon_sky_sentinel", weight = 4 },
			{ id = "mon_storm_spirit", weight = 3 },
			{ id = "mon_fallen_seraph", weight = 3 },
		},
		bosses = { { id = "mon_sky_tyrant", weight = 1 } },
		chestRarityWeights = { 1, 12, 30, 32, 15, 10 },
		rewardGoldBase = 5960, -- 仮（M7b-6）
		sellableItems = { { id = "itm_sky_feather", weight = 1 } },
		jobPotionTargets = { "job_priest", "job_bishop" },
	},
	-- 深層（13〜16番目：D-407）。装備で進む。宝箱の表・rewardGoldBase は MX-4 B案の第2版の値（仮）
	{
		id = "dng_deep_iron_fortress",
		name = "鋼鉄の要塞・深層",
		nameEn = "Deep Iron Fortress",
		deepOf = "dng_iron_fortress",
		deepMult = 1.3,
		mapStuds = 55.4,
		floors = 21,
		terrainTags = { "indoor" },
		ratios = ARMORED_STRONG,
		monsters = {
			{ id = "mon_iron_golem", weight = 4 },
			{ id = "mon_clockwork_soldier", weight = 4 },
			{ id = "mon_arcane_turret", weight = 2 },
		},
		bosses = { { id = "mon_fortress_colossus", weight = 1 } },
		chestRarityWeights = { 0, 8, 28, 36, 14, 13, 15 }, -- D-418（7・8段目を出やすく。装備集めの終わりを早める）
		rewardGoldBase = 8640,
		sellableItems = { { id = "itm_steel_cog", weight = 1 } },
		jobPotionTargets = { "job_warrior", "job_knight" },
	},
	{
		id = "dng_deep_dragon_nest",
		name = "竜の巣・深層",
		nameEn = "Deep Dragon's Nest",
		deepOf = "dng_dragon_nest",
		deepMult = 1.5, -- D-416（D-407 の 1.69 から。16番目の初回踏破をやることがなくなる日のころに）
		mapStuds = 92.4,
		floors = 23,
		terrainTags = { "outdoor" },
		ratios = DRAGON,
		monsters = {
			{ id = "mon_drake", weight = 4 },
			{ id = "mon_wyvern", weight = 3 },
			{ id = "mon_dragon_cultist", weight = 3 },
		},
		bosses = { { id = "mon_elder_dragon", weight = 1 } },
		chestRarityWeights = { 0, 7, 27, 37, 14.3, 13.17, 20, 6 }, -- D-418（7・8段目を出やすく。装備集めの終わりを早める）
		rewardGoldBase = 12530,
		sellableItems = { { id = "itm_dragon_scale", weight = 1 } },
		jobPotionTargets = { "job_mage", "job_sage" },
	},
	{
		id = "dng_deep_demon_gate",
		name = "魔界の門・深層",
		nameEn = "Deep Demon Gate",
		deepOf = "dng_demon_gate",
		deepMult = 1.8, -- D-416（2.2 から）
		mapStuds = 99.3,
		campSeconds = 30,
		floors = 23,
		terrainTags = { "indoor" },
		ratios = ARCANE,
		monsters = {
			{ id = "mon_demon_knight", weight = 3 },
			{ id = "mon_hellhound", weight = 2 },
			{ id = "mon_abyss_caster", weight = 5 },
		},
		bosses = { { id = "mon_gate_keeper", weight = 1 } },
		chestRarityWeights = { 0, 6.5, 26, 38, 14.8, 12.64, 25, 9 }, -- D-418（7・8段目を出やすく。装備集めの終わりを早める）
		rewardGoldBase = 18170,
		sellableItems = { { id = "itm_demon_horn", weight = 1 } },
		jobPotionTargets = { "job_thief", "job_ninja" },
	},
	{
		id = "dng_deep_sky_throne",
		name = "天空の玉座・深層",
		nameEn = "Deep Sky Throne",
		deepOf = "dng_sky_throne",
		deepMult = 2.05, -- D-416（3.0 から）
		mapStuds = 86.7,
		campSeconds = 45,
		floors = 25,
		terrainTags = { "outdoor" },
		ratios = DRAGON,
		monsters = {
			{ id = "mon_sky_sentinel", weight = 4 },
			{ id = "mon_storm_spirit", weight = 3 },
			{ id = "mon_fallen_seraph", weight = 3 },
		},
		bosses = { { id = "mon_sky_tyrant", weight = 1 } },
		chestRarityWeights = { 0, 6.5, 25.9, 37.9, 14.9, 12.7, 30, 12 }, -- D-418（7・8段目を出やすく。装備集めの終わりを早める）
		rewardGoldBase = 26350,
		sellableItems = { { id = "itm_sky_feather", weight = 1 } },
		jobPotionTargets = { "job_priest", "job_bishop" },
	},
}
