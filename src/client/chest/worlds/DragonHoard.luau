--!strict
-- 最大の開封演出「竜の宝」：ろうそくが1本ずつ消える → 闇に金色の目が2つ開く → 竜が息を吸い、炎が画面をおおう →
--   炎が左右に割れて、金貨の山の洞窟 → 竜が頭を下げ、翼を上げて宝箱を見せる → 金の炎を箱が全部飲みこむ → 止まる（竜の目の大写し）→
--   金貨の山が噴き上がって巨大な竜の目になり、ひとみの中で箱が開いて回る → 目がほどけて金貨の雨、箱が落ちて品が飛び出す →
--   竜が目を閉じ、目の光が2本のろうそくになって部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/05_dragon_*。
--   - 主役の形は「金色の竜の目」。竜は攻撃しない。金貨は飾りで、ゴールドは増えない。
--   - 舞台の真ん中（world の原点）は宝箱の底。-Z がカメラの側。
--   - ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Art = require("../../ui/Art")
local Dragon = require("./Dragon")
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

local DragonHoard = {}

local CENTER = V(-6000, 1200, 6000) -- 地図から十分に離す
local GOLD = Color3.fromRGB(255, 196, 92)
local FIRE = Color3.fromRGB(255, 138, 44)
local COIN = Color3.fromRGB(246, 184, 66)
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local BIG = 2.3 -- 竜の大きさ

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5.2, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 5, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

