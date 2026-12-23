--!strict
-- 倉庫・装備の付け外し・売却・保護（ゲーム仕様書06章 §4・§6、Q-020）

local Formulas = require("./Formulas")

local Inventory = {}

local SLOTS = { "weapon", "armor", "sub" }
Inventory.SLOTS = SLOTS

-- 倉庫の使用量＝誰も装備していない装備の数（Q-020）
function Inventory.warehouseUsage(state: any): number
	local n = 0
	for _, e in state.equipment do
		if e.equippedBy == nil then
			n += 1
		end
	end
	return n
end

function Inventory.warehouseFree(state: any): number
	return state.expansions.warehouseSize - Inventory.warehouseUsage(state)
end

function Inventory.addItem(state: any, itemId: string, count: number)
	state.items[itemId] = (state.items[itemId] or 0) + count
end

-- アイテムを手に入れる。売却用アイテム（素材）は常にその場で売り、items に入れない（D-167）
-- 売って得たゴールドを返す（売らなかったら 0）
-- sellMult：目利き（D-314）で売却額に掛ける値。省略時 1
function Inventory.gainItem(state: any, itemId: string, count: number, master: any, sellMult: number?): number
	local item = master.items[itemId]
	if item and item.kind == "sellable" then
		local gold = math.floor(item.sellPrice * count * (sellMult or 1))
		state.gold += gold
		state.stats.goldFromSales = (state.stats.goldFromSales or 0) + gold
		return gold
	end
	Inventory.addItem(state, itemId, count)
	return 0
end

local NO_MODIFIERS: { string } = table.freeze({})

-- 装備のエンチャントの ID の並び（D-410：レアリティで数が変わる。同じ系統は重ねない）。なければ空
function Inventory.modifierIds(item: any): { string }
	return if item and item.modifierIds then item.modifierIds else NO_MODIFIERS
end

-- 一番ランクの高いエンチャント（同じなら先のもの）の行。名前の前に付ける語・演出に使う。なければ nil
function Inventory.topModifier(item: any, master: any): any?
	local top = nil
	for _, id in Inventory.modifierIds(item) do
		local m = master.modifiers[id]
		if m and (top == nil or m.tier > top.tier) then
			top = m
		end
	end
	return top
end

-- エンチャントのランクの一番上（1〜3：D-313）。なければ 0
function Inventory.enchantTier(item: any, master: any): number
	local m = Inventory.topModifier(item, master)
	return if m then m.tier else 0
end

-- 装備を新しく作って倉庫に入れる
function Inventory.newEquipment(state: any, fields: any): any
	local uid = `eq_{state.nextUid}`
	state.nextUid += 1
	local e = {
		uid = uid,
		baseId = fields.baseId,
		rarity = fields.rarity,
		grade = fields.grade,
		itemLevel = fields.itemLevel,
		modifierIds = if fields.modifierIds and #fields.modifierIds > 0 then table.clone(fields.modifierIds) else nil, -- D-410
		modifierValue = fields.modifierValue,
		signatureId = fields.signatureId, -- 特産品（D-411）
		relicId = fields.relicId, -- レリック（D-444）
		look = fields.look, -- 見た目の種類（D-426）。旅の商人の品だけが持つ。ほかは uid から決まる（EquipmentLook.variant）
		equippedBy = nil,
		locked = false,
	}
	state.equipment[uid] = e
	return e
end

-- 職業が装備できるか
function Inventory.canEquip(jobId: string, baseId: string, master: any): boolean
	local job = master.jobs[jobId]
	local base = master.equipmentBases[baseId]
	if not job or not base then
		return false
	end
	return table.find(job.equipKinds, base.kind) ~= nil
end

-- 職業に合う品か（D-501）：付けられて、主な効果がその系統の役に立つ（EquipmentBases の fitLines。省略は付けられる職業すべて）
function Inventory.fitsJob(jobId: string, baseId: string, master: any): boolean
	if not Inventory.canEquip(jobId, baseId, master) then
		return false
	end
	local lines = master.equipmentBases[baseId].fitLines
	return lines == nil or table.find(lines, master.jobs[jobId].line) ~= nil
