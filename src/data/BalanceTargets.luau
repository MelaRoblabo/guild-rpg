--!strict
-- バランスの目標の表（MB。docs/system/04_master_data.md §13、決定 D-291〜D-296）
-- ゲームの動きには使わない。成績表のツール（tools/balance）がこの表だけを読んで合否を出す。
-- 目標を変えるときは、先に決定ログを変え、この表を直す（ツールの中に目標の値を書かない）。
--
-- 各行：
--   id       : 目標のID（bal_ で始まる）
--   decision : 根拠の決定ID（複数は「D-160・D-200」のように並べる）
--   name     : 成績表に出す名前
--   source   : 測る道具。"autoplay"（1日の流れ。09章 §3）／"sim"（探索シミュレーター。09章 §2）
--   metric   : 道具が出す指標の名前（tools/balance/Metrics.luau が計算する）
--   judge    : 判定の仕方
--     "near"     : 平均が value の ±tol（割合）に入る。tolAbs があれば絶対値の幅
--     "atLeast"  : 平均（sim は各ダンジョンの値）が value 以上
--     "atMost"   : 平均（sim は各ダンジョンの値）が value 以下
--     "share"    : 入手先の配分（%）。columns の各列が ±tolPt（ポイント）に入る。列を書かない入手先は判定しない
--     "baseline" : 合否の線を置かず、保存した基準の値から大きくずれたら警告する（D-295）
--   value    : near・atLeast・atMost の値。型ごとに違うときは byProfile、ダンジョンごとに違うときは byDungeon（value より優先）
--   profiles : 測る型（"light"・"core"・"heavy"）。autoplay だけ
--   friends  : 友達の数（ctx.friendCount）。省略すると 0
--
-- 配分の列：adventure（冒険。留守番を含む：D-200）・quest・login・playtime・friend・mapevent（商人の数量限定の品を含む：D-325）

