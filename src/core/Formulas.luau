--!strict
-- 計算式（docs/system/06_formulas.md）
-- 他のモジュールは式をここから使う。数値は master.K（Constants）から取る。

local Types = require("./Types")

local Formulas = {}

-- 探索に持ち込むメンバーの実効値（07章 §1 MemberSnapshot）
export type MemberSnapshot = {
	uid: string,
	slot: number, -- 隊列 1〜4（D-035）
	jobId: string,
	attackType: string, -- physical / magic（D-037）
	heals: boolean,
	maxHp: number,
	atk: number, -- 攻撃力（D-047：ダンジョン補正なし）
	pdef: number,
	mdef: number,
	agi: number,
	dex: number,
	mag: number,
	tagAtkRates: { [string]: number }, -- 種族タグごとの攻撃力上昇率（種族に強いエンチャント：D-313）
	tagGiftIds: { [string]: { string } }, -- 種族タグに効くギフト（発動演出用。D-314 で退魔の才を廃止したので今は空）
	healRate: number, -- 回復量の上昇率（回復のエンチャント：D-060, D-313）
	-- エンチャントの戦闘の動き（D-313）
	lifesteal: number, -- 与えたダメージのこの割合だけ HP が戻る
	doubleHit: number, -- 攻撃の手番にもう1回攻撃する確率
	critMultAdd: number, -- クリティカルの倍率に足す
	aggro: number, -- 狙われやすさの倍率（被弾の重みに掛ける。1 ＝ 変えない）
	thorns: number, -- 受けたダメージのこの割合を相手に返す
	undying: boolean, -- 探索1回に1度、倒れる攻撃を HP 1 で耐える
	-- ギフト（D-314）
	lowHpAtk: { threshold: number, value: number }?, -- 火事場：HP が threshold 未満で攻撃力 ＋value（個体補正）
	battleHeal: number, -- 応急手当：戦闘に勝つたびに最大 HP のこの割合を回復
	chestUpgrade: { chance: number, cap: number }?, -- 宝探し（1人あたりの確率と上限）
	fountainMult: number, -- 泉の加護（パーティで重ならない。1 ＝ なし）
	trapDamageMult: number, -- 見切り（パーティで重ならない。1 ＝ なし）
	materialSell: number, -- 目利き（パーティで重ならない。0 ＝ なし）
	lucky: boolean,
	trapDexMult: number, -- 罠師の勘
	travel: { { terrainTag: string, value: number, giftId: string } }, -- 道案内
	-- 特産品の固有の効果（D-411）
	chestRankUp: number, -- 宝箱の格を1段上げる確率（持ち主の分の合計）
	travelCut: number, -- 片道の移動の時間を減らす割合（その人の一番大きい1つ）
	raidDamageRate: number, -- レイドへのダメージの上昇率
	bossDamageCut: number, -- ボスから受けるダメージを減らす割合（その人の一番大きい1つ）
	expRate: number, -- 大食らい＋装備の経験値補正（D-082。上限 expBonusCap）
	giftIds: { string },
	ability: any?, -- 上位ジョブの特殊能力（D-449。Jobs の ability）
}

-- 装備個体（03章 EquipmentItem のうち性能に関わる部分）
export type EquipmentInstance = {
	baseId: string,
	itemLevel: number, -- アイテムレベル＝入手したダンジョンの tier（D-069）
	rarity: number,
	grade: number,
	modifierIds: { string }?, -- エンチャント（D-410：レアリティで数が変わる）
	modifierValue: number?,
	signatureId: string?, -- 特産品（D-411）
	relicId: string?, -- レリック（D-444）
}

-- メンバーの定義（M2 では Adventurer から作る）
export type MemberDef = {
	uid: string,
	slot: number,
	jobId: string,
	baseStats: Types.StatBlock,
	giftIds: { string },
	equipment: { weapon: EquipmentInstance?, armor: EquipmentInstance?, sub: EquipmentInstance? },
	mastered: { [string]: boolean }?, -- 習得した職（D-449）
}

