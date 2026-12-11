--!strict
-- 宝箱の中身の抽選と開封（ゲーム仕様書06章 §3、D-015、D-058、Q-011、Q-020、D-408・D-409）
-- 中身は開封時に抽選する（D-015）。装備の数は箱の格（ランク）で決まる（D-409 ①）。乱数の消費順：
--   各装備（1段上の判定：上げられるときだけ → 基本 → グレード → エンチャントの数 → 1つごとにランク・種類：D-313・D-410）
--   → 追加（売却用/ゴールド）→ 売却用の種類 → ポーション判定 → ポーションの種類 → 転職ポーションの職業
--   → （天井のときだけ）寄せる品の基本 → グレード・エンチャントの引き直し（D-409 ②）

local ChestFx = require("./ChestFx")
local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Party = require("./Party")
local Rng = require("./Rng")

local Chest = {}

local function weightOf(e: any): number
	return e.weight
end

local function uniform(e: any): number
	local _ = e
	return 1
end

-- グレードとエンチャントを引く。エンチャントの数はレアリティで決まる（D-410）。1つごとにランクを引き、
-- そのランクの系統のうち、まだ付いていない系統から等確率で1つ（D-313。値は段ごとに1つなので持たない）
local function rollAffixes(rarity: number, rng: Rng.Rng, master: any): (number, { string }?)
	local K = master.K
	local grade = rng:pickWeighted(K.gradeWeights, weightOf).grade
	local count = rng:pickWeighted(K.enchantCountWeights[rarity], weightOf).count
	if count <= 0 then
		return grade, nil
	end
	local ids = {}
	local used = {}
	for _ = 1, count do
		local tier = rng:pickWeighted(K.enchantTierWeights, weightOf).tier
		local pool = {}
		for _, id in master.modifiersByTier[tier] or {} do
			if not used[master.modifiers[id].family] then
				table.insert(pool, id)
			end
		end
		if #pool > 0 then
			local id = rng:pickWeighted(pool, uniform)
			used[master.modifiers[id].family] = true
			table.insert(ids, id)
		end
	end
	return grade, if #ids > 0 then ids else nil
end

-- 種類の寄せ（D-409 ③）：基本ごとの重み ＝ chestBaseWeightFloor ＋ chestBaseWeightPerAdventurer × その基本を付けられる所属の人数
function Chest.baseWeights(state: any, master: any): { [string]: number }
	local K = master.K
	local out = {}
	for _, b in master.raw.EquipmentBases do
		local n = 0
		for _, adv in state.adventurers do
			if Inventory.canEquip(adv.jobId, b.id, master) then
				n += 1
			end
		end
		out[b.id] = K.chestBaseWeightFloor + K.chestBaseWeightPerAdventurer * n
	end
	return out
end

-- 1個の装備を抽選する（倉庫には入れない）。baseWeights（Chest.baseWeights）を省くと基本は等確率（旅の商人など）
function Chest.rollEquipment(
	rank: number,
	dungeon: any,
	rng: Rng.Rng,
	master: any,
	baseWeights: { [string]: number }?
): any
	local candidates = {}
	for _, b in master.raw.EquipmentBases do
		if b.minRarity <= rank then
			table.insert(candidates, b)
		end
	end
	local base
	if baseWeights then
		local w = baseWeights
		base = rng:pickWeighted(candidates, function(e: any): number
			return w[e.id] or 0
		end)
	else
		base = rng:pickWeighted(candidates, uniform)
	end
	local grade, modifierIds = rollAffixes(rank, rng, master)
	return {
		baseId = base.id,
		rarity = rank,
		grade = grade,
		itemLevel = dungeon.tier,
		modifierIds = modifierIds,
	}
end

-- 表（[ランク] = 重み）にある一番上のランク
function Chest.topRank(weights: { number }): number
	local top = 1
	for r, w in weights do
		if w > 0 and r > top then
			top = r
		end
	end
	return top
end

