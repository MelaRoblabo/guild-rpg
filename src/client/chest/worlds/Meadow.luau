--!strict
-- 最大の開封演出「光の大草原」：停電 → ふたの隙間から光がもれる → 画面が白に満ちる → 大草原の丘の上の宝箱 → 開く → 部屋へ戻る。
--   台本と絵コンテは docs/reports/ChestFx_max8_design.md（§3・§8）。
--   - 主役の形は「光の線」。隙間の線 → 扇 → 白 → 地平線の線 → 空へ昇る線、と同じ物でつなぐ。
--   - 舞台の宝箱そのものを草原へ移す（st.origin を差し替える）。開く・昇格・カードは、いつもの部品（E.open・E.climb）をそのまま使う。
--   - 草・空・雲は Roblox に入っている物（読み込みなし）。足す絵は光の帯（lightband）と入道雲（cumulus）だけ。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Art = require("../../ui/Art")
local Create = require("../../ui/Create")
local FxCamera = require("../FxCamera")
local FxLighting = require("../FxLighting")
local FxVfx = require("../FxVfx")
local FxWorld = require("../FxWorld")
local Motion = require("../../ui/Motion")
local Sfx = require("../../audio/Sfx")

local new = Create.new
local part = FxVfx.part
local tween = FxVfx.tween

local Meadow = {}

local CENTER = Vector3.new(6000, 0, 6000) -- 草原の丘の真ん中（地図から十分に離す）
local CELL = 4 -- 地形の1マス（スタッド）
local CELLS = 192 -- 一辺のマスの数
local CHUNK = 8 -- 1回に書く列の数
local BASE = 40 -- 地面のいつもの高さ
local HILL = 15 -- 丘の高さ
local HILL_R = 34 -- 丘の広がり
local NEAR = 190 -- ここより遠くは草を生やさない
local CLEAR = 7 -- 宝箱のまわりのこの広さも草を生やさない（箱が草に埋もれないように）

