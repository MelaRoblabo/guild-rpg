# 07 探索エンジン

`Expedition.simulate(input, master) -> ExpeditionLog` は探索1回分を最後まで計算する純粋関数。M1の中心。

## 1. 入力

```lua
input = {
	seed: number,
	departAt: number,
	dungeonId: string,
	members: { MemberSnapshot },   -- 隊列1〜4の順。出発時点の実効値を固定したもの
	dailyTraitId: string?,         -- 出発時刻の日に当たっている日替わりの特性（D-156、06章 §16）
	timeMult: number?,             -- 所要秒の倍率。留守番は offlineTimeMult（10.5：D-348）、それ以外は 1（D-161）
}
MemberSnapshot = { uid, jobId, attackType, heals, maxHp, atk, pdef, mdef, agi, dex, giftIds, …エンチャントとギフトの効果（Formulas.MemberSnapshot：D-313, D-314） }
```

出発時点で実効値を計算して固定する（探索中に装備等は変えられないため）。日替わりの特性も出発時に決めて固定する（探索中に日が変わっても変えない：D-156）。

## 2. 手順

```
rng = Rng.new(seed)
hp[i] = maxHp[i]（全員満タンで出発）
battleIndex = 0
for floor = 1 .. dungeon.floors:
    if floor が奇数:                                   -- D-001
        battleIndex += 1
        monster = 出現リストから抽選（最終フロアはボスリスト）、強さ倍率を適用   -- D-002, D-003
        Combat.run(...)  → ターンごとの行動を log に追記
        勝利: 経験値・ゴールドを記録（経験値は生存者で等分）                 -- D-012, D-041
        全滅 or 30ターン: 撤退 → ループを抜ける                           -- D-009, D-013
    else:
        Events.run(...) → 宝箱／アイテム／罠／泉／なし                     -- D-014〜D-018
        罠で全滅: 撤退 → ループを抜ける
    宝箱を確保したら幸運の判定（当たれば箱の格を1段上げる）                -- D-019, D-408
最終フロアまで攻略したら 踏破：確定宝箱1個（＋幸運判定）                   -- D-019, D-408
所要時間を計算（06章 §7）
```

### 戦闘1回（Combat.run）

```
for turn = 1 .. maxTurns:
    生存者を実効agi降順（同値は隊列順）に並べる
    for 各生存者:
        支援系で回復条件を満たす → 回復（06章 §4）
        それ以外 → 攻撃（クリティカル判定 → ダメージ）
        モンスターHP <= 0 → 勝利
    モンスターの攻撃：被弾対象を抽選 → ダメージ
    生存者 0 → 全滅
30ターン経過 → 撤退
```

## 3. 乱数の消費順（固定）

再現性のため、乱数を引く順番を固定する。順番を変えると同じシードでも結果が変わるので、変更する場合はログ形式の `engineVersion` を上げる。

