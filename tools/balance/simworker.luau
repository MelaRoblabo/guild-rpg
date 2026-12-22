--!strict
-- 探索シミュレーターの指標（SimMetrics.luau）だけを JSON で書く。lab.py が1つの仕事として起動する。
--   lune run tools/balance/simworker -- --out 出力.json [--set パス=値 ...]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Data = require("../../src/data")
local MasterData = require("../../src/core/MasterData")
local Overrides = require("./Overrides")
local Settings = require("./Settings")
local SimMetrics = require("./SimMetrics")

local out: string? = nil
local sets = {}
for i = 1, #process.args - 1 do
	if process.args[i] == "--out" then
		out = process.args[i + 1]
	elseif process.args[i] == "--set" then
		table.insert(sets, Overrides.parse(process.args[i + 1]))
	end
end
Overrides.apply(Data, sets)
local master = MasterData.load(Data)
local names = {}
for _, t in master.balanceTargets.targets do
	if t.source == "sim" and not table.find(names, t.metric) then
		table.insert(names, t.metric)
	end
end
local values = SimMetrics.compute(master, names, Settings.simRuns, Settings.simSeed)
fs.writeFile(assert(out, "--out が必要"), serde.encode("json", values, false))
