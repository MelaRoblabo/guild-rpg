--!strict
-- 開封演出の出し分け（D-317・D-364・D-505、docs/system/06_formulas.md §25）。状態を持たない（関数の集合）。
--   演出を出すか（門）は「誰かの戦力が上がるか」（D-364・D-505）、どれだけ派手か（段）は品の倍率（D-505）で決める。
--   倍率 = 品の戦力 ÷ 同じ種類の最低の品（コモン+0・エンチャントなし）の戦力（ChestFx.ratio）。どのダンジョンでも同じ尺度になる
--   基準点（枠ごと）：全パーティの人がその枠に今付けている品の倍率の中央値。最低の品はその山のアイテムレベルで数え、
--                    空いた枠とそれより弱い装備は 1 倍として数える（序盤だけ効く下駄）
--   門（演出を出すか）：① 倍率が基準点を上回る
--                      ② 付けると戦力が上がる人がいる（職業に合う人だけ：D-501）。
--                         1回の開封の中では、同じ枠の品を倍率の高い順に、戦力が一番上がる人へ1人ずつ割り当てる。
--                         割り当てる人が残っていない品は門を通らない（同じ束の重複を除く）
--   段（どれだけ派手か）：倍率（chestFxLevelRatios の線）。どの線にも届かなければ一覧（D-363）。
--                      一覧は宝箱一覧の GUI だけで見せ、3D の舞台（明かす画面）へは行かない

local Inventory = require("./Inventory")
local Party = require("./Party")
local Power = require("./Power")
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

export type Context = { baselines: { [string]: number } }

-- 段の数（最上位の段）。chestFxLevelRatios の線の数 + 1
function ChestFx.maxLevel(K: any): number
	return #K.chestFxLevelRatios + 1
end

-- 3D の舞台で見せる段か（D-363：一覧の段は宝箱一覧の GUI だけ）
function ChestFx.uses3D(level: number): boolean
	return level >= ChestFx.SMALL
end

-- 品の倍率（D-505）：戦力が、同じ種類の最低の品（コモン+0・エンチャントなし）の何倍か。
--   tier：比べる最低の品のアイテムレベル（省けばその品と同じ）。戦力に入らない品は 1 倍。
--   特産品は、戦力に出ない固有の効果の分だけ chestFxSignatureMult を掛ける（D-411）
function ChestFx.ratio(state: any, item: any, master: any, tier: number?): number
	local low = { baseId = item.baseId, rarity = 1, grade = 0, itemLevel = tier or item.itemLevel or 1 }
	local floor = Power.item(state, low, master)
	local r = if floor > 0 then Power.item(state, item, master) / floor else 1
	return if item.signatureId then r * master.K.chestFxSignatureMult else r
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

-- 枠ごとの基準点：全パーティの人がその枠に今付けている品の倍率の中央値（D-317）。
-- tier：その山のアイテムレベル。空いた枠と、その山の最低の品より弱い装備は 1 倍として数える（D-364）。誰もいなければ 1
function ChestFx.baselines(state: any, master: any, tier: number?): { [string]: number }
	local values: { [string]: { number } } = {}
	for _, slot in Inventory.SLOTS do
		values[slot] = {}
	end
	for _, adv in members(state) do
		for _, slot in Inventory.SLOTS do
			local uid = adv.equipment[slot]
			local item = if uid then state.equipment[uid] else nil
			table.insert(values[slot], if item then math.max(1, ChestFx.ratio(state, item, master, tier or 1)) else 1)
		end
	end
	local out = {}
	for slot, list in values do
		out[slot] = if #list > 0 then median(list) else 1
	end
	return out
end

-- その人が付けたら上がる戦力（職業に合わない人は 0：D-501）
local function gainFor(state: any, adv: any, item: any, master: any): number
	if not Inventory.fitsJob(adv.jobId, item.baseId, master) then
		return 0
	end
	return (Power.gain(state, adv, item, master))
end

-- 職業に合う人のうち、付けると戦力が一番大きな割合で上がる人の割合（0.2 = 20%。誰も上がらなければ 0）
function ChestFx.bestGainRate(state: any, item: any, master: any): number
	local best = 0
	for _, adv in members(state) do
		if Inventory.fitsJob(adv.jobId, item.baseId, master) then
			local gain, before = Power.gain(state, adv, item, master)
			if before > 0 then
				best = math.max(best, gain / before)
			end
		end
	end
	return best
