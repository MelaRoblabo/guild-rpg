--!strict
-- 特産品（D-411）：そのダンジョンの箱からだけ出る、名前つきの装備。基本の13種のどれかを元にし、固有の効果を1つ持つ
--   出方：そのダンジョンの普通の山の箱の装備1個ごとに Constants.signatureChance で、ふつうの品の代わりに特産品になる。
--         レアリティ・グレード・エンチャント・アイテムレベルはふつうの品と同じ決め方（何度でも出る）。特別な山（レイド・レア）からは出ない
--   effect.kind（固有の効果。ふつうのエンチャントの外）：
--     atkVsTagPct   ：その種族への攻撃力 ＋value（種族に強いエンチャントと同じ枠。個体補正の上限 personalBonusCap まで）
--     chestRankUp   ：宝箱を確保したとき、value の確率で格を1段上げる（持ち主の合計。表の一番上まで）
--     travelCut     ：片道の移動の時間 −value（パーティの一番大きい1つ。道案内とは別に掛かる）
--     raidDamagePct ：持ち主のレイドへのダメージ ＋value
--     bossDamageCut ：持ち主がボスから受けるダメージ −value（深層の特産品。16番目の走破を助ける）
--   descEn：画面に出す効果の1行。名前（nameEn）は品の名前の代わりに出す
-- 1つのダンジョンに1つ（D-411 は1〜2個）。名前・効果の値・割り振りは仮（MR-2。値は MR-3 で合わせる）

return {
	{
		id = "sig_bone_lord_mace",
		name = "骨の君主の鎚矛",
		nameEn = "Bone Lord's Mace",
		dungeonId = "dng_graveyard",
		baseId = "eq_wpn_mace",
		effect = { kind = "atkVsTagPct", tag = "undead", value = 0.40 },
		descEn = "ATK +40% vs Undead",
	},
	{
		id = "sig_relic_hunter_buckler",
		name = "遺跡荒らしの円盾",
		nameEn = "Relic Hunter's Buckler",
		dungeonId = "dng_ruins",
		baseId = "eq_sub_buckler",
		effect = { kind = "chestRankUp", value = 0.05 },
		descEn = "5% chance of a chest one rank higher",
	},
	{
		id = "sig_sealing_staff",
		name = "封印の杖",
		nameEn = "Sealing Staff",
		dungeonId = "dng_tower",
		baseId = "eq_wpn_staff",
		effect = { kind = "raidDamagePct", value = 0.20 },
		descEn = "Raid damage +20%",
	},
	{
		id = "sig_fallen_lord_blade",
		name = "堕ちた領主の剣",
		nameEn = "Fallen Lord's Blade",
		dungeonId = "dng_castle",
		baseId = "eq_wpn_sword",
		effect = { kind = "atkVsTagPct", tag = "knight", value = 0.40 },
		descEn = "ATK +40% vs Knights",
	},
	{
		id = "sig_tide_priestess_robe",
		name = "潮の巫女のローブ",
		nameEn = "Tide Priestess Robe",
		dungeonId = "dng_sunken_temple",
		baseId = "eq_arm_robe",
		effect = { kind = "atkVsTagPct", tag = "aquatic", value = 0.40 },
		descEn = "ATK +40% vs Aquatic",
	},
	{
		id = "sig_mistrunner_leather",
		name = "霧駆けの革鎧",
		nameEn = "Mistrunner Leather",
		dungeonId = "dng_mist_forest",
		baseId = "eq_arm_leather",
		effect = { kind = "travelCut", value = 0.15 },
		descEn = "Travel time -15%",
	},
	{
		id = "sig_warden_ring",
		name = "番人の指輪",
		nameEn = "Warden's Ring",
		dungeonId = "dng_labyrinth",
		baseId = "eq_sub_ring_power",
		effect = { kind = "chestRankUp", value = 0.05 },
		descEn = "5% chance of a chest one rank higher",
	},
	{
		id = "sig_chained_vestment",
		name = "鎖の法衣",
		nameEn = "Chained Vestment",
		dungeonId = "dng_abbey",
		baseId = "eq_arm_vestment",
		effect = { kind = "raidDamagePct", value = 0.20 },
		descEn = "Raid damage +20%",
	},
	{
		id = "sig_colossus_chainmail",
		name = "巨像の鎖帷子",
		nameEn = "Colossus Chainmail",
		dungeonId = "dng_iron_fortress",
		baseId = "eq_arm_chainmail",
		effect = { kind = "raidDamagePct", value = 0.20 },
		descEn = "Raid damage +20%",
	},
	{
		id = "sig_dragonbane_dagger",
		name = "竜殺しの短剣",
		nameEn = "Dragonbane Dagger",
		dungeonId = "dng_dragon_nest",
		baseId = "eq_wpn_dagger",
		effect = { kind = "atkVsTagPct", tag = "dragon", value = 0.40 },
		descEn = "ATK +40% vs Dragons",
	},
	{
		id = "sig_gatekeeper_ring",
		name = "門番の指輪",
		nameEn = "Gatekeeper's Ring",
		dungeonId = "dng_demon_gate",
		baseId = "eq_sub_ring_wisdom",
		effect = { kind = "chestRankUp", value = 0.05 },
		descEn = "5% chance of a chest one rank higher",
	},
	{
		id = "sig_sky_feather_amulet",
		name = "天空の羽の護符",
		nameEn = "Sky Feather Amulet",
		dungeonId = "dng_sky_throne",
		baseId = "eq_sub_amulet_learning",
		effect = { kind = "travelCut", value = 0.15 },
		descEn = "Travel time -15%",
	},
	-- 深層（D-407）：ボスの攻撃を防ぐ（D-411 の「深層のボスの特殊な攻撃を防ぐ」。ボスに特殊な攻撃はまだないので、ボスから受けるダメージを減らす）
	{
		id = "sig_colossus_ward",
		name = "巨像の守り",
		nameEn = "Colossus Ward",
		dungeonId = "dng_deep_iron_fortress",
		baseId = "eq_sub_buckler",
		effect = { kind = "bossDamageCut", value = 0.25 },
		descEn = "Boss damage taken -25%",
	},
	{
		id = "sig_dragonhide_leather",
		name = "竜皮の革鎧",
		nameEn = "Dragonhide Leather",
		dungeonId = "dng_deep_dragon_nest",
		baseId = "eq_arm_leather",
		effect = { kind = "bossDamageCut", value = 0.25 },
		descEn = "Boss damage taken -25%",
	},
	{
		id = "sig_abyssal_robe",
		name = "深淵のローブ",
		nameEn = "Abyssal Robe",
		dungeonId = "dng_deep_demon_gate",
		baseId = "eq_arm_robe",
		effect = { kind = "bossDamageCut", value = 0.25 },
		descEn = "Boss damage taken -25%",
	},
	{
		id = "sig_stormward_vestment",
		name = "嵐除けの法衣",
		nameEn = "Stormward Vestment",
		dungeonId = "dng_deep_sky_throne",
		baseId = "eq_arm_vestment",
		effect = { kind = "bossDamageCut", value = 0.25 },
		descEn = "Boss damage taken -25%",
	},
}