-- 06章 §2：装備性能の倍率（Q-020 仮）
-- 性能 = 基本値 × レアリティ係数 × (1 + 0.1×グレード) × equipTierMult^(アイテムレベル−1)（Q-020, D-069）
function Formulas.equipMult(rarity: number, grade: number, itemLevel: number, K: any): number
	return K.equipRarityMult[rarity] * (1 + K.equipGradeCoef * grade) * K.equipTierMult ^ (itemLevel - 1)
end

-- レリック（D-444 ③）の武器の攻撃力の倍率。レリックでなければ 1
function Formulas.relicAtkMult(inst: any, master: any): number
	local relic = if inst.relicId and master.relics then master.relics[inst.relicId] else nil
	return if relic then relic.atkMult or 1 else 1
end

-- 06章 §17：一括売却で比べる値（D-167, D-175）。武器＝攻撃力補正、防具＝物理防御＋魔法防御（§2 の性能値）
-- 補助（盾・アクセサリー）は対象外なので nil
function Formulas.bulkSellValue(inst: any, master: any): number?
	local base = master.equipmentBases[inst.baseId]
	if not base then
		return nil
	end
	local mult = Formulas.equipMult(inst.rarity, inst.grade, inst.itemLevel or 1, master.K)
	if base.slot == "weapon" then
		return math.floor((base.atk or 0) * mult * Formulas.relicAtkMult(inst, master))
	elseif base.slot == "armor" then
		return math.floor((base.pdef or 0) * mult) + math.floor((base.mdef or 0) * mult)
	end
	return nil
end

-- D-082：装備の経験値補正 = expPct × レアリティ係数 × (1 + 0.1×グレード)。アイテムレベルでは伸びない
function Formulas.equipExpPct(inst: any, master: any): number
	local base = master.equipmentBases[inst.baseId]
	if not base or not base.expPct then
		return 0
	end
	local K = master.K
	return base.expPct * K.equipRarityMult[inst.rarity] * (1 + K.equipGradeCoef * inst.grade)
end

-- D-345：指輪の能力の割合 = statsPct × レアリティ係数 × (1 + 0.1×グレード)。アイテムレベルでは伸びない（本人の能力が伸びるので）
-- 返り値は { [stat]: 割合 }。指輪でなければ空
function Formulas.equipStatPct(inst: any, master: any): { [string]: number }
	local base = master.equipmentBases[inst.baseId]
	local out = {}
	if not base or not base.statsPct then
		return out
	end
	local K = master.K
	local m = K.equipRarityMult[inst.rarity] * (1 + K.equipGradeCoef * inst.grade)
	for k, v in base.statsPct do
		out[k] = v * m
	end
	return out
end

-- ギフトの効果の値（kind が合うもののうち一番大きい値。持っていなければ nil）。探索の外で効くギフト（D-314）に使う
function Formulas.giftValue(giftIds: { string }, kind: string, master: any): number?
	local best: number? = nil
	for _, g in giftIds do
		local gift = master.gifts[g]
		local e = gift and gift.effect
		if e and e.kind == kind and e.value ~= nil then
			best = if best == nil then e.value else math.max(best, e.value)
		end
	end
	return best
end

-- 習得の上乗せ（D-449）：能力値ごとの割合。習得した職の masteryStats に K.masteryStatPct ずつ足す
function Formulas.masteryRates(mastered: { [string]: boolean }?, master: any): { [string]: number }
	local out = { str = 0, mag = 0, agi = 0, dex = 0, hp = 0 }
	if mastered == nil then
		return out
	end
	for jobId, on in mastered do
		local job = master.jobs[jobId]
		if on and job and job.masteryStats then
			for _, s in job.masteryStats do
				out[s] += master.K.masteryStatPct
			end
		end
	end
	return out
end

