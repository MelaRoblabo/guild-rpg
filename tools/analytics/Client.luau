--!strict
-- Analytics Query API へ問い合わせる（MA-3）。universe とキーは外から受け取る（コードに書かない。場所が変わっても同じ）。
--   POST https://apis.roblox.com/analytics-query-api/v1/universes/{universe}/metrics
--   202 なら答えの path を GET https://apis.roblox.com/analytics-query-api/{path} で done になるまで待つ
-- 上限は POST が1分に30回（キーの持ち主ごと）なので、問い合わせの間を空ける。待ちの間隔と最大の待ちは資料にないので、ここで決める。
--   POST https://apis.roblox.com/analytics-benchmark/v1/universes/{universe}/benchmarks（ほかのゲームとの比べ。すぐ答えが返る）
-- まだ本物の場所では試していない（最初の取り込みで確かめる）。

local net = require("@lune/net")
local serde = require("@lune/serde")
local task = require("@lune/task")

local Client = {}

local BASE = "https://apis.roblox.com/analytics-query-api"
local BENCHMARK = "https://apis.roblox.com/analytics-benchmark"
local GAP_SECONDS = 2.1 -- POST の間（1分に30回まで）
local POLL_SECONDS = 2
local POLL_TRIES = 90

local function call(method: string, url: string, key: string, body: any?): (number, any)
	local res = net.request({
		url = url,
		method = method :: any,
		headers = { ["x-api-key"] = key, ["Content-Type"] = "application/json" },
		body = if body then serde.encode("json", body) else nil,
	})
	local ok, decoded = pcall(serde.decode, "json" :: any, res.body)
	return res.statusCode, if ok then decoded else { error = { code = res.statusCode, message = res.body } }
end

-- 1つの問い合わせ → 答え（done の形。失敗も { done = true, error } の形にそろえる）
function Client.query(universe: string, key: string, body: any): any
	local status, answer = call("POST", `{BASE}/v1/universes/{universe}/metrics`, key, body)
	if status ~= 200 and status ~= 202 then
		local e = if type(answer) == "table" and answer.error then answer.error else { message = tostring(answer) }
		return { done = true, error = { code = e.code or status, message = e.message or tostring(status) } }
	end
	local tries = 0
	while type(answer) == "table" and answer.done ~= true and answer.path and tries < POLL_TRIES do
		task.wait(POLL_SECONDS)
		tries += 1
		local s, a = call("GET", `{BASE}/{answer.path}`, key)
		if s ~= 200 and s ~= 202 then
			return { done = true, error = { code = s, message = "待っている間に失敗" } }
		end
		answer = a
	end
	if type(answer) ~= "table" or answer.done ~= true then
		return { done = true, error = { code = 0, message = "時間内に終わらなかった" } }
	end
	return answer
end

-- ほかのゲームとの比べ → 答え
function Client.benchmark(universe: string, key: string, body: any): any
	local status, answer = call("POST", `{BENCHMARK}/v1/universes/{universe}/benchmarks`, key, body)
	if status ~= 200 then
		return { done = true, error = { code = status, message = "比べる数字を取れなかった" } }
	end
	return answer
end

-- 問い合わせの一覧をまとめて → { [id] = 答え }
function Client.run(universe: string, key: string, queries: { any }, log: ((string) -> ())?): { [string]: any }
	local out = {}
	for i, q in queries do
		if i > 1 then
			task.wait(GAP_SECONDS)
		end
		if log then
			log(`  {i}/{#queries} {q.id}（{q.body.metric}）`)
		end
		out[q.id] = if q.kind == "benchmark"
			then Client.benchmark(universe, key, q.body)
			else Client.query(universe, key, q.body)
	end
	return out
end

return Client
