--!strict
-- 最大の開封演出「星の鍛冶場」：床に熱い割れ目が走る → 床が割れて箱が落ちる → 溶岩の海と星空、巨大な金床に箱が乗る →
--   星が集まって巨大な槌になる → 一打目・二打目（箱が赤く焼けていく） → 星がすべて槌に吸われて真っ暗になる → 止まる →
--   三打目で槌が星に砕け、ふたが弾けて火花が天の川になる → 箱が落ちて赤く焼けた品が飛び出す → 蒸気で冷める → 部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/10_starforge_*。
--   - 主役の形は「槌の一打と火花」。三打目だけを大きくする。
--   - 舞台の真ん中（world の原点）は金床の上の面。-Z がカメラの側。
--   - ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Art = require("../../ui/Art")
local FxCamera = require("../FxCamera")
local FxVfx = require("../FxVfx")
local FxWorld = require("../FxWorld")
local Kit = require("./Kit")
local Motion = require("../../ui/Motion")
local Sfx = require("../../audio/Sfx")

local part = FxVfx.part
local look = Kit.look
local V = Vector3.new
local K = NumberSequenceKeypoint.new

local Starforge = {}

local CENTER = V(6000, 1200, -6000) -- 地図から十分に離す
local TOP = 9.64 -- 金床の上の面の高さ（模型の原点から）
local LAVA_Y = -TOP - 8.2
local CHEST_H = 4.1 -- 箱の高さ（ふたを閉じたとき）

local WHITE = Color3.new(1, 1, 1)
local STAR = Color3.fromRGB(176, 214, 255)
local EMBER = Color3.fromRGB(255, 122, 36)
local GOLD = Color3.fromRGB(255, 196, 104)
local STEAM = Color3.fromRGB(236, 240, 246)
local HOT_LOW = Color3.fromRGB(190, 36, 6)
local HOT_HIGH = Color3.fromRGB(244, 98, 18)
local LAVA_FAR = Color3.fromRGB(104, 48, 22)
local DOME = Color3.fromRGB(196, 186, 176)

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5.2, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 5, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

local FORGE: FxWorld.Env = {
	lighting = {
		GlobalShadows = false, -- 天球に箱の影が写らないように
		ClockTime = 10.4,
		GeographicLatitude = -35,
		Brightness = 1.5,
		Ambient = Color3.fromRGB(92, 62, 62),
		OutdoorAmbient = Color3.fromRGB(96, 70, 76),
		ColorShift_Top = Color3.fromRGB(0, 0, 0),
		EnvironmentDiffuseScale = 0.2,
		EnvironmentSpecularScale = 0.4,
	},
	atmosphere = {
		Density = 0,
		Offset = 0,
		Haze = 0,
		Glare = 0,
		Color = Color3.fromRGB(255, 160, 100),
		Decay = Color3.fromRGB(120, 50, 30),
	},
	grade = { Brightness = -0.01, Saturation = -0.08, Contrast = 0.16, TintColor = Color3.fromRGB(255, 248, 244) },
	bloom = { Intensity = 0.7, Size = 40, Threshold = 1.4 },
	rays = { Intensity = 0 },
	exposure = 0,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
	wind = V(0, 0, 0),
}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 行きすぎてから止まる
local function snap(x: number): number
	x = math.clamp(x, 0, 1)
	return 1 + 2.9 * (x - 1) ^ 3 + 1.9 * (x - 1) ^ 2
end

local function lampAt(parent: Instance, cf: CFrame, color: Color3, range: number, power: number): (PointLight, Part)
	local holder = part(parent, { Name = "Lamp", Size = Vector3.one, CFrame = cf, Transparency = 1 })
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = power
	l.Parent = holder
	return l, holder
end

-- 部品 ----------------------------------------------------------------------

