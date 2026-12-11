# 12 開発の進め方

ゲーム仕様書13章「開発フェイズ計画」を、リポジトリでの作業手順に落としたもの。

## 1. フェイズ別の参照先と作業範囲

作業範囲外のファイルは変更しない（CLAUDE.md）。

| フェイズ | 参照する仕様 | 変更してよい場所 | 完了条件 |
| --- | --- | --- | --- |
| M0 基盤 | 02, 04, 08, 10 | ルートの設定、`src/core/{Rng,Types,MasterData}`、`src/data/Constants`、`tools/test`、`tools/check`、`tests/` | `lune run tools/check` が通る。壊れたマスターデータで起動が止まる |
| M1 探索コア | 06, 07, 09§2 | `src/core/{Formulas,Combat,Events,Expedition}`、`src/data/{Dungeons,Monsters,Jobs,Gifts,Modifiers,EquipmentBases,Rarities}`、`tools/sim`、`tests/` | 4ダンジョンの統計レポートが出る。Q-003/Q-004 の暫定値をレポートで提案 |
| M2 最小ループ | 03, 05（M2行）, 09§1 | `src/core/{Game,Party,Inventory,Chest,Growth,Migration}`、`src/data/{Items,LootTables,StarterSet}`、`tools/cli`、`tests/` | CLIで仮想1時間遊べる。最初の宝箱が1分以内 |
| M3 雇用・面接 | 05（M3行）, ゲーム仕様書02・07章 | `src/core/{Hiring,Appearance}`、`src/data/{Appearances,Names,Uniques}`、`tools/cli`、`tests/` | 雇用フロー全体がCLIで動く |
| M4 成長・転生・転職 | 05（M4行）, 06§8-9 | `src/core/{Rebirth,JobChange,Appearance,Growth}`、`tools/cli`、`tests/` | 転生・転職・見た目変更が仕様どおり |
| M5 ギルド・経済 | 05（M5行）, 06§10 | `src/core/{Guild,Game}`、`src/data/{GuildLevels,Expansions}`、`tools/cli`、`tools/autoplay`、`tests/` | 複数パーティ・自動再派遣・倉庫満杯時の停止・オフライン復帰 |
| M6 検証・調整 | 09§3-4 | `src/data/`（数値のみ）、`tools/autoplay`、`out/` | 企画書§14の検証項目に回答。仮の数値を決定ログで確定 |
| M7 Roblox統合 | 03, 05, 08, 11 | `src/server`、`src/client`、`src/core/{Protocol,CommandText}`（新規）、`tools/cli`（書式の解析を CommandText へ移す）、`tools/check`、`default.project.json`、`selene.toml`、`rokit.toml`、`tests/`、`docs/system/11`・`12` | Roblox 上で M2〜M5b の全コマンドがデバッグ画面から実行でき、再参加で状態が戻る（11章 §7）。`lune run tools/check` が通る |
| M7b 追加仕様（D-152〜D-168、元は提案 P-001〜P-017） | 決定ログ D-152〜D-168、Notion「追加仕様（P-001〜P-017）の影響と修正リスト」、ゲーム仕様書の改訂後の各章 | `docs/system/`、`src/core`、`src/data`、`tools/cli`、`tools/autoplay`、`tools/sim`、`tests/`、`src/server`（M7b-5。例外：M7b-2 で PlayerSessions の移行呼び出しに master を渡す1行） | 決定 D-152〜D-168 がテストつきで動く。派遣費のテストは廃止に合わせて消す（弱めるのではなく仕様の廃止）。自動プレイで暦日数の目標（ライト約70日・コア約30日・ヘビー約15日）に合う。`lune run tools/check` が通る |
| M8 UI設計・実装 | ゲーム仕様書11章、Guild UI（README・layout・icons-and-words・roblox.md）、D-218〜D-227 | `src/client`（画面・部品）、`src/core` は転生の処理の順番（D-224）だけ、`docs/system`（05章・11章）、`tests/` | 11章の画面が Roblox 上で動き、iPhone 11 と PC の大きさで押せる大きさ・文字の大きさを満たす（段階は下の「M8 の進め方」。D-227） |
| M8-FX 演出（M8 と並行。D-147） | ゲーム仕様書11章 §8、D-140〜D-146 | `src/core`（演出を選ぶ処理を新規）、`src/data`（演出の表を新規）、`src/client`（演出の再生役・確認ツール）、`tools/sim`、`tests/` | 演出の選択がテスト（信頼度どおり・確定演出が外れない・降格しない）を通る。確認ツールで全演出を再生できる。100個あたりの平均時間が上限以内。点滅が1秒3回以内 |
| MB バランス基盤（D-291〜D-296） | 決定ログ D-160・D-161・D-163・D-199〜D-205・D-279・D-280・D-291〜D-296、`docs/reports/Balance_targets_inventory.md`、04章 §13、09章 | `src/data`（目標の表 `BalanceTargets` を新規。MB-5 だけ数値も）、`src/core/MasterData`（目標の表の検証だけ）、`tools/balance`（新規）、`tools/autoplay`、`tools/sim`、`tools/check`、`docs/system`（04・09・12章）、`tests/`、`out/` | 目標の表が src/data にあり、ツールはそれだけを読む（ツールの中に目標の値を書かない）。`lune run tools/balance` の1回で、型×seed を回して目標ごとの合否と基準との差の成績表が出る。値の上書き（データを書き換えずに試す）ができる。MB-5 で D-291〜D-293 の目標に合わせ、基準を保存する。`lune run tools/check` が通る |
| MT チュートリアル（2026-12-04〜。D-372〜D-380） | 決定ログ D-372〜D-380、`docs/reports/Tutorial_plot_draft.md`（セリフ表・データ案・試算・テストの一覧）、ゲーム仕様書11章 | `src/data`（`Tutorial` を新規・`StarterSet`）、`src/core`（`Tutorial` を新規・`Game`・`Expedition`・`Events`・`Forecast`・`Party`・`Notify`・`Migration`・`Protocol`・`MasterData`）、`src/client`（受付嬢の会話・誘導・割り込みの窓口・洞窟の模型）、`src/server`（新規プレイヤーをチュートリアルから）、`docs/system`（03〜06・11・12・13章）、`tests/` | 新しいプレイヤーが受付嬢と会話して洞窟を2回まわし、古い墓地が現れて終わる。スキップ・中断からの再開ができる。見張りのテストが通る。6言語の文が出て、声のある言語は読み上げる。`lune run tools/check` が通る |
| MX 体験の設計とスコア（2026-11-27〜） | `docs/reports/MX_engagement.md`（続けたくなる仕組みと体験の時刻表）、決定ログ、ゲーム仕様書の各章 | `docs/reports`、`tools/autoplay`（出来事の記録を足すだけ。方針の行動は変えない）、`tools/balance`（体験の指標とスコア）、`src/data`（スコアの表を新規）、`src/core/MasterData`（スコアの表の検証だけ）、`tools/check`、`docs/system`（04・09・12章）、`tests/`、`out/` | 続けたくなる仕組みの表と型ごとの体験の時刻表がレポートにある。自動プレイの出来事から複数項目の体験スコアが出て、テストプレイと改善のたびに前と比べられる（履歴が残る）。スコアの項目と線は決定ログにある。`lune run tools/check` が通る |
| MR 全体バランスの再設計（2026-12-11〜。D-405〜D-414） | `docs/reports/Balance_redesign_plan.md`（期待値・今とのずれ・原因・プラン）、決定ログ D-405〜D-414、`docs/reports/MX4_trialB.md`（B案）、04・06・09章 | `src/data`、`src/core`、`src/client`（宝箱の格・特産品・レイドの段位・レアリティの見せ方など、構造の変更に伴う画面だけ）、`tools/balance`・`tools/autoplay`・`tools/sim`、`tests/`、`docs/system`、`docs/reports` | D-405 の目標（やることがなくなる日：ライト約94・コア約30・ヘビー約10日、序盤の転生の時刻、節目の間隔、装備の更新、手鏡・ロケットの残り）が成績表で合格し、Studio のテストプレイで手応えを確かめる。`lune run tools/check` が通る |

