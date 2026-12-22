# 09 テキスト版・シミュレーター・自動プレイ

すべて Lune で動く。`src/core` を呼ぶだけで、ルールは持たない。

## 1. テキスト版（tools/cli）— M2〜

人間とAIエージェントがゲームを遊ぶための入口。

```bash
lune run tools/cli -- --save out/save.json status            # 1回の実行で1コマンド
lune run tools/cli -- --save out/save.json --json go 1 dng_graveyard   # 結果をJSONで返す（AIエージェント用）
lune run tools/cli -- --save out/save.json < tools/cli/scenarios/one_hour.txt   # 標準入力から複数行
```

- 仮想時計はセーブファイルに保存される。`wait <秒>` で進めるまで時間は進まない。`days <日数>` で日単位に進める（日・週の区切りは 06章 §11、D-168）。
- ログイン・ログアウトを `logout` / `login` で表す（D-161）。`logout` で最後に保存した時刻（`lastSavedAt`）を書き、ログアウト中に進めた時間は `login` のときに留守番（`ctx.online = false` の advance）として計算する。
- `help` でコマンド一覧。

| CLIコマンド | 対応する core コマンド／処理 |
| --- | --- |
| `status` | 所持金・チケット・パーティ・探索中の状況・未開封宝箱 |
| `roster` / `show <uid>` | 冒険者一覧／詳細（実効値・装備・ギフト・成長の型） |
| `warehouse` / `items` | 倉庫／アイテム所持数 |
| `party <n> <slot> <uid\|->` | SetPartySlot |
| `equip <uid> <eq_uid>` / `unequip <uid> <slot>` | Equip / Unequip |
| `dungeons` / `hint <dng>` | ダンジョン一覧／攻略ヒント |
| `go <n> <dng>` / `repeat <n> <dng\|off>` | Dispatch / SetAutoRepeat（派遣費は廃止：D-163） |
| `watch <n>` | 探索の再生（現在位置まで、ログを文章で表示） |
| `wait <秒>` | 仮想時計を進めて advance |
| `days <日数>` | 仮想時計を日単位で進める（ツール用。D-168） |
| `logout` / `login` | ログアウト（lastSavedAt を書く）／ログイン（留守番と休息ボーナスの計算：D-161） |
| `open <山> [個数]` | OpenChests（まとめ開き：D-089。山は dungeonId か `special:<種類>`：D-166） |
| `sellweak [eq_uid...]` | BulkSell（直前の開封結果から「今の装備より弱い」を一括売却：D-167。修飾語つきも弱ければ売る：D-207。uid を書けばその装備が対象。直前の開封結果はテキスト版のセーブに覚える） |
| `inbox` / `claim` | 受け取り箱の中身／ClaimInbox（D-164） |
| `quests` | 今日・今週のクエストと進み具合（D-153） |
| `calendar` | ログインボーナスのカレンダー・今日のプレイ時間・休息ボーナスの残り（D-154, D-155, D-161） |
| `daily` | 今日・明日の日替わりの特性（D-156） |
| `event` / `eventgo <n> [時間帯]` | 今のマップイベントと予告／DispatchEvent（D-152。時間帯を省くと今の時間帯） |
| `merchant` / `buy <番号> [時間帯]` | 旅の商人の品／BuyFromMerchant（D-152。時間帯を省くと今の時間帯） |
| `friend [人数]` | ClaimFriendReward（同じサーバーの友達の数を引数で与える：D-157） |
| `visitor` | 今週の訪問者と出現率（D-158） |
| `sell <eq_uid>...` / `lock <uid>` | Sell / SetLock |
| `hire` / `candidates` / `pick <n>` / `reroll` / `choose prev\|cur` / `cancel` | Hire 系（M3） |
| `dismiss <uid>` | Dismiss（M3。名前の変更は D-324 で廃止） |
| `rebirth <uid> [keep]` / `rb-relook` / `rb-look` / `jobchange <uid> <job>` | M4（見た目の変更は転生だけ：D-324） |
| `expansions` / `expand <exp_id>` / `autosell <割合\|off>`（D-468：線の割合。off＝0） | M5 |
| `train <uid> [回数\|max]` / `trainquote <uid> <Lv>` | Train（D-076）／見積もり |
| `log` | 直近のイベントを表示 |

