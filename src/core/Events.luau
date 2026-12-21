--!strict
-- イベントフロア1回分と宝箱の確保（docs/system/07_expedition_engine.md、D-014〜D-019）
-- 乱数の消費順（07章 §3）：イベント種別 → 種別ごとの抽選 → 宝探しの判定（持つ者がいるときだけ。当たればランクをもう1回）→ 幸運判定（持つ者がいるときだけ）
--   → 特産品の格上げ → 宝箱のイベントのその場の品（売却用/ゴールド → 売却用の種類 → 指南書の判定 → 種類 → 職業）

local Combat = require("./Combat")
local Formulas = require("./Formulas")
local Rng = require("./Rng")

local Events = {}

export type Rewards = {
	exp: { [string]: number },
	gold: number,
	chests: { { rank: number } },
	items: { [string]: number },
	floorsCleared: number,
	materialSell: number?, -- 目利き（D-314）：素材の売却額の上乗せ
}

export type EventContext = {
	members: { Combat.MemberState },
	dungeon: any,
	rng: Rng.Rng,
	K: any,
	rewards: Rewards,
	giftTriggers: { { uid: string, giftId: string } },
	-- 宝箱を1個確保した直後に呼ぶ（引数は rewards.chests の何番目か）。宝箱の数を増やす効果をその場で掛ける（D-471）
	onChest: ((index: number) -> ())?,
	-- 宝箱の表（LootTables.chest）。落ちる箱の数とその場の品に使う。省くと箱1つ・その場の品なし（テスト用）
	loot: any?,
}

local function weightOf(e: any): number
	return e.weight
end

-- 宝箱ランク（＝レアリティ）を抽選する（D-015、D-085：ダンジョンごとの出現率の表）
function Events.rollChestRank(ctx: EventContext): number
	return ctx.rng:pickWeighted(ctx.dungeon.chestRarityTable, weightOf).rank
end

-- 宝箱のイベントのその場の品（宝箱1つ＝装備1つにしたので、箱の外へ出した分）。
--   売却用アイテム（帰還で売る：D-167）か ゴールド ＝ floor(戦闘ゴールド × goldMult × sellRarityMult[ランク])。
--   大型ダンジョン（jobPotionTargets を持つ）は、ランクが potionMinRank 以上なら jobPotionChance で指南書（D-446・D-448）
function Events.rollExtras(ctx: EventContext, rank: number)
	local L = ctx.loot
	if L == nil then
		return
	end
	local K, rng, dungeon, rewards = ctx.K, ctx.rng, ctx.dungeon, ctx.rewards
	local extra = rng:pickWeighted(L.extraWeights, weightOf).id
	if extra == "sellable" then
		local itemId = rng:pickWeighted(dungeon.sellableItems, weightOf).id
		rewards.items[itemId] = (rewards.items[itemId] or 0) + 1
	else
		rewards.gold += math.floor(dungeon.battleReward.gold * L.goldMult * K.sellRarityMult[rank])
	end
	local targets = dungeon.jobPotionTargets
	if targets and #targets > 0 and rank >= L.potionMinRank and rng:chance(dungeon.jobPotionChance) then
		local kind = rng:pickWeighted(K.potionKindWeights, weightOf).id
		local itemId
		if kind == "job_change" then
			local jobId = rng:pickWeighted(targets, weightOf).id
			itemId = "itm_potion_job_" .. string.gsub(jobId, "^job_", "")
		elseif kind == "appearance_change" then
			itemId = "itm_potion_appearance_change"
		else
			itemId = "itm_potion_appearance_keep"
		end
		rewards.items[itemId] = (rewards.items[itemId] or 0) + 1
	end
end