### M7 の進め方

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| M7-0 | ツール更新と require 方式の検証（D-102） | 済 |
| M7-1 | 11章・12章の詳細化（保存・通信・クライアント） | 済 |
| M7-2 | 保存：`SessionLock`（純粋）＋ DataStore の読み書き・定期保存・退出時保存 | 済（Studio で新規・復元・ロック喪失・ロック待ち・期限切れの引き継ぎを確認） |
| M7-3 | サーバー権限と通信：`Protocol`（検証・要約・差分 D-103）、Remotes、プレイヤーのセッション、定期の時間経過 | 済（Studio で全体取得・差分・検証・送りすぎの制限・帰還の通知・取りこぼしからの再同期を確認） |
| M7-4 | デバッグ画面：`CommandText` の切り出し、状態一覧と入力欄 | 済 |
| M7-5 | 確認：Studio で全コマンド・再参加・オフライン帰還、`tools/check` | 済（`docs/reports/M7_validation.md`） |

### M7b の進め方

影響と修正リスト（Notion）の行番号を「#」で示す。上から順に進め、各段階でテストを足す。

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| M7b-0 | 決定ログへの起票（D-152〜D-168）、古い決定・INDEX・提案の表の更新 | 済 |
| M7b-1 | 仕様書の改訂：ゲーム仕様書（01・02・04・05・06・08・11・13・14・15章）、企画書（§1・§11・§16.8）、`docs/system`（03・04・05・06・07・09・13） | 済（要確認22件の回答待ち：Notion「M7b-1 で出た要確認（推奨案つき）」） |
| M7b-2 | 土台：日・週の区切り（#6-1）、派遣費の廃止（#5-4）、自動売却の初期値と一括売却（#4-1〜4-5）、宝箱の山の鍵とセーブの移行（#3-1・#8-1） | 済（サーバーの移行呼び出しに master を渡す1行は、v5 のセーブを読めなくなるのを防ぐため M7b-2 で直した） |
| M7b-3 | 時間の進み方：留守中の進行と休息ボーナス（#5-1・5-2）、日替わりの特性（#5-3） | 済（途中ログインの抜け道は D-186 で解消） |
| M7b-4 | 報酬：クエスト、ログインボーナス、プレイ時間、受け取り箱、今週の訪問者、専用ギフト、特別な宝箱、マップイベント・レイド・商人（#1・#2・#3・#5-5） | 済（前半：受け取り箱・特別な宝箱・クエスト・ログインボーナス・プレイ時間、セーブ移行 v7→8。後半の担当A：今週の訪問者・専用ギフト・フレンドと紹介、移行 v8→9。後半の担当B：マップイベント・レアダンジョン・レイド・旅の商人、移行 v9→10。探索の engineVersion 4） |
| M7b-5 | Roblox 側：最後に保存した時刻と二重計算の防止、フレンドの判定、通知（#11） | 済（最後に保存した時刻・二重計算の防止・届け物・フレンドの判定・ゲーム外の通知の仕組み・紹介のきっかけ・デバッグ画面。通知の文面の登録と Studio での確認は公開前に） |
| M7b-6 | 経済の再調整：自動プレイに1日の流れと新しい入手先を入れ、暦日数の目標に合わせる（#5-6・#7・#14-1） | 済（D-203。docs/reports/M7b6_balance.md） |