-- 草原でのショット（部屋より引いて、空と草原の中に品を見せる）
local SHOTS = {
	lid = { pos = Vector3.new(-3.4, 4.2, -13), look = Vector3.new(0, 4.2, 0), fov = 54 },
	card = { pos = Vector3.new(0, 5.2, -13), look = Vector3.new(0, 5.9, 0), fov = 44 },
	cardClose = { pos = Vector3.new(0.5, 5, -9.6), look = Vector3.new(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = Vector3.new(-8, 5, -9.6), look = Vector3.new(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = Vector3.new(8, 5, -9.6), look = Vector3.new(0, 5.8, 0), fov = 46 },
}

local GOLD = Color3.fromRGB(255, 184, 96)
local PALE = Color3.fromRGB(255, 224, 164)
local CREAM = Color3.fromRGB(255, 246, 222)

-- 真っ暗な部屋（光の線だけが見える）
local VOID: FxWorld.Env = {
	lighting = {
		ClockTime = 0,
		Brightness = 0,
		Ambient = Color3.fromRGB(16, 18, 30),
		OutdoorAmbient = Color3.fromRGB(12, 14, 26),
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0.1,
	},
	atmosphere = { Density = 0, Haze = 0, Glare = 0 },
	grade = { Brightness = 0, Saturation = 0, Contrast = 0.05, TintColor = Color3.new(1, 1, 1) },
	bloom = { Intensity = 1, Size = 36, Threshold = 0.9 },
	rays = { Intensity = 0 },
	exposure = -0.6,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
}

-- 大草原（朝の光。日は手前の横から）
local FIELD: FxWorld.Env = {
	lighting = {
		ClockTime = 9.3,
		GeographicLatitude = -35,
		Brightness = 3.6,
		Ambient = Color3.fromRGB(110, 125, 150),
		OutdoorAmbient = Color3.fromRGB(130, 145, 175),
		ColorShift_Top = Color3.fromRGB(76, 58, 14),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.4,
	},
	atmosphere = {
		Density = 0.3,
		Offset = 0,
		Haze = 1.4,
		Glare = 0.3,
		Color = Color3.fromRGB(214, 234, 246),
		Decay = Color3.fromRGB(200, 215, 220),
	},
	grade = { Brightness = 0, Saturation = 0.12, Contrast = 0.1, TintColor = Color3.fromRGB(255, 252, 244) },
	bloom = { Intensity = 0.7, Size = 40, Threshold = 1.3 },
	rays = { Intensity = 0.04 },
	exposure = -0.1,
	clouds = { Cover = 0.56, Density = 0.8, Color = Color3.new(1, 1, 1) },
	wind = Vector3.new(16, 0, -7),
	terrain = { Decoration = true, GrassLength = 0.19 },
	ground = {
		[Enum.Material.Grass] = Color3.fromRGB(140, 156, 60),
		[Enum.Material.LeafyGrass] = Color3.fromRGB(156, 176, 66),
	},
}

-- カメラの通り道（草原の宝箱から見た位置。-Z がカメラの側）。at は草原に着いてからの秒
type Key = { at: number, pos: Vector3, look: Vector3, fov: number }
local PATH: { Key } = {
	{ at = 0, pos = Vector3.new(10, 2, -34), look = Vector3.new(-3, 4.6, 0), fov = 64 },
	{ at = 1.6, pos = Vector3.new(15, 6.2, -34), look = Vector3.new(-4, 7.6, 0), fov = 60 },
	{ at = 2.7, pos = Vector3.new(15.5, 5.6, -22), look = Vector3.new(-2, 4.8, 0), fov = 54 },
	{ at = 3.7, pos = Vector3.new(11, 4.4, -11.5), look = Vector3.new(-0.6, 3.2, 0), fov = 50 },
	{ at = 4.6, pos = Vector3.new(2.6, 4.2, -14.5), look = Vector3.new(0, 4, 0), fov = 52 },
}

local function height(x: number, z: number): number
	local r = math.sqrt(x * x + z * z)
	local roll = 4 * math.sin(x / 46 + 1) * math.cos(z / 62)
		+ 3 * math.sin((x + z) / 36)
		+ 5 * math.noise(x / 90, z / 90, 3)
	local far = math.clamp((r - 230) / 150, 0, 1)
	local ridge = far * far * (20 + 34 * math.noise(x / 105, z / 105, 8))
	return BASE + roll * math.clamp((r - 6) / 34, 0, 1) + HILL * math.exp(-(r * r) / (2 * HILL_R * HILL_R)) + ridge
end

-- 地形を少しずつ書く（1フレームに1かたまり。コマ落ちさせない）。stop() が真になったらやめる
local function buildGround(stop: () -> boolean): boolean
	local terrain = Workspace.Terrain
	local half = CELLS * CELL / 2
	for cx = 0, CELLS - 1, CHUNK do
		if stop() then
			return false
		end
		local tops: { { number } } = {}
		local lo, hi = math.huge, -math.huge
		for i = 1, CHUNK do
			local row = table.create(CELLS, 0)
			for k = 1, CELLS do
				local h = height((cx + i - 0.5) * CELL - half, (k - 0.5) * CELL - half) / CELL
				row[k] = h
				lo, hi = math.min(lo, h), math.max(hi, h)
			end
			tops[i] = row
		end
		local y0, y1 = math.floor(lo) - 3, math.ceil(hi) + 1
		local mats, occs = {}, {}
		for i = 1, CHUNK do
			local mi, oi = {}, {}
			local x = (cx + i - 0.5) * CELL - half
			for y = 1, y1 - y0 do
				local my, oy = table.create(CELLS, Enum.Material.Air), table.create(CELLS, 0)
				for k = 1, CELLS do
					local fill = math.clamp(tops[i][k] - (y0 + y - 1), 0, 1)
					if fill > 0 then
						local z = (k - 0.5) * CELL - half
						local r = math.sqrt(x * x + z * z)
						my[k] = if r > NEAR or r < CLEAR then Enum.Material.LeafyGrass else Enum.Material.Grass
						oy[k] = fill
					end
				end
				mi[y], oi[y] = my, oy
			end
			mats[i], occs[i] = mi, oi
		end
		local min = CENTER + Vector3.new(cx * CELL - half, y0 * CELL, -half)
		local max = CENTER + Vector3.new((cx + CHUNK) * CELL - half, y1 * CELL, half)
		terrain:WriteVoxels(Region3.new(min, max), CELL, mats :: any, occs :: any)
		RunService.Heartbeat:Wait()
	end
	return true
end

local function groundAt(pos: Vector3): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local hit = Workspace:Raycast(Vector3.new(pos.X, BASE + 160, pos.Z), Vector3.new(0, -320, 0), params)
	return if hit then hit.Position.Y else nil
end

-- 小花（花びら3枚の板と芯）。群れになるように、ノイズで場所を選ぶ
local function plantFlowers(folder: Instance, origin: CFrame)
	local rng = Random.new(11)
	local colors = {
		Color3.fromRGB(255, 252, 240),
		Color3.fromRGB(255, 252, 240),
		Color3.fromRGB(255, 214, 90),
		Color3.fromRGB(236, 176, 214),
	}
	for i = 1, 260 do
		local r = 6 + 50 * rng:NextNumber() ^ 1.6
		local a = rng:NextNumber(0, math.pi * 2)
		local x, z = math.cos(a) * r, math.sin(a) * r
		if math.noise(x / 8, z / 8, 2) > -0.1 then
			local pos = origin.Position + Vector3.new(x, 0, z)
			local y = groundAt(pos)
			if y then
				local size = rng:NextNumber(0.22, 0.36)
				local cf = CFrame.new(pos.X, y + rng:NextNumber(0.5, 1.1), pos.Z)
					* CFrame.Angles(
						rng:NextNumber(-0.5, 0.5),
						rng:NextNumber(0, math.pi * 2),
						rng:NextNumber(-0.5, 0.5)
					)
				local color = colors[rng:NextInteger(1, #colors)]
				for k = 0, 2 do
					part(folder, {
						Name = "Petal",
						Size = Vector3.new(size * 1.5, 0.05, size * 0.5),
						CFrame = cf * CFrame.Angles(0, k * math.pi / 3, 0),
						Color = color,
						Material = Enum.Material.SmoothPlastic,
					})
				end
				part(folder, {
					Name = "Pollen",
					Size = Vector3.new(0.4, 0.3, 0.4) * size, -- 球は三角形が多いので小さな箱
					CFrame = cf * CFrame.Angles(0, 0.5, 0),
					Color = Color3.fromRGB(250, 190, 50),
					Material = Enum.Material.SmoothPlastic,
				})
			end
		end
		if i % 40 == 0 then
			RunService.Heartbeat:Wait()
		end
	end
end

-- 風に乗る綿毛と光の粒
local function windFluff(folder: Instance, origin: CFrame): { ParticleEmitter }
	local holder = part(folder, {
		Name = "Fluff",
		Size = Vector3.new(44, 11, 40),
		CFrame = origin * CFrame.new(-4, 6, -12),
		Transparency = 1,
	})
	local function drift(tex: string, rate: number, size: number, color: Color3, bright: number): ParticleEmitter
		return FxVfx.emitter(holder, tex, {
			Enabled = true,
			Rate = FxVfx.count(rate),
			Lifetime = NumberRange.new(4, 7),
			Speed = NumberRange.new(0, 1),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(1.5, 0.2, -0.6),
			Size = NumberSequence.new(size),
			Color = ColorSequence.new(color),
			LightEmission = 0,
			LightInfluence = 0.3,
			Brightness = bright,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-60, 60),
			Transparency = FxVfx.fade(),
		})
	end
	return {
		drift("feather", 9, 0.2, Color3.fromRGB(255, 255, 250), 1.8),
		drift("sparkle", 12, 0.1, Color3.fromRGB(255, 240, 200), 3),
	}
end

-- 入道雲（絵を貼った大きな板。絵がなければ出さない）
local function cumulus(folder: Instance, origin: CFrame)
	local image = Art.fx("cumulus")
	if image == nil then
		return
	end
	for _, c in
		{
			{ pos = Vector3.new(-120, 96, 640), width = 470, flip = false },
			{ pos = Vector3.new(-560, 60, 520), width = 330, flip = true },
			{ pos = Vector3.new(330, 48, 700), width = 260, flip = true },
		}
	do
		local pos = origin.Position + c.pos
		local cloud = part(folder, {
			Name = "Cumulus",
			Size = Vector3.new(c.width, c.width * 0.663, 0.2),
			CFrame = CFrame.lookAt(pos, Vector3.new(origin.X, pos.Y, origin.Z - 40)),
			Transparency = 1,
		})
		local gui = Instance.new("SurfaceGui")
		gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
		gui.Face = Enum.NormalId.Front
		gui.CanvasSize = Vector2.new(1024, 679)
		gui.LightInfluence = 0
		gui.Brightness = 1.15
		gui.MaxDistance = 0
		gui.Enabled = false -- 草原へ移るまで隠す（暗転中の部屋から遠くに見えた）
		gui.Parent = cloud
		new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = image,
			ImageRectSize = if c.flip then Vector2.new(-1024, 679) else Vector2.zero,
			ImageRectOffset = if c.flip then Vector2.new(1024, 0) else Vector2.zero,
			ImageColor3 = Color3.fromRGB(244, 248, 255),
			Parent = gui,
		})
	end
end

local K = NumberSequenceKeypoint.new

local bandImage = "" -- 光の帯の絵（読み込めたかで選ぶ）

-- 光の線：根元は点、先へ行くほど広がって消える。grow 秒で伸びる。from・to は holder からの相対
local function lightLine(
	holder: BasePart,
	from: Vector3,
	to: Vector3,
	width: number,
	power: number,
	grow: number
): { Beam }
	local a0 = Instance.new("Attachment")
	a0.Position = from
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.Position = from:Lerp(to, 0.12)
	a1.Parent = holder
	local beams = {}
	-- 外の柔らかい帯・本体・芯
	for _, layer in
		{
			{ w = 2.2, bright = 0.7, color = GOLD, alpha = 0.45 },
			{ w = 1.3, bright = 1, color = PALE, alpha = 0.3 },
			{ w = 0.5, bright = 1.4, color = CREAM, alpha = 0.2 },
		}
	do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 12
		b.LightInfluence = 0
		b.LightEmission = 1
		b.Texture = bandImage
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureSpeed = 0
		b.Width0 = 0.05
		b.Width1 = 0.05
		b.Brightness = layer.bright * power
		b.Color = ColorSequence.new(layer.color)
		b.Transparency = NumberSequence.new({
			K(0, layer.alpha * 0.4),
			K(0.25, layer.alpha),
			K(0.6, layer.alpha + (1 - layer.alpha) * 0.55),
			K(0.92, 1),
			K(1, 1),
		})
		b.Parent = holder
		tween(b, grow, { Width1 = width * layer.w })
		table.insert(beams, b)
	end
	tween(a1, grow, { Position = to }, Enum.EasingStyle.Quint)
	return beams
end

-- ふたの合わせ目の手前のふち（宝箱からの相対）。少し開いていれば、開いた口の真ん中
local function seamPoint(st: any, x: number): Vector3
	return FxVfx.mouth(st.seam, st.lidAngle, x) + Vector3.new(0, 0, -0.03)
end

-- 隙間から斜め上へ出る線の先（angle は真上から左右への度）
local function lineEnd(from: Vector3, angle: number, length: number): Vector3
	local d = CFrame.Angles(0, 0, math.rad(angle)) * Vector3.yAxis
	return from + Vector3.new(d.X, d.Y, -0.3).Unit * length
end

local function catmull(a: any, b: any, c: any, d: any, t: number): any
	return ((b * 2) + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t)) * 0.5
