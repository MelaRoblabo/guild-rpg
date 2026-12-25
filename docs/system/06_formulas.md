# 06 計算式

すべて `src/core/Formulas.luau` に実装し、他のモジュールはここから使う。定数名は 04章の `Constants`。

## 1. 冒険者の実効値

```
実効ステータス s' = floor( (baseStats.s + 装備のステータス補正.s) × (1 + 個体補正率.s + 指輪の割合.s) )
指輪の割合 = 指輪の statsPct.s × レアリティ係数 × (1 + 0.1×グレード)。アイテムレベルでは伸びない。個体補正の上限の外で足す   -- D-345
個体補正率 = ギフト補正 + エンチャントの割合（statPct）の合計。1性能あたり personalBonusCap（+50%）まで      -- D-033, D-070, D-313
物理防御・魔法防御 = floor( 装備の防御の合計 × (1 + 防御のエンチャント defPct の合計) )   -- 個体補正の上限とは別（D-313）
エンチャントの値は段（ランク）ごとに1つ（Modifiers の effect.value）。アイテムレベルでは伸ばさない（D-313）
最大HP = 実効 hp
```

## 2. 装備の性能（Q-020 仮、D-069）

```
性能値 = 基本値 × equipRarityMult[rarity] × (1 + equipGradeCoef × grade) × equipTierMult^(アイテムレベル − 1)   -- 端数切り捨て
アイテムレベル = 入手したダンジョンの tier（1〜12）
```
対象は攻撃力補正・物理防御・魔法防御・ステータス補正。
武器の基本値は、想定の装備で攻撃力の約5割が武器から来る大きさにする（D-345：剣 42・ダガー 28・杖 42・メイス 35。D-342 では約4割で 24・16・24・20）。
防具と補助（盾・指輪）は、全員から外したときに戦闘の強さ（与えるダメージ×実効HP）が下がる割合がどちらも約20%になる大きさにする（D-345。武器は約55%）。

## 3. 戦闘（D-002〜D-010, D-037, D-047）

```
攻撃力 = (攻撃区分が physical なら 実効str、magic なら 実効mag) + 武器の攻撃力補正     -- D-037, D-047
         ※ 種族に強いエンチャント（atkVsTagPct：D-313）は、相手の種族が合うとき攻撃力に +率 を乗算（個体補正の上限内）。特産品の特効（D-411）も同じ率に足す
         ※ 特産品 bossDamageCut（D-411）：ボス（最下層の戦闘）から受けるダメージ = max(1, floor(ダメージ × (1 − bossDamageCut)))
         ※ 火事場（ギフト：D-314）は、今の HP ÷ 最大 HP が threshold 未満のとき +value を同じ率に足す（個体補正の上限内）
         ※ 日替わりの特性 atkPctPhysical / atkPctMagic は、攻撃区分が合う者の攻撃力に × (1 + value)。
           個体補正の上限（personalBonusCap）の外で掛ける（§16、D-156, D-173）
与ダメージ = max( floor(攻撃力² ÷ (攻撃力 + 相手の対応防御)), 1 )                       -- D-068（D-007 を置き換え）
         対応防御：physical → 物理防御、magic → 魔法防御
クリティカル率 = min( 実効dex / (実効dex + critCoef), critCap )                       -- D-010
クリティカル時 与ダメージ = floor(与ダメージ × (critMult + 会心のエンチャント critMultAdd の合計))   -- D-313
2回攻撃      ：攻撃の手番に doubleHit の確率でもう1回攻撃（もう1回では判定しない。07章 §3）              -- D-313
吸収         ：与えたダメージ × lifesteal（端数切り捨て）だけ本人の HP が戻る（最大 HP まで）             -- D-313
被弾対象の重み = hitWeights[隊列] × 狙われやすさ（挑発・隠密 aggroMult の積）                              -- D-005, D-313
反撃         ：受けたダメージ × thorns を攻撃したモンスターに返す。倒せば勝ち。ただし全滅したときは全滅    -- D-313
不屈         ：倒れる攻撃を受けたとき、探索1回に1度だけ HP 1 で残る                                        -- D-313
上位ジョブの特殊能力（Jobs の ability。数値は仮）                                                         -- D-449
  かばう（守護騎士）：仲間への攻撃がその仲間の HP 以上なら、守護騎士が代わりに受ける。ダメージ = max(1, floor(守護騎士への通常のダメージ × damageMult))。戦闘1回に1度。不屈より先
  一撃（暗殺者）    ：攻撃のたびに chance で、ボス・中ボス以外の敵を倒す（ダメージ = 敵の残り HP 以上）
  大詠唱（大魔導士）：その戦闘の最初の攻撃のダメージ × mult（ボス・中ボスには × bossMult）。クリティカルのあとで掛ける
  起こす（聖者）    ：戦闘に勝ったあと（経験値の山分けのあと）、生きている聖者が戦闘不能の仲間を隊列の前から1人、floor(最大 HP × hpRate)（最低1）で起こす。探索1回に1度（大型ダンジョンも挑戦1回に1度。層をまたいで持ち越す）
  数値（仮。2026-12-16 の試算で弱めた）：かばう damageMult 0.85・一撃 chance 0.03・大詠唱 mult 1.3／bossMult 1.4・起こす hpRate 0.1
応急手当     ：戦闘に勝つたびに、生き残った持ち主が floor(最大 HP × battleHealPct) 回復                     -- D-314
被ダメージ = max( floor(モンスター攻撃力² ÷ (モンスター攻撃力 + 対象の対応防御)), 1 )    -- D-068
         対応防御：モンスターの攻撃種別が physical → 物理防御、magic → 魔法防御        -- D-008
モンスター強さ倍率(n番目の戦闘) = 1 + monsterScalePerBattle × (n − 1)                 -- D-003
モンスターの各パラメータ = floor(ダンジョン基準値 × 倍率)
戦闘報酬（経験値・G） = floor(ダンジョンの戦闘報酬 × 倍率)
行動順 = 実効agi の降順。同値は隊列番号の小さい順                                      -- D-004
連続行動の確率 = clamp((実効agi ÷ ダンジョンの refAgi − 1) × extraActionCoef, 0, extraActionCap)  -- D-425
         ※ 行動（攻撃・回復）のあと、この確率でもう1回行動する。1ターンに1回まで（3回目はない）。
           もう1回の行動も普通の行動と同じ（回復役は回復、2回攻撃・会心の判定もする）。
           refAgi はレアダンジョンでも、そのダンジョンのマスターデータの値。
被弾対象 = 生存者の hitWeights を正規化して抽選                                       -- D-005
```

## 4. 支援系の回復（D-022, D-034, D-060）

```
回復するか = 生存者のうち (現在HP / 最大HP) < healThreshold の者がいる
対象 = HP割合が最小の生存者（同値は隊列番号の小さい順）
回復量 = floor( 実効mag × healCoef × (1 + 回復のエンチャント healPct の合計) )。最大HPを超えない   -- D-313
```

## 5. イベント（D-014〜D-018）

```
イベントの種類 = ダンジョンの段の表から重み付き抽選                                     -- D-014, D-415
  段の表 = eventWeights。ただし段が chestEventWeightByTier にあれば、宝箱の重みをその値に替え、
          差（eventWeights の宝箱 − その値）を「なし」に足す（アイテム・罠・泉は変えない）
  例：1〜4つ目は 宝箱0.40・なし0.15、9つ目より深い段は 宝箱0.10・なし0.45（D-408 は序盤に効かせない）
罠の回避率 = 技巧合計 / (技巧合計 + 罠Lv × trapK)                                     -- D-017
  技巧合計 = 生存者の 実効dex の合計。罠師の勘の所持者は本人分を3倍で数える（D-070）
罠ダメージ(各生存者) = floor( 最大HP × (ダンジョンの trapDamageRate または Constants.trapDamageRate) × 見切り )   -- D-067, D-314
泉の回復(各生存者) = floor( 最大HP × fountainHealRate × 泉の加護 )                               -- D-018, D-314
  見切り・泉の加護は生存者のうち一番効く1つ（パーティで重ならない）。なければ 1
宝探し       ：宝箱を確保するたびに min(持つ生存者の chancePerHolder の和, cap) の確率で、ランクをもう1回引いて高い方   -- D-314
宝箱ランク（＝箱の格）= ダンジョンの chestRarityWeights から重み付き抽選   -- D-015, D-085, D-409
日替わりの特性 chestMult：探索で得た宝箱の数に × value（§16、D-156）
  端数は確率で切り上げる：宝箱1個あたり (value − 1) の確率で +1（例 1.5倍なら1個あたり50%で+1）   -- D-173
  専用ギフトのパーティ効果で宝箱が増えるときも同じ（§21、D-174）
  掛けるのは宝箱を確保したその瞬間。増えた箱は元の箱と同じランクで、元の箱の直後に並ぶ（07章 §3 の 4、D-471）
  （表の長さがレアリティの数より短ければ、上位は出ない。最上位はリリース時ミシック＝6）
```

