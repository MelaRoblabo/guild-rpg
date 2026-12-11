--!strict
-- 初期状態（Q-020 仮。D-097：初期の冒険者は4項目合計約80＝雇用の平均並み。D-376 で3人に）
-- 4職業1人ずつ、Lv1、コモン+0（アイテムレベル1）の装備。古い墓地を確実に踏破できること（01章：最初の宝箱1分以内）
-- 見た目ID・名前は仮（見た目データは M3 で用意する）

return {
	gold = 500,
	expansions = {
		partySlots = 1,
		candidateSlots = 3,
		rosterSize = 8,
		warehouseSize = 300,
		trainingLevel = 1, -- D-077
	},
	-- 自動売却の初期値（D-167）：最初からオン。コモン・アンコモンを売り、修飾語つきは残す
	-- 売却用アイテム（素材）はこの設定にかかわらず常に自動で売る（D-167）
	autoSell = { enabled = true, maxRarity = 2, keepModified = true, sellWeaker = true }, -- D-350：弱い品も売る（初期はオン）
	-- 一覧の並べ方と一括売却の上限の初期値（D-117・D-119・D-231 ⑮）。前回選んだものはサーバーに保存する
	-- 冒険者の一覧は Lv の高い順、倉庫はレアリティの高い順。条件の一括売却の上限はレア
	-- 設定の初期値（S-61、D-117・D-237 ③）：音量は 0〜volumeSteps
	preferences = {
		musicVolume = 8,
		soundVolume = 8,
		voiceVolume = 8, -- 受付嬢の声（D-377）
		voice = true, -- 声のオンオフ（D-377）
		chestAnimation = true,
		lessFlashing = false,
		returnToast = true,
		cutIns = true,
	},
	-- 一括売却の初期の入切（D-303）：Common・Uncommon・Rare を売る、プラスは売る。
	-- エンチャント装備はランクごと（D-313 ③）：低ランク（オマケ）は売り、中・高は売らない（自動売却が残すのと同じ線）
	listPrefs = {
		advSort = "level",
		advDesc = true,
		whSort = "rarity",
		whDesc = true,
		bulkSellRarities = { 1, 2, 3 },
		bulkSellEnchantTiers = { 1 },
		bulkSellPlus = true,
	},
	-- 初期の冒険者は3人（D-376）。戦士の Aldo は Tutorial.skipReinforcement へ移した（雇う前にスキップしたとき・
	-- チュートリアルなしで作る状態（ツール・テスト）では先頭に加わる）
	adventurers = {
		{
			name = "Lin",
			level = 5, -- 最初のレベル（D-406：転生をばらけさせる。仮）
			gender = "f",
			appearanceId = "chr_f_nor_phy_01",
			jobId = "job_thief",
			baseStats = { str = 20, mag = 8, agi = 26, dex = 26, hp = 50 },
			giftIds = { "gift_trapsense" },
			equipment = { weapon = "eq_wpn_dagger", armor = "eq_arm_leather", sub = "eq_sub_ring_wind" },
		},
		{
			name = "Theo",
			level = 3, -- 最初のレベル（D-406：転生をばらけさせる。仮）
			gender = "m",
			appearanceId = "chr_m_nor_mag_01",
			jobId = "job_mage",
			baseStats = { str = 8, mag = 30, agi = 22, dex = 20, hp = 46 },
			giftIds = { "gift_swift" },
			equipment = { weapon = "eq_wpn_staff", armor = "eq_arm_robe", sub = "eq_sub_ring_wisdom" },
		},
		{
			name = "Mira",
			level = 1, -- 最初のレベル（D-406：転生をばらけさせる。仮）
			gender = "f",
			appearanceId = "chr_f_nor_mag_01",
			jobId = "job_priest",
			baseStats = { str = 10, mag = 28, agi = 20, dex = 22, hp = 52 },
			giftIds = { "gift_lucky" },
			equipment = { weapon = "eq_wpn_mace", armor = "eq_arm_vestment", sub = "eq_sub_ring_wisdom" },
		},
	},
}
