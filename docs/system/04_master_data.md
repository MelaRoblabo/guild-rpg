# 04 マスターデータ

ゲームの数値・確率・コンテンツはすべてここに置く。コードに数値を書かない（CLAUDE.md）。項目の一覧はゲーム仕様書12章。

## 1. 形式

- `src/data/<Name>.luau` が Luau のテーブルを `return` する。RobloxでもLuneでもそのまま読める。
- 1ファイル1種類。行は配列、各行は一意の `id`（snake_case、接頭辞付き）を持つ。
- 公開後は `id` を変えない（セーブデータが参照するため）。
- 画面に出す名前は英語（D-231 ⑥・D-233 ①）。`Dungeons`・`EquipmentBases`・`EquipmentLooks`・`Expansions`・`Gifts`・`Items`・`Jobs`・`Modifiers`・`Rarities`・`Monsters`・`Quests` の各行に `nameEn`（英語名）を持つ。日本語の `name` は文書・デバッグ用に残す（`Quests` は `name` なし）。修飾語の `nameEn` は品の名前の頭に付ける語（例：Trapward Mace）。
- 冒険者の名前は保存される文字なので、`Names`・`StarterSet` の `name`・`Uniques` の `name` は英語そのものを持つ（日本語は持たない）。
- 他の5言語（日本語を含む）は M9 の前に足す（D-231 ⑥）。

| ファイル | 内容 | 接頭辞 |
| --- | --- | --- |
| `Constants.luau` | 定数（下表） | — |
| `Rarities.luau` | レアリティ | `rar_` |
| `Jobs.luau` | 職業 | `job_` |
| `Gifts.luau` | ギフト | `gift_` |
| `Modifiers.luau` | エンチャント（修飾語）。系統ごとに段（tier 1〜3）の行。値は段ごとに1つ（D-313） | `mod_` |
| `EquipmentBases.luau` | 基本アイテム | `eq_` |
| `EquipmentLooks.luau` | 装備の見た目（名前と絵。基本アイテム×段×種類×銘入り。D-254・D-426） | `eq_` |
| `Items.luau` | アイテム | `itm_` |
| `Dungeons.luau` | ダンジョン | `dng_` |
| `Monsters.luau` | モンスター | `mon_` |
| `LootTables.luau` | 抽選テーブル | `lt_` |
| `Appearances.luau` | 見た目（240種） | `chr_` |
| `Names.luau` | 名前リスト | — |
| `Uniques.luau` | ユニークキャラ | `uni_` |
| `Signatures.luau` | 特産品（D-411。ダンジョンごとの名前つきの装備） | `sig_` |
| `GreatDungeons.luau` | 大型ダンジョン（D-441。層・キャンプ。Dungeons の一覧には入れない） | `gdg_` |
| `Relics.luau` | レリック（D-444。大型ダンジョンの初回走破で必ず手に入る専用の武器） | `rel_` |
| （`GuildLevels.luau`） | ギルドレベル（D-325 で廃止） | — |
| `Expansions.luau` | 拡張 | `exp_` |
| `StarterSet.luau` | 初期状態（Q-020） | — |
| `DailyTraits.luau` | 日替わりの特性（D-156） | `dt_` |
| `Quests.luau` | クエストのお題（D-153） | `qst_` |
| `LoginBonus.luau` | ログインボーナスのカレンダー（D-155） | — |
| `PlaytimeRewards.luau` | プレイ時間の段階（D-154） | — |
| `SpecialChests.luau` | 特別な宝箱の表（D-166） | `spc_` |
| `MapEvents.luau` | マップイベント（種類・場所。D-152） | `mev_` |
| `Images.luau` | 画像のアセットID（モンスター・ダンジョンの背景・マップイベントの中の背景（`eventBackgrounds`：レアダンジョンは専用の絵：D-304）・宝箱・道具・装備の見た目。15章 §4）。バストアップは `Appearances` の `imageId` | — |

## 2. 検証（MasterData.luau）

起動時（CLI・シミュレーター・サーバー）に必ず検証し、1つでも違反があれば**起動しない**。

- `id` の重複がない。参照先の `id` が存在する。
- 確率の表は合計が 1（許容誤差 1e-9）。重み表は全部 0 以上で合計 > 0。
- 開封演出（D-317・D-318）：エンチャントの行ごとに、行の `fxScore` か `Constants.chestFxEnchantScore[効果の種類][ランク]` の点があること（効果の種類を足したら点も決める）。`chestFxLevelDigits` は 0 より大きく、上の段ほど大きいこと（4本：小・中・大・最大の線。どれにも届かない品は一覧の段：D-363・D-402）。前の段の決め方の `chestFxLevelRates`・`chestFxBigMinMargin`・`chestFxLevelMargins` が残っていたらエラー（D-364・D-402）。凄さの数字の `chestOdds`（baseDigits・perItemLevel・perRarity・perGrade・perEnchantPoint）はどれも 0 以上の数（D-400）。廃止した演出ラインの項目（Dungeons の `chestEffectMinRarity`・`rareChestEffectMinRarity`、SpecialChests の `effectMinRarity`・`effectRateMin`・`effectRateMax`、Constants の `chestEffectRate`・`rareDungeonEffectRate`）が残っていたらエラー。
- 専用ギフト（`exclusive = true`）は、持ち主のユニークが1人だけ参照している（D-165）。ログインボーナス用のユニーク（`acquire = "login"`）は今週の訪問者の候補に入らない（D-155, D-158）。
- 必須項目が揃っている。数値の範囲（確率は 0〜1、レアリティは 1〜5 など）。
- 英語名（D-231 ⑥）：上の表の行に `nameEn` があり、冒険者の名前とあわせて ASCII の空でない文字列である。
- 見た目は 16 カテゴリ × 15 種以上が揃っている（D-368）（コンテンツが揃うまでは警告に留めるフラグを持つ）。

## 3. 定数（Constants.luau）の初期値

「仮」はM6で調整する。

