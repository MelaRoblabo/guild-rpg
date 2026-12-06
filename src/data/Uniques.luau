--!strict
-- ユニークキャラ（ゲーム仕様書02章 §2、D-055、企画書§16.7 仮採用）
-- 名前・見た目・職業・ステータス・ギフトが固定。面接の引き直しはない（固定値）
-- acquire: "visitor"＝雇用候補に「特別な訪問者」として出る（Constants.specialVisitorChance）
--          "firstClear:<dungeonId>"＝そのダンジョンの初回踏破報酬（M5 で実装）
-- jobChange: "line"＝同じ系統内のみ転職可 / "none"＝転職不可（固有職業）
-- 試作用の3体（仮）と、ログインボーナス7日目の1人（D-332・D-334）
-- acquire = "login" は loginOrder を持つ（配るのは loginOrder の一番小さい1人だけ：D-332）

return {
	{
		id = "uni_garrett",
		name = "Old Garrett",
		gender = "m",
		appearanceId = "uni_garrett",
		jobId = "job_warrior",
		baseStats = { str = 22, mag = 6, agi = 14, dex = 14, hp = 70 },
		giftIds = { "gift_sturdy" },
		acquire = "visitor",
		jobChange = "line",
	},
	{
		id = "uni_lyra",
		name = "Stargazer Lyra",
		gender = "f",
		appearanceId = "uni_lyra",
		jobId = "job_mage",
		baseStats = { str = 6, mag = 24, agi = 16, dex = 16, hp = 50 },
		giftIds = { "gift_lucky" },
		acquire = "visitor",
		jobChange = "line",
	},
	{
		id = "uni_bran",
		name = "Silver Bran",
		gender = "m",
		appearanceId = "uni_bran",
		jobId = "job_knight",
		baseStats = { str = 24, mag = 6, agi = 12, dex = 12, hp = 74 },
		giftIds = { "gift_sturdy" }, -- D-314：退魔の才は廃止して頑健へ
		-- 騎士の古城の初回踏破の報酬から外した（2026-12-06 ユーザー指示：別の使い方をする）。決まるまでどこからも入手しない
		acquire = "none",
		jobChange = "none",
	},
	-- ログインボーナス7日目のユニーク（D-332・D-334）。毎回カレンダーで見せて目標にさせる。
	-- 見た目と職業を重視し、強さは雇用の新人の平均より少し上（D-165）：ナイトに効く STR・HP が平均（各20.5・HP50）より上
	{
		id = "uni_sylwen",
		name = "Verdant Sylwen",
		gender = "f",
		appearanceId = "uni_sylwen",
		jobId = "job_knight",
		baseStats = { str = 24, mag = 10, agi = 18, dex = 14, hp = 70 },
		giftIds = { "gift_laststand" },
		acquire = "login",
		loginOrder = 1,
		jobChange = "none",
	},
}
