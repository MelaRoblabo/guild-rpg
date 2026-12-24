# 宝箱の演出バッジ 準備（2026-12-24）

最大の開封演出8種（別の世界）を見た人に、Roblox バッジを付ける案。**準備だけ**で、バッジの作成・アップロード・コードの変更はしていない。
演出の決まりは [06章 §25d](../system/06_formulas.md)、設計は [ChestFx_max8_design.md](ChestFx_max8_design.md) §6b。

## 1. 先に決めること

| # | 決めること | 案（おすすめ） | ほかの選び方 |
|---|---|---|---|
| 1 | 飛ばした人にも付けるか | **付ける**。必ず見せる回は1回だけなので、うっかりの長押しで逃さない | 最後まで見た人だけ（記録を1つ足す。§3.2） |
| 2 | 9個目「8種すべて」 | **付ける**。竜の巣・魔界の門まで進む人の目標になる | 付けない（8個だけ） |
| 3 | 名前と説明（§4） | 案のとおり | 名前だけ直す・説明にダンジョン名を出さない |
| 4 | アイコン（§5） | 案のとおり | 番号で作り直しを指定する |
| 5 | 作る時期 | **演出を出す更新に合わせて、その分だけ公開する** | 8個を最初から見せて予告にする |
| 6 | 開発版のバッジ | **できている演出の2個だけ**（大草原・世界樹。動作の確認用） | 開発版にも全部作る |

費用は、1日5個までに分ければ **0 Robux**。

## 2. Roblox の決まり（2026-12-24 に公式文書で確認）

| 項目 | 決まり | 出典 |
|---|---|---|
| 作る費用 | 体験ごとに、24時間（GMT）で5個まで無料。6個目からは1個100 Robux。日付が変わるのは日本時間の朝9時 | [A] |
| 1つの体験で持てる数 | 上限の記載は見つからなかった。9個なら、無料枠のほかに気にする決まりはない | [A] |
| 名前・説明の長さ | 名前50字、説明1000字まで | [B] |
| アイコン | 512×512。丸く切り抜かれるので、大事な物は円の中に置く。なしでも作れて、あとから付けられる | [A] |
| 審査 | アセットは人と自動の両方で審査される。通るまで、ほかの人には見えない。名前と説明も審査され、API では「Text moderated」で断られる | [C] [D] |
| 有効・無効 | 無効のバッジはゲームのページに出ず、付けることもできない | [A] |
| 付ける | `AwardBadgeAsync(userId, badgeId)`。サーバーだけ。本人がそのサーバーにいて、バッジがその体験のもので、有効なこと | [E] |
| まとめて付ける | そういう API はない。1個ずつ呼ぶ | [E] |
| 持っているか | `GetUserBadgesAsync` で1回に100個まで調べられる（付いた日も返る）。前の `CheckUserBadgesAsync`（10個まで）は廃止予定 | [E] |
| 回数の制限（1分） | 付ける：50＋35×人数。まとめて調べる：10＋5×人数（サーバーごと） | [E] |
| 失敗の種類 | `TooManyRequests`・`InternalError` はあとでやり直す。`Forbidden`（無効か、別の体験のバッジ）・`InvalidBadgeId` は設定の間違い | [F] |
| 消した人 | 本人がプロフィールから消せる。消したあとに、また付けることもできる | [E] |
| 様子を見る画面 | Creator Hub の Monitoring → Badge Service で、付いた数と失敗を28日分見られる | [F] |

**Open Cloud（API キー）でできること** [D]

- 作る：できる（実験扱い）。`POST /legacy-badges/v1/universes/{universeId}/badges`。アイコンも一緒に送れる。権限は `legacy-universe.badge:manage-and-spend-robux`（**Robux を使える権限**）。
- `expectedCost=0` を付けると、無料枠を超えたときに金額が合わず、エラー（400）になる。課金を防ぐために必ず付ける。
- `idempotencyKey`（UUID）を付けると、同じ依頼の送り直しで二重に課金されない。
- 名前・説明・有効の切り替え：できる（`PATCH /legacy-badges/v1/badges/{badgeId}`）。この API にアイコンの差し替えはないので、Creator Hub で行う。
- 訳：名前・説明を言語ごとに入れられる（権限 `legacy-badge:manage`）。
- 9個だけなので、**Creator Hub で手で作るほうが安全**。Robux を使える権限のキーを増やさずに済む。