end

-- 通り道の at 秒の所のカメラ
local function pathAt(origin: CFrame, at: number): (CFrame, number)
	local i = 1
	while i < #PATH - 1 and at >= PATH[i + 1].at do
		i += 1
	end
	local a, b = PATH[i], PATH[i + 1]
	local before, after = PATH[math.max(1, i - 1)], PATH[math.min(#PATH, i + 2)]
	local t = math.clamp((at - a.at) / (b.at - a.at), 0, 1)
	local pos = origin:PointToWorldSpace(catmull(before.pos, a.pos, b.pos, after.pos, t))
	local look = origin:PointToWorldSpace(catmull(before.look, a.look, b.look, after.look, t))
	local y = groundAt(pos)
	if y then
		pos = Vector3.new(pos.X, math.max(pos.Y, y + 2.6), pos.Z) -- 草の上を滑る（地面にもぐらない）
	end
	return CFrame.lookAt(pos, look), catmull(before.fov, a.fov, b.fov, after.fov, t)
end

-- 羽根が画面を横切っておおう
local function featherWipe(holder: ScreenGui)
	local image = Art.fx("feather")
	if image == nil then
		return
	end
	local n = if Motion.reduced() then 14 else 34
	for i = 1, n do
		local size = math.random(180, 560)
		local y = math.random()
		local f = new("ImageLabel", {
			Name = "WipeFeather",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(-0.25, y),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = image,
			ImageColor3 = Color3.fromRGB(255, 252, 244),
			Rotation = math.random(0, 360),
			ZIndex = 20,
			Parent = holder,
		})
		local wait = (i / n) * 0.45
		local seconds = 0.6 + math.random() * 0.35
		task.delay(wait, function()
			tween(
				f,
				seconds,
				{ Position = UDim2.fromScale(1.25, y + 0.15), Rotation = f.Rotation + 160 },
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut
			)
		end)
		task.delay(wait + seconds + 0.1, function()
			f:Destroy()
		end)
	end
end

-- 使う絵（先に読み込む）
function Meadow.images(): { string }
	local list = {}
	for _, key in { "lightband", "cumulus", "feather", "sparkle", "beam" } do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

-- 使う音（先に読み込む）
function Meadow.prepareSounds()
	Sfx.prepare({
		"fx_meadow_leak_1",
		"fx_meadow_leak_2",
		"fx_meadow_leak_3",
		"fx_meadow_leak_4",
		"fx_meadow_swell",
		"fx_meadow_wind",
	})
end

-- 音を先に用意し、光の帯の絵を見えない薄さで先に描いておく（舞台ができた瞬間に呼ぶ）。
-- Beam の絵は実際に描いてから読み込みが終わるまで数秒かかり、それまでは絵のない太い板に見える
function Meadow.warm(folder: Instance, origin: CFrame)
	Meadow.prepareSounds()
	local holder = part(folder, { Name = "WarmBeam", Size = Vector3.one, CFrame = origin, Transparency = 1 })
	bandImage = Art.fx("lightband") or Art.fx("beam") or ""
	for _, b in lightLine(holder, Vector3.new(0, 1, -2.4), Vector3.new(0, 4, -2.4), 1.5, 1, 0.05) do
		b.Transparency = NumberSequence.new(0.99)
	end
end

-- 舞台の道具（FxDirector が渡す）
export type Tools = {
	outage: (p: any) -> (), -- 停電と鼓動（確定演出 E.lock の頭と同じ物）
	moveStage: (st: any, origin: CFrame) -> (), -- 舞台の宝箱をその場所へ移す
	setLid: (st: any, angle: number, seconds: number) -> (),
	lidRays: (st: any, parent: Instance, color: Color3, n: number, length: number, peek: boolean) -> () -> (), -- 口からあふれる光線
	bare: (st: any) -> (), -- 部屋の飾り（封印の石・光る石）を外す
	setChest: (st: any, at: CFrame, lid: number) -> (), -- 宝箱の位置とふたの角度をその場で決める
	popCard: (p: any) -> (), -- 品のカードが飛び出す
	climb: (p: any) -> (),
}

-- 空まで立つ光の柱。根元の1点から一気に伸び、太くなってから落ち着く。dim() で品の後ろに引く
local function lightPillar(folder: Instance, origin: CFrame): () -> ()
	local holder = part(folder, { Name = "Pillar", Size = Vector3.one, CFrame = origin, Transparency = 1 })
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, -1, 0)
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 2, 0)
	a1.Parent = holder
	local layers = {
		{ w = 32, bright = 1.5, emit = 0.2, color = Color3.fromRGB(255, 170, 60), alpha = 0.4, speed = 1.1 },
		{ w = 17, bright = 1.6, emit = 0.6, color = PALE, alpha = 0.25, speed = 1.9 },
		{ w = 8, bright = 2.4, emit = 1, color = CREAM, alpha = 0.05, speed = 2.8 },
	}
	local beams = {}
	for i, l in layers do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 1
		b.LightInfluence = 0
		b.LightEmission = l.emit
		b.Brightness = l.bright
		b.Texture = bandImage
		b.TextureMode = Enum.TextureMode.Static
		b.TextureLength = 90
		b.TextureSpeed = l.speed
		b.ZOffset = -i
		b.Color = ColorSequence.new(l.color)
		b.Transparency = NumberSequence.new({ K(0, l.alpha), K(0.55, l.alpha), K(1, 1) })
		b.Width0 = 0.2
		b.Width1 = 0.2
		b.Parent = holder
		tween(b, 0.22, { Width0 = l.w * 1.35, Width1 = l.w * 1.7 }, Enum.EasingStyle.Quint)
		task.delay(0.24, function()
			tween(b, 0.6, { Width0 = l.w * 0.8, Width1 = l.w * 1.2 }, Enum.EasingStyle.Sine)
		end)
		table.insert(beams, b)
	end
	tween(a1, 0.2, { Position = Vector3.new(0, 300, 0) }, Enum.EasingStyle.Quad)
	-- 柱の中を昇っていく光の筋と、巻き上がる草・花びら
	local mouth = part(folder, {
		Name = "PillarMouth",
		Size = Vector3.new(9, 1, 9),
		CFrame = origin * CFrame.new(0, 0.6, 0),
		Transparency = 1,
	})
	local rise = FxVfx.emitter(mouth, "streak", {
		Enabled = true,
		Rate = FxVfx.count(70),
		Lifetime = NumberRange.new(0.5, 1),
		Speed = NumberRange.new(45, 95),
		SpreadAngle = Vector2.new(3, 3),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = NumberSequence.new({ K(0, 0.3), K(0.2, 1.5), K(1, 0) }),
		Squash = NumberSequence.new(-1.4),
		Color = ColorSequence.new(CREAM, GOLD),
		Brightness = 3,
	})
	rise:Emit(FxVfx.count(40))
	for _, c in { Color3.fromRGB(150, 190, 60), Color3.fromRGB(196, 220, 96), Color3.fromRGB(255, 250, 240) } do
		local bits = FxVfx.emitter(mouth, "feather", {
			Lifetime = NumberRange.new(1.2, 2.4),
			Speed = NumberRange.new(22, 52),
			SpreadAngle = Vector2.new(38, 38),
			Drag = 1.6,
			Acceleration = Vector3.new(4, -13, -2),
			Size = NumberSequence.new({ K(0, 0.15), K(0.15, 0.42), K(1, 0.1) }),
			Squash = NumberSequence.new(-0.5),
			Color = ColorSequence.new(c),
			LightEmission = 0,
			LightInfluence = 0.4,
			Brightness = 1.6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-400, 400),
		})
		bits:Emit(FxVfx.count(45))
	end
	return function()
		rise.Rate = FxVfx.count(16)
		for i, b in beams do
			local alpha = 0.42 + 0.1 * i
			tween(b, 0.5, { Width0 = layers[i].w * 0.75, Width1 = layers[i].w * 1.1, Brightness = 1 })
			b.Transparency = NumberSequence.new({ K(0, alpha), K(0.5, alpha), K(1, 1) })
		end
	end