### M8 の進め方（D-227）

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| M8-0 | 決め事の起票（D-227）、12_workflow と Notion 13章に段階を書く | 済 |
| M8-1 | 土台：UIScale・Roblox の帯・端末の欠け、Guild UI の色と寸法（`src/client/ui/Tokens.luau`）、部品（羊皮紙の面・ボタン4種・右上の ×・能力の行と棒・札・吹き出し・ゲームパッドの印）、画面の重ね方と × で一段閉じる仕組み、状態の受け取り | 済（Studio で PC と iPhone 11 の大きさを確認。状態の受け取りは M8-2 でメイン画面と一緒に分ける） |
| M8-2 | メイン画面：マップ（仮の絵・スクロールとカメラ）、パーティ一覧、宝箱ボタン、ゴールドとフレンド、パーティの面 | 済（Studio で出発→探索→帰還→宝箱が増えるまでを確認。Go の行き先は D-228、ピンチのしきい値は D-229 で解決） |
| M8-3 | 雇用 S-21a〜e | 済（Studio で受付→求人票→面接→引き直し→採用を PC で確認、iPhone 11 で引き直しの画面を確認。Cancel のあとの Reroll は止めている：HireRevert が要確認） |
| M8-4 | 宝箱 S-30〜S-32 | 済（Studio の PC で受け取り→All→開封→明かす→Equip→結果→Sell を確認、iPhone 11 で一覧と結果を確認。要確認：倉庫が「止まりそう」のしきい値など） |
| M8-5 | 転生 S-43a〜d と、見た目の維持を確定の後に選ぶ順番の変更（D-224。core と 05章） | 済（core の順番を D-230 で変更。Studio の PC で儀式→確認→チャージ→比較→引き直し→完了を確認、iPhone 11 で儀式を確認） |
| M8-6 | 残りの画面（パーティメニュー・派遣先・ダンジョンの詳細・冒険者・装備・倉庫・設定・クエスト・ショップの入口・マップイベント・ログイン時のまとめ・カレンダー） || 済（決定は D-231〜D-238。Studio の PC で各画面を確認。未確認：本物のログインでの S-01、レイドの時間帯、出発の面（レア・レイド）、帰還のトースト、S-44、iPhone 11 の大きさ → M8-8） |
| M8-7 | 他のプレイヤーの表示（D-151。11章 §6 の WorldChanged・Inspect） || 済（core の World・Protocol.READ_COMMANDS、サーバーの WorldChanged、マップの他人の馬車と S-14。Studio では仮の公開情報で確認。2人以上での確認と S-14 の見た目の承認 → M8-8）。→ 2026-12-04 に D-371 でソロプレイにし、ここで作ったものは全部取り除いた |
| M8-8 | 確認：Studio の端末の見本で全画面を確かめ、報告を書く | 済（`docs/reports/M8_validation.md`。iPhone 11 と PC で全画面、2人のテストで他人の馬車と S-14。初見プレイの洗い出しから D-246・D-249〜D-251 を決めて直した） |