export type RollOptions = {
	maxRank: number?, -- 1段上げられる上限（その山の表の一番上。省くと上げない）
	baseWeights: { [string]: number }?, -- 種類の寄せ（D-409 ③）
	signatures: { any }?, -- そのダンジョンの特産品（D-411）。普通の山の箱だけ。省くと出ない
}

-- 1箱の中身を抽選する。装備の数とレアリティは箱の格（rank）で決まる（D-409 ①）：
--   数 ＝ equipmentCountByRank[rank]、各装備のレアリティ ＝ rank か、rarityUpChanceByRank[rank] の確率で rank + 1（maxRank まで）
function Chest.rollContents(rank: number, dungeon: any, rng: Rng.Rng, master: any, opts: RollOptions?): any
	local K = master.K
	local L = master.raw.LootTables.chest
	local o: RollOptions = opts or {}
	local maxRank = o.maxRank or rank
	local contents = { equipment = {}, items = {}, gold = 0 }
	local count = L.equipmentCountByRank[rank]
	local upChance = L.rarityUpChanceByRank[rank]
	for _ = 1, count do
		local rarity = rank
		if rank < maxRank and upChance > 0 and rng:chance(upChance) then
			rarity = rank + 1
		end
		local item = Chest.rollEquipment(rarity, dungeon, rng, master, o.baseWeights)
		-- 特産品（D-411）：1個ごとに signatureChance で、ふつうの品の代わりに特産品（基本だけ替える。レアリティ・グレード・エンチャントはそのまま）
		local sigs = o.signatures
		if sigs and #sigs > 0 and K.signatureChance > 0 and rng:chance(K.signatureChance) then
			local sig = rng:pickWeighted(sigs, uniform)
			item.baseId = sig.baseId
			item.signatureId = sig.id
		end
		table.insert(contents.equipment, item)
	end
	local extra = rng:pickWeighted(L.extraWeights, weightOf).id
	if extra == "sellable" then
		local itemId = rng:pickWeighted(dungeon.sellableItems, weightOf).id
		contents.items[itemId] = (contents.items[itemId] or 0) + 1
	else
		contents.gold = math.floor(dungeon.battleReward.gold * L.goldMult * K.sellRarityMult[rank])
	end
	if rank >= L.potionMinRank and rng:chance(K.potionChanceRarePlus) then
		local kind = rng:pickWeighted(K.potionKindWeights, weightOf).id
		local itemId
		if kind == "job_change" then
			local jobId = rng:pickWeighted(dungeon.jobPotionTargets, uniform)
			itemId = "itm_potion_job_" .. string.gsub(jobId, "^job_", "")
		elseif kind == "appearance_change" then
			itemId = "itm_potion_appearance_change"
		else
			itemId = "itm_potion_appearance_keep"
		end
		contents.items[itemId] = (contents.items[itemId] or 0) + 1
	end
	return contents
end

-- 天井（D-409 ②）で寄せる品を作る（倉庫には入れない）。
--   全パーティの人 × 付けられる基本（このレアリティで出るもの）の組から1つ選び、開封の演出の門（ChestFx.passes）を
--   通るまでグレード・エンチャントを引き直す（最大 lootPityRerolls 回）。通らなければ価値点が一番高いもの。組がなければ nil
function Chest.pityItem(
	state: any,
	rarity: number,
	dungeon: any,
	baselines: { [string]: number },
	rng: Rng.Rng,
	master: any
): any?
	local cands = {}
	for _, p in state.parties do
		for _, uid in p.slots do
			local adv = if uid ~= Party.EMPTY then state.adventurers[uid] else nil
			if adv then
				for _, b in master.raw.EquipmentBases do
					if b.minRarity <= rarity and Inventory.canEquip(adv.jobId, b.id, master) then
						table.insert(cands, b)
					end
				end
			end
		end
	end
	if #cands == 0 then
		return nil
	end
	local base = rng:pickWeighted(cands, uniform)
	local best, bestValue = nil, -math.huge
	for _ = 1, master.K.lootPityRerolls do
		local grade, modifierIds = rollAffixes(rarity, rng, master)
		local item =
			{ baseId = base.id, rarity = rarity, grade = grade, itemLevel = dungeon.tier, modifierIds = modifierIds }
		local v = ChestFx.value(item, master)
		if v > bestValue then
			best, bestValue = item, v
		end
		if ChestFx.passes(state, item, baselines, master) then
			return item
		end
	end
	return best