| キー | 値 | 根拠 |
| --- | --- | --- |
| `hitWeights` | {0.45, 0.25, 0.20, 0.10} | D-005 |
| `critCoef` / `critCap` / `critMult` | 200 / 0.30 / 1.5 | D-010 |
| `extraActionCoef` / `extraActionCap` | 0.4 / 0.30（連続行動の係数と上限。06章 §3） | D-425 |
| `maxTurns` | 30 | D-009 |
| `monsterScalePerBattle` | 0.20 | D-003 |
| `eventWeights` | 宝箱0.10 / アイテム0.15 / 罠0.20 / 泉0.10 / なし0.45（D-408 で宝箱 0.40 → 0.10、減らした分は「なし」へ。仮） | D-014, D-408 |
| `chestEventWeightByTier` | 0.40・0.40・0.40・0.40・0.30・0.22・0.16・0.12（ダンジョンの段1〜8の宝箱の重み。差は「なし」で埋める。並びより深い段は `eventWeights` のまま。仮）。検証：各値は確率で、`eventWeights` の「宝箱＋なし」を超えない | D-415 |
| （宝箱のレアリティ） | ダンジョンごとの `chestRarityWeights`（§4） | D-085 |
| `fountainHealRate` | 0.25 | D-018 |
| `trapK` / `trapDamageRate` | 40 / 0.20（ダンジョンごとに上書き可） | D-017, D-067 |
| `healThreshold` / `healCoef` | 0.70 / 0.30（仮） | D-034, Q-004 |
| `luckyChancePerHolder` / `luckyChanceCap` | 0.30 / 0.60（効果は箱の格を1段上げる：D-408） | D-070, D-408 |
| `travelSecondsPerDistance` / `travelSpeedMin` / `travelSpeedMax` | 10 / 0.6 / 1.4 | D-069 |
| `replaySecondsPerTurn` / `replaySecondsPerEvent` | 1 / 2 | D-026 |
| `personalBonusCap` | 0.50 | D-070 |
| （道案内・大食らいの効果量はギフトのデータに持つ） | — | 04章 §5 |
| `growthVariance` | 1（±1、最低0） | D-043 |
| `expBase` / `expExponent` / `expCycleMult` | 100 / 1.5 / 周回ごとの倍率（`tools/sim/progression` が自動調整。M7b-6 で自動プレイの暦日数（D-161, D-199）に合わせて全周回 ×1.10。D-403 で転生1周目 [2] を 0.5 に手で決めた（--tune で書き戻さない）。D-416 で 0〜2周目を 0.4・0.7・0.75 に手で決めた（転生の時刻 0.5時間・2時間・約4時間。D-403 ② を置き換え）） | D-071, D-161, D-403, D-416 |
| `levelCapInitial` / `levelCapPerRebirth` / `levelCapMax` | 20 / 10 / 100 | D-071 |
| `jobLevelCap` | `{ base = 80, rare = 90, upper = 100 }`。職の段ごとの上限レベル。実際の上限は転生の上限と小さい方。転職できないユニーク（固有職）は `levelCapMax` | D-450 |
| `rebirthExpBonusPerCount` | 0.5（仮） | 07章 |
| `rebirthGiftAddAt` / `giftMax` | {2, 4, 6} / 4 | D-024 |
| `rebirthBonusMaxRate` / `rebirthBonusSkewBase` / `rebirthBonusSkewPerRebirth` | 0.30 / 1.0 / 0.5 | D-072 |
| `rebirthFreeRerolls` | 3（初回を含まない、仮） | Q-009 |
| `rebirthCost` | 2千 / 5千 / 2万 / 8万 / 30万 / 100万 / 300万 / 800万G（転生1〜8回目、仮） | D-080 |
| `expBonusCap` | 1.00（経験値補正の合計の上限、仮） | D-082 |
| `trainGoldCoef` / `trainGoldExponent` | 10 / 2（1回 = 10 × Lv²、仮） | D-076 |
| `trainingFacility` | Lv1〜7：上限 Lv10/20/30/40/50/65/80、1回の経験値 430/820/1200/1630/2060/2500/3000（Lv1〜5 の経験値は仮、Lv6・7 は決定） | D-077・D-483 |
| `hireCost` | 600G。求人票の引き直し（D-310）も同じ額。最初のダンジョンを2回回って装備を全部売ったときに増えるゴールドくらい | Q-006, D-311 |
| `hireTotalGreat` / `hireTotalAmazing` | 167 / 192（面接の Total＝HP を含む5項目の合計の特別な演出の線。HP なしの 110 / 130 と同じ出やすさ。見せ方だけ。仮） | D-283, D-404 |
| `hireStatRange` | 4項目 1〜40、HP 20〜80。ギルドの成長に関係なく一定（仮） | Q-006, D-081, D-086 |
| `hireFreeRerolls` | 3（初回を含まない、仮） | Q-006 |
| `specialVisitorChance` | 0.005（仮） | 02章 |
| `appearanceGenderWeights` | m 0.5 / f 0.5 | D-050 |
| `appearanceLooksWeights` | 美形0.12 / 普通0.53 / ブサイク0.20 / 亜人0.15 | D-050・D-367 |
| `appearanceReplacements` | 外した見た目 → 同じカテゴリの置き換え先（`chr_m_ugl_phy_18` → `chr_m_ugl_phy_20`）。外した ID は Appearances に残さない。セーブの移行で置き換える | D-369 |
| `gradeWeights` | +0:0.74 / +1:0.20 / +2:0.05 / +3:0.01（仮） | 06章 |
| `enchantCountWeights` | エンチャントの数（レアリティごと）：コモン・アンコモン 0個0.65 / 1個0.35、レア 1個、エピック 1個0.6 / 2個0.4、レジェンド 2個、ミシック 2個0.7 / 3個0.3（仮。レアリティの数だけ）。どのダンジョンでも同じ | D-410 |
| `enchantTierWeights` | エンチャント1つごとのランク 低0.60 / 中0.30 / 高0.10（仮。D-313 の enchantRankWeights から「なし」を除いた形） | D-313, D-410 |
| `signatureChance` | 0.005（特産品：普通の山の箱の装備1個ごとの確率。仮） | D-411 |
| `chestFxSignatureScore` | 30（特産品の開封演出の点。エンチャントの点に足す。仮） | D-411, D-318 |
| `lootPityChests` / `lootPityRerolls` | 30 / 20（天井：今より強くなる品が30箱続けて出なければ次の箱で寄せる。引き直しは最大20回。仮） | D-409 ② |
| `autoSellDefaultRatio` / `autoSellMaxRatio` | 2/3 / 1.15（自動売却と倉庫の Bulk Sell の線の割合の初期値と、スライドバーの右端＝平均の15%上。右端は仮。初期値は 0〜右端：検証あり） | D-468 |
| `potionKindWeights` | レア以上の宝箱のおまけの種類。D-330 で指南書（転職）だけ（手鏡・ロケットは宝箱から出さない：D-329）。D-446 で指南書は大型ダンジョンだけ。確率は D-448 で大型ダンジョンごとの `jobPotionChance` に移した（`potionChanceRarePlus` は廃止）。宝箱のおまけは `jobPotionTargets`（職と重み）を持つ大型＝蒼き大墳墓。走破したときの1冊は `clearJobManuals`＝呪われた世界樹（初回は必ず、以降 `chance`、`pityMisses` 回続けて外れたら必ず）。通常のダンジョンには置かない | Q-011, D-330, D-446, D-448 |
| `itemEventWeights` | チケット0.02 / 売却用0.98 | Q-011, D-074, D-097 |
| `sellRarityMult` | 1 / 1.5 / 2.5 / 4 / 7 / 12 / 20 / 35（仮。レアリティの数だけ。7・8段目は MX-4 B案） | 06章, D-085, D-407 |
| `sellGradeCoef` | 0.5（仮） | 06章 |
| `equipRarityMult` | 1.0 / 1.3 / 1.7 / 2.2 / 3.0 / 4.0 / 5.3 / 7.0（仮。レアリティの数だけ。7・8段目は MX-4 B案） | Q-020, D-085, D-407 |
| `equipGradeCoef` / `equipTierMult` | 0.10 / 1.30（仮） | Q-020, D-069 |
| （`guildExp*`・`guildLevelMax`） | ギルドLvとともに廃止。拡張の条件は Expansions の `requires`（全段。D-414 で `requiresClear` から替えた。種類は初回踏破 `cleared`・踏破の回数の累計 `clears`・転生の回数の累計 `rebirths`。D-420：1〜4番目と12番目の初回踏破で開く段は `cleared` のまま、5〜11番目の段は `rebirths`（3・6・10・15・20・25・30：D-489）にして、そのダンジョンと次のダンジョンの初回踏破の間に置く。`requiresClear` が残っていたらエラー） | D-325, D-414, D-420, D-489 |
| `merchantSupplies` | 旅の商人の数量限定の品：`{ itemId, count, stock, chance, goldMult }`。`needsSmith` の行（強化石：D-486）は鍛冶屋を解放した後だけ並び、必ず最後に置く。在庫（stock）が残っているかぎり1回 count 個ずつ何度でも買える。価格＝基準のダンジョンの rewardGoldBase × goldMult。仮（チケット1枚ずつ・在庫8・必ず・×10）。強化石の数・確率・価格（3個・30%・×30）は決定。手鏡・ロケットは売らない | D-325, D-328, D-329 |
| `smithOpen` | true（伝説の鍛冶屋を出すか。false なら解放されず、強化石も手に入らない。2026-12-22 にオン。D-484） | D-484 |
| `smith` | 伝説の鍛冶屋の決まり：`slotChance`（1/9）・`firstVisitEverySlots`（3）・`starterStones`（5）・`forgesPerVisit`（5）・`raidJoinStones`（2）・`raidDefeatStones`（3）・`maxGrade`（6）・`baseGold`（レアリティごとの基本額）・`gradeMult`・`odds`（グレードごとの success・great・down）。数はすべて決定（計測のうえ 2026-12-22）。式は06章 §12b | D-484〜D-486 |
| `firstClearRewards` | ダンジョンの初回踏破の報酬（報酬の形は §9。どのダンジョンも同じ）。手鏡・ロケット各1。帰還のときに直接入る | D-329 |
| `rareDungeonDrops` | レアダンジョンのレアドロップ：`{ { itemId, chance, dailyCap }, … }`。レアダンジョンからの帰還で行ごとに chance で1個、1日 行ごとに dailyCap 個まで。仮（D-421 で手鏡・ロケットとも chance 0。転生が終わった後も毎日入り余っていた。D-413 では手鏡 0.25・2／ロケット 0.15・2。前の `rareDungeonMirror` が残っていたらエラー） | D-329, D-413, D-421 |
| （宝箱の保管上限） | なし（旧 `chestStorageMax` 500 は廃止） | D-084 |
| `chestBatchOpen` | 100（まとめて開く個数） | D-089 |
| `chestFxScorePerTier` | 10（価値点の強さの点で、アイテムレベル1つ分＝×equipTierMult を何点にするか。仮） | D-317 |
| `chestFxEnchantScore` | エンチャントの点（効果の種類×ランク）。能力・防御・特効・回復 3/10/20、吸収・連撃・会心・挑発と影・反撃 5/15/30、不死 40（仮） | D-317, D-318 |
| `chestFxLevelDigits` | `{ 1.6, 2.0, 2.25, 2.55 }`（段の線：凄さの数字からダンジョンを除いた比の桁。小・中・大・最大。届かない品は一覧の段。自動プレイで15日の合計が 一覧＞小＞中＞大＞最大、3D の演出の数が前の決め方とほぼ同じになる値。仮） | D-402 |
| `chestOdds` | `{ baseDigits = 1, perItemLevel = 0.3, perRarity = 0.4, perGrade = 0.3, perEnchantPoint = 0.02 }`（凄さの数字 1/N の桁の点。仮） | D-400 |
| `chestFxMaxReveal` | 5（1回の開封でレア演出を見せる最大の数。一番派手な5つを低い順に。山をまたいだ All でも全体で5つ。残りは演出なしの一覧へ） | D-340 |
| `offlineTimeMult` | 10.5（留守番の探索1回の時間の倍率。D-348 で 10 から：レイド・商人などオンラインだけの行動の分、オンラインの効率が10倍を少し割っていた） | D-161, D-348 |
| `offlineMaxSeconds` | 14400（1回の留守で4時間まで。拡張しない） | D-161・D-472 |
| （休息ボーナス） | なし（旧 `restBonusRate`・`restBonusMaxSeconds`・`restBonusExpMult` は廃止） | D-280 |
| `pinchHpRatio` | 0.3（ピンチの印：探索の今の時点で、メンバーの HP の合計／最大 HP の合計がこれより低い。見るための印で結果は変えない。仮） | D-212, D-229 |
| `statGoodRatio` | 0.75（能力の「良い値」の演出の線。雇用は範囲、転生は加算分の上限に対する割合。見せ方だけ） | D-220, D-224 |
| `rebirthGreatRatio` | 0.9（転生の加算分の特別な演出の線。上限に対する割合） | D-224, 07章 |
| `rebirthTotalGreatRatio` / `rebirthTotalAmazingRatio` | 0.60 / 0.70（転生の Total の光り方の線。5項目それぞれの「加算分÷上限」の平均と比べる。Great 約1%・Amazing 約0.1%） | D-404 |
| `dailyTraitBands` | `{ min = 1, max = 4 }`, `{ min = 5, max = 8 }`, `{ min = 9, max = 12 }`（難度＝ダンジョンの tier の帯） | D-156 |
| `calendarSeed` | 20260101（日替わり・今週の訪問者・マップイベント・クエストのお題の共通の乱数の元。値は任意の固定値） | D-156, D-158, D-152, D-153 |
| `questDailyCount` / `questWeeklyCount` | 3 / 4（ウィークリーは 3〜5 のうち仮。M7b-6） | D-153 |
| `questDailyBonus` / `questWeeklyBonus` | 全部達成のボーナス（報酬の形は §9）。デイリー：ゴールド係数88・チケット6・手鏡1、ウィークリー：ゴールド係数323・チケット22・手鏡3・ロケット2（M7b-6 で配分 D-160・D-200 に合わせた。D-355 で宝箱（150・700）をやめ、その分をゴールド係数に足した：60 → 145、220 → 532。D-422：145 → 232、532 → 851。D-434：手鏡・ロケットをクエストの目当てにし、達成が増えた分ゴールド ×0.38・チケット ×0.47 で配分に戻した。お題ごとの分は §9） | D-153, D-329, D-355, D-422, D-434 |
| `playtimeDailyCapSeconds` | 7200（1日2時間まで） | D-154 |
| `friendRewardIntervalSeconds` | 300（同じサーバーにフレンドがいる間だけ進む時計がこの秒たまると受け取れる） | D-157, D-430 |
| `friendRewardMaxFriends` | 5（宝箱の数に数えるのは5人まで） | D-157, D-430 |
| `friendRewardChestsPerFriend` | 1（フレンド1人につき宝箱1個。宝箱は `special:friend`）。宝箱の数 = min(友達の数, friendRewardMaxFriends) × friendRewardChestsPerFriend（06章 §20）。ゴールドはやめた（D-430 で friendRewardGoldMult・friendRewardBonusPerFriend をなくした） | D-430 |
| `friendRewardDailyCap` | 12（1日に受け取れる回数。仮。M7b-6。D-430 でも残す） | D-157, D-430 |
| `referralWeeklyCap` | 3（招待した側が報酬を受け取れる人数／週。仮。M7b-6） | D-157 |
| `referralRewards` | `invitee`（招待された側）・`inviter`（招待した側）の報酬（形は §9 の rewards）。中身はステータススロットチケット、量はどちらも2（仮。M7b-6） | D-157, D-180, D-192 |
| `referralProgressCondition` | 招待された人の進み具合の条件。両者の報酬はこれに届いたときに渡す。`{ kind = "rebirthsTotal", count = 1 }`（これまでに転生した回数の累計 `stats.rebirths` が count 回以上＝初転生。解雇で戻らない。仮。M7b-6）。判定は core の `Friend.referralProgressReached`（サーバーがこれを見て届け物を書き、招待された側に GrantReferral（invitee）を実行する）。検証：kind は `rebirthsTotal` だけ、count は1以上の整数 | D-157, D-192, D-195 |
| `notifyLoginHistoryCount` | 「いつも遊ぶ時刻」（ゲーム外の通知を送る時刻）に使う直近のログインの回数。7。中央値をとる（06章 §23）。検証：1以上の整数 | D-196 |
| `weeklyVisitorChance` | 0.03（今週の訪問者の別枠の確率。候補1人ごと。仮。M7b-6） | D-158, D-170 |
| `mapEventIntervalSeconds` / `mapEventNoticeSeconds` / `mapEventWindowSeconds` | 300 / 60 / 180 | D-152 |
| `mapEventKindWeights` | `{ { id = "mev_rare_dungeon", weight }, … }`。レアダンジョン 1・レイド 1・商人 6（M7b-6 の 3・1・6 から、D-413 でレアダンジョンだけ 3 → 1。商人はそのまま：R6） | D-152, D-413 |
| `rareDungeonChestMult` | 3（仮。M7b-6・MB-5 の 1.8 から D-413 で上げた） | D-152, D-413 |
| `raidRankHpMult` / `raidRankItemLevelEvery` | 1.15 / 5（レイドの段位：HP は段位ごとに ×1.15、宝箱のアイテムレベルは5段位ごとに1つ深いダンジョン。仮） | D-412 |
| `forecast` | 送り出しの目安（06章 §26）。`{ runs = 20, seedStep = 7919, fairMin = 0.3, firstWinMin = 0.5 }`：探索を runs 回、種 i×seedStep で計算し、全回踏破＝Safe／踏破の割合 fairMin 以上＝Fair／最初の戦闘に勝つ割合 firstWinMin 以上＝Hard／それ未満＝Hopeless。検証：runs・seedStep は1以上の整数、fairMin・firstWinMin は 0〜1 | D-352 |
| `raidHpMult` / `raidHpSpread` / `raidDamagePerAtk` | 式は 06章 §12 の仮の式のまま。値は M7b-6 で 3 / `{ min = 0.6, max = 1.4 }` / 1（1パーティでときどき・2パーティでたいてい・3パーティでほぼ倒せる。docs/reports/M7b6_balance.md）。D-342 で敵の HP と武器が上がったので `raidHpMult` は 1.2（HP ÷ パーティの攻撃力の合計を保つ）。D-345 の後は 1.6（D-347。core の自動プレイで 1:10%・2:70%・3:20%） | D-152, D-179, D-342, D-347 |
| `raidTravelSeconds` | レイドへの片道秒（30。M7b-6 で 60 から短くした：オンラインの価値 D-161）。`mapEventWindowSeconds + raidTravelSeconds + raidBattleTurns × replaySecondsPerTurn ≤ mapEventIntervalSeconds` を検証（最後のダメージが次の時間帯より前に入る。戦闘の分は D-423） | D-152, D-423 |
| `raidBattleTurns` / `raidBossHitRate` / `raidBossMonsterId` | 6 / 0.1 / `mon_raid_boss`（レイドボスとの戦闘の記録：ターン数・ボスが1回に削る最大 HP の割合・バトル画面のボス。見せるだけでダメージと討伐は変えない。数値は仮。`raidBossMonsterId` は Monsters にあることを検証） | D-423 |
| `volumeSteps` | 設定の音量の段（0〜10。S-61） | D-237 ③ |
| `cutInSeconds` | 3（カットインが自動で次へ進むまで） | D-238 ③ |
| `returnToastSeconds` | 5（帰還のトーストを出しておく時間） | D-238 ③ |
| `returnToastGroupSeconds` | 0.6（この間に帰ったパーティは1つのトーストにまとめる） | D-238 ③ |
| `mapEventEndingSeconds` | 30（マップイベントの「残りわずか」） | D-238 ③ |
| `merchantItemCount` | `{ min = 3, max = 5 }`。品のレアリティは、そのダンジョンの宝箱の表からコモンを除いて引く（コモンしかない表ならコモン） | D-152, D-189 |
| `merchantDungeonCount` | 2（品を引くダンジョン＝踏破済みのうち深い方からこの数。一番深いダンジョンとその1つ浅いダンジョン。06章 §12）。検証：1以上の整数 | D-202 |
| `merchantRarityBias` | 12（品のレアリティの重み＝宝箱の表の重み × この値 ^ (rank − 2)。コモンは除く。「誰かの今の装備より良い品」が約15%になるよう自動プレイで合わせた。06章 §12）。検証：1以上 | D-204 |
| `merchantUpgrade` | { min 1.1, max 1.3, tries 200 }（品ぞろえに必ず1品、装備スコアが平均×min〜max の品を入れる。なければ別の乱数で tries 回引いて入れ替える。06章 §12）。検証：max ≥ min、tries は1以上の整数 | D-474 |
| `merchantStayMaxSeconds` | 1800（商人のところにとどまれる長さの上限。Leave を押さなくてもこの秒数で帰り始める。保存できる値にするため）。検証：1以上の整数 | D-274 |
| `merchantPriceMult` / `merchantGradeCoef` / `merchantModifierCoef`（エンチャントのランクごとの表：D-313） | 10 / 0.5 / 低0.1・中0.4・高1.0（10 は M7b-6 で見直して据え置き：D-198。係数は仮） | D-152, D-198, D-313 |
| （配分の目標） | §13 の表。定数ではなく `BalanceTargets.luau`（§14）に置く | D-160, D-200, D-330 |

