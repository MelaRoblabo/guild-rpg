--!strict
-- 最大の開封演出「部屋が海に沈む」：光る水がひとしずく → 部屋に水があふれてもぐる → 海底の神殿に着く → 光るくじらが頭の上を通る
--   → 泡まで止まる → ふたが開いて、くじらと一緒に水面を突き破り、満月の前へ → 水面に浮いて品が出る → 水と一緒に部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/06_ocean_*。
--   - 夜の海は Roblox の地形の水（読み込みなし）、月は Roblox の空の月。神殿・海草・魚・しぶきは絵の板。
--   - ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Art = require("../../ui/Art")
local Create = require("../../ui/Create")
local FxCamera = require("../FxCamera")
local FxLighting = require("../FxLighting")
local FxVfx = require("../FxVfx")
local FxWorld = require("../FxWorld")
local Kit = require("./Kit")
local Motion = require("../../ui/Motion")
local Sfx = require("../../audio/Sfx")
local Whale = require("./Whale")

local part = FxVfx.part
local look = Kit.look
local V = Vector3.new

local Ocean = {}

local DEEP = CFrame.new(-6000, 700, 6000) -- 海の底（地図から十分に離す）
local SEA = Vector3.new(-6000, 1500, 6000) -- 夜の海。水面の高さ（4 の倍数）
local WATER = 16 -- 水の厚み
local FLOAT = 1 -- 水面に浮く宝箱が、水に入っている深さ

local AQUA = Color3.fromRGB(120, 232, 255)
local PEARL = Color3.fromRGB(232, 246, 255)
local GOLD = Color3.fromRGB(255, 206, 128)

-- 絵の中の場所（896×896）
local FISH = Rect.new(0, 0, 448, 448)
local KELP = Rect.new(448, 0, 896, 448)
local BUBBLE = Rect.new(0, 448, 448, 896)

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 4.8, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 4.8, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 4.8, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

local UNDER: FxWorld.Env = {
	lighting = {
		ClockTime = 12,
		GeographicLatitude = 20,
		Brightness = 2.2,
		Ambient = Color3.fromRGB(62, 112, 132),
		OutdoorAmbient = Color3.fromRGB(78, 138, 160),
		ColorShift_Top = Color3.fromRGB(0, 40, 50),
		EnvironmentDiffuseScale = 0.2,
		EnvironmentSpecularScale = 0.2,
	},
	atmosphere = {
		Density = 0.62,
		Offset = 0,
		Haze = 2.4,
		Glare = 0,
		Color = Color3.fromRGB(44, 138, 170),
		Decay = Color3.fromRGB(12, 70, 104),
	},
	grade = { Brightness = 0, Saturation = 0.1, Contrast = 0.12, TintColor = Color3.fromRGB(212, 242, 255) },
	bloom = { Intensity = 0.5, Size = 34, Threshold = 1.5 },
	rays = { Intensity = 0 },
	exposure = 0,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
	wind = V(0, 0, 0),
}

-- 部屋と海のあいだ：遠くが見えない、濁った水の中
local MURK: FxWorld.Env = {
	lighting = {
		ClockTime = 16.6,
		Brightness = 2.2,
		Ambient = Color3.fromRGB(40, 104, 124),
		OutdoorAmbient = Color3.fromRGB(40, 104, 124),
	},
	atmosphere = {
		Density = 0.8,
		Haze = 2,
		Color = Color3.fromRGB(30, 120, 146),
		Decay = Color3.fromRGB(8, 60, 86),
	},
	grade = {
		Brightness = 0,
		Saturation = 0,
		Contrast = 0.08,
		TintColor = Color3.fromRGB(132, 214, 236),
	},
	exposure = 0.35,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
}

local NIGHT: FxWorld.Env = {
	lighting = {
		ClockTime = 19.35,
		GeographicLatitude = 0,
		Brightness = 2.4,
		Ambient = Color3.fromRGB(70, 88, 128),
		OutdoorAmbient = Color3.fromRGB(84, 106, 156),
		ColorShift_Top = Color3.fromRGB(20, 34, 60),
		EnvironmentDiffuseScale = 0.4,
		EnvironmentSpecularScale = 0.8,
	},
	atmosphere = {
		Density = 0.2,
		Offset = 0.2,
		Haze = 0.6,
		Glare = 0,
		Color = Color3.fromRGB(96, 124, 190),
		Decay = Color3.fromRGB(26, 40, 88),
	},
	grade = { Brightness = 0.02, Saturation = 0.08, Contrast = 0.1, TintColor = Color3.fromRGB(226, 238, 255) },
	bloom = { Intensity = 0.7, Size = 40, Threshold = 1.3 },
	rays = { Intensity = 0 },
	exposure = 0.5,
	sky = { MoonAngularSize = 26, StarCount = 5000, CelestialBodiesShown = true },
	wind = V(6, 0, 2),
	terrain = {
		WaterColor = Color3.fromRGB(16, 58, 104),
		WaterTransparency = 0.35,
		WaterReflectance = 0.7,
		WaterWaveSize = 0.22,
		WaterWaveSpeed = 12,
	},
}

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- 4×4 の絵から、1粒ごとに違う絵を使う（コマは進めない）
local function atlas(key: string, fallback: string, props: { [string]: any }): string
	if Art.fx(key) == nil then
		return fallback
	end
	props.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	props.FlipbookStartRandom = true
	props.FlipbookFramerate = NumberRange.new(0)
	return key
end

