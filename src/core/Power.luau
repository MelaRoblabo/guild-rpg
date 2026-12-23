--!strict
-- 戦力（D-500、06章 §28）：装備・冒険者・パーティの強さを1つの数字で表す目安。状態を持たない関数の集合。
--   冒険者の戦力 = 攻撃 + 最大HP × hp + (物理防御＋魔法防御) × def + 回復役だけ 魔力 × (1＋回復の割合) × heal
--     攻撃 = 攻撃力 × (1 + 吸収・2回攻撃・会心・種族への特効 の割合 × それぞれの重み)
--     最大HP には 反撃・不屈 の重みも掛ける。重みは Constants.power
--   パーティの戦力 = 4人の合計
--   装備の戦力 = その品を付けたときの戦力の増え方の見積もり。割合で効く品（指輪・エンチャント）は、
--     職業に合う人（Inventory.fitsJob）のうち一番増える人が付けたときの値。割合の効果がない品は、だれが付けても同じ
--   俊敏・器用さ・経験値は戦力に入らない（戦闘の勝ち負けへの効きが小さいため）

local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Party = require("./Party")

local Power = {}

-- 品1つの効き目（付ける人によらない部分）
export type Contrib = {
	slot: string,
	atk: number,
	def: number,
	defRate: number, -- 防御のエンチャントの割合（品の防御に掛けて見積もる）
	str: number, -- 能力の割合（指輪・エンチャント）
	mag: number,
	hp: number,
	heal: number,
	attackRate: number, -- 吸収・2回攻撃・会心・特効（重みを掛けたあと）
	hpRate: number, -- 反撃・不屈（重みを掛けたあと）
	scales: boolean, -- 付ける人で値が変わるか
}

-- 実効値から冒険者の戦力
function Power.member(snap: Formulas.MemberSnapshot, K: any): number
	local w = K.power
	local tag = 0
	for _, v in snap.tagAtkRates do
		tag += v
	end
	local attack = snap.atk
		* (
			1
			+ snap.lifesteal * w.lifesteal
			+ snap.doubleHit * w.doubleHit
			+ snap.critMultAdd * w.critMult
			+ tag * w.tag
		)
	local hp = snap.maxHp * (1 + snap.thorns * w.thorns + (if snap.undying then w.undying else 0))
	local heal = if snap.heals then snap.mag * (1 + snap.healRate) * w.heal else 0
	return math.floor(attack + hp * w.hp + (snap.pdef + snap.mdef) * w.def + heal + 0.5)
end

-- 冒険者の戦力（今の装備）
function Power.adventurer(state: any, adv: any, master: any): number
	return Power.member(Formulas.memberSnapshot(Party.memberDef(state, adv, 1), master), master.K)
end

-- パーティの戦力（4人の合計。空き枠は 0）
function Power.party(state: any, partyIndex: number, master: any): number
	local p = state.parties[partyIndex]
	local sum = 0
	if p then
		for _, uid in p.slots do
			local adv = state.adventurers[uid]
			if adv then
				sum += Power.adventurer(state, adv, master)
			end
		end
	end
	return sum
end

-- slot に item（nil は外す）を付けたときの、その人の戦力
function Power.wearing(state: any, adv: any, slot: string, item: any?, master: any): number
	local def = Party.memberDef(state, adv, 1)
	def.equipment = table.clone(def.equipment);
	(def.equipment :: any)[slot] = item
	return Power.member(Formulas.memberSnapshot(def, master), master.K)
end

-- その品に付け替えたとき、その人の戦力がいくつ上がるか。戻り値：差・今の戦力・付けたあとの戦力
function Power.gain(state: any, adv: any, item: any, master: any): (number, number, number)
	local before = Power.adventurer(state, adv, master)
	local after = Power.wearing(state, adv, master.equipmentBases[item.baseId].slot, item, master)
	return after - before, before, after
end