## 4. ダンジョン（D-068, D-069）

- 16ダンジョン：1〜12番目は成長（レベル・転生）で進み、13〜16番目は装備で進む「深層」（D-407）。`src/data/Dungeons.luau` は **`tools/sim/calibrate.luau` が `tools/sim/DungeonTemplates.luau` から生成する**（手で編集しない）。
- 調整の考え方：各ダンジョンに「想定段階」（`tools/sim/Stages.luau`。転生回数・レベル・装備）を割り当て、その段階のバランス編成で
  踏破率約60%（古い墓地は約97%）になるよう強さを決め、罠レベル・経験値も自動で決める。距離は地図から決める（D-343）：distance ＝ テンプレートの `mapStuds`（3D の地図でギルドの街からの直線距離）÷ 16 で、馬車はどこへも 1.6 スタッド／秒（商人・マップイベントの場所と同じ）。所要時間の目標（`timeTarget`）は廃止し、所要秒は距離とフロアの結果になる。地図でダンジョンを動かしたら `mapStuds` を測り直す。道の途中のキャンプ `campSeconds`（片道ごとの秒、整数・省略可。D-344：魔界の門 30・天空の玉座 45）もテンプレートに書き、calibrate が写す。
- 数値を変えたいときは、テンプレートの目標値か段階の想定を変えて `lune run tools/sim/calibrate` を再実行する。
- 強さの倍率 `strengthMult`（D-403。省略時 1）：calibrate は経験値を決めた後に base（hp・atk・pdef・mdef）へ掛ける。5つ目（水没神殿）の強さの伸び（HP×攻撃 ×2.4）が飛び出していたので、5〜11つ目に 0.903・0.916・0.930・0.943・0.957・0.971・0.986 を掛けた（5つ目を ×1.4 相当にし、不足分を6〜11つ目に等比で配る）。このため想定段階の踏破率は5〜11つ目で約60%より高い（実測 0.69〜0.97。成績表 `bal_stage_clear` の目標も実測）。
- モンスターの比率（`ratios`）は D-342 で hp を以前の3倍・atk を0.6倍にした（普通の戦闘が3〜5ターン。装備の差を手数で見せる）。D-345 で武器と指輪が強くなったので、さらに hp 約1.13倍・atk 約0.885倍（戦闘の長さと所要秒を保つ）。calibrate は敵の攻撃力の基準値を小数1桁で決める（D-345。整数だと1刻みで踏破率が10%以上跳ねる）。英語名 `nameEn`（D-231 ⑥）もテンプレートに書き、calibrate が写す。
- 宝箱のレアリティの出現率 `chestRarityWeights`（D-085）もテンプレートに書き、calibrate がそのまま写す（%、[1]=コモン…）。開封演出の線はテンプレートに持たない（D-317）。
- 報酬のゴールドの基準額 `rewardGoldBase`（整数。全ダンジョン必須）もテンプレートに書き、calibrate がそのまま写す（D-198。以前は `Constants.rewardGoldBase` の辞書。Constants に残すと検証で止める）。報酬のゴールド = floor(踏破した一番深いダンジョンの rewardGoldBase × 報酬ごとの係数)（06章 §22、D-190, D-187）。仮（M7b-6）：各ダンジョンの `battleReward.gold` に比例させ古い墓地 100 〜 天空の玉座 5960。
- ゴールドで先に解放する金額 `unlockGold`（整数。`unlockAfterClear` のあるダンジョン＝2番目以降は必須。深層にはない）もテンプレートに書き、calibrate がそのまま写す（D-279。金額は仮）。
- 深層（13〜16番目、D-407）：テンプレートの `deepOf`（元のダンジョン：鋼鉄の要塞・竜の巣・魔界の門・天空の玉座）と `deepMult`（仮 1.3・1.5・1.8・2.05。D-416 で 1.69・2.2・3.0 から下げた：16番目の初回踏破をやることがなくなる日のころに）。calibrate はシミュレーションせず、成長の最後のダンジョン（天空の玉座）の大きさ × `deepMult` で base を作り（形は `ratios`）、経験値・罠レベル・基準俊敏は天空の玉座と同じにする（成長はここで伸ばさない）。距離・キャンプは元のダンジョンの地図の場所。`Dungeons.luau` に `deepOf` を写す。`lune run tools/sim/calibrate -- --deep-only` で深層だけを作り直せる（ほかの行は今の値のまま）。宝箱の表と `rewardGoldBase` は MX-4 B案の第2版の値（仮）。ただし7・8段目の重みは D-418 で上げた（鋼鉄の要塞 15、竜の巣 20・6、魔界の門 25・9、天空の玉座 30・12：装備集めの終わりを早める）。値は MR-3 で自動プレイの装備から合わせる。
- 地図・背景（D-407）：深層は地図に物を置かず、元のダンジョンの物を使う（馬車の行き先・カメラ。触って開くのは元のダンジョン）。背景の絵は元のダンジョンの絵（色替えの絵ができるまで）。行き先の一覧（DungeonPick）には解放した深層が XIII〜XVI で並ぶ。
- 検証（D-407）：深層の元は深層でないダンジョン、深層に `unlockGold` は置かない、7・8段目（エンシェント・ディバイン）の重みは深層の表だけ。