**開発版と本番**

- バッジは1つの体験に属し、別の体験では付けられない [E]。本番と開発版で別々に作り、ID を2つ持つ。
- 体験を複製したときにバッジも複製されるかは、公式文書に記載が見つからなかった。複製されない前提で組む。無料枠も体験ごとなので、開発版と本番は同じ日に5個ずつ作れる。

出典：
[A] [Badges](https://create.roblox.com/docs/production/publishing/badges) ／
[B] [バッジの設定値（公開 API の返り値）](https://badges.roblox.com/v1/badges/metadata) ／
[C] [Assets の審査](https://create.roblox.com/docs/projects/assets#asset-moderation) ／
[D] [Open Cloud の Badges](https://create.roblox.com/docs/cloud/reference/features/badges) ／
[E] [BadgeService](https://create.roblox.com/docs/reference/engine/classes/BadgeService) ／
[F] [Badge observability](https://create.roblox.com/docs/production/publishing/badge-observability)

## 3. 組み込み方の案

今のコードに `BadgeService` を使っている所はない（`src`・`tools` を検索。「Badge」という名前は、画面の赤い丸などの部品だけ）。

### 3.1 付ける瞬間

サーバーは宝箱を開けた時点で、画面に出る**前に** `chestWorlds.seen` へ記録する。ここで付けると、Roblox の獲得の知らせが演出の前に出て、ネタばれになるおそれがある。

| 案 | 流れ | 評価 |
|---|---|---|
| A 記録した時 | OpenChests のあとすぐ付ける | 簡単。ただし知らせが先に出る |
| **B 見終わった時（おすすめ）** | 品が見えたら端末がサーバーへ知らせ、サーバーが `seen` を確かめて付ける | 知らせがごほうびの瞬間と重なる |

B の知らせは「今付けてよい」という合図だけ。付けてよいかは必ずサーバーの `seen` で決めるので、端末が嘘を送っても、記録のない演出のバッジは付かない。

### 3.2 途中でやめたとき

| 起きたこと | 決まり（案） |
|---|---|
| 長押しで飛ばした | 品が見えた時点で付ける |
| × で閉じた | 画面を閉じる時に知らせて付ける |
| 演出の途中で落ちた・抜けた | 次に入ったときに付ける（§3.3） |
| 管理者モードで見本を流した | 付けない（`seen` に記録がない） |

「最後まで見た人だけ」にするなら、`chestWorlds` に見終わった記録を足し、保存データの版を上げる。途中で落ちた人は、もう一度出るまで付かない。

### 3.3 さかのぼって付ける

- 入って読み込みが終わったら、`seen` にある演出のバッジを `GetUserBadgesAsync` で1回だけまとめて調べ、足りない分を付ける。`seen` が空の人は調べない。
- これで、合図が届かなかった人・前に失敗した人・バッジを作る前に見た人を、全部同じ処理で拾える。
- 「付けた」という記録は保存しない。持っているかの正は Roblox 側に置き、ずれをなくす。
- その代わり、**自分でバッジを消した人には、次に入ったときにまた付く**。気になるなら、付けた記録を保存データに足す。

### 3.4 失敗したとき

- 全部 `pcall` で包み、失敗してもゲームは止めない。画面にも出さない。
- エラーのときは、間をあけて3回までやり直す（案：5秒・20秒・60秒。値は `src/server/Config.luau`）。抜けていたらやめ、次に入ったときに拾う。
- `false` が返ったときは、同じ接続の間はやり直さない。
- バッジが有効かは `GetBadgeInfoAsync` で確かめ、サーバーごとに覚えておく。無効なら付けない。
- 同じ人・同じバッジを同時に2回処理しない。1人の中では1個ずつ順に付ける。

### 3.5 ID の持ち方

`Products.luau` の `robloxId`・`robloxIdProd` と同じ形で、`src/data/ChestFxWorlds.luau` に置く。0 は「まだない」で、何もしない。

```lua
{ id = "meadow", minutes = 8, wait = 3, badgeId = 0, badgeIdProd = 0 },
-- 8種すべて（9個目を付けるとき）。必要な演出を並べて書く
allBadge = { badgeId = 0, badgeIdProd = 0, requires = { "meadow", --[[ 残り7つ ]] } },
```

- `MasterData.forUniverse` は今、本番のときに `Products` だけを差し替えている。ここに `ChestFxWorlds` のバッジも足す。
- 9個目を「表にある演出を全部見た人」で決めてはいけない。今は表に2行しかなく、2種で付いてしまう。
- 開発版でも本番でもない場所（未公開の Studio など）では、何もしない。

### 3.6 分け方

| 場所 | すること |
|---|---|
| `src/data/ChestFxWorlds.luau` | ID の表 |
| `src/core/ChestFx.luau` | `badgesFor(state, master)`：`seen` と表から、付けるべき ID の一覧を返す。Roblox の API は使わない |
| `src/core/MasterData.luau` | 表の検証と、本番の ID への差し替え |
| `src/server/Badges.luau`（新規） | `BadgeService` を呼ぶのはここだけ。調べる・付ける・やり直す |
| `src/server/PlayerSessions.luau`・`Network.luau` | 読み込み後の呼び出しと、端末からの合図の受け取り |
| `src/client/screens/chest/ChestReveal.luau` | 品が見えた時と、閉じた時に1回だけ合図を送る |

### 3.7 テストの案

Lune（`tests/ChestFxBadges.spec.luau`）：

- 見た演出の ID だけが返る。未見・ID が 0・表にない鍵は返らない。
- 9個目は `requires` が全部そろったときだけ返る。表が2行だけのときに付かない。
- 本番では `badgeIdProd` に替わり、開発版では替わらない。元の表は書き換わらない。
- 検証：ID が整数で0以上、0以外の ID に重複がない、`requires` の鍵が表にある。

開発版の体験での確認（手で行う）：

- 見終わると付く／飛ばしても付く／途中で抜けて入り直すと付く。
- 2回目の演出や入り直しで、二重に処理しない。
- 知らせが品の表示や Equip ボタンに重ならないか、スマホで見る。
- Studio では本番と動きが違うことがあるので、公開した開発版で確かめる。

## 4. 名前と説明の案

> 2026-12-24：初出しが踏破でなく遊んだ時間になった（D-522）ので、下の §4 の表の説明文は使わない。名前とアイコンはそのまま使う。
>
> 画面では「まだ次がある」と知らせない（2026-12-24 ユーザー）。続きを匂わせるのはバッジの役割にする。
>
> 説明文（2026-12-24 決定）：
>
> | 名前 | 説明（英語） | 日本語 |
> |---|---|---|
> | Over the Hill | Keep opening chests. One holds a summer wind. | 宝箱を開け続けよう。夏の風が入った箱がある。 |
> | Beneath the Waves | Keep opening chests. One holds the tide. | 宝箱を開け続けよう。潮が満ちてくる箱がある。 |
> | Something Stirs | Keep opening chests. One is being watched. | 宝箱を開け続けよう。何かに見られている箱がある。 |
> | Like Clockwork | Keep opening chests. One is ticking. | 宝箱を開け続けよう。時を刻む音がする箱がある。 |
> | Sky High | Keep opening chests. One won't stay on the ground. | 宝箱を開け続けよう。地面にじっとしていない箱がある。 |
> | Star-Forged | Keep opening chests. One is still hot from the forge. | 宝箱を開け続けよう。まだ熱い、打ちたての箱がある。 |
> | Deep Roots | Keep opening chests. One has taken root. | 宝箱を開け続けよう。根を張った箱がある。 |
> | Beyond the Rift | Keep opening chests. One leads somewhere else. | 宝箱を開け続けよう。どこか別の場所へ続く箱がある。 |
> | Eight Wonders | See all eight special chest openings. | 特別な宝箱の開封を8つすべて見よう。 |

- 名前は雰囲気だけにして、何が起きるかは書かない。
- 公式は、説明に「何をすればもらえるか」を書く形なので、**ダンジョン名だけ**を手がかりとして出す。
- 英語のダンジョン名は、`Dungeons.luau` の `nameEn` に合わせた。

| アイコン | 演出 | 名前 | 説明（英語） | 説明（日本語） |
|---|---|---|---|---|
| [1](../../assets/badges/1_meadow.png) | 光の大草原 | **Over the Hill**<br>丘の向こうへ | Clear Knight's Castle, then open its chests. | 騎士の古城を踏破して、そこの宝箱を開けよう。 |
| [2](../../assets/badges/2_ocean.png) | 部屋が海に沈む | **Beneath the Waves**<br>波の下で | Clear Sunken Temple, then open its chests. | 水没神殿を踏破して、そこの宝箱を開けよう。 |
| [3](../../assets/badges/3_worldtree.png) | 世界樹 | **Deep Roots**<br>深い根 | Clear Misty Forest, then open its chests. | 霧の大森林を踏破して、そこの宝箱を開けよう。 |
| [4](../../assets/badges/4_clockwork.png) | からくり宝箱 | **Like Clockwork**<br>からくり仕掛け | Clear Underground Labyrinth, then open its chests. | 地下大迷宮を踏破して、そこの宝箱を開けよう。 |
| [5](../../assets/badges/5_pillar.png) | 天を貫く光の柱 | **Sky High**<br>空の高みへ | Clear Cursed Abbey, then open its chests. | 呪われた修道院を踏破して、そこの宝箱を開けよう。 |
| [6](../../assets/badges/6_starforge.png) | 星の鍛冶場 | **Star-Forged**<br>星に打たれて | Clear Iron Fortress, then open its chests. | 鋼鉄の要塞を踏破して、そこの宝箱を開けよう。 |
| [7](../../assets/badges/7_dragon.png) | 竜の宝 | **Something Stirs**<br>何かが目を覚ます | Clear Dragon's Nest, then open its chests. | 竜の巣を踏破して、そこの宝箱を開けよう。 |
| [8](../../assets/badges/8_warp.png) | 異空間ワープ | **Beyond the Rift**<br>裂け目の向こう | Clear Demon Gate, then open its chests. | 魔界の門を踏破して、そこの宝箱を開けよう。 |
| [9](../../assets/badges/9_all_optional.png)（任意） | 8種すべて | **Eight Wonders**<br>八つの奇跡 | See all eight special chest openings. | 特別な宝箱の開封を8つすべて見よう。 |

9個目は「特別な開封が8つある」ことを明かす。伏せたいときの説明の案：Some chests hold more than loot. Find them all.（宝だけではない宝箱がある。すべて見つけよう。）

## 5. アイコンの案

一覧：[badges_sheet.png](../../assets/badges/badges_sheet.png)（丸く切り抜いた見え方と、100px・48px の小さい表示）

- そろえた所：金の枠と8つの鋲、正面の閉じた宝箱、ふたのすき間の金の光。
- 変えた所：色と、後ろの大きなモチーフ1つ。小さくても見分けがつく。
- ネタばれ：箱が開く山場、くじら、満開の花、七色の柱は描いていない。ただし 6 の槌と 7 の竜の目は、演出の途中で出る物なので、気になるなら弱める。
- 安全：タバコ・酒・薬物・血・人物・文字は入っていない（9枚とも目で確認）。上げる前に、もう一度1枚ずつ確認して許可をもらう。
- 作り方：FLUX.2 で描いた絵（`out/badges/raw/`）に、`out/badges/make_badges.py` で枠を付けた。9 の宝石は、7個で出たものを8個に並べ直した。
- `out/` は git に入らない。使うと決めたら `assets/` へ移す。

## 6. 決まったあとの手順

1. 決定ログに起票する（バッジを付けること・付ける瞬間・9個目）。「仕様書反映」も付ける。
2. 演出の実装がコミットされてから、別のコミットで §3 を入れる。同じファイルを触るため。
3. 開発版に2個作り、ID を表に入れて確かめる。
4. 本番のバッジは**無効のまま**作る。1日5個までにして、課金を避ける。
5. 演出を本番に出すときに、その演出のバッジだけを有効にする。
6. 出したあと、Badge Service の画面で失敗がないか見る。
