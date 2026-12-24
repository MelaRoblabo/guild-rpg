--!strict
-- 別の世界の開封演出（最大の段だけ。D-517・D-518・D-519。docs/reports/ChestFx_max8_design.md）の解放の表。値はすべて仮
-- worlds：解放の順。後ろの演出は、できあがったものから足す
--   id         演出の鍵（src/client/chest/FxDirector の WORLDS）
--   afterClear このダンジョンを初めて踏破すると解放する
--   badgeId・badgeIdProd 見た人に付ける Roblox のバッジ（開発版・本番。0 はまだない：付けない。src/server/Badges）
-- 解放してまだ見ていない演出があるとき、afterClear のダンジョンと同じか深い宝箱を開けると、
-- 最初の1箱を「最大の演出に届き、誰かの戦力が上がる品」にして、その演出を必ず1回見せる（ChestFx.worldItem）
--   maxRarity 当てる品のレアリティの上限。その山の表の一番上も超えない（出ないはずの品は当てない）
--   rolls     条件に合う品が出るまで引く回数の上限。出なければ次の開封へ持ち越す
return {
	worlds = {
		{ id = "meadow", afterClear = "dng_castle", badgeId = 1832740761967553, badgeIdProd = 0 }, -- 光の大草原：4つ目のダンジョン
		{ id = "ocean", afterClear = "dng_sunken_temple", badgeId = 4008418008995361, badgeIdProd = 0 }, -- 部屋が海に沈む：5つ目のダンジョン
		{ id = "worldtree", afterClear = "dng_mist_forest", badgeId = 2220203290827159, badgeIdProd = 0 }, -- 世界樹：6つ目のダンジョン
		{ id = "clockwork", afterClear = "dng_labyrinth", badgeId = 3066468105946476, badgeIdProd = 0 }, -- からくり宝箱：7つ目のダンジョン
		{ id = "pillar", afterClear = "dng_abbey", badgeId = 2675572364802754, badgeIdProd = 0 }, -- 天を貫く光の柱：8つ目のダンジョン
	},
	-- 8種すべてを見た人のバッジ。requires は8種の鍵（まだ作っていない演出も書いておく。全部見るまで付かない）
	allBadge = {
		badgeId = 0,
		badgeIdProd = 0,
		requires = { "meadow", "ocean", "worldtree", "clockwork", "pillar", "starforge", "dragon", "warp" },
	},
	first = { maxRarity = 4, rolls = 12000 }, -- エピック。古城で付けた人の戦力 +14%（中央値。自動プレイ5本）。1回あたり約0.2%で当たる
}
