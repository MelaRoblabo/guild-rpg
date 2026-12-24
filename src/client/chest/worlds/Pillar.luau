--!strict
-- 最大の開封演出「天を貫く光の柱」：部屋がゆれて箱が浮く → 光の柱が箱を包み、中が無重力になる →
--   箱が柱の中をふわりと昇る → 雲を抜けて青空へ → 柱が消えて静かになる →
--   ふたのすき間から「夜」がこぼれる → 止まる → ふたが弾け、夜の輪が青空をのみこみ、七色の柱が天と地を貫く →
--   箱が柱を軸に回りながら降りてくる → ぴたりと止まって品が飛び出す → 部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/03_pillar_*。
--   - 主役の形は「まっすぐな柱と、広がる輪」。
--   - 夜は、内側の面だけ見える球（night_dome）を箱からふくらませた物。広がりきると、そのまま夜空になる。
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

local Pillar = {}

local CENTER = V(6000, 1200, 6000) -- 空の真ん中（地図から十分に離す）
local CLOUD_Y = -19 -- 雲海の高さ
local HOVER = 13 -- 山場で箱が浮いている高さ（最後は 0 へ降りる）
local CORE = V(0, 1.6, 0) -- 箱の芯（箱の底から）
local BEHIND = V(0, 0, 5) -- 七色の柱は、箱とふたのすぐ後ろに立てる（前に出ると箱が隠れる）

local PEARL = Color3.fromRGB(246, 248, 255)
local SKYBLUE = Color3.fromRGB(176, 214, 255)
local LILAC = Color3.fromRGB(176, 160, 255)
local NIGHT = Color3.fromRGB(16, 24, 66)
local WHITE = Color3.new(1, 1, 1)
-- 雲の色：近い所と、かすんだ地平の近く。夜は暗く、柱のまわりだけ光を受ける
local DAY_NEAR = Color3.fromRGB(255, 251, 245)
local DAY_FAR = Color3.fromRGB(206, 221, 238)
local NIGHT_NEAR = Color3.fromRGB(30, 34, 62)
local NIGHT_FAR = Color3.fromRGB(66, 76, 122)
local NIGHT_LIT = Color3.fromRGB(196, 190, 226)
local FLOOR_DAY = Color3.fromRGB(222, 230, 242)
local FLOOR_NIGHT = Color3.fromRGB(24, 28, 54)

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5.2, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 5, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

local DAY: FxWorld.Env = {
	lighting = {
		GlobalShadows = true, -- 夜の球が出るときに切る（箱の影が球に写らないように）
		ClockTime = 10.4,
		GeographicLatitude = -35,
		Brightness = 3,
		Ambient = Color3.fromRGB(92, 106, 134),
		OutdoorAmbient = Color3.fromRGB(112, 130, 164),
		ColorShift_Top = Color3.fromRGB(48, 32, 8),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.8,
	},
	atmosphere = {
		Density = 0.3,
		Offset = 0,
		Haze = 1.9,
		Glare = 0.2,
		Color = Color3.fromRGB(192, 208, 242),
		Decay = Color3.fromRGB(116, 142, 222),
	},
	grade = { Brightness = -0.01, Saturation = -0.05, Contrast = 0.13, TintColor = Color3.fromRGB(252, 247, 255) },
	bloom = { Intensity = 0.6, Size = 40, Threshold = 1.5 },
	rays = { Intensity = 0 },
	exposure = 0,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
	wind = V(6, 0, 2),
}

-- 夜へ移るときに、少しずつ変える値
local NIGHT_LIGHT = {
	Brightness = 0.7,
	Ambient = Color3.fromRGB(74, 80, 128),
	OutdoorAmbient = Color3.fromRGB(80, 88, 146),
	ColorShift_Top = Color3.fromRGB(0, 0, 0),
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

-- 白い光の柱（柔らかい帯を3枚重ねる）。width(k) で太さ、span(上, 下) で長さを変える
type Column = { width: (k: number) -> (), span: (from: number, to: number) -> (), holder: Part }
local function column(parent: Instance, at: CFrame, layers: { { [string]: any } }): Column
	local holder = part(parent, { Name = "Column", Size = Vector3.one, CFrame = at, Transparency = 1 })
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = holder
	a1.Parent = holder
	local beams: { Beam } = {}
	for i, l in layers do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 1
		b.LightInfluence = 0
		b.LightEmission = l.emit
		b.Brightness = l.bright
		b.Texture = Art.fx("lightband") or Art.fx("beam") or ""
		b.TextureMode = Enum.TextureMode.Static
		b.TextureLength = 80
		b.TextureSpeed = l.speed
		b.ZOffset = l.z or -i
		b.Color = ColorSequence.new(l.color)
		b.Transparency = NumberSequence.new(l.alpha)
		b.Width0 = 0
		b.Width1 = 0
		b.Parent = holder
		beams[i] = b
	end
	return {
		holder = holder,
		width = function(k: number)
			for i, b in beams do
				b.Width0 = layers[i].w * k
				b.Width1 = layers[i].w * k * (layers[i].top or 1)
				b.Enabled = k > 0.001
			end
		end,
		span = function(from: number, to: number)
			a0.Position = V(0, from, 0)
			a1.Position = V(0, to, 0)
		end,
	}
end

-- 箱を包む柱：明るい所は箱の後ろ、箱の前には薄い幕だけ（中に浮いている物が見えるように）
local WHITE_LAYERS = {
	{ w = 30, top = 1.1, bright = 1, emit = 0.35, color = SKYBLUE, alpha = 0.74, speed = 0.5, z = -5 },
	{ w = 17, top = 1.05, bright = 1.3, emit = 0.6, color = PEARL, alpha = 0.56, speed = 0.8, z = -4 },
	{ w = 9, bright = 1.5, emit = 0.9, color = WHITE, alpha = 0.62, speed = 1.2, z = -3 },
	{ w = 13, bright = 1.1, emit = 0.8, color = PEARL, alpha = 0.8, speed = 0.6, z = 4 },
}

-- 柱の中に浮く石つぶと光の粒。pose で、箱といっしょにゆっくり昇らせる
type Drift = { pose: (y: number, t: number, k: number) -> (), stop: () -> () }
local function drift(parent: Instance, at: CFrame, n: number): Drift
	local rng = Random.new(8)
	local bits = {}
	for i = 1, if Motion.reduced() then n // 2 else n do
		local d = rng:NextNumber(0.14, 0.42)
		bits[i] = {
			part = part(parent, {
				Name = "Pebble",
				Shape = if i % 2 == 0 then Enum.PartType.Wedge else Enum.PartType.CornerWedge,
				Size = V(d, d * rng:NextNumber(0.6, 1), d * rng:NextNumber(0.8, 1.4)),
				Color = Color3.fromRGB(150, 142, 134):Lerp(Color3.fromRGB(96, 88, 82), rng:NextNumber()),
				Material = Enum.Material.Slate,
			}),
			a = i * 2.4,
			r = rng:NextNumber(3.4, 5.6),
			y = rng:NextNumber(-5.5, 6),
			lag = rng:NextNumber(0.7, 1.25),
			spin = rng:NextNumber(-1.6, 1.6),
		}
	end
	local mist = part(parent, { Name = "Motes", Size = V(9, 14, 7), CFrame = at, Transparency = 1 })
	local motes = FxVfx.emitter(mist, "sparkle", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(WHITE, SKYBLUE),
		Size = NumberSequence.new({ K(0, 0), K(0.3, 0.5), K(1, 0) }),
		Transparency = FxVfx.fade(),
		Lifetime = NumberRange.new(1, 2.2),
		Speed = NumberRange.new(1, 3.5),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(16, 16),
		Brightness = 2,
		Rate = FxVfx.count(36),
		Enabled = true,
	})
	return {
		pose = function(y, t, k) -- k：床から浮き上がった度合い（0〜1）
			mist.CFrame = at * CFrame.new(0, y + 2, 0)
			for _, b in bits do
				local a = b.a + t * 0.35 * b.spin
				b.part.CFrame = at
					* CFrame.new(
						math.cos(a) * b.r,
						0.15 + (y * b.lag + b.y + 0.3 * math.sin(t * 1.5 + b.a)) * k,
						math.sin(a) * b.r
					)
					* CFrame.Angles(t * b.spin, t * b.spin * 1.3 + b.a, b.a)
			end
		end,
		stop = function()
			motes.Enabled = false
			for _, b in bits do
				b.part:Destroy()
			end
		end,
	}