-- 泡：つぶれた大きな泡・房・細かい泡の列が混ざって、ゆれながら上がる
local function bubbles(parent: Instance, cf: CFrame, box: Vector3, props: { [string]: any }): ParticleEmitter
	local base: { [string]: any } = {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(Color3.fromRGB(214, 242, 250)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35, 0.2),
			NumberSequenceKeypoint.new(1, 0.75, 0.4),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.8, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(2, 4),
		Speed = NumberRange.new(2, 5),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(14, 14),
		Rotation = NumberRange.new(-14, 14),
		RotSpeed = NumberRange.new(-24, 24),
		Acceleration = V(0, 2, 0),
		LightEmission = 0.25,
		LightInfluence = 0,
	}
	local tex = atlas("ocean_bubbles", "orb", base)
	for k, v in props do
		base[k] = v
	end
	return FxVfx.emitter(part(parent, { Name = "Bubbles", Size = box, CFrame = cf, Transparency = 1 }), tex, base)
end

-- 泡の奥行き：カメラの前に3層。手前は大きく速くぼんやり、奥は細かく遅く青い
local LAYERS = {
	{ z = 4.5, w = 7, h = 5, n = 9, size = 0.75, speed = 9, clear = 0.35, color = Color3.fromRGB(226, 246, 252) },
	{ z = 10, w = 17, h = 10, n = 60, size = 0.6, speed = 7, clear = 0.1, color = Color3.fromRGB(196, 236, 248) },
	{ z = 24, w = 44, h = 24, n = 130, size = 0.6, speed = 5, clear = 0.35, color = Color3.fromRGB(110, 196, 220) },
}
local function rush(parent: Instance, camera: CFrame, dense: number)
	local flat = CFrame.lookAt(camera.Position, camera.Position + camera.LookVector * V(1, 0.2, 1))
	for _, l in LAYERS do
		bubbles(parent, flat * CFrame.new(0, -l.h * 0.25, -l.z), V(l.w, l.h, l.z * 0.5), {
			Color = ColorSequence.new(l.color),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, l.size * 0.8, l.size * 0.5),
				NumberSequenceKeypoint.new(1, l.size * 1.3, l.size * 0.6),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, l.clear),
				NumberSequenceKeypoint.new(0.6, l.clear),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Speed = NumberRange.new(l.speed * 0.6, l.speed * 1.5),
			Lifetime = NumberRange.new(0.9, 2),
		}):Emit(FxVfx.count(l.n * dense))
	end
end

-- 海のしぶきの1本：at の上向きへ、水のかけらと細かいしずくを飛ばす。depth は奥行き（0 手前〜1 奥。奥ほど夜の青に沈む）
local function jet(parent: Instance, at: CFrame, width: number, n: number, speed: number, size: number, depth: number)
	local holder = part(parent, { Name = "Spray", Size = V(width, 0.4, width), CFrame = at, Transparency = 1 })
	-- 月を背にした水：出始めは白く、広がるほど青い陰になる
	local bright = Color3.fromRGB(222, 234, 250):Lerp(Color3.fromRGB(140, 170, 216), depth)
	local shade = Color3.fromRGB(112, 144, 198):Lerp(Color3.fromRGB(54, 84, 146), depth)
	local props: { [string]: any } = {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, bright),
			ColorSequenceKeypoint.new(0.3, bright:Lerp(shade, 0.35)),
			ColorSequenceKeypoint.new(1, shade),
		}),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.5, size * 0.2),
			NumberSequenceKeypoint.new(0.3, size * 1.05, size * 0.4),
			NumberSequenceKeypoint.new(1, size * 1.7, size * 0.6),
		}),
		-- 上へ引き伸ばして筋にし、落ちるころに元の形へほどく
		Squash = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(0.35, 0.18),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.3, 0.2),
			NumberSequenceKeypoint.new(0.7, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(0.7, 1.6),
		Speed = NumberRange.new(speed * 0.15, speed),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(13, 13),
		Acceleration = V(0, -32, 0),
		Drag = 0.4,
		Rotation = NumberRange.new(-20, 20),
		RotSpeed = NumberRange.new(-30, 30),
		LightEmission = 0,
		LightInfluence = 0,
	}
	local tex = atlas("ocean_spray", "smoke", props)
	FxVfx.emitter(holder, tex, props):Emit(FxVfx.count(n))
	-- 先に飛び出す、細かいしずくの筋
	FxVfx.emitter(holder, "orb", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(Color3.fromRGB(214, 230, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2, 0.1), NumberSequenceKeypoint.new(1, 0.04) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 0.8) }),
		Lifetime = NumberRange.new(0.9, 1.9),
		Speed = NumberRange.new(speed * 0.5, speed * 1.4),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(22, 22),
		Acceleration = V(0, -42, 0),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(0.9),
		LightEmission = 0.3,
		LightInfluence = 0,
	}):Emit(FxVfx.count(n * 2.2))
end

-- 外へ開いた輪。真ん中は空いて、箱と月が見える
local function spray(parent: Instance, cf: CFrame, radius: number, n: number, speed: number, size: number, lean: number)
	local AROUND = 9
	for i = 1, AROUND do
		local a = (i - 0.5) / AROUND * math.pi * 2
		local at = cf
			* CFrame.new(math.cos(a) * radius, 0, math.sin(a) * radius)
			* CFrame.fromAxisAngle(V(math.sin(a), 0, -math.cos(a)), -math.rad(lean))
		jet(parent, at, radius * 0.6, n / AROUND, speed, size, 0.35 + 0.35 * math.sin(a))
	end
