--!strict
-- 開封演出の出し分け（D-317・D-364・D-402、docs/system/06_formulas.md §25）。状態を持たない（関数の集合）。
--   演出を出すか（門）は「誰かが強くなるか」（D-364）、どれだけ派手か（段）は凄さの数字（D-400）の比（D-402）で決める。
--   基準点（枠ごと）：全パーティの人がその枠に今付けている品の価値点の中央値。空いた枠と、その山の最低装備
--                    （コモン+0、山のアイテムレベル）より弱い装備は、最低装備の点として数える（序盤だけ効く下駄）
--   門（演出を出すか）：① 価値点が基準点を上回る
--                      ② その品で装備が良くなる人がいる（付けられて、今の装備より価値点が低い）。
--                         1回の開封の中では、同じ枠の品を価値点の高い順に、良くなる人へ1人ずつ割り当てる。
--                         割り当てる人が残っていない品は門を通らない（同じ束の重複を除く）
--   段（どれだけ派手か）：凄さの数字からダンジョンを除いた桁（ChestFx.oddsDigits。chestFxLevelDigits の線）。
--                      どの線にも届かなければ一覧（D-363）。D-364 の「基準点を上回った点」で決めるのはやめた（D-402）
--                      一覧は宝箱一覧の GUI だけで見せ、3D の舞台（明かす画面）へは行かない
--   価値点 = chestFxScorePerTier × log(性能の倍率) / log(equipTierMult) + エンチャントの点の合計（chestFxEnchantScore。D-410）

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

export type Context = { baselines: { [string]: number }, floor: number }

-- 段の数（最上位の段）。chestFxLevelDigits の線の数 + 1
function ChestFx.maxLevel(K: any): number
	return #K.chestFxLevelDigits + 1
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

-- 品のエンチャントの点の合計（D-410：エンチャントは複数つく）
function ChestFx.enchantTotal(item: any, master: any): number
	local sum = 0
	for _, id in Inventory.modifierIds(item) do
		sum += ChestFx.enchantScore(id, master)
	end
	if item.signatureId then
		sum += master.K.chestFxSignatureScore or 0 -- 特産品の固有の効果（D-411）
	end
	return sum
end

-- 品の価値点
function ChestFx.value(item: any, master: any): number
	return ChestFx.strength(item.rarity, item.grade or 0, item.itemLevel or 1, master.K)
		+ ChestFx.enchantTotal(item, master)
end

-- 装備の種類の桁（EquipmentBases.scoreDigits。戦闘への貢献に合わせて指輪・護符を下げる：2026-12-21）
local function baseDigits(item: any, master: any): number
	local base = if item.baseId then master.equipmentBases[item.baseId] else nil
	return if base and base.scoreDigits then base.scoreDigits else 0
end

-- 凄さの数字「1/N」の N（D-400・06章 §25c）。本当の確率ではなく、品の中身だけで決める（どの宝箱から出ても同じ）
function ChestFx.odds(item: any, master: any): number
	local O = master.K.chestOdds
	local digits = O.baseDigits
		+ O.perItemLevel * ((item.itemLevel or 1) - 1)
		+ O.perRarity * (item.rarity - 1)
		+ O.perGrade * (item.grade or 0)
		+ O.perEnchantPoint * ChestFx.enchantTotal(item, master)
		+ baseDigits(item, master)
	return math.max(1, math.floor(10 ^ digits + 0.5))
end

-- 装備スコア（D-468）：開封で「1/N」と出している N の開発上の名前（プレイヤーには名前を見せない）。式は ChestFx.odds と同じ。
-- 自動売却・倉庫の Bulk Sell の線に使う（AutoSell）
function ChestFx.equipScore(item: any, master: any): number
	return ChestFx.odds(item, master)
end

-- 段を決める桁（D-402）：凄さの数字の桁からダンジョン（アイテムレベル）と土台を除いたもの。
-- ＝ log10（その品の 1/N ÷ 同じ山の一番下の品 コモン+0・なし の 1/N）
function ChestFx.oddsDigits(item: any, master: any): number
	local O = master.K.chestOdds
	return O.perRarity * (item.rarity - 1)
		+ O.perGrade * (item.grade or 0)
		+ O.perEnchantPoint * ChestFx.enchantTotal(item, master)
		+ baseDigits(item, master)
end

local function slotOf(item: any, master: any): string?
	local base = master.equipmentBases[item.baseId]
	return if base then base.slot else nil
end

-- 全パーティに入っている冒険者（冒険中の人も含む。待機中の人は含まない）。自動売却の線の平均（AutoSell）も同じ範囲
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

ChestFx.members = members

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

-- その山の最低装備の価値点（コモン+0、山のアイテムレベル。基準点の下駄：D-364）
function ChestFx.floor(source: any, master: any): number
	return ChestFx.strength(1, 0, source.dungeon.tier, master.K)
end