end

-- 七色の柱。絵は横に流れる帯なので、板を横倒しにして貼る（板の X が上を向く）。毎フレーム pose で、軸を保ったままカメラを向ける
type Rainbow = { pose: (center: Vector3, half: number, width: number, alpha: number, clock: number) -> () }
local RAIL = 400 -- 板の長さ
local PX = 8 -- 1スタッドあたりの点
local function rainbow(parent: Instance): Rainbow
	local board = part(parent, { Name = "Rainbow", Size = V(RAIL, 6, 0.05), Transparency = 1 })
	local gui = Instance.new("SurfaceGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(RAIL * PX, 100)
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.MaxDistance = 0
	gui.Parent = board
	local clip = Instance.new("Frame")
	clip.AutoLocalize = false
	clip.AnchorPoint = Vector2.new(0.5, 0.5)
	clip.Position = UDim2.fromScale(0.5, 0.5)
	clip.Size = UDim2.fromScale(0, 1)
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.Parent = gui
	local tile = 512
	local flow = Instance.new("ImageLabel")
	flow.AutoLocalize = false
	flow.BackgroundTransparency = 1
	flow.Image = Art.fx("rainbow_pillar") or ""
	flow.ScaleType = Enum.ScaleType.Tile
	flow.TileSize = UDim2.new(0, tile, 1, 0)
	flow.AnchorPoint = Vector2.new(0.5, 0)
	flow.Size = UDim2.new(0, RAIL * PX + tile * 2, 1, 0)
	flow.Parent = clip
	return {
		pose = function(center, half, width, alpha, clock)
			local camera = workspace.CurrentCamera
			if camera == nil then
				return
			end
			local to = (camera.CFrame.Position - center) * V(1, 0, 1)
			if to.Magnitude < 0.1 then
				return
			end
			-- 前（-Z）をカメラへ、X を真上へ
			local z = -to.Unit
			board.CFrame = CFrame.fromMatrix(center, V(0, 1, 0), z:Cross(V(0, 1, 0)), z)
			board.Size = V(RAIL, math.max(0.05, width), 0.05)
			clip.Size = UDim2.fromScale(math.clamp(half * 2 / RAIL, 0, 1), 1)
			flow.Position = UDim2.new(0.5, (clock * 1100) % tile - tile / 2, 0, 0)
			flow.ImageTransparency = alpha
		end,
	}
end

-- 七色の輪。upright：いつもカメラを向く ／ flat：水平に寝かせる
local BAND = 0.8 -- 輪の太さの真ん中は、絵の半分のこの割合の所にある
local function flatRing(parent: Instance): (cf: CFrame, radius: number, alpha: number) -> ()
	local p = part(parent, { Name = "FlatRing", Size = V(1, 0.05, 1), Transparency = 1 })
	local faces = {}
	for i, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local gui = Instance.new("SurfaceGui")
		gui.AutoLocalize = false
		gui.Face = face
		gui.CanvasSize = Vector2.new(512, 512)
		gui.LightInfluence = 0
		gui.Brightness = 2
		gui.MaxDistance = 0
		gui.Parent = p
		local image = Instance.new("ImageLabel")
		image.AutoLocalize = false
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = Art.fx("rainbow_ring") or ""
		image.ImageTransparency = 1
		image.Parent = gui
		faces[i] = image
	end
	return function(cf, radius, alpha)
		local d = math.max(0.1, radius * 2 / BAND)
		p.Size = V(d, 0.05, d)
		p.CFrame = cf
		for _, f in faces do
			f.ImageTransparency = alpha
		end
	end
end

-- 夜の球と、そのふちの七色の輪
type Dome = { pose: (center: Vector3, radius: number, turn: number, tilt: number?) -> (), ring: (alpha: number) -> () }
local function dome(parent: Instance): Dome
	local ball = Kit.piece(parent, "night_dome", Enum.PartType.Ball, {
		Name = "NightDome",
		Size = Vector3.one,
		Color = Color3.fromRGB(178, 164, 142),
		Material = Enum.Material.Neon,
		LocalTransparencyModifier = if Kit.has("night_dome") then 0 else 1,
	})
	local edge =
		Kit.sprite(parent, Art.fx("rainbow_ring") or "", Vector3.zero, Vector2.one, Rect.new(0, 0, 0, 0), WHITE, false)
	local gui = edge:FindFirstChildOfClass("BillboardGui") :: BillboardGui
	gui.Brightness = 1.35
	local label = gui:FindFirstChildOfClass("ImageLabel") :: ImageLabel
	return {
		pose = function(center, radius, turn, tilt)
			ball.Size = Vector3.one * math.min(2040, radius * 2)
			-- tilt：天頂を奥へ倒す（外から見ている間、絵のない真下の側を手前＝見えない側へ向ける）
			ball.CFrame = CFrame.new(center) * CFrame.Angles(tilt or 0, 0, 0) * CFrame.Angles(0, turn, 0)
			local camera = workspace.CurrentCamera
			local to = if camera then camera.CFrame.Position - center else Vector3.zAxis
			local d = to.Magnitude
			-- 球のふち（見えている丸の縁）は、球の真ん中よりカメラに近い所にある
			if radius < d * 0.93 then
				gui.Enabled = true
				edge.CFrame = CFrame.new(center + to.Unit * (radius * radius / d + 0.3))
				local size = 2 * radius * math.sqrt(1 - (radius / d) ^ 2) / BAND
				gui.Size = UDim2.fromScale(size, size)
			else
				gui.Enabled = false
			end
		end,
		ring = function(alpha)
			label.ImageTransparency = alpha
		end,
	}
end

-- 雲海。push で外へ押しのけ、shade で夜の色にする
type Cloud = {
	part: BasePart,
	label: ImageLabel,
	pos: Vector3,
	r: number,
	far: number, -- かすみの濃さ（0〜1）
	lit: number?, -- 夜になった秒
	hidden: boolean, -- 夜の球の裏に隠れていたか
	night: number, -- 夜の色の度合い（0〜1）
}
type Sea = {
	clouds: { Cloud },
	floor: Part,
	texture: Texture?,
	push: (edge: number, height: number, hole: number) -> (),
	paint: (c: Cloud, glow: number) -> (), -- 色を塗る。glow は柱の光の強さ
}
local function sea(parent: Instance, world: CFrame): Sea
	local rng = Random.new(5)
	local floor = part(parent, {
		Name = "CloudFloor",
		Size = V(2040, 1, 2040),
		CFrame = world * CFrame.new(0, CLOUD_Y - 13, 0),
		Color = FLOOR_DAY,
		Material = Enum.Material.SmoothPlastic,
	})
	local texture: Texture? = nil
	local image = Art.fx("cloudsea")
	if image then
		local t = Instance.new("Texture")
		t.Texture = image
		t.Face = Enum.NormalId.Top
		t.StudsPerTileU = 210
		t.StudsPerTileV = 210
		t.Parent = floor
		texture = t
	end
	local clouds: { Cloud } = {}
	local sprite = Art.fx("clouds")
	if sprite then
		local many = 120
		for i = 1, many do
			local r = 5 + 430 * (i / many) ^ 1.6
			local a = i * 2.39996 + 0.4
			local w = rng:NextNumber(38, 54) * (1 + r / 150)
			local pos = V(math.cos(a) * r, CLOUD_Y - 7 + w * 0.1 + rng:NextNumber(-1.5, 1.5), math.sin(a) * r)
			if pos.Z < -20 then
				pos -= V(0, math.min(9, -pos.Z * 0.12), 0) -- 手前の雲がカメラにかぶらないように
			end
			local half = if i % 2 == 0 then 0 else 512
			local c = Kit.sprite(
				parent,
				sprite,
				world:PointToWorldSpace(pos),
				Vector2.new(w, w * 0.45),
				Rect.new(0, half, 1024, half + 512),
				WHITE,
				i % 3 == 0
			)
			local label = c:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
			-- 上は日を受け、下は陰る
			local shade = Instance.new("UIGradient")
			shade.Rotation = 90
			shade.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, WHITE),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 242, 248)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 164, 196)),
			})
			shade.Parent = label
			table.insert(clouds, {
				part = c,
				label = label,
				pos = pos,
				r = r,
				far = smooth(r / 340),
				hidden = false,
				night = 0,
			})
		end
	end
	local function paint(c: Cloud, glow: number)
		local day = DAY_NEAR:Lerp(DAY_FAR, c.far)
		local dark = NIGHT_NEAR:Lerp(NIGHT_FAR, c.far):Lerp(NIGHT_LIT, glow * math.exp(-(c.r / 58) ^ 2))
		c.label.ImageColor3 = day:Lerp(dark, c.night)
	end
	for _, c in clouds do
		paint(c, 0)
	end
	local began = os.clock()
	return {
		clouds = clouds,
		floor = floor,
		texture = texture,
		paint = paint,
		-- edge：波の先の半径、height：波の高さ、hole：開いたままの穴の半径
		push = function(edge: number, height: number, hole: number)
			local wind = (os.clock() - began) * 1.1 -- 風でゆっくり流れる
			for _, c in clouds do
				local move = V(wind, 0, 0)
				if c.r < 190 then
					local flat = V(c.pos.X, 0, c.pos.Z)
					local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.xAxis
					local out = math.max(0, hole + c.r * 0.45 - c.r) * math.clamp((edge - c.r) / 14, 0, 1)
					local lift = height * math.exp(-(((c.r + out) - edge) / 17) ^ 2)
					move += dir * out + V(0, lift, 0)
				end
				c.part.Position = world:PointToWorldSpace(c.pos + move)
			end
		end,
	}