-- 溶岩の面：同じ絵を大きさと速さを変えて2枚重ね、ゆっくり流す
type Lava = { flow: (clock: number) -> (), heat: (k: number) -> () }
local function lava(parent: Instance, at: CFrame, size: number, tile: number): Lava
	local floor = part(parent, {
		Name = "Lava",
		Size = V(size, 1, size),
		CFrame = at * CFrame.new(0, -0.5, 0),
		Color = Color3.fromRGB(60, 12, 2),
		Material = Enum.Material.SmoothPlastic,
	})
	local gui = Instance.new("SurfaceGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(2000, 2000)
	gui.LightInfluence = 0
	gui.Brightness = 1.25
	gui.MaxDistance = 0
	gui.ClipsDescendants = true
	gui.Parent = floor
	local px = 2000 / size
	local rows = {}
	for i, r in { { t = tile, a = 0, x = 1.6, y = 0.7 }, { t = tile * 2.5, a = 0.58, x = -0.9, y = 1.8 } } do
		local w = r.t * px
		local label = Instance.new("ImageLabel")
		label.AutoLocalize = false
		label.BackgroundTransparency = 1
		label.Image = Art.fx("lava") or ""
		label.ImageTransparency = r.a
		label.ScaleType = Enum.ScaleType.Tile
		label.TileSize = UDim2.fromOffset(w, w)
		label.Size = UDim2.new(1, w * 2, 1, w * 2)
		label.ZIndex = i
		label.Parent = gui
		rows[i] = { label = label, w = w, x = r.x * px, y = r.y * px }
	end
	return {
		flow = function(clock)
			for _, r in rows do
				r.label.Position = UDim2.fromOffset((clock * r.x) % r.w - r.w * 1.5, (clock * r.y) % r.w - r.w * 1.5)
			end
		end,
		heat = function(k) -- 1：ふつう、0：冷えた黒に近い
			gui.Brightness = 0.12 + 1.13 * k
		end,
	}
end

-- 水平に寝かせた、または好きな向きの火花の輪
local RING = 0.7 -- 輪の太さの真ん中は、絵の半分のこの割合の所にある
type Ring = (cf: CFrame, radius: number, alpha: number) -> ()
local function sparkRing(parent: Instance, color: Color3, power: number): Ring
	local p = part(parent, { Name = "SparkRing", Size = V(1, 0.05, 1), Transparency = 1 })
	local faces = {}
	for i, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local gui = Instance.new("SurfaceGui")
		gui.AutoLocalize = false
		gui.Face = face
		gui.CanvasSize = Vector2.new(512, 512)
		gui.LightInfluence = 0
		gui.Brightness = power
		gui.MaxDistance = 0
		gui.Parent = p
		local image = Instance.new("ImageLabel")
		image.AutoLocalize = false
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = Art.fx("spark_ring") or ""
		image.ImageColor3 = color
		image.ImageTransparency = 1
		image.Parent = gui
		faces[i] = image
	end
	return function(cf, radius, alpha)
		local d = math.clamp(radius * 2 / RING, 0.1, 2040)
		p.Size = V(d, 0.05, d)
		p.CFrame = cf
		for _, f in faces do
			f.ImageTransparency = alpha
		end
	end
end

-- 焼けた箱：箱と同じ形の光る写しを、ひと回り大きく重ねる。follow を毎フレーム呼ぶ
type Heat = { follow: () -> (), set: (k: number) -> () }
local function heatOf(parent: Instance, st: any): Heat
	local rows = {}
	for _, cp in st.parts do
		local p: BasePart = cp.part
		if p:IsA("MeshPart") then
			local c = p:Clone()
			c:ClearAllChildren()
			c.Name = "Heat"
			c.TextureID = ""
			c.Material = Enum.Material.Neon
			c.Size = p.Size * 1.012
			c.Transparency = 1
			c.CastShadow = false
			c.Parent = parent
			table.insert(rows, { from = p, copy = c })
		end
	end
	return {
		follow = function()
			for _, r in rows do
				r.copy.CFrame = r.from.CFrame
			end
		end,
		set = function(k)
			for _, r in rows do
				r.copy.Transparency = 1 - 0.4 * math.clamp(k, 0, 1)
				r.copy.Color = HOT_LOW:Lerp(HOT_HIGH, math.clamp(k, 0, 1) ^ 1.5)
			end
		end,
	}
end

-- 星の槌：夜空を透かした形と、ふちの光の線・星。原点は頭の真ん中、+X が柄、±Y が打つ面
type Hammer = {
	pose: (head: CFrame) -> (),
	form: (k: number) -> (), -- 0：なし、1：でき上がり
	charge: (k: number) -> (),
	shatter: () -> (),
	part: BasePart,
}
local BIG = 0.86 -- 模型に対する大きさ
local HAMMER = V(22.1, 10.4, 7) * BIG
local MID = V(7.55, 0, 0) -- 頭の真ん中から見た、模型の真ん中
local function hammer(parent: Instance): Hammer
	local body = Kit.piece(parent, "forge_hammer", Enum.PartType.Block, {
		Name = "StarHammer",
		Size = HAMMER,
		Color = Color3.fromRGB(150, 190, 255),
		Material = Enum.Material.Neon,
		Transparency = 1,
	})
	local edges: { { V: Vector3, W: Vector3 } } = {}
	local corner = { V(3.5, 0, 3.5), V(-3.5, 0, 3.5), V(-3.5, 0, -3.5), V(3.5, 0, -3.5) }
	local function edge(a: Vector3, b: Vector3)
		table.insert(edges, { V = a, W = b })
	end
	for _, y in { -4.9, -2.6, 2.6, 4.9 } do
		for i = 1, 4 do
			edge(corner[i] + V(0, y, 0), corner[i % 4 + 1] + V(0, y, 0))
		end
	end
	for _, c in corner do
		edge(c + V(0, -4.9, 0), c + V(0, -2.6, 0))
		edge(c + V(0, 2.6, 0), c + V(0, 4.9, 0))
		edge(c * 0.83 + V(0, -2.2, 0), c * 0.83 + V(0, 2.2, 0))
	end
	edge(V(3, 0, 0.9), V(17.4, 0, 0.9))
	edge(V(3, 0, -0.9), V(17.4, 0, -0.9))
	edge(V(17.6, -1, 0), V(17.6, 1, 0))
	local lines: { Beam } = {}
	local stars: { ParticleEmitter } = {}
	for i, e in edges do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position = (e.V - MID) * V(-1, 1, -1) * BIG -- 模型は柄が -X を向いている
		b.Position = (e.W - MID) * V(-1, 1, -1) * BIG
		a.Parent = body
		b.Parent = body
		local beam = Instance.new("Beam")
		beam.Attachment0 = a
		beam.Attachment1 = b
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0 = 0.42
		beam.Width1 = 0.42
		beam.LightInfluence = 0
		beam.LightEmission = 1
		beam.Brightness = 3
		beam.Texture = Art.fx("lightband") or ""
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Color = ColorSequence.new(STAR)
		beam.Transparency = NumberSequence.new(1)
		beam.ZOffset = 0.4
		beam.Parent = body
		lines[i] = beam
		if i <= 16 or i > #edges - 3 then
			local s = FxVfx.emitter(a, "sparkle", {
				Color = ColorSequence.new(WHITE, STAR),
				Size = NumberSequence.new({ K(0, 0), K(0.5, 1.5, 0.6), K(1, 0) }),
				Lifetime = NumberRange.new(0.5, 1.1),
				Speed = NumberRange.new(0),
				Rotation = NumberRange.new(0, 45),
				LockedToPart = true,
				Brightness = 4,
				ZOffset = 1,
				Rate = 3,
			})
			stars[#stars + 1] = s
		end
	end
	local _, halo = FxVfx.glow(parent, body, "orb", Color3.fromRGB(70, 120, 255), 30, { alpha = 1 })
	local dust = FxVfx.emitter(body, "sparkle", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(WHITE, STAR),
		Size = NumberSequence.new({ K(0, 0), K(0.3, 0.6, 0.3), K(1, 0) }),
		Lifetime = NumberRange.new(0.6, 1.3),
		Speed = NumberRange.new(0.4, 2),
		SpreadAngle = Vector2.new(180, 180),
		Brightness = 3,
		Rate = FxVfx.count(60),
	})
	return {
		part = body,
		pose = function(head)
			body.CFrame = head * CFrame.new(MID * BIG) * CFrame.Angles(0, math.pi, 0)
		end,
		form = function(k)
			body.Transparency = 1 - 0.68 * smooth((k - 0.35) / 0.65)
			for i, b in lines do
				b.Transparency = NumberSequence.new(1 - smooth(k * 1.7 - 0.7 * i / #lines))
			end
			if halo then
				halo.ImageTransparency = 1 - 0.38 * smooth(k)
			end
			dust.Enabled = k > 0.1
			for _, s in stars do
				s.Enabled = k > 0.55
			end
		end,
		charge = function(k)
			for _, b in lines do
				b.Brightness = 3 + 5 * k
				b.Width0 = 0.42 + 0.3 * k
				b.Width1 = 0.42 + 0.3 * k
			end
			if halo then
				halo.ImageTransparency = 0.62 - 0.32 * k
			end
			body.Color = Color3.fromRGB(150, 190, 255):Lerp(WHITE, k)
		end,
		shatter = function()
			body.Transparency = 1
			for _, b in lines do
				b.Enabled = false
			end
			for _, s in stars do
				s.Enabled = false
				s:Clear()
			end
			dust.Enabled = false
			if halo then
				halo.ImageTransparency = 1
			end
			local e = FxVfx.emitter(body, "sparkle", {
				Shape = Enum.ParticleEmitterShape.Box,
				Color = ColorSequence.new(WHITE, STAR),
				Size = NumberSequence.new({ K(0, 2.6, 1), K(0.6, 1.4, 0.6), K(1, 0) }),
				Lifetime = NumberRange.new(0.8, 2.2),
				Speed = NumberRange.new(14, 62),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 2.2,
				Rotation = NumberRange.new(0, 90),
				RotSpeed = NumberRange.new(-120, 120),
				Brightness = 4,
			})
			e:Emit(FxVfx.count(110))
		end,
	}
end

-- 上へ飛んで弧を描いて落ちる火花
local function sparks(
	parent: Instance,
	at: CFrame,
	n: number,
	speed: number,
	spread: number,
	life: number,
	size: number
)
	local e = FxVfx.emitter(FxVfx.anchor(parent, at), "streak", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 206)),
			ColorSequenceKeypoint.new(0.35, GOLD),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 78, 14)),
		}),
		Size = NumberSequence.new({ K(0, size, size * 0.4), K(0.6, size * 0.6), K(1, 0) }),
		Squash = NumberSequence.new(-0.9),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(life * 0.4, life),
		Speed = NumberRange.new(speed * 0.25, speed),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(spread, spread),
		Acceleration = V(0, -34, 0),
		Drag = 0.9,
		Brightness = 3.4,
	})
	e:Emit(FxVfx.count(n))
	return e
