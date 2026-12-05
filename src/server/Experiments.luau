--!strict
-- A/B テストの値を ConfigService から読み、その人のマスターデータを作る（D-389。MA-4。11章 §11）
-- 上書きできる値の一覧は src/data/Analytics.luau の overrides。一覧が空なら ConfigService を呼ばない。
-- GetValue を呼んだときに、そのキーで動いている A/B テストへの割り当てが決まる（Roblox の仕様）。読むのは入ったときに1回。
-- 読めない・範囲の外・作り直しに失敗したときは、元のマスターデータで遊ぶ（ゲームは止めない）。
-- Studio では ConfigService:SetTestingValue(config, 値) で試せる（その遊びの間だけ）。

local ConfigService = game:GetService("ConfigService")

local Overrides = require("@game/ReplicatedStorage/Core/Overrides")

local Experiments = {}

-- その人の上書きの値と、作り直したマスターデータ（上書きがなければ base のまま、値は空）
function Experiments.forPlayer(player: Player, base: any): (any, { [string]: number })
	local list = base.analytics.overrides
	if #list == 0 then
		return base, {}
	end
	local ok, snapOrErr = pcall(function()
		return ConfigService:GetConfigForPlayerAsync(player)
	end)
	if not ok then
		warn(`[Experiments] 設定を読めなかった（{player.UserId}）：{snapOrErr}`)
		return base, {}
	end
	local snap = snapOrErr :: any
	local values = Overrides.resolve(list, function(key: string): any
		local okGet, v = pcall(function()
			return snap:GetValue(key)
		end)
		return if okGet then v else nil
	end)
	local master, err = Overrides.master(base.raw, values, list)
	if err then
		warn(`[Experiments] 上書きでマスターデータを作れなかった（{player.UserId}）：{err}`)
		return base, {}
	end
	if master == nil then
		return base, {}
	end
	local parts = {}
	for k, v in values do
		table.insert(parts, `{k}={v}`)
	end
	table.sort(parts)
	print(`[Experiments] {player.Name} の上書き：{table.concat(parts, " ")}`)
	return master, values
end

return Experiments