## 6. 幸運（D-019, Q-004 仮、D-408）

```
発動率 = min( 生存している幸運所持者の数 × luckyChancePerHolder, luckyChanceCap )
宝箱を1個確保するたびに1回判定（宝探しの後）。成功で箱の格を1段上げる。表（chestRarityWeights）にある一番上の格まで   -- D-408
（D-019 の「同じ抽選の宝箱をもう1個」は D-408 でやめた。箱を少なく・重くするため）
```

## 6b. 宝箱の中身（D-015, D-408, D-409, D-439）

```
装備の数       = 1（宝箱1つ＝装備1つ。宝箱のイベント1回で LootTables.chest.dropCountByRank[箱の格] 個の箱が落ちる）  -- D-409 ①・D-479
各装備のレアリティ = 箱の格。ただし rarityUpChanceByRank[箱の格] の確率で 箱の格 + 1                -- D-409 ①
               （その山のレアリティの表にある一番上の格まで。表の外のレアリティは出ない：D-407）
各装備の基本     = 箱の格で出る基本（minRarity ≤ レアリティ）から等確率                                -- D-439
  （D-409 ③の種類の寄せはやめた。所属の職業の人数で重みを変えない。旅の商人の品も同じ）
グレード       = gradeWeights（今のまま）
エンチャント     = 数を enchantCountWeights[レアリティ] から引き、1つごとにランクを enchantTierWeights から引いて、    -- D-410
               そのランクの系統のうち、まだ付いていない系統から等確率で1つ（同じ系統は重ねない）
               効果は全部足す（戦力にも全部入る：§28）。名前の前の語・演出は一番ランクの高いもの
天井（D-409 ②）：
  開けるたびに、その箱に「今より強くなる品」（開封の演出の門：§25 の ChestFx.passes）があれば state.loot.dry = 0、なければ +1
  開ける前に dry ≥ lootPityChests なら、装備の1つ目を寄せた品に替える：
    全パーティの誰かが付けられる基本（そのレアリティで出るもの）から等確率で1つ選び（D-440。同じ基本は1回だけ数える）、
    門を通るまでグレード・エンチャントを引き直す（最大 lootPityRerolls 回。通らなければ倍率（§25）が一番高いもの）
  寄せたことは画面で見せない（同じ演出で出す）

特産品（D-411。04章 §7b）：
  普通の山の箱の装備1個ごとに、レアリティ・基本・グレード・エンチャントを決めた後で rng:chance(signatureChance)。
  当たればそのダンジョンの特産品から等確率で1つ選び、基本を特産品の基本に替えて signatureId を付ける（ほかはそのまま）
  特別な山（レイド・レアダンジョン）・天井で寄せた品には付かない
  幸運の後に、生きている持ち主の chestRankUp の合計（1まで）の確率で、確保した宝箱の格を1段上げる（表の一番上まで）
```

## 7. 移動と所要時間（D-021, D-026, D-069, D-343, D-344）

```
片道秒 = ceil( 距離 × travelSecondsPerDistance × clamp(ダンジョンの refAgi ÷ 平均実効agi, travelSpeedMin, travelSpeedMax) × 道案内 ) ＋ campSeconds
  距離：地図でギルドの街からの直線距離（スタッド）÷ 16。馬車はどこへも同じ速さ（1.6 スタッド／秒。D-343）
  campSeconds：片道ごとに道の真ん中で止まってキャンプする秒（ダンジョンごと。省略時 0。D-344）。下の倍率はキャンプに掛けない
  道案内：対象地形なら × 0.7（パーティ内で重複しない。D-070）
  特産品 travelCut：移動の分に × (1 − パーティの一番大きい travelCut)（道案内とは別に掛かる。重ねない。D-411）
  日替わりの特性 travelMult：片道秒に × value（§16、D-156）
  専用ギフトのパーティ効果（移動）：パーティ内で重ねない（道案内と同じ。§21、D-174）
再生秒 = 戦闘ターン数合計 × replaySecondsPerTurn + イベント数 × replaySecondsPerEvent
所要秒 = 片道秒 × 2 + 再生秒                       -- 撤退時も同じ式（再生は撤退したフロアまで）
留守番の所要秒 = 所要秒 × offlineTimeMult            -- §13、D-161（キャンプの秒にも掛かる）
```

## 8. 経験値とレベル（D-041, D-043〜D-045）

```
勝利時の経験値 = 戦闘報酬の経験値を勝利時点の生存者で等分（端数切り捨て）            -- D-041
  個人倍率 = (1 + rebirthExpBonusPerCount × 転生回数) × (1 + min(経験値補正, expBonusCap))
  経験値補正 = 大食らい 0.25 ＋ 装備の経験値補正の合計                                     -- D-082
  日替わりの特性 expMult：出発時に当たっていれば × value（修練の護符と重ねて効く。expBonusCap の外）            -- §16、D-156, D-173
  個人倍率（全体）= (1 + rebirthExpBonusPerCount × 転生回数) × (1 + min(経験値補正, expBonusCap)) × 日替わり
  留守番の探索（offline）は冒険者の経験値を得ない（ゴールド・宝箱は入る）                         -- §13、D-280
  装備の経験値補正 = expPct × equipRarityMult[rarity] × (1 + equipGradeCoef × grade)       -- アイテムレベルでは伸びない
必要経験値(Lv→Lv+1) = floor(100 × Lv^1.5 × expCycleMult[転生回数+1] × 職業の expMult)   -- D-071, D-406（職業の倍率。Jobs）
レベルアップ時の成長(各項目) = max(0, 職業の基準値 + rng:int(−growthVariance, +growthVariance))   -- D-043
  成長は baseStats に加算。転職後は新しい職業の基準値を使う                            -- D-045
  上限レベル = min( 転生の上限（levelCapInitial + levelCapPerRebirth × 転生回数、levelCapMax まで）, 職の上限 )      -- D-450
  職の上限 = jobLevelCap.base（基本職 80）／ .rare（レア職 90）／ .upper（上位ジョブ 100）。転職できないユニークは levelCapMax
  転職してもレベル・経験値・baseStats はそのまま。上限レベルだけ新しい職で計算し直す（上限を超えていても下げない）
  職の上限に届いたら今の職を習得（adv.mastered[jobId]）。上位ジョブは requiresMastery の職を習得していないとなれない -- D-449
  職の上限に届いている（職の上限 ≤ 転生の上限）冒険者は転生できない（JOB_LEVEL_CAP。転職すると上限が上がる） -- D-450
レベル上限に達したら経験値は貯めない
```

## 8b. トレーニング（D-076, D-077）

```
1回の費用   = floor(trainGoldCoef × Lv ^ trainGoldExponent)          -- Lv は行う時点のレベル
1回の経験値 = floor( trainingFacility[トレーニング場のレベル].expPerSession × (1 + 早熟) ) -- 倍率（転生・ギフト・装備：D-173）は掛けない。早熟（D-314）だけ例外
上げられる上限 = min(本人の levelCap, trainingFacility[...].levelCap)
上限に達したら余った経験値は捨てる。ゴールドが1回の費用に足りなくなったら止める
```

必要経験値は周回の倍率（expCycleMult）で増えるので、転生を重ねた冒険者ほど必要な回数が増える。
新しく雇った冒険者の育成を短縮するのが主な使い道。

## 9. 転生（企画書§9, Q-009 仮）