-- 枠ごとの基準点：全パーティの人がその枠に今付けている品の価値点の中央値（D-317）。
-- 空いた枠と floor より弱い装備は floor として数える（D-364。floor を省けば 0）。誰もいなければ floor
function ChestFx.baselines(state: any, master: any, floor: number?): { [string]: number }
	local low = floor or 0
	local values: { [string]: { number } } = {}
	for _, slot in Inventory.SLOTS do
		values[slot] = {}
	end
	for _, adv in members(state) do
		for _, slot in Inventory.SLOTS do
			local uid = adv.equipment[slot]
			local item = if uid then state.equipment[uid] else nil
			local v = if item then ChestFx.value(item, master) else low
			table.insert(values[slot], math.max(v, low))
		end
	end
	local out = {}
	for slot, list in values do
		out[slot] = if #list > 0 then median(list) else low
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

-- 段：凄さの数字の比の桁（ChestFx.oddsDigits）で決める（D-402）。どの線にも届かなければ一覧（D-363）
function ChestFx.level(digits: number, K: any): number
	local level = ChestFx.LIST
	for i, m in K.chestFxLevelDigits do
		if digits + EPS >= m then
			level = i + 1
		end
	end
	return level
end

-- 開封1回ぶんの下ごしらえ（開け始めに1回。途中で付け替えても変えない）
--   source：Chest.pileSource の戻り値（dungeon・rarityWeights）
function ChestFx.context(state: any, source: any, master: any): Context
	local floor = ChestFx.floor(source, master)
	return { baselines = ChestFx.baselines(state, master, floor), floor = floor }
end

-- 1回の開封の箱すべての段を決める（D-364・D-402）。results は開けた順の箱（equipmentUids を持つ）。
-- 箱ごとに fxLevel・fxUid・fxMargin（演出なしなら 0・nil・nil）を書き込む。fxMargin は段を決めた桁（D-402）。
--   ① 基準点を上回る品を集め、価値点の高い順（同じなら開けた順）に並べる
--   ② 品ごとに、付けられて今の装備より価値点が低く、まだ割り当てていない人のうち、今の装備が一番弱い人に割り当てる。
--      割り当てられた品だけが門を通る（同じ束で同じ人を何度も強くする品は数えない）
--   ③ 箱の段は、門を通った品のうち凄さの数字の比の桁（ChestFx.oddsDigits）が一番大きい品で決める（D-402）
function ChestFx.assign(state: any, results: { any }, ctx: Context, master: any)
	local cands = {}
	for i, res in results do
		res.fxLevel, res.fxUid, res.fxMargin = ChestFx.NONE, nil, nil
		for _, uid in res.equipmentUids or {} do
			local item = state.equipment[uid]
			local slot = if item then slotOf(item, master) else nil
			if item and slot then
				local v = ChestFx.value(item, master)
				local margin = v - (ctx.baselines[slot] or 0)
				if margin > EPS then
					table.insert(cands, { res = res, item = item, slot = slot, value = v, margin = margin, i = i })
				end
			end
		end
	end
	table.sort(cands, function(a, b)
		if math.abs(a.value - b.value) > EPS then
			return a.value > b.value
		end
		return a.i < b.i
	end)
	local people = members(state)
	local used: { [string]: { [any]: boolean } } = {}
	for _, c in cands do
		used[c.slot] = used[c.slot] or {}
		local pick, pickV = nil, math.huge
		for _, adv in people do
			if not used[c.slot][adv] and Inventory.canEquip(adv.jobId, c.item.baseId, master) then
				local curUid = adv.equipment[c.slot]
				local cur = if curUid and curUid ~= c.item.uid then state.equipment[curUid] else nil
				local cv = if cur then ChestFx.value(cur, master) else -math.huge
				if cv + EPS < c.value and cv < pickV then
					pick, pickV = adv, cv
				end
			end
		end
		if pick then
			used[c.slot][pick] = true
			local res = c.res
			local digits = ChestFx.oddsDigits(c.item, master)
			if res.fxMargin == nil or digits > res.fxMargin + EPS then
				res.fxLevel, res.fxUid, res.fxMargin = ChestFx.level(digits, master.K), c.item.uid, digits
			end
		end
	end
end

-- 明かす順（D-143・D-317・D-364）：段の低い順、同じ段は段を決めた桁（fxMargin：D-402）の小さい順、同じなら開けた順。最後が一番派手
--   開封の結果（fxLevel・fxMargin・order を持つもの）どうしを比べる。画面でも山をまたいで並べるのに使う
function ChestFx.revealOrder(x: any, y: any): boolean
	local lx, ly = x.fxLevel or 0, y.fxLevel or 0
	if lx ~= ly then
		return lx < ly
	end
	local mx, my = x.fxMargin or 0, y.fxMargin or 0
	if math.abs(mx - my) > EPS then
		return mx < my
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
	lineup: number, -- レア演出の前に宝箱が並ぶ場面の光（D-470）。ふつうは holdFrom、確変なら 1（弱い光）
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
	-- 確変（D-470）：並ぶ場面では弱い光（1）に見せ、明かす舞台で本当の光まで上げる。乱数は最後に引く（ほかの語彙の並びを変えない）
	local lineup = holdFrom
	if hold > 1 and (row.sleeper or 0) > 0 and rng:chance(row.sleeper) then
		lineup = 1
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
		lineup = lineup,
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
