--!strict
-- 計測のツール（D-387〜D-390。MA-2・MA-3）
-- 使い方:
--   lune run tools/analytics -- journeys
--       計測の表（src/data/Analytics.luau）から JourneysConfig を作り、out/analytics/JourneysConfig.json に書く
--   lune run tools/analytics -- journeys --upload --universe <universeId> [--publish]
--       Open Cloud の下書きを置き換える（PUT …/repositories/JourneysConfig/draft:overwrite）。--publish で公開まで行う。
--       キーは環境変数 ROBLOX_CONFIG_KEY（universe:write の権限）。キーは画面にもファイルにも書かない。
--       公開はゲームの計測の設定を変えるので、人が確かめてから行う。
--   lune run tools/analytics -- fetch --universe <universeId> --start 2027-01-01 --end 2027-01-08 [--prev <要約.json>]
--       Analytics Query API から1週間分を取り、out/analytics/<end>-raw.json（答え）・<end>.json（次の週と比べる要約）・
--       <end>.md（Notion に貼る報告）を書く。キーは環境変数 ROBLOX_ANALYTICS_KEY（universe.analytics:read）。
--   lune run tools/analytics -- report --raw <答え.json> --start … --end … [--prev <要約.json>]
--       取り込んだ答えから報告だけを作り直す（キーは要らない）
--   lune run tools/analytics -- sample
--       見本の答え（tools/analytics/Sample）で報告を作る。報告の形を確かめる用（out/analytics/sample.md）

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Data = require("../src/data")
local MasterData = require("../src/core/MasterData")
local ApiSpec = require("@self/ApiSpec")
local Client = require("@self/Client")
local Indicators = require("@self/Indicators")
local Journeys = require("@self/Journeys")
local Queries = require("@self/Queries")
local Report = require("@self/Report")
local Sample = require("@self/Sample")
local Snapshot = require("@self/Snapshot")

local positional, flags, opts = {}, {}, {}
do
	local i = 1
	local a = process.args
	while i <= #a do
		local v = a[i]
		if v == "--upload" or v == "--publish" then
			flags[string.sub(v, 3)] = true
		elseif string.sub(v, 1, 2) == "--" and #v > 2 then
			opts[string.sub(v, 3)] = a[i + 1]
			i += 1
		elseif v ~= "--" then
			table.insert(positional, v)
		end
		i += 1
	end
end

local BASE = "https://apis.roblox.com/creator-configs-public-api/v1/configs/universes"

local function request(method: string, url: string, key: string, body: any?): any
	local res = net.request({
		url = url,
		method = method :: any,
		headers = { ["x-api-key"] = key, ["Content-Type"] = "application/json" },
		body = if body then serde.encode("json", body) else nil,
	})
	if not res.ok then
		error(`{method} {url} → {res.statusCode} {res.body}`)
	end
	return if res.body ~= "" then serde.decode("json", res.body) else {}
end

local function journeys()
	local master = MasterData.load(Data)
	local config = Journeys.build(master.analytics)
	fs.writeDir("out/analytics")
	fs.writeFile("out/analytics/JourneysConfig.json", serde.encode("json", config, true))
	print("out/analytics/JourneysConfig.json に書いた")
	for name, j in config.entries do
		print(`  {name}: 段 {#j.stages}`)
	end
	if not flags.upload then
		return
	end
	local universe = opts.universe or process.env.ROBLOX_UNIVERSE_ID
	local key = process.env.ROBLOX_CONFIG_KEY
	if universe == nil or key == nil or key == "" then
		error("--universe（または ROBLOX_UNIVERSE_ID）と環境変数 ROBLOX_CONFIG_KEY が要る")
	end
	local repo = `{BASE}/{universe}/repositories/JourneysConfig`
	local draft = request("PUT", `{repo}/draft:overwrite`, key, config)
	print("下書きを置き換えた")
	if not flags.publish then
		print("公開はまだ（Creator Hub で下書きを確かめてから --publish）")
		return
	end
	local hash = draft.draftHash
	if hash == nil then
		hash = request("GET", `{repo}/draft`, key).draftHash
	end
	if hash == nil then
		error("下書きの draftHash が取れない（Creator Hub で公開してください）")
	end
	local r = request("POST", `{repo}/publish`, key, {
		draftHash = hash,
		message = "Data/Analytics の journeys から（tools/analytics）",
		deploymentStrategy = "Immediate",
	})
	print(`公開した（configVersion {tostring(r.configVersion)}）`)
end

-- 答えの束 → 要約と報告を書く
local function writeReport(answers: { [string]: any }, name: string, meta: any)
	local master = MasterData.load(Data)
	local series, problems = Snapshot.build(answers)
	local indicators = Indicators.compute(series, master)
	local prev = nil
	if opts.prev then
		prev = serde.decode("json", fs.readFile(opts.prev))
	end
	local summary = Report.summary(indicators)
	local json = serde.encode("json", summary, false)
	meta.problems = problems
	local md = Report.build(indicators, prev, master, meta, json)
	fs.writeDir("out/analytics")
	fs.writeFile(`out/analytics/{name}.json`, serde.encode("json", summary, true))
	fs.writeFile(`out/analytics/{name}.md`, md)
	print(`out/analytics/{name}.md（報告）と {name}.json（次の週と比べる要約）に書いた`)
	if #problems > 0 then
		print(`取れなかった問い合わせ {#problems} 件（報告の §9）`)
	end
end

local function needDates(): (string, string)
	local s, e = opts.start, opts["end"]
	if
		s == nil
		or e == nil
		or not string.match(s, "^%d%d%d%d%-%d%d%-%d%d$")
		or not string.match(e, "^%d%d%d%d%-%d%d%-%d%d$")
	then
		error("--start と --end（YYYY-MM-DD）が要る")
	end
	return s, e
end

local function fetch()
	local s, e = needDates()
	local universe = opts.universe or process.env.ROBLOX_UNIVERSE_ID
	local key = process.env.ROBLOX_ANALYTICS_KEY
	if universe == nil or key == nil or key == "" then
		error("--universe（または ROBLOX_UNIVERSE_ID）と環境変数 ROBLOX_ANALYTICS_KEY が要る")
	end
	local master = MasterData.load(Data)
	local queries = Queries.list(`{s}T00:00:00Z`, `{e}T00:00:00Z`, master)
	for _, q in queries do
		local why = if q.kind == "metric" then ApiSpec.check(q.body) else nil
		if why then
			error(`問い合わせ {q.id} が資料の決まりに合わない：{why}`)
		end
	end
	print(`{#queries} 件を問い合わせる（1分に30回まで）`)
	local answers = Client.run(universe, key, queries, print)
	fs.writeDir("out/analytics")
	fs.writeFile(`out/analytics/{e}-raw.json`, serde.encode("json", answers, true))
	writeReport(answers, e, { startTime = s, endTime = e })
end

local function report()
	local s, e = needDates()
	if opts.raw == nil then
		error("--raw <答え.json> が要る")
	end
	writeReport(serde.decode("json", fs.readFile(opts.raw)), e, { startTime = s, endTime = e })
end

local function sample()
	local master = MasterData.load(Data)
	writeReport(
		Sample.answers(master),
		"sample",
		{ startTime = "見本", endTime = "見本（本物の数字ではない）" }
	)
end

local mode = positional[1] or "journeys"
if mode == "journeys" then
	journeys()
elseif mode == "fetch" then
	fetch()
elseif mode == "report" then
	report()
elseif mode == "sample" then
	sample()
else
	print(`知らない命令: {mode}（journeys・fetch・report・sample）`)
	process.exit(1)
end