```
引き継ぎ = floor(転生前 baseStats.s / 2)        -- 装備・ギフト補正を含まない素の値
加算分   = floor( floor(転生前の値 × rebirthBonusMaxRate) × u^(p × 大器晩成) )   u は [0,1) の一様乱数     -- D-072, D-314（大器晩成がなければ 1）
           p = rebirthBonusSkewBase + rebirthBonusSkewPerRebirth × (転生後の回数 − 1)
転生費用 = rebirthCost[転生前の回数 + 1]（RebirthStart で払う）                         -- D-080
転生後   = 引き継ぎ + 加算分。Lv1、levelCap = min(levelCap + levelCapPerRebirth, levelCapMax)
ギフト追加：転生後の rebirthCount が rebirthGiftAddAt に含まれれば、未所持のギフトから1つ抽選
```

## 10. ギルド・売却（08章、06章、Q-017 仮）

```
（ギルド経験値は D-325 で廃止。初回踏破は拡張の条件に使う）
（派遣費の式は D-163 で削除。D-079 は廃止）
演出の有無と段 = §25（D-317。旧：レアリティの演出ライン D-089・D-090 は廃止）
まとめ開き：指定した宝箱の山から min(count, chestBatchOpen, 残り) 個を、ランクごとの残り数で重み付けして1つずつ引く   -- D-089, D-166
宝箱は倉庫とは別に「宝箱の山×ランクの数」で保管する。上限なし   -- D-084, D-166
売却価格 = floor( 基本売却価格 × sellRarityMult[rarity] × (1 + sellGradeCoef × grade) × equipTierMult^(アイテムレベル − 1) )   -- D-069
```

素材の売却 ：探索で拾った売却用アイテムは帰還のときに floor(売却価格 × 数 × (1 + 目利き)) で売る（目利きはパーティで一番大きい値：D-314）

## 11. 日・週の番号（D-168）

`src/core/Calendar.luau` に1つだけ置き、日・週で区切る処理（クエスト・プレイ時間・ログインボーナス・日替わり・今週の訪問者）はすべてここから使う。`os.time`・`os.date` は使わない（08章）。

```
dayIndex(now)  = floor(now / 86400)                  -- 日の区切り＝UTC 0時（日本の朝9時）
weekIndex(now) = floor((dayIndex(now) + 3) / 7)      -- 週の始まり＝月曜（1970-01-01 は木曜なので +3 で月曜に合わせる）
次の日の区切りの時刻 = (dayIndex(now) + 1) × 86400   -- 画面の残り時間・「明日の日替わり」の表示用
```

## 12. マップイベントの時間帯・旅の商人（D-152, D-187, D-189, D-202, D-204, D-274, D-474）

```
eventSlot(now) = floor(now / mapEventIntervalSeconds)              -- 5分ごとに1つ
出ている間   ：eventSlot × mapEventIntervalSeconds 〜 + mapEventWindowSeconds（出発・購入できる3分間）
予告         ：次の時間帯の始まりの mapEventNoticeSeconds 前から
種類・場所   ：Rng.new(Rng.derive(calendarSeed, eventSlot)) で mapEventKindWeights → 場所の一覧（等確率）の順に抽選   -- 全員共通
中身         ：Rng.new(Rng.derive(state.seed, eventSlot)) で抽選（ボスのHP・商人の品）              -- プレイヤーごと。rngCounter は進めない
商人の品     ：品の数 = rng:int(merchantItemCount.min, max)。品ごとに 候補のダンジョンから等確率で1つ                        -- D-202
              候補のダンジョン = 踏破済みのダンジョンのうち深い方から2つ（tier の大きい順。同じ tier は並びの先）
                                 ＝踏破した一番深いダンジョンとその1つ浅いダンジョン
                                 踏破が1つならそのダンジョンだけ、まだどこも踏破していなければ古い墓地だけ（D-187）
              → そのダンジョンの chestRarityWeights からコモン（rank 1）を除いた表でレアリティ（コモンしかない表ならコモン：D-189）
                 重み = chestRarityWeights[rank] × merchantRarityBias ^ (rank − 2)        -- D-204：上位ほど出やすく。0 の rank は 0 のまま（宝箱で出る範囲は超えない）
                 （コモンしかない表のときはコモンの重みのまま）
              → 宝箱の中身と同じ装備の抽選（アイテムレベル＝そのダンジョンの tier。宝箱で出る範囲は超えない）
              候補のダンジョンは商人へ派遣したときに派遣の記録（dungeonIds）に写す（とどまっている間に踏破が進んでも品ぞろえを変えない：D-274）
少し良い品   ：品ぞろえに、素の戦力が 同じ枠の平均 × merchantUpgrade.min 〜 max（1.1〜1.3）の品が1つもなければ、               -- D-474
              別の乱数 Rng.new(Rng.derive(Rng.derive(state.seed, eventSlot), 2)) で同じ抽選を merchantUpgrade.tries（200）回して、
              範囲に入る最初の品（なければ 平均より上で範囲の真ん中に桁が一番近い品）を、最後の装備の品と入れ替える。ほかの品は変えない
              素の戦力 = 攻撃力補正 + 防御の合計 × power.def（Power.base。指輪・護符は 0 で、少し良い品には選ばない）          -- D-505
              平均 = 枠ごとの、パーティに入っている人が付けている装備の素の戦力の幾何平均（鍛冶の分も含める）。商人へ派遣したときに記録（powerAverages）へ写す
              写す前の版で派遣した記録（powerAverages なし）は入れ替えない（買った品の並びをずらさない）
商人への片道 ：ceil( 場所の distance（MapEvents.places） × travelSecondsPerDistance )   -- D-274：俊敏・地形のギフトは効かない
商人の滞在   ：着いた時刻 ≤ 今 < 帰り始める時刻（Leave・ログアウトの時刻。なければ 着いた時刻 + merchantStayMaxSeconds） の間だけ買える   -- D-274
              帰る時刻 = 帰り始める時刻 + 片道。商人は送られていなければ出てから3分間、送られたら帰り始めるまで地図に出る
商人の価格   ：floor( 売却価格（§10） × merchantPriceMult × (1 + merchantGradeCoef × grade) × (1 + エンチャントごとの merchantModifierCoef[ランク] の和) × (1 − 値切り上手) )   -- 係数は未決（M7b-6）。D-313, D-314, D-410
  値切り上手：その時間帯の商人へ行ったパーティのメンバーの merchantDiscount の一番大きい値
買える間     ：イベントの出発と同じ3分間（mapEventWindowSeconds）                                 -- D-179
レアダンジョン：強さは踏破済みの一番深いダンジョンと同じ（まだどこも踏破していなければ古い墓地：D-187）。宝箱の数 × rareDungeonChestMult（端数は確率で切り上げ：D-173）
              片道は水晶の祠の場所の distance で、通常と同じ式（§ 移動）で出す。キャンプはしない（D-399）
              宝箱を増やす効果が重なったら、どれも元の宝箱に掛けて足し合わせる（日替わり→専用ギフト→レアダンジョンの順に引く：D-187、07章 §3）
              日替わりの特性は当てない（D-187）。1段上＝tier が一番深い踏破ダンジョンより大きいもののうち tier が最も小さいダンジョン
              宝箱の山は special:rare:<相当するダンジョン>（踏破済みの一番深いダンジョンの1段上。天空の玉座を踏破した後は天空の玉座のまま：D-185。
              まだどこも踏破していなければ古い墓地：D-187）。中身・アイテムレベルはそのダンジョンのもの   -- §19、D-171, D-187
レイド       ：その時間帯に出発したパーティのダメージ（出発時に計算）の合計 > HP なら討伐。宝箱は参加したパーティごとに1つ   -- D-179
             ダメージが入るのは、着いてボスとの戦闘（見せるだけ）を流し終わった時刻（到着 + 戦闘のターン数 × replaySecondsPerTurn）   -- D-423
             戦闘の記録：メンバー i の分 = floor(ダメージ × 攻撃力_i(1+raidDamageRate) ÷ 合計)（端数は先頭）を raidBattleTurns ターンに等分（端数は最後のターン）
                         ボスの被弾 = floor(最大 HP × raidBossHitRate)（毎ターン1人を隊列順。HP は1より下げない）
              参加は1パーティ1回まで（帰ってきても同じ時間帯には出られない）。討伐の後に到着したパーティにも宝箱を1つ   -- D-187
              到着 = 出発 + raidTravelSeconds（ここでダメージを入れる）、帰還 = 到着 + raidTravelSeconds（仮）
              討伐の時点で到着しているパーティの分はそのとき、後から到着したパーティの分は到着のときに渡す（special:raid を1つずつ）。
              オンライン中は受け取り待ち（raidPending）にため、討伐のウィンドウの Claim で受け取る。閉じた・ログアウト・留守中は受け取り箱へ（D-356）
              HP とダメージの式は M7b-4 の仮の式のまま（式の形は変えていない）。値は M7b-6 で合わせた（04章 §3：raidHpMult 3・raidHpSpread 0.6〜1.4。D-342 で raidHpMult 1.2、D-347 で 1.6）：
                HP     = floor(基準のダンジョン（踏破済みの一番深いダンジョン。未踏破なら古い墓地：D-187）の base.hp × raidHpMult × (raidHpSpread.min + u × (max − min)))
                         u は Rng.derive(state.seed, eventSlot) の一様乱数
                         最初に出発したときに決めて state.raid.hp に保存する
                ダメージ = floor(パーティ全員の攻撃力（出発時の実効値。§3）× (1 + その人の特産品の raidDamagePct) の合計 × raidDamagePerAtk)（D-411）
              段位（D-412）：state.raidRank（1から）。最初に出発したときの段位で戦い（state.raid.rank）、HP に × raidRankHpMult^(段位−1)。
                倒したら raidRank = max(raidRank, 段位 + 1)、倒せなければ据え置き。宝箱の格は倒した段位の表（SpecialChests の rankTables）
```

