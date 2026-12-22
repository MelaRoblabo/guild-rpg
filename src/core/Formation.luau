--!strict
-- 編成の手助け（D-463）。状態を持たない関数の集合。
--   Formation.swap     ほかのパーティの人を入れる。押し出された人はその人の元の隊列へ移る（両方のパーティが待機中のとき）
--   Formation.best     おまかせ編成（Best Party）の隊列。このパーティの人と控えの人から、強い順に4人を選ぶ
--                      強さ＝自動装備したあとの攻撃力＋最大HP（その人に一番良い武器・防具を、倉庫の品と本人の装備から付けた値）
--                      4人の中に回復役（job.heals）がいなければ、候補の回復役でいちばん強い人を4人目と入れ替える（D-495）
--                      並び：最大HP の高い人ほど狙われやすい隊列（被弾の重み hitWeights の大きい順：D-005）
--                      ほかのパーティの人は候補に入れない（知らないうちにほかのパーティが弱くならないように）
--   Formation.preview  おまかせ編成の隊列と、そのあとの自動装備の提案（画面で差を見せる・命令で当てる）

local AutoEquip = require("./AutoEquip")
local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Party = require("./Party")

local Formation = {}

-- パーティに職業系統（job.line）ごとに誰がいるか（D-495）。戻り値は 系統 → 隊列の順の uid
function Formation.lineMembers(state: any, partyIndex: number, master: any): { [string]: { string } }
	local out: { [string]: { string } } = {}
	local p = state.parties[partyIndex]
	if p == nil then
		return out
	end
	for slot = 1, Party.SIZE do
		local uid = p.slots[slot]
		local adv = state.adventurers[uid]
		local job = adv and master.jobs[adv.jobId]
		if job then
			out[job.line] = out[job.line] or {}
			table.insert(out[job.line], uid)
		end
	end
	return out
end

-- その職業の人が入ると、パーティにいない職業系統が埋まるか（D-495。誰もいないパーティでは false）
function Formation.fillsLine(state: any, partyIndex: number, jobId: string, master: any): boolean
	local members = Formation.lineMembers(state, partyIndex, master)
	local job = master.jobs[jobId]
	return job ~= nil and next(members) ~= nil and members[job.line] == nil
end

-- ほかのパーティ（otherIndex の隊列 otherSlot）にいる uid を、partyIndex の隊列 slot へ入れる。失敗はエラーの語を返す
function Formation.swap(state: any, partyIndex: number, slot: number, uid: string): string?
	local p = state.parties[partyIndex]
	if p == nil then
		return "PARTY_NOT_FOUND"
	end
	if slot < 1 or slot > Party.SIZE then
		return "INVALID_SLOT"
	end
	if state.adventurers[uid] == nil then
		return "ADVENTURER_NOT_FOUND"
	end
	local otherIndex, otherSlot = Party.find(state, uid)
	if otherIndex == nil or otherSlot == nil or otherIndex == partyIndex then
		return "NOT_IN_OTHER_PARTY"
	end
	if Party.isBusy(state, partyIndex) then
		return "PARTY_BUSY"
	end
	if Party.isBusy(state, otherIndex) then
		return "OTHER_PARTY_BUSY"
	end
	local q = state.parties[otherIndex]
	q.slots[otherSlot] = p.slots[slot] -- 押し出された人（空きなら空き）は元の隊列へ
	p.slots[slot] = uid
	Party.fixLeader(state, partyIndex)
	Party.fixLeader(state, otherIndex)
	return nil
end

local function itemDef(e: any): any
	return {
		baseId = e.baseId,
		rarity = e.rarity,
		grade = e.grade,
		itemLevel = e.itemLevel,
		modifierIds = e.modifierIds,
		modifierValue = e.modifierValue,
		signatureId = e.signatureId,
		relicId = e.relicId,
	}
end