- 状態はコマンドごとに JSON ファイルへ保存する（中断・再開できる）。
- `--json` モードの出力：`{ "ok": true, "events": [...], "view": {...} }`。`view` はその時点の状態の要約（AIが毎回 `status` を叩かなくてよいように）。

## 2. 探索シミュレーター（tools/sim）— M1〜

```bash
lune run tools/sim -- expedition --dungeon dng_graveyard --party presets/starter --runs 10000 --seed 1
lune run tools/sim -- sweep --dungeon all --party presets/* --runs 2000
```

出力（Markdown と JSON を `out/sim/` に保存）：

- 踏破率、撤退フロアの分布、平均所要秒（中央値・90%点）
- 1探索あたりの宝箱数（ランク別）、ゴールド、経験値
- 戦闘の平均ターン数、全滅の原因（戦闘／罠）、隊列ごとの被ダメージと戦闘不能率
- ギフト発動回数

パーティのプリセットは `tools/sim/presets/*.luau`（職業・レベル・装備・ギフトを指定）。

## 3. 自動プレイヤー（tools/autoplay）— M5〜M6

決まった方針（ポリシー）でゲーム全体を長時間遊び、指標を集計する。

```bash
lune run tools/autoplay -- --hours 72 --seed 1
lune run tools/autoplay -- --days 30 --profile core --seed 1     # 1日の流れで暦日数を進める（D-161）
lune run tools/autoplay -- --days 15 --profile heavy --seed 1 --friends 1 --quiet   # 友達がいる想定・要約だけ表示
```

- `--hours N`：ずっとオンラインの想定（帰還したらすぐ操作。自動再派遣は使わない）。1時間ごとの表を出す。
- `--days N`：1日の流れ（下）。`--profile light|core|heavy|player`（省略時 core。player は人に近い型：§5）、`--friends N`（`ctx.friendCount`。省略時は `Schedule.friendCount` ＝ 0：友達はいない想定）、`--quiet`（レポートを画面に出さない）。最大の育成に届いたらそこで止める。

