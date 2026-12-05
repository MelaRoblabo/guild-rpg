--!strict
-- 計測のツール（D-387〜D-390。MA-2・MA-3）
-- 使い方:
--   lune run tools/analytics -- journeys
--       計測の表（src/data/Analytics.luau）から JourneysConfig を作り、out/analytics/JourneysConfig.json に書く
--   lune run tools/analytics -- journeys --upload --universe <universeId> [--publish]
--       Open Cloud の下書きを置き換える（PUT …/repositories/JourneysConfig/draft:overwrite）。--publish で公開まで行う。
--       キーは環境変数 ROBLOX_CONFIG_KEY（universe:write の権限）。キーは画面にもファイルにも書かない。
--       公開はゲームの計測の設定を変えるので、人が確かめてから行う。

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Data = require("../src/data")
local MasterData = require("../src/core/MasterData")
local Journeys = require("@self/Journeys")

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

local mode = positional[1] or "journeys"
if mode == "journeys" then
	journeys()
else
	print(`知らない命令: {mode}（journeys）`)
	process.exit(1)
end
