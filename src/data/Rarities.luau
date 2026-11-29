--!strict
-- レアリティ（ゲーム仕様書06章、D-085）。rank は 1 からの連番。
-- ゲームを拡張するときは末尾に行を足す（D-085）。足したら次も合わせて伸ばす：
--   Constants.equipRarityMult / sellRarityMult、各ダンジョンの chestRarityWeights（tools/sim/DungeonTemplates）
--   開封演出の判定（D-317）は equipRarityMult から自動で付いてくる
-- リリース時はミシック（6）が最上位。

return {
	{ id = "rar_common", rank = 1, name = "コモン", nameEn = "Common" },
	{ id = "rar_uncommon", rank = 2, name = "アンコモン", nameEn = "Uncommon" },
	{ id = "rar_rare", rank = 3, name = "レア", nameEn = "Rare" },
	{ id = "rar_epic", rank = 4, name = "エピック", nameEn = "Epic" },
	{ id = "rar_legend", rank = 5, name = "レジェンド", nameEn = "Legendary" },
	{ id = "rar_mythic", rank = 6, name = "ミシック", nameEn = "Mythic" },
}
