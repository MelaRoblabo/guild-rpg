--!strict
-- 別の世界の開封演出（最大の段だけ。D-517・D-518・D-519・D-522・D-523・D-533。docs/reports/ChestFx_max8_design.md）の初出しの表。値はすべて仮
-- ねらい：「次の演出はなんだろう」で遊び続けてもらう。踏破の瞬間（もう盛り上がっている）でなく、大きな出来事が途切れた谷に置き、
-- 遊びがルーチンになる約3時間までに8種を見せ終える
-- worlds：見せる順
--   id      演出の鍵（src/client/chest/FxDirector の WORLDS）
--   minutes 遊んだ時間の累計がこの分に届いたら、次の開封で見せる
--   wait    大きな出来事（初回踏破・転生）の直後なら静かになるまで待つ。この分だけ待っても静かにならなければ見せる
--   badgeId・badgeIdProd 見た人に付ける Roblox のバッジ（開発版・本番。0 はまだない：付けない。src/server/Badges）
-- 見せるときは、最初の1箱を「誰かの戦力がはっきり上がる武器」にする（ChestFx.pendingWorld・Chest.worldItem）
return {
	worlds = {
		{ id = "meadow", minutes = 8, wait = 3, badgeId = 1832740761967553, badgeIdProd = 1383407658786593 }, -- 光の大草原：初日をやめる前（1回15分の人）
		{ id = "ocean", minutes = 20, wait = 5, badgeId = 4008418008995361, badgeIdProd = 4364154841625551 }, -- 部屋が海に沈む：1回目の転生のあと（1回15分の人の2回目の間に）
		{ id = "dragon", minutes = 36, wait = 10, badgeId = 3120246649806685, badgeIdProd = 431240616764510 }, -- 竜の宝：一番派手なものを、早くやめる人にも見せる
		{ id = "clockwork", minutes = 62, wait = 10, badgeId = 3066468105946476, badgeIdProd = 2123091338911827 }, -- からくり宝箱：2回目の転生のあとの長い谷
		{ id = "pillar", minutes = 82, wait = 10, badgeId = 2675572364802754, badgeIdProd = 2461195850384453 }, -- 天を貫く光の柱：同じ谷の後半
		{ id = "starforge", minutes = 112, wait = 10, badgeId = 3640914382396395, badgeIdProd = 2644762795187036 }, -- 星の鍛冶場：地下大迷宮のあと
		{ id = "worldtree", minutes = 142, wait = 10, badgeId = 2220203290827159, badgeIdProd = 1977088548876657 }, -- 世界樹：4回目の転生のあと
		{ id = "warp", minutes = 175, wait = 10, badgeId = 4084460553068340, badgeIdProd = 351882525289440 }, -- 異空間ワープ：ルーチンになる手前
	},
	quietMinutes = 5, -- 大きな出来事からこの分だけたったら「谷」とみなす
	gapMinutes = 10, -- 初出しは、前の別の世界の演出（初出しも2回目からも）から必ずこの分だけあける（長く遊んだあとの人にも続けて出さない）
	repeatMinutes = 30, -- 2回目から：前の別の世界の演出から遊んだ時間でこの分がたったら、次の最大の演出が別の世界の演出になる。それまではいつもの最大の演出
	warmMinutes = 4, -- 初出しのこの分だけ前から、絵と音を裏で読み始める（始めた直後の読み込みに重ねない）
	-- 8種すべてを見た人のバッジ。requires は8種の鍵（全部見るまで付かない）
	allBadge = {
		badgeId = 800851097135223,
		badgeIdProd = 1272472303692806,
		requires = { "meadow", "ocean", "worldtree", "clockwork", "pillar", "starforge", "dragon", "warp" },
	},
	-- 別の世界の演出で出る品（初出しも2回目からも）のグレードに足す数（上限は鍛冶と同じ smith.maxGrade）。
	-- 特別な演出のあとの品が「こんなもの？」とならないように、ふつうに引いた品より強くする
	gradeUp = 2,
	-- 当てる品（初出し）。maxRarity レアリティの上限（その山の表の一番上も超えない）
	--   weaponRolls 武器を引く回数の上限。weaponMinGain 職業に合う誰かの戦力がこの割合以上あがる武器なら決める
	--   rolls そういう武器が出ないとき（もう強い武器を持っている）に、枠を問わず最大の演出に届く品を引く回数の上限（それも出なければ次の開封へ持ち越す）
	--   tierBelow 踏破した一番深いダンジョンから、この段より浅い山では当てない（強くなる品が出ないので）
	first = { maxRarity = 4, weaponRolls = 300, weaponMinGain = 0.15, rolls = 12000, tierBelow = 2 },
}