end

-- 地平のかすみ：遠くの雲と空の境目をぼかす、横に長いやわらかい光。色と濃さは返した表で変える
local function horizon(parent: Instance, world: CFrame, color: Color3, alpha: number): { ImageLabel }
	local list = {}
	local image = Art.fx("orb")
	if image == nil then
		return list
	end
	for i = 1, 9 do
		local a = math.rad(-64 + i * 128 / 10 + 90) -- カメラの正面の側だけ
		local c = Kit.sprite(
			parent,
			image,
			world:PointToWorldSpace(V(math.cos(a) * 330, CLOUD_Y + 16, math.sin(a) * 330)),
			Vector2.new(330, 92),
			Rect.new(0, 0, 0, 0),
			color,
			false
		)
		local label = c:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
		label.ImageTransparency = alpha
		list[i] = label
	end
	return list
end

-- 手前を流れる薄い霧。奥行きを出す
local function haze(parent: Instance, world: CFrame, color: Color3): ParticleEmitter
	return FxVfx.emitter(
		part(
			parent,
			{ Name = "Haze", Size = V(90, 8, 34), CFrame = world * CFrame.new(-10, CLOUD_Y + 6, -14), Transparency = 1 }
		),
		"smoke",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(color),
			Size = FxVfx.seq(16, 30),
			Transparency = NumberSequence.new({ K(0, 1), K(0.35, 0.86), K(0.65, 0.86), K(1, 1) }),
			Lifetime = NumberRange.new(4, 7),
			Speed = NumberRange.new(2, 5),
			EmissionDirection = Enum.NormalId.Right,
			SpreadAngle = Vector2.new(8, 8),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-5, 5),
			LightEmission = 0,
			Rate = FxVfx.count(7),
			Enabled = true,
		}
	)