- **1日の流れ（D-161、D-319）**：ログイン・ログアウトをくり返し、暦日数で進み方を測る。型は次のとおり（`--profile light|core|heavy`。時刻は日本時間）。
  | 型 | ログイン | 1日のオンライン | 1日に数える留守番 | 目標（最大の育成まで） |
  | --- | --- | --- | --- | --- |
  | ライト | 1回：21:00〜15分 | 15分 | 4時間 | 約110日（D-299） |
  | コア | 2回：7:30 受け取りだけ・21:00〜60分 | 約1時間 | 8時間 | 約30日 |
  | ヘビー | 3回：7:00・12:30 受け取りだけ・19:00〜240分 | 約4時間 | 12時間 | 約15日 |
  - 受け取りだけのログインは3分：留守の報酬を受け取り、宝箱を開け、出し直して閉じる（D-319）。
  - ログアウト中は留守番（1回の留守につき4時間まで（D-472）。経験値は得ない：D-280）を core の advance（`ctx.online = false`）で計算する。休息ボーナスは D-280 で廃止。
  - 1日のログインの分け方（回数・時刻・分数）は試し方の設定として `tools/autoplay/Schedule.luau` にまとめる（ゲームの数値ではないので src/data に置かない）。D-319 より前は、ライト3回（計36分）・コア4回（計150分）・ヘビー5回（計360分）だった。
  - 目標の日数（D-291・D-299）は D-319 の前の型で決めたもの。この型で測った日数に合わせて目標を変えるか、経済を合わせ直すかは別に決める。
  - ログイン：留守の計算 → その日の最初のオンラインの advance（ログインボーナス・クエストの入れ替え）→ 自動再派遣を外す → 方針で操作。オンライン中は帰還のたびに方針で出し直す。帰還のないとき、マップイベントの始まり（商人、または空いているパーティがいてレアダンジョン・レイド）とフレンドボタンを押せる時刻にも起きて、軽く見回る。
  - ログアウト：各パーティに自動再派遣（行き先は最後に選んだ普通のダンジョン）を付け、`lastSavedAt` をログアウトの時刻にする（サーバーの保存の代わり）。
  - 新しい入手先（クエスト・ログインボーナス・プレイ時間・フレンド・マップイベント・商人）と使い道を入れ、入手先の配分（04章 §13、D-160）と照らし合わせる。
    - 方針に入れた行動：受け取り箱を受け取る／開封のあとに一括売却（D-167）／フレンドボタン（友達がいる想定のとき）／マップイベントが出ている時間帯に空いているパーティをレアダンジョン・レイドへ／商人は、誰かの今の装備より良い品を、転生の備えを除いた所持金の一定割合（`Schedule.behavior.merchantBudgetShare`）までで買う。／出ているクエストの雇用・トレーニングを、要らなくてもこなす（`Schedule.behavior.chaseQuests`。人はお題を見て動く：D-434 の計測）。
    - クエスト・ログインボーナス・プレイ時間・今週の訪問者は、ふだんの行動と advance で自然に進むので、特別な行動は入れない。
  - 周回時間（D-071、`expCycleMult`）はこの暦日数に合わせて調整し直す。オンラインの価値（ゴールドと宝箱が、留守番が動く4時間までの分で割って10倍以上：D-292）が守られているかも測る。合否は §5 の成績表で出す。
  - **最大の育成**（D-199 → D-451）：パーティ枠を最後まで拡張し、パーティに入っている全員が今の職の上限レベルに届き、転生ではもう上限が伸びない状態（`Rebirth.canRebirth` が `MAX_REBIRTH` か `JOB_LEVEL_CAP`。指南書なしで届く天井）。途中の目安（初めての転生・初めて最後の転生に届いた日など）も出す。
  - **完全な育成**（D-451）：パーティ枠を最後まで拡張し、全員が上位ジョブ（または固有職）で Lv100。届いた時刻に trace へ `{ type = "FullGrowth" }` を流す。期間の 6〜7割の目安はこちらで測る（ボットが大型ダンジョンに入るまでは届かない）。
  - 測るもの（`tools/autoplay/Days.luau`・`Ledger.luau`）：
    - 最大の育成までの暦日数。
    - 1時間あたりの価値（経験値・探索のゴールド・宝箱）のオンライン／留守番の比。オンラインはオンラインで出した探索（ログアウトの時点で出ていた探索を含む）、留守番は留守番の探索。留守の時間は「留守の全時間」と「留守番が動く4時間までの分」の2つで割る。留守番の経験値は0（D-280）なので、経験値の比は参考（D-292）。
    - 報酬の入手先の配分：ゴールド・宝箱・チケット・指南書・手鏡・ロケット（D-255）を、冒険（留守番の探索を含む：D-200）／クエスト／ログイン／プレイ時間／フレンド／マップイベント（旅の商人の数量限定の品を含む：D-325）に分け、D-160 の目標の表と並べる。ゴールドは「直接」（入手先が直接くれた分）と「宝箱込み」（宝箱の中身のゴールドと装備の売却を宝箱の入手先に足す）の2つ。普通のダンジョンの宝箱の山はオンラインと留守番の宝箱が混ざるので、中身は山に入った数の割合で按分する。
    - ゴールドの残高の推移（日ごとの収入・支出・残高。D-163）。
    - レイド（D-179）：出発した時間帯の数・討伐率・1時間帯あたりの参加パーティ数・1パーティのダメージ÷HP の分布・討伐に要ったパーティ数（到着順）。M7b-6 で追加。
    - 旅の商人（D-198）：見た品の数と平均価格・誰かの装備より良い品・そのうち予算内・買った品と額（収入に対する割合）。測るだけで方針の行動は変えない。M7b-6 で追加。
    - 1時間あたりの価値の「宝箱」は、オンラインの側にレイドの宝箱を含めて数える（D-200。レイドはオンラインでだけ出せる派遣で、宝箱は帰還ではなく受け取り箱に届く）。参考にレイドの宝箱を除いた行も出す。
    - 日ごとの要約（Markdown の表と CSV）。
  - レポートは `out/autoplay/<日時>-<型>-<方針>-seed<n>-<日数>d.md` と同じ名前の `.csv`。
- ポリシーは `tools/autoplay/Policy.luau`（方針 greedy・cautious・collector を `--policy` で選ぶ）。「次に何をするか」を状態から決める関数。
  - 例：`greedy`（行ける最も深いダンジョンへ、良い装備は即装備、不要品は売却、貯まったら拡張）、`cautious`（踏破率80%以上のダンジョンのみ）、`collector`（面接で引き直しを使い切る）。
