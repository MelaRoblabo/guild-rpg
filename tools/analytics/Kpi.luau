--!strict
-- KPI の表（AnalyticsReport.kpis）の判定（docs/reports/KPI_design.md §4・§5）
--   gate がある KPI は段ごとの値で、ない KPI はほかのゲームとの比べ（段1＝中央値、段2・3＝上位10%）で見る

local Kpi = {}

export type Row = {
	kpi: any,
	value: number?,
	target: number?, -- 今の段の目安
	median: number?, -- ほかのゲームの中央値
	top: number?, -- ほかのゲームの上位10%
	status: string, -- pass・fail・missing（数字がない）・nobar（目安がない）
}

local function judge(kpi: any, value: number?, target: number?): string
	if value == nil then
		return "missing"
	elseif target == nil then
		return "nobar"
	end
	local ok = if kpi.lower then value <= target else value >= target
	return if ok then "pass" else "fail"
end

function Kpi.rows(I: { [string]: any }, report: any, stage: number): { Row }
	local out = {}
	for _, k in report.kpis do
		local b = (I.benchmarks or {})[k.bench or ""] or {}
		local top = if k.lower then b["10"] else b["90"]
		local target = if k.gate then k.gate[stage] elseif stage == 1 then b["50"] else top
		local value = if type(I[k.metric]) == "number" then I[k.metric] else nil
		table.insert(out, {
			kpi = k,
			value = value,
			target = target,
			median = b["50"],
			top = top,
			status = judge(k, value, target),
		})
	end
	return out
end

-- 今の段：段1から順に、必須（must）の KPI が全部通っている段の次。数字がない間は進まない（比べる相手がないだけの KPI は止めない）
function Kpi.stage(I: { [string]: any }, report: any): number
	for stage = 1, #report.stages do
		for _, r in Kpi.rows(I, report, stage) do
			if r.kpi.must and (r.status == "fail" or r.status == "missing") then
				return stage
			end
		end
	end
	return #report.stages
end

-- 目標にいちばん足りない掛け算の項（今 ÷ 最後の段の目安。小さいほど足りない）。小さい順
function Kpi.gaps(I: { [string]: any }, report: any): { { kpi: any, ratio: number } }
	local out = {}
	for _, r in Kpi.rows(I, report, #report.stages) do
		if r.kpi.lever and r.value and r.target and r.target > 0 then
			table.insert(out, { kpi = r.kpi, ratio = r.value / r.target })
		end
	end
	table.sort(out, function(a, b)
		return a.ratio < b.ratio
	end)
	return out
end

return Kpi