end

-- 雲の切れはし
local function wisps(parent: Instance, at: CFrame, color: Color3, n: number, speed: number, size: number)
	local e = FxVfx.emitter(FxVfx.anchor(parent, at), "smoke", {
		Color = ColorSequence.new(color),
		Size = FxVfx.seq(size * 0.5, size * 1.6),
		Transparency = NumberSequence.new({ K(0, 0.35), K(0.5, 0.6), K(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.5),
		Speed = NumberRange.new(speed * 0.4, speed),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 2.2,
		Acceleration = V(0, -14, 0),
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0.2,
	})
	e:Emit(FxVfx.count(n))
end

-- 用意 ----------------------------------------------------------------------

local MESHES = { "night_dome" }

function Pillar.images(): { string }
	local list = {}
	for _, key in
		{
			"pillar_night",
			"rainbow_ring",
			"rainbow_pillar",
			"clouds",
			"cloudsea",
			"lightband",
			"sparkle",
			"smoke",
			"streak",
		}
	do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

-- 板や床に貼る絵
local function scenery(): { string }
	local list = {}
	for _, key in { "clouds", "cloudsea", "rainbow_ring", "rainbow_pillar", "cardback" } do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

local drawn = false
function Pillar.prepareSounds()
	Sfx.prepare({ "fx_sky_rise", "fx_sky_cloud", "fx_sky_star", "fx_sky_night" })
	if not drawn then
		drawn = true
		task.spawn(Kit.draw, MESHES, 6, { Art.fx("lightband") or "" }, scenery())
	end
end

function Pillar.warm(_folder: Instance, _origin: CFrame)
	Pillar.prepareSounds()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Pillar.images())
		end)
		Kit.draw(MESHES, 7, { Art.fx("lightband") or "" }, scenery())
	end)
end

-- 無重力でただよう箱：3つの軸でばらばらにゆっくり回る。t は浮き始めてからの秒
local function floating(t: number, y: number): CFrame
	local k = smooth(t / 0.9) * (if Motion.reduced() then 0.4 else 1)
	return CFrame.new(0.5 * math.sin(t * 1.1) * k, y, 0.3 * math.sin(t * 0.8) * k)
		* CFrame.new(CORE) -- 箱の芯を軸に回す
		* CFrame.Angles(
			math.rad(-15 * math.sin(t * 1.05) * k),
			math.rad(26 * t * k),
			math.rad(13 * math.sin(t * 1.35 + 0.4) * k)
		)
		* CFrame.new(-CORE)
end

-- 1〜2. 部屋：ゆれて浮き、光の柱に包まれて昇る ------------------------------------------