サーバー全体で状態を持たない：時刻と固定の種だけから決まるので、どのサーバーでも同じ結果になる。

## 12b. 伝説の鍛冶屋（D-484〜D-487）

```
解放         ：Constants.smithOpen かつ mev_smith の unlockAfterDungeon（魔界の門）を踏破 → 次の advance で state.smith を作り、強化石を starterStones 個渡す
鍛冶屋の時間帯：解放した時間帯より後で、次のどれか（種類だけを置き換える。もとの種類・場所の抽選は変えない）
              ・最後にパーティを送った時間帯
              ・まだ一度も送っていないとき、(eventSlot − 解放した時間帯 − 1) mod firstVisitEverySlots = 0
              ・Rng.new(Rng.derive(Rng.derive(calendarSeed, eventSlot), 3)):chance(slotChance)
片道・滞在   ：旅の商人と同じ（§12）。1つの鍛冶屋に1パーティ。forgesPerVisit 回行うと帰り始める
費用         = floor( baseGold[レアリティ] × gradeMult[グレード + 1] ) と強化石 stonesPerForge 個。結果にかかわらず減る
結果         ：u = 一様乱数[0,1)、o = odds[グレード + 1]
              u < down → グレード −1（大失敗）／ < down + great → +2（大成功）／ < down + great + success → +1（成功）／ 残り → そのまま（失敗）
              グレードは 0 〜 maxGrade。maxGrade の品は鍛冶できない。変わった分を装備の forged に足す
強化石       ：レイドで、その時間帯の最初のパーティのダメージが入ったとき raidJoinStones 個、討伐したとき raidDefeatStones 個を足す（解放後だけ。留守中に入った分も）
              旅の商人は merchantSupplies の needsSmith の行（解放後だけ）
```

## 13. 留守番（D-161, D-193, D-433）

```
留守の始まり   = max(state.lastSavedAt, state.lastAdvancedAt)                     -- D-193（Game.offlineStart）
                 lastSavedAt：最後に保存した時刻（ふつうはログアウト時刻）。まだ書かれていなければ lastAdvancedAt
                 lastAdvancedAt：最後に時間を進めた時刻（オンラインで進めた分を留守として重ねて数えない）
留守番の終わり = 留守の始まり + offlineMaxSeconds（4時間。拡張しない：D-472）
留守番の行き先 = 自動再派遣が有効ならその行き先、なければ最後の行き先（party.lastDungeonId）   -- D-433（最後に探索したダンジョンに
                 自動再派遣を付けていた前提。一度も出ていない・空のパーティ・解放していない行き先・チュートリアル中は出さない）
留守番の探索   = 行き先へ、今の探索エンジン（07章）で計算し、所要秒 × offlineTimeMult（10.5倍。D-348 で 10 から）
出す時刻       = 出ていた探索の帰還時刻。ログアウトのときギルドで待っていたパーティは留守の始まり（D-433）
出す条件       = 行き先がある、かつ 帰還時刻 ≤ 留守番の終わり                      -- 4時間までに最後の探索を帰還させる
報酬           = 探索ログの報酬をそのまま（時間だけが10.5倍）。上限レベルの経験値の扱いはオンラインと同じ
```

- サーバーが落ちたとき、最後の定期保存から落ちるまでのオンラインの進み具合は失われ、その時間は次のログインで留守として計算される（二重にはならない）。これを仕様として受け入れる（D-193）。
- 留守番の探索には `offline = true` の印を付け、クエストに数えない。冒険者の経験値は得ない（ゴールド・宝箱は入る。D-280）。オンラインで出発して留守中に帰った探索は普通に経験値を得る。
- 4時間より前にログインしたら、帰っていない留守番の探索はログインの時点で帰還させる。留守中は倉庫がいっぱいでも止めない（D-172）。
- 留守番の探索（AFK 報酬）とプレイ時間報酬の宝箱には、宝箱を増やす効果（日替わり・専用ギフト）を掛けない（D-472）。
- 途中ログインで持ち帰るもの（D-186）：

```
経過秒 = ログイン時刻 − 出発時刻
終わったフロア = floors の先頭から、startOffset + duration ≤ 経過秒 のフロア（留守番は時間を伸ばした後の値）
全フロアが終わっていれば（帰りの移動中）  → ログの報酬をそのまま（踏破なら踏破の報酬も）
そうでなければ                          → 終わったフロアの経験値・ゴールド・宝箱・アイテムの合計。撤退と同じ扱い
                                           （result = retreat、踏破の報酬・初回踏破なし）
日替わりの特性・専用ギフト・レアダンジョンの倍率で増えた宝箱は、元の宝箱を持ち帰るときだけ持ち帰る（3つが重なっても同じ：D-187）
```
- 日替わりの特性は出発した日（出発時刻の dayIndex）の特性を当てる（§16）。
- ログイン時の計算量の目安：5パーティで約70回分。

## 14. 休息ボーナス（廃止）

D-280 で廃止した（留守番の探索は経験値を得ない。セーブの `restBonusSeconds` とマスターデータの `restBonus*` を消した）。節の番号は他の章から参照されているので残す。

## 15. クエストの量（D-153）

```
量 = Quests の amount（固定）、なければ amountPerParty × 解放済みのパーティ数（expansions.partySlots。入れ替えたときの値で固定）   -- 引き直しなし
     日数のお題（dailyBonusDays）は min(amount, その週の残りの日数（入れ替えた日を含む。月曜なら7）)（D-434 ②）
入れ替え = dayIndex / weekIndex が変わった最初のオンラインの advance で、fixed のお題を全部入れ、残りを候補から抽選して
           daily は questDailyCount、weekly は questWeeklyCount 個にする
候補 = その期間の fixed でない行のうち、requires を入れ替えた時点で満たすもの（D-434 ①）
       partyOpening：所属の人数 < min(partySlots × 4, rosterSize) ／ trainable：level < トレーニングの上限（§ トレーニング）の冒険者がいる ／
       rebirthable：levelCap < levelCapMax の冒険者がいる
抽選の乱数 = Rng.new(Rng.derive(Rng.derive(Rng.derive(calendarSeed, 日または週の番号), state.seed), 期間の番号))
             期間の番号：daily = 1、weekly = 2。rngCounter は進めない（同じ日・同じプレイヤーなら何度計算しても同じ）
抽選の仕方 = 候補（Quests のその期間の行、データの順）から等確率で1つずつ、重複なしで引く（fixed を先に並べ、そのあとに引いた順）
数え方     = オンライン中のコマンド・オンラインの advance の結果で数える（留守番の探索・留守中の帰還は数えない：D-161）
             探索の回数：Dispatch・オンラインの自動再派遣・DispatchEvent の出発ごとに1（D-179）
             宝箱を開けた数：OpenChests で開けた個数　雇用：HireChoose ごとに1
             トレーニング：Train で行った回数（1コマンドの sessions のうち実際に行った回数：D-191）
             踏破：オンラインの advance で帰還した探索（offline でない）の result = clear ごとに1。レアダンジョンの踏破も数え、レイドは数えない（D-191）
             転生：RebirthChoose ごとに1
             日数：その日のデイリーが全部 done になったときに1（1日に1回まで。D-434 ②）
達成       = progress が target に届いたら done（受け取れる。progress は target を超えない）
             その期間のお題が全部 done になったら bonusDone（ボーナスを受け取れる）
受け取り   = ClaimQuest でその行の rewards を、ClaimQuestBonus で questDailyBonus / questWeeklyBonus を、その場で渡す（受け取り箱を通さない：D-286）
             ゴールド・宝箱のランクは受け取り箱と同じ決め方（受け取った時点の基準のダンジョン。§22、D-166）
             受け取らないまま日・週が変わったら、その行・ボーナスの報酬は破棄する（受け取り箱へ入れない：D-356）
```