M8 は 2026-11-25 に完了した。M8 の後へ持ち越すもの（アイコンの描き分けと仮の絵・マップイベントの場所・S-14 の見た目の承認（D-371 で S-14 ごと廃止）・要確認の項目）は報告の §7・§8 にある。M8-FX（演出）は M8 と並行のフェイズとして別に扱う。

### MB の進め方（バランス基盤。2026-11-27〜）

仕様を変えたら、すぐ同じ目標でバランスを確かめて合わせられるようにする。目標は決定ログ → `src/data` の目標の表 → ツール、の一方向にだけ流す。

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| MB-0 | 目標の棚卸し（`docs/reports/Balance_targets_inventory.md`）、決定 D-291〜D-296 の起票、このフェイズの追加 | 済 |
| MB-1 | 目標の表をマスターデータに：`src/data/BalanceTargets`（指標・決定ID・目標値・許容幅・型・判定の仕方）と MasterData の検証 | 済（探索シミュレーターのひな形にあった踏破率・所要秒の目標も表に入れた） |
| MB-2 | 測り方を今の仕様に：留守の経験値（D-280）、指南書・手鏡・ロケットの呼び名（D-255）、10倍の判定（D-292）、積み上がりの線（D-296）、先取り解放の踏破率（D-294、sim） | 済（`Ledger.TARGETS` を消し、自動プレイのレポートも目標の表を読む） |
| MB-3 | 成績表 `tools/balance`：型×seed をまとめて回す、目標ごとの合否、基準の保存と差（D-295）、値の上書き（`--set`） | 済（値を範囲で振って比べる機能は未。`--set` を変えて回す） |
| MB-4 | `tools/check` に短い確認を入れる、04・09章を今の形に直す、仕様を変えるときの手順を書く | 済（09章 §5） |
| MB-5 | 合わせ直し：D-291（暦日数）・D-292（宝箱の10倍）・D-293（配分）に合わせる数値の変更（`data:`）、基準を保存 | 済（`docs/reports/MB5_balance.md`。決めたこと D-297（試して廃止）〜D-300。残り：ヘビーのゴールドの10倍と D-294 の踏破率） |

### MX の進め方（体験の設計とスコア。2026-11-27〜）

