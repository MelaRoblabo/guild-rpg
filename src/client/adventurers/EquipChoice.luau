--!strict
-- 装備の選択（S-42、D-130・D-231 ⑭・D-232 ⑥）。純粋な関数（Lune でテストする）。
--   - 候補は倉庫の品だけ（他の人が付けている品は出さない）。その人が付けられる、その枠の品。
--   - 武器・防具は一括売却の比べる値の差の大きい順。
--   - 補助は種類ごとの値の差（盾＝防御、指輪＝能力の割合の%（D-345）、護符＝XP の倍率）。並びは今と同じ種類→指輪→護符、種類の中は差の大きい順。
--   - 付け替えたときの値の変化（攻撃・防御・能力・最大HP・XP）を、変わる値だけ返す（右の面）。
--   - core の関数は呼び出し側から deps で受け取る（Roblox と Lune で require の道が違うため）。

export type Deps = {
	value: (item: any, master: any) -> number?, -- Formulas.bulkSellValue
	canEquip: (jobId: string, baseId: string, master: any) -> boolean, -- Inventory.canEquip
	fitsJob: ((jobId: string, baseId: string, master: any) -> boolean)?, -- Inventory.fitsJob（D-501。渡すと、職業に合わない品を後ろに並べる）
	equipMult: (rarity: number, grade: number, itemLevel: number, K: any) -> number, -- Formulas.equipMult
	expPct: (item: any, master: any) -> number, -- Formulas.equipExpPct
	memberDef: (state: any, adv: any, slot: number) -> any, -- Party.memberDef
	snapshot: (def: any, master: any) -> any, -- Formulas.memberSnapshot
	busy: ((state: any, advUid: string) -> boolean)?, -- Party.isAdventurerBusy（wearers で探索中の人を外す）
	power: ((snap: any, K: any) -> number)?, -- Power.member（D-500。渡すと、戦力の差を付けてその順に並べる）
}

export type Candidate = {
	uid: string,
	kind: string,
	delta: number,
	ratio: number?,
	unit: string,
	power: number?,
	fits: boolean,
}

-- 品から見た、付ける人の候補（だれに付けるか）
export type Wearer = {
	uid: string,
	adv: any,
	fits: boolean, -- 職業に合うか（D-501）
	power: number, -- 付けたあとの戦力
	gain: number, -- 戦力の差
	delta: number, -- 品の値の差（EquipChoice.delta）
	ratio: number?,
}

local EquipChoice = {}

-- 補助の種類：shield／ring／amulet（武器・防具は枠の名前）
function EquipChoice.kindOf(item: any, master: any): string
	local base = master.equipmentBases[item.baseId]
	if base == nil then
		return "?"
	end
	if base.slot ~= "sub" then
		return base.slot
	end
	if base.expPct then
		return "amulet"
	elseif base.statsPct or base.stats then
		return "ring"
	end
	return "shield"
end

local function shieldDef(item: any?, master: any, deps: Deps): number
	if item == nil then
		return 0
	end
	local base = master.equipmentBases[item.baseId]
	local m = deps.equipMult(item.rarity, item.grade, item.itemLevel or 1, master.K)
	return math.floor((base.pdef or 0) * m) + math.floor((base.mdef or 0) * m)
end

local function ringStat(item: any?, stat: string, master: any, deps: Deps): number
	if item == nil then
		return 0
	end
	local base = master.equipmentBases[item.baseId]
	if base.statsPct then
		-- D-345：割合の指輪は % の整数（15 ＝ +15%）。レアリティ・グレードだけ掛かる
		local K = master.K
		local v = base.statsPct[stat]
		if v == nil then
			return 0
		end
		return math.floor(v * K.equipRarityMult[item.rarity] * (1 + K.equipGradeCoef * item.grade) * 100 + 0.5)
	end
	local v = base.stats and base.stats[stat]
	if v == nil then
		return 0
	end
	return math.floor(v * deps.equipMult(item.rarity, item.grade, item.itemLevel or 1, master.K))
end

-- 指輪の能力（割合なら statsPct、固定値なら stats）
function EquipChoice.ringStatKey(base: any): string?
	local t = base.statsPct or base.stats
	return if t then next(t) :: any else nil
end

-- 差の数字に添える単位（割合の指輪は "%"。D-345）
function EquipChoice.unit(item: any, master: any): string
	local base = master.equipmentBases[item.baseId]
	return if base and base.statsPct then "%" else ""
end

-- 品1つの差（補助は種類ごとの値。護符は ratio＝倍率も）
function EquipChoice.delta(item: any, current: any?, master: any, deps: Deps): (number, number?)
	local kind = EquipChoice.kindOf(item, master)
	if kind == "shield" then
		return shieldDef(item, master, deps) - shieldDef(current, master, deps), nil
	elseif kind == "ring" then
		local base = master.equipmentBases[item.baseId]
		local stat = EquipChoice.ringStatKey(base) :: string
		return ringStat(item, stat, master, deps) - ringStat(current, stat, master, deps), nil
	elseif kind == "amulet" then
		local now = 1 + (if current then deps.expPct(current, master) else 0)
		local new = 1 + deps.expPct(item, master)
		return new - now, new / now
	end
	local cv = if current then deps.value(current, master) or 0 else 0
	return (deps.value(item, master) or 0) - cv, nil
end

