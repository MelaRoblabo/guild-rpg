--!strict
-- 転生（ゲーム仕様書07章 §2、D-024, D-071, D-072, Q-009, Q-021）
-- 抽選と適用の計算のみ。コマンドの検証は Game が行う。

local Formulas = require("./Formulas")
local Growth = require("./Growth")
local Rng = require("./Rng")
local Types = require("./Types")

local Rebirth = {}

-- 引き直しの比較：合計値（HP を含む5項目：D-404）
function Rebirth.total(stats: Types.StatBlock): number
	local n = 0
	for _, s in Types.STAT_KEYS do
		n += stats[s]
	end
	return n
end

-- 加算分の出来（D-404）：5項目それぞれの「加算分÷上限」の平均。上限が0の項目は数えない（項目がなければ 0）
function Rebirth.bonusRatio(bonus: Types.StatBlock, bonusMax: Types.StatBlock): number
	local sum, n = 0, 0
	for _, s in Types.STAT_KEYS do
		if bonusMax[s] > 0 then
			sum += bonus[s] / bonusMax[s]
			n += 1
		end
	end
	return if n > 0 then sum / n else 0
end

-- Total の光り方の段（D-404）："amazing"・"great"・nil（線は K.rebirthTotalAmazingRatio・K.rebirthTotalGreatRatio）
function Rebirth.totalTier(bonus: Types.StatBlock, bonusMax: Types.StatBlock, master: any): string?
	local r = Rebirth.bonusRatio(bonus, bonusMax)
	if r >= master.K.rebirthTotalAmazingRatio then
		return "amazing"
	end
	if r >= master.K.rebirthTotalGreatRatio then
		return "great"
	end
	return nil
end

-- 引き継ぎ分：転生前の素の値の1/2（端数切り捨て：Q-009）
function Rebirth.inherited(base: Types.StatBlock): Types.StatBlock
	local out: any = {}
	for _, s in Types.STAT_KEYS do
		out[s] = math.floor(base[s] / 2)
	end
	return out
end

-- 加算分の抽選（D-072）。乱数の消費順は STAT_KEYS の順
-- giftIds：大器晩成（D-314）で偏り p に掛ける値を探す。省略時は掛けない
function Rebirth.rollBonus(
	base: Types.StatBlock,
	newRebirthCount: number,
	rng: Rng.Rng,
	master: any,
	giftIds: { string }?
): Types.StatBlock
	local skew = if giftIds then Formulas.giftValue(giftIds, "rebirthSkewMult", master) else nil
	local out: any = {}
	for _, s in Types.STAT_KEYS do
		out[s] = Formulas.rollRebirthBonus(base[s], newRebirthCount, rng, master.K, skew)
	end
	return out
end

-- 加算分の上限（表示用）
function Rebirth.bonusMax(base: Types.StatBlock, master: any): Types.StatBlock
	local out: any = {}
	for _, s in Types.STAT_KEYS do
		out[s] = Formulas.rebirthBonusMax(base[s], master.K)
	end
	return out
end

-- 転生できるか（上限レベルに達していて、まだ上限を伸ばせる）
-- D-450：職の上限レベルに届いていると、転生しても上限が伸びないので、転職するまで転生できない（JOB_LEVEL_CAP）
function Rebirth.canRebirth(adv: any, master: any): string?
	if adv.level < adv.levelCap then
		return "LEVEL_NOT_AT_CAP"
	end
	local rebirthCap = Growth.rebirthLevelCap(adv.rebirthCount, master.K)
	if adv.levelCap >= master.K.levelCapMax or rebirthCap >= master.K.levelCapMax then
		return "MAX_REBIRTH"
	end
	if Growth.jobLevelCap(adv, master) <= rebirthCap then
		return "JOB_LEVEL_CAP"
	end
	return nil
end

-- 転生にいちばん近い冒険者（D-497：転生のやり方の窓）。上限レベルまでの残りが少ない人 → レベルの高い人 → uid の順。
-- 上限レベルに届いても転生できない人（転生の上限・職の上限レベル）は選ばない。いなければ nil
function Rebirth.closest(state: any, master: any): string?
	local bestUid: string?, bestLeft, bestLevel = nil, math.huge, 0
	for uid, adv in state.adventurers do
		local atCap = table.clone(adv)
		atCap.level = adv.levelCap
		if Rebirth.canRebirth(atCap, master) == nil then
			local left = math.max(0, adv.levelCap - adv.level)
			local better = left < bestLeft
				or (left == bestLeft and adv.level > bestLevel)
				or (left == bestLeft and adv.level == bestLevel and bestUid ~= nil and uid < bestUid)
			if better then
				bestUid, bestLeft, bestLevel = uid, left, adv.level
			end
		end
	end
	return bestUid
end

-- D-024：2・4・6回目の転生で増えるギフトを抽選する（未所持から、最大4）。増えない回は nil。
-- D-322：転生の始めに引き、顔を引き直しても変えない
function Rebirth.rollGift(adv: any, newRebirthCount: number, rng: Rng.Rng, master: any): string?
	local K = master.K
	if not table.find(K.rebirthGiftAddAt, newRebirthCount) or #adv.giftIds >= K.giftMax then
		return nil
	end
	local pool = {}
	for _, g in master.giftList do
		if not table.find(adv.giftIds, g.id) then
			table.insert(pool, g)
		end
	end
	if #pool == 0 then
		return nil
	end
	return rng:pickWeighted(pool, function(x)
		return x.weight
	end).id
end

-- 転生を確定する。追加したギフトID（なければ nil）を返す
-- D-322：ギフトはセッションを始めたときに引いたもの（session.giftRolled）。旧版の途中のセッションはここで引く
function Rebirth.apply(adv: any, session: any, bonus: Types.StatBlock, rng: Rng.Rng, master: any): string?
	local K = master.K
	for _, s in Types.STAT_KEYS do
		adv.baseStats[s] = session.inherited[s] + bonus[s]
	end
	adv.rebirthCount += 1
	adv.level = 1
	adv.exp = 0
	Growth.syncLevelCap(adv, master) -- 転生の上限と職の上限の小さい方（D-071・D-450）
	local giftId = if session.giftRolled then session.giftId else Rebirth.rollGift(adv, adv.rebirthCount, rng, master)
	if giftId and not table.find(adv.giftIds, giftId) and #adv.giftIds < K.giftMax then
		table.insert(adv.giftIds, giftId)
		return giftId
	end
	return nil
end

-- 転生費用（D-080）：転生回数に応じて rebirthCost から引く
function Rebirth.cost(adv: any, master: any): number
	return master.K.rebirthCost[adv.rebirthCount + 1] or 0
end

return Rebirth