end

-- 箱とくじらの後ろに立つ、横に続いたしぶき。両端ほど高く、外へ倒れる（真ん中の月を開ける）
local function crown(parent: Instance, cf: CFrame)
	local rng = Random.new(4)
	for row = 0, 1 do
		for i = -8, 8 do
			local k = i / 8
			local x = i * 6 + rng:NextNumber(-2, 2)
			local tall = 15 + 30 * math.abs(k) ^ 0.8 * rng:NextNumber(0.72, 1.12)
			local at = cf
				* CFrame.new(x, 0, 20 + row * 12 - 8 * k * k + rng:NextNumber(-2, 2))
				* CFrame.Angles(0, 0, -math.rad(20 * k + rng:NextNumber(-7, 7)))
			jet(parent, at, 4.5, 15, tall * (1 + 0.15 * row), rng:NextNumber(2.4, 4.6), 0.3 + 0.55 * row)
		end
	end
end

-- 部屋の水面：draw(高さ, 時刻) で動かす
local function pool(parent: Instance, room: CFrame): (number, number) -> ()
	local surface = part(parent, {
		Name = "Water",
		Size = V(90, 0.2, 90),
		Color = Color3.fromRGB(38, 132, 150),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.12,
		Transparency = 0.42,
		CFrame = room * CFrame.new(0, -3, 0),
	})
	local ripples: { Texture } = {}
	local caustic = Art.fx("caustic")
	if caustic then
		for i, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
			local t = Instance.new("Texture")
			t.Texture = caustic
			t.Face = face
			t.StudsPerTileU = 13
			t.StudsPerTileV = 13
			t.Color3 = AQUA
			t.Transparency = 0.45
			t.Parent = surface
			ripples[i] = t
		end
	end
	return function(y: number, t: number)
		surface.CFrame = room
			* CFrame.new(0, y, 0)
			* CFrame.Angles(math.rad(1.6 * math.sin(t * 5)), 0, math.rad(1.4 * math.cos(t * 4)))
		for i, r in ripples do
			r.OffsetStudsU = t * 3
			r.OffsetStudsV = t * (if i == 1 then 2 else -2)
		end
	end
end

-- 粒の絵は、粒として一度描かれるまで出ない。見えない大きさで出しておく
local function primer(parent: Instance, cf: CFrame)
	local holder = part(parent, { Name = "Primer", Size = Vector3.one * 0.1, CFrame = cf, Transparency = 1 })
	for key, fallback in { ocean_spray = "smoke", ocean_bubbles = "orb" } do
		local props: { [string]: any } = {
			Size = NumberSequence.new(0.05),
			Transparency = NumberSequence.new(0.9),
			Speed = NumberRange.new(0),
			Lifetime = NumberRange.new(1),
			Rate = 4,
			Enabled = true,
		}
		local tex = atlas(key, fallback, props)
		FxVfx.emitter(holder, tex, props)
	end
end

-- 先に読み込む物 ---------------------------------------------------------------

function Ocean.images(): { string }
	local list = {}
	for _, key in
		{
			"ocean_temple",
			"ocean_spray",
			"ocean_bubbles",
			"ocean_sheet",
			"caustic",
			"ring",
			"orb",
			"smoke",
			"lightband",
			"beam",
		}
	do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

function Ocean.prepareSounds()
	Sfx.prepare({ "fx_ocean_drop", "fx_ocean_flood", "fx_ocean_whale", "fx_ocean_breach", "fx_ocean_deep" })
	task.spawn(Kit.prepareMesh, "whale")
end

function Ocean.warm(folder: Instance, origin: CFrame)
	Ocean.prepareSounds()
	primer(folder, origin * CFrame.new(0, -0.6, 0))
	task.spawn(function()
		-- 模型の絵は、一度描かれないと読み込まれない。台座の中に小さく置いて、先に描いておく
		Kit.prepareMesh("whale")
		if folder.Parent then
			Kit.piece(folder, "whale", Enum.PartType.Ball, {
				Name = "WarmPiece",
				Size = Vector3.one * 0.3,
				CFrame = origin * CFrame.new(0, -0.6, 0),
			})
		end
		pcall(function()
			ContentProvider:PreloadAsync(Ocean.images())
		end)
	end)
end

-- 1〜2. 部屋：ひとしずく → 水があふれて、カメラを越える ------------------------------------

