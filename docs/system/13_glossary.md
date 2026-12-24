# 13 用語集（コード上の名前）

ゲーム仕様書14章と同じ。コードの名前はこの表に従う。

| 日本語 | コード | 備考 |
| --- | --- | --- |
| ギルド | guild | |
| 冒険者 | adventurer | |
| ユニークキャラ | unique | |
| 冒険者の上限（所属枠） | rosterSize | 雇える人数の上限。初期10人、最大40人。画面の語は Hero limit（D-498・D-499） |
| 控え | — | パーティに入っていない冒険者。ギルドで待つ（D-499） |
| 基礎ステータス | baseStats | 素の値 |
| 実効ステータス | effectiveStats | 装備・個体補正込み |
| 腕力／魔力／俊敏／技巧／HP | str / mag / agi / dex / hp | |
| 職業 | job | |
| 系統 | jobLine | warrior / scout / mage / support |
| 攻撃区分 | attackType | physical / magic |
| レア職 | isRare | |
| ギフト | gift | |
| パーティ | party | |
| 隊列 | slot | 1〜4 |
| 被弾率 | hitWeights | |
| 派遣・探索 | expedition | |
| 探索ログ | expeditionLog | |
| 踏破／撤退 | clear / retreat | |
| 戦闘不能 | down | |
| 宝箱／宝箱ランク | chest / rank | 保管は数だけ（chests[pileKey][rank]、D-084, D-166） |
| 箱の格 | dropCountByRank / rarityUpChanceByRank | 1回に落ちる宝箱の数（2・2・3・3・4・4・5・5）と、中身のレアリティの下限を決める。宝箱1つから出る品は1つ（D-409・D-479） |
| レアリティ | rarity | 1〜（リリース時6＝ミシック。D-085） |
| 基本アイテム | equipmentBase | |
| 装備個体 | equipmentItem | uid を持つ |
| エンチャント（旧称：修飾語） | modifier | 修飾語の付いた装備は「エンチャント装備」（英語 Enchanted）。装備の絵の背景の色（紫の明るさ）でランクを示す（D-303・D-316） |
| エンチャントのランク（段） | tier | 低・中・高（英語 Low / Mid / High）。段ごとに名前と値が決まる（D-313） |
| グレード（プラス） | grade | 0〜6。宝箱・商人の品は 0〜3、伝説の鍛冶屋で +6 まで上がる（D-485）。画面では「+1」などと出すので、プラス（+1 以上の装備）とも呼ぶ（D-303） |
| 個体補正 | personalBonus | 上限 +50%（D-070） |
| 面接 | interview / hireSession | |
| ステータススロット | statSlot | |
| ステータススロットチケット | itm_slot_ticket | |
| トレーニングチケット | itm_training_ticket | 1枚でトレーニングを1回、ゴールドを払わずに行う（D-458。Robux の品・VIP の毎日の受け取り） |
| 転生 | rebirth | |
| 転職 | jobChange | |
| 見た目 | appearance | |
| 見た目のタイプ | looks | bea / nor / ugl / dem |
| 見た目の職業区分 | outfitClass | phy / mag |
| 攻略ヒント | dungeonHint | |
| 送り出しの目安 | forecast | Safe / Fair / Hard / Hopeless（D-352）。英語の段の語は safe / fair / hard / hopeless |
| 種族タグ | raceTag | undead など |
| 拡張 | expansion | |
| トレーニング | training / Train | ゴールドで経験値を得る（D-076） |
| トレーニング場 | trainingLevel / trainingFacility | 拡張の一つ（D-077）。7段階で、上げられる上限は最大 Lv80（D-483）。画面ではギルドの Upgrades のページで上げる（D-488） |
| まとめて開く | OpenChests / chestBatchOpen | 宝箱の山ごとに最大300個まとめて開ける（D-089, D-166, D-479） |
| 開封演出 | effect / fxLevel / ChestFx | 門（基準点を上回り、その品で装備が良くなる人がいる）を通った品が出た宝箱で入る演出。段（一覧・小・中・大・最大）は品の倍率で決まる（D-317・D-363・D-364・D-505） |
| 倍率（開封演出） | ChestFx.ratio | 品の戦力が、同じ種類・同じアイテムレベルの最低の品（コモン+0）の何倍か。開封演出の門と段を決める（D-505） |
| 基準点 | ChestFx.baselines | 枠ごとの、全パーティの今の装備の倍率の中央値。空いた枠とその山の最低の品より弱い品は 1 倍で数える（D-317・D-364・D-505） |
| 演出の段 | fxLevel / FxStages | 0 なし・1 一覧・2 小・3 中・4 大・5 最大。1 一覧は開封の画面の獲得物の一覧で、宝箱のマスが光って開くだけ（3D へ行かない）。2 以上は 3D の舞台で、段ごとの部品で差し替える（D-317・D-318・D-363） |
| 転生費用 | rebirthCost | D-080 |
| 経験値補正 | expRate / expPct | ギフト＋装備（修練の護符）。上限 expBonusCap（D-082） |
| ティッカー | ticker | 次の行動へ導く印（数・！・NEW・光る）（D-123, D-124）。ボタンの印は同じ赤（`Tokens.color.notice`）の数字のない丸。情報を載せる印だけ別の色を許す（D-338, D-357） |
| デザインシステム | Guild UI | 全画面の色の役割・配置・部品・入力の決まり（D-150） |
| 仮想時計 | virtualClock | ツール側のみ |
| 受け取り箱 | inbox | 受け取りそびれた報酬の入れ物。画面の語は Post（ホーム右上の Post ボタン、物があるときだけ）（D-164, D-356） |
| 留守番 | offlineRun | D-161 |
| 日替わりの特性 | dailyTrait | D-156 |
| マップイベント | mapEvent | 地図に出るレアダンジョン・レイドボス・旅の商人・伝説の鍛冶屋（D-152・D-484） |
| レアダンジョン | rareDungeon | D-152 |
| レイドボス | raid | D-152 |
| 旅の商人 | merchant | D-152。数量限定のチケット・手鏡・ロケットも売る（D-325） |
| 伝説の鍛冶屋 | smith | D-484。マップイベントの1つ。画面では Legendary Smith。鍛冶（Forge）でグレードを上げる |
| 鍛冶 | Forge / forged | ゴールドと強化石で装備のグレードを上げること。結果は成功・大成功・失敗・大失敗（D-485）。forged は鍛冶で変わったグレードの合計（D-487） |
| 強化石 | itm_forge_stone | D-486。鍛冶1回に1個使う。画面では Forge Stone |
| クエスト | quest | daily / weekly、D-153 |
| プレイ時間報酬 | playtimeReward | D-154 |
| ログインボーナス | loginBonus | D-155 |
| フレンドボタン | friendReward | D-157。報酬は「フレンドの宝箱」（`special:friend`：フレンドといる間だけ進む5分ごと・押したときの人数分、5人まで：D-430） |
| 今週の訪問者 | weeklyVisitor | D-158 |
| 専用ギフト | exclusive | Gifts の印、D-165 |
| 宝箱の山 | chestPile / pileKey | 通常は dungeonId、特別は special:xxx、D-166 |
| 特別な宝箱 | specialChest | D-166 |
| 一括売却 | BulkSell | D-167。倉庫の Bulk Sell は戦力の線（スライドバー1本）以下の品を Sell でまとめて売る（D-303・D-504） |
| 戦力 | power / Power | 装備・冒険者・パーティの強さを1つの数字で表す目安（06章 §28）。画面の語は「戦力」「パーティ戦力」（Power・Party Power）。廃止した「戦闘力」とは呼ばない（D-500） |
| 自動売却の線 | autoSell.ratio / AutoSell.lines | 線 = 割合 × 枠ごとの平均（パーティの人が付けている装備の戦力の幾何平均。鍛冶で上げたグレードは除く：D-487）。戦力が線以下の品を売る。割合 0 は売らない（D-504） |
| 日・週の番号 | dayIndex / weekIndex | UTC 0時、週は月曜、D-168 |
| 基準のダンジョン | baseDungeon | 踏破した一番深いダンジョン。未踏破なら古い墓地（D-187）。特別な宝箱・レアダンジョン・レイド・商人・報酬のゴールドで使う |
| 報酬のゴールド | rewardGold / rewardGoldBase / goldMult | 基準のダンジョンの rewardGoldBase × 報酬ごとの係数（D-190、06章 §22） |
| 紹介の進み具合 | referralProgressCondition / referralProgressReached | 紹介の報酬を渡す条件（初転生。これまでに転生した回数の累計で数える。D-192, D-195） |
| 留守の始まり | offlineStart | max(lastSavedAt, lastAdvancedAt)（D-193） |
| チュートリアル | tutorial | 受付嬢と会話して進める最初の1周（D-372）。セーブの tutorial に章・回・済み・スキップ（D-376） |
| 見捨てられた洞窟 | tutorialCave / dng_tutorial_cave | チュートリアル専用のダンジョン。dungeonList に入れない（D-373） |
| チュートリアルの冒険 | expeditions[*].tutorial / Expedition.isTutorial | 何にも数えない冒険（D-373） |
| あとの案内 | hint | チュートリアルの後、初めての場面で1回だけ出る受付嬢の1行（D-379） |
| 割り込みの窓口 | interrupts | ポップアップ・印・矢印を通す共通の窓口。チュートリアル中は止める（D-378） |
| 受付嬢 | receptionist | 名前は Nora（D-380） |
| 大型ダンジョン | greatDungeon / gdg_* / GreatDungeon | 層ごとに潜り、層の間のキャンプで先へ進むか撤退するかを選ぶダンジョン。dungeonList に入れず greatDungeonList に置く。1つに1パーティまで（D-441） |
| 層 | layer / layerFloors | 大型ダンジョンの5フロアのまとまり。層の最後のフロアは中ボス、最後の層は最後のボス（D-441） |
| キャンプ（大型ダンジョン） | great.phase = "camp" | 層を抜けて次の層を待つ所。待てるのは greatCampMaxSeconds まで（D-443）。行き・帰りの道のキャンプ（D-344、campSeconds）とは別のもの |
| 背負い袋 | great.bag | 大型ダンジョンで得た物の入れ物。撤退すれば持ち帰り、全滅すれば失う（D-442） |
| レリック | relic / relicId | 大型ダンジョンの最後の層を初めて走破すると手に入る専用の武器。手に入れた時点で保護する（D-444） |
| 羅針盤 | LoadingPlan | 読み込み画面の1つ目。2D の羅針盤が本当の読み込みの進み具合を見せる（D-506・D-515） |
| 絵本 | BookPlan | 読み込み画面の2つ目。羅針盤のあとに始まる 3D の本（D-506・D-515） |

**使わない用語**：前衛・後衛・戦闘力・パーティ最大HP・前衛系・編成ボーナス・ダンジョン相性・ダンジョン補正・鍵付き宝箱・見た目図鑑・派遣費（D-163 で廃止）・休息ボーナス（D-280 で廃止）・ギルドレベル／ギルド経験値（D-325 で廃止）・装備スコア／凄さの数字（D-500・D-505 で戦力に置き換え）。
