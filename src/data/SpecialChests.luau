--!strict
-- 特別な宝箱の表（D-166, D-171、docs/system/04_master_data.md §11、06章 §19）
-- 各行：id, pileKey, rarityWeights（%。[1]=コモン…）
-- spc_rare（レアダンジョン）は表を持たない：中身は相当するダンジョンの chestRarityWeights（D-171, D-185）
-- 中身のアイテムレベルは「開けたときに踏破している一番深いダンジョン」（D-171）
-- 開封演出は表で決めない（D-317：今の装備との比べ方と、この表の中での上位割合で決まる）
-- 出現率はすべて仮（M7b-6）

return {
	{ id = "spc_rare", pileKey = "special:rare" }, -- 鍵は special:rare:<相当するダンジョン>
	{
		id = "spc_raid",
		pileKey = "special:raid",
		rarityWeights = { 0, 0, 70, 22, 7, 1 }, -- 仮（M7b-6）。レイドのレアな宝箱（D-152）。段位1から
		-- 段位（D-412）：fromRank 以上の段位を倒した宝箱はこの表。7段目は段位10から 1%・8段目は段位20から 0.5%（仮。レアの分から回す）
		rankTables = {
			{ fromRank = 10, rarityWeights = { 0, 0, 69, 22, 7, 1, 15 } }, -- D-418
			{ fromRank = 20, rarityWeights = { 0, 0, 68.5, 22, 7, 1, 15, 8 } }, -- D-418
		},
	},
	{
		id = "spc_quest",
		pileKey = "special:quest",
		rarityWeights = { 50, 30, 15, 5 }, -- 仮（M7b-6）
	},
	{
		id = "spc_login",
		pileKey = "special:login",
		rarityWeights = { 50, 30, 15, 5 }, -- 仮（M7b-6）
	},
	{
		id = "spc_friend",
		pileKey = "special:friend",
		rarityWeights = { 50, 30, 15, 5 }, -- 仮（D-430）。クエスト・ログインと同じ表
	},
	{
		id = "spc_playtime",
		pileKey = "special:playtime",
		rarityWeights = { 70, 20, 8, 2 }, -- 仮（M7b-6）
	},
}
