# 多言語化 CSV（Roblox ローカライズ表）

D-436。Roblox の Localization Table に上げる CSV と、訳の方針。2026-12-14 作成。

## ファイル

| ファイル | 中身 |
| --- | --- |
| `SendHeroesForLoot_all.csv` | 全 1,595 行（見直し用。表計算ソフトで開く） |
| `SendHeroesForLoot_upload_1.csv`・`_2.csv` | 上げる用。1回の上げは 1,000 行までなので 900 行ずつに分けた |
| `SendHeroesForLoot_upload_fix.csv`・`_great.csv`・`_jobchange.csv`・`_jobability.csv`・`_jobchangefx.csv`・`_shop.csv`・`_engage.csv`・`_formation.csv`・`_chestbonus.csv`・`_autosell.csv`・`_smith.csv`・`_roles.csv`・`_power.csv`・`_names.csv`・`_feedback.csv`・`_ad.csv` | あとから足した行だけの上げる用（`_jobchange` は上位ジョブ4職・指南書4冊・転職の画面の語：D-449・D-450。`_jobability` は転職の面の上限レベルと上位ジョブの特殊能力：D-452。`_jobchangefx` は転職の演出の結果の1枚：D-453。2026-12-16。`_shop` はショップの語12行とトレーニングチケットの名前・説明：D-458・D-459。2026-12-17。トレーニングチケットの使い道「Training」は UI.training に寄せた。`_engage` はお気に入り・コミュニティの語11行：D-462。2026-12-17。`_formation` はおまかせ編成の語2行：D-463。2026-12-17。`_chestbonus` は探索の再生で宝箱が増えたときの語3行：D-471。2026-12-20。`_autosell` は自動売却・Bulk Sell のバーの語2行：D-468。2026-12-20。`_smith` は伝説の鍛冶屋の語15行・強化石3行・案内2行：D-484〜D-486。2026-12-22。`_roles` は求人票の役割の語10行と転生のやり方の窓の語6行、ギルドの説明の語13行と「所属」をやめた日本語3行、レアダンジョンに行けない理由1行：D-495・D-497・D-499。2026-12-22。`_power` は戦力・自動装備・狙われやすさ・商人の到着・売る線の語11行：D-500〜D-504。2026-12-23。`_names` は冒険者の名前の追加150件：D-510。2026-12-23。`_feedback` は右上の Feedback の語2行：2026-12-23。`_ad` は広告を見てロケット・無料の入手先・手鏡がないときの語9行：2026-12-23） |
| `key_aliases.json` | 同じ英語を1行にまとめたときに消えた Key（残った Key → まとめた Key の一覧） |
| `style_guide.md` | 訳し手に渡した決まり（英語） |
| `notes/<言語>.md` | 言語ごとの用語の対訳表・品名の型・名前の付け方・迷った所 |

## 形式

- 列：`Key, Source, Context, Example, ar, de, es, fr, hi, id, it, ja, ko, nl, pl, pt, th, vi`（UTF-8、改行を含む欄は二重引用符でくくる）
- Source は画面に出る英語（D-264 の英語ベース）。英語の列は作らない
- Key はマスターデータの ID と項目（`Jobs.job_warrior.name`）、画面の語の場所（`UI.go`・`UI.chestOpen.keep`）、チュートリアルの行 ID（`Tutorial.tut_01`）
- 変わる値は `{1}` `{2}`（Words.luau の `%s` `%d` を出てくる順に置き換えた）。言語ごとに並べ替えてよい
- Context はふつう空。英語が同じで意味が違う行だけ、ほかの行と分けるために入れた（エンチャントの語＝`EnchantWord`、品名の型＝`Template`）。Source と Context の組が表の中で重なると、上げたファイル全体が弾かれる。すでにある行の Source は上げ直しでは変えられない（変えるなら Key を変えるか、名前を別の行の方で変える）
- レリックの効果の1行は、英語を変えたら Relics.luau の `descRev` を上げて Key を `Relics.<id>.desc<版>` にする（2026-12-21、D-478 のメイス・ユグドラシルは desc2。上げる用 `_relics.csv`）
- Example は訳し手向けのメモ（英語）
- 公式の文書に列の並びと文字コードの決まりがないため、**初めて上げる前に Studio から一度書き出し、見出し行の並びがこれと同じかを確かめる**

## 上げ方

