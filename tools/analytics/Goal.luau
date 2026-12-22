--!strict
-- 目標（AnalyticsReport.goal）からの逆算（docs/reports/KPI_design.md §2）
--   同時接続の平均 ＝ DAU × 1人1日の遊んだ分 ÷ 1440。最大 ＝ 平均 × peakPerAverage
--   DAU（落ち着いたとき）＝ 1日の新しい人 × 1人が残す延べ日数（1 ＋ 継続率の合計）
--   月の売上 ＝ DAU × ARPDAU × 30。ARPDAU ＝ 課金率 × ARPPU

local Goal = {}

local MINUTES_PER_DAY = 1440

-- 1人が残す延べ日数：始めた日の1日 ＋ 1〜days 日目の継続率の合計。
-- D1・D7・D30 の間は両対数の直線でつなぎ、D30 より先は D7→D30 の傾きで伸ばす
function Goal.lifetimeDays(d1: number, d7: number, d30: number, days: number): number
	if d1 <= 0 or d7 <= 0 or d30 <= 0 then
		return 1 + math.max(0, d1)
	end
	local early = math.log(d7 / d1) / math.log(7)
	local late = math.log(d30 / d7) / math.log(30 / 7)
	local total = 1
	for t = 1, days do
		total += if t <= 7 then d1 * t ^ early else d7 * (t / 7) ^ late
	end
	return total
end

export type Need = {
	playtime: number,
	peakPerAverage: number,
	dauForCcu: number, -- 同時接続の目標に要る DAU
	arpdau: number, -- その DAU で売上の目標に要る ARPDAU
	lifetimeDays: number,
	newPerDay: number, -- その DAU を保つのに要る1日の新しい人
}

-- 遊んだ分・継続率のときに、目標に要る数
function Goal.need(
	goal: any,
	v: { playtime: number, d1: number, d7: number, d30: number, peakPerAverage: number? }
): Need
	local ppa = v.peakPerAverage or goal.peakPerAverage
	local dau = goal.peakCcu / ppa * MINUTES_PER_DAY / v.playtime
	local life = Goal.lifetimeDays(v.d1, v.d7, v.d30, goal.lifetimeWindowDays)
	return {
		playtime = v.playtime,
		peakPerAverage = ppa,
		dauForCcu = dau,
		arpdau = goal.revenuePerMonth / goal.daysPerMonth / dau,
		lifetimeDays = life,
		newPerDay = dau / life,
	}
end

function Goal.averageCcu(dau: number, playtime: number): number
	return dau * playtime / MINUTES_PER_DAY
end

return Goal