- 指標（企画書§14 と D-049 に対応）：
  - 最初の宝箱を開けるまでの時間
  - 1時間あたりの宝箱数・ゴールド（パーティ数別）
  - 各拡張・各ダンジョン解放・初転生までの時間
  - ダンジョンごとに最適な隊列・職業構成・防具が変わるか
  - 報酬量・通貨量の急増がないか（時間あたり収入の推移）。派遣費の廃止（D-163）で後半にゴールドが積み上がらないか
  - 最大の育成までの暦日数（型ごと）、入手先ごとの報酬の割合（D-160, D-161）
- レポートは `out/autoplay/` に保存する（`--hours` は `<日時>-<方針>-seed<n>-<時間>h.md`）。
- Lune を同時に複数起動すると固まったことがある（M6、Lune 0.8.9）。並べて回すときは様子を見ながら少しずつ。

## 4. AIエージェントによるテストプレイ — M6

- AIエージェントに `--json` モードのテキスト版を遊ばせる。
- 指示：目的（例：「2時間でできるだけ強いギルドを作る」）、制約（使える仮想時間）、記録すること（判断の理由、迷った点、退屈だった点、嬉しかった瞬間）。
- 出力：`out/playtest/<日時>/` にプレイログとレポート。自動プレイヤーの数値と合わせて、M6でのバランス調整の材料にする。

## 5. バランスの成績表（tools/balance）— MB

仕様を変えたら、すぐ同じ目標でバランスを確かめて合わせるための入口。目標は `src/data/BalanceTargets.luau`（04章 §14）だけに置き、このツールはそれを読んで合否を出す。ツールの中に目標の値を書かない。

```bash
lune run tools/balance                                  # 全部（約10分。型 × seed は目標の表のとおり）
lune run tools/balance -- --only sim                    # 探索シミュレーターの目標だけ（数十秒）
lune run tools/balance -- --only autoplay --profiles core --seeds 2
lune run tools/balance -- --targets bal_days_to_done,bal_share_tickets
lune run tools/balance -- --set Constants.expCycleMult.5=4.2 --set Dungeons.dng_ruins.unlockGold=500
lune run tools/balance -- --save-baseline               # この結果を基準として保存（D-295）
lune run tools/balance -- --quick                       # 動くかだけ（tools/check が使う）
```

- しくみ：目標の表から、測る型（ライト・コア・ヘビー・人に近い型 player）と友達の数の組を集め、自動プレイ（§3 の1日の流れ、方針 greedy。player は方針 player）を seed の数だけ別のプロセスで並べて回す（`tools/balance/worker.luau`。並べる数は `Settings.parallel`）。待つ間に探索シミュレーター（段階のパーティ `tools/sim/Stages.luau`）を回す。
- 日数：やることがなくなる日の目標（D-405 ①）× `Settings.daysCapFactor`（1.5）＋ `Settings.upgradeQuietWindowDays`（7。装備の更新が静かになったと分かるまで）まで回し、届かなければ「未到達」で不合格。人に近い型は `Settings.daysByProfile` の1日（23時間）。
- 最大の育成に届いても止めずに回す（`Days.run` の `opts.continueAfterMaxGrowth`。D-405 ②）。今までの指標（入手先の配分・1日あたりの数・オンライン÷留守番・ゴールドの積み上がり・体験スコアなど）は、今までどおり最大の育成に届いた時点までで測る（`Days.run` の戻り値の ledger・time・stats・dayRows はその時点のもの。最後まで回した分は `full`）。
- 判定（04章 §14 の `judge`）：`near`（平均が目標の幅に入る）・`atLeast`・`atMost`・`share`（書いた列ごとに ±ポイント）・`baseline`（合否を置かず、基準から `Settings.baselineWarnRel` 以上ずれたら警告：D-295）・`observe`（合否を置かず、値を並べるだけ。線が未定のもの：D-405 ⑤）。seed の平均で判定し、最小〜最大を並べる（D-291）。
- 指標の計算：自動プレイは `tools/balance/Metrics.luau`、探索シミュレーターは `tools/balance/SimMetrics.luau`。目標の表に新しい `metric` を足したら、ここに計算を足す（足さないとテストが落ちる：`tests/Balance.spec.luau`）。
- 値の上書き（`--set パス=値`）：`src/data` を書き換えずに、読み込んだデータの値だけを変えて試す。配列の中は id で探す（`Dungeons.dng_ruins.unlockGold`）、番号でも指せる（`Constants.expCycleMult.5`）。無いパスはエラー。上書きは自動プレイの各プロセスにも渡す。
- 基準（D-295）：`tools/balance/Baseline.json`。`--save-baseline` で、その回に回した目標の値だけを置き換える（上書き・`--quick` のときは保存しない）。成績表のすべての行に「基準との差」を出す。
- 出力：`out/balance/<日時>.md`（成績表）と `.json`（平均・最小・最大）、`out/balance/<日時>/`（各回の指標）。

