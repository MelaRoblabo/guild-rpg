--!strict
-- マップの賑やかし（D-429）：地図の上空を流れる雲と、その影。
--   - 雲は本物の模型（MapModels.MapCloud）を地図の上空（CloudDrift.HEIGHT）に浮かべ、Roblox の日差しの影をそのまま落とす。
--     1つの雲は大きさ・向きを変えた模型を数個（CloudDrift のかたまり）寄せて作り、かたまりごとに少しずつ違う動きをさせる。
--     だから影は地図だけでなく、ギルド・ダンジョン・馬車・生き物にもかかる。
--   - 置く場所は「影の通り道（CloudDrift）」から逆に決める：影の点から太陽の方へ、雲の高さまで上った所。
--     夕方の低い日差しなので、雲は影から斜めに離れた所に浮かぶ。
--   - いつも 0〜MAX 個。去ったら GAP 秒ほどあけて次を出す。地図を開いたときは1つ、途中まで来た雲から始める。
--   - 雲が薄いと影が消えるので、出し入れで薄くするのは影が地図の外にいる間だけ（CloudDrift.at の見え方）。
--   - Studio では Workspace の属性 CloudSpawn を true にすると、注目点を影が今通る雲をすぐ出す（見た目の確かめ用）。

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CloudDrift = require("../world/CloudDrift")
local MapCamera = require("./MapCamera")

local CloudShadows = {}

local MAX = 3
local GAP_MIN, GAP_MAX = 35, 80

type Active = { plan: CloudDrift.Cloud, born: number, models: { Model }, parts: { BasePart } }

local rng = Random.new()
local active: { Active } = {}
local folder: Folder? = nil
local center = Vector3.zero -- 地図の真ん中（天板の上の面）
local half = 90
local nextAt = 0

local function rand(): number
	return rng:NextNumber()
end

local function template(): Model?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	local m = models and models:FindFirstChild("MapCloud")
	return if m and m:IsA("Model") then m else nil
end

local function spawn(now: number, through: { x: number, z: number }?, startAt: number?)
	local tpl = template()
	if tpl == nil or folder == nil then
		return
	end
	local plan, at = CloudDrift.plan(rand, half, through)
	local extent = tpl:GetExtentsSize()
	local width = math.max(extent.X, extent.Z)
	local models, parts = {}, {}
	for _, puff in plan.puffs do
		local model = tpl:Clone()
		model:ScaleTo(puff.size / width)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = true
				table.insert(parts, d)
			end
		end
		model.Parent = folder
		table.insert(models, model)
	end
	local t0 = startAt or at
	table.insert(active, { plan = plan, born = now - t0, models = models, parts = parts })
end

local function step()
	local now = os.clock()
	local sun = Lighting:GetSunDirection()
	if sun.Y < 0.05 then
		sun = Vector3.new(sun.X, 0.05, sun.Z).Unit
	end
	for i = #active, 1, -1 do
		local a = active[i]
		local t = now - a.born
		if t > a.plan.length then
			for _, m in a.models do
				m:Destroy()
			end
			table.remove(active, i)
		else
			local _, _, shown = CloudDrift.at(a.plan, t)
			for k, m in a.models do
				local x, z, rise, yaw = CloudDrift.puff(a.plan, k, t)
				-- 影の点から太陽の方へ、雲の高さまで上る
				local ground = center + Vector3.new(x, 0, z)
				local pos = ground + sun * ((a.plan.height + rise) / sun.Y)
				m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
			end
			local tr = 1 - shown
			for _, p in a.parts do
				p.Transparency = tr
			end
		end
	end
	if #active < MAX and now >= nextAt then
		spawn(now, nil, 0)
		nextAt = now + GAP_MIN + rand() * (GAP_MAX - GAP_MIN)
	end
end

function CloudShadows.mount(mapPart: BasePart?)
	if mapPart == nil or folder then
		return
	end
	center = Vector3.new(mapPart.Position.X, mapPart.Position.Y + mapPart.Size.Y / 2, mapPart.Position.Z)
	half = math.max(mapPart.Size.X, mapPart.Size.Z) / 2
	local f = Instance.new("Folder")
	f.Name = "Clouds"
	f.Parent = Workspace
	folder = f
	-- 地図を開いたときは、途中まで来た雲を1つ
	local now = os.clock()
	spawn(now, nil, nil)
	local first = active[1]
	if first then
		first.born = now - first.plan.length * (0.25 + rand() * 0.3)
	end
	nextAt = now + GAP_MIN + rand() * (GAP_MAX - GAP_MIN)
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("CloudSpawn"):Connect(function()
			if Workspace:GetAttribute("CloudSpawn") == true then
				Workspace:SetAttribute("CloudSpawn", nil)
				local focus = MapCamera.state()
				spawn(os.clock(), { x = focus.X - center.X, z = focus.Z - center.Z }, nil)
			end
		end)
	end
	RunService.Heartbeat:Connect(step)
end

return CloudShadows