バランス（数値が目標に合っているか）とは別に、「理論上、続けたくなるゲームになっているか」を自動プレイの出来事から点数にし、改善のたびに比べる。本当に面白いかは人のテストプレイで確かめる。

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| MX-1 | レポート：続けたくなる仕組みの表、型ごとの体験の時刻表、今の仕様の空白（`docs/reports/MX_engagement.md`）。自動プレイに出来事の記録を足す | 済（出来事の記録は `Days.run` の `opts.trace`、指標は `tools/balance/Experience.luau`） |
| MX-2 | スコアの項目と線を決める（決定ログ）。スコアの表を `src/data` に置く | 済（D-301、`src/data/ExperienceScores.luau`） |
| MX-3 | `tools/balance` に体験の指標とスコアを足し、履歴を残して前と比べる | 済（`--label` で `tools/balance/History.json`、折れ線は `out/balance/history.html`） |
| MX-4 | 改善のループ：空白を直す案 → スコア → 人のテストプレイ | |

### MR の進め方（全体バランスの再設計。2026-12-11〜）

「成長（レベル・転生）」と「装備集め」を2本の柱に分け、期間の後ろ半分を装備集めが受け持つ形に作り直す。考え方と期待値は `docs/reports/Balance_redesign_plan.md`。段階2と3は行き来する（構造を入れてから全体を一度にならし直す）。

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| MR-0 | 決めること Q1〜Q10 の決定（D-405〜D-414 を仮採用で起票）、INDEX・このフェイズの追加 | 済（2026-12-11） |
| MR-1 | 計測の常設：転生の時刻の分布、ログインごとの節目、装備の更新の回数と幅、手鏡・ロケットの残り（使う方針を自動プレイに足す）、やることがなくなる日。目標の表（BalanceTargets）と体験スコアに足す（`tools/balance/Progress.luau`・型 `player`・判定 `observe`） | 済（2026-12-11。未コミット。今の main で合格26・不合格17・警告3・観察20） |
| MR-2 | 構造の変更（数値は仮）：宝箱の数と格・天井・種類の寄せ（D-408・D-409）、レアリティとエンチャントの数（D-410）、特産品（D-411）、13〜16番目とレアリティ7・8段目（D-407）、レイドの段位（D-412）、レアダンジョンの出方と手鏡・ロケット（D-413）、拡張の条件（D-414）、転生のばらけ（D-406）。画面は Guild UI の見本を先に作る | core・データ・テストは済（2026-12-11。未コミット。設計は `docs/reports/MR2_structure_design.md`、セーブ v24）。残り：画面の見本（7・8段目の色・特産品の金の縁・レイドの段位が上がる動き）、深層の背景と地図の色替え、装備の見た目の7・8段 |
| MR-3 | 合わせ込み：経験値の曲線・職業の倍率・ダンジョンの間隔・拡張の条件を D-405 の時刻に合わせる | |
| MR-4 | 消耗品・ゴールド・倉庫・自動売却の合わせ直し | |
| MR-5 | Studio のテストプレイ（最初の2時間・2日目・後半のセーブ） | |

### MT の進め方（チュートリアル。2026-12-04〜）

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| MT-0 | プロットの叩き案、決定 D-372〜D-380 の起票、INDEX・用語集 | 済（d7404e3） |
| MT-1 | データと core：`Tutorial.luau`、初期3人、洞窟の探索（片道の固定・決まったイベント・回ごとのボスの倍率）、チュートリアルの冒険の印、出発の制限、章の進み・スキップ、通知の許可を後に、セーブの移行 v23、見張りのテスト | 済 |
| MT-2 | 画面：受付嬢の会話の見本 → 会話・誘導（D-244 ①の置き換え）・Skip・割り込みの窓口・洞窟の模型と現れ・崩れ・古い墓地の現れ。サーバーの新規プレイヤーをチュートリアルから始める | 済（`src/client/tutorial/`。Studio で通しとスキップを確認）。セリフを24行に増やし、小さい枠に顔・着せる人の行に指（D-381）。Skip は着任の章だけ、文はタイプライター風（D-382）。あとの案内5つ（D-379・D-383。記録は tutorial.hintsSeen）。Level Up! は受付嬢が話し終えてから出す（D-378。割り込みの窓口 levelUp）。洞窟の模型（Meshy、Studio の MAP Object.TutorialCave。入口は街の方向）と背景 `bg_tutorial_cave` |
| MT-3 | 6言語の文の確認、TTS の規約の確認と声の生成・登録（1本ずつ許可）、Nora の名前の確認、受付嬢の表情の絵 | 済。文は7言語・声は5言語145本（D-384、ElevenLabs eleven_v4）、日本語以外の発音は音声認識で確認。設定に声の音量とオンオフ（D-377）。名前 Nora は受付嬢の商標などと重ならないことを検索で確認。表情は4つの絵（D-385：心配を足し、体全体で表す）。**公開前の残り**：訳の自然さのネイティブ確認（特にインドネシア語）、チュートリアルを通して表情が替わるところの確認 |

