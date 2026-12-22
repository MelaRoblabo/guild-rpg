--!strict
-- Analytics Query API の答えを、次元つきの系列の表にする（MA-3）
-- 答えの形（資料の例）：{ done = true, response = { values = { { breakdowns = { { dimension, value } }, dataPoints = { { time, value } } } } } }
-- 失敗は { done = true, error = { code, message } }。ここで読むのはこの形だけ（形が変わったらここを直す）。

local Snapshot = {}

export type Series = { dims: { [string]: string }, points: { { time: string, value: number } } }

-- 1つの答え → 系列の一覧。失敗・形が違うときは nil と理由
function Snapshot.series(answer: any): ({ Series }?, string?)
	if type(answer) ~= "table" then
		return nil, "答えがない"
	end
	if answer.error then
		return nil, `{tostring(answer.error.code)} {tostring(answer.error.message)}`
	end
	-- Benchmarks API の形：{ result = { values = { { breakdownValue, dataPoints } } } }。比べる相手がないと values がない
	if type(answer.result) == "table" then
		if type(answer.result.values) ~= "table" then
			return nil, "比べる相手の数字がない"
		end
		answer = { response = { values = answer.result.values } }
	end
	local values = answer.response and answer.response.values
	if type(values) ~= "table" then
		return nil, "response.values がない"
	end
	local out: { Series } = {}
	for _, v in values do
		local dims = {}
		for _, b in v.breakdowns or v.breakdownValue or {} do
			dims[tostring(b.dimension)] = tostring(b.value)
		end
		local points = {}
		for _, p in v.dataPoints or {} do
			if type(p.value) == "number" then
				table.insert(points, { time = tostring(p.time), value = p.value })
			end
		end
		table.insert(out, { dims = dims, points = points })
	end
	return out, nil
end

-- 系列の値の合計（期間の全部の点）
function Snapshot.sum(s: Series): number
	local t = 0
	for _, p in s.points do
		t += p.value
	end
	return t
end

-- 系列の値の平均（日ごとの指標を週でならす）
function Snapshot.mean(s: Series): number?
	if #s.points == 0 then
		return nil
	end
	return Snapshot.sum(s) / #s.points
end

-- 系列の最後の n 点の平均（遅れて決まる日ごとの指標）
function Snapshot.lastMean(s: Series, n: number): number?
	local t, c = 0, 0
	for i = math.max(1, #s.points - n + 1), #s.points do
		t += s.points[i].value
		c += 1
	end
	return if c > 0 then t / c else nil
end

-- 系列のいちばん大きい値
function Snapshot.max(s: Series): number?
	local best: number? = nil
	for _, p in s.points do
		best = if best then math.max(best, p.value) else p.value
	end
	return best
end

-- 問い合わせの id「まとまり:次元=値」は、同じまとまりの1つの一覧にして、次元の値を系列に付ける（Queries）
-- 答えの束 { [問い合わせの id] = 答え } → { [id] = 系列の一覧 }、失敗の一覧
function Snapshot.build(answers: { [string]: any }): ({ [string]: { Series } }, { string })
	local out, problems = {}, {}
	for id, answer in answers do
		local s, why = Snapshot.series(answer)
		if s then
			local group, dim, value = string.match(id, "^(.-):(.-)=(.*)$")
			if group then
				local list = out[group] or {}
				for _, one in s do
					one.dims[dim :: string] = value :: string
					table.insert(list, one)
				end
				out[group] = list
			else
				out[id] = s
			end
		else
			table.insert(problems, `{id}: {why}`)
		end
	end
	table.sort(problems)
	return out, problems
end

return Snapshot
