# 計測と PDCA の設計（v0.2・2026-12-05）

プレイヤーの行動を Roblox の計測に送り、離れた所・直す所を調べ、AI が定期的に PDCA を回せるようにする。
フェイズ計画では M9 の「分析イベント」にあたる。決定：D-387（計測の作りと送るもの）・D-388（AI の PDCA）・D-389（A/B テスト）・D-390（調整の手引き：`Analytics_playbook.md`）。
v0.2：Q-A〜Q-E をユーザーが決めた（報告は Notion だけ、予定の仕事はクラウド、A/B はゲームの数値も含める、一覧は叩き案のまま）。

調査の元（2026-12-05 時点）：Journey events・Journeys configs・Experiments・Analytics Query API・Event types・Custom events の公式資料、
DevForum の Journeys の発表（2026-11-03）と新しい Open Cloud API の発表（2026-08-24）。

---

## 1. 答えたい問い

| # | 問い | 見る数字 |
| --- | --- | --- |
| Q1 | 新しい人はチュートリアルのどこで離れるか | オンボーディングのファネルの段ごとの離脱率 |
| Q2 | チュートリアルのあと、最初の1日に何をして、どこで止まるか | Journeys「最初の1日」の流れ図・いちばん大きい離脱 |
| Q3 | 毎日戻ってくるか | D1・D7 の継続率、1日の人数（Roblox の標準の数字） |
| Q4 | 1回の遊びで何をしているか | Journeys「1回の遊び」、遊んだ時間 |
| Q5 | どのダンジョンで詰まるか | 進行のイベント（ダンジョンごとの踏破・撤退） |
| Q6 | ゴールドはどこから入り、どこへ出るか、足りているか | 経済のイベント |
| Q7 | 雇う・転生など大事な流れを、途中でやめていないか | 流れごとのファネル |
| Q8 | 直した案は本当に良くなったか | A/B テスト（D1・遊んだ時間・ファネルの通過率） |

## 2. 全体の作り

```
core（純粋な関数）                       サーバー                         Roblox
コマンド → 出来事（Dispatched など） → src/core/Analytics.fromEvents → src/server/Analytics → AnalyticsService
                                         （計測の記録の一覧を返す）       （記録を送るだけ）
                                         名前・段の表は src/data/Analytics.luau
                                                                                    ↓ 1日1回まとめる
AI（毎週の予定の仕事） ← tools/analytics（Analytics Query API で取る）← Roblox の分析
   → 報告（差・離脱・仮説） → 人が決める → A/B テスト（Experiments API）／直す → 決定ログ
```

- **変換は core に置く**（`src/core/Analytics.luau`）。出来事と、コマンドの前後の状態から「送る記録の一覧」を返すだけの関数にする。
  Roblox API を使わないので、Lune でテストできる（イベント名の上限・項目の値の数もテストで見張る）。
- **送るのはサーバーだけ**（`src/server/Analytics.luau`）。`PlayerSessions` がコマンドを実行したあと、出来事を core に渡し、返った記録を `AnalyticsService` に送る。
  Studio のテストでは Roblox が受け取らないので、Studio では出力に記録を書く（作った記録を目で確かめる用）。
- **名前と段の表はマスターデータ**（`src/data/Analytics.luau`）。ファネルの段・Journeys の段と分かれ道・独自のイベント名・項目の値の候補を置く。
  Journeys の設定（JourneysConfig）は、この表から作って Open Cloud で出す（手で Creator Hub に打たない。表とずれない）。

## 3. 送るもの

### 3.1 オンボーディングのファネル（1本。A/B テストの成果に使える）

`LogOnboardingFunnelStepEvent`。チュートリアルの章（D-372）をそのまま段にする。

| 段 | 名前 | きっかけ |
| --- | --- | --- |
| 1 | Arrived | 着任（章0の始め。新規プレイヤー） |
| 2 | CaveAppeared | 章1：洞窟が現れて3人を送った |
| 3 | FirstReturn | 章3：撤退して帰った |
| 4 | FirstChestOpened | 章3：宝箱を開けた |
| 5 | FirstEquip | 章4：確定の装備を着せた |
| 6 | FirstHire | 章5：1人目を雇った |
| 7 | SecondDispatch | 章6：4人で再挑戦に送った |
| 8 | CaveCleared | 章8：踏破して古い墓地が現れた |
| 9 | TutorialDone | 章9：Quests で終えた（最後までやった人だけ） |
| 10 | FirstOwnDispatch | 最後までやった人が、初めて自分で送り出した |

- Skip した人は、独自のイベント `TutorialSkipped`（どの章で）を送り、段 9・10 は送らない。Roblox は後の段が来ると前の段も済んだと数えるため、送ると途中の段の人数が水増しされる（2026-12-29 に直した。それより前の数とは比べない）。