end

-- 湯気
local function steam(parent: Instance, at: CFrame, n: number, size: number, speed: number, life: number, color: Color3)
	local e = FxVfx.emitter(FxVfx.anchor(parent, at), "smoke", {
		Color = ColorSequence.new(color),
		Size = FxVfx.seq(size * 0.4, size * 1.5),
		Transparency = NumberSequence.new({ K(0, 0.9), K(0.12, 0.25), K(0.5, 0.55), K(1, 1) }),
		Lifetime = NumberRange.new(life * 0.6, life),
		Speed = NumberRange.new(speed * 0.3, speed),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 2.4,
		Acceleration = V(0, 5, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-30, 30),
		LightEmission = 0.15,
	})
	e:Emit(FxVfx.count(n))
	return e
end

-- 天の川：空を横切る1本の帯。show(k) で真ん中からともす
local function galaxy(parent: Instance, world: CFrame): (k: number) -> ()
	local at = world * CFrame.new(0, 158, 360) * CFrame.Angles(math.rad(-20), 0, math.rad(-13))
	local holder, label =
		Kit.panel(parent, Art.fx("galaxy") or "", at, Vector2.new(980, 245), Rect.new(0, 0, 1024, 256), WHITE, false)
	label.ImageTransparency = 1
	local gui = label.Parent :: SurfaceGui
	gui.Brightness = 2.4
	local fade = Instance.new("UIGradient")
	fade.Parent = label
	-- 帯の上でまたたく星
	local glints = FxVfx.emitter(
		part(holder, {
			Name = "Glints",
			Size = V(760, 80, 6),
			CFrame = at * CFrame.new(0, 0, -6),
			Transparency = 1,
		}),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(WHITE, Color3.fromRGB(255, 214, 160)),
			Size = NumberSequence.new({ K(0, 0), K(0.5, 6, 3), K(1, 0) }),
			Lifetime = NumberRange.new(0.8, 1.8),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 45),
			Brightness = 3,
			Rate = FxVfx.count(42),
		}
	)
	return function(k)
		glints.Enabled = k > 0.15
		-- 真ん中から両端へ、霧が晴れるようにともる
		k = math.clamp(k, 0, 1)
		label.ImageTransparency = 0
		local half = 0.12 + 0.37 * k
		local alpha = 1 - k
		fade.Transparency = NumberSequence.new({
			K(0, if k >= 1 then 0 else 1),
			K(0.5 - half, if k >= 1 then 0 else 1),
			K(0.5 - half * 0.5, alpha),
			K(0.5 + half * 0.5, alpha),
			K(0.5 + half, if k >= 1 then 0 else 1),
			K(1, if k >= 1 then 0 else 1),
		})
	end
end

-- 用意 ----------------------------------------------------------------------

local MESHES = { "forge_anvil", "forge_base", "forge_crag_a", "forge_crag_b", "forge_hammer", "night_dome" }

local function ids(keys: { string }): { string }
	local list = {}
	for _, key in keys do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

function Starforge.images(): { string }
	return ids({
		"forge_color",
		"forge_normal",
		"forge_rough",
		"forge_glow",
		"lava",
		"spark_ring",
		"galaxy",
		"pillar_night",
		"lightband",
		"crack",
		"smoke",
		"streak",
		"sparkle",
		"orb",
	})
end

local function warmDraw(seconds: number)
	Kit.draw(MESHES, seconds, ids({ "lightband" }), ids({ "galaxy", "lava", "spark_ring", "orb", "crack", "cardback" }))
end

local drawn = false
function Starforge.prepareSounds()
	Sfx.prepare({ "fx_forge_open", "fx_forge_lava", "fx_forge_hammer", "fx_forge_quench" })
	if not drawn then
		drawn = true
		task.spawn(warmDraw, 6)
	end
end

function Starforge.warm(_folder: Instance, _origin: CFrame)
	Starforge.prepareSounds()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Starforge.images())
		end)
		warmDraw(7)
	end)
end

-- 1. 部屋：熱い割れ目が走り、床が割れて落ちる ------------------------------------------

local FLOOR = { "Table", "PedestalBase", "Pedestal", "PedestalRim" }

-- 舞台の床と台座を、落ちていく石と板に置き換える。drop(t) で落とす
local function shards(parent: Instance, room: CFrame): (t: number) -> ()
	local rng = Random.new(3)
	local rows = {}
	local function add(size: Vector3, at: Vector3, color: Color3, material: Enum.Material)
		local p = part(parent, {
			Name = "Shard",
			Size = size,
			Color = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.18)),
			Material = material,
			CFrame = room * CFrame.new(at),
		})
		table.insert(rows, {
			part = p,
			at = at,
			wait = 0.05 + at.Magnitude * 0.028 + rng:NextNumber(0, 0.12),
			spin = rng:NextUnitVector() * rng:NextNumber(1.5, 5),
			out = V(at.X, 0, at.Z) * rng:NextNumber(0.1, 0.5),
		})
	end
	for x = -2, 2 do
		for z = -2, 2 do
			local at = V(x * 1.85, -0.6, z * 1.85)
			if at.Magnitude < 4.9 then
				add(V(1.8, 1.2, 1.8), at, Color3.fromRGB(112, 104, 96), Enum.Material.Marble)
				add(
					V(2.1, 1, 2.1),
					at * V(1.15, 0, 1.15) + V(0, -1.75, 0),
					Color3.fromRGB(78, 74, 70),
					Enum.Material.Basalt
				)
			end
		end
	end
	for x = -3.5, 3.5 do
		for z = -3.5, 3.5 do
			add(V(4.96, 2, 4.96), V(x * 5, -3.2, z * 5), Color3.fromRGB(70, 44, 28), Enum.Material.WoodPlanks)
		end
	end
	return function(t)
		for _, r in rows do
			local s = math.max(0, t - r.wait)
			local a = r.spin * s
			r.part.CFrame = room * CFrame.new(r.at + r.out * s - V(0, 36 * s * s, 0)) * CFrame.Angles(a.X, a.Y, a.Z)
		end
	end
