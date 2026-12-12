--!strict
-- マップの賑やかし（D-429）：ぼーっと地図を見ているだけでも面白いように、本物らしく動く生き物をランダムでたまに出す。
--   - いつも出すのではなく、間をあけてたまに。今カメラが見ている所のまわりに出す（見ていない所に出しても見えない）。
--   - カメラを寄せているときだけ出す（引いていると点になって見えないため。寄るまで待つ）。
--   - 今は鷹だけ（空を大きな輪で回り、たまに羽ばたく。BirdFlight・BirdRig）。スズメ・鹿・兎などはここに足していく。
--   - 画面の変更はこの端末の中だけ。触っても何も起きない（CanQuery を切る）。
--   - Studio では Workspace の属性 WildlifeSpawn に種類（"hawk"）を入れると、すぐに出す（見た目の確かめ用）。
-- ここの値は見た目の調整用（ゲームの数値ではない）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BirdFlight = require("../world/BirdFlight")
local BirdRig = require("./BirdRig")
local MapCamera = require("./MapCamera")

local Wildlife = {}

local FIRST_MIN, FIRST_MAX = 20, 45 -- 地図を開いてから最初に出るまで（秒）
local GAP_MIN, GAP_MAX = 45, 110 -- 1つ去ってから次が出るまで（秒）
-- 寄ったときだけ出す（D-429）：生き物は本物らしい大きさなので、カメラを引くと点になって見えない。
-- カメラの距離がこれより遠い間は出さず、寄るまで待つ（ここで約 20 画素の鷹）
local SHOW_DIST = 55
-- 模型（ギルド・ダンジョン）の上を越える：模型のいちばん上から CLEAR だけ上を飛ぶ。縁の手前 LIFT_REACH から上り始め、
-- 上る・下る速さは CLIMB_RATE・SINK_RATE まで（急に持ち上がらないように。帆翔の鷹はゆっくり高さを変える）
local CLEAR = 1.4
local LIFT_REACH = 12
local CLIMB_RATE = 0.9 -- スタッド／秒
local SINK_RATE = 0.6
-- 鷹はカメラの注目点のまわりを回る。注目点が FOLLOW_FAR より離れたら、輪の中心を FOLLOW_SPEED で寄せる
local FOLLOW_FAR = 12
local FOLLOW_SPEED = 2 -- スタッド／秒

type Obstacle = { x: number, z: number, r: number, top: number } -- 地図の上の模型の足もと（半径）と高さ（地図から）

type Active = {
	kind: string,
	model: Model,
	rig: BirdRig.Rig?,
	plan: BirdFlight.Plan,
	born: number,
	lift: number, -- 模型を越えるために今足している高さ（なめらかに変える）
	parts: { BasePart },
	shown: number, -- 今の見え方（同じ値なら透明度を書かない）
}

local rng = Random.new()
local folder: Folder? = nil
local mapTop = 5
local active: { Active } = {}
local nextAt = math.huge
local obstacles: { Obstacle } = {}
local lastStep: number? = nil

local function rand(): number
	return rng:NextNumber()
end

local function template(name: string): Model?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	local m = models and models:FindFirstChild(name)
	return if m and m:IsA("Model") then m else nil
end

local function spawnHawk(now: number)
	local tpl = template("WildHawk")
	if tpl == nil or folder == nil then
		return
	end
	local model = tpl:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	local focus = MapCamera.state()
	-- 去る向き：カメラから離れる向き（カメラの見ている向きを地図の上に落とす）
	local look = (Workspace.CurrentCamera :: Camera).CFrame.LookVector
	local plan = BirdFlight.plan(focus.X, focus.Z, rand, look.X, look.Z)
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			table.insert(parts, d)
		end
	end
	model.Parent = folder
	table.insert(active, {
		kind = "hawk",
		model = model,
		rig = BirdRig.new(model),
		plan = plan,
		born = now,
		lift = 0,
		parts = parts,
		shown = 0,
	})
end

local SPAWN: { [string]: (now: number) -> () } = {
	hawk = spawnHawk,
}

local function spawn(kind: string, now: number)
	local f = SPAWN[kind]
	if f then
		f(now)
	end
end