local function erupt(p: any, tools: any, run: Kit.Run): boolean
	local st, room, folder = p.st, run.room, run.folder
	tools.bare(st)
	st.aura.Enabled = false
	local front, frontPart = lampAt(folder, room, PEARL, 16, 0)
	local under = lampAt(folder, room * CFrame.new(0, 0.5, -1), PEARL, 13, 0)
	local base = part(
		folder,
		{ Name = "Base", Size = Vector3.one * 0.2, CFrame = room * CFrame.new(0, 0.2, 0), Transparency = 1 }
	)
	local _, spill = FxVfx.glow(folder, base, "orb", PEARL, 9, { alpha = 1 })
	-- ほこりが輪になって広がる
	local dust = FxVfx.emitter(
		part(folder, {
			Name = "Dust",
			Shape = Enum.PartType.Cylinder,
			Size = V(0.2, 7, 7),
			CFrame = room * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Transparency = 1,
		}),
		"smoke",
		{
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Color = ColorSequence.new(Color3.fromRGB(196, 178, 156)),
			Size = FxVfx.seq(0.8, 3),
			Transparency = NumberSequence.new({ K(0, 1), K(0.2, 0.72), K(1, 1) }),
			Lifetime = NumberRange.new(0.8, 1.4),
			Speed = NumberRange.new(4, 8),
			Drag = 2,
			Rotation = NumberRange.new(0, 360),
			LightEmission = 0.1,
			LightInfluence = 0.5,
			Rate = FxVfx.count(46),
			Enabled = true,
		}
	)
	FxCamera.cut(look(room, V(0.8, 2.4, -11.4), V(0, 1.9, 0)), 48)
	FxCamera.move(look(room, V(0, 1.5, -9.6), V(0, 2.1, 0)), 1.7 / run.speed(), "inOut", 46)
	p.loop("fx_rumble")
	local pops = 0
	local rising = false
	local ok = run.play(1.7, function(u, t)
		local a = (0.3 + 0.7 * u) * run.calm
		local lift = 0.75 * smooth((t - 0.5) / 1.1)
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 57) * 0.05 * a, lift, math.sin(t * 43) * 0.04 * a)
				* CFrame.Angles(math.rad(math.sin(t * 31) * 1.2 * a), 0, math.rad(math.sin(t * 38) * 1.8 * a)),
			0
		)
		FxCamera.shake(0.03 * a)
		under.Brightness = 3.4 * smooth((t - 0.45) / 1.1)
		if spill then
			spill.ImageTransparency = 1 - 0.75 * smooth((t - 0.5) / 1)
		end
		if t > 0.15 + pops * 0.28 then -- 石つぶが跳ねる
			pops += 1
			local s = if pops % 2 == 0 then 1 else -1
			FxVfx.debris(folder, room:PointToWorldSpace(V(s * 4.6, 0.3, -1.2)), Color3.fromRGB(120, 110, 100), 5, 9)
		end
		if not rising and t > 1.25 then
			rising = true
			p.sfx("fx_sky_rise") -- 吸いこむ音から始まる
		end
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return false
	end

	-- 柱：細い光が天井まで通り、ふくらんで箱を包む。中は無重力で、箱も石つぶもふわりと浮く
	dust.Enabled = false
	if spill then
		run.change(spill, 0.4, { ImageTransparency = 1 })
	end
	local white = column(folder, room * CFrame.new(0, -0.1, 0), WHITE_LAYERS)
	local bits = drift(folder, room, 22)
	FxCamera.cut(look(room, V(-1.8, 1.3, -13.5), V(0, 3.4, 0)), 60)
	local broke = false
	ok = run.play(2.35, function(_, t)
		local s = math.max(0, t - 0.32)
		white.span(0, 70 * smooth(t / 0.2))
		white.width(if s <= 0 then 0.03 + 0.03 * t else 0.04 + 1.16 * snap(s / 0.34))
		if not broke and s > 0 then
			broke = true
			p.impact(0.8, PEARL)
			p.sfx("fx_burst")
			FxCamera.shake(0.4 * run.calm)
			FxVfx.shockwave(folder, room * CFrame.new(0, 0.2, 0), PEARL, 24, 0.9)
		end
		-- はじめはゆっくり、だんだん天へ引かれていく
		local y = 0.75 + 0.9 * s + 1.35 * s ^ 2.9
		under.Brightness = 3.4 * (1 - smooth(s / 0.6))
		front.Brightness = 1.7 * smooth(s / 0.4)
		frontPart.CFrame = room * CFrame.new(-2.5, y + 3.5, -8)
		bits.pose(y - 0.75, t, smooth(s / 1.3))
		tools.setChest(st, floating(s, y), 1.5 * smooth(s / 0.8))
		local up = smooth(s / 2)
		FxCamera.cut(
			look(
				room,
				V(-1.8 + 1.2 * up, 1.3 - 0.5 * up, -13.5 + 1.5 * up),
				V(0, 3.2 + (y + 0.5) * (0.35 + 0.65 * up), 0)
			),
			60 + 6 * up
		)
		if t > 2.1 then
			run.veil.fill(0.22)
		end
	end)
	if ok then
		p.wait(0.12)
	end
	return ok and not run.over()
end

-- 3〜9. 雲の上 ----------------------------------------------------------------

