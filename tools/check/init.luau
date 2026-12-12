--!strict
-- まとめて確認する：StyLua（整形チェック）→ selene → マスターデータ検証 → 全テスト → バランスの成績表が動くか
-- 使い方: lune run tools/check

local process = require("@lune/process")

local MasterData = require("../src/core/MasterData")
local Data = require("../src/data")

local TARGETS = { "src", "tools", "tests" }
-- selene は Roblox API を使うかどうかで標準ライブラリを分ける（11章 §1）
local LUAU_TARGETS = { "src/core", "src/data", "tools", "tests" }
local ROBLOX_TARGETS = { "src/server", "src/client", "src/first" }

local failed = false

local function step(name: string, cmd: string, args: { string })
	print(`\n== {name} ==`)
	local ok, result = pcall(process.exec, cmd, args, { stdio = "inherit" })
	if not ok then
		print(`起動できません: {cmd}（rokit install を実行してください）`)
		failed = true
	elseif not result.ok then
		failed = true
	else
		print("OK")
	end
end

step("StyLua", "stylua", { "--check", table.unpack(TARGETS) })
step("selene（luau）", "selene", LUAU_TARGETS)
step("selene（roblox）", "selene", { "--config", "selene.roblox.toml", table.unpack(ROBLOX_TARGETS) })

print("\n== マスターデータ検証 ==")
local issues = MasterData.validate(Data)
if #issues > 0 then
	print(MasterData.formatIssues(issues))
end
local hasError = false
for _, i in issues do
	hasError = hasError or i.level == "error"
end
if hasError then
	failed = true
else
	print("OK")
end

step("テスト", "lune", { "run", "tools/test" })
-- バランスの成績表が今の仕様で動くか（判定はしない。MB）。本番の判定は lune run tools/balance
step("バランスの成績表（動くか）", "lune", { "run", "tools/balance", "--", "--quick", "--quiet" })

print(if failed then "\n✗ check 失敗" else "\n✓ check 成功")
process.exit(if failed then 1 else 0)