### バランスの実験室（tools/balance/lab.py）— 運用中の確認の入口

数値・ダンジョン・装備・職・上限レベルを変えたら、ふだんはこれを回す。計測は worker（上と同じ自動プレイ。本物の `src/core` を動かす）が行い、Python（標準ライブラリだけ）は回し方・使い回し・比較・画面を受け持つ。計算式を Python に写さない。

```bash
python tools/balance/lab.py run --preset start            # 序盤だけ（約30秒）
python tools/balance/lab.py run --preset quick            # 序盤＋コア
python tools/balance/lab.py run --name 現行               # ふだんの確認（standard：4つの型 × 3 seed）
python tools/balance/lab.py run --name 案1 --set Constants.hireCost=200 --vs 現行   # 変えて比べる
python tools/balance/lab.py run --preset full             # 区切り（5 seed・友達あり・大型ダンジョンと転職もするボット）
python tools/balance/lab.py compare 現行 案1              # 保存した実行を並べる（回さない。3つまで）
python tools/balance/lab.py list / stop                   # 一覧／止める
```

- 出るもの（画面 `out/lab/report.html`）：総プレイ時間、ダンジョンの初回踏破などの節目までの時間（遊んだ時間の累計と暦の日数）、ゴールドの入りと使い道、消費アイテムの入り・使う数・余り、決めてある目標の合否。2つ以上並べると差も出し、標準誤差を合わせた幅の2倍以内は「揺れの範囲」とする。
- 供給と消費（`tools/autoplay/Flow.luau`）：コマンドと advance の前後の持ち数の差を、理由（コマンドの名前）ごとに数える。新しいコマンド・種類のアイテムも直さずに数える。節目（`tools/balance/Record.luau`）はマスターデータから名前を引くので、足したダンジョン・拡張・上限レベルもそのまま出る。
- 足したものを**ボットが使うか**は別の話。新しい行動が要る仕組みは `tools/autoplay/Policy.luau` に足す。`+great`（例：`--scenarios heavy+great`）は、大型ダンジョン（見込みが Safe・Fair なら進む。1日30分まで・同時に1パーティ）と指南書での転職もする。目標の合否には使わない（D-451：目標は指南書なしで決めてある）。
- PC の負担：優先度は「低」（ほかのアプリがいつも先）。並べる数は、PC を使っている間は CPU の6分の1、3分さわらなければ半分（`--mode gentle`／`fast` で固定）。空きメモリが 4GB を切ったら新しく始めない。止めても済んだ分は残り、同じ命令で続きから回せる。
- 使い回し：core・data・自動プレイのコードと値の上書きが同じ計測は、前の結果を使う（`out/lab/cache/`）。目標や音・画像・訳だけの変更では回し直さない。
- 基準の保存・体験スコア・履歴は、今までどおり `lune run tools/balance`。

### 進み方の計測（MR-1。D-405）

`tools/balance/Progress.luau` が出来事の記録（`opts.trace`）を最大の育成の後も含めて最後まで集め、次を出す。測り方の設定（窓の日数・区切りの分など）は `tools/balance/Settings.luau`。