1. フロアごとに：（戦闘）モンスター抽選 → ターン内の各行動のクリティカル判定（2回攻撃のエンチャントを持つ者だけ、続けて2回攻撃の判定 → 当たればもう1回のクリティカル判定：`engineVersion` 5〜、D-313）→ 連続行動の判定（確率が 0 より大きい者だけ、その人の行動のあとに引く。当たればもう1回の行動を同じ順で引く：`engineVersion` 7〜、D-425）→ モンスターの被弾対象抽選（狙われやすさの倍率を重みに掛ける：D-313）。吸収・反撃・不屈・応急手当は乱数を使わない。上位ジョブの一撃（暗殺者）は、その攻撃のクリティカル（と2回攻撃）の判定のあとに、ボス・中ボス以外のときだけ引く（暗殺者がいるときだけ：`engineVersion` 8〜、D-449）。大詠唱・かばう・起こすは乱数を使わない
2. （イベント）イベント種別 → 種別ごとの抽選（宝箱ランク／アイテム／罠の回避判定）→ 宝探しの判定（持つ者がいるときだけ。当たればランクをもう1回引いて高い方：`engineVersion` 5〜、D-314）→ 幸運判定（持つ者がいるときだけ。当たっても乱数は引かず格を1段上げる：`engineVersion` 6〜、D-408。5 までは追加の箱のランクを引いた）
3. 踏破時：確定宝箱ランク → 宝探しの判定 → 幸運判定
4. 日替わりの特性 `chestMult` があるとき（`engineVersion` 2〜。D-173）：報酬の宝箱を得た順に1個ずつ、端数（倍率 − 1 の小数部）が 0 より大きければ +1 の判定（整数部はそのまま増やし、乱数を使わない）。特性がなければ何も引かない
5. 専用ギフトのパーティ効果 `chestMult` があるとき（`engineVersion` 3〜。D-174）：4 と同じやり方で、探索で得た元の宝箱（4 で増えた分は含めない）に1個ずつ判定する。増えた宝箱は 4 の分の後ろに並べ、`partyChests`（数）・`partyChestSources`（元の宝箱の番号）をログに残す。途中ログインでは元の宝箱を持ち帰るときだけ持ち帰る（D-186）。効果がなければ何も引かない
6. 宝箱の数の倍率 `input.chestMult`（レアダンジョンの `rareDungeonChestMult`）があるとき（`engineVersion` 4〜。D-152, D-173）：4 と同じやり方で、探索で得た元の宝箱（4・5 で増えた分は含めない）に1個ずつ判定する。増えた宝箱は 5 の分の後ろに並べ、`eventChests`（数）・`eventChestSources`（元の宝箱の番号）をログに残す。途中ログインの扱いは 5 と同じ。倍率がなければ何も引かない

4〜6 はどれも「探索で得た元の宝箱」に掛け、増えた分どうしは掛け合わせない（足し算：D-187）。増やす処理は `Expedition.simulate` の中の `multiplyChests` 1つにまとめ、日替わり → 専用ギフト → レアダンジョンの順に呼ぶ。`engineVersion` は、5（担当A）と 6（担当B）をそれぞれ単独で入れた版がどちらも 3 だったため、両方をこの順で入れた版を 4 とする（3 のログは 4 では同じ結果にならない）。

## 4. 探索ログ（ExpeditionLog）

```lua
ExpeditionLog = {
	engineVersion: number,
	result: "clear" | "retreat",
	reachedFloor: number,           -- 最後に到達したフロア
	travelSeconds: number,          -- 片道
	floors: { FloorLog },
	rewards: {
		exp: { [uid]: number },
		gold: number,
		chests: { { rank: number } },        -- 中身は開封時に抽選（D-015）
		items: { [itemId]: number },
	},
	totalSeconds: number,
	dailyTraitId: string?,          -- 当てた日替わりの特性（D-156）
	traitChests: number?,           -- chestMult で増えた宝箱の数（rewards.chests に含む。D-173）
	traitChestSources: { number }?, -- 日替わりで増えた宝箱それぞれの元の宝箱が rewards.chests の何番目か（D-186）
	partyChests: number?,           -- 専用ギフトのパーティ効果 chestMult で増えた宝箱の数（rewards.chests に含む。日替わりの分の後ろ。D-174）
	partyChestSources: { number }?, -- その元の宝箱の番号
	partyEffectGiftIds: { string }?, -- 効いた専用ギフトのパーティ効果（演出用）
	eventChests: number?,           -- レアダンジョンの倍率で増えた宝箱の数（rewards.chests に含む。専用ギフトの分の後ろ。D-152）
	eventChestSources: { number }?, -- その元の宝箱の番号
	chestMult: number?,             -- 宝箱の数の倍率（レアダンジョン。1 のときは nil）
	timeMult: number?,              -- 留守番の時間の倍率（1 のときは nil。D-161）
}
FloorLog = {
	floor: number, kind: "battle" | "event", startOffset: number, duration: number,
	-- battle
	monsterId: string?, turns: { TurnLog }?, outcome: "win" | "wipe" | "timeout"?,
	-- event
	event: "chest" | "item" | "trap" | "fountain" | "none"?, detail: any?,
	hpAfter: { number },            -- フロア終了時の各メンバーのHP
	giftTriggers: { { uid: string, giftId: string } },   -- 発動したギフト（演出用）
	gained: { exp, gold, items, chestFrom, chestTo },     -- このフロアで得た報酬（途中ログイン用：D-186）。宝箱は番号の範囲だけ
}
```

