--!strict
-- 基本アイテム（ゲーム仕様書06章 §4、Q-020）
-- slot: weapon / armor / sub
-- kind: 職業の equipKinds と照合する
-- 性能値は rarity・grade の倍率を掛ける前の基本値（06章 §2）
-- scoreDigits：装備スコア（開封の 1/N の N・自動売却の線・商人の少し良い品）と開封の演出の段の桁に足す値（0 以下。省略は 0）。
--   戦闘への貢献に合わせて下げる（2026-12-21）。レアリティ1段（Constants.chestOdds.perRarity）＝0.4。
--   自動の探索で踏破できる強さ（武器=1）を測ると、力の指輪 約0.45・知恵の指輪 魔法使い約0.35／僧侶なら武器の3〜5倍・
--   風の指輪 戦闘でほぼ0（序盤の移動だけ）・修練の護符 戦闘で0・バックラー 防具並み
--   atk  攻撃力補正 / pdef 物理防御 / mdef 魔法防御 / stats 基礎ステータス補正（固定値）
--   statsPct 能力を割合で上げる（指輪。D-345）。レアリティ・グレードの倍率は掛かるが、アイテムレベルでは伸びない。個体補正の上限（D-033）の外
--   expPct 獲得経験値の補正（D-082）。レアリティ・グレードの倍率は掛かるが、アイテムレベルでは伸びない
-- minRarity: 宝箱から出る最低レアリティ（M2 で中身の抽選に使う）
-- 試作用の最小セット（仮）。コンテンツは M2 以降で追加する

return {
	-- 武器
	{
		id = "eq_wpn_sword",
		name = "ロングソード",
		nameEn = "Longsword",
		slot = "weapon",
		kind = "sword",
		minRarity = 1,
		sellPrice = 20,
		atk = 42, -- D-345：攻撃力の約5割が武器から来るよう（D-342 の 24 の1.75倍）
	},
	{
		id = "eq_wpn_dagger",
		name = "ダガー",
		nameEn = "Dagger",
		slot = "weapon",
		kind = "dagger",
		minRarity = 1,
		sellPrice = 16,
		atk = 28, -- D-345
	},
	{
		id = "eq_wpn_staff",
		name = "オークの杖",
		nameEn = "Oak Staff",
		slot = "weapon",
		kind = "staff",
		minRarity = 1,
		sellPrice = 20,
		atk = 42, -- D-345
	},
	{
		id = "eq_wpn_mace",
		name = "メイス",
		nameEn = "Mace",
		slot = "weapon",
		kind = "mace",
		minRarity = 1,
		sellPrice = 18,
		atk = 35, -- D-345
	},
	-- 防具
	{
		id = "eq_arm_chainmail",
		name = "チェインメイル",
		nameEn = "Chainmail",
		slot = "armor",
		kind = "heavy_armor",
		minRarity = 1,
		sellPrice = 22,
		pdef = 6,
		mdef = 1,
	},
	{
		id = "eq_arm_leather",
		name = "レザーアーマー",
		nameEn = "Leather Armor",
		slot = "armor",
		kind = "light_armor",
		minRarity = 1,
		sellPrice = 16,
		pdef = 3,
		mdef = 2,
	},
	{
		id = "eq_arm_robe",
		name = "ローブ",
		nameEn = "Robe",
		slot = "armor",
		kind = "robe",
		minRarity = 1,
		sellPrice = 16,
		pdef = 1,
		mdef = 5,
	},
	{
		id = "eq_arm_vestment",
		name = "法衣",
		nameEn = "Vestment",
		slot = "armor",
		kind = "vestment",
		minRarity = 1,
		sellPrice = 18,
		pdef = 2,
		mdef = 4,
	},
	-- 補助
	{
		id = "eq_sub_buckler",
		name = "バックラー",
		nameEn = "Buckler",
		slot = "sub",
		kind = "shield",
		minRarity = 1,
		sellPrice = 14,
		pdef = 6, -- D-345：補助の影響度を防具にそろえる（以前は 3）
	},
	{
		id = "eq_sub_ring_power",
		name = "力の指輪",
		nameEn = "Ring of Power",
		slot = "sub",
		kind = "accessory",
		minRarity = 1,
		sellPrice = 15,
		scoreDigits = -0.4, -- 装備スコアを1段下のレアリティと同じ
		statsPct = { str = 0.15 }, -- D-345：腕力を割合で上げる（以前は固定値 +3）
	},
	{
		id = "eq_sub_ring_wisdom",
		name = "知恵の指輪",
		nameEn = "Ring of Wisdom",
		slot = "sub",
		kind = "accessory",
		minRarity = 1,
		sellPrice = 15,
		scoreDigits = -0.2, -- 装備スコアを半段下（僧侶の回復には大事なので控えめ）
		statsPct = { mag = 0.15 }, -- D-345
	},
	{
		id = "eq_sub_ring_wind",
		name = "風の指輪",
		nameEn = "Ring of Wind",
		slot = "sub",
		kind = "accessory",
		minRarity = 1,
		sellPrice = 15,
		scoreDigits = -0.8, -- 装備スコアを2段下
		statsPct = { agi = 0.15 }, -- D-345（俊敏は戦闘の強さではなく行動順と移動に効く）
	},
	{
		id = "eq_sub_amulet_learning",
		name = "修練の護符",
		nameEn = "Amulet of Learning",
		slot = "sub",
		kind = "accessory",
		minRarity = 1,
		sellPrice = 15,
		scoreDigits = -0.8, -- 装備スコアを2段下
		expPct = 0.20, -- D-082（仮）
	},
}