end

-- 門を通るか。2つ目の戻り値は基準点を上回る幅（倍率 − 基準点）
function ChestFx.passes(state: any, item: any, baselines: { [string]: number }, master: any): (boolean, number)
	local slot = slotOf(item, master)
	if slot == nil then
		return false, 0
	end
	local margin = ChestFx.ratio(state, item, master) - (baselines[slot] or 1)
	if margin <= EPS then
		return false, margin
	end
	for _, adv in members(state) do
		if gainFor(state, adv, item, master) > 0 then
			return true, margin
		end
	end
	return false, margin
end

-- 段：品の倍率（ChestFx.ratio）で決める（D-505）。どの線にも届かなければ一覧（D-363）
function ChestFx.level(ratio: number, K: any): number
	local level = ChestFx.LIST
	for i, m in K.chestFxLevelRatios do
		if ratio + EPS >= m then
			level = i + 1
		end
	end
	return level
end

-- 開封1回ぶんの下ごしらえ（開け始めに1回。途中で付け替えても変えない）
--   source：Chest.pileSource の戻り値（dungeon・rarityWeights）
function ChestFx.context(state: any, source: any, master: any): Context
	return { baselines = ChestFx.baselines(state, master, source.dungeon.tier) }
end

-- 1回の開封の箱すべての段を決める（D-364・D-505）。results は開けた順の箱（equipmentUids を持つ）。
-- 箱ごとに fxLevel・fxUid・fxMargin（演出なしなら 0・nil・nil）を書き込む。fxMargin は段を決めた倍率。
--   ① 基準点を上回る品を集め、倍率の高い順（同じなら開けた順）に並べる
--   ② 品ごとに、まだ割り当てていない人のうち、付けると戦力が一番上がる人に割り当てる。
--      割り当てられた品だけが門を通る（同じ束で同じ人を何度も強くする品は数えない）
--   ③ 箱の段は、門を通った品のうち倍率が一番大きい品で決める
function ChestFx.assign(state: any, results: { any }, ctx: Context, master: any)
	local cands = {}
	for i, res in results do
		res.fxLevel, res.fxUid, res.fxMargin = ChestFx.NONE, nil, nil
		for _, uid in res.equipmentUids or {} do
			local item = state.equipment[uid]
			local slot = if item then slotOf(item, master) else nil
			if item and slot then
				local v = ChestFx.ratio(state, item, master)
				if v - (ctx.baselines[slot] or 1) > EPS then
					table.insert(cands, { res = res, item = item, slot = slot, value = v, i = i })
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
		local pick, pickGain = nil, 0
		for _, adv in people do
			if not used[c.slot][adv] then
				local g = gainFor(state, adv, c.item, master)
				if g > pickGain then
					pick, pickGain = adv, g
				end
			end
		end
		if pick then
			used[c.slot][pick] = true
			local res = c.res
			if res.fxMargin == nil or c.value > res.fxMargin + EPS then
				res.fxLevel, res.fxUid, res.fxMargin = ChestFx.level(c.value, master.K), c.item.uid, c.value
			end
		end
	end
end

-- 明かす順（D-143・D-317・D-364）：段の低い順、同じ段は段を決めた倍率（fxMargin：D-505）の小さい順、同じなら開けた順。最後が一番派手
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

-- 別の世界の演出（最大の段だけ。ChestFxWorlds）--------------------------------
-- state.chestWorlds = {
--   seen = { [id] = true }, last = 最後に流した別の世界の演出の id か nil,
--   playedSeconds = 遊んだ時間の累計（オンラインだけ）, quietFrom = 最後の大きな出来事のときの累計, shownAt = 最後に別の世界の演出を流したときの累計か nil
-- }

-- 遊んだ時間を足す（オンラインの advance で呼ぶ）
function ChestFx.addPlayed(state: any, seconds: number)
	local W = state.chestWorlds
	W.playedSeconds += math.max(0, seconds)
end

-- 大きな出来事（初回踏破・転生）を記録する。初出しはここからしばらく待つ
function ChestFx.markEvent(state: any)
	local W = state.chestWorlds
	W.quietFrom = W.playedSeconds
end