local function heavens(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st, folder = p.st, run.folder
	local ocean = sea(folder, world)
	local band = horizon(folder, world, DAY_FAR, 0.35)
	local air = haze(folder, world, WHITE)
	air:Emit(FxVfx.count(14))
	local function at(y: number): Vector3
		return world:PointToWorldSpace(V(0, y, 0) + CORE)
	end
	local fill, fillPart = lampAt(folder, world * CFrame.new(-6, 8, -14), Color3.fromRGB(255, 250, 240), 30, 0.7)

	-- 閉じた雲を柱が割り、開いた穴から、箱が柱の中をふわりと昇ってくる
	local white = column(folder, world * CFrame.new(0, 0, 0), WHITE_LAYERS)
	local bits = drift(folder, world, 26)
	local LOW = CLOUD_Y - 9
	local RISE = 2.9
	tools.setChest(st, CFrame.new(0, LOW, 0), 0)
	bits.pose(LOW, 0, 1)
	FxCamera.cut(look(world, V(-8, -1, -46), V(0, -9, 0)), 60)
	p.wait(0.15) -- 雲の絵が描かれるまで、白のまま待つ
	run.veil.recede(0.45 / run.speed(), 0.45)
	local out = false
	local ok = run.play(RISE, function(_, t)
		local BREAK = 0.4
		local s = math.max(0, t - BREAK)
		local y = LOW + (HOVER - LOW) * smooth(s / (RISE - BREAK)) ^ 0.9
		white.span(-160, if t < BREAK then CLOUD_Y - 6 else CLOUD_Y - 6 + 320 * smooth(s / 0.35))
		white.width(if t < BREAK then 0.25 else 0.25 + 1.4 * snap(s / 0.45))
		if t < BREAK then
			ocean.push(0, 10 * smooth(t / BREAK), 0) -- 雲がもり上がる
		else
			ocean.push(8 + 125 * (1 - math.exp(-1.9 * s)), 15 * math.exp(-1.5 * s), 30 * smooth(s / 0.7))
		end
		if not out and t >= BREAK then
			out = true
			p.sfx("fx_sky_cloud")
			p.sfx("fx_shockwave")
			p.impact(0.8, PEARL)
			FxCamera.shake(0.5 * run.calm)
			for i = 0, 7 do
				local a = i / 8 * math.pi * 2
				wisps(folder, world * CFrame.new(math.cos(a) * 11, CLOUD_Y + 1, math.sin(a) * 11), WHITE, 9, 62, 6)
			end
			FxVfx.shockwave(folder, world * CFrame.new(0, CLOUD_Y + 4, 0), PEARL, 80, 1.2)
		end
		-- 上に着くころ、回転がおさまって正面を向く
		local settle = smooth((s - 1.5) / 1)
		bits.pose(y, t, 1)
		tools.setChest(st, floating(1 + s, y):Lerp(CFrame.new(0, y, 0), settle), 1.5 * (1 - settle))
		fillPart.CFrame = world * CFrame.new(-6, y + 6, -13)
		local up = smooth(s / 2.2)
		FxCamera.cut(
			look(world, V(-8 + 5 * up, -1 + (HOVER - 1) * up, -46 + 17 * up), V(0, -9 + (HOVER + 10.8) * up, 0)),
			60 - 7 * up
		)
	end)
	if not ok then
		return false
	end

	-- ため：柱が細い糸になり、上と下から箱に吸いこまれ、箱だけが青空に残る
	local gap = 0
	local clock = 0
	local function bob(t: number): CFrame
		return CFrame.new(0, HOVER + 0.35 * math.sin(t * 1.9), 0)
			* CFrame.Angles(0, 0, math.rad(1.6 * math.sin(t * 1.4)))
	end
	run.loop("fx_meadow_wind")
	FxCamera.move(look(world, V(-1.6, HOVER - 1.6, -27), V(0, HOVER + 2.4, 0)), 1.3 / run.speed(), "inOut", 52)
	ok = run.play(1.25, function(u, t)
		clock = t
		white.width(1.65 * (1 - smooth(u / 0.4)) + 0.022 * (1 - smooth((u - 0.86) / 0.14)))
		local pull = smooth((u - 0.45) / 0.45) ^ 1.4
		white.span(-160 + (160 + HOVER) * pull, 296 - (294 - HOVER) * pull)
		bits.pose(HOVER, RISE + t, 1 - 0.5 * smooth(u / 0.4))
		ocean.push(150, 0, 30)
		tools.setChest(st, bob(t):Lerp(CFrame.new(0, HOVER, 0), 1 - smooth(t / 0.4)), 0)
	end)
	white.width(0)
	bits.stop()
	if not ok then
		return false
	end

	-- 夜がこぼれる：煙のように垂れる群青と、落ちていく星
	p.sfx("fx_sky_star")
	local lip = part(folder, { Name = "Lip", Size = V(4.9, 0.25, 0.4), CFrame = world, Transparency = 1 })
	local ink = FxVfx.emitter(lip, "smoke", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(Color3.fromRGB(30, 40, 120), Color3.fromRGB(12, 16, 54)),
		Size = NumberSequence.new({ K(0, 0.4), K(0.5, 1.3), K(1, 2.3) }),
		Transparency = NumberSequence.new({ K(0, 0.7), K(0.2, 0.15), K(0.6, 0.5), K(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.5),
		Speed = NumberRange.new(0.8, 2.4),
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(24, 24),
		Acceleration = V(0, -3.6, 0),
		Drag = 0.8,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
		LightEmission = 0,
		Rate = FxVfx.count(64),
		Enabled = true,
	})
	local drops = FxVfx.emitter(lip, "sparkle", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(WHITE, SKYBLUE),
		Size = NumberSequence.new({ K(0, 0), K(0.15, 0.55), K(1, 0) }),
		Lifetime = NumberRange.new(0.9, 1.7),
		Speed = NumberRange.new(1, 3),
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(40, 40),
		Acceleration = V(0, -5, 0),
		ZOffset = 1,
		Brightness = 2,
		Rate = FxVfx.count(26),
		Enabled = true,
	})
	st.glow.Color = Color3.fromRGB(90, 110, 255)
	st.glow.Brightness = 1.4
	run.exposure(1.2, -0.45)
	FxCamera.move(look(world, V(0.6, HOVER + 1.7, -11.6), V(0, HOVER + 1.7, 0)), 1.35 / run.speed(), "inOut", 48)
	local began = clock
	ok = run.play(1.4, function(u, t)
		clock = began + t
		gap = 13 * smooth(t / 0.9) + 2 * u * u * math.abs(math.sin(t * 24)) * run.calm
		tools.setChest(st, bob(clock), gap)
		lip.CFrame = world * bob(clock) * CFrame.new(FxVfx.mouth(st.seam, gap * 0.6, 0) - V(0, 0, 0.1))
	end)
	if not ok then
		return false
	end

	-- 静止：煙も星も止まる
	ink.TimeScale = 0
	drops.TimeScale = 0
	run.change(st.glow, 0.05, { Brightness = 0.4 })
	p.wait(0.42)
	if run.over() then
		return false
	end
	ink.TimeScale = 1
	drops.TimeScale = 1
	ink.Enabled = false
	drops.Enabled = false

	-- 山場：ふたが弾け、夜の輪が青空をのみこむ
	local night = dome(folder)
	local arc = rainbow(folder)
	local core = column(folder, world * CFrame.new(BEHIND + V(0, 0, 0.2)), {
		{ w = 17, bright = 0.9, emit = 0.6, color = LILAC, alpha = 0.62, speed = 1.2, z = 0 },
		{ w = 2.2, bright = 2.4, emit = 1, color = WHITE, alpha = 0.12, speed = 3, z = 0.4 },
	})
	core.span(-180, 200)
	local heart, heartPart = lampAt(folder, CFrame.new(at(HOVER)), PEARL, 34, 5)
	Lighting.GlobalShadows = false
	air:Clear()
	p.sfx("fx_sky_night")
	p.sfx("fx_open")
	p.sfx("fx_shockwave")
	p.impact(1, PEARL)
	FxVfx.impactFrame()
	FxCamera.shake(0.9 * run.calm)
	FxVfx.burst(folder, CFrame.new(at(HOVER)), PEARL, 140, 60, 0.9)
	FxVfx.hitSparks(folder, CFrame.new(at(HOVER)), LILAC, 70, 80)
	st.glow.Color = LILAC
	st.glow.Brightness = 2
	run.change(heart, 1.2, { Brightness = 1.6 })
	local rays: (() -> ())? = tools.lidRays(st, folder, PEARL, 9, 13, false)

	local stars: ParticleEmitter? = nil
	local turned = false
	local base = clock
	-- 夜の球が届いた雲から夜の色へ。球の裏に隠れていた雲は、急に現れないよう、暗がりから霧のように浮かび上がらせる
	local FADE = 1.5
	local function shade(radius: number, t: number, glow: number)
		local camera = workspace.CurrentCamera
		local eye = if camera then world:PointToObjectSpace(camera.CFrame.Position) - V(0, HOVER, 0) else V(0, 0, -40)
		local d = eye.Magnitude
		for _, c in ocean.clouds do
			local rel = c.pos - V(0, HOVER, 0)
			local lit = c.lit
			if lit == nil and radius >= d * 0.92 then
				-- カメラが夜に入った：残りの雲はどれも球の裏。近い順に、間をおいて浮かび上がらせる
				lit = t + math.min(0.7, c.r / 480)
				c.lit = lit
				c.hidden = true
				c.night = 1
			elseif lit == nil and radius > rel.Magnitude - 6 then
				lit = t
				c.lit = t
				c.hidden = rel:Dot(eye / d) < radius * radius / d
				if c.hidden then
					c.night = 1
				end
			end
			if lit then
				if c.hidden then
					c.label.ImageTransparency = 1 - smooth((t - lit) / FADE)
				else
					c.night = if radius >= d * 0.92 then 1 else smooth((t - lit) / 0.3)
				end
			end
			ocean.paint(c, glow)
		end
	end
	-- カメラの所まで夜が来たら、明かりも夜に変える
	local function turnNight()
		turned = true
		-- 雲の床は夜は出さない（平らな面が青緑の帯に見えるため。すき間は暗い雲と夜空で埋まる）
		ocean.floor.Transparency = 1
		for _, label in band do
			label.ImageColor3 = NIGHT_FAR
			label.ImageTransparency = 1
			run.change(label, 2, { ImageTransparency = 0.45 })
		end
		air.Color = ColorSequence.new(NIGHT_FAR)
		for name, value in NIGHT_LIGHT do
			run.change(Lighting, 0.35, { [name] = value })
		end
		local sky = Lighting:FindFirstChildOfClass("Atmosphere")
		if sky then
			run.change(sky, 0.3, { Density = 0, Haze = 0 })
		end
		local grade = Lighting:FindFirstChild("MapGrade")
		if grade then
			run.change(grade, 0.35, { Saturation = -0.2, Contrast = 0.16, TintColor = Color3.fromRGB(250, 248, 255) })
		end
		run.exposure(0.5, -0.1)
		ocean.floor.Color = FLOOR_NIGHT
		if ocean.texture then
			ocean.texture.Color3 = FLOOR_NIGHT
			ocean.texture.Transparency = 1
		end
		run.change(fill, 0.4, { Brightness = 0.5 })
		fill.Color = Color3.fromRGB(206, 214, 255)
		local e = FxVfx.emitter(
			part(
				folder,
				{ Name = "Stars", Size = V(300, 130, 30), CFrame = world * CFrame.new(0, 72, 170), Transparency = 1 }
			),
			"sparkle",
			{
				Shape = Enum.ParticleEmitterShape.Box,
				Color = ColorSequence.new(WHITE, SKYBLUE),
				Size = NumberSequence.new({ K(0, 0), K(0.5, 3.4), K(1, 0) }),
				Lifetime = NumberRange.new(1.4, 3),
				Speed = NumberRange.new(0),
				Rotation = NumberRange.new(0, 45),
				Brightness = 2,
				Rate = FxVfx.count(26),
				Enabled = true,
			}
		)
		e:Emit(FxVfx.count(24))
		stars = e
	end
	local eye0 = V(0.6, HOVER + 1.7, -11.6)
	local WIDE = V(-7, HOVER - 2.6, -43)
	local center = at(HOVER)
	local OPEN = 1.75
	ok = run.play(OPEN, function(_, t)
		clock = base + t
		-- 一気に広がる → 輪を見せる → カメラごとのみこむ
		local radius = 17.5 * (1 - math.exp(-5.5 * t)) + 4 * t + 1200 * math.max(0, t - 0.95) ^ 2.6
		local back = 1 - (1 - math.min(1, t / 0.42)) ^ 3
		local eye = eye0:Lerp(WIDE, back) + V(2.5 * math.max(0, t - 0.4), 0, 0)
		FxCamera.cut(look(world, eye, V(0, HOVER + 1.5, 0)), 48 + 12 * back)
		night.pose(center, radius, 0.9 + t * 0.05, math.rad(66) * (1 - smooth((t - 0.8) / 0.95)))
		shade(radius, t, smooth(t / 0.3))
		if not turned and radius > 40 then
			turnNight()
		end
		ocean.push(10 + 170 * (1 - math.exp(-1.7 * t)), 17 * math.exp(-1.3 * t), 34 + 12 * smooth(t / 0.8))
		local shoot = 1 - math.exp(-9 * t)
		arc.pose(center + BEHIND, 200 * shoot, 6.4 * snap(t / 0.22) - 1.2 * smooth((t - 0.3) / 0.8), 0.26, clock)
		core.width(snap(t / 0.2))
		tools.setChest(
			st,
			CFrame.new(0, HOVER + 1.4 * math.sin(math.min(1, t / 0.5) * math.pi), 0)
				* CFrame.Angles(
					math.rad(-10 * math.exp(-3 * t)),
					math.rad(-18 * math.sin(t * 1.4)),
					math.rad(7 * math.sin(t * 5) * math.exp(-1.2 * t))
				),
			math.min(118, 118 * snap(t / 0.16)) + 12 * math.sin(t * 26) * math.exp(-4 * t)
		)
	end)
	if not ok then
		return false
	end

	-- 夜の中を、柱を軸に立ったまま3回転しながら降りる。七色の輪が後を追う
	p.sfx("fx_sky_star")
	local DOWN = 1.95
	local turns = if Motion.reduced() then 1 else 3
	local hoops = { flatRing(folder), flatRing(folder), flatRing(folder), flatRing(folder) }
	local heights: { number } = { HOVER, HOVER, HOVER, HOVER }
	local rung = 0
	base = clock
	local from = WIDE + V(2.5 * (OPEN - 0.4), 0, 0)
	ok = run.play(DOWN, function(u, t)
		clock = base + t
		local y = HOVER * (1 - smooth(u) ^ 0.9)
		local spin = 360 * turns * (1 - (1 - u) ^ 1.7)
		tools.setChest(st, CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad(spin), 0), 112 + 6 * math.sin(t * 9))
		night.pose(center, 1000, 0.9 + clock * 0.02)
		for i, hoop in hoops do
			heights[i] += (y + 0.2 + (i - 1) * 1.15 - heights[i]) * math.min(1, 0.32 - i * 0.05)
			local tilt = CFrame.Angles(math.rad(9 * math.sin(t * 3 + i * 1.4)), 0, math.rad(8 * math.cos(t * 2.6 + i)))
			hoop(
				world * CFrame.new(0, heights[i], 0) * tilt,
				(5.1 + 0.45 * math.sin(i * 1.9)) * snap((t - 0.08 * i) / 0.4) + 4 * smooth((u - 0.8) / 0.2),
				math.max(1 - smooth((t - 0.08 * i) / 0.25), smooth((u - 0.78) / 0.18))
			)
		end
		if spin / 360 > rung + 0.98 and rung < turns then
			rung += 1
			FxCamera.shake(0.08 * run.calm)
			p.sfx("fx_card_spin")
		end
		heartPart.CFrame = world * CFrame.new(0, y + 4, 1)
		fillPart.CFrame = world * CFrame.new(-5, y + 6, -12)
		arc.pose(world:PointToWorldSpace(BEHIND), 200, 5.8 - 1.2 * u, 0.26 + 0.1 * u, clock)
		core.width(1 - 0.35 * u)
		ocean.push(180, 0, 46)
		shade(5000, OPEN + t, 1)
		local near = smooth(u / 0.92)
		FxCamera.cut(
			look(
				world,
				from:Lerp(SHOTS.lid.pos * V(0, 1, 1), near ^ 0.75),
				V(0, HOVER + 1.5, 0):Lerp(V(0, 3.4, 0), near)
			),
			60 - 8 * near
		)
	end)
	local stopRays = rays
	if stopRays then
		stopRays()
	end
	if not ok then
		return false
	end

	-- ぴたりと止まる。反動でカードが飛び出し、七色の輪が1つ広がる
	tools.setChest(st, CFrame.new(), 118)
	st.shots = SHOTS
	st.glow.Color = PEARL
	run.change(st.glow, 0.4, { Brightness = 0.7 })
	p.impact(0.8, PEARL)
	p.sfx("fx_impact")
	FxCamera.shake(0.5 * run.calm)
	FxVfx.hitSparks(folder, world * CFrame.new(0, 3, 0), PEARL, 50, 46)
	run.change(heart, 0.6, { Brightness = 0.7 })
	local started = os.clock()
	local last = clock
	local conn = RunService.RenderStepped:Connect(function()
		if folder.Parent == nil then
			return
		end
		local t = os.clock() - started
		local c = last + t
		night.pose(center, 1000, 0.9 + c * 0.02)
		-- 品の後ろでは、柱を細く淡くして奥へ下げる
		local calm = smooth(t / 0.7)
		arc.pose(world:PointToWorldSpace(BEHIND + V(0, 0, 3 * calm)), 200, 4.6 + 1.4 * calm, 0.36 + 0.2 * calm, c)
		core.width(0.65 * (1 - calm))
		ocean.push(180, 0, 46)
		shade(5000, OPEN + DOWN + t, 1 - 0.35 * calm)
		hoops[1](world * CFrame.new(0, 3.4, 0), 3 + 34 * (1 - math.exp(-2.6 * t)), smooth((t - 0.35) / 0.8))
		for i = 2, #hoops do
			hoops[i](world * CFrame.new(0, 3, 0), 1, 1)
		end
	end)
	run.onEnd(function()
		conn:Disconnect()
	end)
	if stars then
		stars.Rate = FxVfx.count(16)
	end
	return true