- **人に近い型（player）**：1日目に23時間続けて遊ぶ（`Schedule.profiles.player`）。方針 player（`Policy.luau`）は、行き先を一番新しい未踏破（見込みが絶望でなければ。なければ踏破した一番深い所）にし、転生の引き直しとトレーニングをしない。ほかは greedy と同じ。序盤の時刻（D-405 ③）と序盤の節目の間隔（④）はこの型のオンライン時間で測る。
- **時刻の単位**：オンライン時間（遊んだ時間の累計。留守の間は進まない）、暦日（Schedule の時計の何日目か）、経過日数（最初のログインからの日数。最大の育成までの暦日数と同じ数え方）。
- **転生の時刻の分布**（③・⑦）：k 回目ごとの先頭・中央値・先頭と5人目の差・届いた人数・先頭の暦日（`rebirthSpread`、観察）。人に近い型の1〜3回目の先頭（`rebirth1〜3LeadOnlineH`）、1日目に3回目に届いた人数（`day1ThirdRebirthCount`）。
- **節目**（④）：分け方は体験スコアと同じ（ダンジョンの解放・転生（1人ずつ）・ユニークの加入・転職・パーティ枠とトレーニング場の拡張・初めてのレアリティ。留守の間のものは次のログインの時刻）。最初の30分・30分〜2時間（オンライン）の数と、区間の端を含めた節目のない一番長い間。オンライン2時間より後に始まった「遊ぶログイン」（受け取りだけのログインを除く：`Settings.playLoginMinMinutes`）の節目の数の平均・最多・節目のある割合（`milestoneDensity`、観察）。
- **装備の更新**（⑤）：方針が装備を付け替えたうち、同じ枠の前の装備より点（`Policy.itemScore`）が高いもの。空いた枠に付けたものは数えない（`Policy` の exec が付け替えの前後の点を出来事に付ける）。1回の遊びあたりの回数・更新のある遊びの割合・幅の中央値・×1.1以上と×1.3以上の割合（`upgradesPerLogin`）、日ごとの推移（`upgradesByDay`）。
- **やることがなくなる日**（①）：最後のダンジョン（マスターデータのダンジョンの並びの最後）の初回踏破と、「×1.1以上の装備の更新が1日1回を下回り続ける最初の日」（7日の移動平均が1回未満のまま最後まで続く最初の日。数える更新は前の装備の点の `Settings.upgradeQuietMinRatio`（1.1）倍以上だけ：D-418。小さな更新は強くなった実感がない）の遅い方（`daysToDone`）。エンドの最後の目標（16番目の走破：D-407）ができたら、並びの最後がそれになるのでそのまま効く。最大の育成の日 ÷ この日（②：6〜7割の目安）。
- **手鏡・ロケット**（⑥）：自動プレイは転生のうち `Schedule.behavior.faceItemShare`（1 ＝ 毎回）の割合で顔の道具を使いたいと考え、ロケットがあれば顔を残し、なければ手鏡で1回引き直し、どちらもなければ不足と数える（ユニークは数えない）。日ごとの入手・使用・不足・残り（`faceItemsByDay`）、初めて足りなくなる暦日、2日目以降（やることがなくなる日まで）の入手 ÷ 転生の回数。顔の道具を使うと core の乱数の進み方が変わるので、ほかの指標も seed ごとに少し動く。

### 体験スコアと履歴（MX。D-301）

- 成績表は、バランスの目標と一緒に体験スコア（04章 §15）も出す。型ごとの自動プレイ（友達なし）に出来事の記録（`Days.run` の `opts.trace`）を付け、`tools/balance/Experience.luau` が指標を出し、`Score.luau` が点数にする。
- 出来事の分け方（節目・ごほうび・新しさ）は docs/reports/MX_engagement.md の冒頭。留守の間の出来事は次のログインで見た時刻に数える。
- `--label "名前"` を付けると、点数とバランスの合格／不合格を `tools/balance/History.json` に残す（`--quick` のときは残さない）。成績表の体験スコアの表には、履歴の最後との差が出る。
- 回すたびに `out/balance/history.html` を作り直す。型ごとに分類と総合の折れ線と、回ごとの一覧。
- `--no-experience` で体験スコアを回さない。`--only sim` のときも回さない。

### 揺れの扱い