| ダンジョン | コモン | アンコモン | レア | エピック | レジェンド | ミシック |
| --- | --- | --- | --- | --- | --- | --- |
| 古い墓地 | 78 | 12 | 10 | | | |
| 罠の遺跡 | 75 | 13 | 12 | | | |
| 封印の塔 | 72 | 16 | 10 | 2 | | |
| 騎士の古城 | 62 | 16 | 12 | 10 | | |
| 水没神殿 | 50 | 28 | 12 | 9 | 1 | |
| 霧の大森林 | 40 | 32 | 15 | 11 | 2 | |
| 地下大迷宮 | 35 | 36 | 15 | 11 | 3 | |
| 呪われた修道院 | 20 | 33 | 25 | 12 | 9 | 1 |
| 鋼鉄の要塞 | 12 | 30 | 30 | 15 | 11 | 2 |
| 竜の巣 | 9 | 32 | 31 | 14 | 11 | 3 |
| 魔界の門 | 6 | 31 | 34 | 14 | 10 | 5 |
| 天空の玉座 | 1 | 12 | 30 | 32 | 15 | 10 |

- 表は D-188 で作り直した（M7b-6）。古い墓地・罠の遺跡・騎士の古城・地下大迷宮・竜の巣・魔界の門の6つを変え、当時は演出ライン（D-089・D-090・D-171）に合わせたが、演出ラインは D-317 で廃止し、表だけ残している。

- 開封演出（D-317）：表では決めない。今の装備との比べ方（門）と、凄さの数字の比の桁（段）で決まる（06章 §25、D-364・D-402）。
- 上位のレアリティの出やすさ（そのレアリティ以上が出る割合）は、深いダンジョンほど増える（または同じ）。

- **レアリティを増やすとき（D-085）**：`Rarities.luau` の末尾に行を足し、`equipRarityMult`・`sellRarityMult`・`enchantCountWeights`（D-410）・`LootTables.chest.equipmentCountByRank`・`rarityUpChanceByRank`（D-409）を同じ長さに伸ばし、出したいダンジョンの `chestRarityWeights` に値を足し、画面の色（Tokens）・形（ChestCommon の RARITY_COLOR・RARITY_SHAPE）を足す（宝箱の絵 `Images.chests` がなければ一番上の絵を使う）。7・8段目（エンシェント・ディバイン：D-407。名前・色は仮）は2026-12-11 に足した。開封演出の判定は `equipRarityMult` から自動で付いてくる（D-318）。検証が長さの食い違いをエラーにする。
- 派遣費 `dispatchFee` は廃止（D-163。D-079 を廃止）。テンプレート・calibrate・Dungeons から消す。
- レアダンジョンの山（`special:rare:<dungeonId>`）は、そのダンジョンの `chestRarityWeights` をそのまま使う（D-171, D-185）。
- 経験値は「深いダンジョンほど1秒あたりの経験値が前の1.08倍以上」になるよう calibrate が引き上げる（D-097）。
- 結果の確認は `lune run tools/sim -- sweep`。報告は `docs/reports/M1b_balance.md`。

## 5. 職業（Jobs.luau）

ゲーム仕様書03章の成長表どおり。各行：`id, name, line（warrior/scout/mage/support）, attackType（physical/magic）, isRare, growth{str,mag,agi,dex,hp}, equipKinds{...}, heals（boolean）, outfitClass（phy/mag）, hireEquipment{weapon,armor,sub}`。hireEquipment は雇ったときに付けて来るコモン+0・アイテムレベル1の装備（D-266）。

- 必要経験値の倍率 `expMult`（D-406。必須。仮）：戦士 0.9・盗賊 0.95・僧侶 1.0・魔法使い 1.1、上位職は元の職業 +0.05（騎士 0.95・忍者 1.0・司教 1.05・賢者 1.15）。転生をばらけさせる。
- 上限レベル（D-450）：職の段（基本職・レア職 `isRare`・上位ジョブ `isUpper`）で `Constants.jobLevelCap` から決まる（基本職80・レア職90・上位ジョブ100）。その職の上限に届くと習得（記録だけ。上位ジョブの条件に使う）。
- 上位ジョブ（D-449）：`isUpper = true`、`requiresMastery`（同じ系統のレア職。習得＝その職の上限 Lv90 に届いていないとなれない）、`ability`（特殊能力）。伸び方・`expMult`・装備は同じ系統のレア職と同じ。雇用では出ない（`hireWeight = 0`）。守護騎士 `cover{damageMult}`・暗殺者 `assassinate{chance}`・大魔導士 `openingStrike{mult,bossMult}`・聖者 `revive{hpRate}`（数値は仮。式は06章 §2）。指南書は堕天使の塔（守護騎士・聖者）と時空の歪み（暗殺者・大魔導士）の `clearJobManuals`。

## 6. 初期状態（StarterSet.luau、Q-020 仮）

- 最初の冒険者の `level`（D-406。省略時 1。レベル上限の初期値まで。仮）：Lin 5・Theo 3・Mira 1（スキップの Aldo は 1）。能力は baseStats に職業の平均の伸び（growth）×（level − 1）を足す（乱数は使わない：Growth.starterStats）。

- 所持金 500G、パーティ枠1、候補枠3、所属枠10（D-498）、倉庫300（D-071）。
- 冒険者3人（盗賊・魔法使い・僧侶 各1、Lv は下の `level`（D-406）、基礎ステータスは固定値）を初期パーティの隊列1〜3に配置。各自コモンの武器・防具を装備（D-376。D-097 の4人から戦士を `Tutorial.skipReinforcement` へ移した）。
- 設定の初期値 `preferences`（D-117・D-237 ③）：音量（0〜`Constants.volumeSteps`。音楽・効果音・受付嬢の声）8、声はオン（D-377）、開封演出・帰還のトースト・カットインはオン（帰還のトーストは D-473 でログインでも出さなくなり、設定の切り替えもなくした。値はセーブに残す）、点滅を減らすはオフ（他プレイヤーの馬車は D-371 でなくした）。`SetSettings` で保存する（05章）。
- 一覧の並べ方の初期値 `listPrefs`（D-117・D-119・D-231 ⑮）：冒険者の一覧は Lv の高い順、倉庫はレアリティの高い順。前回選んだものは `SetListPrefs` で保存する（05章）。倉庫の Bulk Sell の線の割合の初期値は `Constants.autoSellDefaultRatio`（D-468。自動売却とは別に保存）。
- 自動売却は最初からオン（D-167）。線の割合の初期値は `Constants.autoSellDefaultRatio`（2/3：装備スコアが平均の 2/3 以下の品を売る。D-468。06章 §17）。売却用アイテム（素材）は設定にかかわらず常に自動で売る（D-167）。
- 「最初の宝箱を1分以内」（01章）を満たすよう、古い墓地の初回は確実に宝箱1個以上（踏破確定宝箱）を得られる強さにする。
- 宝箱の中身（`LootTables.chest`、D-408・D-409 ①）：箱の格（＝ランク）ごとの、宝箱のイベント1回で落ちる箱の数 `dropCountByRank`（2・2・3・3・4・4・5・5。宝箱1つ＝装備1つ：D-479）と、装備1個ごとに1段上のレアリティになる確率 `rarityUpChanceByRank`（15・15・12・10・8・5%）。どちらもレアリティの数だけ並べる（検証あり）。仮の値（MR-3・MR-4 で合わせる）。ほかに `extraWeights`（売却用／ゴールド。宝箱のイベントのその場で入る：D-479）・`goldMult`・`potionMinRank`。
- 初めて開ける宝箱には `LootTables.firstChest`（枠＝武器、アンコモン、+1）の装備を1つ足す。基本はパーティ1の誰かが付けられて、今の装備より比べる値が高くなるものから選ぶ（D-246 ①）。

## 6b. チュートリアル（Tutorial.luau、D-372〜D-380）