return {
	-- 判定に使う seed の数（D-291：5つの seed の平均）
	seeds = 5,

	targets = {
		-- 進行速度
		{
			id = "bal_days_to_max_growth",
			decision = "D-161・D-199・D-291・D-299・D-320・D-348",
			name = "最大の育成までの暦日数",
			source = "autoplay",
			metric = "daysToMaxGrowth",
			judge = "near",
			byProfile = { light = 94, core = 30, heavy = 10 }, -- ライトは D-348（D-342〜D-345 の後の実測を受け入れる。D-299 では 110）、ヘビーは D-320（D-319 の型から）
			tol = 0.10,
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_milestones",
			decision = "D-295",
			name = "途中の目安の日（初めての転生・パーティ枠・ダンジョンの解放）",
			source = "autoplay",
			metric = "milestoneDays",
			judge = "baseline",
			profiles = { "light", "core", "heavy" },
		},

		-- オンラインと留守番（D-292：経験値は外し、留守番が動く6時間までの分で割る）
		{
			id = "bal_online_ratio_gold",
			decision = "D-161・D-292",
			name = "1時間あたりの価値 オンライン÷留守番：ゴールド（探索）",
			source = "autoplay",
			metric = "onlineRatioGold",
			judge = "atLeast",
			value = 10,
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_online_ratio_chests",
			decision = "D-161・D-200・D-292",
			name = "1時間あたりの価値 オンライン÷留守番：宝箱（レイドの宝箱込み）",
			source = "autoplay",
			metric = "onlineRatioChests",
			judge = "atLeast",
			value = 10,
			profiles = { "light", "core", "heavy" },
		},

		-- 経済
		{
			id = "bal_gold_pileup",
			decision = "D-163・D-296",
			name = "ゴールドの積み上がり（最後の転生までの 残高÷その日の収入 の最大）",
			source = "autoplay",
			metric = "maxBalanceDays",
			judge = "atMost",
			value = 3,
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_merchant_good",
			decision = "D-204",
			name = "旅の商人の品のうち「誰かの今の装備より良い品」の割合",
			source = "autoplay",
			metric = "merchantGoodShare",
			judge = "near",
			value = 0.15,
			tolAbs = 0.05, -- 仮（判定の幅は決定なし。D-204 は「約15%」）
			profiles = { "core" },
		},

		-- 報酬の入手先の配分（コアで合わせる：D-200）
		{
			id = "bal_share_gold",
			decision = "D-160・D-200・D-205・D-333・D-355",
			name = "入手先の配分：ゴールド（直接）",
			source = "autoplay",
			metric = "shareGold",
			judge = "share",
			columns = { adventure = 60, quest = 20, login = 0, playtime = 10, mapevent = 5 }, -- ログインの 5%（D-332 で最初の7日だけ）は冒険へ（D-333）。D-355：クエストの宝箱の中身の分を直接のゴールドに移したので quest 10 → 20、adventure 70 → 60
			tolPt = 5, -- 仮（判定の幅は決定なし）
			profiles = { "core" },
		},
		{
			id = "bal_share_chests",
			decision = "D-160・D-200・D-333・D-355",
			name = "入手先の配分：宝箱",
			source = "autoplay",
			metric = "shareChests",
			judge = "share",
			columns = { adventure = 85, quest = 0, login = 0, playtime = 5, mapevent = 10 }, -- ログインの 5%（D-332）は冒険へ（D-333）。D-355：クエストは宝箱を出さないので 10% を冒険へ
			tolPt = 5, -- 仮
			profiles = { "core" },
		},
		{
			id = "bal_share_tickets",
			decision = "D-160・D-200・D-325・D-328・D-333",
			name = "入手先の配分：ステータススロットチケット",
			source = "autoplay",
			metric = "shareTickets",
			judge = "share",
			columns = { adventure = 10, quest = 57, login = 3, playtime = 5, mapevent = 25 }, -- ギルドLvの 25%（D-325 で廃止）は旅の商人の在庫（D-328）へ、ログインの 12pt（D-332 で最初の7日だけ）はデイリーへ（D-333）。仮
			tolPt = 5, -- 仮
			profiles = { "core" },
		},
		-- 指南書・手鏡・ロケットはアイテムごとの1日あたりの数で見る（D-330。D-293・D-298 の3つまとめの割合と数は廃止）
		{
			id = "bal_manuals_per_day",
			decision = "D-330",
			name = "職業の指南書の1日あたりの数（宝箱のレアドロップだけ。今の水準）",
			source = "autoplay",
			metric = "manualsPerDay",
			judge = "near",
			value = 5.7, -- 仮。D-330 の前と同じ確率（0.014 × 0.4）で出る指南書の数（コアの実測 5.68）
			tol = 0.25, -- 仮
			profiles = { "core" },
		},
		{
			id = "bal_mirrors_per_day",
			decision = "D-329・D-330",
			name = "変身の手鏡の1日あたりの数（初回踏破・プレイ時間30分・ウィークリー・レアダンジョン）",
			source = "autoplay",
			metric = "mirrorsPerDay",
			judge = "near",
			value = 1.9, -- 仮。30日で初回踏破12・プレイ時間30・ウィークリー4・レアダンジョン約10
			tol = 0.25, -- 仮
			profiles = { "core" },
		},
		{
			id = "bal_lockets_per_day",
			decision = "D-329・D-330",
			name = "形見のロケットの1日あたりの数（初回踏破・ウィークリー）",
			source = "autoplay",
			metric = "locketsPerDay",
			judge = "near",
			value = 0.55, -- 仮。30日で初回踏破12・ウィークリー4
			tol = 0.25, -- 仮
			profiles = { "core" },
		},
		{
			id = "bal_friend_gold",
			decision = "D-157・D-160",
			name = "フレンドのゴールドの割合（友達1人）",
			source = "autoplay",
			metric = "friendGoldShare",
			judge = "near",
			value = 5,
			tolAbs = 2, -- 仮
			profiles = { "core" },
			friends = 1,
		},

		-- レイド
		{
			id = "bal_raid_parties",
			decision = "D-179・D-203",
			name = "レイドの討伐に要ったパーティ数（1でときどき・2でたいてい）",
			source = "autoplay",
			metric = "raidPartiesNeeded",
			judge = "baseline",
			profiles = { "core" },
		},

		-- 探索（シミュレーター。段階のパーティは tools/sim/Stages.luau）
		{
			id = "bal_stage_clear",
			decision = "D-069・D-403",
			name = "想定段階のパーティでの踏破率（約60%。古い墓地は確実に宝箱を持ち帰る。5〜11つ目は D-403 の実測）",
			source = "sim",
			metric = "stageClearRate",
			judge = "near",
			value = 0.60,
			byDungeon = {
				dng_graveyard = 0.97, -- 01章：最初のダンジョンは確実に宝箱を持ち帰れること
				-- D-403：5〜11つ目は強さの倍率（strengthMult）を掛けた後の実測を目標にする（想定段階の強さの伸びが5つ目で跳ねるため）
				dng_sunken_temple = 0.97,
				dng_mist_forest = 0.95,
				dng_labyrinth = 0.90,
				dng_abbey = 0.94,
				dng_iron_fortress = 0.90,
				dng_dragon_nest = 0.85,
				dng_demon_gate = 0.69,
			},
			tolAbs = 0.10, -- 仮（D-069 は「約60%」）
		},
		{
			id = "bal_stage_time",
			decision = "D-067・D-069・D-097・D-098・D-343・D-348",
			name = "想定段階のパーティでの所要秒（中央値）",
			source = "sim",
			metric = "stageMedianSeconds",
			judge = "near",
			byDungeon = {
				-- D-348：D-343（片道は地図の距離から・所要時間の目標は廃止）の後の実測をそのまま受け入れ、ずれを見張る基準にする
				dng_graveyard = 63, -- D-067 の「1分以内」は D-343 で約1分を許容
				dng_ruins = 78,
				dng_tower = 86,
				dng_castle = 111,
				dng_sunken_temple = 111,
				dng_mist_forest = 136,
				dng_labyrinth = 148,
				dng_abbey = 141,
				dng_iron_fortress = 138,
				dng_dragon_nest = 184,
				dng_demon_gate = 244, -- D-098：パーティ5つで帰還間隔約30秒（D-344 のキャンプ込み）
				dng_sky_throne = 269, -- D-098（D-344 のキャンプ込み）
			},
			tol = 0.10, -- 仮
		},
		{
			id = "bal_early_unlock_clear",
			decision = "D-279・D-294・D-300・D-348",
			name = "ゴールドで先に解放したダンジョンの踏破率（前のダンジョンで3/4育て、その装備を集めたパーティ）",
			source = "sim",
			metric = "earlyUnlockClearRate",
			judge = "atLeast",
			value = 0.10, -- D-348：各ダンジョンで10%以上（D-294 の 30% から。測るパーティも D-300 から変えた。実測は 10〜34%・平均21%）
		},
	},
}