- 自動プレイの方針は、同じ点数の品や人を選ぶとき uid の順で決める（表の読み出し順に任せない）。core は操作のたびに状態を複製するので、読み出し順は操作の数で変わる。並び順に任せると、仕様に関係のない変更（操作が1つ増えるなど）で結果が大きく変わっていた（2026-11-27 に修正。読み出し順を毎回入れ替えても同じ結果になることを確かめた）。
- それでも seed による差は残る。成績表の `.json` には指標ごとに seed の順の値（`values`）と標準誤差（`se`）を残す。
- 基準との差・履歴の最後との差は、2つの標準誤差を合わせた幅の2倍以内なら「揺れの範囲」（体験スコアでは「≒」）と出し、変化とみなさない。基準の警告（D-295）もこの範囲では出さない。
- 揺れの大きい項目（例：ライトのゴールドの積み上がりは seed で 1.6〜6.0 日分）は、5 seed では合否が入れ替わりうる。seed を増やすときは D-291 を変える。

### 改善のループ（MX-4）

1. 体験スコアの弱い分類を選び、直す案を出す（決定ログに入れる）。
2. 数値だけなら `--set` で試す。仕組みを足すなら実装する。
3. `lune run tools/balance -- --label "案の名前"` で、体験スコアとバランスの成績を同時に見る（体験を上げてバランスを崩していないか）。
4. 区切りで人のテストプレイをして、点数の上下と感想が合っているかを確かめる。合わなければ指標や線（D-301）を直す。

### 仕様を変えるときの手順

1. 決定ログに決定を足す（目標が変わるなら、その値も決定に書く）。
2. 目標が変わるなら `src/data/BalanceTargets.luau` を直す。新しい指標なら `Metrics.luau`／`SimMetrics.luau` に計算を足す。
3. 仕様を実装する（自動プレイの方針に新しい行動が要るなら `tools/autoplay/Policy.luau` も）。
4. `lune run tools/balance` を回し、不合格と警告を見る。
5. 数値を合わせるときは、まず `--set` で試し、良い値を `src/data` に入れる（`data:` コミットに、成績表の前後を書く）。
6. 合ったら `--save-baseline` で基準を保存し、一緒にコミットする。

## 6. 計測のツール（tools/analytics）— MA

- `lune run tools/analytics -- journeys`：計測の表（`src/data/Analytics.luau` の journeys）から Journeys の設定（JourneysConfig）を作り、`out/analytics/JourneysConfig.json` に書く。
- `--upload --universe <universeId>`：Open Cloud の下書きを置き換える。`--publish` で公開まで。キーは環境変数 `ROBLOX_CONFIG_KEY`（universe:write）。公開は人が確かめてから行う。
- `fetch --universe <id> --start YYYY-MM-DD --end YYYY-MM-DD [--prev <要約.json>]`：Analytics Query API から1週間分を取り（`Queries.luau` の約85件、1分に30回まで。答えを待つ時間を除いて3分ほど）、`out/analytics/<end>-raw.json`（答え）・`<end>.json`（次の週と比べる要約）・`<end>.md`（Notion に貼る報告）を書く。キーは環境変数 `ROBLOX_ANALYTICS_KEY`（universe.analytics:read）。
- `report --raw <答え.json> --start … --end … [--prev …]`：取り込んだ答えから報告だけを作り直す。
- `sample`：見本の答え（`Sample.luau`、資料の形）で報告を作る（`out/analytics/sample.md`）。報告の形を確かめる用。
- 問い合わせは送る前に `ApiSpec`（Roblox の資料から抜き出した、指標ごとの粒度・分けられる次元・絞り込み専用の次元）で確かめる。継続率は「初めて遊んだ日」の数字なので、戻ったかが決まっている日まで窓を前へずらす。
- 報告の先頭（§0）は目標までの道：いまの段・KPI の判定・ほかのゲームとの比べ・目標に要る DAU と ARPDAU（`Goal`・`Kpi`。`docs/reports/KPI_design.md`）。
- 中身：`Snapshot`（答え → 次元つきの系列）→ `Indicators`（手引きの指標）→ `Rules`（`src/data/AnalyticsReport.luau` の P1〜P15 で判定）→ `Report`（Markdown）。答えの形・指標の名前に関わるのは `Queries` と `Snapshot` だけ。
- 場所（universe）とキーは外から渡すので、テスト環境と本番で同じツールを使う。本物の場所ではまだ試していない（最初の取り込みで、オンボーディングの FunnelName・割合の単位・CustomField の値を確かめる）。