量の狙い（D-434）：デイリーはライトがほぼ毎日全部済む量、ウィークリーは週の残りの日に毎日来れば全部済む量（ヘビーは考えない）。advance の中では帰還・自動再派遣を先に処理し、そのあとで日・週の切り替えを行う（05章 §3 の順）。

## 16. 日替わりの特性（D-156, D-173）

```
rng = Rng.new(Rng.derive(calendarSeed, dayIndex))                       -- 全員共通
帯ごと（dailyTraitBands の順）に：帯の tier のダンジョンから1つ、DailyTraits から1つを抽選
明日の日替わり = dayIndex + 1 で同じ計算
当て方 = 出発時刻の dayIndex で、そのダンジョンに当たっている特性を Expedition.dailyTraitId に保存し、探索の計算に渡す
```

| effect | 効くところ |
| --- | --- |
| `chestMult` | 探索で得た宝箱の数（§5） |
| `expMult` | 経験値（§8） |
| `atkPctPhysical` / `atkPctMagic` | 攻撃区分が合う者の攻撃力（§3） |
| `travelMult` | 片道秒（§7） |

- レアリティを上げる特性は置かない（D-156）。
- 日ごとの特性なので「ダンジョン補正はない」（D-038・D-047）の例外として認める。攻撃力は個体補正の上限（+50%）、経験値は経験値補正の上限（+100%）の外で掛ける。宝箱の数の端数は確率で切り上げる（D-173）。

## 17. 一括売却の「弱い」（D-167, D-175, D-207）

```
装備 x が「弱い」 ⇔ x の枠（武器・防具）で、x を付けられる冒険者が1人以上いて、
                   その全員が今その枠に装備を付けていて、
                   その全員について 比べる値(x) < 今その枠に付けている装備の比べる値
比べる値 = 武器：攻撃力補正（§2 の性能値）／防具：物理防御 + 魔法防御（§2 の性能値の合計）
```

- その枠が空いている冒険者が1人でもいれば「弱い」としない（売らない）。
- 補助（盾・アクセサリー）は目的が分かれるので対象外（D-120 の自動装備と同じ考え）。
- 保護中・装備中・商人で買ったもの（`fromMerchant`）は売らない。対象は開封結果に出た装備。
- 修飾語つきも「弱い」なら売る（D-207。D-175 の「修飾語つきは売らない」を変更）。
- 確認は出さず、ボタンに売る数と合計額を出す（D-207）。数と合計額は `Game.query.bulkSellPreview`（count・gold・equipmentUids）で、`BulkSell` と同じ判定で出す。
- 倉庫からの一括売却（倉庫の Bulk Sell：§17b の線で選び、合計額を見せて売る）とは別の扱い。こちらは `Sell` で売る。実装は `Inventory.isWeakForBulkSell`・`Inventory.bulkSellTargets`。
- 自動売却は「弱い」を見ない（§17b の線だけで決める：D-468）。

## 17b. 自動売却と倉庫の Bulk Sell の線（D-504）

```
比べる値(x)  = 戦力(x)（§28）。戦力に入らない補助（風の指輪・修練の護符）は レアリティ係数 × (1 + 0.1×グレード) で比べる
枠ごとの平均 = 全パーティに入っている冒険者（冒険中の人も含む。待機中の人は除く）が今付けている、その枠の装備の比べる値の幾何平均
               鍛冶で上がった品は、上がった分（forged）を除いたグレードで数える（D-487）
               その枠に付けている品が1つもなければ、最低の品（コモン+0・アイテムレベル1）の値
線           = 割合 × 枠ごとの平均（割合 0 なら売らない）
売る品       = 比べる値(x) ≤ その枠の線 の品。ただし 保護中・装備中・商人で買った品・特産品（D-411）・レリック（D-444）は売らない
割合         = 0 〜 autoSellMaxRatio（1.15。仮）。初期値 autoSellDefaultRatio（0.8）
```

- 割合で保存するので、装備が育てば同じ設定でも線が上がる。自動売却（`settings.autoSell.ratio`、`SetAutoSell`）と倉庫の Bulk Sell（`settings.listPrefs.bulkSellRatio`、`SetListPrefs`）は割合を別に保存する。
- 自動売却は宝箱を開けたときに働く（開けた品の山ごとに線を出す）。売却用アイテム（素材）は線にかかわらず常に売る（D-167）。開けた品は開封の束（`state.chestBatch`）に記録し、開封の画面で自動売却の品を押して Keep すると `KeepAutoSold` でその品だけ倉庫へ戻す（倉庫の空き1つと売値ぶんの所持金が要る：D-351）。設定は宝箱の一覧の Auto Sell の画面（S-51）で、割合と枠ごとの今の線を出す。
- 倉庫の Bulk Sell は今の枠（武器・防具・補助）の倉庫の品のうち「売る品」を、絵と戦力つきで並べ、数と合計額を見せて `Sell` で売る。
- スライドバー（S-51 と Bulk Sell で同じ部品）：左端 = 0（売らない）、すぐ右が `autoSellMinRatio`、右端 = `autoSellMaxRatio`。割合は等間隔（`AutoSell.sliderRange`・`ratioAt`・`posOf`）。
- 実装は `AutoSell.rating`・`averages`・`lines`・`wants`（core）と `Stock.bulkPlan`（倉庫の画面）。

## 18. 今週の訪問者（D-158, D-170）

```
rng = Rng.new(Rng.derive(calendarSeed, weekIndex))           -- 全員共通。週の区切りは月曜（§11）
今週の訪問者 = acquire = "visitor" のユニークから1人を抽選（login のユニークは入れない：D-155）

雇用候補1人ごとに：
  ① 今週の訪問者を持っていなければ、weeklyVisitorChance で判定 → 当たればその候補は今週の訪問者
  ② ①が外れた（または①を飛ばした）ら、specialVisitorChance（0.5%）で判定
     → 当たれば、今週の訪問者以外の持っていない visitor のユニークから均等に1人（login のユニークは除く）
候補枠の数だけ判定する（枠が多いほど出やすいのは意図どおり）
同じ雇用の候補に同じユニークは2人出さない（①で当たった後の枠は①を飛ばす。②の候補からも除く）
今週の訪問者の抽選 = Rng.pickWeighted（均等：D-194。ユニークごとの重みはユニークが増えてから決める）。候補の並びは Uniques のデータの順
乱数の消費順（候補1人ごと）= ①の判定（飛ばすときは引かない）→ ②の判定 →（当たれば）②の候補から1人 →（外れたら）一般の候補
```

`weeklyVisitorChance` は 0.03（仮）。値と週に何人回すかは M7b-6 で決める。実装は `src/core/Visitor.luau`、雇用画面のバナーは `Game.query.weeklyVisitor`（今週の訪問者・候補1人あたりの出現率・仲間済みか・次の週の区切り）。

## 19. 特別な宝箱（D-166, D-142）

