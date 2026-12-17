--!strict
-- 有料の抽選の品の確率の表（D-458 ⑤：全部の結果と本当の確率を出す。Roblox の paid random items の決まり）
--   手鏡：転生の顔の引き直しで出る顔のタイプの重み（appearanceLooksWeights）
--   チケット：雇用の面接と転生のボーナスの引き直し
--     雇用：5項目それぞれが範囲の中の整数から同じ確率で決まる（Hiring.rollStats）。合計の Great・Amazing の線を超える確率
--     転生：1項目のボーナス＝floor(上限 × u ^ p)（u は 0〜1 の一様、p は転生の回数で決まる偏り：06章）。
--       「上限の r 倍以上」になる確率 ＝ 1 − r ^ (1/p)（切り捨ての前の比で数える）

local Types = require("./Types")

local Odds = {}

-- 顔のタイプの確率 { { id, chance } }（合計 1）
function Odds.mirror(K: any): { { id: string, chance: number } }
	local sum = 0
	for _, w in K.appearanceLooksWeights do
		sum += w.weight
	end
	local out = {}
	for _, w in K.appearanceLooksWeights do
		table.insert(out, { id = w.id, chance = w.weight / sum })
	end
	return out
end

-- 雇用：項目ごとの範囲と1つの値の確率、合計が Great・Amazing の線以上になる確率
function Odds.hire(K: any): any
	local stats = {}
	-- 合計の分布（たたみ込み）
	local dist: { [number]: number } = { [0] = 1 }
	for _, s in Types.STAT_KEYS do
		local r = K.hireStatRange[s]
		local n = r.max - r.min + 1
		table.insert(stats, { id = s, min = r.min, max = r.max, each = 1 / n })
		local nextDist: { [number]: number } = {}
		for total, p in dist do
			for v = r.min, r.max do
				nextDist[total + v] = (nextDist[total + v] or 0) + p / n
			end
		end
		dist = nextDist
	end
	local great, amazing = 0, 0
	for total, p in dist do
		if total >= K.hireTotalGreat then
			great += p
		end
		if total >= K.hireTotalAmazing then
			amazing += p
		end
	end
	return { stats = stats, great = great, amazing = amazing }
end

-- 転生：newRebirthCount 回目の転生で、1項目のボーナスが上限の ratio 倍以上になる確率
function Odds.rebirthAtLeast(ratio: number, newRebirthCount: number, K: any): number
	local p = K.rebirthBonusSkewBase + K.rebirthBonusSkewPerRebirth * (newRebirthCount - 1)
	return 1 - ratio ^ (1 / p)
end

-- 転生の表：比の段（RATIOS）× 転生の回数（COUNTS）
Odds.RATIOS = { 0.9, 0.7, 0.5 }
Odds.COUNTS = { 1, 5, 10 }

function Odds.rebirth(K: any): { { ratio: number, chances: { number } } }
	local out = {}
	for _, r in Odds.RATIOS do
		local row = { ratio = r, chances = {} }
		for _, n in Odds.COUNTS do
			table.insert(row.chances, Odds.rebirthAtLeast(r, n, K))
		end
		table.insert(out, row)
	end
	return out
end

return Odds