-- 宝箱を確保し、幸運の判定を行う（D-019）。確保したランクの一覧を返す。
-- 格（ランク）ごとの数（LootTables.chest.dropCountByRank）だけ同じランクの箱が落ちる。1箱に装備1つ（D-408 で幸運は追加の箱ではなく格を上げる）
function Events.secureChest(ctx: EventContext): { number }
	local first = Events.rollChestRank(ctx)
	-- 宝探し（D-314）：1人あたりの確率（上限あり）で、ランクをもう一度引いて高い方。表の外のランクは出ない
	local hunters, chance, cap = {}, 0, 0
	for _, m in ctx.members do
		local cu = m.snap.chestUpgrade
		if m.hp > 0 and cu then
			table.insert(hunters, m)
			chance += cu.chance
			cap = math.max(cap, cu.cap)
		end
	end
	if #hunters > 0 and ctx.rng:chance(math.min(chance, cap)) then
		first = math.max(first, Events.rollChestRank(ctx))
		for _, m in hunters do
			table.insert(ctx.giftTriggers, { uid = m.snap.uid, giftId = "gift_treasure" })
		end
	end
	-- 幸運（D-408。D-019 の追加発見を置き換え）：箱の格を1段上げる。表にある一番上の格まで（表の外のランクは出ない）
	local holders = {}
	for _, m in ctx.members do
		if m.hp > 0 and m.snap.lucky then
			table.insert(holders, m)
		end
	end
	if #holders > 0 and ctx.rng:chance(Formulas.luckyChance(#holders, ctx.K)) then
		local top = 1
		for _, e in ctx.dungeon.chestRarityTable do
			if e.weight > 0 and e.rank > top then
				top = e.rank
			end
		end
		if first < top then
			first += 1
		end
		for _, m in holders do
			table.insert(ctx.giftTriggers, { uid = m.snap.uid, giftId = "gift_lucky" })
		end
	end
	-- 特産品（D-411）：持ち主（生きている人）の確率の合計で、格を1段上げる。表にある一番上の格まで
	local rankUp = 0
	for _, m in ctx.members do
		if m.hp > 0 then
			rankUp += m.snap.chestRankUp or 0
		end
	end
	if rankUp > 0 and ctx.rng:chance(math.min(rankUp, 1)) then
		local top = 1
		for _, e in ctx.dungeon.chestRarityTable do
			if e.weight > 0 and e.rank > top then
				top = e.rank
			end
		end
		if first < top then
			first += 1
		end
	end
	Events.rollExtras(ctx, first)
	local ranks = {}
	for _ = 1, if ctx.loot then ctx.loot.dropCountByRank[first] or 1 else 1 do
		table.insert(ranks, first)
	end
	for _, r in ranks do
		table.insert(ctx.rewards.chests, { rank = r })
		if ctx.onChest then
			ctx.onChest(#ctx.rewards.chests) -- 増えた箱は元の箱の直後に並ぶ（D-471）
		end
	end
	return ranks
end

-- イベントを1回処理する。戻り値：イベント種別、詳細、全滅したか
-- fixedKind：決まったイベント（チュートリアルの洞窟：D-373 ②）。あれば表を引かない
function Events.run(ctx: EventContext, fixedKind: string?): (string, any, boolean)
	local K = ctx.K
	-- D-014。ダンジョンの段ごとの表（D-415：序盤は宝箱が多い。MasterData が eventTable を作る）
	local kind = fixedKind or ctx.rng:pickWeighted(ctx.dungeon.eventTable or K.eventWeights, weightOf).id

	if kind == "chest" then
		return kind, { ranks = Events.secureChest(ctx) }, false
	elseif kind == "item" then
		-- D-016, D-058, Q-011
		local sub = ctx.rng:pickWeighted(K.itemEventWeights, weightOf).id
		local itemId
		if sub == "ticket" then
			itemId = "itm_slot_ticket"
		else
			itemId = ctx.rng:pickWeighted(ctx.dungeon.sellableItems, weightOf).id
		end
		ctx.rewards.items[itemId] = (ctx.rewards.items[itemId] or 0) + 1
		return kind, { itemId = itemId }, false
	elseif kind == "trap" then
		-- D-017：技巧合計（罠師の勘は本人分を倍で数える）
		local dexSum = 0
		for _, m in ctx.members do
			if m.hp > 0 then
				dexSum += m.snap.dex * m.snap.trapDexMult
				if m.snap.trapDexMult > 1 then
					table.insert(ctx.giftTriggers, { uid = m.snap.uid, giftId = "gift_trapsense" })
				end
			end
		end
		local evadeRate = Formulas.trapEvadeRate(dexSum, ctx.dungeon.trapLevel, K)
		local evaded = ctx.rng:chance(evadeRate)
		local damage = {}
		if not evaded then
			-- 見切り（D-314）：生存者のうち一番小さい倍率だけ（パーティで重ならない）
			local mult = 1
			for _, m in ctx.members do
				if m.hp > 0 then
					mult = math.min(mult, m.snap.trapDamageMult or 1)
				end
			end
			for _, m in ctx.members do
				if m.hp > 0 then
					local d = Formulas.trapDamage(m.snap.maxHp, ctx.dungeon, K, mult)
					m.hp = math.max(0, m.hp - d)
					table.insert(damage, { slot = m.slot, amount = d })
				end
			end
		end
		local wiped = #Combat._alive(ctx.members) == 0
		return kind, { evaded = evaded, evadeRate = evadeRate, damage = damage }, wiped
	elseif kind == "fountain" then
		-- D-018：生存者のみ回復、復活なし
		local healed = {}
		-- 泉の加護（D-314）：生存者のうち一番大きい倍率だけ（パーティで重ならない）
		local mult = 1
		for _, m in ctx.members do
			if m.hp > 0 then
				mult = math.max(mult, m.snap.fountainMult or 1)
			end
		end
		for _, m in ctx.members do
			if m.hp > 0 then
				local h = math.min(Formulas.fountainHeal(m.snap.maxHp, K, mult), m.snap.maxHp - m.hp)
				m.hp += h
				table.insert(healed, { slot = m.slot, amount = h })
			end
		end
		return kind, { healed = healed }, false
	end

	return "none", {}, false
end

return Events