end

local function collapse(p: any, tools: any, run: Kit.Run): boolean
	local st, room, folder = p.st, run.room, run.folder
	tools.bare(st)
	st.aura.Enabled = false
	local circle: BasePart? = st.circle
	if circle then
		circle.LocalTransparencyModifier = 1
		local d = circle:FindFirstChildOfClass("Decal")
		if d then
			d.Transparency = 1
		end
	end
	-- 割れ目：床に貼る絵を、箱の下から外へ広げる。向きを変えて2枚重ねる
	local cracks = {}
	for i, row in { { y = 0.04, size = 11, turn = 20 }, { y = -2.15, size = 34, turn = 75 } } do
		local plate, decal = FxVfx.floor(
			folder,
			room * CFrame.new(0, row.y, 0) * CFrame.Angles(0, math.rad(row.turn), 0),
			"crack",
			EMBER,
			1,
			0
		)
		if plate and decal then
			decal.Color3 = Color3.fromRGB(255, 122, 36)
			cracks[i] = { plate = plate, decal = decal, size = row.size }
		end
	end
	local under, _ = lampAt(folder, room * CFrame.new(0, 0.5, -2.5), EMBER, 15, 0)
	local embers = FxVfx.emitter(
		part(folder, { Name = "Embers", Size = V(9, 0.2, 8), CFrame = room * CFrame.new(0, 0.2, 0), Transparency = 1 }),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(GOLD, EMBER),
			Size = NumberSequence.new({ K(0, 0.34, 0.15), K(1, 0) }),
			Lifetime = NumberRange.new(0.6, 1.5),
			Speed = NumberRange.new(2, 7),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(20, 20),
			Brightness = 4,
			Rate = FxVfx.count(46),
			Enabled = true,
		}
	)
	p.sfx("fx_forge_open")
	FxCamera.cut(look(room, V(1.4, 5.6, -13.5), V(0, 1.2, 0)), 50)
	FxCamera.move(look(room, V(-0.6, 7.2, -11.5), V(0, 0.6, 0)), 1.4 / run.speed(), "inOut", 50)
	local ok = run.play(1.4, function(u, t)
		local a = (0.2 + 0.8 * u) * run.calm
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 57) * 0.05 * a, 0.03 * math.abs(math.sin(t * 40)) * a, 0)
				* CFrame.Angles(0, 0, math.rad(math.sin(t * 38) * 1.5 * a)),
			0
		)
		FxCamera.shake(0.035 * a)
		for i, c in cracks do
			-- 3回に分けて、びしっと伸びる
			local k = 0
			for j, at in { 0.05, 0.5, 0.95 } do
				k += ({ 0.42, 0.3, 0.28 })[j] * smooth((t - at - 0.1 * (i - 1)) / 0.14)
			end
			local size = math.max(0.1, c.size * k)
			c.plate.Size = V(size, 0.05, size)
			c.decal.Transparency = 0.02 + 0.12 * math.abs(math.sin(t * 6 + i))
		end
		under.Brightness = 5 * u
	end)
	if not ok then
		return false
	end

	-- 割れる：床が石と板になって落ち、下に溶岩が見える。箱は一瞬とどまってから落ちる
	embers.Enabled = false
	for _, c in cracks do
		c.plate:Destroy()
	end
	local hidden: { BasePart } = {}
	for _, name in FLOOR do
		local b = st.folder:FindFirstChild(name)
		if b and b:IsA("BasePart") then
			b.LocalTransparencyModifier = 1
			b.Transparency = 1
			table.insert(hidden, b)
		end
	end
	run.onEnd(function()
		for _, b in hidden do
			b.LocalTransparencyModifier = 0
			b.Transparency = 0
		end
		if circle then
			circle.LocalTransparencyModifier = 0
		end
	end)
	local drop = shards(folder, room)
	local pool = lava(folder, room * CFrame.new(0, -74, 0), 360, 40)
	under.Brightness = 5
	lampAt(folder, room * CFrame.new(0, -9, -3), EMBER, 46, 6)
	p.sfx("fx_shockwave")
	p.impact(0.7, EMBER)
	FxCamera.shake(0.6 * run.calm)
	steam(folder, room * CFrame.new(0, -2, 0), 14, 6, 16, 1.2, Color3.fromRGB(150, 96, 70))
	sparks(folder, room * CFrame.new(0, -1, 0), 50, 30, 60, 1, 0.8)
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		sheet.BackgroundColor3 = Color3.fromRGB(226, 104, 38)
	end
	local covering = false
	ok = run.play(1.25, function(_, t)
		pool.flow(t)
		drop(t)
		local s = math.max(0, t - 0.3)
		local y = -42 * s * s
		tools.setChest(
			st,
			CFrame.new(0, y, 0) * CFrame.Angles(math.rad(-14 * smooth(s / 0.7)), math.rad(30 * s), math.rad(10 * s)),
			0
		)
		local over = smooth(t / 0.55)
		local follow = -20 * math.max(0, s - 0.25) ^ 2
		FxCamera.cut(
			look(
				room,
				V(-0.6, 7.2 + 5 * over + follow, -11.5 + 3.5 * over),
				V(0, 0.6 - 7 * over + math.max(-30, y * 0.6), 0)
			),
			50 + 14 * over
		)
		if not covering and t > 0.95 then
			covering = true
			run.veil.fill(0.26 / run.speed())
		end
	end)
	if ok then
		p.wait(0.06)
	end
	return ok and not run.over()
end

-- 2〜8. 鍛冶場 ----------------------------------------------------------------