end

-- 部屋に少しだけ残る星。1つずつ消える
local function souvenir(st: any, room: CFrame)
	local e = FxVfx.emitter(
		part(
			st.folder,
			{ Name = "LastStars", Size = V(22, 6, 3), CFrame = room * CFrame.new(0, 9.5, 7), Transparency = 1 }
		),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(WHITE, SKYBLUE),
			Size = NumberSequence.new({ K(0, 0.7), K(0.7, 0.5), K(1, 0) }),
			Lifetime = NumberRange.new(1.2, 5),
			Speed = NumberRange.new(0, 0.15),
			Brightness = 2,
		}
	)
	e:Emit(FxVfx.count(26))
end

function Pillar.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "Pillar")
	Kit.await(MESHES, 3)
	Kit.awaitImages(Pillar.images(), 2.5)
	if run.bail() then
		return
	end
	if not erupt(p, tools, run) then
		run.bail()
		return
	end
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(DAY)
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
	end
	if not heavens(p, tools, run, world) then
		run.bail()
		return
	end

	-- 品（いつもの部品）
	tools.popCard(p)
	if run.bail() then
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
	-- 白ではなく、夜の色で閉じて部屋へ戻る
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		sheet.BackgroundColor3 = NIGHT
	end
	p.sfx("fx_sky_star")
	local room = run.room
	run.home()
	if p.ctx.alive() then
		souvenir(st, room)
	end
end

return Pillar