-- 06章 §1：実効ステータスと探索用の実効値を作る
function Formulas.memberSnapshot(def: MemberDef, master: any): MemberSnapshot
	local K = master.K
	local job = master.jobs[def.jobId]
	assert(job, `未知の職業: {def.jobId}`)

	local flat = { str = 0, mag = 0, agi = 0, dex = 0, hp = 0 }
	local rates = { str = 0, mag = 0, agi = 0, dex = 0, hp = 0 }
	local tagRates: { [string]: number } = {}
	local healRate = 0
	local relicHeal = 0 -- レリックの回復（D-444）。個体補正の上限の外
	local defRates = { pdef = 0, mdef = 0 }
	local lifesteal, doubleHit, critMultAdd, aggro, thorns, undying = 0, 0, 0, 1, 0, false
	local weaponAtk, pdef, mdef = 0, 0, 0
	local equipExp = 0
	local equipRates = { str = 0, mag = 0, agi = 0, dex = 0, hp = 0 } -- 指輪の割合（D-345。個体補正の上限とは別）
	local chestRankUp, travelCut, raidDamageRate, bossDamageCut = 0, 0, 0, 0 -- 特産品（D-411）

	for _, slot in { "weapon", "armor", "sub" } do
		local inst = (def.equipment :: any)[slot]
		if inst then
			local base = master.equipmentBases[inst.baseId]
			assert(base, `未知の装備: {inst.baseId}`)
			local mult = Formulas.equipMult(inst.rarity, inst.grade, inst.itemLevel or 1, K)
			equipExp += Formulas.equipExpPct(inst, master)
			for k, v in Formulas.equipStatPct(inst, master) do
				equipRates[k] += v
			end
			local relic = if inst.relicId then master.relics[inst.relicId] else nil
			if slot == "weapon" then
				-- レリックは武器の攻撃力に atkMult を掛ける（D-444 ③）
				weaponAtk += math.floor((base.atk or 0) * mult * (if relic then relic.atkMult or 1 else 1))
			end
			pdef += math.floor((base.pdef or 0) * mult)
			mdef += math.floor((base.mdef or 0) * mult)
			if base.stats then
				for k, v in base.stats do
					flat[k] += math.floor(v * mult)
				end
			end
			for _, modifierId in inst.modifierIds or {} do
				-- エンチャント（D-313・D-410）：値は段ごとに1つ（マスターデータの effect.value）。複数つけば全部足す
				local mod = master.modifiers[modifierId]
				assert(mod, `未知のエンチャント: {modifierId}`)
				local e = mod.effect
				local value = e.value or 0
				if e.kind == "statPct" then
					rates[e.stat] += value
				elseif e.kind == "defPct" then
					defRates[e.def] += value
				elseif e.kind == "atkVsTagPct" then
					tagRates[e.tag] = (tagRates[e.tag] or 0) + value
				elseif e.kind == "healPct" then
					healRate += value
				elseif e.kind == "lifesteal" then
					lifesteal += value
				elseif e.kind == "doubleHit" then
					doubleHit += value
				elseif e.kind == "critMultAdd" then
					critMultAdd += value
				elseif e.kind == "aggroMult" then
					aggro *= value
				elseif e.kind == "thorns" then
					thorns += value
				elseif e.kind == "undying" then
					undying = true
				end
			end
			-- レリックの固有の効果（D-444）。エンチャントの型で、回復は個体補正の上限の外（relicHeal に分けて足す）
			if relic then
				for _, e in relic.effects do
					if e.kind == "healPct" then
						relicHeal += e.value
					elseif e.kind == "lifesteal" then
						lifesteal += e.value
					elseif e.kind == "doubleHit" then
						doubleHit += e.value
					elseif e.kind == "defPct" then
						defRates[e.def] += e.value
					end
				end
			end
			-- 特産品の固有の効果（D-411）。種族への特効はエンチャントと同じ枠（個体補正の上限まで）
			local sig = if inst.signatureId then master.signatures[inst.signatureId] else nil
			if sig then
				local e = sig.effect
				if e.kind == "atkVsTagPct" then
					tagRates[e.tag] = (tagRates[e.tag] or 0) + e.value
				elseif e.kind == "chestRankUp" then
					chestRankUp += e.value
				elseif e.kind == "travelCut" then
					travelCut = math.max(travelCut, e.value)
				elseif e.kind == "raidDamagePct" then
					raidDamageRate += e.value
				elseif e.kind == "bossDamageCut" then
					bossDamageCut = math.max(bossDamageCut, e.value)
				end
			end
		end
	end

	local lucky, trapDexMult, expRate = false, 1, 0
	local lowHpAtk: { threshold: number, value: number }? = nil
	local battleHeal, fountainMult, trapDamageMult, materialSell = 0, 1, 1, 0
	local chestUpgrade: { chance: number, cap: number }? = nil
	local tagGiftIds: { [string]: { string } } = {}
	local travel = {}
	for _, giftId in def.giftIds do
		local gift = master.gifts[giftId]
		assert(gift, `未知のギフト: {giftId}`)
		local e = gift.effect or {} -- 専用ギフトはパーティ全体の効果だけのこともある（D-174。ExclusiveGift.partyEffects）
		if e.kind == "statPct" then
			rates[e.stat] += e.value
		elseif e.kind == "atkVsTagPct" then
			tagRates[e.tag] = (tagRates[e.tag] or 0) + e.value
			tagGiftIds[e.tag] = tagGiftIds[e.tag] or {}
			table.insert(tagGiftIds[e.tag], giftId)
		elseif e.kind == "lucky" then
			lucky = true
		elseif e.kind == "trapDexMult" then
			trapDexMult = math.max(trapDexMult, e.value)
		elseif e.kind == "travelMult" then
			table.insert(travel, { terrainTag = e.terrainTag, value = e.value, giftId = giftId })
		elseif e.kind == "expPct" then
			expRate += e.value
		elseif e.kind == "chestUpgrade" then
			chestUpgrade = { chance = e.chancePerHolder, cap = e.cap }
		elseif e.kind == "fountainMult" then
			fountainMult = math.max(fountainMult, e.value)
		elseif e.kind == "trapDamageMult" then
			trapDamageMult = math.min(trapDamageMult, e.value)
		elseif e.kind == "lowHpAtkPct" then
			lowHpAtk = { threshold = e.threshold, value = e.value }
		elseif e.kind == "battleHealPct" then
			battleHeal += e.value
		elseif e.kind == "materialSellPct" then
			materialSell = math.max(materialSell, e.value)
		end
	end

	expRate = math.min(expRate + equipExp, K.expBonusCap) -- D-082

	-- 個体補正は1性能あたり personalBonusCap まで（D-033）
	local cap = K.personalBonusCap
	for k, v in rates do
		rates[k] = math.min(v, cap)
	end
	for k, v in tagRates do
		tagRates[k] = math.min(v, cap)
	end
	healRate = math.min(healRate, cap) + relicHeal -- レリックの回復は上限の外（D-444）

	-- 習得の上乗せ（D-449）：習得した職の masteryStats に masteryStatPct ずつ。個体補正の上限の外
	local masteryRates = Formulas.masteryRates(def.mastered, master)
	local eff = {}
	for _, k in Types.STAT_KEYS do
		-- 個体補正（上限あり）と指輪の割合（D-345。上限の外）・習得の上乗せは足してから掛ける
		eff[k] = math.floor((def.baseStats[k] + flat[k]) * (1 + rates[k] + equipRates[k] + masteryRates[k]))
	end

	local attackStat = if job.attackType == "physical" then eff.str else eff.mag -- D-037
	-- 防御のエンチャントは装備の防御の合計に掛ける（個体補正の上限とは別：D-313）
	pdef = math.floor(pdef * (1 + defRates.pdef))
	mdef = math.floor(mdef * (1 + defRates.mdef))
	return {
		uid = def.uid,
		slot = def.slot,
		jobId = def.jobId,
		attackType = job.attackType,
		heals = job.heals,
		maxHp = math.max(1, eff.hp),
		atk = attackStat + weaponAtk,
		pdef = pdef,
		mdef = mdef,
		agi = eff.agi,
		dex = eff.dex,
		mag = eff.mag,
		tagAtkRates = tagRates,
		tagGiftIds = tagGiftIds,
		healRate = healRate,
		lifesteal = lifesteal,
		doubleHit = doubleHit,
		critMultAdd = critMultAdd,
		aggro = aggro,
		thorns = thorns,
		undying = undying,
		lowHpAtk = lowHpAtk,
		battleHeal = battleHeal,
		chestUpgrade = chestUpgrade,
		fountainMult = fountainMult,
		trapDamageMult = trapDamageMult,
		materialSell = materialSell,
		lucky = lucky,
		trapDexMult = trapDexMult,
		travel = travel,
		chestRankUp = chestRankUp,
		travelCut = travelCut,
		raidDamageRate = raidDamageRate,
		bossDamageCut = bossDamageCut,
		expRate = expRate,
		giftIds = table.clone(def.giftIds),
		ability = job.ability, -- 上位ジョブの特殊能力（D-449）
	}
