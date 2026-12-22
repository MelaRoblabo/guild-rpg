--!strict
-- 伝説の鍛冶屋の画面の中身を決める（D-484・D-485）。純粋な関数（Lune でテストする）。
--   一覧の並び、見せる能力値とグレードを上げた後の値、大成功〜大失敗の割合、打てない理由。

local SmithView = {}

export type Deps = {
	equipMult: (rarity: number, grade: number, itemLevel: number, K: any) -> number,
	relicAtkMult: (item: any, master: any) -> number,
	statPct: (item: any, master: any) -> { [string]: number },
	expPct: (item: any, master: any) -> number,
}

export type Row = { uid: string, item: any, adv: any? }
export type Value = { key: string, now: number, next: number?, pct: boolean }
export type Block = "onTheWay" | "noItem" | "gradeMax" | "leaving" | "stones" | "gold"

local SLOTS = { "weapon", "armor", "sub" }

-- 身につけている装備：パーティの順・隊列の順・武器→防具→補助。どのパーティにもいない人の分はその後
local function equipped(view: any): { Row }
	local out: { Row } = {}
	local seen: { [string]: boolean } = {}
	local function add(uid: string)
		local adv = view.adventurers[uid]
		if adv == nil or seen[uid] then
			return
		end
		seen[uid] = true
		for _, slot in SLOTS do
			local eq = adv.equipment and adv.equipment[slot]
			local item = if eq then view.equipment[eq] else nil
			if item then
				table.insert(out, { uid = eq, item = item, adv = adv })
			end
		end
	end
	for _, party in view.parties or {} do
		for _, uid in party.slots do
			add(uid)
		end
	end
	local rest = {}
	for uid in view.adventurers do
		if not seen[uid] then
			table.insert(rest, uid)
		end
	end
	table.sort(rest)
	for _, uid in rest do
		add(uid)
	end
	return out
end

-- 倉庫の装備：レアリティ・グレード・アイテムレベルの高い順
local function stored(view: any): { Row }
	local out: { Row } = {}
	for uid, item in view.equipment do
		if item.equippedBy == nil then
			table.insert(out, { uid = uid, item = item, adv = nil })
		end
	end
	table.sort(out, function(a, b)
		local x, y = a.item, b.item
		if x.rarity ~= y.rarity then
			return x.rarity > y.rarity
		elseif x.grade ~= y.grade then
			return x.grade > y.grade
		elseif (x.itemLevel or 1) ~= (y.itemLevel or 1) then
			return (x.itemLevel or 1) > (y.itemLevel or 1)
		end
		return a.uid < b.uid
	end)
	return out
end

function SmithView.rows(view: any, tab: string): { Row }
	return if tab == "equipped" then equipped(view) else stored(view)
end

-- そのグレードのときの、品の一番大きい能力値（武器は攻撃力、防具は物理・魔法の高い方、補助は種類ごと）
local function valueAt(item: any, grade: number, master: any, deps: Deps): (string?, number, boolean)
	local base = master.equipmentBases[item.baseId]
	if base == nil then
		return nil, 0, false
	end
	local it = table.clone(item)
	it.grade = grade
	local mult = deps.equipMult(it.rarity, grade, it.itemLevel or 1, master.K)
	if base.atk then
		return "ATK", math.floor(base.atk * mult * deps.relicAtkMult(it, master)), false
	end
	if base.pdef or base.mdef then
		local p, m = base.pdef or 0, base.mdef or 0
		return if p >= m then "DEF" else "MDEF", math.floor(math.max(p, m) * mult), false
	end
	local key: string?, best = nil, 0
	for k, v in base.stats or {} do
		if v > best or (v == best and (key == nil or k < key)) then
			key, best = k, v
		end
	end
	if key then
		return string.upper(key), math.floor(best * mult), false
	end
	for k, v in deps.statPct(it, master) do
		if v > best or (v == best and (key == nil or k < key)) then
			key, best = k, v
		end
	end
	if key then
		return string.upper(key), math.floor(best * 100 + 0.5), true
	end
	if base.expPct then
		return "XP", math.floor(deps.expPct(it, master) * 100 + 0.5), true
	end
	return nil, 0, false
end

-- 今の値と、1つ上げた後の値（もう上げられなければ next は nil）
function SmithView.value(item: any, master: any, deps: Deps): Value?
	local key, now, pct = valueAt(item, item.grade, master, deps)
	if key == nil then
		return nil
	end
	local next: number? = nil
	if item.grade < master.K.smith.maxGrade then
		local _, n = valueAt(item, item.grade + 1, master, deps)
		next = n
	end
	return { key = key, now = now, next = next, pct = pct }
end

-- 割合（%）。四捨五入しても合計が 100 になるよう、失敗を残りにする
function SmithView.percents(quote: any): { great: number, success: number, fail: number, down: number }
	local function pc(v: number): number
		return math.floor(v * 100 + 0.5)
	end
	local great, success, down = pc(quote.great), pc(quote.success), pc(quote.down)
	return { great = great, success = success, down = down, fail = 100 - great - success - down }
end

-- 打てない理由（打てるなら nil）。presence は Game.query.smithPresence の1つ、quote は Game.query.forgeQuote
function SmithView.blocked(presence: any, item: any?, quote: any?, gold: number, stones: number): Block?
	if presence.phase ~= "here" then
		return "onTheWay"
	elseif presence.left < 1 then
		return "leaving"
	elseif item == nil then
		return "noItem"
	elseif quote == nil then
		return "gradeMax"
	elseif stones < quote.stones then
		return "stones"
	elseif gold < quote.gold then
		return "gold"
	end
	return nil
end

return SmithView
