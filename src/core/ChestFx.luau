--!strict
-- 開封演出の出し分け（D-317・D-318、docs/system/06_formulas.md §25）。状態を持たない（関数の集合）。
--   門（演出を出すか）：① 価値点が、その枠の基準点（全パーティの今の装備の価値点の中央値）を上回る
--                      ② 付けられるパーティの誰かの、同じ枠の今の装備より価値点が高い（枠が空なら満たす）
--   段（どれだけ派手か）：その宝箱の山から出る品の中での上位割合（chestFxLevelRates）。
--                      基準点を chestFxBigMinMargin 未満しか上回らなければ「中」まで。
--                      一番下の「一覧」は宝箱一覧の GUI だけで見せ、3D の舞台（明かす画面）へは行かない（D-363）
--   価値点 = chestFxScorePerTier × log(性能の倍率) / log(equipTierMult) + エンチャントの点（chestFxEnchantScore）
-- 漏れ防止（D-318）：分布はマスターデータの表（レアリティ・gradeWeights・enchantRankWeights・modifiersByTier）から
--   その場で組み立てる。行を足すだけで入る。エンチャントの効果の種類に点がなければ MasterData の検査で止まる。

local Formulas = require("./Formulas")
local Inventory = require("./Inventory")
local Party = require("./Party")
local Rng = require("./Rng")

local ChestFx = {}

-- 段（開封の結果の fxLevel）
ChestFx.NONE = 0 -- 演出なし（開封の画面の一覧だけ）
ChestFx.LIST = 1 -- 一覧：宝箱一覧の行の宝箱が光って開き、画面が一瞬揺れる。3D の舞台へは行かない（D-363）
ChestFx.SMALL = 2 -- ここから上が 3D の舞台のレア演出（明かす画面：D-321）
ChestFx.MEDIUM = 3
ChestFx.BIG = 4
ChestFx.MAX = 5

local EPS = 1e-9

export type Dist = { { value: number, rate: number } } -- 価値点の高い順。rate ＝ その価値点以上が出る確率
export type Context = { baselines: { [string]: number }, dist: Dist }

-- 段の数（最上位の段）。chestFxLevelRates の線の数 + 1
function ChestFx.maxLevel(K: any): number
	return #K.chestFxLevelRates + 1
end

-- 3D の舞台で見せる段か（D-363：一覧の段は宝箱一覧の GUI だけ）
function ChestFx.uses3D(level: number): boolean
	return level >= ChestFx.SMALL
end

-- 強さの点（10点 ＝ アイテムレベル1つ分。06章 §2 の性能の倍率から出す）
function ChestFx.strength(rarity: number, grade: number, itemLevel: number, K: any): number
	local m = Formulas.equipMult(rarity, grade, itemLevel, K)
	return K.chestFxScorePerTier * math.log(m) / math.log(K.equipTierMult)
end

-- エンチャントの点（行の fxScore があればそれ、なければ効果の種類×ランクの表）
function ChestFx.enchantScore(modifierId: string?, master: any): number
	if modifierId == nil then
		return 0
	end
	local m = master.modifiers[modifierId]
	if m == nil then
		return 0
	end
	if type(m.fxScore) == "number" then
		return m.fxScore
	end
	local row = master.K.chestFxEnchantScore[m.effect.kind]
	return if row then row[m.tier] or 0 else 0
end

-- 品の価値点
function ChestFx.value(item: any, master: any): number
	return ChestFx.strength(item.rarity, item.grade or 0, item.itemLevel or 1, master.K)
		+ ChestFx.enchantScore(item.modifierId, master)
end

local function slotOf(item: any, master: any): string?
	local base = master.equipmentBases[item.baseId]
	return if base then base.slot else nil
end

-- 全パーティに入っている冒険者（冒険中の人も含む。待機中の人は含まない）
local function members(state: any): { any }
	local out = {}
	for _, p in state.parties do
		for _, uid in p.slots do
			if uid ~= Party.EMPTY then
				local adv = state.adventurers[uid]
				if adv then
					table.insert(out, adv)
				end
			end
		end
	end
	return out
end