function Power.contrib(item: any, master: any): Contrib
	local K = master.K
	local w = K.power
	local base = master.equipmentBases[item.baseId]
	local mult = Formulas.equipMult(item.rarity, item.grade or 0, item.itemLevel or 1, K)
	local c: Contrib = {
		slot = base.slot,
		atk = math.floor((base.atk or 0) * mult * Formulas.relicAtkMult(item, master)),
		def = math.floor((base.pdef or 0) * mult) + math.floor((base.mdef or 0) * mult),
		defRate = 0,
		str = 0,
		mag = 0,
		hp = 0,
		heal = 0,
		attackRate = 0,
		hpRate = 0,
		scales = false,
	}
	local function add(e: any)
		local v = e.value or 0
		if e.kind == "statPct" then
			if e.stat == "str" or e.stat == "mag" or e.stat == "hp" then
				(c :: any)[e.stat] += v
			end
		elseif e.kind == "defPct" then
			c.defRate += v / 2 -- 物理か魔法の片方だけに効く
		elseif e.kind == "healPct" then
			c.heal += v
		elseif e.kind == "lifesteal" then
			c.attackRate += v * w.lifesteal
		elseif e.kind == "doubleHit" then
			c.attackRate += v * w.doubleHit
		elseif e.kind == "critMultAdd" then
			c.attackRate += v * w.critMult
		elseif e.kind == "atkVsTagPct" then
			c.attackRate += v * w.tag
		elseif e.kind == "thorns" then
			c.hpRate += v * w.thorns
		elseif e.kind == "undying" then
			c.hpRate += w.undying
		end
	end
	for stat, v in Formulas.equipStatPct(item, master) do
		add({ kind = "statPct", stat = stat, value = v })
	end
	for _, id in Inventory.modifierIds(item) do
		local m = master.modifiers[id]
		if m then
			add(m.effect)
		end
	end
	local sig = if item.signatureId then master.signatures[item.signatureId] else nil
	if sig then
		add(sig.effect)
	end
	local relic = if item.relicId then master.relics[item.relicId] else nil
	if relic then
		for _, e in relic.effects do
			add(e)
		end
	end
	c.scales = c.str > 0 or c.mag > 0 or c.hp > 0 or c.heal > 0 or c.attackRate > 0 or c.hpRate > 0
	return c
end

-- その人が付けたときの戦力の増え方の見積もり（正確な値は、付けた実効値の Power.member の差）
function Power.estimate(c: Contrib, jobId: string, stats: any, master: any): number
	local w = master.K.power
	local out = c.atk + c.def * (1 + c.defRate) * w.def
	if c.scales then
		local job = master.jobs[jobId]
		local phys = job.attackType == "physical"
		local main = if phys then stats.str else stats.mag
		out += main * (if phys then c.str else c.mag)
		out += (main + c.atk) * c.attackRate
		out += stats.hp * (c.hp + c.hpRate) * w.hp
		if job.heals then
			out += stats.mag * (c.mag + c.heal) * w.heal
		end
	end
	return out
end

-- 品の素の戦力（攻撃と防御だけ。指輪とエンチャントの割合の効果は入れない）。
-- 冒険者が育っても変わらないので、商人の品ぞろえのように途中で変わると困る所で使う（D-474）
function Power.base(item: any, master: any): number
	local c = Power.contrib(item, master)
	return c.atk + c.def * master.K.power.def
end

-- 装備の戦力。0 は、戦力に入らない品（風の指輪・修練の護符など）
function Power.item(state: any, item: any, master: any): number
	local c = Power.contrib(item, master)
	local best = c.atk + c.def * (1 + c.defRate) * master.K.power.def
	if c.scales then
		for _, adv in state.adventurers do
			if Inventory.fitsJob(adv.jobId, item.baseId, master) then
				best = math.max(best, Power.estimate(c, adv.jobId, adv.baseStats, master))
			end
		end
	end
	return math.floor(best + 0.5)
end

return Power