- `dungeon`：見捨てられた洞窟（`dng_tutorial_cave`）。項目はダンジョン（§4）と同じ形に、`travelSeconds`（片道の固定）・`floorEvents`（決まったイベント：偶数階 → イベントの種類）・`chestPile`（宝箱を入れる普通のダンジョンの山）を足したもの。**`Dungeons.luau` には入れない**（ツールが作るファイルで、一覧を頭から読む所に混ざるため：D-373）。`MasterData.load` が `master.dungeons`（ID の表）にだけ足す。`master.dungeonList` には入らない。
- `attempts`：回ごとの強さ `{ bossMult, partySize }`（D-374）。1回目 ×3.0・3人、2回目 ×1.0・4人。3回目以降は最後の行。
- `doneChapter`（10）：章の済んだ印。`skipReinforcement`：雇う前にスキップしたら加わる戦士の Aldo（D-376）。
- `languages`（en・es・pt・fr・de・id・ja：D-137・D-384）、`maxEnglishWords`（12：D-264）、`lines`（本編24行：D-381。id・chapter・face・advance。face は normal・smile・surprise・worried：D-380・D-385）、`hints`（あとの案内：id・trigger・face・talk：D-379。Lv の上限の hint_02 は D-383 で転生にまとめた。D-455 で途中から出てくる物の行を足し、種類を問わないマップイベントの hint_04 はレイド hint_14・レアダンジョン hint_15 に分けて廃止。talk は続けて出す行 `{ id, face }` の一覧で、あれば小さい会話の枠で押して次へ。大型ダンジョンが開いた hint_07 に hint_08・09 が続く。hint_17・18 は伝説の鍛冶屋：初めて現れたとき・鍛冶の面を初めて開いたとき：D-484）、`hintWarehouseRatio`（倉庫の案内を出す使用の割合 0.9：D-383）、`uiWords`（画面の語4つ）、`text`（[行ID][言語] = 文）、`voice`（[行ID][言語] = 音声のアセットID。録ってから入れる：D-377。声は en・ja・es・pt・id の5言語、fr・de は英語の声：D-384）。
- 検証：洞窟の ID が `Dungeons` にない、フロア数は奇数、`floorEvents` は偶数階だけで種類は `eventWeights` にあるもの、`chestPile` は普通のダンジョン、`attempts` は1行以上、全部の行と画面の語にすべての言語の文、英語は12語まで、face・advance・trigger は決まった値。

## 7. 日替わりの特性（DailyTraits.luau、D-156）

各行：`id, effect, value`。良い効果だけを置く（「レアリティが上がる」は置かない。レアダンジョン D-152 だけの特徴）。

| effect | 内容（例） | value |
| --- | --- | --- |
| `chestMult` | 宝箱の数 ×1.5 | 1.5（仮。M7b-6） |
| `expMult` | 経験値 ×2 | 2（仮。M7b-6） |
| `atkPctPhysical` | 物理攻撃職の攻撃力 +20% | 0.20（仮。M7b-6） |
| `atkPctMagic` | 魔法攻撃職の攻撃力 +20% | 0.20（仮。M7b-6） |
| `travelMult` | 移動時間 −30% | 0.70（仮。M7b-6） |

- M7b-3 では上の5行（id `dt_chest`・`dt_exp`・`dt_atk_physical`・`dt_atk_magic`・`dt_travel`）を D-156 の例の値で置く。抽選は5行から等確率。検証：`chestMult`・`expMult` は 1 以上、`travelMult` は 0〜1、どの帯にもダンジョンがあること。

- 候補の行と効果量は未決（M7b-6）。どの日にどのダンジョン・特性が当たるかは 06章 §16。
- 日ごとの特性なので「ダンジョン補正はない」（D-038・D-047）の例外。効果は個体補正・経験値補正の上限の外で掛ける（D-173）。

## 7c. 大型ダンジョン（GreatDungeons.luau、D-441）とレリック（Relics.luau、D-444）

- **GreatDungeons**：Dungeons と同じ項目に、`layerFloors`（1層のフロア数。奇数）・`midBosses`（層の最後の中ボス）・`layerChestRarityWeights`（層ごとの宝箱の重み。層の数と同じ数）・`unlockAfterClear`（踏破で解放する通常のダンジョン）・`unlockClears`（何回目の踏破で開くか。1 か 2、省略は 1。2 は初回踏破のあともう一度踏破したとき。初回踏破で次の通常のダンジョンも開く所の見せ場を重ねないため：D-456）を足す。`floors` は `layerFloors` で割り切れる数。ID の表（`master.dungeons`）には入れ、深さの順の一覧（`dungeonList`）には入れない（`master.greatDungeonList`）。calibrate が作る Dungeons.luau とは別に手で持つ。数値は仮。
- **Relics**：`dungeonId`（大型ダンジョン）・`baseId`（元の武器）・`rarity`・`grade`・`itemLevel`・`atkMult`（武器の攻撃力の倍率）・`effects`（`healPct`・`lifesteal`・`doubleHit`・`defPct`。個体補正の上限の外）・`descEn`。装備の個体は `relicId` を持つ。強さは、その大型ダンジョンが出る時点の最上位の装備（最前線のダンジョンの最大レアリティ +0）から約2段上に抑える（自動の探索で測る。D-478）。

## 7b. 特産品（Signatures.luau、D-411）

- 各ダンジョンに1つ（D-411 は1〜2個）。`dungeonId`（出るダンジョン）・`baseId`（元の基本アイテム）・`nameEn`（品の名前の代わりに出す）・`descEn`（効果の1行）・`effect`（固有の効果）。
- `effect.kind` は5種類（R3）：`atkVsTagPct`（その種族への攻撃力 ＋value。種族に強いエンチャントと同じ枠で個体補正の上限まで）・`chestRankUp`（宝箱を確保したとき value の確率で格を1段上げる。持ち主の合計）・`travelCut`（片道の移動の時間 −value。パーティの一番大きい1つ）・`raidDamagePct`（持ち主のレイドへのダメージ ＋value）・`bossDamageCut`（持ち主がボスから受けるダメージ −value。深層の4つ）。
- 仮の割り振り：牙（特効 +40%）＝古い墓地・騎士の古城・水没神殿・竜の巣、灯（格 5%）＝罠の遺跡・地下迷宮・魔界の門、鎖（レイド +20%）＝封印の塔・呪われた僧院・鋼鉄の要塞、羽（片道 −15%）＝霧の森・天空の玉座、守り（ボス −25%）＝深層の4つ。名前・値は仮。
- 出方：普通の山（dungeonId の山）の箱の装備1個ごとに `signatureChance` で、ふつうの品の基本を特産品の基本に替えて `signatureId` を付ける（レアリティ・グレード・エンチャント・アイテムレベルはそのまま）。特別な山（レイド・レアダンジョン）と天井で寄せた品は特産品にならない。
- 自動売却では売らない。開封演出の点（ChestFx）に `chestFxSignatureScore` を足す。図鑑は作らない（R4）。
- 検証：ID の頭 `sig_`、ダンジョン・基本・種族タグ（Monsters の raceTag）の参照、効果の種類と値（格・片道・ボスは 0〜0.9）。

## 8. ユニーク・ギフトの追加項目（Uniques.luau・Gifts.luau）

| ファイル | 項目 | 内容 | 根拠 |
| --- | --- | --- | --- |
| Uniques | `acquire` | `visitor`（雇用の特別な訪問者）・`firstClear:<dungeonId>`（初回踏破）・`login`（ログインボーナス7日目）の3つだけ。ギルドレベル報酬の経路は廃止。`login` のユニークは雇用に出さない | D-055, D-155, D-169 |
| Uniques | `loginOrder` | `login` のユニークを配る順（1周ごとに別のユニーク）。人数は未決（Q-025） | D-155 |
| Uniques | `exclusiveGiftId` | そのユニークの専用ギフト（`exclusive = true` のギフト）。中身は未決なので、本番データにはまだ置かない。`giftIds` と合わせて giftMax まで。加入したとき `giftIds` の最後に足す | D-165 |
| Gifts | `exclusive` | 専用ギフトの印。true なら一般の抽選（雇用の初期ギフト・転生で増えるギフト）に出さない（`master.giftList` から除く）。最大4つの枠（D-024）には数える。`weight` は要らない。一般の冒険者・ユニークの `giftIds` には書かない | D-165 |
| Gifts | `partyEffect` | 専用ギフトに限り、パーティ全体に効く効果を持てる。種類は決定の例の範囲の `{ kind = "travelMult", value }`（片道秒に掛ける。0 < value ≤ 1）と `{ kind = "chestMult", value }`（宝箱の数に掛ける。value ≥ 1）だけ。同じ効果はパーティ内で重ねない（一番効果の大きい1つ。道案内と同じ）。partyEffect を持つ専用ギフトは `effect` を省ける。ゲーム仕様書04章の「補正の発生源は個体のみ」の例外 | D-174 |

- ユニークの強さの基準は「雇用の新人の平均より上、当たりよりは下」（D-165）。`baseStats` はこの基準で決め直す（数値は未決、シミュレーションで確認）。
- 専用ギフトの効果の種類は、中身が決まってから必要な分だけ足す（D-165）。
- ユニークの入手経路は上の3つ（初回踏破・ログインボーナス・雇用の特別な訪問者）。今週の訪問者は雇用の特別な訪問者の中で出やすくするもの（D-169, D-170）。
- 検証：専用ギフトを2人のユニークが参照したらエラー、持ち主のいない専用ギフトは警告。一般の抽選に出るギフトが1つもなければエラー。
- 一般のギフトは `descEn`（画面に出す効果の1行。英語：D-315）を持つ。効果の種類は Gifts.luau の先頭の説明のとおり（D-314 で `chestUpgrade`・`fountainMult`・`trapDamageMult`・`lowHpAtkPct`・`battleHealPct`・`materialSellPct`・`merchantDiscount`・`trainingExpPct`・`rebirthSkewMult` を足し、退魔の才 `gift_exorcist` は廃止）。

### 8b. エンチャント（Modifiers.luau、D-313）

| 項目 | 内容 |
| --- | --- |
| `family` | 系統（str・mag・dex・agi・hp・pdef・mdef・undead・dragon・beast・construct・demon・heal・leech・twin・crit・taunt・shadow・thorn・undying） |
| `tier` | 段＝ランク（1 低・2 中・3 高）。不屈（undying）は 3 だけ |
| `name` / `nameEn` | 段ごとの名前（品名の前に付く） |
| `descEn` | 画面に出す効果の1行（「Enchant: 」の後ろ：D-315） |
| `effect` | `{ kind, value, stat? / def? / tag? }`。kind は statPct・defPct・atkVsTagPct・healPct・lifesteal・doubleHit・critMultAdd・aggroMult・thorns・undying |
| `fxScore` | 任意。開封演出の点（D-317）をこの行だけ上書きする。なければ `Constants.chestFxEnchantScore[kind][tier]` |