end

-- 空に開く光の輪（柱が雲に届いた所から広がる。下から見上げる）
local function skyRing(folder: Instance, origin: CFrame)
	local ring, top = FxVfx.floor(folder, origin * CFrame.new(0, 130, 230), "ring", CREAM, 20, 0.1)
	if ring == nil or top == nil then
		return
	end
	local under = top:Clone()
	under.Face = Enum.NormalId.Bottom
	under.Parent = ring
	tween(ring, 1.8, { Size = Vector3.new(420, 0.05, 420) }, Enum.EasingStyle.Quart)
	tween(under, 1.8, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	top:Destroy()
	task.delay(1.9, function()
		ring:Destroy()
	end)
end

-- 丘の形に沿って走る衝撃波。輪の上で土ぼこりと草を巻き上げる
local function groundWave(folder: Instance, radius: number, seconds: number, power: number)
	local n = 32
	local holder = part(folder, {
		Name = "GroundWave",
		Size = Vector3.one,
		CFrame = CFrame.new(CENTER),
		Transparency = 1,
	})
	local points: { Attachment } = {}
	local dust: { ParticleEmitter } = {}
	for i = 1, n do
		local a = Instance.new("Attachment")
		a.Parent = holder
		points[i] = a
		if i % 2 == 0 then
			table.insert(
				dust,
				FxVfx.emitter(a, "smoke", {
					Enabled = true,
					Rate = FxVfx.count(26 * power),
					Lifetime = NumberRange.new(0.4, 0.9),
					Speed = NumberRange.new(3, 9),
					SpreadAngle = Vector2.new(30, 30),
					Drag = 2,
					Size = NumberSequence.new({ K(0, 0.5), K(0.3, 3 * power), K(1, 5 * power) }),
					Transparency = NumberSequence.new({ K(0, 1), K(0.15, 0.62), K(1, 1) }),
					Color = ColorSequence.new(Color3.fromRGB(240, 244, 214)),
					LightEmission = 0.1,
					LightInfluence = 0.5,
					Rotation = NumberRange.new(0, 360),
				})
			)
			table.insert(
				dust,
				FxVfx.emitter(a, "feather", {
					Enabled = true,
					Rate = FxVfx.count(16 * power),
					Lifetime = NumberRange.new(0.5, 1.1),
					Speed = NumberRange.new(10, 24),
					SpreadAngle = Vector2.new(40, 40),
					Acceleration = Vector3.new(0, -26, 0),
					Size = NumberSequence.new({ K(0, 0.3), K(1, 0.08) }),
					Color = ColorSequence.new(Color3.fromRGB(160, 200, 70)),
					LightEmission = 0,
					LightInfluence = 0.4,
					Brightness = 1.4,
					Rotation = NumberRange.new(0, 360),
					RotSpeed = NumberRange.new(-400, 400),
				})
			)
		end
	end
	local rings: { { beam: Beam, w: number, alpha: number } } = {}
	for i = 1, n do
		for _, l in
			{
				{ w = 10, alpha = 0.35, emit = 0.4, color = GOLD, bright = 1.4 },
				{ w = 3.4, alpha = 0, emit = 1, color = CREAM, bright = 3 },
			}
		do
			local b = Instance.new("Beam")
			b.Attachment0 = points[i]
			b.Attachment1 = points[i % n + 1]
			b.FaceCamera = true
			b.Segments = 1
			b.Texture = bandImage
			b.TextureSpeed = 0
			b.LightInfluence = 0
			b.LightEmission = l.emit
			b.Brightness = l.bright
			b.Color = ColorSequence.new(l.color)
			b.Parent = holder
			table.insert(rings, { beam = b, w = l.w * power, alpha = l.alpha })
		end
	end
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local u = math.min(1, (os.clock() - t0) / seconds)
		local r = 3 + (radius - 3) * (1 - (1 - u) ^ 1.4)
		for i, a in points do
			local ang = i / n * math.pi * 2
			local x, z = math.cos(ang) * r, math.sin(ang) * r
			a.Position = Vector3.new(x, height(x, z) + 1.6 + 0.8 * power, z)
		end
		local fade = math.clamp((u - 0.55) / 0.45, 0, 1)
		local swell = math.min(1, u / 0.12) * (1 - 0.6 * fade)
		for _, l in rings do
			l.beam.Width0 = l.w * swell
			l.beam.Width1 = l.w * swell
			l.beam.Transparency = NumberSequence.new(l.alpha + (1 - l.alpha) * fade)
		end
		if u >= 1 or holder.Parent == nil then
			conn:Disconnect()
			for _, e in dust do
				e.Enabled = false
			end
			task.delay(1.2, function()
				holder:Destroy()
			end)
		end
	end)
