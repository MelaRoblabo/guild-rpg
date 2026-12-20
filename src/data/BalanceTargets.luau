--!strict
-- バランスの目標の表（MB。docs/system/04_master_data.md §13、決定 D-291〜D-296・D-405）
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
--     "observe"  : 合否の線を置かず、値を並べるだけ（線が未定のもの。D-405 ⑤）
--   value    : near・atLeast・atMost の値。型ごとに違うときは byProfile、ダンジョンごとに違うときは byDungeon（value より優先）
--   profiles : 測る型（"light"・"core"・"heavy"・"player"）。autoplay だけ。player は人に近い型（1日目に23時間続けて遊ぶ。
--              行き先は一番新しい未踏破・転生の引き直しなし・トレーニングなし。D-405 ③の序盤の時刻を測る）
--   friends  : 友達の数（ctx.friendCount）。省略すると 0
--
-- 配分の列：adventure（冒険。留守番を含む：D-200）・quest・login・playtime・friend・mapevent（商人の数量限定の品を含む：D-325）

return {
	-- 判定に使う seed の数（D-291：5つの seed の平均）
	seeds = 5,

	targets = {
		-- 進行速度（D-405 ①②：暦日数は「やることがなくなる日」で判定し、最大の育成はその 6〜7割の目安）
		{
			id = "bal_days_to_done",
			decision = "D-161・D-291・D-299・D-320・D-348・D-405・D-418",
			name = "やることがなくなる日（最後のダンジョンの初回踏破と、×1.1以上の装備の更新が1日1回を下回り続ける日の遅い方）",
			source = "autoplay",
			metric = "daysToDone",
			judge = "near",
			-- 日数は D-348（ライト）・D-320（ヘビー）のまま。D-405 で判定する日を最大の育成から変えた。
			-- 最後の目標は今は「最後のダンジョン（ダンジョンの並びの最後）の初回踏破」で代用（16番目の走破ができたらそれに）
			byProfile = { light = 94, core = 30, heavy = 10 },
			tol = 0.10,
			profiles = { "light", "core", "heavy" },
		},
		{
			-- D-451：最大の育成は「指南書なしで届く天井」になった（基本職は Lv80）。6〜7割の目安は完全な育成に移したので、並べるだけ
			id = "bal_max_growth_share",
			decision = "D-199・D-405・D-451",
			name = "最大の育成（指南書なしの天井）の日 ÷ やることがなくなる日",
			source = "autoplay",
			metric = "maxGrowthShareOfDone",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},
		{
			-- D-451：期間の 6〜7割の目安（D-405 ②）は完全な育成（全員が上位ジョブ Lv100）で測る。
			-- 自動プレイのボットが大型ダンジョンに入って指南書を集めるまでは届かないので、それまでは並べるだけ
			id = "bal_full_growth_share",
			decision = "D-405・D-451",
			name = "完全な育成（全員が上位ジョブ Lv100）の日 ÷ やることがなくなる日（6〜7割の目安。ボットが大型に入るまで並べるだけ）",
			source = "autoplay",
			metric = "fullGrowthShareOfDone",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_growth_end_share",
			decision = "D-405・D-419",
			name = "成長の最後のダンジョン（12番目）の初回踏破の日 ÷ やることがなくなる日（4〜5割）",
			source = "autoplay",
			metric = "growthEndShareOfDone",
			judge = "near",
			value = 0.45,
			tolAbs = 0.05,
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_done_parts",
			decision = "D-405",
			name = "やることがなくなる日の内訳（最後のダンジョンの初回踏破・装備の更新が静かになる日・最大の育成。経過日数）",
			source = "autoplay",
			metric = "doneParts",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},

		-- 序盤の時刻（D-405 ③：人に近い型のオンライン時間）と転生の分布（D-405 ⑦）
		{
			id = "bal_rebirth1_online",
			decision = "D-405",
			name = "1回目の転生の先頭（人に近い型のオンライン時間 h）",
			source = "autoplay",
			metric = "rebirth1LeadOnlineH",
			judge = "near",
			value = 0.5,
			tol = 0.25, -- 仮（D-405 は「約」）
			profiles = { "player" },
		},
		{
			id = "bal_rebirth2_online",
			decision = "D-405",
			name = "2回目の転生の先頭（人に近い型のオンライン時間 h）",
			source = "autoplay",
			metric = "rebirth2LeadOnlineH",
			judge = "near",
			value = 2,
			tol = 0.25, -- 仮
			profiles = { "player" },
		},
		{
			id = "bal_rebirth3_online",
			decision = "D-405",
			name = "3回目の転生の先頭（人に近い型のオンライン時間 h）",
			source = "autoplay",
			metric = "rebirth3LeadOnlineH",
			judge = "near",
			value = 4,
			tol = 0.25, -- 仮
			profiles = { "player" },
		},
		{
			id = "bal_heavy_day1_third_rebirth",
			decision = "D-405・D-417",
			-- D-417：人に近い型の3回目を約4時間にすると、ヘビー（自動プレイは約2倍速い）は夜の4時間で全員届く。それでよい（観察だけ）
			name = "1日目に3回目の転生に届いた人数（ヘビー。D-417 で観察だけ）",
			source = "autoplay",
			metric = "day1ThirdRebirthCount",
			judge = "observe",
			profiles = { "heavy" },
		},
		{
			id = "bal_rebirth_spread",
			decision = "D-405・D-406",
			name = "転生の時刻の分布（k 回目ごとの先頭・中央値・先頭と5人目の差。オンライン時間）",
			source = "autoplay",
			metric = "rebirthSpread",
			judge = "observe",
			profiles = { "light", "core", "heavy", "player" },
		},

		-- 節目の間隔（D-405 ④）
		{
			id = "bal_milestones_first30m",
			decision = "D-405・D-417",
			-- D-417：節目は多いほうが良い。下限だけ（10分に1つ以上）
			name = "最初の30分（オンライン）の節目の数（3以上。多いほうが良い）",
			source = "autoplay",
			metric = "milestonesFirst30m",
			judge = "atLeast",
			value = 3,
			profiles = { "player" },
		},
		{
			id = "bal_milestone_gap_first30m",
			decision = "D-405",
			name = "最初の30分の節目のない一番長い間（分）",
			source = "autoplay",
			metric = "milestoneGapMaxFirst30m",
			judge = "atMost",
			value = 10,
			profiles = { "player" },
		},
		{
			id = "bal_milestones_to2h",
			decision = "D-405・D-417",
			-- D-417：節目は多いほうが良い。下限だけ（30分に1つ以上）
			name = "30分〜2時間（オンライン）の節目の数（3以上。多いほうが良い）",
			source = "autoplay",
			metric = "milestones30mTo2h",
			judge = "atLeast",
			value = 3,
			profiles = { "player" },
		},
		{
			id = "bal_milestone_gap_to2h",
			decision = "D-405",
			name = "30分〜2時間の節目のない一番長い間（分）",
			source = "autoplay",
			metric = "milestoneGapMax30mTo2h",
			judge = "atMost",
			value = 30,
			profiles = { "player" },
		},
		{
			id = "bal_late_login_milestones",
			decision = "D-405",
			name = "オンライン2時間より後の、1回の遊びの節目の数（平均。1〜3）",
			source = "autoplay",
			metric = "lateLoginMilestonesMean",
			judge = "near",
			value = 2,
			tolAbs = 1,
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_milestone_density",
			decision = "D-405",
			name = "ログインごとの節目（最多・節目のある遊びの割合など）",
			source = "autoplay",
			metric = "milestoneDensity",
			judge = "observe",
			profiles = { "light", "core", "heavy", "player" },
		},

		-- 装備の更新（D-405 ⑤：線は計測の後。今は観察だけ）
		{
			id = "bal_upgrades_per_login",
			decision = "D-405",
			name = "装備の更新：1回の遊びあたりの回数と幅（×1.1以上・×1.3以上の割合）",
			source = "autoplay",
			metric = "upgradesPerLogin",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_upgrades_by_day",
			decision = "D-405",
			name = "装備の更新：日ごとの推移（1日あたりの回数・×1.1以上の割合）",
			source = "autoplay",
			metric = "upgradesByDay",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},

		-- 顔の道具（D-405 ⑥：1日目は足り、2〜3日目から不足。2日目以降の入手は転生の2〜3割）。
		-- 自動プレイは転生のたびに顔の道具を使いたいと考える（tools/autoplay/Schedule.luau の faceItemShare）
		{
			id = "bal_face_first_short",
			decision = "D-405",
			name = "手鏡・ロケットが初めて足りなくなる暦日（2〜3日目）",
			source = "autoplay",
			metric = "faceItemsFirstShortDay",
			judge = "near",
			value = 2.5,
			tolAbs = 0.5,
			profiles = { "core", "heavy" },
		},
		{
			-- D-434：クエストで手鏡・ロケットを目当てとして多めに出すことにしたので、2〜3割の目標（D-405 ⑥）は外し、並べるだけにする。
			-- D-434 の時点：ライト 0.88・コア 0.80・ヘビー 0.41
			id = "bal_face_supply",
			decision = "D-405・D-434",
			name = "2日目以降の手鏡・ロケットの入手 ÷ 転生の回数",
			source = "autoplay",
			metric = "faceItemsSupplyRatio",
			judge = "observe",
			profiles = { "light", "core", "heavy" },
		},
		{
			id = "bal_face_by_day",
			decision = "D-405",
			name = "手鏡・ロケット：日ごとの入手・使用・不足・残り",
			source = "autoplay",
			metric = "faceItemsByDay",
			judge = "observe",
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

		-- オンラインと留守番（D-292：経験値は外し、留守番が動く上限（offlineMaxSeconds）までの分で割る）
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
			decision = "D-329・D-330・D-434",
			name = "変身の手鏡の1日あたりの数（初回踏破・プレイ時間30分・デイリーとウィークリーのクエスト）",
			source = "autoplay",
			metric = "mirrorsPerDay",
			judge = "near",
			value = 3.6, -- 仮。D-434：クエストの手鏡（デイリーの全部達成1・ウィークリーのお題1ずつ・全部達成3）で 1.9 → 3.6
			tol = 0.25, -- 仮
			profiles = { "core" },
		},
		{
			id = "bal_lockets_per_day",
			decision = "D-329・D-330・D-421・D-434",
			name = "形見のロケットの1日あたりの数（初回踏破・ウィークリーの日数のお題と全部達成）",
			source = "autoplay",
			metric = "locketsPerDay",
			judge = "near",
			value = 1.1, -- 仮。30日で初回踏破16・ウィークリー4・ログイン1（D-421：ダンジョンが16になった D-407 に合わせ 0.55 → 0.7）。D-434：ウィークリーで週3個にして 0.7 → 1.1
			tol = 0.25, -- 仮
			profiles = { "core" },
		},
		{
			-- D-430：フレンドの報酬はゴールドをやめて宝箱に。割合の目標は未定なので並べるだけ
			id = "bal_friend_chests",
			decision = "D-157・D-160・D-430",
			name = "フレンドの宝箱の割合（友達1人）",
			source = "autoplay",
			metric = "friendChestShare",
			judge = "observe",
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