- `startOffset` は出発からの経過秒（行きの移動を含む）。再生側はこれで「今どのフロアか」を求める。
- 報酬はログ確定時点で決まっているが、**状態への反映は帰還時（advance）**。
- 休息ボーナスの経験値の倍率（D-161）はログに入れず、帰還時（advance）に残りを見て掛ける（06章 §14）。

## 4b. 留守番・日替わり・マップイベント（D-152, D-156, D-161）

- **留守番の探索**：`input.timeMult = offlineTimeMult` で同じ `simulate` を使う。戦闘・イベント・報酬は普通の探索と同じで、`travelSeconds`・各フロアの `startOffset`/`duration`・`totalSeconds` だけを倍率で伸ばす。`Expedition.offline = true` の印を付け、クエストに数えない（D-153, D-161）。
- **途中でログインしたとき**：6時間より前にログインしたら、まだ帰っていない留守番の探索はログインの時点で帰還させ、全員ギルドで待機にそろえる（D-172）。持ち帰るのは、ログの時間の流れ（各フロアの `startOffset + duration`）でその時点までに終わったフロアの分だけ（`Expedition.rewardsAt`。その時点で撤退したのと同じ。踏破していなければ踏破の報酬は出さない：D-186、06章 §13）。このため各フロアのログに、そのフロアで得た報酬 `gained`（経験値・ゴールド・アイテム、宝箱は `rewards.chests` の番号の範囲だけ。ランクは持たない：D-087）を記録し、日替わり・専用ギフト・レアダンジョンで増えた宝箱は元の宝箱の番号（`traitChestSources`・`partyChestSources`・`eventChestSources`）を記録する。乱数の消費順は変わらない。
- **日替わりの特性**：`dailyTraitId` の効果を出発時の計算に入れる（攻撃力・移動時間は MemberSnapshot・片道秒の計算で、宝箱の数は報酬の計算で。06章 §16）。攻撃力は個体補正の上限の外で掛ける（D-173）。経験値の倍率は休息ボーナスと同じく帰還時に掛ける。留守番も出発した日の特性を当てる。
- **専用ギフトのパーティ効果**：移動・宝箱の数に効く。同じ効果はパーティ内で重ねない（06章 §21、D-174）。
- **レアダンジョン**：踏破済みの一番深いダンジョン（まだどこも踏破していなければ古い墓地：D-187）のデータで計算し、宝箱の数に `rareDungeonChestMult` を掛け（`input.chestMult`。§3 の 6）、宝箱の山は `special:rare:<相当するダンジョン>`（1段上のダンジョン。D-152, D-166, D-171）。`Expedition.chestPile` に山の鍵を持ち、帰還時にその山へ入れる。日替わりの特性は当てない（D-187）。宝箱の中身・アイテムレベルは相当するダンジョンのもの（D-187）。
- **レイドボス**：パーティのダメージは出発時に計算して `Expedition.raidDamage` に保存し、ボスとの戦闘を流し終わった時刻（`Raid.hitAt`＝到着 + `log.replaySeconds`。D-423）に合計へ入れる。結果は出発時に決まる（D-152）。ダメージの式は M7b-6 で決める（D-179）。探索エンジンは使わず、到着時刻 `arriveAt`（出発 + `raidTravelSeconds`）と帰還時刻（戦闘の後 + `raidTravelSeconds`）を持つ。ログは `result = "raid"` で、見せるためのボスのフロアを1つ持つ（D-423。`Raid.battleLog`：ダメージを攻撃力の割合でメンバーに分け `raidBattleTurns` ターンに等分。画面のボスの HP は出発時の残りで、削りきったらそのターンで倒れる。ボスは毎ターン1人を最大 HP × `raidBossHitRate` だけ殴るが戦闘不能にはしない。乱数は使わない。モンスターは `raidBossMonsterId`）。バトル画面は通常のダンジョンと同じ（フロアの道のりはボス1つ、背景はレイドの絵、Auto Repeat は出さない）。ダメージを入れる処理は advance の最初（オンライン・留守の計算とも。結果は出発時に決まっているため）、帰還では報酬を入れない（`RaidReturned`）。
- 攻撃力・移動時間・経験値・所要秒の倍率は乱数を使わない。宝箱の数を増やす効果（`chestMult`・`rareDungeonChestMult`・専用ギフト）は端数を確率で切り上げる（宝箱1個あたり (倍率 − 1) の確率で +1：D-173）ので乱数の消費順が変わる。入れるときは `engineVersion` を上げ、§3 に順番を書き足す。

