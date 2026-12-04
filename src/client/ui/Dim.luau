--!strict
-- 入口を薄くする（チュートリアル中の今使わない入口：D-375）。中の部品の透明度を上げ、戻すときは元の値に戻す。
-- 幕を重ねると、中を横に並べるボタン（UIListLayout）では並びに入ってボタンが伸びるので、透明度で薄くする
local Dim = {}

local DIM = 0.45 -- 薄くする度合い（見本の不透明度 0.55）
local dimmed: { [GuiObject]: { [Instance]: { [string]: number } } } = setmetatable({}, { __mode = "k" }) :: any
function Dim.set(g: GuiObject, on: boolean)
	local saved = dimmed[g]
	if on and saved == nil then
		local store: { [Instance]: { [string]: number } } = {}
		local function dimOne(x: Instance)
			local r: { [string]: number } = {}
			if x:IsA("GuiObject") then
				r.BackgroundTransparency = x.BackgroundTransparency
				x.BackgroundTransparency = x.BackgroundTransparency + (1 - x.BackgroundTransparency) * DIM
			end
			if x:IsA("TextLabel") or x:IsA("TextButton") then
				r.TextTransparency = x.TextTransparency
				x.TextTransparency = x.TextTransparency + (1 - x.TextTransparency) * DIM
			end
			if x:IsA("ImageLabel") or x:IsA("ImageButton") then
				r.ImageTransparency = x.ImageTransparency
				x.ImageTransparency = x.ImageTransparency + (1 - x.ImageTransparency) * DIM
			end
			if x:IsA("UIStroke") then
				r.Transparency = x.Transparency
				x.Transparency = x.Transparency + (1 - x.Transparency) * DIM
			end
			if next(r) then
				store[x] = r
			end
		end
		dimOne(g)
		for _, x in g:GetDescendants() do
			if x.Name ~= "GuideGlow" and x.Name ~= "GuideFinger" then
				dimOne(x)
			end
		end
		dimmed[g] = store
	elseif not on and saved then
		for x, r in saved do
			for k, v in r do
				(x :: any)[k] = v
			end
		end
		dimmed[g] = nil
	end
end

return Dim