-- 見た演出（表の順）
function ChestFx.seenWorlds(state: any, master: any): { any }
	local out = {}
	for _, w in master.chestFxWorlds.worlds do
		if state.chestWorlds.seen[w.id] then
			table.insert(out, w)
		end
	end
	return out
end

-- 次に初出しする演出（表の順でまだ見ていない最初の1つ。時間は見ない）。全部見ていれば nil
function ChestFx.nextWorld(state: any, master: any): any?
	for _, w in master.chestFxWorlds.worlds do
		if not state.chestWorlds.seen[w.id] then
			return w
		end
	end
	return nil
end

-- 絵と音を先に読んでおく演出：見た演出と、もうすぐ初出しの演出
function ChestFx.warmWorlds(state: any, master: any): { any }
	local out = ChestFx.seenWorlds(state, master)
	local w = ChestFx.nextWorld(state, master)
	if w and state.chestWorlds.playedSeconds >= (w.minutes - master.chestFxWorlds.warmMinutes) * 60 then
		table.insert(out, w)
	end
	return out
end

-- 今の開封で初出しする演出。まだ早い・大きな出来事の直後・前の別の世界の演出から近い、なら nil
function ChestFx.pendingWorld(state: any, master: any): any?
	local w = ChestFx.nextWorld(state, master)
	if w == nil then
		return nil
	end
	local W, T = state.chestWorlds, master.chestFxWorlds
	local played = W.playedSeconds
	if played < w.minutes * 60 then
		return nil
	end
	if W.shownAt and played - W.shownAt < T.gapMinutes * 60 then
		return nil
	end
	if played < (w.minutes + w.wait) * 60 and played - W.quietFrom < T.quietMinutes * 60 then
		return nil
	end
	return w
end

-- 最大の箱に流す演出を決めて記録する。戻り値は id（nil はいつもの最大の演出）と、初めて見るか
--   初出しの演出があればそれ。なければ、前の別の世界の演出（初出しも2回目からも）から repeatMinutes たっていれば、
--   見た演出から等確率（直前と同じものは避ける。1種しか見ていなければそれ）。たっていなければいつもの最大の演出
function ChestFx.takeWorld(state: any, rng: Rng.Rng, master: any): (string?, boolean)
	local W = state.chestWorlds
	local pending = ChestFx.pendingWorld(state, master)
	if pending then
		W.seen[pending.id] = true
		W.last = pending.id
		W.shownAt = W.playedSeconds
		return pending.id, true
	end
	if W.shownAt and W.playedSeconds - W.shownAt < master.chestFxWorlds.repeatMinutes * 60 then
		return nil, false
	end
	local seen = ChestFx.seenWorlds(state, master)
	local pool: { string } = {}
	for _, w in seen do
		if w.id ~= W.last or #seen == 1 then
			table.insert(pool, w.id)
		end
	end
	if #pool == 0 then
		return nil, false
	end
	W.last = pool[rng:int(1, #pool)]
	W.shownAt = W.playedSeconds
	return W.last, false
end

-- 別の世界の演出で出る品のグレード（ChestFxWorlds.gradeUp を足す。上限は鍛冶と同じ）
function ChestFx.worldGrade(grade: number, master: any): number
	return math.max(grade, math.min(master.K.smith.maxGrade, grade + master.chestFxWorlds.gradeUp))
end

-- 見た演出の Roblox バッジの番号（表の順。番号が 0 のものは除く）。全部見ていれば「8種すべて」も入る
function ChestFx.badgesFor(state: any, master: any): { number }
	local seen, t = state.chestWorlds.seen, master.chestFxWorlds
	local out: { number } = {}
	for _, w in t.worlds do
		if seen[w.id] and w.badgeId > 0 then
			table.insert(out, w.badgeId)
		end
	end
	if t.allBadge.badgeId > 0 then
		for _, id in t.allBadge.requires do
			if not seen[id] then
				return out
			end
		end
		table.insert(out, t.allBadge.badgeId)
	end
	return out
end

-- 台本専用の乱数（中身の抽選の並び state.rngCounter を変えない）。counter は開けた宝箱の通し番号
local FX_STREAM = 0x4658 -- 台本の乱数の系列の印（ゲームの数値ではない）
function ChestFx.scriptRng(seed: number, counter: number): Rng.Rng
	return Rng.new(Rng.derive(Rng.derive(seed, FX_STREAM), counter))
end

return ChestFx
