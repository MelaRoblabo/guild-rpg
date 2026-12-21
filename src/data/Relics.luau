--!strict
-- レリック（D-444）：大型ダンジョンの最後の層を初めて走破すると必ず手に入る専用の武器。2回目からは出ない
--   dungeonId         ：走破すると手に入る大型ダンジョン
--   baseId            ：元にする基本の武器（系統の装備の種類はここで決まる）
--   rarity・grade・itemLevel：品の強さ。解放の条件のダンジョンで出る最高のレアリティより上（D-444 ③）
--   atkMult           ：武器の攻撃力に掛ける倍率（「高い攻撃力」）
--   effects           ：固有の効果（ふつうのエンチャントの型。個体補正の上限 personalBonusCap の外で足す）
--   descEn            ：画面に出す効果の1行。名前（nameEn）は品の名前の代わりに出す
--   descRev           ：効果の1行の英語を変えた回数（省くと 0）。訳の表の Key は Relics.<id>.desc<descRev>（0 なら .desc）。
--                       Roblox の訳の表は、ある行の英語（Source）を上げ直しで変えられないため、英語を変えたら Key を変える
-- 強さは、その大型ダンジョンが出る時点の最上位の装備（最前線のダンジョンの最大レアリティ +0）から約2段上に抑える（D-478）。
--   自動の探索で踏破率50%になる敵の強さで測った：メイス 2段（戦士の武器に換算。僧侶の武器の攻撃力は戦闘にほぼ効かない）・
--   ユグドラシル 約2.5段・短剣 約2.1段・レラスクリース 約2.2段。前の値（メイス 回復+60% など）は 3.4〜6段だった。
-- 値はすべて仮（シミュレーションで決める）。レラスクリースは造語の固有名で、どの言語でも訳さない

return {
	{
		id = "rel_mace_of_judgment",
		name = "断罪のメイス",
		nameEn = "Mace of Judgment",
		dungeonId = "gdg_azure_tomb",
		baseId = "eq_wpn_mace",
		rarity = 7,
		grade = 0,
		itemLevel = 6,
		atkMult = 1.0,
		effects = { { kind = "healPct", value = 0.2 } },
		descEn = "Healing +20%",
		descRev = 2, -- D-478 で +60% → +20%（訳の表の Key は Relics.rel_mace_of_judgment.desc2）
	},
	{
		id = "rel_yggdrasil",
		name = "ユグドラシル", -- 普通の杖「世界樹の杖」と分けるため 2026-12-15 に改名
		nameEn = "Yggdrasil",
		dungeonId = "gdg_cursed_world_tree",
		baseId = "eq_wpn_staff",
		rarity = 7,
		grade = 0,
		itemLevel = 10,
		atkMult = 1.0,
		effects = { { kind = "lifesteal", value = 0.005 } },
		descEn = "Drain 0.5% of damage as HP",
		descRev = 2, -- D-478 で 15% → 0.5%（訳の表の Key は Relics.rel_yggdrasil.desc2）
	},
	{
		id = "rel_lucifers_dagger",
		name = "ルシファーの短剣",
		nameEn = "Lucifer's Dagger",
		dungeonId = "gdg_fallen_angel_tower",
		baseId = "eq_wpn_dagger",
		rarity = 8,
		grade = 0,
		itemLevel = 14,
		atkMult = 0.95,
		effects = { { kind = "doubleHit", value = 1 } },
		descEn = "Always strikes twice",
	},
	{
		id = "rel_lerascris",
		name = "レラスクリース",
		nameEn = "Lerascris",
		dungeonId = "gdg_rift_of_time",
		baseId = "eq_wpn_sword",
		rarity = 8,
		grade = 3,
		itemLevel = 17,
		atkMult = 1.0,
		effects = {
			{ kind = "defPct", def = "pdef", value = 0.3 },
			{ kind = "defPct", def = "mdef", value = 0.3 },
		},
		descEn = "P.DEF +30%, M.DEF +30%",
	},
}