- 値は段ごとに1つで、アイテムレベルでは伸ばさない。品には `modifierIds`（エンチャントの ID の並び：D-410）だけを持たせる（`modifierValue` はない）。同じ系統は1つの品に重ねない。
- 検証：各ランクに1つ以上の行があること。開封演出の点（`fxScore` か `chestFxEnchantScore`）があること（D-318）。`Dungeons.modifierPool` は使わない（あればエラー）。

## 9. クエストのお題（Quests.luau、D-153）

各行：`id, period（daily / weekly）, kind, nameEn（画面に出す短い英語。D-233 ①）, amountPerParty か amount, rewards, requires?, fixed?`（D-434）。

- `amountPerParty`：量 = これ × 解放済みのパーティ数。`amount`：パーティ数によらない固定の量。どちらか1つだけ置く（検証）。
- `requires`：引いた時点でこれを満たすときだけ候補に入れる（D-434 ①）。`partyOpening`（パーティを埋める人数に足りず、所属枠にも空きがある）・`trainable`（トレーニングで上げられる冒険者がいる）・`rebirthable`（まだ転生で上限を伸ばせる冒険者がいる）。
- `fixed = true`：抽選せず毎回入れる（数は `questDailyCount` / `questWeeklyCount` に含む。fixed がその数より多いと検証で誤り）。

**報酬の形（rewards）**：クエスト・ログインボーナス・プレイ時間・全部達成のボーナスで共通。それぞれの画面でその場で受け取る（D-286・D-356）。宝箱の行は rank の代わりに rarityWeights（その行だけその表でランクを引く。rank と同時には置けない）を置ける（D-356：プレイ時間の段ごとのレアリティ）。

```lua
rewards = {
	goldMult = 5,                                  -- 省略可。ゴールドの係数（固定額の gold は置かない：検証）。額 = floor(基準のダンジョンの rewardGoldBase × goldMult)（06章 §22、D-190, D-198）
	items = { itm_slot_ticket = 1 },               -- 省略可。売却用アイテムは置かない（検証）
	chests = { { pileKey = "special:quest", count = 1, rank = nil } },  -- 省略可。表を持つ特別な宝箱の山だけ（検証）
}                                                  -- rank を省くと届いたときに SpecialChests の表で引く。書けばそのランク
```

M7b-4 で置いた候補（すべて仮。M7b-6）：デイリーは5種類（探索10・開封10・雇用1・トレーニング5・踏破5、×パーティ数）、ウィークリーは6種類（探索50・開封50・雇用3・トレーニング25・踏破25・転生1、×パーティ数）。報酬は M7b-6 で配分（D-160）に合わせ、期間ごとにどのお題も同じにした。デイリー1つ：ゴールド係数30・クエストの宝箱60・チケット6。ウィークリー1つ：ゴールド係数120・クエストの宝箱350・チケット18。ポーションはお題ごとには出さない（量を優先：D-201）。今のデイリー1つのチケットは 11（MB-6 で 8、D-333 でログインボーナスの2週目からの分を移して 11）。D-355：装備は自分の冒険で手に入れるので、クエストは宝箱を出さない。今のデイリー1つはゴールド係数31・チケット11、ウィークリー1つはゴールド係数131・チケット24（宝箱 27・160 の中身と売値の分をゴールドに足した）。

| kind | 数えるもの | period |
| --- | --- | --- |
| `expeditions` | 探索の回数（オンライン中に出発したもの） | daily / weekly |
| `chestsOpened` | 宝箱を開けた数 | daily / weekly |
| `hires` | 雇用 | daily / weekly |
| `trainings` | トレーニングを行った回数（D-191） | daily / weekly |
| `clears` | 踏破（レアダンジョンの踏破も数える。レイドは数えない：D-191） | daily / weekly |
| `rebirths` | 転生 | weekly のみ |
| `dailyBonusDays` | デイリーを全部達成した日の数（D-434 ②） | weekly のみ |

- 量の狙い（D-434）：ライト・コアを動かす（ヘビーは考えない）。デイリーはライト（1日1回15分）がほぼ毎日全部済む量（自動プレイのライトの1日の行動の6〜7割。宝箱は留守番で積んだ分を開けるのも数える）。ウィークリーは日数のお題を毎回入れ、量のお題はライトの約6日分。
- 今の候補（D-434）：デイリーは探索6・開封40・踏破5（×パーティ数）、雇用1（固定・パーティに空きがあるとき）、トレーニング3（×パーティ数・上げられる人がいるとき）。ウィークリーは日数5（固定・毎回）と、探索60・開封400・踏破45・転生1（×パーティ数。転生はまだ転生できる人がいるとき）から3つ。雇用・トレーニングはウィークリーから外した（週の途中で達成できなくなる）。
- 報酬（D-434 ⑤）：デイリー1つ ゴールド係数19・チケット5、ウィークリー1つ ゴールド係数80・チケット11（ライト・コアがほぼ毎日・毎週全部済むようになったので、D-422 の値からゴールド ×0.38・チケット ×0.47 にして配分 D-160 に戻した）。
- 手鏡・ロケット（D-434 ③、D-329 を変更）：デイリーの全部達成で手鏡1、ウィークリーの量のお題で手鏡1ずつ、日数のお題でロケット1、ウィークリーの全部達成で手鏡3・ロケット2。デイリーのお題1つには出さない。
- 報酬はゴールド・ポーション・ステータススロットチケット（宝箱は出さない：D-355。rewards.chests の形は残す）。全部達成のボーナスは `questDailyBonus` / `questWeeklyBonus` に置く（量は §3。M7b-6）。

## 10. ログインボーナス・プレイ時間（LoginBonus.luau・PlaytimeRewards.luau）

- `LoginBonus`：`{ days = { 1〜6日目の rewards（6行） }, fallback = rewards }`。最初の7日だけ配る（7日目を受け取ったら終わり：D-332。定着のための初心者向けの報酬）。1〜6日目は1日に1種類で、宝箱は入れない（D-332）：1日目 ゴールド係数115・2日目 チケット25・3日目 変身の手鏡2・4日目 ゴールド係数114・5日目 チケット25・6日目 形見のロケット1。7日目は `loginOrder` の一番小さいログイン用のユニーク1人（D-332。2人以上いると検証で警告）。ログイン用のユニークがいない・そのユニークを持っている（受け取り箱に届いている）ときは `fallback`（レアな宝箱＋チケット。M7b-6 で `special:login` のランク3（レア）50個＋チケット20）。ゴールドは `goldMult`。（D-155, D-190, D-332）
- ログイン用のユニークは1人（D-332）：Verdant Sylwen（`uni_sylwen`。エルフの女性ナイト、転職不可。STR24・MAG10・AGI18・DEX14・HP70、Last Stand：D-334）。この1人だけ絵を他のユニークより描き込む（D-261 の例外：D-334）。
- `PlaytimeRewards`：段階 5・10・20・30・45・60・90・120分（行ごとに `minutes, rewards`。minutes は昇順、`minutes × 60 ≤ playtimeDailyCapSeconds` を検証）。報酬はゴールド（1時間の収入の数%。`goldMult` で踏破した一番深いダンジョンに応じて増える：D-190）と宝箱（`special:playtime`）。量は M7b-6 で配分（D-160。D-200 で「プレイ時間」の列はプレイ時間報酬だけになった）に寄せた：`goldMult` は 5・10分 16、20〜60分 20、90・120分 24（コアで配分の約10%：D-205。D-154 の「数%」より D-160 を優先）、宝箱は 10分 30・30分 40・60分 60・120分 80、チケットは 30分 1・60分 1・120分 2。手鏡は 30分の段で1（1日1個：D-329）。（D-154）

## 11. 特別な宝箱（SpecialChests.luau、D-166）

各行：`id, pileKey, rarityWeights`。レイドの行だけ段位の表 `rankTables`（`{ { fromRank, rarityWeights }, … }`。fromRank は2以上で増える順。D-412）を持てる。

| id | pileKey | 出どころ |
| --- | --- | --- |
| `spc_rare` | `special:rare:<相当するダンジョン>` | レアダンジョン（D-152）。中身の表は相当するダンジョンの `chestRarityWeights` を使う（行に表を持たない） |
| `spc_raid` | `special:raid` | レイドのレアな宝箱（D-152） |
| `spc_quest` | `special:quest` | クエストの報酬（D-153）。D-355 でクエストは宝箱を出さなくなった。前に受け取った箱を開けるために表は残す |
| `spc_login` | `special:login` | ログインボーナス（D-155） |
| `spc_playtime` | `special:playtime` | プレイ時間報酬（D-154） |
| `spc_friend` | `special:friend` | フレンドの宝箱（D-430）。表はクエスト・ログインと同じ 50/30/15/5（仮） |

- 出現率（`rarityWeights`）は仮（M7b-6）。開封演出の線は持たない（D-317・D-364・D-402：今の装備との比べ方と、凄さの数字の比の桁で決まる）。
- M7b-4 で置いた仮の値：

| id | rarityWeights（%） |
| --- | --- |
| `spc_raid` | 0 / 0 / 70 / 22 / 7 / 1（段位1〜9）。段位10〜：0 / 0 / 69 / 22 / 7 / 1 / 1、段位20〜：0 / 0 / 68.5 / 22 / 7 / 1 / 1 / 0.5（D-412。7・8段目の分はレアから回した。仮） |
| `spc_quest` | 50 / 30 / 15 / 5 |
| `spc_login` | 50 / 30 / 15 / 5 |
| `spc_playtime` | 70 / 20 / 8 / 2 |

- `spc_rare` の行は `pileKey = "special:rare"` だけを持ち、表を持たない（相当するダンジョンの `chestRarityWeights` を使う）。ないダンジョンのレアダンジョンの山は開けない（PILE_NOT_FOUND）。
- クエスト・ログインボーナス・プレイ時間の宝箱は特別な宝箱（D-171）。D-154 の「進み具合に合った」は中身のアイテムレベルのこと。
- レイドの宝箱（D-412）：格は倒した段位の表で受け取り箱に入れるときに引く（`Raid.chestSpec`）。中身のアイテムレベルは開けたときの基準のダンジョンから、最後に倒した段位（`raidRank − 1`）の floor((段位−1) ÷ raidRankItemLevelEvery) だけ深いダンジョン（最後のダンジョンまで）。7段目以上へ1段上がる上限も最後に倒した段位の表の一番上。段位10・20の表の7・8段目は D-418 で上げた（7段目 15・8段目 8）。段位の上限は置かない（D-418 の試しで効かなかった）。
- 中身のアイテムレベルは「開けたときに踏破している一番深いダンジョン」（06章 §19、D-171）。まだどこも踏破していなければ古い墓地（D-187）。レアダンジョンの山は相当するダンジョンのアイテムレベル（D-187）。