end

-- 06章 §3・§16：日替わりの特性 atkPctPhysical / atkPctMagic。攻撃区分が合う者の攻撃力に × (1 + value)
-- 個体補正の上限（personalBonusCap）の外で掛ける（D-173）。合わなければそのまま
function Formulas.traitAttack(snap: MemberSnapshot, trait: any?): number
	if trait == nil then
		return snap.atk
	end
	if
		(trait.effect == "atkPctPhysical" and snap.attackType == "physical")
		or (trait.effect == "atkPctMagic" and snap.attackType == "magic")
	then
		return math.floor(snap.atk * (1 + trait.value))
	end
	return snap.atk
end

-- 06章 §3：戦闘
-- 種族に強いエンチャント（D-313）と火事場（D-314：HP が threshold 未満）は個体補正で、合わせて personalBonusCap まで
-- hpRatio：今の HP ÷ 最大 HP（省略時 1）
function Formulas.attackAgainst(snap: MemberSnapshot, raceTag: string, hpRatio: number?, K: any?): number
	local rate = snap.tagAtkRates[raceTag] or 0
	local low = snap.lowHpAtk
	if low and (hpRatio or 1) < low.threshold then
		rate += low.value
		if K then
			rate = math.min(rate, K.personalBonusCap)
		end
	end
	return math.floor(snap.atk * (1 + rate))
