# 日本語（ja）訳メモ

## 主な用語の対訳
| 英語 | 日本語 |
| --- | --- |
| Hero(es) / adventurer | 冒険者（チュートリアルの既訳に合わせた） |
| Party / Guild / Dungeon | パーティ / ギルド / ダンジョン |
| Chest / Rare Chest | 宝箱 / レア宝箱 |
| Gear / Weapon / Armor / Accessory | 装備 / 武器 / 防具 / 装飾品 |
| Inventory / Storage | 倉庫 |
| Roster / Candidates | 所属 / 雇用候補（ja_ref の枠名に合わせた） |
| Upgrade(s) / Expand | 拡張 |
| Rebirth / REBORN | 転生 / 転生完了 |
| Job / Job change | 職業 / 転職（ボタン「Job」も転職） |
| Hire / HIRED / Dismiss | 雇う / 採用 / 解雇 |
| Train / Training | 鍛える / トレーニング |
| Clear / First clear | 踏破 / 初回踏破（スタンプも「踏破！」） |
| Reroll | 引き直す |
| Inbox / Post | ポスト（両方） |
| Merchant | 旅の商人 |
| Forecast Safe/Fair/Hard/Hopeless | 安全 / 互角 / 危険 / 無謀 |
| Enchant tier Low/Mid/High | 低 / 中 / 高 |
| P.DEF・DEF / M.DEF・MDEF | 物防 / 魔防 |
| Crit Dmg / Double Hit / Lifesteal / Thorns / Aggro | 会心ダメージ / 2回攻撃 / 吸収 / 反撃 / 狙われやすさ（06章の語） |
| 種族 Undead/Demon/Beast/Construct/Plant/Spirit/Aquatic/Dragon/Knight | アンデッド/魔族/獣/ゴーレム/植物/精霊/水棲/竜/騎士 |
| Reserve / Scout / Support | 控え / 斥候 / 支援 |

STR・MAG・AGI・DEX・HP・ATK・EXP・XP・Lv・Max Lv・OK・Zzz・NEW・Robux は英字のまま。

## 品名の型
`UI.Loc.itemNameWithEnchant` = `{1}{2}`（空白なし）。エンチャント語は ja_ref どおり「〜の／〜な／〜い」で終わる形 → 例「剛力の鉄の剣」「身軽なダガー」。

## 名前の付け方
- 固有キャラ：二つ名＋カタカナ名。例 Stargazer Lyra → 星見のライラ（指定どおり）、Old Garrett → 老練のギャレット、Silver Bran → 白銀のブラン、Verdant Sylwen → 翠緑のシルウェン。
- ランダム名：英語と別の、5文字以内のカタカナのファンタジー名。性別と雰囲気を保つ。例 m: Aldo → ヴァン、f: Mira → セレナ、dem: Grum → ドルグ／Nyarun → ニャムル（猫系）／Nemu → モフ。90件すべて重複なし。

## あいまいだった原文（要確認）
- `UI.PartyIcon.leaderParty`「{1}のパーティ」：注記どおり Hub.luau:1305 が "'s Party" を取り除く処理を持つので、訳すと壊れる。コード側の対応が必要。
- `UI.pickOneOf`「Pick 1 of」：後ろに数が付くなら日本語の語順に合わない。「1つ選ぶ」とした。
- `UI.form`「Form」：何の画面か不明。編成とした。
- `UI.leave`「Leave」/`UI.leavesIn`：退出／いなくなるまで（訪問者・商人が去るまで、と解釈）。
- `UI.unlock`/`UI.unlocked`：枠などの開放と解釈（品のロック解除なら「ロック解除」）。
- `UI.ready`「{1} ready」：何が準備できたか不明。「{1} 準備OK」。
- `UI.chestResult.found`「Found {1}」：数か品名か不明。「発見 {1}」。
- `UI.amazing`/`UI.great`：評価の段と解釈し 最高／すごい。
- Construct は「ゴーレム」とした（機巧兵・魔導砲台も含む種族名。より広い語が良ければ「魔造物」など）。
- `UI.HubState.thousands/millions` は {1}K / {1}M のまま（日本語の「万」にはコードの計算が合わない）。