## 11b. 開封演出の台本（ChestFxScripts.luau、D-321）

| 項目 | 内容 |
| --- | --- |
| `levels[段]` | 段（1 一覧・2 小〜5 最大。`chestFxLevelDigits` の線の数＋1）ごとの行。1 一覧は 3D の台本を使わない空の語彙（D-363）：`omen`（予告の確率）・`seals`（封印の数 1〜4 の重み）・`falseStarts`（擬似連の回数の重み）・`cutIn`（none・bronze・silver・gold の重み）・`chanceButton`・`lock`（確定演出の確率）・`climb`（昇格で上がる段数）・`hold`（取り置きの光 0〜4 の重み）・`holdChange`（保留変化の確率）・`sleeper`（確変：宝箱が並ぶ場面で本当の光を隠して弱い光 1 で見せる確率。D-470）・`seconds`（長さの目安） |
| `batch.foreshadow` / `batch.swarm` | 束で一番良い段ごとの、先読み・群予告の確率 |

- 値はすべて仮（M8-FX で自動プレイと実機で調整する）。
- 検証：段の数が合うこと。確定演出（`lock` > 0）は最大の段だけ。封印4つ（`seals` の v = 4）は大以上の段だけ（D-141）。

## 12. マップイベント・旅の商人（MapEvents.luau・Merchant.luau、D-152）

- `MapEvents`：`kinds`（`{ id, kind }`。`mev_rare_dungeon`＝rareDungeon・`mev_raid`＝raid・`mev_merchant`＝merchant・`mev_smith`＝smith。`mev_smith` は `mapEventKindWeights` に入れず、`Constants.smith.slotChance` で出す：D-484）と、出る場所の一覧 `places`（`{ id, distance }`。地図の草地に散らした14か所：D-276。位置は Studio の EventPlace01〜14（並び順）、distance はギルドの街からの距離で商人への片道秒に使う：D-274。ギルドからの 3D の距離 ÷ 16）。種類の割合は `mapEventKindWeights`（未決（M7b-6））。検証：割合の id は kinds を指す、kind の重複なし、場所は1行以上。
- 旅の商人の決まりは別のファイルを作らず `Constants` に置く：品の数（`merchantItemCount`）、価格（売却額 × `merchantPriceMult`、グレード・修飾語で上がる。06章 §12）。品は装備だけ（チケットなど量を管理している品は売らない）。装備の基本アイテム（`EquipmentBases`）の `scoreDigits`（0 以下）は装備スコアと開封の演出の段の桁に足す値で、指輪・護符を戦闘への貢献に合わせて下げる（06章 §25c。D-475）。アイテムレベル・レアリティは踏破済みの範囲まで（品ごとに、踏破した一番深いダンジョンとその1つ浅いダンジョン（`merchantDungeonCount`。踏破が1つならそのダンジョン、未踏破なら古い墓地：D-187, D-202）から1つ選び、そのダンジョンの `chestRarityWeights` からコモンを除き、上位ほど重くした表（`merchantRarityBias`：D-204。コモンしかなければコモン：D-189）と宝箱の中身の抽選で作る。06章 §12）。

## 13. 報酬の入手先の配分（D-160。目標は BalanceTargets.luau：§14）

冒険の報酬は減らさず、冒険以外を足して入手先の割合を変える（全体の量は増えてよい：D-200）。各入手先の量（§7〜§12）はこの配分に合うよう自動プレイで調整する（M7b-6。コアの型で合わせる：D-200）。表の値は目標の割合（%）。

| 報酬 | 冒険（留守番を含む） | クエスト | ログイン | プレイ時間 | フレンド | マップイベント（旅の商人の数量限定の品を含む：D-325） | （ギルドレベル：D-325 で廃止。マップイベントへ） |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ゴールド | 70 | 10 | 0 | 10 | 5 | 5 | — |
| 宝箱 | 75 | 10 | 0 | 5 | — | 10 | — |
| ステータススロットチケット | 10 | 57 | 3 | 5 | — | 25（仮：旅の商人） | — |
| 指南書・手鏡・ロケット（旧ポーション：D-255） | （D-330：割合は判定しない） | | | | | | |

- ログインボーナスは最初の7日だけになった（D-332）ので、ログインの列はほぼ 0 になる。ゴールド・宝箱のログインの 5% は冒険へ、チケットのログインの 12pt はデイリー（お題1つのチケット 8 → 11）へ移した（D-333。コアの30日で、ログインのチケットは 3% ほど残る）。
- 留守番の探索の報酬（D-161）は「冒険」の列に数え、「プレイ時間」の列はプレイ時間報酬だけ（D-200）。フレンドボタンの報酬はゴールドだけなので、チケットのフレンドの5%はクエストに寄せた（D-200）。
- 指南書・手鏡・ロケットは入手先の割合（D-293）と3つまとめての数（D-298）をやめ、アイテムごとの1日あたりの数で見る（D-330）。入手先：指南書は大型ダンジョンの宝箱（レア以上）のレアドロップだけ（D-446。1日の目標は決め直す）。手鏡は初回踏破・プレイ時間30分・デイリーの全部達成・ウィークリーの量のお題と全部達成・レアダンジョンのレアドロップ（今は 0：D-421）。ロケットは初回踏破・ウィークリーの日数のお題と全部達成（D-329、D-434 で変更）。
- 表の値は `BalanceTargets.luau` の配分の行（`judge = "share"`）にあり、成績表（`tools/balance`、09章 §5）がそれを読んで比べる。フレンドの列は友達のいる型（`bal_friend_gold`）で別に判定する。

## 14. バランスの目標（BalanceTargets.luau、MB。D-291〜D-296・D-405）

ゲームの動きには使わない、成績表のツール（09章 §5）のための表。目標は決定ログ → この表 → ツールの一方向にだけ流し、ツールの中に目標の値を書かない。目標を変えるときは先に決定ログを変える。

- `seeds`：判定に使う seed の数（5：D-291）。
- `targets`：1行1目標。`id`（`bal_`）・`decision`（根拠の決定ID）・`name`・`source`（`autoplay`／`sim`）・`metric`（ツールが計算する指標の名前。`tools/balance/Metrics.luau`・`SimMetrics.luau`）・`judge`（`near`・`atLeast`・`atMost`・`share`・`baseline`・`observe`＝合否なしで値を並べる）・目標の値（`value`／`byProfile`／`byDungeon`）・幅（`tol` 割合／`tolAbs` 絶対値／`tolPt` 配分のポイント）・`profiles`（測る型：`light`・`core`・`heavy`・`player`＝人に近い型。09章 §5）・`friends`（友達の数）。
- 検証：`id` の重複と接頭辞、決定IDの形、`source`・`judge`・型・配分の列の値、`near` の幅、`byDungeon` のダンジョンが存在すること、配分の合計が100以下。表の `metric` にツールの計算があることはテスト（`tests/Balance.spec.luau`）で確かめる。
- 判定の幅のうち、決定にないもの（配分の ±5pt、商人の品の ±5pt、フレンドの ±2pt、踏破率の ±10pt、所要秒の ±10%、道具の1日あたりの数の ±20%）は仮。
- 暦日数の目標はライト約94日（D-348）・コア約30日（D-291）・ヘビー約10日（D-320。D-319 の遊び方の型で測る）。D-405 で判定する日を「最大の育成」から「やることがなくなる日」（最後のダンジョンの初回踏破と、×1.1以上の装備の更新が1日1回を下回り続ける日の遅い方。`bal_days_to_done`。×1.1 は D-418）に変えた。最大の育成はその 6〜7割の目安（`bal_max_growth_share`）→ D-451：6〜7割の目安は完全な育成（全員が上位ジョブ Lv100。`bal_full_growth_share`）で測り、最大の育成（指南書なしの天井）は並べるだけ。ボットが大型に入るまではどちらも並べるだけ。先に開けたダンジョンの踏破率は段階 i と i+1 の中間のパーティで測る（D-300）。
- D-405 の目標（MR-1）：序盤の転生の先頭（人に近い型のオンライン時間で 1回目約0.5h・2回目約2h・3回目約4h。幅 ±25% は仮）、ヘビーの1日目に3回目に届く人数（1〜2）、節目の間隔（最初の30分は3〜6個で一番長い間10分以内、30分〜2時間は3〜4.5個で30分以内、その後は1回の遊びに平均1〜3）、手鏡・ロケット（初めて足りなくなるのは2〜3日目：コア・ヘビー、2日目以降の入手は転生の2〜3割）。装備の更新の回数と幅、転生の分布、日ごとの推移は観察だけ（`observe`。⑤の線は計測の後）。
- M7b-6 の結果（コアの型で合わせた。ライト・ヘビーとの差）は docs/reports/M7b6_balance.md。チケットのギルドレベルの分は `tools/sim/progression` の `--rescale-guild-tickets` で数だけを0.4倍にした（D-325 でギルドレベルを廃止し、その分は旅の商人の数量限定の品へ。道具の該当の機能も消した）。
- ポーションのギルドレベルの分（D-178）は D-325 で廃止し、旅の商人の数量限定の品（手鏡・ロケット）へ移した（→ D-329：手鏡・ロケットは商人で売らない）。
- ユニークキャラの入手は初回踏破・ログインボーナス7日目（D-155）・雇用の特別な訪問者（今週の訪問者は出やすい）の3経路（D-169）。

## 15. 体験スコアの線（ExperienceScores.luau、MX。D-301）

ゲームの動きには使わない、成績表のツール（09章 §5）のための表。自動プレイの出来事から出した体験の指標（`tools/balance/Experience.luau`）を、「理論上、続けたくなるか」の0〜100点にする。

