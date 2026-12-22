--!strict
-- lab.py の結果を、目標の表（src/data/BalanceTargets.luau）で判定する。判定の中身は Judge.luau（tools/balance と同じ）。
--   lune run tools/balance/labjudge -- --in 入力.json --out 出力.json
-- 入力：{ groups = { ["core/f0"] = { days, metrics = [seed の順の指標か false] } }, sim = 探索シミュレーターの指標か nil }

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Data = require("../../src/data")
local Judge = require("./Judge")
local MasterData = require("../../src/core/MasterData")

local args: { [string]: string } = {}
for i = 1, #process.args - 1 do
	local k = string.match(process.args[i], "^%-%-(.+)$")
	if k then
		args[k] = process.args[i + 1]
	end
end
local input = serde.decode("json", fs.readFile(assert(args["in"], "--in が必要")))
local master = MasterData.load(Data)

local out = {}
local function put(t: any, profile: string?, agg: any, days: number?)
	local r = Judge.judge(t, profile, agg, nil, days)
	table.insert(out, {
		id = t.id,
		name = t.name,
		profile = profile or "sim",
		status = r.status,
		goal = r.goal,
		summary = r.summary,
		details = r.details,
		mean = if type(agg.mean) == "number" then agg.mean else nil,
		se = if type(agg.se) == "number" then agg.se else nil,
	})
end

for _, t in master.balanceTargets.targets do
	if t.judge == "baseline" then
		continue -- 基準との差は、画面で実行どうしを並べて見る
	end
	if t.source == "autoplay" then
		for _, profile in t.profiles do
			local g = input.groups[`{profile}/f{t.friends or 0}`]
			if g then
				local values = {}
				for _, m in g.metrics do
					local v: any = false
					if m and m[t.metric] ~= nil then
						v = m[t.metric]
					end
					table.insert(values, v)
				end
				put(t, profile, Judge.aggregate(values, #values), g.days)
			end
		end
	elseif input.sim and input.sim[t.metric] ~= nil then
		put(t, nil, Judge.aggregate({ input.sim[t.metric] }, 1), nil)
	end
end
fs.writeFile(assert(args.out, "--out が必要"), serde.encode("json", out, false))