-- 部屋の闇：ろうそくと目の光だけで見せる
local DARK: FxWorld.Env = {
	lighting = {
		GlobalShadows = false,
		ClockTime = 0,
		Brightness = 0,
		Ambient = Color3.fromRGB(8, 6, 6),
		OutdoorAmbient = Color3.fromRGB(8, 6, 6),
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0,
	},
	atmosphere = { Density = 0, Offset = 0, Haze = 0, Glare = 0 },
	grade = { Brightness = 0, Saturation = -0.05, Contrast = 0.12, TintColor = Color3.fromRGB(255, 248, 238) },
	bloom = { Intensity = 0.7, Size = 36, Threshold = 1.4 },
	rays = { Intensity = 0 },
	exposure = 0,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
}
local CAVE: FxWorld.Env = {
	lighting = {
		GlobalShadows = false,
		ClockTime = 9.6,
		GeographicLatitude = -30,
		Brightness = 0.55,
		Ambient = Color3.fromRGB(64, 46, 36),
		OutdoorAmbient = Color3.fromRGB(64, 46, 36),
		ColorShift_Top = Color3.fromRGB(40, 28, 10),
		EnvironmentDiffuseScale = 0.1,
		EnvironmentSpecularScale = 0.35,
	},
	atmosphere = { Density = 0, Offset = 0, Haze = 0, Glare = 0 },
	grade = { Brightness = -0.01, Saturation = -0.06, Contrast = 0.16, TintColor = Color3.fromRGB(255, 247, 236) },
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

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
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

-- 炎（燃え上がって消えるコマ）。size は studs の幅
local function flames(holder: Instance, size: number, life: number, speed: number, spread: number): ParticleEmitter
	return FxVfx.emitter(holder, "fire_burst_4x4", {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Size = NumberSequence.new({ K(0, size * 0.22), K(0.35, size * 0.5, size * 0.1), K(1, size * 0.62) }),
		Transparency = NumberSequence.new({ K(0, 0.4), K(0.08, 0), K(0.8, 0.1), K(1, 1) }),
		Lifetime = NumberRange.new(life * 0.75, life),
		Speed = NumberRange.new(speed * 0.6, speed),
		SpreadAngle = Vector2.new(spread, spread),
		Rotation = NumberRange.new(-40, 40),
		RotSpeed = NumberRange.new(-24, 24),
		LightEmission = 0.15,
		Brightness = 1.35,
	})
end

local function embers(parent: Instance, at: CFrame, size: Vector3, rate: number): ParticleEmitter
	return FxVfx.emitter(part(parent, { Name = "Embers", Size = size, CFrame = at, Transparency = 1 }), "sparkle", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(GOLD, FIRE),
		Size = NumberSequence.new({ K(0, 0.4, 0.2), K(1, 0) }),
		Lifetime = NumberRange.new(1.8, 4),
		Speed = NumberRange.new(2, 6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(26, 26),
		Brightness = 4,
		Rate = FxVfx.count(rate),
		Enabled = true,
	})
end

-- ろうそく：溶けて垂れたろう・芯・炎・光。out で消す（煙が立つ）
type Candle = { light: (k: number) -> (), out: () -> () }
local function candle(parent: Instance, at: CFrame, height: number): Candle
	local wax = Color3.fromRGB(222, 204, 168)
	local rng = Random.new(math.floor(height * 1000))
	local function drum(d: number, h: number, y: number, x: number?, z: number?)
		part(parent, {
			Name = "Candle",
			Shape = Enum.PartType.Cylinder,
			Size = V(h, d, d),
			CFrame = at * CFrame.new(x or 0, y, z or 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = wax,
			Material = Enum.Material.Sandstone,
		})
	end
	drum(1.7, 0.14, 0.07)
	drum(1.25, 0.24, 0.12)
	drum(0.86, height, height / 2)
	for _ = 1, 5 do -- 垂れたろう
		local a, h = rng:NextNumber(0, 6.28), rng:NextNumber(0.3, 0.8) * height
		drum(0.24, h, height - h / 2 - 0.03, math.cos(a) * 0.38, math.sin(a) * 0.38)
	end
	part(parent, {
		Name = "Wick",
		Size = V(0.07, 0.26, 0.07),
		CFrame = at * CFrame.new(0, height + 0.12, 0),
		Color = Color3.fromRGB(20, 14, 10),
	})
	local tip = FxVfx.anchor(parent, at * CFrame.new(0, height + 0.42, 0))
	local flame = FxVfx.emitter(tip, "wisp", {
		Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), FIRE),
		Size = NumberSequence.new({ K(0, 0.3), K(0.4, 0.42), K(1, 0.1) }),
		Transparency = NumberSequence.new({ K(0, 0.5), K(0.2, 0.1), K(1, 1) }),
		Lifetime = NumberRange.new(0.25, 0.4),
		Speed = NumberRange.new(1, 1.6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(4, 4),
		Brightness = 4,
		Rate = 34,
		Enabled = true,
	})
	local light, _ = lampAt(parent, at * CFrame.new(0, height + 0.8, -0.4), Color3.fromRGB(255, 176, 96), 13, 1.5)
	local _, halo = FxVfx.glow(parent, tip, "orb", Color3.fromRGB(255, 170, 80), 3.2, { alpha = 0.55 })
	return {
		light = function(k)
			light.Brightness = 1.5 * k
			flame.Enabled = k > 0.05
			if halo then
				halo.ImageTransparency = 1 - 0.45 * k
			end
		end,
		out = function()
			light.Brightness = 0
			flame.Enabled = false
			if halo then
				halo.ImageTransparency = 1
			end
			local smoke = FxVfx.emitter(tip, "smoke", {
				Color = ColorSequence.new(Color3.fromRGB(96, 88, 82)),
				Size = FxVfx.seq(0.16, 0.8),
				Transparency = NumberSequence.new({ K(0, 0.6), K(0.3, 0.7), K(1, 1) }),
				Lifetime = NumberRange.new(1, 1.7),
				Speed = NumberRange.new(1.4, 2.2),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(5, 5),
				RotSpeed = NumberRange.new(-60, 60),
				Rate = 16,
				Enabled = true,
				LightEmission = 0,
			})
			task.delay(0.5, function()
				smoke.Enabled = false
			end)
		end,
	}
end

-- 金貨：床に散らばり、浮き上がり、目のふちに並び、雨になって落ちる。まとめて位置を変える（物理は使わない）
type Coin = {
	home: CFrame,
	eye: Vector3,
	spin: Vector3,
	wait: number,
	seed: number,
}
type Coins = {
	rest: (k: number, clock: number) -> (), -- k だけ宙に浮かせる
	burst: (t: number) -> (), -- 噴き上がって目に並ぶ
	rain: (t: number) -> (), -- 目がほどけて落ちる
}
local EYE_AT = V(0, 18, 0)
local EYE_A, EYE_B = 25, 10.6

local function eyelid(u: number): number
	return EYE_B * (1 - math.abs(u) ^ 1.9)
end

local function coins(parent: Instance, world: CFrame, n: number): Coins
	local rng = Random.new(8)
	local parts: { BasePart } = {}
	local list: { Coin } = {}
	for i = 1, n do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = 4.6 + 19 * rng:NextNumber() ^ 0.8
		local x, z = r * math.cos(a), r * math.sin(a) - 5
		local d = math.sqrt(x * x + z * z)
		if d < 4.4 then
			x, z = x / d * 4.6, z / d * 4.6
		end
		local size = rng:NextNumber(1, 1.5)
		local home = CFrame.new(x, 0.12 + math.max(0, math.sqrt(x * x + z * z) - 9) * 0.1, z)
			* CFrame.Angles(math.rad(rng:NextNumber(-24, 24)), a * 3, math.rad(rng:NextNumber(-18, 18)))
		local u = rng:NextNumber(-1, 1)
		local up = if i % 2 == 0 then 1 else -1
		parts[i] = Kit.piece(parent, "dragon_coin", Enum.PartType.Cylinder, {
			Name = "Coin",
			Size = V(size, size * 0.15, size),
			TextureID = "",
			Color = COIN:Lerp(Color3.fromRGB(214, 138, 36), rng:NextNumber(0, 0.5)),
			Material = Enum.Material.Metal,
			Reflectance = 0.12,
		})
		list[i] = {
			home = home,
			eye = EYE_AT + V(EYE_A * u, up * eyelid(u) + rng:NextNumber(-0.8, 0.8), rng:NextNumber(-1.2, 1.2)),
			spin = rng:NextUnitVector() * rng:NextNumber(1.5, 5),
			wait = 0.02 + math.abs(u) * 0.16 + rng:NextNumber(0, 0.1),
			seed = rng:NextNumber(0, 6.28),
		}
	end
	local frames: { CFrame } = table.create(n)
	local function move()
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local function turn(c: Coin, s: number): CFrame
		return CFrame.Angles(c.spin.X * s, c.spin.Y * s, c.spin.Z * s)
	end
	local function lift(c: Coin): CFrame -- ためで浮いた所
		local at = c.home.Position
		if at.Z < -5 and math.abs(at.X) < 11 then
			return c.home -- カメラの前は床のまま（箱を隠さない）
		end
		return c.home + V(0, 1.2 + 2.6 * (c.seed / 6.28), 0)
	end
	local function held(c: Coin, t: number): CFrame
		local drift = V(math.sin(t * 1.3 + c.seed), math.cos(t * 1.6 + c.seed), 0) * 0.35
		return CFrame.new(c.eye + drift) * turn(c, t + c.seed)
	end
	return {
		rest = function(k, clock)
			for i, c in list do
				local up = lift(c)
				local s = k * (0.6 + 0.4 * math.sin(clock * 2 + c.seed))
				frames[i] = world * (c.home:Lerp(up, k) * turn(c, s * 0.5))
			end
			move()
		end,
		burst = function(t)
			for i, c in list do
				local s = math.clamp((t - c.wait) / 0.5, 0, 1)
				local k = 1 - (1 - s) ^ 3
				local from = lift(c).Position
				local to = held(c, t)
				local at = from:Lerp(to.Position, k) + V(0, 0, -5 * math.sin(k * math.pi))
				frames[i] = world * (CFrame.new(at) * to.Rotation)
			end
			move()
		end,
		rain = function(t)
			for i, c in list do
				local s = math.max(0, t - 0.25 * (c.seed / 6.28))
				local from = held(c, 2.45)
				local at = from.Position
					+ V(math.sin(c.seed * 7) * 3 * s, 3 * s - 20 * s * s, math.cos(c.seed * 5) * 3 * s)
				local floor = 0.15 + math.max(0, math.abs(at.X) - 9) * 0.1
				if at.Y <= floor then
					frames[i] = world * (CFrame.new(at.X, floor, at.Z) * c.home.Rotation)
				else
					frames[i] = world * (CFrame.new(at) * from.Rotation * turn(c, s * 2))
				end
			end
			move()
		end,
	}
end

-- 回る金貨の粒
local function coinSpray(holder: Instance, props: { [string]: any }): ParticleEmitter
	local e = FxVfx.emitter(holder, "coin_spin_4x4", {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.Loop,
		FlipbookFramerate = NumberRange.new(12, 24),
		FlipbookStartRandom = true,
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0,
		LightInfluence = 0,
		Brightness = 1.5,
	})
	for k, v in props do
		(e :: any)[k] = v
	end
	return e
end

-- 光の帯（両端が細くなる）。w0・w1 は両端の太さ
local function band(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	w0: number,
	w1: number,
	color: Color3,
	power: number
): Beam
	local rail = part(parent, { Name = "Band", Size = Vector3.one * 0.2, CFrame = CFrame.new(from), Transparency = 1 })
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	b.Position = to - from
	a.Parent = rail
	b.Parent = rail
	local beam = Instance.new("Beam")
	beam.Attachment0 = a
	beam.Attachment1 = b
	beam.FaceCamera = true
	beam.Segments = 16
	beam.Width0 = w0
	beam.Width1 = w1
	beam.Texture = Art.fx("lightband") or ""
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.LightInfluence = 0
	beam.LightEmission = 1
	beam.Brightness = power
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(1)
	beam.Parent = rail
	return beam
end

-- 用意 ----------------------------------------------------------------------

local MESHES = {
	"dragon",
	"dragon_wings",
	"dragon_coin",
	"dragon_hoard",
	"dragon_mound",
	"forge_crag_a",
	"forge_crag_b",
	"night_dome",
}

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

function DragonHoard.images(): { string }
	return ids({
		"dragon_color",
		"dragon_normal",
		"dragon_rough",
		"dragon_wing",
		"dragon_eye",
		"hoard_color",
		"hoard_normal",
		"coin_spin_4x4",
		"fire_burst_4x4",
		"forge_color",
		"forge_normal",
		"forge_rough",
		"forge_glow",
		"lightband",
		"smoke",
		"wisp",
		"sparkle",
		"orb",
	})
end

local function warmDraw(seconds: number)
	Kit.draw(
		MESHES,
		seconds,
		ids({ "lightband" }),
		ids({ "dragon_eye", "coin_spin_4x4", "fire_burst_4x4", "orb", "cardback" })
	)
end

local drawn = false
function DragonHoard.prepareSounds()
	Sfx.prepare({ "fx_dragon_inhale", "fx_dragon_fire", "fx_dragon_growl", "fx_dragon_coins" })
	if not drawn then
		drawn = true
		task.spawn(warmDraw, 6)
	end
end

function DragonHoard.warm(_folder: Instance, _origin: CFrame)
	DragonHoard.prepareSounds()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(DragonHoard.images())
		end)
		warmDraw(7)
	end)
