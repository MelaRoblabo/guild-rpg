--!strict
-- 手引きの表（AnalyticsReport.rules：P1〜P15）で指標を判定する（MA-3、D-388・D-390）

local Rules = {}

export type Result = {
	matched: { any }, -- auto で当てはまったもの { rule, value }
	clear: { any }, -- auto で当てはまらなかったもの { rule, value }
	missing: { any }, -- auto で指標が取れなかったもの { rule }
	observe: { any }, -- 人が見るもの { rule }
}

local function hit(op: string, v: number, t: number): boolean
	if op == ">" then
		return v > t
	elseif op == ">=" then
		return v >= t
	elseif op == "<" then
		return v < t
	end
	return v <= t
end

function Rules.evaluate(indicators: { [string]: any }, report: any): Result
	local r: Result = { matched = {}, clear = {}, missing = {}, observe = {} }
	for _, rule in report.rules do
		if rule.kind == "observe" then
			table.insert(r.observe, { rule = rule })
		else
			local v = indicators[rule.metric]
			if type(v) ~= "number" then
				table.insert(r.missing, { rule = rule })
			elseif hit(rule.op, v, rule.value) then
				table.insert(r.matched, { rule = rule, value = v })
			else
				table.insert(r.clear, { rule = rule, value = v })
			end
		end
	end
	return r
end

return Rules