local SUB_ORDER = { ring = 2, amulet = 3, shield = 4 }

-- その枠を itemUid（nil は外す）に替えたときの戦力の差（D-500）
function EquipChoice.powerDelta(state: any, adv: any, slot: string, itemUid: string?, master: any, deps: Deps): number
	local power = deps.power :: (snap: any, K: any) -> number
	local def = deps.memberDef(state, adv, 1)
	local before = power(deps.snapshot(def, master), master.K)
	local d2 = table.clone(def)
	d2.equipment = table.clone(def.equipment)
	d2.equipment[slot] = if itemUid then state.equipment[itemUid] else nil
	return power(deps.snapshot(d2, master), master.K) - before
end

-- その品を付けられる人（探索中でない）。職業に合う人が先、その中は戦力の上がる幅の大きい順（D-505）
function EquipChoice.wearers(state: any, item: any, master: any, deps: Deps): { Wearer }
	local out: { Wearer } = {}
	local base = master.equipmentBases[item.baseId]
	if base == nil then
		return out
	end
	local power = deps.power :: (snap: any, K: any) -> number
	for uid, adv in state.adventurers do
		local away = deps.busy ~= nil and deps.busy(state, uid)
		if not away and deps.canEquip(adv.jobId, item.baseId, master) then
			local curUid = adv.equipment[base.slot]
			local current = if curUid then state.equipment[curUid] else nil
			local d, ratio = EquipChoice.delta(item, current, master, deps)
			local gain = EquipChoice.powerDelta(state, adv, base.slot, item.uid, master, deps)
			local now = power(deps.snapshot(deps.memberDef(state, adv, 1), master), master.K)
			table.insert(out, {
				uid = uid,
				adv = adv,
				fits = deps.fitsJob == nil or deps.fitsJob(adv.jobId, item.baseId, master),
				power = now + gain,
				gain = gain,
				delta = d,
				ratio = ratio,
			})
		end
	end
	table.sort(out, function(a, b)
		if a.fits ~= b.fits then
			return a.fits
		end
		if a.gain ~= b.gain then
			return a.gain > b.gain
		end
		local da = if a.ratio then a.ratio - 1 else a.delta
		local db = if b.ratio then b.ratio - 1 else b.delta
		if da ~= db then
			return da > db
		end
		if a.adv.level ~= b.adv.level then
			return a.adv.level > b.adv.level
		end
		return a.uid < b.uid
	end)
	return out
end

-- 候補（倉庫の品）を並べる
function EquipChoice.candidates(state: any, adv: any, slot: string, master: any, deps: Deps): { Candidate }
	local curUid = adv.equipment and adv.equipment[slot]
	local current = if curUid then state.equipment[curUid] else nil
	local curKind = if current then EquipChoice.kindOf(current, master) else nil
	local out: { Candidate } = {}
	for uid, item in state.equipment do
		local base = master.equipmentBases[item.baseId]
		if item.equippedBy == nil and base and base.slot == slot and deps.canEquip(adv.jobId, item.baseId, master) then
			local d, ratio = EquipChoice.delta(item, current, master, deps)
			table.insert(out, {
				uid = uid,
				kind = EquipChoice.kindOf(item, master),
				delta = d,
				ratio = ratio,
				unit = EquipChoice.unit(item, master),
				power = if deps.power then EquipChoice.powerDelta(state, adv, slot, uid, master, deps) else nil,
				fits = deps.fitsJob == nil or deps.fitsJob(adv.jobId, item.baseId, master),
			})
		end
	end
	local function rank(c: Candidate): number
		if slot ~= "sub" then
			return 0
		end
		if c.kind == curKind then
			return 1
		end
		return SUB_ORDER[c.kind] or 9
	end
	table.sort(out, function(a, b)
		if a.fits ~= b.fits then
			return a.fits -- 職業に合う品が先（D-501）
		end
		if a.power and b.power and a.power ~= b.power then
			return a.power > b.power -- 戦力の差の大きい順（D-501）
		end
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then
			return ra < rb
		end
		if a.delta ~= b.delta then
			return a.delta > b.delta
		end
		return a.uid < b.uid
	end)
	return out
end

-- 付け替えたとき（itemUid＝nil は外す）の値の変化。変わる値だけ { key, before, after }
EquipChoice.KEYS = { "atk", "pdef", "mdef", "maxHp", "mag", "agi", "dex", "expRate" }

function EquipChoice.compare(state: any, adv: any, slot: string, itemUid: string?, master: any, deps: Deps): { any }
	local def = deps.memberDef(state, adv, 1)
	local before = deps.snapshot(def, master)
	local eq = table.clone(def.equipment)
	if itemUid then
		local e = state.equipment[itemUid]
		eq[slot] = {
			baseId = e.baseId,
			rarity = e.rarity,
			grade = e.grade,
			itemLevel = e.itemLevel,
			modifierIds = e.modifierIds,
			signatureId = e.signatureId,
			relicId = e.relicId, -- レリックの倍率・効果も比べる値に入れる（D-444）
		}
	else
		eq[slot] = nil
	end
	local d2 = table.clone(def)
	d2.equipment = eq
	local after = deps.snapshot(d2, master)
	local out = {}
	for _, k in EquipChoice.KEYS do
		if before[k] ~= after[k] then
			table.insert(out, { key = k, before = before[k], after = after[k] })
		end
	end
	return out
end

return EquipChoice