### 3.2 流れのファネル（上限10本のうち、オンボーディングを入れて9本）

`LogFunnelStepEvent`。同じ人が何度も通るので、回ごとに `funnelSessionId` を付ける。

| ファネル | 段 |
| --- | --- |
| Hire | 1 HireStart → 2 CandidatesShown（引き直し含む）→ 3 Picked → 4 Hired（Cancel は Hired に届かない） |
| Rebirth | 1 RebirthStart → 2 AppearanceChosen → 3 Reborn |
| Merchant | 1 MerchantVisited（商人へ送った）→ 2 MerchantBought |
| ChestOpen | 1 ChestsOpened → 2 Equipped（その開封の品を誰かに着せた） |
| Purchase | 1 Viewed → 2 Prompted → 3 Bought（Robux の入口） |
| Entry | 1 Arrived（新しい人が入った）→ 2 MapReached（読み込み画面が終わった）。1人1回 |
| AfterTutorial | 1 Ended → 2 OwnDispatch → 3 Returned → 4 ChestOpened → 5 SentAgain。1人1回 |
| Stay | 1 Ended → 2 Min5 → 3 Min10（入ってからの分。チュートリアルが終わった回だけ）。1人1回 |

- AfterTutorial と Stay は、最初の段の項目 CustomField01（how＝done か skip）で、最後までやった人と Skip した人を分ける（ファネルの絞り込みは最初の段の値で効く）。
- 前の段が済むまで次の段は送らない（AfterTutorial）。どちらもせずに抜けた人＝Arrived − Ended の合計。
- Stay は、最後までやった人のほうが終えるまでの分だけ高く出る。公平な比べは、終わったあとから数える AfterTutorial で見る。

### 3.3 Journeys（分かれ道のある流れ。A/B テストの成果にはまだ使えない）

`LogJourneyEvent`。段は10まで、1つの段に分かれ道は10まで。

**J1 FirstDay（最初の1日。1人1回なので回の ID なし）**

| 段 | 分かれ道（どれかに届いたら次の段） |
| --- | --- |
| 1 | TutorialDone ／ TutorialSkipped |
| 2 | OwnDispatch ／ OpenedChests ／ Hired ／ Equipped（チュートリアルのあと、最初にしたこと） |
| 3 | Cleared ／ Retreated（自分で送った最初の結果） |
| 4 | NewDungeon ／ Expanded ／ QuestClaimed |
| 5 | SecondParty（2つ目のパーティ） ／ AutoRepeatOn |
| 6 | LevelCap（上限に届いた） |
| 7 | Reborn |

**J2 Session（1回の遊び。遊ぶたびに回の ID）**

| 段 | 分かれ道 |
| --- | --- |
| 1 | Joined |
| 2 | ClaimedLogin ／ ClaimedPlaytime ／ ClaimedHaul（留守中の持ち帰り） |
| 3 | Dispatched ／ OpenedChests ／ Hired |
| 4 | EventJoined（商人・レイド・レアダンジョン）／ Rebirth |

### 3.4 進行のイベント（ダンジョンごと）

`LogProgressionStartEvent` / `LogProgressionCompleteEvent` / `LogProgressionFailEvent`。
道の名前は `Dungeon`、段はダンジョンの順番（1〜）。出発で Start、踏破で Complete、撤退で Fail。
→ ダンジョンごとの撤退率と、どこで詰まるかが見える（Q5）。

### 3.5 経済のイベント（ゴールド）

`LogEconomyEvent`。コマンドの前後で所持金が変わったら、入り（Source）か出（Sink）を1つ送る。
取引の種類はコマンドから決める（売却・持ち帰り＝Gameplay、ログイン・プレイ時間＝TimedReward、商人・拡張・雇う・転生・転職・訓練＝Shop など）。
品の名前（itemSku）にはコマンド名を入れる（例 `Sell`・`BuyExpansion`）。

### 3.6 独自のイベント（名前は100個まで。今は19個：下の12個＋調整の手引き §4 の7個）

項目は3つまで。項目の値の種類は全部で8,000まで（超えると Other にまとまる）なので、ID・数をそのまま入れず、決まった候補に丸める。

| イベント | 項目1 | 項目2 | 項目3 |
| --- | --- | --- | --- |
| TutorialSkipped | 章 | — | — |
| RiskyDispatch | 目安（Hard／Hopeless） | ダンジョン | — |
| Retreated | ダンジョン | 着いた階の帯（1-3／4-6…） | — |
| DungeonResult（D-391） | ダンジョン | 結果（clear／retreat） | — （値＝1回の処理の中の回数） |
| HintShown | 案内の ID | — | — |
| WarehouseFull | — | — | — |
| AutoRepeatStopped | 止まった理由 | — | — |
| SettingsChanged | 項目（voice・music…） | 値の帯 | — |
| NotifyPrompt | きっかけ | 結果 | — |
| RaidJoined | — | — | — |
| RareDungeonEntered | — | — | — |
| JobChanged | 前の職業 | 次の職業 | — |
| Dismissed | 解雇したあとの人数の帯（MA-1 で変更：解雇した人の Lv はもう残っていない） | — | — |

