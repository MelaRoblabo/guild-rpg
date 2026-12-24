--!strict
-- 開封演出の「別の世界」の土台：空・光・空気・地形を、演出の間だけ入れ替えて元に戻す。画面をおおう白（光）もここ。
--   - apply(環境) で切り替える（何度でも。最初の1回だけ元の値を覚える）。leave で部屋に戻す（二度呼んでもよい）。
--   - 露出・色・ブルーム・光の筋は FxLighting が元の値を覚えているので、ここでは値を入れるだけ（戻すのは FxLighting）。
--   - どれもこの端末だけの変更（サーバーにもほかの人にも届かない）。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Create = require("../ui/Create")
local FxLighting = require("./FxLighting")
local Motion = require("../ui/Motion")

local new = Create.new

local FxWorld = {}

export type Env = {
	lighting: { [string]: any }?, -- Lighting のプロパティ
	atmosphere: { [string]: any }?, -- Atmosphere のプロパティ
	grade: { [string]: any }?, -- MapGrade（戻すのは FxLighting）
	bloom: { [string]: any }?, -- MapBloom（戻すのは FxLighting）
	rays: { [string]: any }?, -- MapRays（戻すのは FxLighting）
	exposure: number?, -- 露出（戻すのは FxLighting）
	sky: { [string]: any }?, -- 空（Sky のプロパティ。書かなければ標準の空）
	clouds: { [string]: any }?, -- 動く雲
	wind: Vector3?,
	terrain: { [string]: any }?, -- Terrain のプロパティ
	ground: { [Enum.Material]: Color3 }?, -- 地形の材質の色
}

type Undo = { () -> () }
local undo: Undo? = nil
local sky: Sky? = nil
local clouds: Clouds? = nil

-- 値を入れる。list を渡すと、元に戻す手順を積む
local function set(inst: Instance?, props: { [string]: any }?, list: Undo?)
	if inst == nil or props == nil then
		return
	end
	local target = inst :: any
	for key, value in props do
		local ok, old = pcall(function()
			return target[key]
		end)
		if ok then
			local wrote = pcall(function()
				target[key] = value
			end)
			if wrote and list then
				table.insert(list, function()
					target[key] = old
				end)
			end
		end
	end
end

local function vignette(): Instance?
	local pg = (Players.LocalPlayer :: Player):FindFirstChild("PlayerGui")
	return if pg then pg:FindFirstChild("MapVignette") else nil
end

function FxWorld.active(): boolean
	return undo ~= nil
end

function FxWorld.apply(env: Env)
	local list: Undo = undo or {}
	if undo == nil then
		undo = list
		-- 部屋の空は、別の世界の間だけ外しておく
		for _, s in Lighting:GetChildren() do
			if s:IsA("Sky") then
				s.Parent = nil
				table.insert(list, function()
					s.Parent = Lighting
				end)
			end
		end
		set(Lighting:FindFirstChildOfClass("DepthOfFieldEffect"), { Enabled = false }, list)
	end
	if sky then
		sky:Destroy()
	end
	set(vignette(), { Enabled = false }, list) -- 地図の画面の端の暗がりは、空の下では重い
	local s = Instance.new("Sky")
	s.Name = "FxWorldSky"
	set(s, env.sky)
	s.Parent = Lighting
	sky = s
	if clouds then
		clouds:Destroy()
		clouds = nil
	end
	local terrain = Workspace.Terrain
	if env.clouds then
		local c = Instance.new("Clouds")
		c.Name = "FxWorldClouds"
		set(c, env.clouds)
		c.Parent = terrain
		clouds = c
	end
	set(Lighting, env.lighting, list)
	set(Lighting:FindFirstChildOfClass("Atmosphere"), env.atmosphere, list)
	set(Lighting:FindFirstChild("MapGrade"), env.grade)
	set(Lighting:FindFirstChild("MapBloom"), env.bloom)
	set(Lighting:FindFirstChild("MapRays"), env.rays)
	if env.exposure then
		Lighting.ExposureCompensation = env.exposure
	end
	if env.wind then
		set(Workspace, { GlobalWind = env.wind }, list)
	end
	set(terrain, env.terrain, list)
	for material, color in env.ground or {} do
		local old = terrain:GetMaterialColor(material)
		terrain:SetMaterialColor(material, color)
		table.insert(list, function()
			terrain:SetMaterialColor(material, old)
		end)
	end
end

-- 部屋へ戻す（積んだ手順を逆の順に）
function FxWorld.leave()
	local list = undo
	if list == nil then
		return
	end
	undo = nil
	if sky then
		sky:Destroy()
		sky = nil
	end
	if clouds then
		clouds:Destroy()
		clouds = nil
	end
	for i = #list, 1, -1 do
		list[i]()
	end
	FxLighting.scene("normal", 0)
end

-- 画面をおおう光。「点滅を減らす」（D-145）なら、明るさを抑えた淡いクリーム色
export type Veil = {
	gui: ScreenGui, -- 白より手前に重ねる物（羽根など）の置き場
	fill: (seconds: number) -> (), -- 画面を満たす
	recede: (seconds: number, horizon: number) -> (), -- 地平線（画面の上から 0〜1）へ引いていく
	destroy: () -> (),
}

function FxWorld.veil(): Veil
	local pg = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Name = "FxVeil"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None -- 端末の欠けの所まで覆う
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false
	local frame = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = if Motion.reduced() then Color3.fromRGB(168, 160, 142) else Color3.fromRGB(255, 252, 242),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	}) :: Frame
	gui.Parent = pg
	local gradient: UIGradient? = nil
	return {
		gui = gui,
		fill = function(seconds: number)
			if gradient then
				gradient:Destroy()
				gradient = nil
			end
			TweenService:Create(
				frame,
				TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ BackgroundTransparency = 0 }
			):Play()
		end,
		recede = function(seconds: number, horizon: number)
			local g = Instance.new("UIGradient")
			g.Rotation = 90
			g.Transparency = NumberSequence.new(0)
			g.Parent = frame
			gradient = g
			frame.BackgroundTransparency = 0
			local v = Instance.new("NumberValue")
			local SOFT = 0.3 -- 白の縁のぼけ（画面の高さに対して）
			local reach = math.max(horizon, 1 - horizon)
			v.Changed:Connect(function(k)
				-- 白の帯の半分の幅。最後は縁のぼけの分まで細くなって消える
				local half = reach - k * (reach + SOFT)
				local keys = {}
				for i = 0, 14 do
					local y = i / 14
					local a = math.clamp((math.abs(y - horizon) - half) / SOFT, 0, 1)
					table.insert(keys, NumberSequenceKeypoint.new(y, a * a * (3 - 2 * a)))
				end
				g.Transparency = NumberSequence.new(keys)
			end)
			local t = TweenService:Create(
				v,
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ Value = 1 }
			)
			t.Completed:Connect(function()
				v:Destroy()
				if gradient == g then
					frame.BackgroundTransparency = 1
					g:Destroy()
					gradient = nil
				end
			end)
			t:Play()
		end,
		destroy = function()
			gui:Destroy()
		end,
	}
end

return FxWorld