local function flood(p: any, tools: any, run: Kit.Run): boolean
	local st, room = p.st, run.room
	tools.bare(st)
	st.aura.Enabled = false
	local lamp = part(
		run.folder,
		{ Name = "Lamp", Size = Vector3.one, CFrame = room * CFrame.new(0, 1.4, -4), Transparency = 1 }
	)
	local light = Instance.new("PointLight")
	light.Color = AQUA
	light.Range = 18
	light.Brightness = 0
	light.Parent = lamp
	primer(run.folder, room * CFrame.new(0, 0.8, 0)) -- 宝箱の中
	FxCamera.cut(look(room, V(0.5, 2.8, -11.5), V(0, 1.5, 0)), 46)
	FxCamera.move(look(room, V(0, 2.4, -9.6), V(0, 1.3, 0)), 1.2 / run.speed(), "inOut", 46)
	tools.setLid(st, 3, 0.4)
	st.glow.Color = AQUA
	st.glow.Brightness = 3
	local drop = part(run.folder, {
		Name = "Drop",
		Shape = Enum.PartType.Ball,
		Size = V(0.22, 0.3, 0.22),
		Color = PEARL,
		Material = Enum.Material.Neon,
		Transparency = 1,
	})
	local landed = false
	if
		not run.play(1.15, function(_, t)
			if t < 0.35 then
				drop.Transparency = 0
				drop.CFrame = room * CFrame.new(0, 2 - 0.12 * (t / 0.35), -2.05) -- ふちにたまる
			elseif t < 0.6 then
				local f = (t - 0.35) / 0.25
				drop.CFrame = room * CFrame.new(0, 1.88 - 1.8 * f * f, -2.05 - 1.1 * f)
			elseif not landed then
				landed = true
				drop.Transparency = 1
				p.sfx("fx_ocean_drop")
				light.Brightness = 3
				local at = room * CFrame.new(0, 0.06, -3.15)
				for i = 1, 3 do
					task.delay((i - 1) * 0.13, function()
						if not run.over() then
							FxVfx.ringUp(run.folder, at, AQUA, 2 + i * 2.2, 0.6)
						end
					end)
				end
				FxVfx.burst(run.folder, at, AQUA, 20, 8, 0.25)
			end
		end)
	then
		return false
	end

	-- 水面が上がってくる
	p.sfx("fx_ocean_flood")
	local draw = pool(run.folder, room)
	FxCamera.move(look(room, V(0, 3, -11.4), V(0, 2.2, 0)), 1.7 / run.speed(), "inOut", 54)
	local under = false
	return run.play(2, function(u, t)
		local y = -3 + 15 * u ^ 1.7
		draw(y, t)
		local float = smooth((y - 0.4) / 5)
		tools.setChest(
			st,
			CFrame.new(0, 1.1 * float + 0.15 * math.sin(t * 5) * float, 0)
				* CFrame.Angles(0, 0, math.rad(5 * float * math.sin(t * 3))),
			3
		)
		if not under and room:PointToObjectSpace(FxCamera.current().Position).Y < y then
			under = true
			run.loop("fx_ocean_deep")
			FxCamera.shake(0.25)
			FxWorld.apply(MURK)
			light.Range = 34
			rush(run.folder, FxCamera.current(), 1)
			task.delay(0.3 / run.speed(), function()
				if not run.over() then
					rush(run.folder, FxCamera.current(), 1.4)
				end
			end)
		end
	end)
end

-- 3〜5. 海の底 -----------------------------------------------------------------

type Reef = {
	fish: { { board: BasePart, at: CFrame, speed: number } },
	kelp: { { board: BasePart, at: CFrame, phase: number } },
	ripples: { Texture },
	emitters: { ParticleEmitter },
	draw: (t: number) -> (),
}