Creator Hub の Localization → Upload CSV か、Studio の Localization ツールで上げる。手で入れた訳はロックされ、自動翻訳に上書きされない。オランダ語は Roblox の自動翻訳の対象外なので、この表の訳だけが出る。

## コードとのつながり（D-437）

- **Roblox の自動翻訳（AutoLocalize）は使わない**（D-438）。画面の入口で切り、英語がそのまま一致する文字（ボタン・題・名前・説明）は `Loc.src`（表の Source から引く。表の訳だけで機械翻訳なし）で出す。表にない文字は英語のまま
- **Key で引く**：つないで作る文字（品名、`Lv {1}`、`Free ×{1}`、名前の入った文など）は `src/client/ui/Loc.luau` が `Translator:FormatByKey` で引く。その欄は AutoLocalize を切る
  - Words の値の入る語は `UI.<Words の場所>`、画面のコードの型は `UI.<モジュール>.<名前>`、品名の型は `UI.Loc.itemNameWithEnchant`
  - 冒険者の名前は `Names.<性別>.<名前>`・`Uniques.<id>.name` で、画面に出すときだけ置き換える
  - まとめて消えた Key は `src/data/LocAliases.luau` で残した Key に読み替える。**表を作り直したら、key_aliases.json から LocAliases.luau も作り直す**
  - コードで引く Key が表にあるかは `tests/LocText.spec.luau` で確かめる
- チュートリアルのセリフは、Tutorial.luau に訳がある7言語はそれを、ない8言語（ar・hi・it・ko・nl・pl・th・vi）は表の `Tutorial.<行ID>` を出す。声は5言語のまま

## 訳さない語

STR・MAG・AGI・DEX・HP・ATK・DEF・MDEF・P.DEF・M.DEF・EXP・XP・Lv・Max Lv・Robux・OK・Zzz・ゲーム名「Send Heroes for Loot」。数・`%`・`×`・`+`・`−`・`▶` などの記号もそのまま。

## 名前の付け方

- **固有キャラ**（Old Garrett・Stargazer Lyra など）：二つ名はその言語の世界観に合う呼び名に、名前はその言語での書き方にする（例：星見のライラ・별지기 라이라・Lira Scrutastelle）
- **ランダムな冒険者の名前**（240件）：英語の音に合わせず、その言語でキャラ名として自然な別の名前にする。性別と雰囲気（亜人は荒っぽい・かわいい名前）は保ち、短くし、同じ言語の中で重ねない。実在の有名人や有名キャラの名前、その言語で悪い意味になる名前は避ける。セーブには英語の名前を残し、画面に出すときだけ置き換える（D-436）
- **ノーラ**：ラテン文字の言語は Nora、ほかはその言語の文字（ノーラ・노라・โนรา・نورا・नोरा）
- **モンスター・ダンジョン・職業・装備・アイテム・ギフト・レアリティ**：その言語のファンタジー RPG でなじみのある語で、直訳にしない。日本語はマスターデータの日本語名（企画の名前）をそのまま使った
- **品名の型**（`UI.Loc.itemNameWithEnchant`）：英語は「エンチャント＋装備名」。性・格で語形が変わる言語では、エンチャントを装備名の後ろに置く形の決まった言い回しにして、語形が変わらないようにした（例：Eisenschwert der Kraft・Épée en fer de puissance・Żelazny miecz siły）。日本語は `{1}{2}`（剛力の鉄の剣）

## 要確認（Q 候補）

1. ~~Key で引く仕組み~~ → D-437 で入れた
2. ~~言語の数~~ → D-437 で画面の文は15言語（声は5言語のまま）
3. ~~パーティ名~~ → D-437 でリーダー名を返す関数に替えた
4. **英語が同じで日本語が違う**：装備の基本 Chainmail（チェインメイル）と見た目 Chainmail（鎖帷子）、Leather Armor（レザーアーマー／革の鎧）。1行にまとめ、見た目の名前を使った
5. **D-434 の取り残し**：HireDesk.luau:272「Others are regular adventurers.」が adventurer のまま
6. **使われていない語**：`Words.form`（Form）はどの画面からも使われていない
7. **画面で確かめること**：アラビア語は右から左（ATK・Lv などラテン文字の混ざり方）、タイ語は語の間に空白がなく折り返しにくい、ドイツ語・ポルトガル語のハンコ（WIEDERGEBOREN・CONTRATADO）が長い
8. **フランス語の既にある訳**：hint_03 の「Renaître la relève」が不自然（Tutorial.luau の訳。今回は変えていない）