**調整の手引きで足すもの**（`docs/reports/Analytics_playbook.md` §4）：SessionEnded（抜けたときの遊んだ分・進み・状態）、オンボーディングの段に「入ってからの秒の帯」、QuestCompleted、PlaytimeClaimed、LoginClaimed、HaulClaimed、Blocked（押せない理由）、LevelCapReached。

**MA-1 で決めたこと**（`src/data/Analytics.luau`）：HaulClaimed の項目は「たまった帰還の回数の帯」（`runs`。持ち帰りに離れていた時間は残っていない）。Blocked は端末でしか分からないので、端末から知らせる（`Track` の RemoteEvent）。値は `clientValues` の候補だけ受け取る。RiskyDispatch は MA-2 でサーバーの判定に変えた（自分で送り出すコマンドの直前に、サーバーが目安 `Game.query.forecast` を出し、`riskyForecasts` の段なら送る。端末の値を信じなくてよい）。1人1回の記録はセーブの `analytics.once` に印を付ける（版は上げない。03章）。

## 4. AI の PDCA

| 段 | 中身 | だれが |
| --- | --- | --- |
| Check | 毎週1回、`tools/analytics` で Analytics Query API から取り、`out/analytics/<日付>.json` に残す。前の週と比べた表を作る | AI（予定の仕事） |
| Check | 報告：大きく変わった数字、オンボーディングと FirstDay のいちばん大きい離脱、詰まるダンジョン、ゴールドの入りと出の差 | AI |
| Plan | 仮説を3つまで。調整の手引き（`Analytics_playbook.md`）の §3 の番号（P1〜）で、直す値・直しやすさ（A／B／C）・動くはずの数字を書く。手引きにない形は「新しい形」として出す | AI が案、人が選ぶ |
| Do | 値で試せるものは A/B テスト（ConfigService＋Experiments API）、作り直しは決定ログ → 実装 | 人の許可のあと AI |
| Act | 14日以上たったら結果を読み、勝った案を決める（Make decision）か戻す。決定ログに残す | AI が案、人が決める |

- 報告の置き場：Notion のページだけ（Q-A で決定）。取り込んだ数字は `out/analytics/` に残す（git には入れない。前の週との比べはここから作る）。
- AI が勝手にしないこと：A/B テストを始める・決める、ゲームを公開する、設定を出す。どれも人の許可をとる。
- 予定の仕事：クラウドで回す（Q-B で決定）。クラウドに置くのは分析を読むだけのキーにし、書けるキーは置かない。クラウドの予定の仕事は前の週の数字を持たないので、取り込んだ数字の要約を Notion の報告に残し、次の週はそれと比べる。

## 5. A/B テスト

- 試す値は `src/data` の値を基本にし、サーバーが `ConfigService:GetConfigForPlayerAsync` の値で人ごとに上書きする。
  上書きできる値の一覧（キーと型と範囲）は `src/data/Analytics.luau` に置き、一覧にない値は上書きしない（CLAUDE.md の「数値は src/data」を守る）。
- 上書きした値は core に ctx で渡す（core から ConfigService を呼ばない）。
- 上書きできる値には、ゲームの数値（確率・強さ・報酬の量など）も含める（Q-C で決定）。ただし次を守る：
  - セーブの形（項目・ID）は変えない。値の結果（所持金・装備など）はそのままセーブに残る。テストをやめても戻さない
  - 上書きできる値の一覧に、範囲（最小・最大）を書き、範囲の外の値は使わずに基本の値にする
  - ゲームの数値を変えるテストは、始める前に成績表（tools/balance）でその値の影響を確かめる
- 成果の数字：標準（D1・D7・遊んだ時間・ARPU など）＋独自3つまで（オンボーディングのファネルの通過・独自のイベント・経済）。Journeys はまだ使えない。
- 最初の候補：チュートリアルの違う案（例：セリフの数、最初の宝箱の確定の中身）。
- 1日に遊ぶ人が1,000人を下回ると結果が出にくい。公開してすぐは、ファネルと Journeys で「どこで離れるか」を見ることに集中する。

## 6. API キー

| キー | 権限 | 使う所 |
| --- | --- | --- |
| 読むだけ | `universe-analytics` の `universe.analytics:read` | 毎週の取り込み（予定の仕事） |
| 書ける | Configs（JourneysConfig・InExperienceConfig）の `universe:read`・`universe:write`、Experiments | Journeys の設定を出す、A/B テストを作る（人の許可のあと） |