local function forge(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st, folder = p.st, run.folder
	local ground = world * CFrame.new(0, -TOP, 0)
	local function rock(key: string, at: CFrame, size: Vector3, center: Vector3, scale: number)
		Kit.piece(folder, key, Enum.PartType.Block, {
			Name = key,
			Size = size * scale,
			CFrame = ground * at * CFrame.new(center * V(-1, 1, 1) * scale),
		})
	end
	rock("forge_anvil", CFrame.new(), V(22.041, 9.677, 7.839), V(-1.985, 4.802, -0.009), 1)
	rock("forge_base", CFrame.new(), V(32.599, 10.868, 32.199), V(-0.288, -4.347, -0.135), 1)
	local A, AC = V(28.176, 43.969, 21.239), V(0.067, 18.633, -0.172)
	local B, BC = V(31.608, 28.298, 23.107), V(1.265, 10.784, 0.706)
	for _, r in
		{
			{ "a", 46, 44, 1, 20 },
			{ "b", 30, 62, 1.1, 200 },
			{ "b", -49, 40, 1.15, 0 },
			{ "a", -66, 80, 1.25, 160 },
			{ "a", 88, 94, 1.6, 75 },
			{ "b", -20, 124, 1.5, 60 },
			{ "a", -122, 152, 1.9, 10 },
			{ "b", 30, 176, 1.8, 120 },
		}
	do
		local a = r[1] == "a"
		rock(
			if a then "forge_crag_a" else "forge_crag_b",
			CFrame.new(r[2] :: number, -9, r[3] :: number) * CFrame.Angles(0, math.rad(r[5] :: number), 0),
			if a then A else B,
			if a then AC else BC,
			r[4] :: number
		)
	end
	-- 溶岩は1枚を大きくすると途中で描かれなくなるので、同じ板を並べる（模様は板の大きさで割り切れるので、つながって見える）
	local seas: { Lava } = {}
	for x = -1, 1 do
		for z = 0, 1 do
			table.insert(seas, lava(folder, world * CFrame.new(x * 360, LAVA_Y, 110 + z * 360), 360, 36))
		end
	end
	local far = part(folder, {
		Name = "FarLava",
		Size = V(2040, 1, 2040),
		CFrame = world * CFrame.new(0, LAVA_Y - 0.8, 0),
		Color = LAVA_FAR,
		Material = Enum.Material.Neon,
	})
	local dome = Kit.piece(folder, "night_dome", Enum.PartType.Ball, {
		Name = "NightDome",
		Size = Vector3.one * 2000,
		Color = DOME,
		Material = Enum.Material.Neon,
		LocalTransparencyModifier = if Kit.has("night_dome") then 0 else 1,
	})
	-- ためで空を暗くする幕：天球の内側の黒い球。濃さで星を消す。
	-- 透ける物は真ん中が遠い順に描かれるので、球の真ん中を奥へずらして、槌や火花より先に描かせる
	local shade = Kit.piece(folder, "night_dome", Enum.PartType.Ball, {
		Name = "DarkDome",
		Size = Vector3.one * 1080,
		CFrame = world * CFrame.new(0, 0, 440),
		Color = Color3.fromRGB(4, 4, 9),
		Material = Enum.Material.Neon,
		Transparency = 1,
		LocalTransparencyModifier = if Kit.has("night_dome") then 0 else 1,
	})
	if shade:IsA("MeshPart") then
		shade.TextureID = ""
	end
	-- 地平の赤いかすみ：溶岩と夜空の境目をぼかす
	local hazes: { ImageLabel } = {}
	local orb = Art.fx("orb")
	if orb then
		for i = 1, 9 do
			local a = math.rad(-60 + i * 12 + 90)
			local c = Kit.sprite(
				folder,
				orb,
				world:PointToWorldSpace(V(math.cos(a) * 420, LAVA_Y + 14, math.sin(a) * 420)),
				Vector2.new(360, 150),
				Rect.new(0, 0, 0, 0),
				Color3.fromRGB(214, 104, 52),
				false
			)
			local label = c:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
			label.ImageTransparency = 0.6
			hazes[i] = label
		end
	end
	-- 溶岩の照り返し（下から）と、箱を見せる前からの光
	local glows = {
		(lampAt(folder, world * CFrame.new(-19, -11, -9), EMBER, 34, 2.4)),
		(lampAt(folder, world * CFrame.new(19, -11, -6), EMBER, 34, 2.4)),
		(lampAt(folder, world * CFrame.new(46, -8, 30), EMBER, 44, 3)),
		(lampAt(folder, world * CFrame.new(-46, -8, 28), EMBER, 44, 3)),
	}
	local key = lampAt(folder, world * CFrame.new(-7, 9, -13), Color3.fromRGB(255, 226, 200), 28, 1.1)
	local embers = FxVfx.emitter(
		part(
			folder,
			{ Name = "Embers", Size = V(90, 2, 50), CFrame = world * CFrame.new(0, LAVA_Y + 2, 16), Transparency = 1 }
		),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(GOLD, EMBER),
			Size = NumberSequence.new({ K(0, 0.7, 0.3), K(1, 0) }),
			Lifetime = NumberRange.new(2, 5),
			Speed = NumberRange.new(3, 9),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(24, 24),
			Brightness = 4,
			Rate = FxVfx.count(26),
			Enabled = true,
		}
	)
	embers:Emit(FxVfx.count(40))
	local heat = heatOf(folder, st)

	-- ずっと動き続けるもの：溶岩の流れ・星空・残っている火花の輪・箱に重ねた熱
	local flow, clock = 1, 0
	local dim = 1 -- 空と溶岩の明るさ（ためで落とす）
	local hot = 0
	local rings: { { draw: Ring, y: number, r: number, t: number, fade: number? } } = {}
	local function light()
		for _, sea in seas do
			sea.heat(dim)
		end
		far.Color = Color3.fromRGB(10, 3, 2):Lerp(LAVA_FAR, dim)
		shade.Transparency = if dim >= 0.995 then 1 else 0.06 + 0.94 * dim
		for _, l in hazes do
			l.ImageTransparency = 0.6 + 0.37 * (1 - dim)
		end
		for i, g in glows do
			g.Brightness = (if i <= 2 then 2.4 else 3) * (0.1 + 0.9 * dim)
		end
	end
	local conn = RunService.RenderStepped:Connect(function(dt)
		clock += dt * flow
		for _, sea in seas do
			sea.flow(clock)
		end
		dome.CFrame = world * CFrame.Angles(0, 0.35 + clock * 0.006, 0)
		heat.follow()
		heat.set(hot)
		for i, r in rings do
			r.t += dt * flow
			local grow = snap(r.t / 0.3) * r.r + 0.35 * r.t
			local alpha = if r.fade then smooth((r.t - r.fade) / 0.7) else 0.28 + 0.12 * math.sin(r.t * 3)
			r.draw(
				world
					* CFrame.new(0, r.y + 0.12 * math.sin(r.t * 1.7 + i), 0)
					* CFrame.Angles(
						math.rad(3 * math.sin(r.t * 1.1 + i)),
						r.t * 0.35,
						math.rad(2.5 * math.cos(r.t * 0.9 + i))
					),
				grow,
				math.clamp(alpha, 0, 1)
			)
		end
	end)
	run.onEnd(function()
		conn:Disconnect()
	end)
	run.loop("fx_forge_lava")

	-- 湯気を抜けて、箱が金床へ落ちる
	st.glow.Brightness = 0
	tools.setChest(st, CFrame.new(0, 46, 0), 0)
	FxCamera.cut(look(world, V(-9, 17, -46), V(0, 13, 0)), 58)
	p.wait(0.12)
	run.veil.recede(0.5 / run.speed(), 0.6)
	steam(folder, world * CFrame.new(0, 14, -26), 9, 16, 9, 1.6, Color3.fromRGB(150, 90, 66))
	local FALL = 0.72
	local landed = false
	local ok = run.play(1.95, function(_, t)
		local y, tilt = 0, 0
		if t < FALL then
			y = 46 * (1 - (t / FALL) ^ 2)
			tilt = 16 * (1 - t / FALL)
		else
			local s = t - FALL
			y = 0.9 * math.abs(math.sin(s * 9)) * math.exp(-5 * s)
			tilt = 5 * math.sin(s * 20) * math.exp(-6 * s)
			if not landed then
				landed = true
				p.sfx("fx_forge_hammer_4")
				p.impact(0.6, EMBER)
				FxCamera.shake(0.45 * run.calm)
				steam(folder, world * CFrame.new(0, 0.4, 0), 8, 3.4, 12, 1, Color3.fromRGB(170, 140, 124))
				sparks(folder, world * CFrame.new(0, 0.3, 0), 34, 26, 70, 0.8, 0.6)
			end
		end
		tools.setChest(
			st,
			CFrame.new(0, y, 0) * CFrame.Angles(math.rad(tilt * 0.6), math.rad(tilt * 1.5), math.rad(tilt)),
			0
		)
		local u = smooth(t / 1.95)
		FxCamera.cut(look(world, V(-9 + 5 * u, 17 - 13.5 * u, -46 + 13 * u), V(0, 13 - 9 * u, 0)), 58 - 4 * u)
	end)
	if not ok then
		return false
	end

	-- 星が集まって槌になる
	local maul = hammer(folder)
	-- 柄の先（手もと）を軸に振る。a は柄が上がる角度：打つ瞬間は STRIKE、振り上げは負
	local STRIKE = 13
	local HEAD = V(0, CHEST_H + 5.35 * BIG, 0.4)
	local REACH = 18 * BIG
	local function dir(a: number): Vector3
		return V(-math.cos(math.rad(a)), math.sin(math.rad(a)), 0)
	end
	local grip = HEAD + dir(STRIKE) * REACH
	local function swing(a: number, lift: number)
		local at = grip - dir(a) * REACH + V(0, lift, 0)
		maul.pose(
			world * CFrame.new(at) * CFrame.Angles(0, math.pi + math.rad(9), 0) * CFrame.Angles(0, 0, math.rad(a))
		)
	end
	local UP = -46
	swing(UP, 0)
	maul.form(0)
	local gather = FxVfx.emitter(
		part(folder, {
			Name = "Gather",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 76,
			CFrame = world * CFrame.new(-6, 25, 4),
			Transparency = 1,
		}),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
			Color = ColorSequence.new(WHITE, STAR),
			Size = NumberSequence.new({ K(0, 0), K(0.3, 1.7, 0.6), K(1, 0.3) }),
			Lifetime = NumberRange.new(0.75, 1),
			Speed = NumberRange.new(34, 40),
			Brightness = 4,
			Rate = FxVfx.count(170),
			Enabled = true,
		}
	)
	p.sfx("fx_sky_star")
	ok = run.play(1.5, function(u, t)
		maul.form(smooth((t - 0.35) / 1.1))
		swing(UP + 7 * (1 - smooth(u)), 1.2 * math.sin(u * math.pi))
		if t > 0.95 then
			gather.Enabled = false
		end
		local k = smooth(u)
		FxCamera.cut(look(world, V(-4 + 6 * k, 3.5 - 2.4 * k, -33 - 9 * k), V(-2 * k, 4 + 8.5 * k, 0)), 54 + 6 * k)
	end)
	if not ok then
		return false
	end

	-- 一打。箱は押しつぶれて（沈んで跳ね）戻る。火花の輪が1つ、宙に残る
	local function strike(n: number, back: number): boolean
		local WIND, HIT = 0.34, 0.15
		local hit = false
		local before = hot
		return run.play(1.18, function(_, t)
			if t < WIND then
				swing(UP - 9 * smooth(t / WIND), 0)
			elseif t < WIND + HIT then
				local k = ((t - WIND) / HIT) ^ 2
				swing(UP - 9 + (STRIKE - UP + 9) * k, 0)
			else
				local s = t - WIND - HIT
				if not hit then
					hit = true
					p.sfx(if n == 1 then "fx_forge_hammer" else "fx_forge_hammer_2")
					p.impact(0.45 + 0.15 * n, EMBER)
					FxCamera.shake((0.28 + 0.16 * n) * run.calm)
					sparks(folder, world * CFrame.new(0, CHEST_H * 0.8, -1), 90 + 50 * n, 44, 82, 1.1, 1)
					FxVfx.hitSparks(folder, world * CFrame.new(0, CHEST_H, -1.5), GOLD, 36, 60)
					table.insert(rings, {
						draw = sparkRing(folder, Color3.fromRGB(255, 138, 48), 3.2),
						y = 0.9 + 1.7 * (n - 1),
						r = 12.5 + 4 * (n - 1),
						t = 0,
					})
					st.glow.Color = EMBER
				end
				-- 当たって一瞬止まり、ゆっくり振り上げる
				swing(STRIKE + (UP - STRIKE) * smooth((s - 0.09) / 0.56), 0)
				hot = before + (0.42 * n - before) * smooth(s / 0.12)
				st.glow.Brightness = 1.6 * n * hot
				local squash = math.exp(-9 * s) * math.cos(s * 26)
				tools.setChest(
					st,
					CFrame.new(
						0,
						-0.24 * squash + (0.7 + 0.3 * n) * math.max(0, math.sin((s - 0.05) * 7)) * math.exp(-4 * s),
						0
					)
						* CFrame.Angles(math.rad(2 * squash), 0, math.rad(4 * math.sin(s * 22) * math.exp(-5 * s))),
					if n == 2 then 5 * smooth(s / 0.3) else 0
				)
			end
			local k = smooth(t / 1.18)
			FxCamera.cut(
				look(
					world,
					V(
						2 - back * k,
						1.1 + 0.6 * back * k,
						-42 + 14 * math.exp(-((t - 0.6) / (if t < 0.6 then 0.13 else 0.3)) ^ 2) - 1.5 * back * k
					),
					V(-2 + k, 12.5 - 5.5 * math.exp(-((t - 0.6) / (if t < 0.6 then 0.13 else 0.3)) ^ 2), 0)
				),
				60
			)
		end)
	end
	if not strike(1, 2) or not strike(2, 4) then
		return false
	end

	-- ため：空の星がすべて槌に吸われ、空も溶岩も暗く沈む
	local suck = FxVfx.emitter(
		part(folder, {
			Name = "Suck",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 170,
			CFrame = world * CFrame.new(-8, 30, 10),
			Transparency = 1,
		}),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
			Color = ColorSequence.new(WHITE, STAR),
			Size = NumberSequence.new({ K(0, 0), K(0.2, 2.6, 1), K(1, 0.4) }),
			Lifetime = NumberRange.new(0.6, 0.85),
			Speed = NumberRange.new(96, 112),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new({ K(0, 0), K(1, -1.6) }),
			Brightness = 4,
			Rate = FxVfx.count(230),
			Enabled = true,
		}
	)
	p.loop("fx_rumble")
	local base = hot
	local CHARGE = 1.15
	ok = run.play(CHARGE, function(u, t)
		if t > 0.62 then
			suck.Enabled = false
		end
		dim = 1 - smooth(t / 0.95)
		light()
		maul.charge(smooth(u))
		swing(UP - 26 * smooth(u), 3 * smooth(u))
		hot = base * (1 - 0.35 * u)
		key.Brightness = 1.1 * (1 - 0.8 * u)
		tools.setChest(st, CFrame.new(math.sin(t * 60) * 0.04 * u * run.calm, 0, 0), 5 - 2 * u)
		local k = smooth(u)
		FxCamera.cut(
			look(world, V(-2 - 3 * k, 3.5 - 1.7 * k, -45 - 5 * k), V(-1.5 - 2.5 * k, 13.5 + 3 * k, 0)),
			60 + 2 * k
		)
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return false
	end

	-- 静止：火花の輪も、火の粉も止まる
	flow = 0
	embers.TimeScale = 0
	p.wait(0.4)
	if run.over() then
		return false
	end
	flow = 1
	embers.TimeScale = 1

	-- 三打目：振り下ろす → 槌が星に砕け、ふたが弾け、火花が空いっぱいに噴く
	local FROM = UP - 26
	ok = run.play(0.13, function(u)
		swing(FROM + (STRIKE - FROM) * u * u, 3 * (1 - u))
	end)
	if not ok then
		return false
	end
	local milky = galaxy(folder, world)
	local mouth = world * CFrame.new(0, 2.6, 0)
	maul.shatter()
	p.sfx("fx_forge_hammer_3")
	p.sfx("fx_open")
	p.sfx("fx_shockwave")
	p.impact(1, GOLD)
	FxVfx.impactFrame()
	FxCamera.shake(1.1 * run.calm)
	local heart, heartPart = lampAt(folder, mouth, GOLD, 48, 9)
	run.change(heart, 1.4, { Brightness = 1.1 })
	for _, r in rings do
		r.fade = r.t + 0.05
		r.r *= 2.6
	end
	table.insert(rings, { draw = sparkRing(folder, GOLD, 4), y = 0.6, r = 34, t = 0, fade = 0.35 })
	FxVfx.shockwave(folder, world * CFrame.new(0, LAVA_Y + 0.6, 0), Color3.fromRGB(255, 96, 24), 190, 1.3)
	FxVfx.burst(folder, mouth, GOLD, 90, 70, 1.2)
	sparks(folder, mouth, 260, 105, 62, 2.1, 1.7)
	-- まわりの溶岩からも火柱が上がる
	for i, at in { V(-27, 0, 12), V(27, 0, 10), V(-48, 0, 58), V(52, 0, 66), V(0, 0, 70) } do
		task.delay(0.06 + 0.07 * i, function()
			if folder.Parent then
				sparks(
					folder,
					world * CFrame.new(at + V(0, LAVA_Y, 0)),
					70,
					82 + at.Z * 0.3,
					14,
					1.9,
					2.2 + at.Z * 0.02
				)
			end
		end)
	end
	local _, bang = FxVfx.glow(folder, heartPart, "orb", Color3.fromRGB(255, 150, 60), 70, { alpha = 0.15 })
	if bang then
		run.change(bang, 0.9, { ImageTransparency = 1 })
	end
	local fountain = sparks(folder, mouth, 60, 92, 34, 1.9, 1.5)
	local spout = fountain.Parent :: BasePart
	fountain.Rate = FxVfx.count(150)
	fountain.Enabled = true
	st.glow.Color = GOLD
	st.glow.Brightness = 4
	hot = 0.8
	local stopRays = tools.lidRays(st, folder, GOLD, 9, 16, false)
	dim = 0.9
	key.Brightness = 1.1

	-- 箱が跳ね上がって宙で回り、まいた火花が空に着いて天の川になる
	local AIR = 2.75
	local turns = if Motion.reduced() then 1 else 2
	local JUMP = 14
	ok = run.play(AIR, function(_, t)
		-- 勢いよく上がり、頂で漂い、最後は重く落ちる
		local y = if t < 2.1
			then JUMP * (1 - math.exp(-4.2 * t)) + 0.9 * math.sin(t * 1.6)
			else (JUMP + 0.9 * math.sin(2.1 * 1.6)) * (1 - ((t - 2.1) / (AIR - 2.1)) ^ 2)
		local spin = 360 * turns * smooth(t / 2.2)
		local air = smooth(t / 0.3) * (1 - smooth((t - 2) / 0.5))
		local at = CFrame.new(0, y, 0)
			* CFrame.new(0, 1.6, 0)
			* CFrame.Angles(
				math.rad(-16 * air + 7 * math.sin(t * 3.1) * air),
				math.rad(spin),
				math.rad(13 * math.sin(t * 2.6) * air)
			)
			* CFrame.new(0, -1.6, 0)
		tools.setChest(st, at, 112 * snap(t / 0.15) + 14 * math.sin(t * 25) * math.exp(-4 * t))
		spout.CFrame = st.root * CFrame.new(0, 2.6, 0)
		heartPart.CFrame = st.root * CFrame.new(0, 4, -2)
		if t > 0.95 then
			fountain.Enabled = false
		end
		hot = 0.8 * (1 - smooth((t - 0.15) / 1.2)) -- 焼けた色が冷めて、元の木と鉄に戻る
		dim = 0.12 + 0.88 * math.max(math.exp(-2.6 * t), smooth((t - 0.45) / 1.2)) -- 一打で照り、いったん沈んで、天の川とともに戻る
		light()
		milky(smooth((t - 0.4) / 1.5))
		local back = 1 - (1 - math.min(1, t / 0.4)) ^ 3
		local home = smooth((t - 2) / 0.72)
		local eye = V(-5, 1.8, -50):Lerp(V(-6, 0.5, -34), back):Lerp(V(-3.4, 4.2, -15), home)
		local aim = V(-4, 16.5, 0):Lerp(V(0, 13.5, 0), back):Lerp(V(0, 4.4, 0), home)
		FxCamera.cut(look(world, eye, aim), 62 + 4 * back * (1 - home) - 8 * home)
	end)
	stopRays()
	if not ok then
		return false
	end

	-- ズンと落ちる。その勢いで、赤く焼けたカードが飛び出す
	hot = 0
	tools.setChest(st, CFrame.new(), 112)
	st.shots = SHOTS
	p.sfx("fx_forge_hammer_4")
	p.impact(0.8, EMBER)
	FxCamera.shake(0.6 * run.calm)
	sparks(folder, world * CFrame.new(0, 0.4, 0), 70, 34, 80, 1, 0.8)
	steam(folder, world * CFrame.new(0, 0.3, 0), 8, 3, 13, 0.9, Color3.fromRGB(170, 140, 124))
	table.insert(rings, { draw = sparkRing(folder, EMBER, 3), y = 0.4, r = 15, t = 0, fade = 0.3 })
	run.change(st.glow, 0.5, { Brightness = 1 })
	run.change(heart, 0.6, { Brightness = 0.8 })
	return true
end

-- 9. 品：赤く焼けたまま飛び出し、水をかけたように蒸気が立って冷める
local function quench(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st, folder = p.st, run.folder
	local hot = 1
	local halo: ImageLabel? = nil
	local strokes: { [UIStroke]: Color3 } = {}
	-- カードの伏せた面を、彫りが見えたまま赤く焼けた色で光らせる
	local function tint(k: number)
		local card: BasePart? = st.card
		if card == nil then
			return
		end
		for _, d in card:GetDescendants() do
			if d:IsA("SurfaceGui") then
				d.Brightness = 1.3 + 4.2 * k
			elseif d:IsA("ImageLabel") and d.Name ~= "Pic" and d.Name ~= "Frame" then
				d.ImageColor3 = WHITE:Lerp(Color3.fromRGB(255, 74, 14), k)
			end
		end
		for _, d in card:GetDescendants() do
			if d:IsA("UIStroke") then
				strokes[d] = strokes[d] or d.Color
				d.Color = strokes[d]:Lerp(Color3.fromRGB(255, 88, 16), k)
			end
		end
		if halo == nil and k > 0 then
			local _, label = FxVfx.glow(folder, card, "orb", Color3.fromRGB(255, 84, 20), 11, { alpha = 1 })
			halo = label
		end
		if halo then
			halo.ImageTransparency = 1 - 0.6 * k
		end
	end
	local conn = RunService.RenderStepped:Connect(function()
		tint(hot)
	end)
	run.onEnd(function()
		conn:Disconnect()
	end)
	tools.popCard(p)
	if run.over() then
		return false
	end
	p.wait(0.15)
	p.sfx("fx_forge_quench")
	local at = world * CFrame.new(0, 4.6, -1.6)
	steam(folder, at, 3, 9, 3, 1.3, STEAM)
	steam(folder, at * CFrame.new(0, -1, 0), 16, 3.6, 13, 1, STEAM)
	local ok = run.play(0.75, function(u)
		hot = 1 - smooth(u / 0.55)
	end)
	conn:Disconnect()
	tint(0)
	return ok
end

-- 部屋に少しだけ残る火花。机で2回跳ねて消える
local function souvenir(st: any, room: CFrame)
	for i = 1, 2 do
		local s = if i == 1 then -1 else 1
		local dot = part(st.folder, { Name = "LastSpark", Size = Vector3.one * 0.2, Transparency = 1 })
		local e = FxVfx.emitter(dot, "sparkle", {
			Color = ColorSequence.new(GOLD, EMBER),
			Size = NumberSequence.new({ K(0, 0.8), K(1, 0) }),
			Lifetime = NumberRange.new(0.2, 0.3),
			Speed = NumberRange.new(0, 0.4),
			Brightness = 4,
			Rate = 40,
			Enabled = true,
		})
		task.spawn(function()
			local t, y, v = 0, 5 + i, 1
			while t < 1.6 and dot.Parent do
				local dt = RunService.Heartbeat:Wait()
				t += dt
				v -= 30 * dt
				y += v * dt
				if y < 0.1 then
					y = 0.1
					v = -v * 0.55
				end
				dot.CFrame = room * CFrame.new(s * (2.4 + 1.6 * t), y, -3.4)
			end
			e.Enabled = false
			task.wait(0.4)
			dot:Destroy()
		end)
	end
end

function Starforge.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "Starforge")
	Kit.await(MESHES, 3)
	Kit.awaitImages(Starforge.images(), 2.5)
	if run.bail() then
		return
	end
	if not collapse(p, tools, run) then
		run.bail()
		return
	end
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(FORGE)
	st.glow.Brightness = 0
	st.spot.Brightness = 0
	local world = CFrame.new(CENTER)
	tools.moveStage(st, world)
	-- ふだんの画面と同じ空気に：画面の端の落ち込みと、遠くの軽いぼけを残す（戻すのは FxWorld・FxLighting）
	local pg = (Players.LocalPlayer :: Player):FindFirstChildOfClass("PlayerGui")
	local edges = if pg then pg:FindFirstChild("MapVignette") else nil
	if edges and edges:IsA("ScreenGui") then
		edges.Enabled = true
	end
	local focus = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if focus then
		focus.Enabled = true
		local far = focus.FarIntensity
		focus.FarIntensity = far * 0.3 -- 星と岩山の形が残るくらいのぼけにする
		run.onEnd(function()
			focus.FarIntensity = far
		end)
	end
	if not forge(p, tools, run, world) then
		run.bail()
		return
	end
	if not quench(p, tools, run, world) then
		run.bail()
		return
	end
	tools.climb(p)
	if run.bail() then
		return
	end
	p.wait(0.5)
	if run.bail() then
		return
	end
	-- もう一度湯気が流れて、部屋へ戻る
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		sheet.BackgroundColor3 = STEAM
	end
	p.sfx("fx_forge_quench")
	steam(run.folder, world * CFrame.new(0, 1, -5), 10, 6, 10, 1, STEAM)
	p.wait(0.2)
	local room = run.room
	run.home()
	if p.ctx.alive() then
		souvenir(st, room)
	end
end

return Starforge