-- MAP Object の模型の足もとと高さを読む（地図を開いたときに1回。プレイ中は模型を動かさない）
local function readObstacles(objects: Instance?)
	table.clear(obstacles)
	if objects == nil then
		return
	end
	for _, c in objects:GetChildren() do
		if c:IsA("BasePart") then
			local mn, mx = c.Position - c.Size / 2, c.Position + c.Size / 2
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					mn = mn:Min(d.Position - d.Size / 2)
					mx = mx:Max(d.Position + d.Size / 2)
				end
			end
			local top = mx.Y - mapTop
			if top > 1 then
				local mid = (mn + mx) / 2
				table.insert(obstacles, { x = mid.X, z = mid.Z, r = math.max(mx.X - mn.X, mx.Z - mn.Z) / 2, top = top })
			end
		end
	end
end

-- (x, z) を高さ y で飛ぶとき、模型を越えるのに足す高さ。縁に近づくにつれて滑らかに上げる
local function liftAt(x: number, z: number, y: number): number
	local lift = 0
	for _, o in obstacles do
		local d = math.sqrt((x - o.x) ^ 2 + (z - o.z) ^ 2) - o.r
		if d < LIFT_REACH then
			local s = math.clamp((LIFT_REACH - d) / LIFT_REACH, 0, 1)
			s = s * s * (3 - 2 * s)
			lift = math.max(lift, (o.top + CLEAR - y) * s)
		end
	end
	return lift
end

local function stepHawk(a: Active, t: number, dt: number)
	local p = a.plan
	-- カメラが離れたら、輪の中心をゆっくり注目点へ寄せる（見ている所の上を回る）。去り始めたら寄せない
	local focus = MapCamera.state()
	local fx, fz = focus.X - p.cx, focus.Z - p.cz
	local far = math.sqrt(fx * fx + fz * fz)
	if far > FOLLOW_FAR and t < p.tOut then
		local move = math.min(far - FOLLOW_FAR, FOLLOW_SPEED * dt)
		p.cx += fx / far * move
		p.cz += fz / far * move
	end
	local x, y, z, dx, dz, bank = BirdFlight.at(p, t)
	local want = liftAt(x, z, y)
	a.lift = if want > a.lift then math.min(want, a.lift + CLIMB_RATE * dt) else math.max(want, a.lift - SINK_RATE * dt)
	y += a.lift
	-- 現れる・去るときの薄さ（部品の透明度を手元だけで変える）
	local shown = math.floor(BirdFlight.fade(p, t) * 40 + 0.5) / 40
	if shown ~= a.shown then
		a.shown = shown
		for _, part in a.parts do
			part.LocalTransparencyModifier = 1 - shown
		end
	end
	local shoulder, tip, heave = BirdFlight.wings(p, t)
	-- 頭（+X）を進む向きへ、輪の内側へ傾ける
	local yaw = math.atan2(-dz, dx)
	local roll = -p.turn * BirdFlight.BANK * bank
	local cf = CFrame.new(x, mapTop + y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(roll, 0, 0)
	local rig = a.rig
	if rig then
		BirdRig.pose(rig, cf, shoulder, tip, heave)
	else
		a.model:PivotTo(cf)
	end
end

local function step()
	local now = os.clock()
	local dt = math.min(now - (lastStep or now), 0.1)
	lastStep = now
	for i = #active, 1, -1 do
		local a = active[i]
		local t = now - a.born
		if t >= a.plan.total then
			a.model:Destroy()
			table.remove(active, i)
			nextAt = now + GAP_MIN + rand() * (GAP_MAX - GAP_MIN)
		else
			stepHawk(a, t, dt)
		end
	end
	local _, dist = MapCamera.state()
	if #active == 0 and now >= nextAt and dist <= SHOW_DIST then
		nextAt = math.huge -- 去ったときに次を決める
		spawn("hawk", now)
	end
end

function Wildlife.mount(mapPart: BasePart?, objects: Instance?)
	if folder then
		return
	end
	if mapPart then
		mapTop = mapPart.Position.Y + mapPart.Size.Y / 2
	end
	readObstacles(objects)
	local f = Instance.new("Folder")
	f.Name = "Wildlife"
	f.Parent = Workspace
	folder = f
	nextAt = os.clock() + FIRST_MIN + rand() * (FIRST_MAX - FIRST_MIN)
	RunService.RenderStepped:Connect(step)
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("WildlifeSpawn"):Connect(function()
			local kind = Workspace:GetAttribute("WildlifeSpawn")
			if typeof(kind) == "string" and kind ~= "" then
				Workspace:SetAttribute("WildlifeSpawn", nil)
				spawn(kind, os.clock())
			end
		end)
	end
end

return Wildlife