### MA の進め方（計測と PDCA。2026-12-05〜。M9 の分析イベントを先に行う）

設計は `docs/reports/Analytics_design.md`（D-387〜D-389）、数字から直す値を選ぶ手引きは `docs/reports/Analytics_playbook.md`（D-390）。

| 段階 | 内容 | 状態 |
| --- | --- | --- |
| MA-0 | 調査・設計・決定（D-387〜D-389）、調整の手引き（D-390、`docs/reports/Analytics_playbook.md`） | 済 |
| MA-1 | `src/data/Analytics.luau`・`src/core/Analytics.luau`（出来事 → 記録）とテスト | 済 |
| MA-2 | `src/server/Analytics.luau`（送る）、Studio で出力を確かめる、JourneysConfig を表から出すツール | 済（Open Cloud への公開はキーができてから） |
| MA-3 | `tools/analytics`（Analytics Query API の取り込みと比べた表）、Notion の報告の形、クラウドの予定の仕事 | 途中（環境に依存しない部分は済。キー・JourneysConfig の公開・予定の仕事は本番の場所ができてから） |
| MA-4 | A/B テストの上書きの仕組み（ConfigService）と最初のテスト（1日約1,000人そろってから） | 途中（上書きの仕組みは済。最初のテストは本番で1日約1,000人そろってから） |

**開発環境での作業はここまで（2026-12-05、ユーザーの判断）**。動作の確かめは本番の場所で行う。本番で行うこと：
1. キーを作る（Creator Hub）：分析を読むだけ（universe.analytics:read）と、Configs・Experiments に書ける（universe:read・universe:write）。
2. JourneysConfig を公開する：`lune run tools/analytics -- journeys --upload --universe <id>` で下書き → 人が確かめて `--publish`。
3. 公開して1日おいてから最初の取り込み：`fetch` で、オンボーディングの FunnelName・Journeys の次元 ToNode・CustomField の値が送ったとおりかを確かめ、違えば `Queries`・`Snapshot`・`AnalyticsReport.onboardingFunnelName` を直す。
4. クラウドの予定の仕事（毎週）を作る：読むだけのキーと universe を置き、`fetch` → 週報を Notion へ。
5. 1日約1,000人そろったら最初の A/B テストを決め（決定ログ）、値を `Analytics.overrides` に足して、Creator Hub か Experiments API でテストを作る。
決まっていないこと：A/B テストの結果を読む方法（結果は Creator Hub だけ。設計書 §11）、手引き P7・P10〜P14 のしきい値、P6 の最少回数。

## 2. 1回の作業の流れ（AI）

1. `CLAUDE.md` → `00_index.md` → 該当章を読む。
2. 作業計画（触るファイル、実装する決定ID、書くテスト）を先に示す。
3. テスト → 実装 → `lune run tools/check`。
4. 報告（実装した決定ID、変更ファイル、テスト結果、Q候補）。

## 3. 仕様の変更と同期

- 仕様の変更は必ず Notion の決定ログから始める（新しい D-xxx を起票）。
- `docs/decisions/INDEX.md` は Notion の決定ログを書き写したスナップショット。決定が増えたら同期作業として更新する（`docs:` コミット）。
- システム仕様書（本書）を変えるときは、根拠の決定IDを書く。

## 4. ブランチとコミット

- `main` は常に `tools/check` が通る状態。
- 作業はフェイズ単位のブランチ（例：`m1-expedition-core`）で行い、完了条件を満たしたら `main` へマージ。
- コミットの種別は CLAUDE.md §6。
