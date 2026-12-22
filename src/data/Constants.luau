--!strict
-- ゲーム定数（docs/system/04_master_data.md §3）
-- 確率・重みの表は「配列」で持つ（辞書は走査順が不定で、乱数の結果が変わるため）。
-- 「仮」の値は M6 で調整する。

return {
	-- 戦闘（D-005, D-007, D-009, D-010, D-003）
	hitWeights = { 0.45, 0.25, 0.20, 0.10 },
	critCoef = 200,
	critCap = 0.30,
	critMult = 1.5,
	-- 連続行動（D-425）：行動のあと、この確率でもう1回行動する（1ターンに1回まで）
	--   確率 = clamp((実効agi ÷ ダンジョンの refAgi − 1) × extraActionCoef, 0, extraActionCap)
	extraActionCoef = 0.4,
	extraActionCap = 0.30,
	maxTurns = 30,
	monsterScalePerBattle = 0.20,

	-- イベント（D-014, D-015, D-017, D-018）。D-408：宝箱を少なく・重く（宝箱 0.40 → 0.10、減らした分は「なし」へ。仮）
	eventWeights = {
		{ id = "chest", weight = 0.10 },
		{ id = "item", weight = 0.15 },
		{ id = "trap", weight = 0.20 },
		{ id = "fountain", weight = 0.10 },
		{ id = "none", weight = 0.45 },
	},
	-- D-415（仮）：宝箱を少なく・重く（D-408）は序盤に効かせない。ダンジョンの段（tier）ごとの宝箱のイベントの重み。
	-- 並びにある段は eventWeights の宝箱の重みをこの値に替え、差は「なし」で埋める（アイテム・罠・泉の確率は変えない）。
	-- 並びより深い段は eventWeights のまま。1〜4つ目は D-408 の前の 0.40、5つ目から下げる
	chestEventWeightByTier = { 0.40, 0.40, 0.40, 0.40, 0.30, 0.22, 0.16, 0.12 },
	-- 宝箱のレアリティはダンジョンごとの出現率の表で決める（Dungeons.chestRarityWeights、D-085）
	fountainHealRate = 0.25,
	trapK = 40, -- D-067
	trapDamageRate = 0.20, -- D-067。ダンジョンごとに上書き可（Dungeons.trapDamageRate）

	-- 支援系（D-034, Q-004）
	healThreshold = 0.70,
	healCoef = 0.30, -- 仮

	-- 幸運（D-019, Q-004）
	luckyChancePerHolder = 0.30, -- D-070
	luckyChanceCap = 0.60, -- D-070

	-- 移動・再生（D-021, D-026, Q-004）
	travelSecondsPerDistance = 10, -- 仮
	-- 片道秒 = 距離 × travelSecondsPerDistance × clamp(ダンジョンの基準俊敏 ÷ 平均俊敏, Min, Max)（D-069）
	travelSpeedMin = 0.8, -- D-075：強くなって速くなる幅を抑える（帰還間隔30秒の目標）
	travelSpeedMax = 1.4,
	replaySecondsPerTurn = 1,
	replaySecondsPerEvent = 2,

	-- 個体補正（D-033）
	personalBonusCap = 0.50, -- D-070
	-- 経験値補正（ギフト＋装備）の合計の上限（D-082）。personalBonusCap とは別枠
	expBonusCap = 1.00, -- 仮

	-- 成長（D-043, 07章）
	growthVariance = 1,
	-- 必要経験値 = floor(expBase × Lv^expExponent × expCycleMult[転生回数+1])（D-071）
	-- expCycleMult は tools/sim/progression.luau が「各周回の所要時間」に合わせて書き換える
	-- M7b-6：自動プレイで最大の育成までの暦日数（D-161, D-199）に合わせ、全周回を1.10倍にした（docs/reports/M7b6_balance.md）
	-- MB-5：D-280（留守番の経験値なし）の後、コア約30日・ヘビー約15日（D-291）に合わせて3周目以降を0.39倍にした
	--   （1・2周目は最初の転生までの手応えのため据え置き。docs/reports/MB5_balance.md）
	-- MB-6：D-319 の遊び方の型で、ライト約110日・コア約30日・ヘビー約10日（D-299・D-320）に合わせて3周目以降を0.28倍にした（docs/reports/MB6_balance.md）
	-- D-403：転生1周目（[2]）が最初の周回より重かった（実質14.3万 対 10.9万）ので 1.136 → 0.5（実質約6.3万）。
	--   初めての転生の後に伸びを感じさせるため。progression の --tune で書き戻さないこと
	-- D-416（仮）：転生の時刻を D-405 の目標（人に近い型のオンラインで 1回目 0.5時間・2回目 2時間・3回目 約4時間）に合わせ、
	--   0周目 1.63 → 0.4、1周目 0.5 → 0.7、2周目 0.1786 → 0.75（成績表で 0.48・1.75・3.76時間）。3周目以降はそのまま
	expBase = 100,
	expExponent = 1.5,
	expCycleMult = { 0.4, 0.7, 0.75, 0.2948, 0.4368, 0.7031, 1.1858, 1.4218, 1.8738 },
	levelCapInitial = 20, -- D-071
	levelCapPerRebirth = 10,
	levelCapMax = 100,
	-- D-450：職ごとの上限レベル。実際の上限は転生の上限（D-071）と小さい方。転職できないユニーク（固有職）は levelCapMax
	jobLevelCap = { base = 80, rare = 90, upper = 100 },
	rebirthExpBonusPerCount = 0.5, -- 仮

	-- 転生（D-024, Q-009）
	rebirthGiftAddAt = { 2, 4, 6 },
	giftMax = 4,
	-- 転生スロットの加算分（D-072）
	--   上限 = floor(転生前の値 × rebirthBonusMaxRate)
	--   加算分 = floor(上限 × u ^ p)、u は [0,1) の一様乱数、p = SkewBase + SkewPerRebirth × (転生回数 − 1)
	--   p が大きいほど大きな値が出にくい（後半の転生ほど何度も回す）
	rebirthBonusMaxRate = 0.30,
	-- D-074：上限比70%以上（4項目平均）に届く期待回数が 1回目 約100回 → 8回目 約300回
	rebirthBonusSkewBase = 2.073,
	rebirthBonusSkewPerRebirth = 0.116,
	rebirthFreeRerolls = 3,
	firstRebirthFreeRerolls = 10, -- D-458 ⑥：最初の転生（これまでの転生が0回）だけ無料の引き直しを増やす
	-- 転生費用（D-080）：[i] = 転生回数 i−1 → i の転生にかかるゴールド。RebirthStart で払う（仮）
	rebirthCost = { 1200, 3000, 12000, 48000, 180000, 600000, 1800000, 4800000 }, -- MB-6：0.6倍（D-319 の型でコアが転生の費用で止まるため）

	-- トレーニング（D-076, D-077）
	--   1回の費用 = floor(trainGoldCoef × Lv ^ trainGoldExponent)（Lv が上がるほど跳ね上がる）
	--   1回の経験値 = trainingFacility[トレーニング場のレベル].expPerSession（転生・ギフト・装備の倍率は掛けない）
	--   トレーニングで上げられるのは trainingFacility[...].levelCap まで（本人の上限レベルも超えない）
	trainGoldCoef = 10, -- 仮
	trainGoldExponent = 2, -- 仮
	trainingFacility = {
		{ levelCap = 10, expPerSession = 430 },
		{ levelCap = 20, expPerSession = 820 },
		{ levelCap = 30, expPerSession = 1200 },
		{ levelCap = 40, expPerSession = 1630 },
		{ levelCap = 50, expPerSession = 2060 },
		{ levelCap = 65, expPerSession = 2500 }, -- D-483。経験値は決定（2026-12-22）
		{ levelCap = 80, expPerSession = 3000 }, -- D-483。経験値は決定（2026-12-22）
	},

	-- 雇用（Q-006）。ステータスの範囲はギルドの成長に関係なく一定（D-081）
	-- 雇用費。求人票の引き直し（D-310）も同じ額。最初のダンジョンを2回回って装備を全部売ったときに増えるゴールド
	-- （自動プレイ 200回の平均 約600G：売却・探索のゴールド・素材の自動売却を合わせて）くらい（D-311）
	hireCost = 600,
	-- 面接の Total（HP を含む5項目の合計：D-404）の特別な演出の線（見せ方だけ。仮。D-283）
	-- D-404：HP を足したので 110・130 → 167・192（HP なしのときと同じ出やすさ：Great 12.2%・Amazing 1.8%）
	hireTotalGreat = 167,
	hireTotalAmazing = 192,
	hireStatRange = {
		str = { min = 1, max = 40 }, -- D-086：引き直しに一喜一憂が出るよう幅を広げる
		mag = { min = 1, max = 40 },
		agi = { min = 1, max = 40 },
		dex = { min = 1, max = 40 },
		hp = { min = 20, max = 80 },
	},
	hireFreeRerolls = 3,
	specialVisitorChance = 0.005, -- 仮
	-- 今週の訪問者（D-158, D-170。06章 §18）：候補1人ごとに、まずこの確率で今週の訪問者を判定する
	weeklyVisitorChance = 0.03, -- 仮（M7b-6）

	-- 報酬のゴールド（D-190。06章 §22）：プレイ時間・クエスト・ログインボーナス（フレンドボタンは D-430 で宝箱に替わった）
	--   ゴールド = floor(rewardGoldBase[基準のダンジョン] × 報酬ごとの係数)
	--   基準のダンジョン＝踏破した一番深いダンジョン（まだどこも踏破していなければ古い墓地：D-187）
	--   報酬ごとの係数は rewards の goldMult（Quests・PlaytimeRewards・LoginBonus）
	--   基準額 rewardGoldBase はダンジョンごとに持つ（Dungeons。tools/sim/DungeonTemplates に書き calibrate が写す：D-198）

	-- フレンドの宝箱（D-157, D-430。06章 §20）
	--   同じサーバーにフレンドがいる間だけ時計が進み、friendRewardIntervalSeconds たまると受け取れる（受け取れる間は止めて貯めない）
	--   宝箱の数 = min(押したときのフレンドの数, friendRewardMaxFriends) × friendRewardChestsPerFriend（特別な宝箱 special:friend）
	friendRewardIntervalSeconds = 300, -- D-430。フレンドといる5分ごと
	friendRewardMaxFriends = 5, -- D-430。数えるのは5人まで
	friendRewardChestsPerFriend = 1, -- D-430。フレンド1人につき1個
	friendRewardDailyCap = 12, -- 仮（M7b-6）。1日に受け取れる回数（D-430 でも残す）

	-- 紹介（D-157, D-180, D-192。05章 GrantReferral）。報酬は受け取り箱へ（rewards の形はクエストと同じ）
	-- 報酬はステータススロットチケット。招待した側・された側とも、招待された人が referralProgressCondition に届いたときに渡す
	referralWeeklyCap = 3, -- 仮（M7b-6）。招待した側が報酬を受け取れる人数（週）
	referralRewards = {
		invitee = { items = { itm_slot_ticket = 2 } }, -- 量は仮（M7b-6）。招待された側（1回だけ）
		inviter = { items = { itm_slot_ticket = 2 } }, -- 量は仮（M7b-6）。招待した側（相手1人ごと）
	},
	-- 招待された人の進み具合の条件（D-192, D-195。Friend.referralProgressReached）。仮（M7b-6）
	--   kind = "rebirthsTotal"：これまでに転生した回数の累計（stats.rebirths。解雇で戻らない：D-195）が count 回以上
	--   （count = 1 で初転生：D-157 の例）
	referralProgressCondition = { kind = "rebirthsTotal", count = 1 },

	-- ゲーム外の通知（D-196）：「いつも遊ぶ時刻」は直近 notifyLoginHistoryCount 回のログイン時刻（1日の中の位置）の中央値
	notifyLoginHistoryCount = 7,

	-- 見た目（D-050。美形・普通は D-367 で 0.15/0.50 → 0.12/0.53）
	appearanceGenderWeights = {
		{ id = "m", weight = 0.5 },
		{ id = "f", weight = 0.5 },
	},
	tutorialHireLooks = "bea", -- チュートリアルの求人には、このタイプ（美形）を必ず1人入れる（D-481）
	appearanceLooksWeights = {
		{ id = "bea", weight = 0.12 },
		{ id = "nor", weight = 0.53 },
		{ id = "ugl", weight = 0.20 },
		{ id = "dem", weight = 0.15 },
	},
	-- 外した見た目（D-369）：外した ID → 同じカテゴリ（性別・タイプ・職業区分）の置き換え先。
	-- セーブの移行（v21 → v22）で、冒険者・候補・転生の途中に残った ID を置き換える
	appearanceReplacements = {
		chr_m_ugl_phy_18 = "chr_m_ugl_phy_20", -- 酒樽の傭兵：酔った顔でジョッキを掲げる絵（Roblox の決まりで酒は描かない）
	},

	-- 宝箱の中身（06章, Q-011, Q-020）
	gradeWeights = {
		{ id = "+0", grade = 0, weight = 0.74 },
		{ id = "+1", grade = 1, weight = 0.20 },
		{ id = "+2", grade = 2, weight = 0.05 },
		{ id = "+3", grade = 3, weight = 0.01 },
	},
	-- エンチャントの数（D-410）：レアリティごとの数の重み（[レアリティ] = { { count, weight } }）。装備1個ごとに引く。
	-- 同じ系統は重ねない。どのダンジョンでも同じ。仮。レアリティを足したら伸ばす（D-085）
	enchantCountWeights = {
		{ { count = 0, weight = 0.65 }, { count = 1, weight = 0.35 } }, -- コモン
		{ { count = 0, weight = 0.65 }, { count = 1, weight = 0.35 } }, -- アンコモン
		{ { count = 1, weight = 1 } }, -- レア
		{ { count = 1, weight = 0.60 }, { count = 2, weight = 0.40 } }, -- エピック
		{ { count = 2, weight = 1 } }, -- レジェンド
		{ { count = 2, weight = 0.70 }, { count = 3, weight = 0.30 } }, -- ミシック
		{ { count = 2, weight = 0.30 }, { count = 3, weight = 0.70 } }, -- エンシェント（D-407）
		{ { count = 3, weight = 1 } }, -- ディバイン（D-407）
	},
	-- エンチャント1つごとのランクの出方（D-410。D-313 の enchantRankWeights から「なし」を除いた形）。1〜3 ＝ 低・中・高。仮
	enchantTierWeights = {
		{ id = "low", tier = 1, weight = 0.60 },
		{ id = "mid", tier = 2, weight = 0.30 },
		{ id = "high", tier = 3, weight = 0.10 },
	},
	-- 天井（D-409 ②）：今より強くなる品（開封の演出の門：ChestFx.passes）が lootPityChests 箱続けて出なければ、
	-- 次の箱の装備を1つ、パーティの誰かが付けられる種類に寄せ、門を通るまでグレード・エンチャントを引き直す（最大 lootPityRerolls 回）。仮
	lootPityChests = 90, -- 宝箱1つ＝装備1つにしたので、品の数で同じ意味になるよう 30 → 90（箱の数は約3倍）
	lootPityRerolls = 20,
	-- 特産品（D-411。src/data/Signatures）：そのダンジョンの普通の山の箱の装備1個ごとに、この確率で特産品になる。仮
	signatureChance = 0.005,
	-- 特産品の固有の効果の開封演出の点（エンチャントの点 chestFxEnchantScore に足す：D-318・D-411）。仮（高ランクのエンチャント1つ分）
	chestFxSignatureScore = 30,
	-- 自動売却と倉庫の Bulk Sell の線（D-468）：線 = 割合 × 平均（パーティの人が付けている装備の装備スコアの幾何平均）。
	-- 装備スコアが線以下の品を売る。割合 0 は売らない。自動売却と Bulk Sell は割合を別に保存し、初期値はどちらもこれ
	autoSellDefaultRatio = 2 / 3,
	-- スライドバーの右端の割合（平均の15%上）。仮：あとで調整する前提
	autoSellMaxRatio = 1.15,
	potionKindWeights = { -- D-330：手鏡・ロケットは宝箱から出さない（D-329）
		{ id = "job_change", weight = 1 },
	},
	itemEventWeights = {
		{ id = "ticket", weight = 0.02 }, -- D-074 で約1/10、D-097 でさらに1/3（M6 テストプレイで余ったため）、MB-5 で冒険の配分を10%に（D-200）。MB-6：D-319 の型で 0.011 → 0.02
		{ id = "sellable", weight = 0.98 },
	},
	sellRarityMult = { 1, 1.5, 2.5, 4, 7, 12, 20, 35 }, -- 仮。レアリティの数だけ並べる（D-085）。7・8段目は MX-4 B案の値（D-407）
	sellGradeCoef = 0.5, -- 仮
	equipRarityMult = { 1.0, 1.3, 1.7, 2.2, 3.0, 4.0, 5.3, 7.0 }, -- 仮（Q-020）。レアリティの数だけ並べる（D-085）。7・8段目は MX-4 B案（D-407）
	equipGradeCoef = 0.10, -- 仮（Q-020）
	equipTierMult = 1.30, -- アイテムレベルが1上がるごとの倍率（D-069）
	-- 装備の見た目（名前と絵：D-254・D-426）。強さには使わない
	equipLookTiersPerBand = 2, -- 武器・防具・盾はダンジョンの段を2つずつまとめて素材の段にする
	equipLookAccessoryTiersPerBand = 4, -- 指輪・護符は4つずつ（4段：D-426）
	equipLookVariants = 3, -- 同じ段の見た目の種類の数（D-426）。種類は品の通し番号で決まる（EquipmentLook.variant）
	equipLookNamedMinRarity = 4, -- エピック以上は銘入り
	-- 宝箱の保管は上限なし（D-084。旧 chestStorageMax は廃止）
	chestBatchOpen = 300, -- D-089：「まとめて開く」の個数（残りが少なければその数）。宝箱1つ＝装備1つで箱が約3倍になったので 100 → 300
	-- 開封演出の出し分け（D-317・D-318、06章 §25）。値はすべて仮
	--   価値点 = chestFxScorePerTier × log(性能の倍率) / log(equipTierMult) + エンチャントの点
	chestFxScorePerTier = 10, -- 強さの点：アイテムレベル1つ分（×equipTierMult）を何点にするか
	-- エンチャントの点：効果の種類（Modifiers の effect.kind）× ランク（1〜3）。種類を足したら必ずここにも足す（無いと検査エラー：D-318）
	-- Modifiers の行に fxScore を書けば、その行だけ上書きできる
	-- 凄さの数字「1/N」（D-400・06章 §25c）。本当の確率ではなく、品の中身から N = round(10 ^ 桁の点) を出す。値はすべて仮
	--   桁の点 = baseDigits + perItemLevel×(アイテムレベル−1) + perRarity×(レアリティ−1) + perGrade×グレード
	--            + perEnchantPoint×エンチャントの点（下の chestFxEnchantScore）＋ 装備の種類の桁（EquipmentBases.scoreDigits：指輪・護符を下げる。D-475）
	chestOdds = {
		baseDigits = 1,
		perItemLevel = 0.3, -- 隣のダンジョンで ×2
		perRarity = 0.4, -- 1つ上で ×2.5
		perGrade = 0.3, -- +1 ごとに ×2
		perEnchantPoint = 0.02, -- 30 点で ×4
	},
	chestFxEnchantScore = {
		statPct = { 3, 10, 20 }, -- 能力
		defPct = { 3, 10, 20 }, -- 防御
		atkVsTagPct = { 3, 10, 20 }, -- 特効
		healPct = { 3, 10, 20 }, -- 回復量
		lifesteal = { 5, 15, 30 }, -- 吸収
		doubleHit = { 5, 15, 30 }, -- 連撃
		critMultAdd = { 5, 15, 30 }, -- 会心
		aggroMult = { 5, 15, 30 }, -- 挑発・影
		thorns = { 5, 15, 30 }, -- 反撃
		undying = { 40, 40, 40 }, -- 不死（今は高ランクだけ）
	},
	-- 段の線（D-402）：凄さの数字（D-400）から、ダンジョン（アイテムレベル）を除いた桁で決める。
	--   桁 = perRarity×(レアリティ−1) + perGrade×グレード + perEnchantPoint×エンチャントの点（chestOdds の値）
	--   ＝ その品の 1/N を、同じ山の一番下の品（コモン+0・なし）の 1/N で割った比の桁。どのダンジョンでも同じ割合で派手になる。
	--   [1] 以上で小、[2] 以上で中、[3] 以上で大、[4] 以上で最大。門（誰かが強くなる：D-364）を通ってどの線にも届かない品は「一覧」（D-363）。
	--   自動プレイ（core・15日・seed 1〜3、毎日の終わりの写しで基準のダンジョンの宝箱を100箱開けた数）で、
	--   15日の合計が 一覧＞小＞中＞大＞最大 になり、3D の演出（小〜最大）の合計が前の決め方（D-364 の 19/29/38/53）と
	--   ほぼ同じ（406 → 369）になり、最大が消えない値（2026-12-06）。1.6 ≒ レジェンド+0、2.0 ≒ ミシック+0。
	--   序盤（1〜3日目）は3Dの演出が前より少ない（コモン・アンコモンの品は珍しさが低いため）
	chestFxLevelDigits = { 1.6, 2.0, 2.25, 2.55 },
	chestFxMaxReveal = 5, -- 1回の開封でレア演出を見せる最大の数（D-340。大量に開けたときに続きすぎないように）

	-- 留守番（D-161, D-172。06章 §13）
	offlineTimeMult = 10.5, -- 留守番の探索1回の時間の倍率。D-348：10 → 10.5（オンラインだけの行動＝レイド・商人の分だけオンラインの効率が下がり、宝箱の比が10倍を少し割っていた）
	offlineMaxSeconds = 14400, -- 1回の留守で4時間まで。4時間までに最後の探索を帰還させる（拡張しない）。D-472：6時間 → 4時間

	pinchHpRatio = 0.3, -- ピンチの印：探索の今の時点で、メンバーの HP の合計／最大 HP の合計がこれより低い（仮。D-229）
	-- 能力の演出の線（見せ方だけ。結果は変えない）：上限（雇用は範囲、転生は加算分の上限）に対する割合
	statGoodRatio = 0.75, -- 良い値の演出（雇用 S-21c：D-220、転生 S-43b：D-224）
	rebirthGreatRatio = 0.9, -- 転生の加算分の特別な演出（07章・D-224）
	-- 転生の Total の光り方（D-404）：5項目それぞれの「加算分÷上限」の平均で決める（職業で出やすさが偏らない）。
	-- Amazing は約0.1%（転生1回目 0.14〜0.20%・8回目 0.04〜0.06%）、Great は約1%（同 1.0〜1.3%・0.36〜0.5%）
	rebirthTotalGreatRatio = 0.60,
	rebirthTotalAmazingRatio = 0.70,

	-- 日替わりの特性（D-156。06章 §16）
	dailyTraitBands = { -- 難度（ダンジョンの tier）の帯。帯ごとに毎日1つのダンジョンに特性が当たる
		{ min = 1, max = 4 },
		{ min = 5, max = 8 },
		{ min = 9, max = 12 },
	},
	calendarSeed = 20260101, -- 日替わり・今週の訪問者・マップイベントの共通の乱数の元（全員共通。値は任意の固定値）

	-- マップイベント（D-152, D-179。06章 §12）。種類と出る場所は src/data/MapEvents.luau
	mapEventIntervalSeconds = 300, -- 5分ごとに1つ
	mapEventNoticeSeconds = 60, -- 1分前に予告
	mapEventWindowSeconds = 180, -- 出発・購入できるのは出てから3分間
	mapEventKindWeights = { -- 種類の割合（M7b-6：配分 D-160 のマップイベントとオンラインの価値 D-161 に合わせた）
		{ id = "mev_rare_dungeon", weight = 1 }, -- D-413：3 → 1（本当にレアに。約50分に1回）
		{ id = "mev_raid", weight = 1 },
		{ id = "mev_merchant", weight = 6 },
	},
	-- レアダンジョン（D-152, D-171, D-173）
	rareDungeonChestMult = 3, -- 宝箱の数の倍率。端数は確率で切り上げ。M7b-6・MB-5 の 1.8 を D-413 で 3 に（仮）
	-- 送り出しの目安（D-352。06章 §25）：出発前に同じ探索を runs 回、決まった種で計算して4段階に分ける
	--   safe＝全回踏破／fair＝踏破の割合が fairMin 以上／hard＝それ未満で最初の戦闘に勝つ割合が firstWinMin 以上／hopeless＝それ未満
	forecast = { runs = 20, seedStep = 7919, fairMin = 0.3, firstWinMin = 0.5 },
	-- レアダンジョンのレアドロップ（D-329 → D-413）：踏破して帰ったとき、行ごとに chance で1個。
	--   1日（Calendar の日）に行ごとに dailyCap 個まで。手鏡・ロケットの2日目以降の主な入手先（D-413）。確率は仮
	rareDungeonDrops = {
		-- D-421：0 にした（転生が終わった後も毎日入り続け、2日目以降の入手が転生の 0.5〜0.7 になっていた）。仕組みは残す
		{ itemId = "itm_potion_appearance_change", chance = 0, dailyCap = 2 }, -- 手鏡（0.25 → 0）
		{ itemId = "itm_potion_appearance_keep", chance = 0, dailyCap = 2 }, -- ロケット（0.15 → 0）
	},
	-- ダンジョンの初回踏破の報酬（D-329）：どのダンジョンでも同じ。受け取り箱を通さず、帰還のときに直接入る
	firstClearRewards = { items = { itm_potion_appearance_change = 1, itm_potion_appearance_keep = 1 } },
	-- レイドボス（D-152, D-179。06章 §12）。HP とダメージの式は仮（M7b-6 で決める）
	--   HP     = floor(踏破済みの一番深いダンジョンの base.hp × raidHpMult × 一様乱数[raidHpSpread.min, max))（プレイヤーごと）
	--   ダメージ = floor(パーティ全員の攻撃力（出発時の実効値）の合計 × raidDamagePerAtk)
	-- レイドの段位（D-412）：倒すたびに段位が1上がる（倒せなければ据え置き）。HP は段位ごとに × raidRankHpMult、
	--   宝箱のアイテムレベルは raidRankItemLevelEvery 段位ごとに1つ深いダンジョン（16番目まで）。宝箱の表は SpecialChests の rankTables。仮
	raidRankHpMult = 1.15,
	raidRankItemLevelEvery = 5,
	raidHpMult = 1.6, -- M7b-6：1パーティでときどき・2パーティでたいてい・3パーティでほぼ倒せる（D-179）。
	-- D-342 で敵の HP が約3倍・武器が4倍になったので 3 → 1.2（HP ÷ パーティの攻撃力の合計を以前と同じに保つ）
	-- D-347：D-345（武器・指輪・敵の作り直し）で倒すのに要るパーティ数が 1:36%・2:60%・3:4% に崩れたので 1.6（core の自動プレイで 1:10%・2:70%・3:20%）
	raidHpSpread = { min = 0.6, max = 1.4 }, -- M7b-6（同上）
	raidDamagePerAtk = 1, -- M7b-6（HP の側で合わせたので 1 のまま）
	raidTravelSeconds = 30, -- レイドへの片道秒（到着でダメージを入れ、同じ秒数で帰る）。M7b-6：オンラインの価値（D-161）のため 60→30
	-- レイドボスとの戦闘（D-423。見せるだけ：ダメージと討伐は変えない）。着いてから raidBattleTurns ターン（× replaySecondsPerTurn 秒）を流し、
	--   流し終わった時刻にダメージを入れる。ボスは毎ターン1人を 最大 HP × raidBossHitRate だけ殴る（戦闘不能にはしない）。仮
	raidBattleTurns = 6,
	raidBossHitRate = 0.1,
	raidBossMonsterId = "mon_raid_boss", -- バトル画面のボス（Monsters・Images.monsters）
	-- 旅の商人（D-152。06章 §12）
	-- 品のレアリティは、そのダンジョンの宝箱の表からコモンを除いて引く（コモンしかない表ならコモン：D-189）
	merchantItemCount = { min = 3, max = 5 }, -- 品の数（プレイヤーごと）
	-- 品を引くダンジョン（D-202）：踏破済みのうち深い方からこの数（2 ＝ 一番深いダンジョンとその1つ浅いダンジョン）
	merchantDungeonCount = 2,
	-- 品のレアリティの重み（D-204）：宝箱の表の重み × merchantRarityBias ^ (rank − 2)（コモンは除く：D-189）。
	--   「誰かの今の装備より良い品」が約15%になるように自動プレイで合わせる（docs/reports/M7b6_balance.md）
	merchantRarityBias = 2, -- MB-6：D-319 の型で 12 だと約26%になった
	-- 必ず1品は、今の装備より少し良い品を入れる（D-474）：装備スコア（D-468）が「平均（AutoSell.average）× min〜max」の品。
	--   品ぞろえに1つもなければ、別の乱数で tries 回引いた中から範囲に入る品（なければ平均より上で min〜max の真ん中に一番近い品。
	--   装備スコアの段が粗く範囲に入る品が作れないことがある）を、最後の装備の品と入れ替える。
	--   平均は商人へ派遣したときに探索の記録へ写す（とどまっている間に装備を替えても品ぞろえが変わらないように）
	merchantUpgrade = { min = 1.1, max = 1.3, tries = 200 },
	merchantPriceMult = 10, -- 価格 = 売却価格 × この倍率 × グレード・修飾語の倍率（約10：D-152）。M7b-6 で見直し、据え置き（D-198）
	merchantGradeCoef = 0.5, -- 仮（M7b-6）
	merchantModifierCoef = { 0.1, 0.4, 1.0 }, -- エンチャントのランク（低・中・高）ごとの係数（D-313 ③）。仮
	-- 商人のところにとどまれる長さの上限（D-274）。Leave を押すかログアウトで帰り始める。押さないままでも、この秒数で帰り始める
	merchantStayMaxSeconds = 1800,
	-- 大型ダンジョンのキャンプで待つ長さの上限（D-443）。Go Deeper も Return も押さないまま、この秒数で自動で撤退する
	greatCampMaxSeconds = 1800,
	-- 数量限定の品（D-325・D-328）。商人ごとに chance で並び、在庫（stock）が残っているかぎり1回 count 個ずつ何度でも買える（D-328）。
	--   手鏡・ロケットは売らない（D-329）。
	--   価格 = floor(基準のダンジョンの rewardGoldBase × goldMult)（06章 §22 と同じ物差し）。値切り上手（D-314）も効く。
	--   数・確率・価格は仮。配分（D-160）と Robux の販売（D-226 ④）に合わせてバランスの側で決める
	merchantSupplies = {
		{ itemId = "itm_slot_ticket", count = 1, stock = 8, chance = 1, goldMult = 10 }, -- 在庫は仮（D-328）。コアのチケットの配分で旅の商人が約25%になる数（5で19%・7で23%・8で28%）
		-- 強化石（D-486）。鍛冶屋を解放した後だけ並ぶ（needsSmith）。解放しても前の行の並びがずれないよう、必ず最後に置く。数・確率・価格は決定（計測のうえ 2026-12-22）
		{ itemId = "itm_forge_stone", count = 1, stock = 3, chance = 0.3, goldMult = 30, needsSmith = true },
	},

	-- 伝説の鍛冶屋（D-484・D-485・D-486。06章 §12b）。数はすべて決定（計測のうえ 2026-12-22）
	--   smithOpen：false なら解放されず、強化石も手に入らない（公開を止めるときのスイッチ。2026-12-22 にオン）
	smithOpen = true,
	smith = {
		kindId = "mev_smith",
		slotChance = 1 / 9, -- 解放した後の時間帯が鍛冶屋になる確率（もとの種類の抽選は変えない）
		firstVisitEverySlots = 3, -- まだ一度も送っていない間、解放の次の時間帯から この数ごとに必ず出す
		starterStones = 5, -- 解放のときに渡す強化石
		stoneItemId = "itm_forge_stone",
		stonesPerForge = 1,
		forgesPerVisit = 5, -- 1回の来訪で行える回数。使い切ると去る
		raidJoinStones = 2, -- レイドに参加（1回のレイドで1度。パーティの数に関係なく最初のダメージが入ったとき）
		raidDefeatStones = 3, -- 討伐したときに足す
		maxGrade = 6,
		-- 費用 = floor(baseGold[レアリティ] × gradeMult[今のグレード + 1])。アイテムレベルは使わない
		baseGold = { 2000, 4000, 10000, 25000, 60000, 150000, 700000, 2000000 },
		gradeMult = { 1, 1.5, 2, 3, 4.5, 6 },
		-- [今のグレード + 1]：success は +1、great は +2、down は −1、残りは変わらない
		odds = {
			{ success = 0.80, great = 0.10, down = 0.00 },
			{ success = 0.65, great = 0.08, down = 0.02 },
			{ success = 0.50, great = 0.06, down = 0.04 },
			{ success = 0.35, great = 0.05, down = 0.06 },
			{ success = 0.25, great = 0.03, down = 0.08 },
			{ success = 0.15, great = 0.00, down = 0.10 },
		},
	},

	-- クエスト（D-153。06章 §15）。お題の候補と報酬は src/data/Quests.luau
	questDailyCount = 3,
	questWeeklyCount = 4, -- 3〜5 のうち仮（M7b-6）。D-434：日数のお題（fixed）を含めて4つ
	-- 全部達成のボーナス（rewards の形は Quests と同じ）。量は M7b-6 で配分（D-160）に合わせた。ポーションは量を優先（D-201）
	questDailyBonus = {
		goldMult = 88, -- D-355：宝箱 150 個の分を足して 60 → 145。D-422：145 → 232。D-434 ⑤：232 → 88
		items = { itm_slot_ticket = 6, itm_potion_appearance_change = 1 }, -- D-434：チケット 12 → 6・毎日の手鏡1
	},
	questWeeklyBonus = {
		goldMult = 323, -- D-355：宝箱 700 個の分を足して 220 → 532。D-422：532 → 851。D-434 ⑤：851 → 323
		-- D-434 ③：手鏡 1 → 3・ロケット 1 → 2（ロケットは一番欲しい道具。全部達成の目当てにする）
		items = { itm_slot_ticket = 22, itm_potion_appearance_change = 3, itm_potion_appearance_keep = 2 }, -- チケット 46 → 22
	},

	-- プレイ時間（D-154。06章 §20）。段階と報酬は src/data/PlaytimeRewards.luau
	playtimeDailyCapSeconds = 7200, -- 1日2時間まで

	-- 設定の音量の段（0〜volumeSteps。S-61、D-237 ③）
	volumeSteps = 10,
	-- 画面の演出の秒数（D-238 ③。見るための値で、ゲームの結果は変えない）
	cutInSeconds = 3, -- カットインが自動で次へ進むまで（D-132）
	returnToastSeconds = 5, -- 帰還のトーストを出しておく時間（11章 §5）
	returnToastGroupSeconds = 0.6, -- この間に帰ったパーティは1つのトーストにまとめる（D-128）
	mapEventEndingSeconds = 30, -- マップイベントの「残りわずか」（輪の点滅・警告の色：D-213 ⑫）
}