end

-- D-068：ダメージ = 攻撃力² ÷ (攻撃力 + 防御)。防御が攻撃力と同じなら半分。最低1
function Formulas.damage(atk: number, def: number, _K: any): number
	if atk <= 0 then
		return 1
	end
	return math.max(math.floor(atk * atk / (atk + math.max(def, 0))), 1)
end

function Formulas.critRate(dex: number, K: any): number
	return math.min(dex / (dex + K.critCoef), K.critCap) -- D-010
end

-- D-425：連続行動の確率。ダンジョンの基準の俊敏（refAgi）より速い分だけ上がる
function Formulas.extraActionRate(agi: number, refAgi: number?, K: any): number
	if not refAgi or refAgi <= 0 then
		return 0
	end
	return math.clamp((agi / refAgi - 1) * K.extraActionCoef, 0, K.extraActionCap)
end

-- add：会心のエンチャント（D-313）でクリティカルの倍率に足す値（省略時 0）
function Formulas.critDamage(dmg: number, K: any, add: number?): number
	return math.floor(dmg * (K.critMult + (add or 0)))
end

-- n 番目の戦闘のモンスター（D-003）
function Formulas.monsterScale(battleIndex: number, K: any): number
	return 1 + K.monsterScalePerBattle * (battleIndex - 1)
end

function Formulas.monsterStats(dungeon: any, battleIndex: number, K: any)
	local s = Formulas.monsterScale(battleIndex, K)
	return {
		scale = s,
		hp = math.max(1, math.floor(dungeon.base.hp * s)),
		atk = math.floor(dungeon.base.atk * s),
		pdef = math.floor(dungeon.base.pdef * s),
		mdef = math.floor(dungeon.base.mdef * s),
		exp = math.floor(dungeon.battleReward.exp * s),
		gold = math.floor(dungeon.battleReward.gold * s),
	}
end

-- 06章 §4：支援系の回復量（D-034, D-060）
function Formulas.healAmount(snap: MemberSnapshot, K: any): number
	return math.floor(snap.mag * K.healCoef * (1 + snap.healRate))
end

-- 06章 §5：罠と泉（D-017, D-018）
function Formulas.trapEvadeRate(dexSum: number, trapLevel: number, K: any): number
	local denom = dexSum + trapLevel * K.trapK
	if denom <= 0 then
		return 0
	end
	return dexSum / denom
end

-- 罠のダメージ = 最大HP × 罠ダメージ率（ダンジョンごとに上書き可。D-067）
-- mult：見切り（D-314）。省略時 1
function Formulas.trapDamage(maxHp: number, dungeon: any, K: any, mult: number?): number
	return math.floor(maxHp * (dungeon.trapDamageRate or K.trapDamageRate) * (mult or 1))
end

