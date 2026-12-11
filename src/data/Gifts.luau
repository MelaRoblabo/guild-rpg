--!strict
-- ギフト（ゲーム仕様書04章 §4、D-023, D-033）。効果量は体感できる強さに引き上げ（D-070）
-- ギフトはその人の性質（割合）と探索・成長・お金。エンチャントとは効果を分ける（D-314。退魔の才は廃止しエンチャントへ）
-- effect.kind:
--   statPct          stat を value の割合だけ上げる（個体補正。上限 personalBonusCap）
--   lucky            宝箱確保時に箱の格を1段上げる（D-408。表にある格まで。発動率は Constants.luckyChancePerHolder）
--   travelMult       terrainTag を持つダンジョンで片道時間に value を掛ける（パーティ内で重複しない）
--   trapDexMult      罠判定で本人の技巧を value 倍で数える
--   expPct           本人の獲得経験値を value の割合だけ増やす
--   chestUpgrade     宝箱を確保するたびに chancePerHolder（人数分・上限 cap）の確率で、ランクをもう一度引いて高い方にする（D-314）
--   fountainMult     泉の回復に value を掛ける（パーティ内で重複しない：D-314）
--   trapDamageMult   罠のダメージに value を掛ける（パーティ内で重複しない：D-314）
--   lowHpAtkPct      本人の HP が threshold 未満のとき攻撃力を value の割合だけ上げる（個体補正：D-314）
--   battleHealPct    戦闘に勝つたびに本人の HP を最大の value の割合だけ回復する（D-314）
--   materialSellPct  探索で拾った売却用アイテムの売却額を value の割合だけ増やす（パーティ内で重複しない：D-314）
--   merchantDiscount 商人へ行ったパーティにいるとき、商人の価格を value の割合だけ下げる（D-314）
--   trainingExpPct   トレーニングの経験値を value の割合だけ増やす（D-173 の例外：D-314）
--   rebirthSkewMult  転生の加算分の偏り p に value を掛ける（1 未満で大きい値が出やすい：D-314）
-- weight: 抽選の重み（雇用・転生時のギフト抽選）
-- descEn：画面に出す効果の1行（D-315）

return {
	{
		id = "gift_swift",
		name = "俊足",
		nameEn = "Swift",
		weight = 1,
		descEn = "AGI +25%",
		effect = { kind = "statPct", stat = "agi", value = 0.25 },
	},
	{
		id = "gift_lucky",
		name = "幸運",
		nameEn = "Lucky",
		weight = 1,
		descEn = "30% chance of a chest one rank higher",
		effect = { kind = "lucky" },
	},
	{
		id = "gift_sturdy",
		name = "頑健",
		nameEn = "Sturdy",
		weight = 1,
		descEn = "HP +25%",
		effect = { kind = "statPct", stat = "hp", value = 0.25 },
	},
	{
		id = "gift_guide",
		name = "道案内",
		nameEn = "Pathfinder",
		weight = 1,
		descEn = "Outdoor travel ×0.7 (party)",
		effect = { kind = "travelMult", terrainTag = "outdoor", value = 0.7 },
	},
	{
		id = "gift_trapsense",
		name = "罠師の勘",
		nameEn = "Trap Sense",
		weight = 1,
		descEn = "DEX ×3 vs traps",
		effect = { kind = "trapDexMult", value = 3 },
	},
	{
		id = "gift_glutton",
		name = "大食らい",
		nameEn = "Glutton",
		weight = 1,
		descEn = "EXP +25%",
		effect = { kind = "expPct", value = 0.25 },
	},
	-- D-314 で足したギフト（値は仮）
	{
		id = "gift_nighteye",
		name = "夜目",
		nameEn = "Night Eye",
		weight = 1,
		descEn = "Indoor travel ×0.7 (party)",
		effect = { kind = "travelMult", terrainTag = "indoor", value = 0.7 },
	},
	{
		id = "gift_treasure",
		name = "宝探し",
		nameEn = "Treasure Hunter",
		weight = 1,
		descEn = "10% chance of a better chest",
		effect = { kind = "chestUpgrade", chancePerHolder = 0.10, cap = 0.20 },
	},
	{
		id = "gift_spring",
		name = "泉の加護",
		nameEn = "Springblessed",
		weight = 1,
		descEn = "Fountain heal ×1.5 (party)",
		effect = { kind = "fountainMult", value = 1.5 },
	},
	{
		id = "gift_trapwise",
		name = "見切り",
		nameEn = "Trapwise",
		weight = 1,
		descEn = "Trap damage ×0.75 (party)",
		effect = { kind = "trapDamageMult", value = 0.75 },
	},
	{
		id = "gift_laststand",
		name = "火事場",
		nameEn = "Last Stand",
		weight = 1,
		descEn = "ATK +20% below 30% HP",
		effect = { kind = "lowHpAtkPct", threshold = 0.30, value = 0.20 },
	},
	{
		id = "gift_medic",
		name = "応急手当",
		nameEn = "Medic",
		weight = 1,
		descEn = "Heal 4% HP after each battle",
		effect = { kind = "battleHealPct", value = 0.04 },
	},
	{
		id = "gift_appraiser",
		name = "目利き",
		nameEn = "Appraiser",
		weight = 1,
		descEn = "Materials sell +15% (party)",
		effect = { kind = "materialSellPct", value = 0.15 },
	},
	{
		id = "gift_haggler",
		name = "値切り上手",
		nameEn = "Haggler",
		weight = 1,
		descEn = "Merchant prices -10%",
		effect = { kind = "merchantDiscount", value = 0.10 },
	},
	{
		id = "gift_prodigy",
		name = "早熟",
		nameEn = "Prodigy",
		weight = 1,
		descEn = "Training EXP +25%",
		effect = { kind = "trainingExpPct", value = 0.25 },
	},
	{
		id = "gift_latebloomer",
		name = "大器晩成",
		nameEn = "Late Bloomer",
		weight = 1,
		descEn = "Bigger rebirth bonus",
		effect = { kind = "rebirthSkewMult", value = 0.85 },
	},
}