end

-- 宝箱の保管（D-084, D-166）：倉庫とは別に「宝箱の山×ランクごとの数」だけを持つ。上限なし
-- state.chests[pileKey] = { ランク1の数, …, 最上位ランクの数 }（長さは出た最上位ランクまで。D-085）
-- 宝箱の山の鍵（pileKey）：普通のダンジョンの宝箱は dungeonId、特別な宝箱は "special:<種類>"（D-166, D-171）
-- レアリティが増えたら、足りない分を0で伸ばす
Chest.SPECIAL_PREFIX = "special:"

function Chest.isSpecialPile(pileKey: string): boolean
	return string.sub(pileKey, 1, #Chest.SPECIAL_PREFIX) == Chest.SPECIAL_PREFIX
end

Chest.RARE_PREFIX = "special:rare:"

-- 踏破している一番深いダンジョン（tier が最大。同じ tier はダンジョンの並び順で先のもの）。なければ nil
function Chest.deepestCleared(state: any, master: any): any?
	local best = nil
	for _, d in master.dungeonList do
		if state.clearedDungeons[d.id] and (best == nil or d.tier > best.tier) then
			best = d
		end
	end
	return best
end

-- 基準のダンジョン：踏破している一番深いダンジョン。まだどこも踏破していなければ一番浅いダンジョン（並びの先頭＝古い墓地：D-187）
-- 特別な宝箱・レアダンジョン・レイド・旅の商人・報酬のゴールド（D-190）で使う
function Chest.baseDungeon(state: any, master: any): any
	return Chest.deepestCleared(state, master) or master.dungeonList[1]
end

-- 宝箱の山を開けるときの中身の表（D-166, D-171, D-185。06章 §19）。開けられない山なら nil
--   dungeon：中身（基本・素材・ゴールド）とアイテムレベルを決めるダンジョン
--   rarityWeights：その山のレアリティの表（[ランク] = 重み）。開封演出の段（D-317：その山の中での上位割合）に使う
--   普通の山（dungeonId）           → そのダンジョンと、その chestRarityWeights
--   special:rare:<相当するダンジョン> → そのダンジョンと、その chestRarityWeights（アイテムレベルも相当するダンジョン：D-187）
--   special:<種類>（SpecialChests）  → 開けたときの基準のダンジョン（D-171, D-187）と、行の rarityWeights
-- レイドの宝箱の表（D-412）：段位 rank で倒した宝箱。rankTables の fromRank 以下で一番後ろの表（なければ rarityWeights）
function Chest.raidWeights(rank: number, master: any): { number }
	local row = master.specialChests["special:raid"]
	local weights = row.rarityWeights
	for _, t in row.rankTables or {} do
		if rank >= t.fromRank then
			weights = t.rarityWeights
		end
	end
	return weights
end

-- レイドの宝箱のダンジョン（D-412）：基準のダンジョンから、最後に倒した段位の floor((段位−1) ÷ raidRankItemLevelEvery) だけ深い所（最後まで）
function Chest.raidDungeon(state: any, master: any): any
	local base = Chest.baseDungeon(state, master)
	local last = math.max(1, (state.raidRank or 1) - 1)
	local deeper = math.floor((last - 1) / master.K.raidRankItemLevelEvery)
	local list = master.dungeonList
	local index = table.find(list, base) or 1
	return list[math.min(index + deeper, #list)]
end

function Chest.pileSource(pileKey: string, state: any, master: any): { dungeon: any, rarityWeights: { number } }?
	if not Chest.isSpecialPile(pileKey) then
		local d = master.dungeons[pileKey]
		return if d then { dungeon = d, rarityWeights = d.chestRarityWeights } else nil
	end
	if string.sub(pileKey, 1, #Chest.RARE_PREFIX) == Chest.RARE_PREFIX then
		local d = master.dungeons[string.sub(pileKey, #Chest.RARE_PREFIX + 1)]
		return if d then { dungeon = d, rarityWeights = d.chestRarityWeights } else nil
	end
	local row = master.specialChests[pileKey]
	if row == nil or row.rarityTable == nil then
		return nil
	end
	if pileKey == "special:raid" then
		-- レイドの段位（D-412）：最後に倒した段位の表とアイテムレベル
		local last = math.max(1, (state.raidRank or 1) - 1)
		return { dungeon = Chest.raidDungeon(state, master), rarityWeights = Chest.raidWeights(last, master) }
	end
	return {
		dungeon = Chest.baseDungeon(state, master),
		rarityWeights = row.rarityWeights,
	}
end

-- 特別な宝箱のランクを表から1つ抽選する（D-166。受け取り箱へ入れるときに決める）
function Chest.rollSpecialRank(pileKey: string, rng: Rng.Rng, master: any): number
	local row = master.specialChests[pileKey]
	assert(row and row.rarityTable, `表を持たない特別な宝箱の山: {pileKey}`)
	return rng:pickWeighted(row.rarityTable, weightOf).rank
end

-- 報酬の行に付いた表（rarityWeights：[1]=コモン…）でランクを引く（D-356：プレイ時間の段ごとの宝箱）
function Chest.rollRankByWeights(weights: { number }, rng: Rng.Rng): number
	local t = {}
	for rank, w in weights do
		if w > 0 then
			table.insert(t, { rank = rank, weight = w })
		end
	end
	return rng:pickWeighted(t, weightOf).rank
end

function Chest.add(state: any, pileKey: string, rank: number, n: number)
	local row = state.chests[pileKey]
	if row == nil then
		row = {}
		state.chests[pileKey] = row
	end
	for r = #row + 1, rank do
		row[r] = 0
	end
	row[rank] += n
end

function Chest.count(state: any, pileKey: string, rank: number): number
	local row = state.chests[pileKey]
	return if row then row[rank] or 0 else 0
end

-- ランクごとの合計（画面はこの単位で表示する）
function Chest.countByRank(state: any, master: any): { number }
	local out = table.create(master.rarityCount, 0)
	for _, row in state.chests do
		for r, n in row do
			out[r] += n
		end
	end
	return out
end

function Chest.total(state: any): number
	local n = 0
	for _, row in state.chests do
		for _, v in row do
			n += v
		end
	end
	return n
end

-- その宝箱の山の未開封の数
function Chest.pileTotal(state: any, pileKey: string): number
	local n = 0
	for _, v in state.chests[pileKey] or {} do
		n += v
	end
	return n
end

-- 山から1つ引く（ランクごとの残り数で重み付け。D-089）。数は減らさない
function Chest.draw(state: any, pileKey: string, rng: Rng.Rng): number
	local entries = {}
	for r, v in state.chests[pileKey] do
		if v > 0 then
			table.insert(entries, { rank = r, weight = v })
		end
	end
	return rng:pickWeighted(entries, function(e)
		return e.weight
	end).rank
end

-- 宝箱を1つ開封して状態に反映する（数を減らすのと倉庫の空き確認は呼び出し側）
-- chest = { pileKey, rank }。中身の表は Chest.pileSource（特別な宝箱は開けたときの一番深い踏破ダンジョン：D-171）
-- 売却用アイテム（素材）は常にその場で売る（D-167）。items には残したものだけ、売った素材は soldItems に入れる
-- baselines：開封の演出の基準点（ChestFx.context の baselines。1回の開封で同じものを使う）。省くとここで出す
-- 天井（D-409 ②）：開ける前に state.loot.dry ≥ lootPityChests なら、装備の1つ目を寄せた品にする。
--   開けた箱に門（ChestFx.passes）を通る品があれば dry を 0 に、なければ +1
function Chest.open(state: any, chest: any, rng: Rng.Rng, master: any, baselines: { [string]: number }?): any
	local source = Chest.pileSource(chest.pileKey, state, master)
	assert(source, `中身の表がない宝箱の山: {chest.pileKey}`)
	local dungeon = source.dungeon
	local base = baselines or ChestFx.context(state, source, master).baselines
	local contents = Chest.rollContents(chest.rank, dungeon, rng, master, {
		maxRank = math.max(chest.rank, Chest.topRank(source.rarityWeights)),
		baseWeights = Chest.baseWeights(state, master),
		signatures = if Chest.isSpecialPile(chest.pileKey) then nil else master.signaturesByDungeon[dungeon.id],
	})
	local loot = state.loot
	local pity = false
	if loot.dry >= master.K.lootPityChests and #contents.equipment > 0 then
		local item = Chest.pityItem(state, contents.equipment[1].rarity, dungeon, base, rng, master)
		if item then
			contents.equipment[1] = item
			pity = true
		end
	end
	local created = {}
	local hit = false
	for _, e in contents.equipment do
		local item = Inventory.newEquipment(state, e)
		table.insert(created, item.uid)
		if not hit and ChestFx.passes(state, item, base, master) then
			hit = true
		end
	end
	loot.dry = if hit then 0 else loot.dry + 1
	local kept, soldItems, soldItemsGold = {}, {}, 0
	for itemId, c in contents.items do
		local gold = Inventory.gainItem(state, itemId, c, master)
		if gold > 0 then
			soldItems[itemId] = c
			soldItemsGold += gold
		else
			kept[itemId] = c
		end
	end
	state.gold += contents.gold
	return {
		pileKey = chest.pileKey,
		rank = chest.rank,
		equipmentUids = created,
		items = kept,
		soldItems = soldItems,
		soldItemsGold = soldItemsGold,
		gold = contents.gold,
		pity = pity, -- 天井で寄せたか（画面では見せない：D-409。計測用）
	}
end

-- 初めて開ける宝箱の確定の装備（D-246 ①）：パーティ1の誰かの今の装備より強くなるものを1つ作る。
-- 候補＝パーティ1のメンバー×付けられる基本（firstChest.slot の枠・firstChest.rarity で出るもの）のうち、
-- 比べる値（Formulas.bulkSellValue）が今の装備より高い組。候補から乱数で1つ選ぶ。候補がなければ nil
function Chest.firstUpgrade(state: any, dungeon: any, rng: Rng.Rng, master: any): any?
	local F = master.raw.LootTables.firstChest
	local party = state.parties[1]
	if party == nil then
		return nil
	end
	local bases = {}
	for _, b in master.raw.EquipmentBases do
		if b.slot == F.slot and b.minRarity <= F.rarity then
			table.insert(bases, b)
		end
	end
	local candidates = {}
	for _, uid in party.slots do
		local adv = state.adventurers[uid]
		if adv then
			local curUid = adv.equipment[F.slot]
			local cur = if curUid then state.equipment[curUid] else nil
			local curValue = if cur then Formulas.bulkSellValue(cur, master) or 0 else 0
			for _, b in bases do
				if Inventory.canEquip(adv.jobId, b.id, master) then
					local fields = { baseId = b.id, rarity = F.rarity, grade = F.grade, itemLevel = dungeon.tier }
					if (Formulas.bulkSellValue(fields, master) or 0) > curValue then
						table.insert(candidates, fields)
					end
				end
			end
		end
	end
	if #candidates == 0 then
		return nil
	end
	local pick = rng:pickWeighted(candidates, uniform)
	return Inventory.newEquipment(state, pick)
end

-- 1箱で増えうる装備の最大数（倉庫の空き確認用。箱の格ごとの数の最大：D-409 ①）
function Chest.maxEquipmentPerChest(master: any): number
	local m = 0
	for _, n in master.raw.LootTables.chest.equipmentCountByRank do
		m = math.max(m, n)
	end
	return m
end

return Chest