## 4c. 大型ダンジョン（D-441〜D-444、src/core/GreatDungeon.luau）

- **層**：`GreatDungeons` の行は `layerFloors`（5）を持つ。`simulate` に `input.layer = { index, startHp, battleIndex, withTravel, reviveUsed }` を渡すと、その層のフロア（`(index−1)×layerFloors+1` から `index×layerFloors`）だけを計算する。戦闘とイベントは層の頭から数えて交互（戦闘・イベント・戦闘・イベント・中ボス）。層の最後は `midBosses`、最後の層の最後は `bosses`。
- **持ち越し**：`startHp`（メンバー順。2層目から）で HP を前の層の終わりのままにし、`battleIndex` で D-003 の強さを層をまたいで数える。ログに `hpEnd`・`battleIndexEnd` を返す。上位ジョブの「起こす」（D-449）は挑戦1回に1度なので、使ったかどうかを `reviveUsed` で持ち越し、ログに `reviveUsedEnd` を返す。行きの移動は1層目だけ（`withTravel`）。層の宝箱の格は `layerChestRarityWeights[index]`。層を抜けたら（中ボスに勝ったら）確定の宝箱を1個（D-019 と同じ `secureChest`）。乱数の消費順は普通のダンジョンと同じなので `engineVersion` は変えない。
- **状態**：探索 `e.great = { layer, layers, phase, layerEndAt, campUntil, bag, hp, battleIndex, reviveUsed, snaps, travelSeconds, outcome }`。`phase` は `layer`（層の中）→ `camp`（キャンプで待つ）→ `returning`（帰り道）。メンバーの実効値 `snaps` は出発時のものを層をまたいで使う。層に入った時点でその層の結果を確定する（D-026 を1層ずつ）。
- **時間の流れ（Game の greatTick。advance の最初）**：`layerEndAt` に層を抜けたら、勝てば袋に足して `camp`（`campUntil = layerEndAt + greatCampMaxSeconds`）、最後の層なら走破で帰り道。全滅（戦闘・罠）は袋を失って帰り道、30ターンの打ち切りは袋を持って帰り道（D-442）。`campUntil` を過ぎたら自動で撤退（D-443 ①）。
- **帰り道**：`GreatDungeon.startReturn` が帰りだけのログ（`departAt = 帰り始め − 片道`、`replaySeconds = 0`、`rewards = 袋`、`great = { layer, layers, outcome, lost }`）に差し替え、`returnAt = 帰り始め + 片道`。帰還は普通の探索と同じ `collect` で入れる。走破（`result = "clear"`）の初回は初回踏破と同じ扱い（手鏡・ロケット）に加えてレリックを倉庫へ入れる（D-444。`state.relicsOwned` に記録し2回目は出さない）。
- **留守番（D-443）**：留守の計算では、キャンプのパーティはログアウトの時刻（`campUntil` が先ならそれ）で撤退する。層の途中のパーティは層を最後まで計算し、生き残ればキャンプで待たずに撤退（`outcome = "logout"`）、全滅なら袋を失う。大型ダンジョンは `lastDungeonId` に書かず、自動再派遣にもできない（`GREAT_NO_REPEAT`）ので、留守番では通常のダンジョンへ出る。途中ログイン（D-186）は当てはめない。
- **クライアントへ**：`Protocol.view` は袋の宝箱をランクを隠して数（`bag.chestCount`）にし、`snaps` は送らない（D-087）。

## 5. 再生位置の計算（Expedition.progressAt）

```
t = now − departAt
t < travelSeconds                      → 行きの移動中（道の上の位置の割合。途中で campSeconds だけ 0.5 で止まり camping：D-344）
t < travelSeconds + 再生秒              → floors から startOffset で該当フロアを探す
t < totalSeconds                       → 帰りの移動中（行きと同じくキャンプで止まる）
それ以外                                → 帰還済み
```