end

-- 冒険者に装備させる（前の装備は倉庫へ）。エラーコードを返す（成功時 nil）
function Inventory.equip(state: any, adv: any, item: any, master: any): string?
	if item.equippedBy ~= nil and item.equippedBy ~= adv.uid then
		return "ITEM_EQUIPPED"
	end
	if not Inventory.canEquip(adv.jobId, item.baseId, master) then
		return "JOB_CANNOT_EQUIP"
	end
	local slot = master.equipmentBases[item.baseId].slot
	local prev = adv.equipment[slot]
	if prev and state.equipment[prev] then
		state.equipment[prev].equippedBy = nil
	end
	adv.equipment[slot] = item.uid
	item.equippedBy = adv.uid
	return nil
end

function Inventory.unequip(state: any, adv: any, slot: string): string?
	local uid = adv.equipment[slot]
	if uid == nil then
		return "SLOT_EMPTY"
	end
	if Inventory.warehouseFree(state) < 1 then
		return "WAREHOUSE_FULL"
	end
	state.equipment[uid].equippedBy = nil
	adv.equipment[slot] = nil
	return nil
end

-- 06章 §17：開封結果からの一括売却で売る装備か（D-167, D-175, D-207）
-- 「弱い」＝その枠（武器・防具）で付けられる冒険者が1人以上いて、全員がその枠に装備していて、
-- 全員の今の装備より比べる値が低い。修飾語つきも弱ければ売る（D-207）。
-- 保護中・装備中・商人で買ったもの・補助は売らない。
-- gain：付けたら上がる戦力（Power.gain）。渡すと、エンチャントなどで戦力が上がる人がいる品も売らない（D-505）
export type Gain = (state: any, adv: any, item: any, master: any) -> number
function Inventory.isWeakForBulkSell(state: any, item: any, master: any, gain: Gain?): boolean
	-- レリック（D-444）は一括売却しない（1つしか手に入らない）
	if item.locked or item.equippedBy ~= nil or item.fromMerchant or item.relicId then
		return false
	end
	local value = Formulas.bulkSellValue(item, master)
	if value == nil then
		return false -- 補助は対象外
	end
	local slot = master.equipmentBases[item.baseId].slot
	local wearers = 0
	for _, adv in state.adventurers do
		if Inventory.canEquip(adv.jobId, item.baseId, master) then
			wearers += 1
			local curUid = adv.equipment[slot]
			local cur = if curUid then state.equipment[curUid] else nil
			if cur == nil then
				return false -- その枠が空いている冒険者がいれば売らない（D-175）
			end
			local curValue = Formulas.bulkSellValue(cur, master)
			if curValue == nil or value >= curValue then
				return false
			end
			if gain and gain(state, adv, item, master) > 0 then
				return false
			end
		end
	end
	return wearers > 0
end

-- 06章 §17：開封結果の uid のうち一括売却で売るもの（D-207）。BulkSell と bulkSellPreview が同じ判定を使う
-- もう無い品（売った・自動売却された）と重複は飛ばす。並びは渡された順
function Inventory.bulkSellTargets(
	state: any,
	equipmentUids: { string },
	master: any,
	gain: Gain?
): ({ string }, number)
	local targets = {}
	local seen = {}
	local gold = 0
	for _, uid in equipmentUids do
		local e = state.equipment[uid]
		if e and not seen[uid] and Inventory.isWeakForBulkSell(state, e, master, gain) then
			seen[uid] = true
			table.insert(targets, uid)
			gold += Inventory.equipmentSellPrice(e, master)
		end
	end
	return targets, gold
end

-- 06章 §6：売却価格
function Inventory.equipmentSellPrice(item: any, master: any): number
	local K = master.K
	local base = master.equipmentBases[item.baseId]
	return math.floor(
		base.sellPrice
			* K.sellRarityMult[item.rarity]
			* (1 + K.sellGradeCoef * item.grade)
			* K.equipTierMult ^ ((item.itemLevel or 1) - 1)
	)
end

return Inventory