- `profiles`：点数を出す型（ライト・コア・ヘビー。友達なし）。
- `categories`：分類。`id`・`name`・`weight`（総合に入れる重み）・`items`（指標の一覧）。
- `items`：`metric`（Experience の指標か、進み方の指標 `tools/balance/Progress.luau` の名前）・`name`・`good`（100点の線）・`bad`（0点の線）。その間は直線、範囲の外は0か100。小さいほど良い指標は good < bad。
- 分類の点数は指標の平均、型ごとの総合は分類の重みつき平均。分類と線は D-301（docs/reports/MX_engagement.md §4）。
- 分類 H「期間の最後までの手応え」（MR-1。D-405 ⑦）：オンライン2時間より後の1回の遊びの節目（良い 2・悪い 0.5）、後半の1回の遊びの装備の更新（良い 1・悪い 0.1）、1回目の転生の先頭と5人目の差（良い 30分・悪い 0分：D-406）。線は仮。最大の育成の後も含め、やることがなくなる日まで（届かなければ最後まで）で測る。ほかの分類は今までどおり最大の育成までで測る。
- 検証：型の値、分類の id の重複、指標の名前、good と bad が同じでないこと。表の指標に計算があることはテスト（`tests/Balance.spec.luau`）で確かめる。

## 16. 計測の名前と段（Analytics.luau、MA。D-387〜D-390）

ゲームの動きには使わない、計測（Roblox AnalyticsService）のための表。出来事を記録に変えるのは `src/core/Analytics`（状態を持たない）、送るのは `src/server/Analytics`（MA-2）。設計は `docs/reports/Analytics_design.md`、どの数字を見てどの値を変えるかは `docs/reports/Analytics_playbook.md`。

- `limits`：Roblox の上限（ファネル10本・1本100段、独自のイベント100個・項目3つ、Journeys の段10・分かれ道10、名前50字、経済の通貨10種類）。Roblox が変えたらここを直す。
- `bands`：項目の値を丸める帯（下限の昇順）。値は「下限-次の下限」、最後は「下限+」の文字（`Analytics.band`）。ID や数をそのまま送らない（項目の値は全部で8,000まで）。
- `onboarding`：オンボーディングのファネルの段。`chapter`（チュートリアルの章に入ったら）か `on`（`join`・`tutorialDone`・`firstOwnDispatch`）。
- `funnels`：流れのファネル（雇う・転生・旅の商人・宝箱を開ける・Robux の入口 Purchase）。回ごとの ID は回数の累計から作る。
- `journeys`：段の並びと分かれ道。`once`（1人1回。セーブの `analytics.once` に印：03章）か `session`（遊ぶたび）。
- `progressionPath`：進行のイベントの道の名前。普通のダンジョンだけ数える。
- `economy`：通貨の名前、コマンドごとの取引の種類（`Enum.AnalyticsEconomyTransactionType` の名前）、時間が進んで入った分と、その他。`items` は出入りを数えるアイテム（Robux で売る物・配る物と強化石。通貨はアイテムの ID）。
- `customEvents`：独自のイベントの名前と項目。`from = "client"` は端末から知らせる命令で作る（MA-2）、`from = "leave"` は抜けたとき、`from = "server"` はサーバーの Roblox の知らせ（購入画面が閉じた）。ファネルの項目は最初の段の値しか見られないので、途中の段で分けたい数は独自のイベントで送る。
- `clientValues`：端末から知らせるイベント（`from = "client"`）の値の候補。これ以外は捨てる（`Analytics.fromClient`）。
- `riskyForecasts`：RiskyDispatch にする目安の段（Forecast の段 → 送る値）。自分で送り出す直前の目安で判定する（サーバー）。
- `send`：送る量。1分の上限 `perMinuteBase + perMinutePerPlayer × 人数`（Roblox の上限）と、1人が端末から知らせてよい回数 `clientPerMinute`（1分あたり）、経済の記録をまとめる秒 `economyFlushSeconds`。
- `overrides`：A/B テストで上書きできる値（D-389。11章 §11）。1行は `config`（ConfigService のキー）・`path`（src/data の中の場所）・`min`・`max`・`integer`。今は空（テストを決めたときに足す）。
- 検証：名前の字（英数字と `._-`、先頭に `_` なし、50字まで）、帯の昇順、章の昇順、ファネルの本数、Journeys の once と session のどちらか片方・段と分かれ道の数・重複、取引の種類、独自のイベントの数と項目の数、`clientValues` は端末から作るイベントの項目だけ、`riskyForecasts` の段、`send` の数、`economy.items` に売る物・配る物が全部あり通貨の上限までか、`overrides` のキーの字と重複・場所に数があること・今の値が範囲の中にあること。

## 17. 毎週の報告の判定（AnalyticsReport.luau、MA-3。D-388・D-390）

ゲームの動きには使わない、計測の週報のツール（`tools/analytics`、09章 §6）のための表。

- `onboardingFunnelName`：Analytics Query API でのオンボーディングのファネルの名前（資料にないので、最初の取り込みで確かめる）。
- `tutorialSecondsExpected`：チュートリアルを終えるまでの想定の秒（手引き §2.2 の約5分）。P2 はこの2倍と比べる。
- `bigChange`：前の週から「大きく変わった」とする差の割合（報告の先頭に印）。
- `goal`：目標（同時接続の最大・月の Robux）と、逆算に使う仮の値。計算は `tools/analytics/Goal`。
- `stages`・`kpis`：段の名前と KPI の表（`docs/reports/KPI_design.md` §4）。`gate` は段ごとの目安、`lower` は小さいほど良い、`bench` は Benchmarks API の指標、`must` は次の段へ進むのに必須、`lever` は目標の掛け算の項。`gate` は後の段ほど厳しく、`gate` か `bench` のどちらかが要る。
- `rules`：手引き §3 の P1〜P15。`kind = "auto"` は指標（`metric`）を `op`（`>` `>=` `<` `<=`）と `value` で判定する。`kind = "observe"` は手引きにしきい値の数がない、または分析で取れないもので、判定せず `look` の数字を並べて人が見る（`why` にわけ）。`think`・`try`・`next`・`check` は手引きの欄。
- 検証：P と番号、重複、kind、auto の metric・op・value、observe の why、欄の文字。指標の名前が `tools/analytics/Indicators` にあることはテスト（`tests/AnalyticsReport.spec.luau`）で確かめる。

## 18. BGM（Music.luau、D-392・D-490）

- `tracks`：曲の id → `asset`（rbxassetid）・`file`（元の MP3、`assets/bgm`）。曲はグループの持ち物で上げた音声。
- `main`：通常の画面の曲（曲が終わるたびにこの中からランダム）。`guild`・`raid`・`merchant`・`smith`・`rareDungeon`：ギルド・レイドボス・旅の商人・伝説の鍛冶屋・レアダンジョンの曲（地図に現れたら1回。重なったらレイド → 商人 → 鍛冶屋 → レアダンジョンの順）。
- `guildScreens`：ギルドの曲にする画面（Nav の id。重なりのどこかに開いている間）。
- `fadeSeconds`：切り替えのフェードの秒。`volume`：音楽の音量が最大のときの Sound.Volume（設定の musicVolume ÷ volumeSteps を掛ける）。
- 検証：asset の形、main・guild・raid・merchant・smith・rareDungeon が tracks にあること、数の範囲。曲の決め方は `src/client/audio/MusicPlan`（テスト `tests/ClientMusic.spec.luau`）。

## 19. 効果音（Sounds.luau、D-393）

- `volume`：効果音の音量が最大のときの SoundGroup「SE」の大きさ（設定の soundVolume ÷ volumeSteps を掛ける）。
- `sounds`：鍵（snake_case。一覧は `docs/reports/SFX_list.md`）→ `asset`（rbxassetid。まだ選んでいない音は書かない＝鳴らさない）・`by`（上げた人。"Roblox" は公式）・`volume`（音ごとの大きさ）・`gap`（同じ音を続けて鳴らさない秒）・`jitter`（鳴らすたびの音程のばらし。0.05 なら 0.95〜1.05 倍）・`length`（長い音の頭だけ鳴らす秒。そのあと 0.2 秒で小さくして止める。書かなければ最後まで）・`file`（自分たちで作って上げた音の元のファイル。`assets/se`）・`same`（別の鍵と同じ音を使う。asset・length はその鍵のもの、volume は掛け合わせ。same の先に same は置かない）・`speed`（いつもの速さ＝音程。same で段ごとに高く・低く鳴らす）・`minDistance`／`maxDistance`（地図の物から鳴らす 3D の音の聞こえる範囲。minDistance までは全部の大きさ、maxDistance で 0。minDistance < maxDistance）。
- 検証：鍵の形、asset の形、数の範囲。ループは `Sfx.loop`（止める関数を返す）、確定演出の無音は `Sfx.hush`（鳴っている効果音を止め BGM を消す）。間引きと音程は `src/client/audio/SfxGate`（テスト `tests/ClientSfx.spec.luau`）、鳴らすのは `src/client/audio/Sfx`。

## 20. Robux で売る品（Products.luau、D-458）

- `products`：1回ごとに買う品（Developer Products）。`id`（prd_）・`robloxId`（Roblox の商品の番号。0 はまだ作っていない＝買えない）・`price`（画面に出す Robux。Roblox の設定とそろえる）・`items`（{ [アイテムID] = 数 }）・`firstTime`（初回限定。アカウントで1回）・`regularId`（初回限定と同じ中身の通常の品）・`random`（中身が抽選に使われる品：手鏡・チケット。確率を出し、PolicyService で買えない人には出さない）。
- `passes`：ゲームパス。`id`（pass_）・`robloxId`・`price`・`effects`（`speed2x`＝ダンジョンへの行き帰りの移動が `travelMult` 倍。マップイベントの移動には効かない。`vipDaily`＝毎日 `vipDaily` を受け取れる）。
- `travelMult`：速度2倍の片道の秒の倍率（0.5）。`vipDaily`：VIP の毎日の受け取り。`receiptMemory`：覚える受け取り済みの購入の番号の数。
- 関係する定数：`firstRebirthFreeRerolls`（最初の転生だけの無料の引き直し 10 回。2回目からは `rebirthFreeRerolls`）。アイテム `itm_training_ticket`（kind = training_ticket。1枚でトレーニング1回、ゴールドを払わない）。
- 検証：ID の形、items のアイテムが Items にあること、regularId が products にあること、effects の種類、数の範囲。core は `src/core/Shop.luau`（テスト `tests/Shop.spec.luau`）。