```
ランク           = SpecialChests の rarityWeights から重み付き抽選
                   （レアダンジョンの山 special:rare:<dng> は、そのダンジョンの chestRarityWeights：D-171）
演出の段         = 基準点を上回った点（§25、D-364。D-317 の上位割合・D-142 の順位を読み替える）
中身のアイテムレベル = 開けたときに踏破している一番深いダンジョンの tier（山は数だけを保存するため：D-171）
                   中身のそのほか（修飾語の候補・売却用アイテム・ゴールド・転職ポーションの職業）も同じダンジョンの表
                   （まだどこも踏破していなければ古い墓地：D-187）
                   レアダンジョンの山は鍵の相当するダンジョンの表（アイテムレベルもその tier：D-187）
ランクを決める時 = 受け取り箱に届いたとき（InboxEntry.rewards.chests の rank）。報酬の rank を書いた宝箱はそのランク
```

クエスト・ログインボーナス・プレイ時間の宝箱も特別な宝箱（D-171）。

## 20. プレイ時間・ログインボーナス・フレンドボタン・紹介（D-154, D-155, D-332, D-157, D-190, D-192, D-195）

```
プレイ時間  ：playtime.seconds = min(seconds + オンラインの経過秒, playtimeDailyCapSeconds)。PlaytimeRewards の minutes × 60 に届いた段階を「受け取れる」にし、プレイ時間の画面の ClaimPlaytime でまとめて受け取る。受け取らなかった段は日の区切りで破棄（D-356）
ログイン    ：login.cycle = 1 かつ login.lastDayIndex < dayIndex なら受け取れる（その日の最初のオンラインで LoginBonus を知らせる）。ClaimLogin で day の報酬をその場で渡し、1日進める（途切れても戻らない。受け取らなかった日は次の日に繰り越し、1日に進むのは1日分：D-356）
              7日目を受け取ったら cycle = 2（終わり）。最初の7日だけで、それより後は進めない（D-332）
              7日目：master の loginOrder の一番小さいログイン用ユニーク（1人だけ：D-332）。いない・持っている（受け取り箱に届いている）なら fallback
プレイ時間の足し方：オンラインの advance ごとに 経過秒 = ctx.now − 前回の advance の時刻（ログイン時の留守の計算で前回の時刻は ctx.now になるので、ログイン直後の最初の advance は 0）
              日が変わっていたら seconds・claimedSteps を 0 に戻し、足すのは今日の区切り（Calendar.dayStart）より後の分だけ
フレンド    ：オンラインの advance ごとに、ctx.friendCount ≥ 1 で今日の上限に届いていなければ
                friend.progress = min(friendRewardIntervalSeconds, progress + 経過秒)   -- フレンドといる間だけ進む・貯めない（D-430）
              progress = friendRewardIntervalSeconds のとき押せる。押したら progress = 0
              宝箱の数 = min(friendCount, friendRewardMaxFriends) × friendRewardChestsPerFriend（押したときの人数。special:friend をその場で宝箱の山へ）  -- D-430
              friendCount はサーバーが数えて ctx.friendCount で渡す（M7b-5）。1 未満なら押せない（NO_FRIEND）
              1日に friendRewardDailyCap 回まで（friend.dayIndex が今日と違えば todayCount を 0 として数える）
紹介        ：報酬はステータススロットチケット（referralRewards）。招待した側・された側とも、招待された人が進み具合の条件に届いたときに渡す（D-192）
              進み具合 = Friend.referralProgressReached(state, master)：referralProgressCondition の kind = "rebirthsTotal" なら
                         これまでに転生した回数の累計 stats.rebirths ≥ count（仮：count = 1＝初転生）                 -- D-195
                         stats.rebirths は RebirthChoose（転生の確定）で +1。解雇しても戻らない（今いる冒険者の rebirthCount では数えない）
              招待された側は1回だけ（届く前は PROGRESS_NOT_REACHED）。招待した側は相手（UserId）1人ごと・週に referralWeeklyCap 人まで
              （referral.weekIndex が今週と違えば weekCount を 0 として数える）。週の上限を超えた届け物は翌週まで届け物の箱に残す。どちらも受け取り箱へ
```

プレイ時間・ログインボーナスのゴールドは rewards の goldMult から §22 の式で出す（固定額は置かない：D-190）。量は未決（M7b-6）。

## 21. 専用ギフトのパーティ効果（D-174）

```
専用ギフト（Gifts.exclusive）に限り、partyEffect を持てる（例：パーティ全員の移動が少し速い・宝箱が少し増える）
同じ効果はパーティ内で重ねない（道案内と同じ扱い：§7、D-070）
効き方：移動は片道秒に掛ける（§7）、宝箱は数に掛けて端数は確率で切り上げ（§5、D-173）
種類  ：travelMult（0 < value ≤ 1）・chestMult（value ≥ 1）の2つだけ（決定の例の範囲）
宝箱  ：掛ける対象は探索で得た元の宝箱（日替わりの特性 chestMult で増えた分には掛けない）。箱を確保した瞬間に、日替わりの分の後ろ（元の箱の直後）に足す（D-471）
移動  ：片道秒 = … × 日替わりの travelMult × 専用ギフトの travelMult（道案内とは別の効果なので両方掛かる）
```

ゲーム仕様書04章の「補正の発生源は個体のみ」の例外。効果の種類と量は、専用ギフトの中身が決まってから足す（D-165）。

## 22. 報酬のゴールド（D-190, D-187, D-198）

```
基準のダンジョン = 踏破した一番深いダンジョン（tier が最大。同じ tier は並びの先）
                   まだどこも踏破していなければ一番浅いダンジョン（古い墓地：D-187）      -- Chest.baseDungeon
ゴールド         = floor(基準のダンジョンの rewardGoldBase × 報酬ごとの係数)               -- Formulas.rewardGold
報酬ごとの係数   = プレイ時間・クエスト・ログインボーナス：rewards の goldMult（Quests・PlaytimeRewards・LoginBonus、全部達成のボーナスも同じ形）
                   （フレンドボタンは D-430 でゴールドをやめ、宝箱にした：§20）
額を決める時     = 受け取り箱に入れたとき（InboxEntry.rewards.gold に額を保存。後で深く踏破しても変わらない）
```

- 報酬のゴールドに固定額は置かない（rewards に `gold` を書くと検証で止める）。`rewardGoldBase` はダンジョンごとに1つ（全ダンジョン必須）。ダンジョンのひな形（`tools/sim/DungeonTemplates`）に書き、calibrate が `Dungeons` に写す（D-198。`Constants` には置かない）。
- 値（各 `goldMult`）は M7b-6 の自動プレイで配分（D-160）に合わせた（docs/reports/M7b6_balance.md）。`rewardGoldBase` は仮のまま（下）。仮の `rewardGoldBase` は各ダンジョンの `battleReward.gold` に比例させ、古い墓地を 100 にした。

## 23. ゲーム外の通知：いつも遊ぶ時刻・許可の画面（D-159, D-196）

```
ログインの記録 ：ログイン（サーバーの読み込み）のたびに loginTimes の末尾へ ctx.now − Calendar.dayStart(ctx.now)（UTC 0時からの秒）を足す
                 notifyLoginHistoryCount（7）回を超えたら先頭（一番古いもの）を捨てる                               -- Notify.recordLogin
いつも遊ぶ時刻 ：loginTimes を小さい順に並べた中央値。数が偶数なら真ん中の2つのうち小さいほう（平均はとらない）       -- Notify.usualTimeOfDay
                 記録がなければ、今回ログインした時刻の位置で代わりにする（読み込みで必ず1回足すので、ふつうは起きない）
送る時刻       ：いつも遊ぶ時刻のうち、退出から notifyMinAwaySeconds 以上あとの最初のもの（サーバーの NotificationPicker.sendAt）
「得意」（③）  ：送る時刻の日の日替わりの特性が、自動再派遣にしているダンジョンに当たる                              -- D-196 ①
許可の画面     ：promptDue = "firstReturn"  … stats.firstReturnAt があり（初めての帰還）、settings.notifyPrompt.firstReturn = false
                             "loginDay2"    … firstReturn = true、loginDay2 = false、ログインボーナスの2日目を受け取り済み（login.cycle > 1 または login.day > 2）
                             nil            … それ以外                                                               -- Notify.promptDue
                 出したら MarkNotifyPrompt で記録する。firstReturn を記録したときに2日目をもう受け取っていたら loginDay2 も記録する（続けて2回出さない）
```