今の `ROBLOX_API_KEY` は Assets 用。キーの作成と権限の付け替えは、Creator Hub でユーザーが行う。

## 7. 公開する前の確かめ方

- core の変換を Lune でテストする：出来事 → 記録の一覧、名前の上限、項目の値の数、ファネルの段の順番。
- Studio では送らずに出力に書き、チュートリアルを通して段が順に出るかを見る。
- 自動プレイ（tools/balance）にも同じ変換を通し、1人あたり1日に何件送るかを数える（送りすぎの見張り）。

## 8. 決めたこと（2026-12-05）

| Q | 決定 |
| --- | --- |
| Q-A 報告の置き場 | Notion のページだけ |
| Q-B 予定の仕事 | クラウド（分析を読むだけのキー） |
| Q-C A/B で変えてよい値 | ゲームの数値も含める（範囲つきの一覧に載せた値だけ・セーブの形は変えない） |
| Q-D 独自のイベント・Journeys | 叩き案（3.3・3.6）のとおりで始め、データを見て直す |
| Q-E 進行のイベント | 普通のダンジョンだけ（レアダンジョン・レイドは数えない） |

## 9. 作る順番

1. この設計を決定ログに起こす（D-387〜）
2. `src/data/Analytics.luau` と `src/core/Analytics.luau`（変換）とテスト
3. `src/server/Analytics.luau`（送る）と Studio での出力の確かめ
4. JourneysConfig を表から作って出すツール
5. `tools/analytics`（取り込みと比べた表）と毎週の報告の形
6. 予定の仕事に載せる
7. 遊ぶ人がそろってから A/B テストの上書きの仕組みと最初のテスト

## 10. MA-3 で分かったこと・決めたこと（2026-12-05）

- **環境に依存しない部分だけ作った**（ユーザーの判断：テスト環境と本番を分けるので、キー・JourneysConfig の公開・クラウドの予定の仕事は本番の場所ができてから。ソフトローンチの1〜2週間前）。取り込み・指標・判定・報告は `tools/analytics`（09章 §6）、判定の表は `src/data/AnalyticsReport.luau`（04章 §17）。見本の答えで報告まで通るのを確かめた。
- **進行のイベント（LogProgression…）は Analytics Query API の指標にない**（資料の指標の一覧にない）。ダンジョンごとの撤退率（手引き P6）は API で取れないので、独自のイベント DungeonResult を足した（D-391。ダンジョン・結果ごとに1回の処理でまとめ、値に回数。週報は CustomEventSumValue で撤退率を出し、P6 を自動で判定する）。最初の自分の冒険の撤退（P5）は Journeys FirstDay の Cleared・Retreated で出す。
- 手引きにしきい値の数がない P7・P10〜P14 は判定せず、数字を並べる（数を決めたら `AnalyticsReport.rules` を auto にする）。
- デイリーの達成率は「デイリーの達成の数 ÷（1日の人数の延べ × 1日のお題の数）」とした。
- P2 は締め（TutorialDone）に届いた人の「入ってからの秒」の中央の帯で見る。そのためオンボーディングの秒の帯に 600・900 を足した（それまでは 300+ が最後で、想定の2倍を見分けられなかった）。
- 資料に書いていないので最初の取り込みで確かめること：オンボーディングのファネルの FunnelName、Journeys の分かれ道の次元（ToNode）、CustomField の値が送った文字のまま返るか、待ちの間隔。

## 11. MA-4 で分かったこと・決めたこと（2026-12-05）

- **上書きの仕組みだけ作った**（最初のテストは本番の場所で1日約1,000人そろってから）。サーバーが参加時に ConfigService から一覧のキーを読み、その人のマスターデータを作り直して ctx で core に渡す。端末にも同じ値を送り、表示の計算を合わせる（11章 §11）。一覧は空。
- **GetValue を呼んだ時点で割り当てが決まる**（Roblox の仕様）。参加時に一覧の全部のキーを読むので、そのキーの場面まで進まない人も割り当てられる。チュートリアルのテストには合うが、中盤の値のテストでは結果が薄まる。必要になったら「場面に入ったときに読む」形に変える。
- **A/B テストの結果は Open Cloud の API で読めない**（作成・開始・終了・診断の API はあるが、結果は Creator Hub だけ）。独自の成果の数字（3つまで）も Creator Hub でしか決められない。§4 の Act（「AI が結果を読む」）は、人が Creator Hub の結果を貼るか、AI が Analytics Query API で同じ期間の数字を比べる形になる（要確認）。
- テストの長さは 14〜60日（1日単位）、案は対照1つと2つまで、同じキーで同時に動かせるテストは1つ。
