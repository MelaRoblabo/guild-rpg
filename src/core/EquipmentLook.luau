--!strict
-- 装備の見た目（名前と絵。D-254・D-426、06章 §4.1・§4.2）。強さには関わらない。
-- 入手したダンジョンの段（itemLevel）をまとめた素材の段と、レアリティ（エピック以上は銘入り）と、品ごとの種類で見た目を選ぶ。

local EquipmentLook = {}

-- 段（1 から）。指輪・護符は段を大きくまとめる
function EquipmentLook.band(baseId: string, itemLevel: number, master: any): number
	local base = master.equipmentBases[baseId]
	local K = master.K
	local per = if base and base.kind == "accessory" then K.equipLookAccessoryTiersPerBand else K.equipLookTiersPerBand
	return math.max(1, math.ceil(itemLevel / per))
end

-- 品の見た目の種類（1〜equipLookVariants。D-426）。乱数は使わず、品が持つ look（旅の商人の品）か、
-- 通し番号（uid "eq_<N>" の N）から N mod 種類の数 + 1 で決める。uid は変わらないので、開封から倉庫・装備までずっと同じ
function EquipmentLook.variant(item: any, master: any): number
	local n = master.K.equipLookVariants or 1
	local v = item.look
	if type(v) ~= "number" then
		local num = if type(item.uid) == "string" then tonumber(string.match(item.uid, "(%d+)$")) else nil
		v = if num then num % n + 1 else 1
	end
	return math.clamp(math.floor(v), 1, n)
end

-- 品の見た目（EquipmentLooks の行）。表にない段は一番近い下の段を使う。表にない種類は種類1を使う。見つからなければ nil
function EquipmentLook.of(item: any, master: any): any?
	local bands = master.equipmentLooks[item.baseId]
	if bands == nil then
		return nil
	end
	local band = EquipmentLook.band(item.baseId, item.itemLevel or 1, master)
	local named = (item.rarity or 1) >= master.K.equipLookNamedMinRarity
	local v = EquipmentLook.variant(item, master)
	for b = band, 1, -1 do
		local slot = bands[b]
		if slot then
			local look = if named then slot.named[v] or slot.named[1] else nil
			look = look or slot.normal[v] or slot.normal[1]
			if look then
				return look
			end
		end
	end
	return nil
end

-- 品の英語名（見た目がなければ基本アイテムの名前）
function EquipmentLook.nameEn(item: any, master: any): string
	-- 特産品（D-411）は特産品の名前
	local sig = if item.signatureId and master.signatures then master.signatures[item.signatureId] else nil
	if sig then
		return sig.nameEn
	end
	-- レリック（D-444）はレリックの名前
	local relic = if item.relicId and master.relics then master.relics[item.relicId] else nil
	if relic then
		return relic.nameEn
	end
	local look = EquipmentLook.of(item, master)
	if look then
		return look.nameEn
	end
	local base = master.equipmentBases[item.baseId]
	return if base then base.nameEn else item.baseId
end

-- 品の画像（なければ nil）
function EquipmentLook.image(item: any, master: any): string?
	local look = EquipmentLook.of(item, master)
	local images = master.images
	if look == nil or images == nil or images.equipment == nil then
		return nil
	end
	return images.equipment[look.id]
end

return EquipmentLook