- 1日の中の位置は日の区切り（D-168。UTC 0時）から数える。0時をまたいで遊ぶ人（例：23時と1時）の中央値は、円として扱わずに数の並びで出す（Q 候補）。
- 許可したかどうかはサーバーからは分からない。2日目に出すかは、クライアントが Roblox の `CanPromptOptInAsync` で確かめる（許可済み・13歳未満・最近出したなら出さずに記録だけ付ける）。

## 24. 自動装備（D-120, D-501）

- 選ぶのは職業に合う品だけ。合うかは `EquipmentBases` の `fitLines`（主な効果が役に立つ系統）で決める：力の指輪＝戦士系・探索系、知恵の指輪＝魔法系・支援系、風の指輪＝探索系、修練の護符＝自動では選ばない。書いていない品は、付けられる職業すべてに合う。
- 今付けている品が職業に合わないときは、戦力が下がっても合う品に替える（合う品がなければそのまま）。
- 隊列1番から順に、武器→防具→補助の順で、倉庫の品と本人の今の装備のうち、付けたときの本人の戦力（§28）が一番高くなるものを選ぶ（今より上がるときだけ）。エンチャントの効果も入る。
- 候補は見積もり（`Power.estimate`）の上位4つに絞り、付けた実効値の戦力で比べる。
- 前の人が取った品は次の人の候補から抜け、外した品は候補に戻る。同じ値なら今の装備を残す。品どうしが同じ値なら uid の順。
- 補助に修練の護符（経験値）か特産品を付けている人は、補助を替えない（戦力に出ない効き目のため）。
- 他の冒険者が付けている品は使わない。冒険中の人・パーティはできない（PARTY_BUSY）。
- パーティ全体、パーティの1人、パーティにいない1人のどれにも使える。実装は `AutoEquip.stock`・`choose`・`planFor`・`plan`・`apply`。
- おまかせ編成（D-463）は、自動装備したあとの戦力の強い順に4人を選ぶ。

## 25. 開封演出の出し分け（D-317・D-318・D-363・D-364・D-505）

演出を出すか（門）は「その品で誰かの戦力が上がるか」、どれだけ派手か（段）は「品の倍率」で決める。どちらも戦力（§28）で測る。

```
倍率(x)     = 装備の戦力(x) ÷ 装備の戦力(同じ種類・同じアイテムレベルのコモン+0・エンチャントなし)
              戦力に入らない品（風の指輪・修練の護符）は 1。特産品は chestFxSignatureMult を掛ける（固有の効果は戦力に出ないため）
基準点[枠]  = 全パーティに入っている人（冒険中も含む。待機中は含まない）について、その枠の今の品の倍率の中央値
              今の品の倍率は、その山のアイテムレベルの最低の品と比べる。1 より小さい品と空いた枠は 1 として数える。誰もいなければ 1
              （山のアイテムレベル：普通の山とレアダンジョンはそのダンジョンの tier、特別な宝箱は基準のダンジョン：§19）
門          = 倍率(x) > 基準点[x の枠]、かつ x で戦力が上がる人に割り当てられること（下の「割り当て」）
割り当て    = 1回の開封の品のうち基準点を上回る品を、倍率の高い順（同じなら開けた順）に並べ、品ごとに
              「x が職業に合う（§24 の fitLines）・付けると戦力が上がる・まだ割り当てていない」人のうち、戦力が一番上がる人に割り当てる。
              割り当てる人が残っていない品は門を通らない（同じ束の重複を除く）
段          = 門を通らなければ 0（演出なし）
              倍率 ≥ chestFxLevelRatios[1] で 2（小）、≥ [2] で 3（中）、≥ [3] で 4（大）、≥ [4] で 5（最大）、ほかは 1（一覧）
              1（一覧）は開封の画面（S-31a）の獲得物の一覧で、その宝箱のマスが開く番に光って開き、画面が一瞬揺れるだけ。3D の舞台（明かす画面）へは行かない（D-363）
1箱の段     = その箱の装備（自動売却した品を除く）のうち、門を通った品で倍率が一番大きい品の段（fxUid・fxMargin ＝ その倍率）
              初めての開封の確定の装備（D-246 ①。パーティ1の誰かの戦力が上がる品）は少なくとも 2（小）
effect      = 段 ≥ 2（3D の舞台で明かす）。1（一覧）と 0 は演出なしの一覧（normal）に入る   -- D-363
見せる数     = 演出あり（段 ≥ 2）を revealOrder（段の低い順・同じ段は倍率の小さい順）に並べ、最後の chestFxMaxReveal 個だけ演出で開ける（D-340）。
              それより前は演出なしの一覧へ（effect = false・段 0）。山をまたいだ All も全体で chestFxMaxReveal 個
```

- 基準点は開封のコマンドの最初に1回だけ出し、開けている途中で付け替えても変えない。割り当ては、そのコマンドで開けた箱すべてをまとめて行う。
- 結果の `special` は段の低い順、同じ段は倍率の小さい順、同じなら開けた順。最後が一番派手（`ChestFx.revealOrder`）。
- 段の線 `chestFxLevelRatios` は { 2.5, 3.3, 3.95, 4.55 }（仮）。12ダンジョンの宝箱を6,000箱ずつ引いた品で、段ごとの数が前の決め方（D-402）とほぼ同じになる値。
- 天井（D-409 ②）で寄せる品は、パーティの誰かの職業に合い、戦力に入る基本から選ぶ。
- 漏れ防止（D-318）：戦力に入らないエンチャントの種類が増えたら、テスト（`tests/ChestFx.spec.luau`）で止まる。
- 演出の見せ方は段ごとの部品（`src/client/chest/FxStages.luau` の `byLevel`。2〜5）。差し替えても core の判定は変わらない。1（一覧）は `ChestList` の行の動き（約1.3秒：行の縁が金になり、宝箱が揺れながら大きくなって開き、光の筋と粒 `Motion.burst`・画面全体の揺れ `Motion.shake`）。
- 3D の台本（§25b）は段 2 以上だけ（`ChestFx.uses3D`）。再生の強さ（FxDirector）は「小」を 1 として数える。
- 実装は `src/core/ChestFx.luau`（`ratio`・`baselines`・`passes`・`level`・`context`・`assign`）。

## 25b. 開封演出の台本（D-321）

```
台本 = ChestFx.script(段, 実際のレアリティ, エンチャントのランク, 台本専用の乱数)    -- 段 2（小）以上だけ。1（一覧）は nil（D-363）
       段ごとの行（ChestFxScripts.levels[段]）から：予告（確率）・封印の数（重み）・擬似連の回数（重み）・カットインの枠（重み）
       ・チャンスボタン・確定演出（確率）・取り置きの光（重み）と保留変化（確率）
昇格の始まり = clamp(実際のレアリティ − climb, 1, 実際のレアリティ)。実際のレアリティで止まる
束の語彙     = ChestFx.batchScript(その束で一番良い段)：先読み・群予告（ChestFxScripts.batch の確率）
台本の乱数   = Rng.new(Rng.derive(Rng.derive(state.seed, 0x4658), 開けた宝箱の通し番号))。中身の抽選の並び（rngCounter）は使わない
```

- 正直さ（D-141）：確定演出は最大の段だけ、封印4つは大以上の段だけ（表の検査と core の両方で止める）、昇格は実際の格で止まり降格しない。テストは `tests/ChestFx.spec.luau`。
- 開封の結果：演出つきの箱に `fxScript`、`ChestsOpened` に `fxBatch`（`foreshadow`・`swarm`）。
- 再生は client の `FxDirector`（3D の舞台・カメラ `FxCamera`・光 `FxLighting`）。語彙の部品は `FxDirector.elements` で1つずつ差し替える。演出のカメラが動いている間は、地図の頭上の札（レイドボス・商人・ギルドなど）を隠す（D-521。転生・ジョブチェンジの演出も同じ）。


## 25c. 開封で見せる戦力（D-505）