-- mult：泉の加護（D-314）。省略時 1
function Formulas.fountainHeal(maxHp: number, K: any, mult: number?): number
	return math.floor(maxHp * K.fountainHealRate * (mult or 1))
end

-- 06章 §6：幸運（D-019, Q-004）
function Formulas.luckyChance(holders: number, K: any): number
	return math.min(holders * K.luckyChancePerHolder, K.luckyChanceCap)
end

-- 06章 §7：片道秒（D-021, Q-004）。道案内は最も効果の大きい1つだけ。キャンプの秒を含む（D-344）
-- traitMult：日替わりの特性 travelMult（§16、D-156）。省略時 1
function Formulas.travelSeconds(snaps: { MemberSnapshot }, dungeon: any, K: any, traitMult: number?): (number, string?)
	local n = #snaps
	local sumAgi = 0
	for _, s in snaps do
		sumAgi += s.agi
	end
	local avgAgi = if n > 0 then sumAgi / n else 0
	local mult, giftId = 1, nil
	local sigCut = 0 -- 特産品（D-411）：パーティの一番大きい1つ。道案内とは別に掛かる
	local terrain = {}
	for _, t in dungeon.terrainTags do
		terrain[t] = true
	end
	for _, s in snaps do
		for _, tr in s.travel do
			if terrain[tr.terrainTag] and tr.value < mult then
				mult, giftId = tr.value, tr.giftId
			end
		end
		sigCut = math.max(sigCut, s.travelCut or 0)
	end
	-- D-069：基準俊敏より速ければ短く、遅ければ長く（上下限あり）
	local speed = if avgAgi > 0
		then math.clamp(dungeon.refAgi / avgAgi, K.travelSpeedMin, K.travelSpeedMax)
		else K.travelSpeedMax
	local seconds = dungeon.distance * K.travelSecondsPerDistance * speed * mult * (1 - sigCut) * (traitMult or 1)
	-- D-344：道の途中のキャンプ（片道ごとに campSeconds 止まる）。俊敏・ギフト・日替わりは移動の分だけに掛ける
	return math.ceil(seconds) + (dungeon.campSeconds or 0), giftId
end

-- 06章 §8：必要経験値（Lv → Lv+1）
-- D-071：転生回数ごとの倍率を掛ける。D-406：職業ごとの倍率 jobMult（Jobs の expMult。省くと 1）も掛ける
function Formulas.expToNext(level: number, K: any, rebirthCount: number?, jobMult: number?): number
	local mult = K.expCycleMult[math.min((rebirthCount or 0) + 1, #K.expCycleMult)]
	return math.floor(K.expBase * level ^ K.expExponent * mult * (jobMult or 1))
end

-- 職業の必要経験値の倍率（D-406。職業が分からなければ 1）
function Formulas.jobExpMult(jobId: string?, master: any): number
	local job = if jobId then master.jobs[jobId] else nil
	return if job and job.expMult then job.expMult else 1
end

-- D-072：転生スロットの加算分の上限と抽選（newRebirthCount は転生後の回数 1〜）
function Formulas.rebirthBonusMax(prevStat: number, K: any): number
	return math.floor(prevStat * K.rebirthBonusMaxRate)
end

function Formulas.rebirthBonusSkew(newRebirthCount: number, K: any): number
	return K.rebirthBonusSkewBase + K.rebirthBonusSkewPerRebirth * (newRebirthCount - 1)
end

-- skewMult：大器晩成（D-314）で偏り p に掛ける値。省略時 1
function Formulas.rollRebirthBonus(
	prevStat: number,
	newRebirthCount: number,
	rng: any,
	K: any,
	skewMult: number?
): number
	local max = Formulas.rebirthBonusMax(prevStat, K)
	return math.floor(max * rng:float() ^ (Formulas.rebirthBonusSkew(newRebirthCount, K) * (skewMult or 1)))
end

-- 06章 §22：報酬のゴールド（D-190）。dungeon は基準のダンジョン（踏破した一番深いダンジョン、なければ古い墓地：D-187）
-- ゴールド = floor(dungeon.rewardGoldBase × mult)（基準額はダンジョンごと：D-198）
function Formulas.rewardGold(dungeon: any, mult: number, _K: any): number
	return math.floor(dungeon.rewardGoldBase * mult)
end

return Formulas