local function reef(run: Kit.Run): Reef
	local folder = run.folder
	local rng = Random.new(6)
	local out: Reef = { fish = {}, kelp = {}, ripples = {}, emitters = {}, draw = function() end }
	-- 青い奥行き（いちばん外の壁と、明るい水面）
	for i = 0, 3 do
		part(folder, {
			Name = "Blue",
			Size = V(700, 320, 1),
			CFrame = DEEP * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 100, -300),
			Color = Color3.fromRGB(18, 92, 128),
			Material = Enum.Material.Neon,
		})
	end
	local function water(
		cf: CFrame,
		size: Vector3,
		color: Color3,
		face: Enum.NormalId,
		tile: number,
		clear: number
	): BasePart
		local b =
			part(folder, { Name = "Sheet", Size = size, CFrame = cf, Color = color, Material = Enum.Material.Sand })
		local caustic = Art.fx("caustic")
		if caustic then
			for k = 1, 2 do
				local t = Instance.new("Texture")
				t.Texture = caustic
				t.Face = face
				t.StudsPerTileU = tile * (if k == 1 then 1 else 1.7)
				t.StudsPerTileV = tile * (if k == 1 then 1 else 1.7)
				t.Color3 = Color3.fromRGB(190, 248, 255)
				t.Transparency = clear + (k - 1) * 0.15
				t.Parent = b
				table.insert(out.ripples, t)
			end
		end
		return b
	end
	water(DEEP * CFrame.new(0, -2.5, 0), V(640, 1, 640), Color3.fromRGB(86, 138, 142), Enum.NormalId.Top, 26, 0.45)
	local top =
		water(DEEP * CFrame.new(0, 78, 0), V(640, 1, 640), Color3.fromRGB(64, 176, 204), Enum.NormalId.Bottom, 34, 0.35)
	top.Material = Enum.Material.Neon
	-- 祭壇
	for i, s in { V(1.2, 15, 15), V(1.2, 19, 19) } do
		part(folder, {
			Name = "Altar",
			Shape = Enum.PartType.Cylinder,
			Size = s,
			CFrame = DEEP * CFrame.new(0, 0.6 - i * 1.2, 0.5) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(104, 128, 122),
			Material = Enum.Material.Slate,
			CastShadow = true,
		})
	end
	-- 神殿（手前ほどはっきり、奥ほど青い）
	local temple = Art.fx("ocean_temple")
	if temple then
		local all = Rect.new(0, 0, 800, 550)
		for _, c in
			{
				{ x = -74, z = 118, w = 84, color = Color3.fromRGB(28, 98, 128), flip = true },
				{ x = 78, z = 128, w = 92, color = Color3.fromRGB(26, 94, 126), flip = false },
				{ x = -46, z = 72, w = 54, color = Color3.fromRGB(56, 136, 158), flip = false },
				{ x = 50, z = 78, w = 58, color = Color3.fromRGB(54, 132, 156), flip = true },
				{ x = 0, z = 34, w = 60, color = Color3.fromRGB(188, 236, 236), flip = false },
			}
		do
			Kit.panel(
				folder,
				temple,
				DEEP * CFrame.new(c.x, c.w * 0.344 - 3.2, c.z),
				Vector2.new(c.w, c.w * 0.6875),
				all,
				c.color,
				c.flip
			)
		end
	end
	local sheet = Art.fx("ocean_sheet")
	if sheet then
		for i, c in
			{
				{ -15, -6, 17 },
				{ -20, -2, 22 },
				{ 16.5, -5, 19 },
				{ 22, -1, 16 },
				{ -23, 20, 17 },
				{ -30, 28, 23 },
				{ -17, 27, 12 },
				{ 24, 22, 18 },
				{ 33, 30, 24 },
				{ 18, 28, 12 },
			}
		do
			local near = c[2] < 0
			local at = DEEP * CFrame.new(c[1], -2.6, c[2])
			local board = Kit.panel(
				folder,
				sheet,
				at,
				Vector2.new(c[3], c[3]),
				KELP,
				if near then Color3.fromRGB(26, 62, 60) else Color3.fromRGB(92, 164, 146),
				i % 2 == 0
			)
			table.insert(out.kelp, { board = board, at = at * CFrame.new(0, c[3] / 2, 0), phase = i * 1.3 })
		end
		for i = 1, 6 do
			local w = rng:NextNumber(9, 15)
			local at = DEEP * CFrame.new(rng:NextNumber(-34, 26), rng:NextNumber(9, 26), rng:NextNumber(12, 31))
			local board =
				Kit.panel(folder, sheet, at, Vector2.new(w, w), FISH, Color3.fromRGB(150, 214, 232), i % 2 == 0)
			table.insert(
				out.fish,
				{ board = board, at = at, speed = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(2, 4) }
			)
		end
	end
	-- 差しこむ光
	for i = 1, 8 do
		local x = -44 + i * 10 + rng:NextNumber(-3, 3)
		FxVfx.lightShaft(
			folder,
			DEEP:PointToWorldSpace(V(x * 0.8 + 6, 76, 30)),
			DEEP:PointToWorldSpace(V(x, -2, 14 + (i % 3) * 8)),
			rng:NextNumber(5, 11),
			Color3.fromRGB(120, 220, 240)
		)
	end
	table.insert(
		out.emitters,
		bubbles(folder, DEEP * CFrame.new(0, -1, 8), V(60, 1, 40), { Rate = FxVfx.count(34), Enabled = true })
	)
	table.insert(
		out.emitters,
		bubbles(folder, DEEP * CFrame.new(0, 0.5, 0), V(9, 0.5, 6), { Rate = FxVfx.count(14), Enabled = true })
	)
	local lamp =
		part(folder, { Name = "Lamp", Size = Vector3.one, CFrame = DEEP * CFrame.new(-4, 7, -9), Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(206, 244, 255)
	light.Range = 24
	light.Brightness = 1.4
	light.Parent = lamp
	out.draw = function(t: number)
		for i, r in out.ripples do
			r.OffsetStudsU = t * (if i % 2 == 0 then 2.2 else -1.6)
			r.OffsetStudsV = t * (if i % 3 == 0 then -1.8 else 1.4)
		end
		for _, k in out.kelp do
			k.board.CFrame = k.at
				* CFrame.Angles(math.rad(3 * math.sin(t * 0.9 + k.phase)), 0, math.rad(4 * math.sin(t * 1.1 + k.phase)))
		end
		for _, f in out.fish do
			f.board.CFrame = f.at * CFrame.new(-f.speed * t, 0.5 * math.sin(t + f.speed), 0)
		end
	end
	return out
end

-- from は、部屋で最後に見ていたカメラ（箱からの相対）。同じ構図のまま海へ移る
local function seabed(p: any, tools: any, run: Kit.Run, from: CFrame): boolean
	local st = p.st
	local world = reef(run)
	local whale = Whale.new(run.folder, 2.5)
	local clock = 0
	local function swim(cf: CFrame, arch: number, flap: number?)
		if whale then
			whale.pose(DEEP * cf, clock, arch, flap)
		end
	end
	swim(CFrame.new(-150, 40, 40), 0)
	primer(run.folder, DEEP * CFrame.new(0, 0.8, 0))
	-- 沈んで、祭壇に着く
	FxCamera.cut(DEEP * CFrame.new(0, 15, 0) * from, 54)
	rush(run.folder, FxCamera.current(), 1.4)
	for _, d in run.folder:GetDescendants() do
		if d:IsA("ImageLabel") then
			d.ImageTransparency = 1
			run.change(d, 1.1, { ImageTransparency = 0 })
		end
	end
	FxCamera.move(look(DEEP, V(-1, 4.4, -19), V(0, 8.4, 8)), 1.9 / run.speed(), "out", 62)
	local touched = false
	if
		not run.play(1.75, function(_, t)
			clock = t
			world.draw(t)
			local u = math.clamp(t / 1.45, 0, 1)
			local y = 15 * (1 - u) ^ 1.8
			tools.setChest(
				st,
				CFrame.new(0.8 * math.sin(t * 2.4) * (1 - u), y, 0)
					* CFrame.Angles(
						math.rad(8 * (1 - u)),
						math.rad(-10 * (1 - u)),
						math.rad(9 * math.sin(t * 2.6) * (1 - u))
					),
				3
			)
			if u >= 1 and not touched then
				touched = true
				FxVfx.ringUp(run.folder, DEEP * CFrame.new(0, 0.1, 0), AQUA, 11, 0.8)
				bubbles(run.folder, DEEP * CFrame.new(0, 0.2, 0), V(8, 0.4, 5), { Speed = NumberRange.new(4, 9) }):Emit(
					FxVfx.count(40)
				)
			end
		end)
	then
		return false
	end

	-- くじらが頭の上を通る
	p.sfx("fx_ocean_whale")
	FxCamera.move(look(DEEP, V(-5, 2.2, -16.5), V(3, 13.5, 10)), 1.4 / run.speed(), "inOut", 68)
	if
		not run.play(2.7, function(u, _)
			local t = 1.75 + u * 2.7
			clock = t
			world.draw(t)
			local at = V(-66 + 128 * u, 23 - 5 * math.sin(u * math.pi), 20 - 10 * math.sin(u * math.pi))
			local ahead = V(
				-66 + 128 * (u + 0.02),
				23 - 5 * math.sin((u + 0.02) * math.pi),
				20 - 10 * math.sin((u + 0.02) * math.pi)
			)
			swim(CFrame.lookAt(at, ahead) * CFrame.Angles(0, 0, math.rad(-22 * math.sin(u * math.pi))), 0)
		end)
	then
		return false
	end

	-- ため：くじらが奥でこちらを向く。すき間から真珠の光
	run.exposure(1.2, -0.35)
	st.glow.Color = PEARL
	FxCamera.move(look(DEEP, V(0.4, 3, -13), V(0, 6.6, 4)), 1.3 / run.speed(), "inOut", 58)
	local lamp = part(
		run.folder,
		{ Name = "Pearl", Size = Vector3.one, CFrame = DEEP * CFrame.new(0, 2.4, -4), Transparency = 1 }
	)
	local pearl = Instance.new("PointLight")
	pearl.Color = PEARL
	pearl.Range = 22
	pearl.Brightness = 0
	pearl.Parent = lamp
	local beat = 0
	if
		not run.play(1.45, function(u, t)
			clock = 4.45 + t
			world.draw(clock)
			swim(
				CFrame.new(0, 13.5 - 1.5 * u, 66 - 38 * smooth(u)) * CFrame.Angles(math.rad(-17), 0, 0),
				0,
				1 - 0.7 * u
			)
			local a = u * u * run.calm
			tools.setChest(
				st,
				CFrame.new(math.sin(t * 60) * 0.08 * a, 0.25 * a, 0)
					* CFrame.Angles(0, 0, math.rad(math.sin(t * 46) * 3.5 * a)),
				3 + 8 * a * math.abs(math.sin(t * 26))
			)
			pearl.Brightness = 5 * u
			FxCamera.shake(0.03 * a)
			if t > beat * 0.42 then
				beat += 1
				p.sfx("fx_heartbeat")
				FxVfx.ringUp(run.folder, DEEP * CFrame.new(0, 1.9, -1), PEARL, 4 + beat * 1.4, 0.4)
			end
		end)
	then
		return false
	end

	-- 泡も、すべて止まる
	tools.setChest(st, CFrame.new(0, 0.25, 0), 2)
	for _, d in run.folder:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d.TimeScale = 0
		end
	end
	p.wait(0.4)
	if run.over() then
		return false
	end

	-- 解放：ふたが開き、光の柱に乗って真上へ
	for _, d in run.folder:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d.TimeScale = 1
		end
	end
	p.sfx("fx_open")
	p.sfx("fx_burst")
	p.impact(1, PEARL)
	FxCamera.shake(0.7)
	run.exposure(0.2, 0.15)
	st.glow.Color = GOLD
	FxVfx.hitSparks(run.folder, DEEP * CFrame.new(0, 2, 0), GOLD, 60, 60)
	FxVfx.shockwave(run.folder, DEEP * CFrame.new(0, 0.5, 0), AQUA, 46, 0.8)
	FxVfx.pillar(run.folder, DEEP:PointToWorldSpace(V(0, -1, 0.5)), 90, 9, AQUA)
	local wake = bubbles(run.folder, DEEP, V(7, 3, 6), {
		Rate = FxVfx.count(260),
		Speed = NumberRange.new(6, 26),
		Lifetime = NumberRange.new(0.5, 1),
		EmissionDirection = Enum.NormalId.Bottom,
		SpreadAngle = Vector2.new(30, 30),
		Enabled = true,
	})
	return run.play(0.78, function(u, t)
		clock += 0.016
		world.draw(clock)
		local y = 74 * u ^ 2.3
		tools.setChest(
			st,
			CFrame.new(0, y, 0) * CFrame.Angles(math.rad(-10 * u), math.rad(20 * u), 0),
			100 * math.min(1, t / 0.16)
		);
		(wake.Parent :: BasePart).CFrame = DEEP * CFrame.new(0, y - 1, 0)
		lamp.CFrame = DEEP * CFrame.new(0, y - 1, -5)
		swim(
			CFrame.new(0, 11 + y * 0.72, 28 - 10 * u) * CFrame.Angles(math.rad(-17 + 105 * smooth(u * 1.6)), 0, 0),
			-14 * u,
			1.6
		)
		FxCamera.cut(look(DEEP, V(1.4, 3 + y * 0.8, -13 + 2 * u), V(0, 5 + y * 1.08, 3)), 60 + 22 * u)
		if u > 0.76 then
			run.veil.fill(0.13)
		end
	end)
end

-- 6〜7. 水面を破って、満月の前へ ----------------------------------------------------

local function breach(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st, folder = p.st, run.folder
	local whale = Whale.new(folder, 2.7)
	local HIGH = 17
	p.sfx("fx_ocean_breach")
	p.sfx("fx_shockwave")
	p.impact(1, PEARL)
	FxCamera.shake(0.9)
	FxLighting.flash(1)
	crown(folder, world * CFrame.new(0, FLOAT, 0))
	spray(folder, world * CFrame.new(0, FLOAT, 6), 6, 90, 24, 2.2, 32)
	spray(folder, world * CFrame.new(-26, FLOAT, 21), 6, 110, 32, 3, 18) -- くじらが出る所
	for i = 1, 3 do
		task.delay((i - 1) * 0.14, function()
			if not run.over() then
				FxVfx.shockwave(
					folder,
					world * CFrame.new(0, FLOAT + 0.4, 0),
					if i == 2 then AQUA else PEARL,
					34 * i,
					1.1
				)
			end
		end)
	end
	local stop = tools.lidRays(st, folder, GOLD, 9, 15, false)
	local lamp = part(folder, { Name = "ChestLamp", Size = Vector3.one, CFrame = world, Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(214, 228, 255)
	light.Range = 16
	light.Brightness = 1.5
	light.Parent = lamp
	if whale then
		for i = 0, 5 do
			local at = Instance.new("Attachment")
			at.Position = V((i % 2 * 2 - 1) * 2, -3, -16 + i * 8)
			at.Parent = whale.part
			local e = FxVfx.emitter(at, "orb", {
				Color = ColorSequence.new(Color3.fromRGB(190, 218, 255)),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.12, 0.07),
					NumberSequenceKeypoint.new(1, 0.05),
				}),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.15),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Lifetime = NumberRange.new(0.5, 1.2),
				Speed = NumberRange.new(0, 5),
				SpreadAngle = Vector2.new(180, 180),
				Acceleration = V(0, -40, 0),
				Orientation = Enum.ParticleOrientation.VelocityParallel,
				Squash = NumberSequence.new(1.8),
				LightEmission = 0.3,
				LightInfluence = 0,
				Rate = FxVfx.count(60),
				Enabled = true,
			})
			task.delay(1.5 / run.speed(), function()
				e.Enabled = false
			end)
		end
	end
	local spin = if Motion.reduced() then 0 else 360
	local sang, dived, hits = false, false, 0
	local TOP, DOWN = 1.05, 1.75 -- 箱がいちばん高くなる時刻・水面に着く時刻
	local ok = run.play(3, function(_, t)
		-- 箱
		local y, turn, tilt = 0, 1, 0
		if t < TOP then
			local u = t / TOP
			y = -5 + (HIGH + 5) * (1 - (1 - u) ^ 2.7)
			turn = 0.94 * (1 - (1 - u) ^ 1.6)
			tilt = 16 * math.sin(u * math.pi)
		elseif t < DOWN then
			local u = (t - TOP) / (DOWN - TOP)
			y = HIGH * (1 - u ^ 2)
			turn = 0.94 + 0.06 * smooth(u * 1.2)
		else
			local u = t - DOWN
			y = -1.6 * math.exp(-2.6 * u) * math.sin(u * 7) -- 浮いて、ゆれておさまる
			tilt = 9 * math.exp(-2.2 * u) * math.sin(u * 6)
		end
		local chest = CFrame.new(0, y, 0) * CFrame.Angles(math.rad(-spin * turn), 0, math.rad(tilt))
		tools.setChest(st, chest, 112)
		lamp.CFrame = world * CFrame.new(-2, y + 3, -6)
		if t >= DOWN and hits == 0 then
			hits = 1
			stop()
			p.sfx("fx_lid_slam")
			FxCamera.shake(0.45)
			spray(folder, world * CFrame.new(0, FLOAT, 1.5), 5.2, 54, 14, 1.1, 42)
			FxVfx.shockwave(folder, world * CFrame.new(0, FLOAT + 0.3, 0), PEARL, 26, 1)
		end
		-- くじら：箱の後ろから飛び出し、上を越えて、右の海へ帰る
		local w = math.clamp((t - 0.12) / 2.35, 0, 1)
		if whale then
			local function path(k: number): Vector3
				return V(-34 + 74 * k, -24 + 196 * k * (1 - k) + 2 * k, 21 - 3 * k)
			end
			local at = path(w)
			local dir = path(w + 0.02) - at
			whale.pose(
				world * CFrame.lookAt(at, at + dir) * CFrame.Angles(0, 0, math.rad(12 * math.sin(w * math.pi))),
				t * 1.3,
				15 * math.sin(math.clamp(w * 1.15, 0, 1) * math.pi),
				0.5
			)
			if t > 0.75 and not sang then
				sang = true
				p.sfx("fx_ocean_whale")
			end
			if w > 0.84 and not dived then
				dived = true
				spray(folder, world * CFrame.new(30, FLOAT, 20), 7, 110, 36, 3.2, 20)
			end
		end
		-- カメラ：水面のすぐ上から見上げ、箱と一緒に下りる
		local fall = smooth((t - TOP - 0.1) / 0.9)
		FxCamera.cut(
			look(
				world,
				V(-1.5 + 2.5 * fall, 3 + 1.6 * fall, -24 + 9 * fall),
				V(0, 11.5 + 0.12 * y - 8.6 * fall, 4 - 3 * fall)
			),
			68 - 14 * fall
		)
	end)
	if hits == 0 then
		stop()
	end
	if not ok then
		return false
	end
	if whale then
		whale.part:Destroy()
	end
	tools.setChest(st, CFrame.new(), 112)
	return true
end

-- 9. カメラごと海に沈み、濁りの中で部屋に替わって、水が引いていく。品は画面の同じ所に残る
local function ebb(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st, room = p.st, run.room
	local camera = st.origin:ToObjectSpace(FxCamera.current())
	p.sfx("fx_ocean_flood")
	local under = false
	if
		not run.play(0.62, function(u)
			local at = world * CFrame.new(0, -(camera.Position.Y + 1.2) * u ^ 1.7, 0)
			tools.moveStage(st, at)
			FxCamera.cut(at * camera)
			if not under and (at * camera).Position.Y < SEA.Y + 0.3 then
				under = true
				run.loop("fx_ocean_deep")
				FxCamera.shake(0.3)
				FxWorld.apply(MURK)
				rush(run.folder, at * camera * CFrame.new(0, -3, 0), 1.6)
			end
		end)
	then
		return false
	end
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	tools.moveStage(st, room)
	FxCamera.cut(room * camera)
	rush(run.folder, room * camera, 1.6)
	local draw = pool(run.folder, room)
	local above = false
	local eye = camera.Position.Y
	return run.play(1.7, function(u, t)
		local y = eye + 4 - (eye + 7.5) * smooth(u) ^ 1.15
		draw(y, t)
		if not above and y < eye then
			above = true
			p.stopLoop("fx_ocean_deep")
			FxWorld.leave()
			for _, c in run.folder:GetChildren() do
				if c.Name == "Bubbles" then
					c:Destroy() -- 水の外に泡は残らない
				end
			end
		end
	end)
end

function Ocean.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "Ocean")
	local cover = run.veil.gui:FindFirstChildOfClass("Frame")
	if cover then
		cover.BackgroundColor3 = if Motion.reduced()
			then Color3.fromRGB(70, 130, 148)
			else Color3.fromRGB(150, 222, 236)
	end
	-- 板に貼る絵は、一度描かれるまで出ない。画面の隅にごく小さく薄く置いて、先に描いておく
	for i, key in { "ocean_spray", "ocean_bubbles", "ocean_temple", "ocean_sheet", "caustic" } do
		Create.new("ImageLabel", {
			Name = "Warm",
			Size = UDim2.fromOffset(2, 2),
			Position = UDim2.fromOffset(i * 2, 0),
			BackgroundTransparency = 1,
			ImageTransparency = 0.98,
			Image = Art.fx(key) or "",
			Parent = run.veil.gui,
		})
	end
	-- 夜の海の水を、部屋で演じている間に書いておく
	Workspace.Terrain:FillBlock(CFrame.new(SEA - V(0, WATER / 2, 0)), V(900, WATER, 900), Enum.Material.Water)
	run.onEnd(function()
		Workspace.Terrain:Clear() -- 部屋に地形はない（この端末に書いた海だけが消える）
	end)
	if not flood(p, tools, run) then
		run.bail()
		return
	end
	local from = (CFrame.new(st.root.Position) * st.origin.Rotation):ToObjectSpace(FxCamera.current())

	-- 海の底
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(UNDER)
	st.glow.Brightness = 3
	st.spot.Brightness = 0
	tools.moveStage(st, DEEP)
	st.shots = SHOTS
	if not seabed(p, tools, run, from) then
		run.bail()
		return
	end
	run.veil.fill(0.05)
	p.wait(0.07)
	if run.bail() then
		return
	end

	-- 夜の海。満月が箱の真後ろに来る向きにする
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	p.stopLoop("fx_ocean_deep")
	run.loop("fx_meadow_wind")
	FxWorld.apply(NIGHT)
	local moon = Lighting:GetMoonDirection()
	local world = CFrame.new(SEA - V(0, FLOAT, 0)) * CFrame.Angles(0, math.atan2(moon.X, moon.Z), 0)
	tools.moveStage(st, world)
	run.veil.recede(0.4 / run.speed(), 0.75)
	if not breach(p, tools, run, world) then
		run.bail()
		return
	end

	-- 大きな泡がカードを包んで、はじける
	local sheet = Art.fx("ocean_sheet")
	local bubble: BasePart? = if sheet
		then Kit.sprite(
			run.folder,
			sheet,
			world:PointToWorldSpace(V(0, 3, -1.4)),
			Vector2.new(1, 1),
			BUBBLE,
			Color3.new(1, 1, 1),
			false
		)
		else nil
	if bubble then
		local gui = bubble:FindFirstChildOfClass("BillboardGui") :: BillboardGui
		run.change(bubble, 0.6 * p.tempo, { CFrame = CFrame.new(world:PointToWorldSpace(V(0, 5.6, -1.4))) })
		run.change(gui, 0.55 * p.tempo, { Size = UDim2.fromScale(8.4, 8.4) })
	end
	tools.popCard(p)
	if bubble then
		bubble:Destroy()
		if not run.over() then
			local at = world * CFrame.new(0, 5.6, -1.4)
			FxVfx.burst(run.folder, at, PEARL, 46, 20, 0.35)
			FxVfx.ringUp(run.folder, at, AQUA, 7, 0.45)
		end
	end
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
	if not ebb(p, tools, run, world) then
		run.bail()
		return
	end
	run.finish()
	if p.ctx.alive() and not p.ctx.skipped() then
		p.sfx("fx_ocean_drop")
	end
end

return Ocean
