--!strict
-- Journeys の設定（JourneysConfig）を計測の表から作る（D-387 ③。MA-2）
-- 形は Open Cloud の JourneysConfig：{ entries = { [journey 名] = { stages = { { stage_index, nodes = { { node_name } } } } } } }
-- 手で Creator Hub に打たない（表とずれないように、ここから作って出す）。

local Journeys = {}

function Journeys.build(analytics: any): { entries: { [string]: any } }
	local entries = {}
	for name, j in analytics.journeys do
		local stages = {}
		for i, nodes in j.stages do
			local list = {}
			for _, n in nodes do
				table.insert(list, { node_name = n })
			end
			table.insert(stages, { stage_index = i, nodes = list })
		end
		entries[name] = { stages = stages }
	end
	return { entries = entries }
end

return Journeys