end

-- 踊り：1跳びごとに、秒・高さ・横の移動・向き（度）・傾き（度）
type Hop = { dur: number, high: number, x0: number, x1: number, yaw0: number, yaw1: number, roll: number, pitch: number }
local HOPS: { Hop } = {
	{ dur = 0.85, high = 9, x0 = 0, x1 = -3, yaw0 = 0, yaw1 = 360, roll = 26, pitch = -22 },
	{ dur = 0.6, high = 5.2, x0 = -3, x1 = 3, yaw0 = 0, yaw1 = -28, roll = -38, pitch = 10 },
	{ dur = 0.46, high = 3, x0 = 3, x1 = 0, yaw0 = -28, yaw1 = 0, roll = 26, pitch = 0 },
}

-- 開いた瞬間の山場。最後まで演じたら true、途中で終わったら false
local function burst(
	p: any,
	tools: any,
	folder: Instance,
	origin: CFrame,
	over: () -> boolean,
	change: (inst: Instance, seconds: number, props: { [string]: any }) -> ()
): boolean
	local st, ctx = p.st, p.ctx
	local function speed(): number
		return math.max(1, ctx.speed())
	end
	-- seconds の間、毎フレーム draw(0〜1, 経った秒) を呼ぶ
	local function play(seconds: number, draw: (u: number, t: number) -> ()): boolean
		local t = 0
		while t < seconds do
			if over() then
				return false
			end
			t = math.min(seconds, t + RunService.Heartbeat:Wait() * speed())
			draw(t / seconds, t)
		end
		return not over()
	end
	local calm = if Motion.reduced() then 0.4 else 1

	-- ため：空がかげり、宝箱がだんだん強く震えて、隙間から光がこぼれる
	change(Lighting, 0.7, { ExposureCompensation = -0.75, Brightness = 2 })
	change(Workspace, 0.5, { GlobalWind = Vector3.new(4, 0, -2) }) -- 風がやむ
	p.sfx("fx_lid_rattle")
	p.loop("fx_rumble")
	FxCamera.move(
		CFrame.lookAt(
			origin:PointToWorldSpace(Vector3.new(1.4, 3.6, -10.5)),
			origin:PointToWorldSpace(Vector3.new(0, 2.6, 0))
		),
		0.8 / speed(),
		"inOut",
		46
	)
	local seam = part(folder, { Name = "SeamLines", Size = Vector3.one, CFrame = origin, Transparency = 1 })
	local shown = 0
	local ok = play(0.85, function(u, t)
		local a = u * u * calm
		local hop = math.abs(math.sin(t * 15)) * 0.55 * a
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 71) * 0.14 * a, hop, 0)
				* CFrame.Angles(
					math.rad(math.sin(t * 53) * 3 * a),
					math.rad(math.sin(t * 38) * 4 * a),
					math.rad(math.sin(t * 61) * 7 * a)
				),
			2 + 9 * a * math.abs(math.sin(t * 29))
		)
		seam.CFrame = st.root -- 光も宝箱と一緒に震える
		FxCamera.shake(0.05 * a)
		if shown < math.floor(u * 7) then
			shown += 1
			local x = (if shown % 2 == 0 then 1 else -1) * (0.4 + shown * 0.3)
			local from = seamPoint(st, x)
			lightLine(seam, from, lineEnd(from, -x * 26, 7 + shown), 0.9, 1, 0.15)
		end
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return false
	end
	-- 一瞬の静止
	tools.setChest(st, CFrame.new(0, -0.18, 0), 0)
	p.wait(0.13)
	if over() then
		return false
	end

	-- 開く：光の柱・衝撃波・見上げるカメラ
	seam:Destroy()
	p.sfx("fx_open")
	p.sfx("fx_pillar")
	p.sfx("fx_burst")
	p.sfx("fx_shockwave")
	local dim = lightPillar(folder, origin)
	groundWave(folder, 130, 1.9, 1.7)
	task.delay(0.2 / speed(), function()
		if not over() then
			groundWave(folder, 100, 1.7, 1) -- 追いかける2段目
		end
	end)
	skyRing(folder, origin)
	FxVfx.impactFrame()
	FxVfx.hitSparks(folder, origin * CFrame.new(0, 3, 0), GOLD, 90, 70)
	FxVfx.burst(folder, origin * CFrame.new(0, 3, 0), PALE, 130, 34, 0.7)
	FxLighting.flash(1)
	p.impact(1, CREAM)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 214, 150)
	glow.Range = 50
	glow.Brightness = 7
	glow.Shadows = false
	local glowAt = Instance.new("Attachment")
	glowAt.Position = Vector3.new(0, 7, -3)
	local lamp = part(folder, { Name = "PillarLamp", Size = Vector3.one, CFrame = origin, Transparency = 1 })
	glowAt.Parent = lamp
	glow.Parent = glowAt
	Workspace.GlobalWind = Vector3.new(60, 0, -26) -- 草がいっせいに倒れる
	change(Workspace, 2.6, { GlobalWind = Vector3.new(16, 0, -7) })
	local function look(pos: Vector3, at: Vector3): CFrame
		return CFrame.lookAt(origin:PointToWorldSpace(pos), origin:PointToWorldSpace(at))
	end
	FxCamera.move(look(Vector3.new(-9, 13, -34), Vector3.new(0, 10, 0)), 0.28 / speed(), "out", 72)
	task.delay(0.62 / speed(), function()
		if not over() then
			FxCamera.move(look(Vector3.new(3.5, 3.8, -15.5), Vector3.new(0, 5, 0)), 0.95 / speed(), "inOut", 60)
		end
	end)

	-- 宝箱が柱の中で大きく踊る
	for i, h in HOPS do
		ok = play(h.dur, function(u, t)
			local arc = 4 * u * (1 - u)
			local swing = math.sin(u * math.pi)
			tools.setChest(
				st,
				CFrame.new(h.x0 + (h.x1 - h.x0) * u, h.high * arc, 0)
					* CFrame.Angles(0, math.rad(h.yaw0 + (h.yaw1 - h.yaw0) * (1 - (1 - u) ^ 2)), 0)
					* CFrame.Angles(math.rad(h.pitch * swing), 0, math.rad(h.roll * swing)),
				if i == 1 and u < 0.2 then 150 * u / 0.2 else 118 + 30 * math.sin(t * 17) * (1 - u * 0.5)
			)
		end)
		if not ok then
			return false
		end
		local last = i == #HOPS
		p.sfx("fx_lid_slam")
		FxCamera.shake(if last then 0.7 else 0.5)
		FxCamera.punch(if last then 6 else 3)
		groundWave(folder, if last then 60 else 26, if last then 0.9 else 0.6, if last then 0.8 else 0.5)
		if last then
			p.sfx("fx_impact")
			p.sfx("fx_shockwave")
			FxVfx.hitSparks(folder, origin * CFrame.new(0, 2.5, 0), GOLD, 50, 50)
		end
	end

	-- 着地：柱は品の後ろへ引き、空の明るさが戻る
	dim()
	tween(glow, 0.8, { Brightness = 1.5 })
	change(Lighting, 0.9, { ExposureCompensation = FIELD.exposure, Brightness = 3.6 })
	FxVfx.feathers(folder, origin * CFrame.new(0, 13, 0), Color3.fromRGB(255, 250, 240), 60, 16)
	p.sfx("fx_feathers")
	task.spawn(function()
		play(0.4, function(u, t)
			local a = (1 - u) ^ 2
			tools.setChest(st, CFrame.Angles(0, 0, math.rad(math.sin(t * 26) * 9 * a)), 118 + 14 * math.sin(t * 30) * a)
		end)
	end)
	return true