end

local function shroud(parent: Instance, at: CFrame, size: number, color: Color3): BasePart
	local dome = Kit.piece(parent, "night_dome", Enum.PartType.Ball, {
		Name = "Shroud",
		Size = Vector3.one * size,
		CFrame = at,
		Color = color,
		Material = Enum.Material.Neon,
		LocalTransparencyModifier = if Kit.has("night_dome") then 0 else 1,
	})
	if dome:IsA("MeshPart") then
		dome.TextureID = ""
	end
	return dome
end

local function tintVeil(run: Kit.Run, color: Color3)
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		sheet.BackgroundColor3 = color
	end
end

-- 画面をおおう炎：一色の幕の上で、炎のコマを大きく動かす
local function sheet(run: Kit.Run)
	local image = Art.fx("fire_burst_4x4")
	if image == nil then
		return
	end

	local labels = {}
	for i = 1, 5 do
		local l = Instance.new("ImageLabel")
		l.AutoLocalize = false
		l.BackgroundTransparency = 1
		l.Image = image
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.1 + 0.2 * i - 0.1, if i % 2 == 0 then 0.3 else 0.72)
		l.Size = UDim2.fromScale(1.1, 1.1)
		l.SizeConstraint = Enum.SizeConstraint.RelativeXX
		l.Rotation = i * 67
		l.ImageTransparency = 1
		l.ZIndex = 3
		l.Parent = run.veil.gui
		labels[i] = l
	end
	task.spawn(function()
		local t = 0
		while t < 1.3 and labels[1].Parent do
			t += RunService.RenderStepped:Wait() * run.speed()
			local seen = smooth(t / 0.2) * (1 - smooth((t - 0.62) / 0.5))
			for i, l in labels do
				local cell = 5 + math.floor(t * 9 + i * 0.6) % 4
				l.ImageRectSize = Vector2.new(256, 256)
				l.ImageRectOffset = Vector2.new(cell % 4 * 256, cell // 4 * 256)
				l.ImageTransparency = 1 - 0.42 * seen
				l.Size = UDim2.fromScale(1.7 + 0.5 * t, 1.7 + 0.5 * t)
			end
		end
		for _, l in labels do
			l:Destroy()
		end
	end)
end

-- 1〜4. 部屋：ろうそくが消え、闇に目が開き、竜が息を吸って、炎が画面をおおう ------------------------

local function awaken(p: any, tools: any, run: Kit.Run): boolean
	local st, room, folder = p.st, run.room, run.folder
	tools.bare(st)
	st.aura.Enabled = false
	st.circleSpeed = 0
	st.glow.Brightness = 0
	st.spot.Brightness = 0
	-- 部屋の飾りの光（漂う火の粉・差す光・魔法陣）を隠す
	local hidden: { { inst: any, key: string, old: any } } = {}
	local function hide(inst: any, key: string, value: any)
		table.insert(hidden, { inst = inst, key = key, old = inst[key] })
		inst[key] = value
	end
	for _, d in st.folder:GetDescendants() do
		if not d:IsDescendantOf(folder) then
			if d:IsA("Beam") or d:IsA("ParticleEmitter") then
				hide(d, "Enabled", false)
			elseif d:IsA("Decal") and d.Parent == st.circle then
				hide(d, "Transparency", 1)
			end
		end
	end
	run.onEnd(function()
		for _, h in hidden do
			if h.inst.Parent then
				h.inst[h.key] = h.old
			end
		end
	end)
	FxWorld.apply(DARK)
	shroud(folder, room, 130, BLACK)
	local candles: { Candle } = {}
	for i, c in
		{
			{ -10.6, 1.4, 2.6 },
			{ 10.4, 1, 2.1 },
			{ -8.4, 3.4, 3.5 },
			{ 8.6, 3.6, 3.1 },
			{ -7.2, -2.6, 1.7 },
			{ 7.2, -3, 2.3 },
		}
	do
		candles[i] = candle(folder, room * CFrame.new(c[1], -2.2, c[2]), c[3])
	end
	local dragon = Dragon.new(folder, 2.35, false)
	local at = room * CFrame.new(0, -3.4, 20.5)
	local throat, throatPart = lampAt(folder, room, Color3.fromRGB(255, 84, 22), 20, 0)
	local gaze = lampAt(folder, room * CFrame.new(0, 7, -5), GOLD, 11, 0)
	local rimL = lampAt(folder, room * CFrame.new(-13, 13, 14), Color3.fromRGB(255, 170, 90), 22, 0)
	local rimR = lampAt(folder, room * CFrame.new(13, 13, 14), Color3.fromRGB(255, 170, 90), 22, 0)

	FxCamera.cut(look(room, V(0, 4.2, -17.5), V(0, 3.1, 0)), 50)
	FxCamera.move(look(room, V(0, 4.6, -16), V(0, 5, 0)), 3 / run.speed(), "inOut", 50)
	local OUT = { 0.3, 0.5, 0.7, 0.88, 1.05, 1.62 }
	local front = lampAt(folder, room * CFrame.new(0, 5, -10), Color3.fromRGB(255, 176, 100), 20, 0) -- ろうそくの照り返し
	local gone = 0
	local growled = false
	local ok = run.play(3, function(_, t)
		front.Brightness = 1.1 * (1 - smooth(t / 1.62))
		for i, c in candles do
			if i > gone and t >= OUT[i] then
				gone = i
				c.out()
				if i == 6 then
					p.sfx("fx_heartbeat")
				end
			elseif i > gone then
				local k = 0.9 + 0.1 * math.sin(t * 9 + i * 2)
				if i == 6 and t > 1.05 then -- 最後の1本が大きく揺れる
					k = 0.55 + 0.35 * math.sin(t * 23) * math.sin(t * 9)
				end
				c.light(k)
			end
		end
		if dragon then
			-- 目が開き、ひとみが細くなって、こちらを見る
			local open = smooth((t - 1.75) / 0.42) - 0.85 * math.exp(-((t - 2.62) / 0.05) ^ 2)
			local slit = mix(0.62, 0.17, smooth((t - 2.15) / 0.3))
			dragon.show(t > 1.72) -- 目が開くまでは、ろうそくの光に照らさせない
			dragon.pose(at, { head = 2, jaw = -13 })
			dragon.eyes(open, slit, 1.45, 2, 1)
			if t > 1.75 and not growled then
				growled = true
				p.sfx("fx_dragon_growl")
			end
			gaze.Brightness = 0.4 * math.max(0, open)
		end
	end)
	if not ok then
		return false
	end

	-- 息を吸う：ほこりが口へ流れ、のどの奥が赤く光って、初めて顔が見える
	local dust = FxVfx.emitter(
		part(folder, {
			Name = "Dust",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 34,
			CFrame = room * CFrame.new(0, 5, 2),
			Transparency = 1,
		}),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
			Color = ColorSequence.new(Color3.fromRGB(255, 190, 120), FIRE),
			Size = NumberSequence.new({ K(0, 0), K(0.3, 0.24, 0.1), K(1, 0.05) }),
			Lifetime = NumberRange.new(0.5, 0.8),
			Speed = NumberRange.new(17, 24),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(-1.2),
			Brightness = 3,
			Rate = FxVfx.count(120),
			Enabled = true,
		}
	)
	p.sfx("fx_dragon_inhale")
	local breath: ParticleEmitter? = nil
	local covering = false
	ok = run.play(1.62, function(_, t)
		local k = smooth(t / 1.05)
		if dragon then
			local blow = smooth((t - 1.08) / 0.14)
			dragon.pose(
				at * CFrame.new(0, 0.6 * k, 0.8 * k - 2.4 * blow),
				{ head = 2 - 7 * k + 8 * blow, jaw = -13 + 15 * k + 12 * blow }
			)
			dragon.eyes(1 - 0.25 * k, 0.17 - 0.07 * k, 1.45, 2, 1)
			throatPart.CFrame = dragon.mouth() * CFrame.new(0, -0.6, 1.4)
			throat.Brightness = 5 * k + 5 * blow
			throat.Range = 18 + 22 * blow
			rimL.Brightness = 0.9 * k
			rimR.Brightness = 0.9 * k
			if t > 1.08 and breath == nil then
				dust.Enabled = false
				p.sfx("fx_dragon_fire")
				local holder = FxVfx.anchor(folder, dragon.mouth())
				local e = flames(holder, 15, 0.62, 46, 15)
				e.EmissionDirection = Enum.NormalId.Front
				e.Rate = FxVfx.count(150)
				e.Enabled = true
				breath = e
			end
			if breath then
				local m = dragon.mouth().Position
				local eye = FxCamera.current().Position;
				(breath.Parent :: BasePart).CFrame = CFrame.lookAt(m, eye + V(0, -0.6, 0))
			end
		end
		if t > 1.08 then
			FxCamera.shake(0.2 * run.calm)
		end
		if not covering and t > 1.34 then
			covering = true
			tintVeil(run, if Motion.reduced() then Color3.fromRGB(150, 78, 30) else Color3.fromRGB(244, 132, 40))
			run.veil.fill(0.24 / run.speed())
			sheet(run)
		end
		FxCamera.cut(look(room, V(0, 4.6, -16 + 1.2 * k - 2.2 * smooth((t - 1.08) / 0.4)), V(0, 5 + 0.8 * k, 0)), 50)
	end)
	return ok and not run.over()