- 開封で出た装備には、装備の戦力（§28）を「Power 1,234」の形で見せる。戦力に入らない品（風の指輪・修練の護符）は出さない。
- 明かす画面のカードでは 0 から数え上げ、上がる間は `odds_count_loop`、決まったら `odds_count_fix` を鳴らす。開封の画面の詳細では動きも音もなしで数字だけ。
- 「誰が強くなるか」（明かす画面・開封の画面の詳細・▲の印）は、職業に合い、付けると戦力が一番上がる人。棒と数字は付けたあとのその人の戦力、目盛りは今の戦力。
- 「だれに付けるか」（開封の画面・倉庫）は、職業に合う人が先、その中は戦力の上がる幅の大きい順。行に付けたあとの戦力と増減を出す。
- 開封の結果からの一括売却（§17）は、付けると戦力が上がる人がいる品を売らない。

## 25d. 別の世界の開封演出（D-517・D-518・D-522・D-523・D-532・D-533。値は仮）

```
遊んだ時間   = state.chestWorlds.playedSeconds（オンラインの経過秒の累計。留守番は数えない）
次の演出     = ChestFxWorlds.worlds の順で、state.chestWorlds.seen にない最初の1つ
初出しの条件 = 次の3つを全部満たす開封
              ① 遊んだ時間 ≥ minutes
              ② 前の別の世界の演出（初出しも2回目からも）から gapMinutes 以上
              ③ 最後の大きな出来事（初回踏破・転生）から quietMinutes 以上。ただし遊んだ時間 ≥ minutes + wait なら待たない
当てる品     = 初出しで、山のアイテムレベル ≥ 踏破した一番深い tier − first.tierBelow なら、開封の最初の1箱の品を差し替える：
              レアリティ min(その山の表の一番上, first.maxRarity)、グレードは引いた値 + gradeUp（上限 K.smith.maxGrade）。
              a. 武器で、職業に合う誰かの戦力が first.weaponMinGain 以上の割合であがるもの（最大 first.weaponRolls 回）
              b. なければ、枠を問わず、倍率が最大の線以上で門を通るもの（最大 first.rolls 回）。それも出なければ持ち越し
              当てた箱は、倍率にかかわらず最大の段にして、その回の最後に明かす
グレード     = 2回目からの別の世界の演出で出た品も、グレードに gradeUp を足す（上限は同じ）
流す箱       = 1回の開封（山をまたぐ同じ束でも）で1箱まで。演出つきの最後の箱（一番派手な箱）が最大のとき
流す演出     = 初出しの条件を満たせば次の演出。なければ、前の別の世界の演出から遊んだ時間で repeatMinutes（30分）以上なら、
              見た演出から直前と同じものを除いて等確率（1種しか見ていなければそれ）。30分たっていなければ、いつもの最大の演出
```

- ねらい：踏破の瞬間に重ねず、大きな出来事が途切れた谷に置き、遊びがルーチンになる約3時間までに8種を見せ終える。
- 初めて見る回は、設定 Chest opening にかかわらずフルで見せ、「残りを飛ばす」でも出す（2回目からも出す）。別の世界の演出の間は、触る・長押し・X・×・B で速めることも飛ばすこともできない（設定がオフの2回目からは短い版なので、別の世界は流れない）。初めて開ける宝箱（D-246 ①）では差し替えない。
- バッジ（D-519）：見た演出（`seen`）ごとに1つ、8種すべてで1つ、Roblox のバッジを付ける（`ChestFx.badgesFor`・`src/server/Badges.luau`）。飛ばした・途中で閉じた人にも付ける。付けるのは品が見えたあとか閉じたとき。付けそこねた分は次に入ったときに付ける。番号は開発版と本番で別。

## 26. 送り出しの目安（D-352）

出発前に、このパーティをそのダンジョンへ送ったときの見込みを4段階で見せる。式ではなく、本番と同じ探索の計算（07章）をまわして数える。

- 入力は本番の出発（`planExpedition`）と同じ：`Party.snapshots`（出発時点の実効値）、出発時刻の日の日替わりの特性（D-156）。レアダンジョンは強さの基準のダンジョン（D-187）で、日替わりなし・宝箱の倍率 `rareDungeonChestMult`。
- 種は状態の乱数を使わず、`i × K.forecast.seedStep`（i = 1〜`K.forecast.runs`）。同じパーティ・同じ行き先・同じ日なら、何度見ても同じ段になる。
- 数えるもの：踏破（`result == "clear"`）の回数 `clears`、最初の戦闘（1フロア目）に勝った回数 `firstWins`。
- 段：
  - `safe`：`clears == runs`
  - `fair`：`clears / runs ≥ K.forecast.fairMin`
  - `hard`：それ未満で `firstWins / runs ≥ K.forecast.firstWinMin`
  - `hopeless`：それ未満
- 値：`runs = 20`、`fairMin = 0.3`、`firstWinMin = 0.5`（04章）。成績表の「想定段階のパーティで踏破率約60%」は Fair に入る。
- チュートリアルの洞窟は、その回のボスの倍率（`Tutorial.attempts`）で数える（日替わりなし）。1回目の初期の3人は Hard、2回目の4人は Safe になり、結果と合う（D-374 ③）。
- 実装は core の `Forecast`（`Forecast.run`・`Forecast.gradeOf`）と `Game.query.forecast(state, partyIndex, dungeonId, master, now, rare?)`。画面はメンバーの実効値と日替わりが変わったときだけ計算し直す。テストは `tests/Forecast.spec.luau`。

## 27. チュートリアルの洞窟（D-373・D-374）

- 片道は `Tutorial.dungeon.travelSeconds`（10秒）に固定。俊敏・移動のギフト・日替わりは掛けない（§6 の移動の式の例外。D-343 の例外）。
- 偶数階は `floorEvents` の決まったイベント（どちらも宝箱）。共通の `eventWeights` を引かない（D-014 の例外）。
- 最終フロアのボスは、その回の `bossMult` を HP と攻撃力に掛ける：HP ＝ max(1, floor(HP × bossMult))、攻撃力 ＝ floor(攻撃力 × bossMult)。経験値とゴールドは変えない（D-003 の例外）。回は `tutorial.attempt + 1`、3回目以降は最後の行。
- 1回目 ×3.0 で初期の3人は必ず撤退するがボスまで行き、宝箱2個以上と、初期の所持金と合わせて雇用費以上のゴールドを持ち帰る。2回目 ×1.0 で、雇える全職業の能力の最低・最高、一般のギフトのどれを持った4人目でも必ず踏破する（`tests/Tutorial.spec.luau`）。
- 雇う章の救済（D-435）：時間経過（`Game.advance`）のたびに、チュートリアル中・章が 5 以上・まだ雇っていない・`hireSession` がない・所持金 ＜ `hireCost` なら、所持金を `hireCost` にする（出来事 `TutorialGoldTopUp { gold ＝ 補った額 }`）。雇う前のチュートリアル中は `HireCancel` を断る（雇用費が戻らず雇えなくなるため）。

## 28. 戦力（D-500）

```
冒険者の戦力 = 攻撃 + 最大HP × (1 + 反撃×thorns + 不屈なら undying) × hp + (物理防御＋魔法防御) × def
               + 回復役だけ 魔力 × (1＋回復の割合) × heal
攻撃         = 攻撃力 × (1 + 吸収×lifesteal + 2回攻撃×doubleHit + 会心×critMult + 種族への特効の合計×tag)
パーティの戦力 = 4人の合計
装備の戦力   = 攻撃力補正 + 防御の合計 × def + 割合の効果の見積もり
               割合の効果（指輪・エンチャント）は、職業に合う冒険者（§24 の fitLines）のうち一番増える人の値。だれもいなければ 0
```

- 重みは `Constants.power`：hp 2・def 2・heal 1.5・lifesteal 6・doubleHit 1・critMult 0.1・tag 0.15・thorns 0.1・undying 0.25。
- 俊敏・器用さ・経験値は入らない。風の指輪・修練の護符の戦力は 0 で、画面に出さない。
- 目安の数字で、ダンジョンに勝てるかの判定（§26 の送り出しの目安）には使わない。
- 実装は `Power.member`・`adventurer`・`party`・`item`。