end

function Meadow.run(p: any, tools: Tools)
	local st, ctx = p.st, p.ctx
	local room: CFrame = st.origin
	-- 停電の間に絵を読み込む。読み込む前に光を出すと、絵のない太い板に見える
	bandImage = Art.fx("beam") or ""
	local loaded = false
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Meadow.images())
		end)
		loaded = true
		bandImage = Art.fx("lightband") or bandImage
	end)
	local stopped = false
	local function over(): boolean
		return stopped or ctx.skipped() or not ctx.alive()
	end
	-- 草原の光・風をなめらかに変える（部屋へ戻るときに止められるように覚えておく）
	local changes: { Tween } = {}
	local function change(inst: Instance, seconds: number, props: { [string]: any })
		table.insert(changes, tween(inst, seconds / math.max(1, ctx.speed()), props))
	end
	local folder = Instance.new("Folder")
	folder.Name = "Meadow"
	folder.Parent = st.folder
	local veil: FxWorld.Veil = FxWorld.veil()
	-- 後片付け（飛ばした・閉じた・最後まで見た、のどれでも1回だけ）
	local function finish()
		if stopped then
			return
		end
		stopped = true
		for _, t in changes do
			t:Cancel() -- 途中の変化が、部屋へ戻したあとの値を書き換えないように
		end
		st.shots = nil
		p.stopLoop("fx_meadow_wind")
		folder:Destroy()
		Workspace.Terrain:Clear() -- 部屋に地形はない（この端末に書いた草原だけが消える）
		FxWorld.leave()
	end
	st.leaveWorld = function()
		finish()
		veil.destroy()
	end
	local function bail(): boolean
		if not over() then
			return false
		end
		if ctx.alive() then
			tools.moveStage(st, room)
		end
		st.leaveWorld()
		return true
	end

	-- 停電の裏で草原を用意する
	local ready = false
	local field = CFrame.new(CENTER)
	task.spawn(function()
		if not buildGround(over) then
			Workspace.Terrain:Clear()
			return
		end
		local y = groundAt(CENTER)
		field = CFrame.new(CENTER.X, (y or BASE + HILL) + 0.05, CENTER.Z) * CFrame.Angles(0, math.rad(-6), 0)
		cumulus(folder, field)
		plantFlowers(folder, field)
		ready = true
	end)

	-- 1. 停電
	task.delay(0.4, function()
		if not over() then
			tools.bare(st) -- 真っ暗になってから外す
		end
	end)
	tools.outage(p)
	if bail() then
		return
	end

	local waitUntil = os.clock() + 2 -- 間に合わなければ、いつもの光の絵で始める
	while not loaded and os.clock() < waitUntil and not over() do
		task.wait()
	end
	if bail() then
		return
	end

	-- 2. 隙間から光がもれる。1本目のあとに間を置き、だんだん詰める
	FxWorld.apply(VOID)
	st.glow.Brightness = 0
	st.spot.Brightness = 0
	local holder = part(folder, { Name = "Lines", Size = Vector3.one, CFrame = room, Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 160)
	light.Range = 11
	light.Brightness = 0
	light.Shadows = true
	local lightAt = Instance.new("Attachment")
	lightAt.Position = Vector3.new(0.3, 2.4, -3)
	lightAt.Parent = holder
	light.Parent = lightAt
	FxCamera.cut(
		CFrame.lookAt(
			room:PointToWorldSpace(Vector3.new(1.4, 3.7, -13.4)),
			room:PointToWorldSpace(Vector3.new(0, 3.2, 0))
		),
		50
	)
	FxCamera.move(
		CFrame.lookAt(
			room:PointToWorldSpace(Vector3.new(0.8, 3.4, -10.4)),
			room:PointToWorldSpace(Vector3.new(0, 3.3, 0))
		),
		4.2 / math.max(1, ctx.speed()),
		"linear",
		50
	)
	local leaks = {
		{ x = 0.75, angle = -9, length = 14, width = 1.3, gap = 0.95 },
		{ x = -1.75, angle = 36, length = 13, width = 1.5, gap = 0.6 },
		{ x = 2.2, angle = -52, length = 12, width = 1.6, gap = 0.4 },
		{ x = -0.7, angle = 14, length = 15, width = 1.4, gap = 0.26 },
		{ x = 1.5, angle = -30, length = 14, width = 1.7, gap = 0.18 },
		{ x = -2.4, angle = 66, length = 12, width = 1.8, gap = 0.12 },
	}
	for i, l in leaks do
		if bail() then
			return
		end
		tools.setLid(st, math.min(3, i * 0.5), 0.12)
		local from = seamPoint(st, l.x)
		lightLine(holder, from, lineEnd(from, l.angle, l.length), l.width, 1, 0.3)
		p.sfx("fx_meadow_leak_" .. math.min(i, 4))
		tween(light, 0.25, { Brightness = 0.5 + 0.35 * i })
		FxCamera.shake(0.1 + 0.03 * i)
		p.wait(l.gap)
	end

	-- 3. 扇になって、画面が白に満ちる
	p.sfx("fx_meadow_swell")
	tween(light, 1, { Brightness = 7, Range = 28 })
	FxCamera.shake(0.2, 0.22)
	task.delay(0.35 / math.max(1, ctx.speed()), function()
		if not over() then
			veil.fill(0.95 / math.max(1, ctx.speed()))
		end
	end)
	local n = 15
	for i = 1, n do
		if bail() then
			return
		end
		-- 真ん中から外へ、左右交互に開く
		local side = if i % 2 == 0 then 1 else -1
		local u = side * math.floor(i / 2) / 7
		local from = seamPoint(st, u * 2.5)
		lightLine(
			holder,
			from,
			lineEnd(from, -u * 80 + math.random(-6, 6), 13 + math.random() * 7),
			1.8 + math.random() * 2,
			1.2,
			0.35
		)
		p.wait(0.05)
	end
	p.wait(0.6)
	FxCamera.shake(0, 0)
	if bail() then
		return
	end
	while not ready and not over() do
		task.wait()
	end
	if bail() then
		return
	end

	-- 4〜6. 白が地平線へ引く → 見渡す → 回り込みながら寄る（1本の通り道でつなぐ）
	holder:Destroy()
	tools.setLid(st, 0, 0)
	st.aura.Enabled = false
	for _, d in folder:GetDescendants() do
		if d:IsA("SurfaceGui") then
			d.Enabled = true -- 遠くの積雲
		end
	end
	tools.moveStage(st, field)
	st.shots = SHOTS
	FxWorld.apply(FIELD)
	local fluff = windFluff(folder, field)
	for _, e in fluff do
		e:Emit(FxVfx.count(18)) -- 着いた時から、もう舞っている
	end
	p.loop("fx_meadow_wind")
	FxCamera.cut(pathAt(field, 0))
	p.wait(0.4) -- 真っ白のまま、息を止める。この間に、カメラのまわりの草が生えそろう
	if bail() then
		return
	end
	veil.recede(1.3 / math.max(1, ctx.speed()), 0.52)
	local at, last = 0, PATH[#PATH].at
	while at < last do
		at = math.min(last, at + RunService.Heartbeat:Wait() * math.max(1, ctx.speed()))
		if bail() then
			return
		end
		FxCamera.cut(pathAt(field, at))
		if at > last - 0.7 then
			-- 風が強まって、草の波が箱に届く
			Workspace.GlobalWind = Vector3.new(16, 0, -7):Lerp(Vector3.new(38, 0, -16), (at - last + 0.7) / 0.7)
		end
	end

	-- 7. ためて、ふたが吹き飛ぶ → 光の柱・衝撃波・宝箱の踊り
	if not burst(p, tools, folder, field, over, change) then
		bail()
		return
	end

	-- 8. 着地と同時に品が飛び出し、昇格する（いつもの部品）
	tools.popCard(p)
	if bail() then
		return
	end
	tools.climb(p)
	if bail() then
		return
	end
	p.wait(0.5)
	if bail() then
		return
	end

	-- 9. 品は画面の同じ所のまま、羽根がおおって部屋へ戻る
	featherWipe(veil.gui)
	p.sfx("fx_feathers")
	p.wait(0.4)
	veil.fill(0.4 / math.max(1, ctx.speed()))
	p.wait(0.45)
	local camera = field:ToObjectSpace(FxCamera.current())
	if ctx.alive() then
		tools.moveStage(st, room)
		FxCamera.cut(room * camera)
	end
	finish()
	veil.recede(0.6 / math.max(1, ctx.speed()), 0.5)
	p.wait(0.65)
	veil.destroy()
	st.leaveWorld = nil
end

return Meadow
