--!strict
-- レアリティ（ゲーム仕様書06章、D-085）。rank は 1 からの連番。
-- ゲームを拡張するときは末尾に行を足す（D-085）。足したら次も合わせて伸ばす：
--   Constants.equipRarityMult / sellRarityMult / enchantCountWeights（D-410）、
--   LootTables.chest.equipmentCountByRank / rarityUpChanceByRank（D-409）、各ダンジョンの chestRarityWeights（tools/sim/DungeonTemplates）
--   画面：Tokens の色・ChestCommon の形（RARITY_COLOR・RARITY_SHAPE）・Images.chests の絵（なければ一番上の絵）
--   開封演出の判定（D-317）は equipRarityMult から自動で付いてくる
-- 7・8段目（エンシェント・ディバイン）は13番目以降のダンジョン（深層）とレイドの段位だけで出る（D-407）。名前は仮

return {
	{ id = "rar_common", rank = 1, name = "コモン", nameEn = "Common" },
	{ id = "rar_uncommon", rank = 2, name = "アンコモン", nameEn = "Uncommon" },
	{ id = "rar_rare", rank = 3, name = "レア", nameEn = "Rare" },
	{ id = "rar_epic", rank = 4, name = "エピック", nameEn = "Epic" },
	{ id = "rar_legend", rank = 5, name = "レジェンド", nameEn = "Legendary" },
	{ id = "rar_mythic", rank = 6, name = "ミシック", nameEn = "Mythic" },
	{ id = "rar_ancient", rank = 7, name = "エンシェント", nameEn = "Ancient" }, -- D-407
	{ id = "rar_divine", rank = 8, name = "ディバイン", nameEn = "Divine" }, -- D-407
}
