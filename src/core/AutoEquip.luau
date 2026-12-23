--!strict
-- 自動装備（D-120・D-231 ⑨・D-501、06章 §24）。状態を持たない関数の集合。
--   その職業に合う品（Inventory.fitsJob）のうち、戦力（Power：D-500）が一番上がる品を、武器・防具・補助から選ぶ。エンチャントも入れて比べる
--   AutoEquip.weights  最後の行き先の攻撃の種類の割合（攻略ヒントに使う。自動装備では使わない）
--   AutoEquip.plan     パーティの付け替えの提案（隊列1番から順に、倉庫の品と本人の今の装備から）
--   AutoEquip.planFor  指した人たちの付け替えの提案（パーティにいない人にも使える）
--   AutoEquip.apply    提案を適用する（呼び出し側で探索中でないことを確かめておく）

local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Party = require("./Party")
local Power = require("./Power")

local AutoEquip = {}

export type Change = { advUid: string, slot: string, from: string?, to: string }

-- 物理と魔法の重み：ダンジョンの普通のモンスターの出現の重みを攻撃の種類で分ける（D-048 の攻略ヒントと同じ割合）
function AutoEquip.weights(dungeonId: string?, master: any): (number, number)
	local d = if dungeonId then master.dungeons[dungeonId] else nil
	if d == nil then
		return 0.5, 0.5
	end
	local phys, total = 0, 0
	for _, m in d.monsters do
		local mon = master.monsters[m.id]
		total += m.weight
		if mon and mon.attackType == "physical" then
			phys += m.weight
		end
	end
	if total <= 0 then
		return 0.5, 0.5
	end
	return phys / total, (total - phys) / total
end

-- 正確に比べる候補の数。見積もり（Power.estimate）の上からこの数だけ、付けた実効値で比べ直す
local FINALISTS = 4

export type Entry = { uid: string, item: any, contrib: Power.Contrib }

-- 倉庫の品（だれも付けていない品）を枠ごとに。同じ値のときに決まった順になるよう uid の順に並べる
function AutoEquip.stock(state: any, master: any): { [string]: { Entry } }
	local out: { [string]: { Entry } } = { weapon = {}, armor = {}, sub = {} }
	for uid, item in state.equipment do
		if item.equippedBy == nil and master.equipmentBases[item.baseId] then
			local c = Power.contrib(item, master)
			table.insert(out[c.slot], { uid = uid, item = item, contrib = c })
		end
	end
	for _, list in out do
		table.sort(list, function(a, b)
			return a.uid < b.uid
		end)
	end
	return out
end

-- 戦力に出ない効き目で付けている補助は、自動では外さない（経験値の護符・特産品：D-501）
local function keepsSub(item: any, master: any): boolean
	local base = master.equipmentBases[item.baseId]
	return item.signatureId ~= nil or (base ~= nil and base.expPct ~= nil)
end

-- 1人に、職業に合う品のうち戦力が一番上がるものを枠ごとに選ぶ。taken の品は使わない。
-- 今付けている品が職業に合わなければ（魔法使いの力の指輪など）、戦力が下がっても合う品に替える
-- 戻り値：枠 → 品の uid（替える枠だけ）、付けたあとの実効値
function AutoEquip.choose(
	state: any,
	adv: any,
	stock: { [string]: { Entry } },
	taken: { [string]: boolean },
	master: any
): ({ [string]: string }, Formulas.MemberSnapshot)
	local def = Party.memberDef(state, adv, 1)
	def.equipment = table.clone(def.equipment)
	local eq: any = def.equipment
	local snap = Formulas.memberSnapshot(def, master)
	local power = Power.member(snap, master.K)
	local picks: { [string]: string } = {}
	for _, slot in Inventory.SLOTS do
		local curUid = adv.equipment[slot]
		local cur = if curUid then state.equipment[curUid] else nil
		if not (slot == "sub" and cur and keepsSub(cur, master)) then
			local ranked: { { e: Entry, v: number } } = {}
			for _, e in stock[slot] do
				if not taken[e.uid] and Inventory.fitsJob(adv.jobId, e.item.baseId, master) then
					local v = Power.estimate(e.contrib, adv.jobId, adv.baseStats, master)
					if v > 0 then
						table.insert(ranked, { e = e, v = v })
					end
				end
			end
			table.sort(ranked, function(a, b)
				if a.v ~= b.v then
					return a.v > b.v
				end
				return a.e.uid < b.e.uid
			end)
			local keep = eq[slot]
			if cur and not Inventory.fitsJob(adv.jobId, cur.baseId, master) then
				power = -math.huge
			end
			for i = 1, math.min(FINALISTS, #ranked) do
				local e = ranked[i].e
				eq[slot] = e.item
				local s2 = Formulas.memberSnapshot(def, master)
				local p2 = Power.member(s2, master.K)
				if p2 > power then
					keep, snap, power = e.item, s2, p2
					picks[slot] = e.uid
				end
			end
			eq[slot] = keep
			power = Power.member(snap, master.K) -- 合う品がなければ今のまま
		end
	end
	return picks, snap
end

-- 付け替えの提案（uids の順に選ぶ。前の人が取った品は次の人の候補から抜け、外した品は候補に戻る）
function AutoEquip.planFor(state: any, uids: { string }, master: any): { Change }
	local stock = AutoEquip.stock(state, master)
	local taken: { [string]: boolean } = {}
	local changes: { Change } = {}
	for _, advUid in uids do
		local adv = state.adventurers[advUid] -- 空き枠（Party.EMPTY）は冒険者がいない
		if adv then
			local picks = AutoEquip.choose(state, adv, stock, taken, master)
			for _, slot in Inventory.SLOTS do
				local to = picks[slot]
				if to then
					local from = adv.equipment[slot]
					taken[to] = true
					if from then
						local item = state.equipment[from]
						table.insert(stock[slot], { uid = from, item = item, contrib = Power.contrib(item, master) })
					end
					table.insert(changes, { advUid = advUid, slot = slot, from = from, to = to })
				end
			end
		end
	end
	return changes
end

-- パーティの付け替えの提案（隊列1番から）。onlyUid を渡すと、その人の分だけ（パーティに入れた瞬間：D-266）
function AutoEquip.plan(state: any, partyIndex: number, master: any, onlyUid: string?): { Change }
	local party = state.parties[partyIndex]
	if party == nil then
		return {}
	end
	if onlyUid ~= nil then
		return if table.find(party.slots, onlyUid) then AutoEquip.planFor(state, { onlyUid }, master) else {}
	end
	return AutoEquip.planFor(state, party.slots, master)
end

-- 提案を適用する（前の装備は倉庫へ。枠の数は変わらないので倉庫の空きは要らない）
function AutoEquip.apply(state: any, changes: { Change }, master: any): number
	local n = 0
	for _, c in changes do
		local adv = state.adventurers[c.advUid]
		local item = state.equipment[c.to]
		if adv and item and item.equippedBy == nil then
			if Inventory.equip(state, adv, item, master) == nil then
				n += 1
			end
		end
	end
	return n
end

return AutoEquip
