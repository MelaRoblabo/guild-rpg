--!strict
-- Robux で売る品（D-458。ゲーム仕様書10章、docs/reports/Monetization_plan.md）
--   products：1回ごとに買う品（Developer Products）。passes：1回買えばずっと効く品（ゲームパス）
--   robloxId：開発版（宇宙 universes.dev）で作った商品・ゲームパスの番号（2026-12-17 に Open Cloud で作った。0 は買えない）
--   robloxIdProd：本番（宇宙 universes.prod）で作った番号（2026-12-21 に Open Cloud で作った。0 は本番ではまだ買えない）。商品は宇宙ごとなので番号が違う。
--     本番のサーバー・端末では、読み込む前に MasterData.forUniverse が robloxId をこちらに差し替える
--   price：画面に出す値段（Robux）。本当の値段は Roblox の商品の設定が決める。そろえておく
--   items：買ったら入る物 { [アイテムID] = 数 }
--   firstTime：初回限定（アカウントで1回だけ）。regularId：同じ中身の通常の品（画面で並べる・通常の値段を出す）
--   random：中身を抽選に使う品（手鏡＝顔の抽選・チケット＝引き直し）。確率を出し、PolicyService で買えない人には出さない（D-458 ⑤）
--   effects（パス）：speed2x＝ダンジョンへの行き帰りの移動が travelMult 倍（D-458 ⑥）。vipDaily＝毎日 vipDaily の物を受け取れる

return {
	products = {
		{
			id = "prd_locket_first",
			robloxId = 3747095134,
			robloxIdProd = 3749295566,
			price = 9,
			items = { itm_potion_appearance_keep = 3 },
			firstTime = true,
			regularId = "prd_locket",
		},
		{
			id = "prd_ticket_first",
			robloxId = 3747095144,
			robloxIdProd = 3749295580,
			price = 9,
			items = { itm_slot_ticket = 100 },
			firstTime = true,
			regularId = "prd_ticket",
			random = true,
		},
		{
			id = "prd_mirror_first",
			robloxId = 3747095148,
			robloxIdProd = 3749295593,
			price = 9,
			items = { itm_potion_appearance_change = 10 },
			firstTime = true,
			regularId = "prd_mirror",
			random = true,
		},
		{
			id = "prd_locket",
			robloxId = 3747095154,
			robloxIdProd = 3749295621,
			price = 79,
			items = { itm_potion_appearance_keep = 3 },
		},
		{
			id = "prd_mirror",
			robloxId = 3747095157,
			robloxIdProd = 3749295634,
			price = 59,
			items = { itm_potion_appearance_change = 10 },
			random = true,
		},
		{
			id = "prd_ticket",
			robloxId = 3747095164,
			robloxIdProd = 3749295651,
			price = 59,
			items = { itm_slot_ticket = 100 },
			random = true,
		},
		{
			id = "prd_training",
			robloxId = 3747095172,
			robloxIdProd = 3749295670,
			price = 30,
			items = { itm_training_ticket = 10 },
		},
	},
	-- 広告（Roblox 公式の動画の広告）を最後まで見たお礼（D-512）。Roblox の決まりで、お礼は商品（Developer Products）で、
	-- 抽選の品にはできない（手鏡・チケットは不可）。持っている数が0のときだけ・1日1回（Calendar の日）
	--   robloxId が 0 なら広告のボタンもショップの品も出さない。ショップにも1個の品として並ぶ（お礼は店でも買える品という決まり）
	--   2026-12-23 に開発版と本番の両方に Open Cloud で作った（29 R はユーザーの判断）
	ad = {
		id = "prd_locket_one",
		robloxId = 3750523285,
		robloxIdProd = 3750523297,
		price = 29,
		items = { itm_potion_appearance_keep = 1 },
	},
	passes = {
		{
			id = "pass_speed2x",
			robloxId = 2128094486,
			robloxIdProd = 2132177720,
			price = 79,
			effects = { speed2x = true },
		},
		{
			id = "pass_vip",
			robloxId = 2128324461,
			robloxIdProd = 2131446118,
			price = 249,
			effects = { speed2x = true, vipDaily = true },
		},
	},
	-- 開発版と本番のエクスペリエンス（宇宙）の番号（2026-12-21 に本番を分けた）
	universes = { dev = 10780161110, prod = 10791994147 },
	-- 速度2倍の移動の倍率（片道の秒に掛ける）
	travelMult = 0.5,
	-- VIP の毎日の受け取り（その日にゲームに来て押す。日は Calendar の日）
	vipDaily = {
		itm_potion_appearance_keep = 1,
		itm_potion_appearance_change = 3,
		itm_slot_ticket = 20,
		itm_training_ticket = 20,
	},
	-- 受け取り済みの購入の番号をいくつまで覚えるか（同じ購入を二度渡さないため。古い順に忘れる）
	receiptMemory = 200,
}