-- 自動装備したあとの強さ（攻撃力＋最大HP）と最大HP。武器・防具は倉庫の品と本人の装備から一番良いもの（ほかの人との取り合いは見ない）
local function strength(
	state: any,
	adv: any,
	free: { string },
	wPhys: number,
	wMag: number,
	master: any
): (number, number)
	local def = Party.memberDef(state, adv, 1)
	local eq = table.clone(def.equipment)
	for _, slotName in { "weapon", "armor" } do
		local cur = adv.equipment[slotName]
		local best = cur
		local bestScore = if cur then AutoEquip.score(state.equipment[cur], slotName, wPhys, wMag, master) else -1
		for _, uid in free do
			local item = state.equipment[uid]
			local base = master.equipmentBases[item.baseId]
			if base and base.slot == slotName and Inventory.canEquip(adv.jobId, item.baseId, master) then
				local sc = AutoEquip.score(item, slotName, wPhys, wMag, master)
				if sc > bestScore then
					best, bestScore = uid, sc
				end
			end
		end
		if best and best ~= cur then
			eq[slotName] = itemDef(state.equipment[best])
		end
	end
	def.equipment = eq
	local snap = Formulas.memberSnapshot(def, master)
	return snap.atk + snap.maxHp, snap.maxHp
end

-- おまかせ編成の隊列（1〜4。足りなければ狙われにくい隊列から空き）
function Formation.best(state: any, partyIndex: number, master: any): { string }?
	local p = state.parties[partyIndex]
	if p == nil then
		return nil
	end
	local wPhys, wMag = AutoEquip.weights(p.lastDungeonId, master)
	local free = {}
	for uid, item in state.equipment do
		if item.equippedBy == nil then
			table.insert(free, uid)
		end
	end
	table.sort(free)
	local cands = {}
	for uid, adv in state.adventurers do
		local idx = Party.find(state, uid)
		if idx == nil or idx == partyIndex then
			local power, hp = strength(state, adv, free, wPhys, wMag, master)
			table.insert(
				cands,
				{ uid = uid, power = power, hp = hp, level = adv.level, heals = master.jobs[adv.jobId].heals == true }
			)
		end
	end
	table.sort(cands, function(a, b)
		if a.power ~= b.power then
			return a.power > b.power
		end
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.uid < b.uid
	end)
	local picked = {}
	for i = 1, math.min(Party.SIZE, #cands) do
		picked[i] = cands[i]
	end
	-- 回復役がいなければ、候補の回復役でいちばん強い人を4人目（いちばん弱い人）と入れ替える（D-495）
	local hasHealer = false
	for _, c in picked do
		hasHealer = hasHealer or c.heals
	end
	if not hasHealer then
		for i = Party.SIZE + 1, #cands do
			if cands[i].heals then
				picked[Party.SIZE] = cands[i]
				break
			end
		end
	end
	-- 最大HP の高い人ほど狙われやすい隊列へ
	table.sort(picked, function(a, b)
		if a.hp ~= b.hp then
			return a.hp > b.hp
		end
		return a.uid < b.uid
	end)
	local order = {}
	for slot = 1, Party.SIZE do
		order[slot] = slot
	end
	local w = master.K.hitWeights
	table.sort(order, function(a, b)
		if w[a] ~= w[b] then
			return w[a] > w[b]
		end
		return a < b
	end)
	local slots = Party.newSlots()
	for i, c in picked do
		slots[order[i]] = c.uid
	end
	return slots
end

-- おまかせ編成を当てたときの隊列と、そのあとの自動装備の提案。何も変わらなければ nil
function Formation.preview(state: any, partyIndex: number, master: any): ({ string }?, { AutoEquip.Change })
	local slots = Formation.best(state, partyIndex, master)
	local p = state.parties[partyIndex]
	if slots == nil or p == nil then
		return nil, {}
	end
	-- 隊列だけ差し替えた見かけの状態で、自動装備の提案を出す
	local parties = table.clone(state.parties)
	parties[partyIndex] = table.clone(p)
	parties[partyIndex].slots = slots
	local fake = setmetatable({ parties = parties }, { __index = state })
	local changes = AutoEquip.plan(fake, partyIndex, master)
	local same = true
	for slot = 1, Party.SIZE do
		if slots[slot] ~= p.slots[slot] then
			same = false
		end
	end
	if same and #changes == 0 then
		return nil, {}
	end
	return slots, changes
end

return Formation