end

-- 5〜12. 金貨の山の洞窟 ---------------------------------------------------------

type Den = {
	world: CFrame,
	dragon: Dragon.Dragon?,
	set: { at: CFrame, pose: Dragon.Pose, open: number, slit: number, wide: number, power: number },
	dim: (k: number) -> (),
}

local PERCH = CFrame.new(15.5, -1.2, 31) * CFrame.Angles(0, math.rad(30), 0) -- 宝箱の後ろから顔を出す所
local ALOFT = CFrame.new(0, 35.5, 34) -- 山場で目の上にそびえる所

local function den(p: any, tools: any, run: Kit.Run, world: CFrame): (boolean, Den)
	local st, folder = p.st, run.folder
	local floor = V(120, 8.86, 120)
	local function gild(piece: BasePart)
		local skin = piece:FindFirstChildOfClass("SurfaceAppearance")
		if skin then
			skin.Color = Color3.fromRGB(196, 178, 152) -- 明るい金が白く飛ばないように落とす
		end
	end
	gild(Kit.piece(folder, "dragon_hoard", Enum.PartType.Block, {
		Name = "Hoard",
		Size = floor,
		CFrame = world * CFrame.new(0, 4.307 - 0.06, 0),
	}))
	for _, m in { { 31, 20, 1.1, 20 }, { -33, 26, 1.3, 100 }, { 22, 48, 1.5, 200 }, { -18, 54, 1.6, 300 } } do
		gild(Kit.piece(folder, "dragon_mound", Enum.PartType.Block, {
			Name = "Mound",
			Size = V(26.8, 9.5, 26.8) * m[3],
			CFrame = world
				* CFrame.new(m[1], -1, m[2])
				* CFrame.Angles(0, math.rad(m[4]), 0)
				* CFrame.new(0, 4.5 * m[3], 0),
		}))
	end
	-- 山場で竜が突き破って出る金貨の山（ふだんは床の下）
	local burst = Kit.piece(folder, "dragon_mound", Enum.PartType.Block, {
		Name = "BurstMound",
		Size = V(26.8, 9.5, 26.8) * 2,
	})
	gild(burst)
	local function heave(k: number)
		burst.CFrame = world * CFrame.new(0, mix(-24, 7.4, k), 33) * CFrame.Angles(0, 0.7, 0)
	end
	heave(0)
	-- 岩（星の鍛冶場と同じ模型）。f は天井から下がる岩
	local A, AC = V(28.176, 43.969, 21.239), V(-0.067, 18.633, -0.172)
	local B, BC = V(31.608, 28.298, 23.107), V(-1.265, 10.784, 0.706)
	for _, r in
		{
			{ a = true, x = 62, z = 62, s = 1.7, t = 20 },
			{ a = false, x = -62, z = 66, s = 2, t = 0 },
			{ a = true, x = -84, z = 92, s = 2.1, t = 160 },
			{ a = true, x = 98, z = 96, s = 2.2, t = 75 },
			{ a = false, x = 0, z = 130, s = 2.6, t = 60 },
			{ a = true, x = 34, z = 92, s = 1.5, t = 30, f = true },
			{ a = false, x = -34, z = 90, s = 1.7, t = 80, f = true },
			{ a = true, x = -8, z = 122, s = 2, t = 10, f = true },
			{ a = true, x = 72, z = 6, s = 1.8, t = 120 },
			{ a = true, x = -74, z = 8, s = 1.9, t = 220 },
		} :: { any }
	do
		local rock = Kit.piece(folder, if r.a then "forge_crag_a" else "forge_crag_b", Enum.PartType.Block, {
			Name = "Crag",
			Size = (if r.a then A else B) * r.s,
			CFrame = world
				* CFrame.new(r.x, if r.f then 96 else -8, r.z)
				* CFrame.Angles(0, math.rad(r.t), if r.f then math.pi else 0)
				* CFrame.new((if r.a then AC else BC) * r.s),
		})
		local skin = rock:FindFirstChildOfClass("SurfaceAppearance")
		if skin then
			pcall(function()
				(skin :: any).EmissiveStrength = 0.5 -- 割れ目の火を、かすかに残る程度まで落とす
			end)
		end
	end
	shroud(folder, world, 700, Color3.fromRGB(13, 8, 7))
	local hazes: { ImageLabel } = {}
	local orb = Art.fx("orb")
	if orb then
		do -- 1枚にまとめる（重ねると境目が見える）
			local c = Kit.sprite(
				folder,
				orb,
				world:PointToWorldSpace(V(0, 14, 116)),
				Vector2.new(430, 96),
				Rect.new(0, 0, 0, 0),
				Color3.fromRGB(206, 110, 46),
				false
			)
			local label = c:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
			label.ImageTransparency = 0.45
			hazes[1] = label
		end
	end
	local lamps = {
		{ l = (lampAt(folder, world * CFrame.new(22, 17, -8), Color3.fromRGB(255, 208, 146), 48, 1.5)), b = 1.5 },
		{ l = (lampAt(folder, world * CFrame.new(-24, 13, -12), Color3.fromRGB(255, 190, 124), 44, 1.1)), b = 1.1 },
		{ l = (lampAt(folder, world * CFrame.new(3, 24, 26), Color3.fromRGB(255, 184, 112), 46, 1.6)), b = 1.6 },
		{ l = (lampAt(folder, world * CFrame.new(-6, 7, -11), Color3.fromRGB(255, 226, 190), 20, 0.6)), b = 0.6 },
	}
	embers(folder, world * CFrame.new(0, 2, 12), V(80, 1, 50), 24):Emit(FxVfx.count(36))

	local dragon = Dragon.new(folder, BIG, true)
	local d: Den = {
		world = world,
		dragon = dragon,
		set = { at = PERCH, pose = {}, open = 1, slit = 0.16, wide = 1.08, power = 1.7 },
		dim = function(k)
			for _, r in lamps do
				r.l.Brightness = r.b * k
			end
			for _, h in hazes do
				h.ImageTransparency = 1 - 0.55 * k
			end
			Lighting.Ambient = BLACK:Lerp(Color3.fromRGB(64, 46, 36), k)
			Lighting.OutdoorAmbient = Lighting.Ambient
			Lighting.Brightness = 0.55 * k
		end,
	}
	-- 竜はいつも少し息をしている
	local clock = 0
	local pile = coins(folder, world, if Motion.reduced() then 150 else 240)
	local falling: number? = nil
	local conn = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		if falling and falling < 3 then
			falling += dt * run.speed()
			pile.rain(falling)
		end
		if dragon then
			local s = d.set
			local q = s.pose
			dragon.pose(world * s.at * CFrame.new(0, 0.16 * math.sin(clock * 1.5), 0), {
				neck = (q.neck or 0) + 0.7 * math.sin(clock * 1.5),
				head = q.head,
				turn = q.turn,
				jaw = q.jaw,
				fold = q.fold,
				flap = (q.flap or 0) + 1.5 * math.sin(clock * 1.5 + 1),
				wing = q.wing,
			})
			dragon.eyes(s.open, s.slit, s.wide, s.power)
		end
	end)
	run.onEnd(function()
		conn:Disconnect()
	end)
	pile.rest(0, 0)

	-- 炎が左右に割れて引く
	st.glow.Brightness = 0
	tools.setChest(st, CFrame.new() * CFrame.Angles(0, math.rad(10), 0), 0)
	local curtains = {}
	for i, side in { -1, 1 } do
		local holder = part(
			folder,
			{ Name = "Curtain", Size = V(8, 16, 8), CFrame = world * CFrame.new(side * 9, 8, -18), Transparency = 1 }
		)
		local e = flames(holder, 17, 0.95, 7, 40)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = FxVfx.count(46)
		e.Enabled = true
		curtains[i] = { side = side, holder = holder, fire = e }
	end
	local flare = lampAt(folder, world * CFrame.new(0, 9, -14), FIRE, 56, 2.6)
	d.set.pose = { neck = -7, head = -4, jaw = -13, fold = 1 }
	FxCamera.cut(look(world, V(-3, 3.4, -44), V(1, 8, 0)), 52)
	p.wait(0.1)
	run.veil.recede(0.55 / run.speed(), 0.6)
	local dropped = false
	local ok = run.play(3.3, function(_, t)
		local away = smooth(t / 1.5)
		for _, c in curtains do
			c.holder.CFrame = world * CFrame.new(c.side * (9 + 34 * away), 8 + 2 * away, -18 + 30 * away)
			c.fire.Enabled = t < 1.35
		end
		flare.Brightness = 2.6 * (1 - smooth(t / 1.6))
		-- 竜が頭を下げ、翼を幕のように上げる
		local bow = smooth((t - 0.95) / 1.5)
		local wing = smooth((t - 0.8) / 1.3)
		d.set.at = PERCH * CFrame.new(0, 7 * (1 - bow), 3 * (1 - bow))
		d.set.pose = {
			neck = mix(-7, 1, bow),
			head = mix(-4, 3, bow),
			jaw = -13,
			fold = 1 - wing,
			flap = 10 * math.sin(math.pi * wing),
		}
		d.set.open = 1 - 0.9 * math.exp(-((t - 2.55) / 0.07) ^ 2)
		if not dropped and t > 0.9 then
			dropped = true
			p.sfx("fx_dragon_growl")
		end
		local u = smooth(t / 3.3)
		FxCamera.cut(
			look(
				world,
				V(mix(-3, -7.5, u), mix(3.4, 6.6, u), mix(-44, -28, u)),
				V(mix(1, 2.4, u), mix(8, 8, u), mix(0, 6, u))
			),
			mix(52, 46, u)
		)
	end)
	if not ok then
		return false, d
	end

	-- ため：竜が細い金の炎を箱へ吹きこむ。箱は震えながら全部飲みこみ、まわりの金貨が浮き上がる
	p.sfx("fx_dragon_inhale_2")
	p.loop("fx_rumble")
	local streams: { Beam } = {}
	local stream = FxVfx.anchor(folder, world)
	local licks = flames(stream, 2.6, 0.5, 34, 5)
	licks.Color = ColorSequence.new(Color3.fromRGB(255, 214, 120))
	licks.EmissionDirection = Enum.NormalId.Front
	licks.Size = NumberSequence.new({ K(0, 0.5), K(0.4, 1.5, 0.4), K(1, 0.3) })
	licks.Brightness = 3
	licks.Rate = FxVfx.count(70)
	local suck = FxVfx.emitter(
		part(folder, {
			Name = "Suck",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 24,
			CFrame = world * CFrame.new(0, 2.8, 0),
			Transparency = 1,
		}),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
			Color = ColorSequence.new(WHITE, GOLD),
			Size = NumberSequence.new({ K(0, 0), K(0.3, 0.7, 0.3), K(1, 0.1) }),
			Lifetime = NumberRange.new(0.45, 0.65),
			Speed = NumberRange.new(16, 20),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(-1),
			Brightness = 4,
			Rate = FxVfx.count(110),
		}
	)
	for i, side in { -1, 1 } do
		local b = band(folder, Vector3.zero, V(0, 1, 0), 1.6, 0.5, GOLD, 4)
		b.CurveSize0 = 0
		b.CurveSize1 = 6
		streams[i] = b;
		(b.Attachment1 :: Attachment).CFrame = CFrame.Angles(0, 0, 0);
		(b :: any):SetAttribute("Side", side)
	end
	st.glow.Color = GOLD
	local CHARGE = 1.45
	ok = run.play(CHARGE, function(u, t)
		local on = smooth(t / 0.25) * (1 - smooth((t - 1.05) / 0.25))
		d.set.pose = { neck = 1 + 2 * on, head = 3 + 3 * on, jaw = -13 + 11 * on, flap = 4 * on }
		d.set.open = 1 - 0.25 * on
		if dragon then
			local m = dragon.mouth().Position
			local mouth = world:PointToWorldSpace(V(0, 2.9, -1.6))
			stream.CFrame = CFrame.lookAt(m, mouth)
			licks.Enabled = on > 0.4
			licks.Speed = NumberRange.new((mouth - m).Magnitude / 0.46)
			for i, b in streams do
				local side = if i == 1 then -1 else 1
				local rail = (b.Attachment0 :: Attachment).Parent :: BasePart
				rail.CFrame = CFrame.lookAt(m, mouth) * CFrame.Angles(0, math.rad(90), 0);
				(b.Attachment1 :: Attachment).WorldCFrame = CFrame.new(
					world:PointToWorldSpace(V(2.6 * side, 2.8, -1.4))
				) * world.Rotation * CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
				b.CurveSize0 = 5
				b.CurveSize1 = -5
				b.Width0 = 1.2 + 0.5 * math.sin(t * 31 + i)
				b.Transparency = NumberSequence.new({ K(0, 1), K(0.12, 1 - 0.75 * on), K(0.85, 1 - 0.9 * on), K(1, 1) })
			end
		end
		suck.Enabled = on > 0.4
		st.glow.Brightness = 3.5 * smooth(t / 1.1)
		pile.rest(smooth((t - 0.25) / 1.1), t)
		local a = (0.3 + 0.9 * u) * run.calm
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 61) * 0.05 * a, 0.04 * math.abs(math.sin(t * 43)) * a, 0)
				* CFrame.Angles(0, math.rad(10 * (1 - smooth(u))), math.rad(math.sin(t * 39) * 1.6 * a)),
			4 * smooth(u)
		)
		FxCamera.shake(0.05 * a)
		local k = smooth(t / 1.3)
		FxCamera.cut(
			look(
				world,
				V(mix(-7.5, -2, k), mix(6.6, 3.6, k), mix(-28, -17, k)),
				V(mix(2.4, 0.8, k), mix(8, 4.6, k), mix(6, 2, k))
			),
			mix(46, 50, k)
		)
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return false, d
	end

	-- 静止：竜の目の大写し。ひとみが糸のように細くなる
	licks.Enabled = false
	suck.Enabled = false
	for _, b in streams do
		b.Enabled = false
	end
	if dragon then
		d.set.pose = { neck = 1, head = 3, jaw = -13 }
		d.set.open = 1
		local eye = dragon.eyeAt(-1)
		local out = world:VectorToWorldSpace(V(-0.86, -0.04, -0.5))
		p.sfx("fx_heartbeat")
		ok = run.play(0.5, function(_, t)
			d.set.slit = mix(0.5, 0.045, smooth(t / 0.24))
			FxCamera.cut(CFrame.lookAt(eye + out * mix(9.8, 9, t / 0.5), eye), 27)
		end)
		if not ok then
			return false, d
		end
	end

	-- 解放：金貨の山が噴き上がり、巨大な竜の目になる
	d.set.at = ALOFT
	d.set.slit = 0.1
	d.set.wide = 1.5
	p.sfx("fx_open")
	p.sfx("fx_shockwave")
	p.sfx("fx_dragon_coins")
	p.sfx("fx_dragon_fire_2")
	p.impact(1, GOLD)
	FxVfx.impactFrame()
	FxCamera.shake(1.1 * run.calm)
	FxVfx.shockwave(folder, world * CFrame.new(0, 0.5, 0), GOLD, 60, 1)
	FxVfx.burst(folder, world * CFrame.new(0, 3, 0), GOLD, 80, 60, 1.2)
	local heart, heartPart = lampAt(folder, world * CFrame.new(EYE_AT), GOLD, 58, 3.4)
	run.change(heart, 1.2, { Brightness = 1.6 })
	-- 広げた翼と、ほえる顔を照らす
	local wingLights = {}
	for i, at in { V(-27, 26, 20), V(27, 26, 20), V(0, 40, 6) } do
		wingLights[i] =
			lampAt(folder, world * CFrame.new(at), Color3.fromRGB(255, 178, 104), if i == 3 then 34 else 42, 0)
		run.change(wingLights[i], 0.4, { Brightness = if i == 3 then 1.2 else 2.8 })
	end
	local jet = coinSpray(FxVfx.anchor(folder, world * CFrame.new(0, 1.5, 0)), {
		Size = NumberSequence.new({ K(0, 0.3), K(0.15, 0.62, 0.15), K(1, 0.5) }),
		Lifetime = NumberRange.new(1.1, 1.9),
		Speed = NumberRange.new(26, 58),
		SpreadAngle = Vector2.new(32, 32),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0, -46, 0),
	})
	jet:Emit(FxVfx.count(150))
	-- 光彩：だ円の板から、内側ほど濃く
	local iris: { ParticleEmitter } = {}
	for i, s in { V(17, 17, 0.6), V(38, 15.5, 0.6) } do
		local plate = part(folder, {
			Name = "Iris",
			Size = s,
			CFrame = world * CFrame.new(EYE_AT + V(0, 0, 1.4)),
			Transparency = 1,
		})
		iris[i] = coinSpray(plate, {
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Size = NumberSequence.new({ K(0, 0), K(0.12, 0.62, 0.14), K(0.85, 0.56, 0.12), K(1, 0) }),
			Lifetime = NumberRange.new(2.1, 2.5),
			Speed = NumberRange.new(0.2, 1.2),
			SpreadAngle = Vector2.new(180, 180),
			Brightness = if i == 1 then 1.9 else 1.3,
		})
	end
	local pupil = {
		band(
			folder,
			world:PointToWorldSpace(EYE_AT),
			world:PointToWorldSpace(EYE_AT + V(0, 11, 0)),
			0,
			0,
			Color3.fromRGB(255, 226, 150),
			1.7
		),
		band(
			folder,
			world:PointToWorldSpace(EYE_AT),
			world:PointToWorldSpace(EYE_AT - V(0, 12, 0)),
			0,
			0,
			Color3.fromRGB(255, 226, 150),
			1.7
		),
	}
	for _, b in pupil do
		b.Transparency = NumberSequence.new({ K(0, 0), K(0.7, 0.1), K(1, 1) })
		b.ZOffset = -1
	end
	local _, bang = FxVfx.glow(folder, heartPart, "orb", Color3.fromRGB(255, 168, 60), 52, { alpha = 0.35, front = -3 })
	if bang then
		run.change(bang, 1.1, { ImageTransparency = 0.72 })
	end
	local stopRays = tools.lidRays(st, folder, GOLD, 9, 14, false)
	st.glow.Brightness = 2.4
	local AIR = 2.45
	local turns = if Motion.reduced() then 1 else 2
	local shown = false
	local HIGH = 15
	ok = run.play(AIR, function(_, t)
		pile.burst(t)
		heave(smooth(t / 0.3))
		if not shown and t > 0.16 then
			shown = true
			iris[1]:Emit(FxVfx.count(230))
			iris[2]:Emit(FxVfx.count(240))
		end
		-- ひとみ：細く開いて、最後に閉じる
		local slit = 6.4 * snap((t - 0.05) / 0.3) * (1 - smooth((t - 2) / 0.35))
			+ 0.5 * math.sin(t * 9) * smooth(t / 0.5) * (1 - smooth((t - 1.8) / 0.3))
		for _, b in pupil do
			b.Width0 = math.max(0, slit)
		end
		-- 箱：ひとみの中を突き上がり、斜めに大きく回って、頂で止まる
		local y = HIGH * (1 - math.exp(-5 * t)) + 0.5 * math.sin(t * 2)
		local air = smooth(t / 0.3) * (1 - smooth((t - 1.9) / 0.5))
		tools.setChest(
			st,
			CFrame.new(0, y, -1.5 * air)
				* CFrame.new(0, 1.6, 0)
				* CFrame.Angles(
					math.rad(-14 * air),
					math.rad(360 * turns * smooth(t / 1.7)),
					math.rad((16 + 5 * math.sin(t * 2.6)) * air)
				)
				* CFrame.new(0, -1.6, 0),
			112 * snap(t / 0.16) + 12 * math.sin(t * 25) * math.exp(-4 * t)
		)
		-- 竜は翼を広げてほえる
		local roar = smooth((t - 0.1) / 0.3) * (1 - smooth((t - 1.7) / 0.6))
		d.set.pose = {
			neck = 5 * roar,
			head = 9 * roar,
			jaw = -13 + 28 * roar,
			wing = V(0, 2, 4),
			flap = 16 * smooth(t / 0.4) * math.exp(-0.5 * t),
			turn = 5 * math.sin(t * 5) * roar,
		}
		d.set.open = 1 - 0.2 * roar
		local back = 1 - (1 - math.min(1, t / 0.45)) ^ 3
		FxCamera.cut(
			look(world, V(0, 3.4, -22):Lerp(V(0, 11.5, -41 - 1.2 * t), back), V(0, 7, 0):Lerp(V(0, 22, 0), back)),
			mix(62, 61, back)
		)
	end)
	stopRays()
	if not ok then
		return false, d
	end

	-- 目がほどけて金貨の雨になり、箱がどすんと落ちる
	local rain = coinSpray(
		part(folder, { Name = "Rain", Size = V(44, 6, 16), CFrame = world * CFrame.new(0, 28, 3), Transparency = 1 }),
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Size = NumberSequence.new({ K(0, 0), K(0.1, 0.5, 0.12), K(1, 0.5) }),
			Lifetime = NumberRange.new(1.05, 1.25),
			Speed = NumberRange.new(1, 5),
			EmissionDirection = Enum.NormalId.Bottom,
			Acceleration = V(0, -34, 0),
			Rate = FxVfx.count(120),
			Enabled = true,
		}
	)
	for _, b in pupil do
		b.Enabled = false
	end
	run.change(heart, 0.5, { Brightness = 0.6 })
	for _, l in wingLights do
		run.change(l, 0.8, { Brightness = 0 })
	end
	if bang then
		run.change(bang, 0.5, { ImageTransparency = 1 })
	end
	local FALL = 0.62
	local top = HIGH + 0.5 * math.sin(AIR * 2)
	local landed = false
	falling = 0
	local FROM, TO = look(world, V(0, 11.5, -41 - 1.2 * AIR), V(0, 22, 0)), look(world, V(-3.4, 4.2, -15), V(0, 4.4, 0))
	-- 竜の置き場は、画面から外れている間に箱の後ろへ戻す
	ok = run.play(1.25, function(_, t)
		if t < FALL then
			tools.setChest(st, CFrame.new(0, top * (1 - (t / FALL) ^ 2), 0), 112)
		else
			if not landed then
				landed = true
				st.shots = SHOTS
				p.sfx("fx_forge_hammer_4")
				p.impact(0.8, GOLD)
				FxCamera.shake(0.6 * run.calm)
				FxVfx.shockwave(folder, world * CFrame.new(0, 0.4, 0), GOLD, 22, 0.7)
				jet.Speed = NumberRange.new(12, 24)
				jet.SpreadAngle = Vector2.new(70, 70)
				jet:Emit(FxVfx.count(50))
			end
			local s = t - FALL
			tools.setChest(
				st,
				CFrame.new(0, 0.7 * math.abs(math.sin(s * 9)) * math.exp(-6 * s), 0)
					* CFrame.Angles(0, 0, math.rad(4 * math.sin(s * 20) * math.exp(-6 * s))),
				112 + 8 * math.sin(s * 22) * math.exp(-6 * s)
			)
		end
		local k = smooth(t / 0.95)
		if t > 0.7 then
			rain.Rate = FxVfx.count(22)
		end
		local peek = smooth((t - 0.35) / 0.9)
		heave(1 - smooth((t - 0.3) / 0.7))
		d.set.at = ALOFT:Lerp(PERCH, peek)
		d.set.pose = { neck = 1 * peek, head = 3 * peek, jaw = -13, flap = 0, fold = 0 }
		d.set.wide = mix(1.5, 1.08, peek)
		FxCamera.cut(FROM:Lerp(TO, k), mix(61, 54, k))
	end)
	task.delay(1.6, function()
		rain.Enabled = false
	end)
	if not ok then
		return false, d
	end
	d.set.slit = 0.24
	run.change(st.glow, 0.5, { Brightness = 1.2 })
	return true, d