local function median(list: { number }): number
	local n = #list
	if n == 0 then
		return 0
	end
	table.sort(list)
	if n % 2 == 1 then
		return list[(n + 1) // 2]
	end
	return (list[n // 2] + list[n // 2 + 1]) / 2
end

-- 枠ごとの基準点：全パーティの人がその枠に今付けている品の価値点の中央値。空いた枠は数えない。誰も付けていなければ 0
function ChestFx.baselines(state: any, master: any): { [string]: number }
	local values: { [string]: { number } } = {}
	for _, slot in Inventory.SLOTS do
		values[slot] = {}
	end
	for _, adv in members(state) do
		for _, slot in Inventory.SLOTS do
			local uid = adv.equipment[slot]
			local item = if uid then state.equipment[uid] else nil
			if item then
				table.insert(values[slot], ChestFx.value(item, master))
			end
		end
	end
	local out = {}
	for slot, list in values do
		out[slot] = median(list)
	end
	return out
end

-- 門を通るか。2つ目の戻り値は基準点を上回る幅（価値点 − 基準点）
function ChestFx.passes(state: any, item: any, baselines: { [string]: number }, master: any): (boolean, number)
	local slot = slotOf(item, master)
	if slot == nil then
		return false, 0
	end
	local v = ChestFx.value(item, master)
	local margin = v - (baselines[slot] or 0)
	if margin <= EPS then
		return false, margin
	end
	for _, adv in members(state) do
		if Inventory.canEquip(adv.jobId, item.baseId, master) then
			local curUid = adv.equipment[slot]
			local cur = if curUid and curUid ~= item.uid then state.equipment[curUid] else nil
			if cur == nil or v > ChestFx.value(cur, master) + EPS then
				return true, margin
			end
		end
	end
	return false, margin
end

-- その山から出る1個の装備の価値点の分布（Chest.rollEquipment と同じ表から組み立てる）
--   rarityWeights：[ランク] = 重み。itemLevel：その山のアイテムレベル
function ChestFx.distribution(rarityWeights: { number }, itemLevel: number, master: any): Dist
	local K = master.K
	-- エンチャント：ランクを引き、そのランクの行から等確率（行がないランクは「なし」と同じ）
	local enchants: { { score: number, p: number } } = {}
	local tierTotal = 0
	for _, e in K.enchantRankWeights do
		tierTotal += e.weight
	end
	local noneP = 0
	for _, e in K.enchantRankWeights do
		local pool = if e.tier > 0 then master.modifiersByTier[e.tier] else nil
		local p = e.weight / tierTotal
		if pool and #pool > 0 then
			for _, id in pool do
				table.insert(enchants, { score = ChestFx.enchantScore(id, master), p = p / #pool })
			end
		else
			noneP += p
		end
	end
	if noneP > 0 then
		table.insert(enchants, { score = 0, p = noneP })
	end
	local gradeTotal = 0
	for _, g in K.gradeWeights do
		gradeTotal += g.weight
	end
	local rarityTotal = 0
	for _, w in rarityWeights do
		rarityTotal += w
	end
	local rows: { { value: number, p: number } } = {}
	for rank, w in rarityWeights do
		if w > 0 then
			for _, g in K.gradeWeights do
				local base = ChestFx.strength(rank, g.grade, itemLevel, K)
				local pg = (w / rarityTotal) * (g.weight / gradeTotal)
				for _, e in enchants do
					table.insert(rows, { value = base + e.score, p = pg * e.p })
				end
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.value > b.value
	end)
	-- 同じ価値点をまとめ、その価値点以上の確率を積む
	local dist: Dist = {}
	local acc = 0
	for _, r in rows do
		acc += r.p
		local last = dist[#dist]
		if last and math.abs(last.value - r.value) <= EPS then
			last.rate = acc
		else
			table.insert(dist, { value = r.value, rate = acc })
		end
	end
	return dist
end

-- 上位割合：その山から出る品が、この価値点以上になる確率（分布より上なら 0 に近い最小値、下なら 1）
function ChestFx.tailRate(dist: Dist, value: number): number
	local rate = 0
	for _, d in dist do
		if d.value + EPS < value then
			break
		end
		rate = d.rate
	end
	return rate
end

-- 段：上位割合の線で決め、基準点を少ししか上回らなければ「中」まで。どの線にも届かなければ一覧（D-363）
function ChestFx.level(rate: number, margin: number, K: any): number
	local level = ChestFx.LIST
	for i, r in K.chestFxLevelRates do
		if rate <= r + EPS then
			level = i + 1
		end
	end
	if margin < K.chestFxBigMinMargin then
		level = math.min(level, ChestFx.MEDIUM)
	end
	return level
end

-- 開封1回ぶんの下ごしらえ（開け始めに1回。途中で付け替えても変えない）
--   source：Chest.pileSource の戻り値（dungeon・rarityWeights）
function ChestFx.context(state: any, source: any, master: any): Context
	return {
		baselines = ChestFx.baselines(state, master),
		dist = ChestFx.distribution(source.rarityWeights, source.dungeon.tier, master),
	}
end

-- 1箱の段。門を通った品のうち段が高い品（同じ段なら珍しい方）。
--   戻り値：段、その品の uid、その品の上位割合（演出なしなら 0, nil, nil）
function ChestFx.evaluate(state: any, uids: { string }, ctx: Context, master: any): (number, string?, number?)
	local bestLevel, bestUid, bestRate = ChestFx.NONE, nil, nil
	for _, uid in uids do
		local item = state.equipment[uid]
		if item then
			local ok, margin = ChestFx.passes(state, item, ctx.baselines, master)
			if ok then
				local rate = ChestFx.tailRate(ctx.dist, ChestFx.value(item, master))
				local level = ChestFx.level(rate, margin, master.K)
				if level > bestLevel or (level == bestLevel and bestRate ~= nil and rate < bestRate) then
					bestLevel, bestUid, bestRate = level, uid, rate
				end
			end
		end
	end
	return bestLevel, bestUid, bestRate
end

-- 明かす順（D-143・D-317）：段の低い順、同じ段は珍しくない順（上位割合の大きい順）、同じなら開けた順。最後が一番派手
--   開封の結果（fxLevel・fxRate・order を持つもの）どうしを比べる。画面でも山をまたいで並べるのに使う
function ChestFx.revealOrder(x: any, y: any): boolean
	local lx, ly = x.fxLevel or 0, y.fxLevel or 0
	if lx ~= ly then
		return lx < ly
	end
	local rx, ry = x.fxRate or 1, y.fxRate or 1
	if math.abs(rx - ry) > EPS then
		return rx > ry
	end
	return (x.order or 0) < (y.order or 0)
end

-- レア演出（3D の舞台）は1回の開封で最大 max 回（D-340）。一覧の段は special に入らないので数えない（D-363）。special は revealOrder で並べ済み（最後が一番派手）。
-- 一番派手な max 個を残して低い順に開け、それより前（弱いほう）は演出なしの一覧（normal）へ回す（effect を外し、段は 0）
function ChestFx.capReveal(special: { any }, normal: { any }, max: number)
	local extra = #special - max
	if extra <= 0 then
		return
	end
	for _ = 1, extra do
		local r = table.remove(special, 1)
		r.effect = false
		r.fxLevel = 0 -- 演出なしの一覧は段を持たない（D-317 の決まりのまま）
		r.fxScript = nil
		table.insert(normal, r)
	end
	table.sort(normal, function(a, b)
		return (a.order or 0) < (b.order or 0)
	end)
end

-- 演出の台本（D-321）。段・実際のレアリティ・エンチャントのランクから、信頼度の表（ChestFxScripts）で語彙の組み合わせを選ぶ
--   正直さ（D-141）：確定演出は最大だけ、封印4つは大以上だけ、昇格は実際の格で止まる（climbFrom ≤ rank）、降格しない
export type Script = {
	level: number, -- 段
	rank: number, -- 実際のレアリティ（昇格が止まる格）
	climbFrom: number, -- 昇格を始める格（1 ≤ climbFrom ≤ rank）
	enchantTier: number, -- エンチャントのランク（0 なし）。エンチャント開眼に使う
	omen: boolean, -- 予告（暗転と地鳴り）
	seals: number, -- 割れる封印の石の数（1〜4）
	falseStarts: number, -- 擬似連の回数
	cutIn: string, -- none・bronze・silver・gold
	chance: boolean, -- チャンスボタン（Open を押すまで待つ）
	lock: boolean, -- 確定演出
	hold: number, -- 取り置きの箱の光（0〜4）
	holdFrom: number, -- 開封中の最初の光（hold より1段下なら保留変化）
	seconds: number, -- 長さの目安
}

local function pickV(rng: Rng.Rng, list: { any }): any
	return rng:pickWeighted(list, function(e: any): number
		return e.weight
	end).v
end

function ChestFx.script(level: number, rank: number, enchantTier: number, rng: Rng.Rng, master: any): Script?
	if not ChestFx.uses3D(level) then
		return nil -- 演出なし・一覧の段は台本を使わない（D-363）
	end
	local maxLevel = ChestFx.maxLevel(master.K)
	level = math.min(level, maxLevel)
	local row = master.chestFxScripts.levels[level]
	local omen = rng:chance(row.omen)
	local seals = pickV(rng, row.seals)
	if level < ChestFx.BIG then
		seals = math.min(seals, 3) -- 封印4つは大以上だけ（表でも止めているが、念のため）
	end
	local falseStarts = pickV(rng, row.falseStarts)
	local cutIn = pickV(rng, row.cutIn)
	local lock = level == maxLevel and rng:chance(row.lock)
	local hold = pickV(rng, row.hold)
	local holdFrom = hold
	if hold > 0 and rng:chance(row.holdChange) then
		holdFrom = hold - 1
	end
	return {
		level = level,
		rank = rank,
		climbFrom = math.clamp(rank - row.climb, 1, rank),
		enchantTier = enchantTier,
		omen = omen,
		seals = seals,
		falseStarts = falseStarts,
		cutIn = cutIn,
		chance = row.chanceButton == true,
		lock = lock,
		hold = hold,
		holdFrom = holdFrom,
		seconds = row.seconds,
	}
end

-- 束ごとの語彙（先読み・群予告）。topLevel ＝ その束でいちばん良い箱の段
function ChestFx.batchScript(topLevel: number, rng: Rng.Rng, master: any): { foreshadow: boolean, swarm: boolean }
	local b = master.chestFxScripts.batch
	local lv = math.min(topLevel, #b.foreshadow)
	if not ChestFx.uses3D(lv) then
		return { foreshadow = false, swarm = false }
	end
	return { foreshadow = rng:chance(b.foreshadow[lv]), swarm = rng:chance(b.swarm[lv]) }
end

-- 台本専用の乱数（中身の抽選の並び state.rngCounter を変えない）。counter は開けた宝箱の通し番号
local FX_STREAM = 0x4658 -- 台本の乱数の系列の印（ゲームの数値ではない）
function ChestFx.scriptRng(seed: number, counter: number): Rng.Rng
	return Rng.new(Rng.derive(Rng.derive(seed, FX_STREAM), counter))
end

return ChestFx