end

-- 部屋に残るもの：目の光だった2本のろうそくと、台の上で回って倒れる金貨1枚
local function souvenir(st: any, room: CFrame)
	local holder = Instance.new("Folder")
	holder.Name = "Souvenir"
	holder.Parent = st.folder
	for _, side in { -1, 1 } do
		candle(holder, room * CFrame.new(side * 8, -2.2, 4), 2.8).light(0.9)
	end
	local coin = Kit.piece(holder, "dragon_coin", Enum.PartType.Cylinder, {
		Name = "LastCoin",
		Size = V(1.1, 0.165, 1.1),
		TextureID = "",
		Color = COIN,
		Material = Enum.Material.Metal,
		Reflectance = 0.12,
	})
	task.spawn(function()
		local t = 0
		while t < 2.2 and coin.Parent do
			t += RunService.Heartbeat:Wait()
			local k = math.clamp(t / 2, 0, 1)
			local lean = math.rad(86 * (1 - k ^ 2.2)) -- 立って回り、だんだん寝ていく
			local spin = 9 * t + 7 * t * t
			coin.CFrame = room
				* CFrame.new(2.6, 0.08 + 0.55 * math.sin(lean), -3.2)
				* CFrame.Angles(0, spin, 0)
				* CFrame.Angles(lean, 0, 0)
		end
	end)
end

function DragonHoard.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "DragonHoard")
	Kit.await(MESHES, 3)
	Kit.awaitImages(DragonHoard.images(), 2.5)
	if run.bail() then
		return
	end
	if not awaken(p, tools, run) then
		run.bail()
		return
	end
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(CAVE)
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
		focus.FarIntensity = far * 0.25 -- 竜の顔が読めるくらいのぼけにする
		run.onEnd(function()
			focus.FarIntensity = far
		end)
	end
	local ok, d = den(p, tools, run, world)
	if not ok then
		run.bail()
		return
	end
	tools.popCard(p)
	if run.over() then
		run.bail()
		return
	end
	tools.climb(p)
	if run.bail() then
		return
	end
	p.wait(0.45)
	if run.bail() then
		return
	end
	-- 闇が下り、目だけが残って、ゆっくり閉じる
	tintVeil(run, BLACK)
	p.sfx("fx_dragon_growl")
	run.play(1.15, function(_, t)
		d.dim(1 - smooth(t / 0.7))
		d.set.open = 1 - smooth((t - 0.6) / 0.45)
	end)
	if run.bail() then
		return
	end
	local room = run.room
	run.home()
	if p.ctx.alive() then
		souvenir(st, room)
	end
end

return DragonHoard
