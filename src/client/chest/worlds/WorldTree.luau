--!strict
-- 最大の開封演出「世界樹」：台座のひびから芽が出る → 根が宝箱を抱えて天井を抜ける → 雲海の上 → 枝が弓のようにしなって
--   宝箱を空へ打ち上げる → いちばん高い所で開く → 降った光で満開になる → 花の上に着地して品が飛び出す → 部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/11_worldtree_*。
--   - 主役の形は「伸びる枝」。枝は樹皮の節を曲線に沿って並べた物（limb）で、伸びる・しなる・太るを全部これで作る。
--   - 花・雲は同じ模型の使い回し。ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Art = require("../../ui/Art")
local FxCamera = require("../FxCamera")
local FxLighting = require("../FxLighting")
local FxVfx = require("../FxVfx")
local FxWorld = require("../FxWorld")
local Kit = require("./Kit")
local Motion = require("../../ui/Motion")
local Sfx = require("../../audio/Sfx")

local part = FxVfx.part
local look = Kit.look
local V = Vector3.new

local WorldTree = {}

local CENTER = V(6000, 1200, -6000) -- 雲の上の枝の真ん中（地図から十分に離す）
local GROUND = -430 -- 地面の高さ（枝の真ん中から）
local CLOUD_Y = -17 -- 雲海の高さ
local ASCENT = 2 -- 空へ昇る秒

local BARK = { Color3.fromRGB(112, 78, 52), Color3.fromRGB(98, 68, 47), Color3.fromRGB(126, 90, 60) }
local LEAF = { Color3.fromRGB(112, 158, 58), Color3.fromRGB(142, 182, 70), Color3.fromRGB(88, 136, 56) }
local BLOSSOM = {
	Color3.fromRGB(236, 172, 190),
	Color3.fromRGB(240, 196, 206),
	Color3.fromRGB(228, 150, 176),
	Color3.fromRGB(242, 212, 212),
}
local GOLD = Color3.fromRGB(255, 196, 104)
local CREAM = Color3.fromRGB(255, 244, 220)
local PINK = Color3.fromRGB(255, 200, 214)
local HAZE = Color3.fromRGB(226, 206, 214) -- 遠くの雲がなじむ色

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5.2, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 5, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

-- 夕日の前の大きな空
local SKY: FxWorld.Env = {
	lighting = {
		ClockTime = 16.9,
		GeographicLatitude = 20,
		Brightness = 2,
		Ambient = Color3.fromRGB(158, 138, 142),
		OutdoorAmbient = Color3.fromRGB(178, 156, 160),
		ColorShift_Top = Color3.fromRGB(70, 40, 10),
		EnvironmentDiffuseScale = 0.4,
		EnvironmentSpecularScale = 0.3,
	},
	atmosphere = {
		Density = 0.26,
		Offset = 0.1,
		Haze = 1.6,
		Glare = 0.4,
		Color = Color3.fromRGB(255, 226, 206),
		Decay = Color3.fromRGB(170, 150, 190),
	},
	grade = { Brightness = 0.01, Saturation = 0, Contrast = 0.06, TintColor = Color3.fromRGB(255, 250, 244) },
	bloom = { Intensity = 0.35, Size = 30, Threshold = 2 },
	rays = { Intensity = 0.06 },
	exposure = -0.2,
	wind = V(8, 0, 3),
}

-- 枝 ------------------------------------------------------------------------

type Limb = { parts: { BasePart } }

local function limb(parent: Instance, n: number, tint: number?, key: string?): Limb
	local parts = {}
	for i = 1, n do
		parts[i] = Kit.piece(parent, key or "bark", Enum.PartType.Cylinder, {
			Name = "Bark",
			Size = V(0.05, 0.05, 0.05),
			Color = BARK[((tint or 0) + i // 5) % #BARK + 1],
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CastShadow = true,
		})
	end
	return { parts = parts }
end

-- 枝の節を曲線に並べる。at は座標の元、grow は伸び具合（0〜1）、r0・r1 は根元と先の太さ
--   coil を渡すと、曲線のまわりを巻く（より合わさった枝）：半径・巻く回数・始まりの角度（度）
type Coil = { radius: number, turns: number, phase: number }
local function lay(l: Limb, at: CFrame, points: { Vector3 }, r0: number, r1: number, grow: number, coil: Coil?)
	local n = #l.parts
	local function pointAt(t: number): Vector3
		local pos = Kit.curve(points, t)
		if coil then
			local dir = Kit.curve(points, math.min(1, t + 0.01)) - Kit.curve(points, math.max(0, t - 0.01))
			local frame =
				CFrame.lookAt(pos, pos + dir, if math.abs(dir.Unit.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis)
			local a = math.rad(coil.phase) + t * coil.turns * math.pi * 2
			pos = frame:PointToWorldSpace(V(math.cos(a) * coil.radius, math.sin(a) * coil.radius, 0))
		end
		return pos
	end
	if grow <= 0.001 then
		for _, b in l.parts do
			b.Transparency = 1
		end
		return
	end
	local prev = pointAt(0)
	for i, b in l.parts do
		local t = i / n * grow
		local pos = pointAt(t)
		local length = (pos - prev).Magnitude
		if length > 0.001 then
			local mid = (i - 0.5) / n * grow
			local tip = math.clamp((grow - mid) * 5 + 0.12, 0, 1) -- 伸びている先は細い
			local d = (r0 + (r1 - r0) * mid) * 2 * tip
			b.Size = V(length + d * 0.55, d, d)
			b.CFrame = at * CFrame.lookAt((prev + pos) / 2, pos) * CFrame.Angles(0, math.rad(90), 0)
			b.Transparency = 0
		end
		prev = pos
	end
end

-- 0 から少し行きすぎて 1 に落ち着く
local function pop(u: number): number
	u = math.clamp(u, 0, 1)
	local c = 1.9
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- 花・葉のかたまり
type Puff = { part: BasePart, size: Vector3, delay: number }
local function puff(parent: Instance, key: string, pos: CFrame, size: number, color: Color3): Puff
	local s = V(size, size * 0.85, size)
	return {
		part = Kit.piece(parent, key, Enum.PartType.Ball, {
			Name = "Blossom",
			Size = V(0.05, 0.05, 0.05),
			CFrame = pos * CFrame.Angles(math.random() * 0.5, math.random() * 6.3, math.random() * 0.5),
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
		}),
		size = s,
		delay = 0,
	}
end

local function open(b: Puff, u: number)
	if u <= 0 then
		return
	end
	b.part.Transparency = 0
	b.part.Size = b.size * math.max(0.02, pop(u))
end

-- 花びら --------------------------------------------------------------------

local function petals(parent: Instance, at: CFrame, box: Vector3, props: { [string]: any }): ParticleEmitter
	local holder = part(parent, { Name = "Petals", Size = box, CFrame = at, Transparency = 1 })
	local sheet = Art.fx("petal") ~= nil
	local base: { [string]: any } = {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(if sheet then Color3.new(1, 1, 1) else PINK),
		Size = FxVfx.seq(0.55, 0.45),
		Transparency = FxVfx.fade(),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = V(2, -3, 0),
		Drag = 0.8,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-140, 140),
		LightEmission = 0.15,
		LightInfluence = 0.3,
	}
	if sheet then
		base.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		base.FlipbookMode = Enum.ParticleFlipbookMode.Random
		base.FlipbookFramerate = NumberRange.new(0)
	end
	for k, v in props do
		base[k] = v
	end
	return FxVfx.emitter(holder, if sheet then "petal" else "feather", base)
end

-- 先に読み込む物 ---------------------------------------------------------------

local MESHES = { "bark", "blossom", "leaf", "bud" }

function WorldTree.images(): { string }
	local list = {}
	for _, key in { "petal", "clouds", "cloudsea", "sparkle", "beam", "ring", "smoke" } do
		local id = Art.fx(key)
		if id then
			table.insert(list, id)
		end
	end
	for _, key in MESHES do
		local row = Art.mesh(key)
		if row and row.texture then
			table.insert(list, row.texture)
		end
	end
	return list
end

function WorldTree.prepareSounds()
	Sfx.prepare({ "fx_tree_sprout", "fx_tree_grow", "fx_tree_snap", "fx_tree_bloom" })
	for _, key in MESHES do
		task.spawn(Kit.prepareMesh, key)
	end
end

function WorldTree.warm(folder: Instance, origin: CFrame)
	WorldTree.prepareSounds()
	petals(folder, origin * CFrame.new(0, -0.6, 0), Vector3.one * 0.1, {
		Size = NumberSequence.new(0.05),
		Speed = NumberRange.new(0),
		Acceleration = Vector3.zero,
		Rate = 4,
		Enabled = true,
	})
	task.spawn(function()
		-- 模型の絵は、一度描かれないと読み込まれない。台座の中に小さく置いて、先に描いておく
		for i, key in MESHES do
			Kit.prepareMesh(key)
			if folder.Parent then
				Kit.piece(folder, key, Enum.PartType.Ball, {
					Name = "WarmPiece",
					Size = Vector3.one * 0.3,
					CFrame = origin * CFrame.new(i * 0.4 - 1, -0.6, 0),
				})
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(WorldTree.images())
		end)
	end)
end

-- 1〜2. 部屋：芽が出て、根が宝箱を抱え上げる ------------------------------------------

local function sprout(p: any, tools: any, run: Kit.Run): boolean
	local st, room = p.st, run.room
	tools.bare(st)
	st.aura.Enabled = false
	local lamp = part(run.folder, {
		Name = "SeedLamp",
		Size = Vector3.one,
		CFrame = room * CFrame.new(0, 1.2, -4),
		Transparency = 1,
	})
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 14
	light.Brightness = 0
	light.Parent = lamp
	FxCamera.cut(look(room, V(0.6, 2.6, -11.5), V(0, 1.4, 0)), 46)
	FxCamera.move(look(room, V(0, 2, -9.2), V(0, 1.1, 0)), 1.4 / run.speed(), "inOut", 44)

	-- すき間の光 → しずくが1粒 → 芽
	tools.setLid(st, 3, 0.4)
	st.glow.Brightness = 2.5
	p.sfx("fx_tree_sprout")
	local drop = part(run.folder, {
		Name = "Seed",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.3,
		Color = CREAM,
		Material = Enum.Material.Neon,
		Transparency = 1,
	})
	local seed = V(0, 0.05, -3.3)
	local stem = limb(run.folder, 5, 0, "stem") -- 模型のない鍵：緑の細い筒
	for _, b in stem.parts do
		b.Color = LEAF[2]
	end
	local leaves = {}
	for i = 1, 2 do
		leaves[i] = part(run.folder, {
			Name = "Leaf",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.05,
			Color = LEAF[i],
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = leaves[i]
	end
	local landed = false
	local ok = run.play(1.4, function(_, t)
		if t < 0.4 then
			local f = t / 0.4
			drop.Transparency = 0
			drop.CFrame = room * CFrame.new(0, 2 - 1.95 * f * f, -2.1 - 1.2 * f)
		elseif not landed then
			landed = true
			drop.Transparency = 1
			FxVfx.floor(run.folder, room * CFrame.new(seed) * CFrame.new(0, 0.05, 0), "crack", GOLD, 5, 0)
			FxVfx.burst(run.folder, room * CFrame.new(seed), GOLD, 26, 9, 0.35)
			FxVfx.ringUp(run.folder, room * CFrame.new(seed), GOLD, 5, 0.5)
			light.Brightness = 3
		end
		local g = math.clamp((t - 0.45) / 0.6, 0, 1)
		lay(stem, room, { seed, seed + V(0.1, 0.5, 0), seed + V(0, 1.1, -0.1) }, 0.1, 0.06, smooth(g))
		for i, l in leaves do
			local o = pop((t - 0.8) / 0.45)
			if t > 0.8 then
				local side = if i == 1 then -1 else 1
				l.Transparency = 0
				l.Size = V(0.85, 0.1, 0.42) * math.max(0.05, o)
				l.CFrame = room
					* CFrame.new(seed + V(side * 0.42 * o, 1.12 + 0.12 * o, -0.1))
					* CFrame.Angles(0, 0, math.rad(side * 24))
			end
		end
	end)
	if not ok then
		return false
	end

	-- 根があふれ出て、箱を両わきから抱えて持ち上げる
	p.sfx("fx_tree_grow")
	p.loop("fx_rumble")
	FxCamera.move(look(room, V(-2.6, 3.4, -13.5), V(0, 3, 0)), 1.3 / run.speed(), "out", 56)
	FxVfx.debris(run.folder, room:PointToWorldSpace(V(0, 0.3, -3)), Color3.fromRGB(92, 82, 74), 18, 16)
	local roots = {}
	for i = 1, 8 do
		roots[i] = limb(run.folder, 11, i)
	end
	local tufts = {}
	for i = 1, 10 do
		tufts[i] = puff(run.folder, "leaf", room, 1.8 + math.random() * 0.8, LEAF[i % 3 + 1])
	end
	ok = run.play(1.4, function(u, t)
		local h = 2.6 * smooth((u - 0.18) / 0.7)
		local sway = math.sin(t * 9) * (1 - u) * run.calm
		tools.setChest(
			st,
			CFrame.new(sway * 0.12, h, 0)
				* CFrame.Angles(math.rad(sway * 3), 0, math.rad(-9 * smooth(u * 1.4) + sway * 5)),
			3 + 2 * math.abs(math.sin(t * 20))
		)
		FxCamera.shake(0.03)
		for i, l in roots do
			local side = if i % 2 == 0 then 1 else -1
			local k = (i + 1) // 2 -- 1〜4
			local g = smooth((u - 0.06 * (k - 1)) / 0.72)
			local pts
			if k <= 2 then
				-- 両わきを抱える根
				local z = if k == 1 then -1.6 else 1.2
				pts = {
					V(side * 0.5, -0.4, -3.2),
					V(side * 3.4, 0.7, z - 1.6),
					V(side * (4.9 - k * 0.2), 1.2 + h * 0.6, z),
					V(side * 4.1, 2.4 + h, z + 0.3),
					V(side * 2.9, 3.4 + h * 0.96, z - 0.5),
				}
			else
				-- 下から支える根
				local z = if k == 3 then -2.4 else 2.6
				pts = {
					V(side * 4.2, -0.6, z * 1.3),
					V(side * 2.6, 0.4 + h * 0.25, z),
					V(side * 1.2, h * 0.75, z * 0.4),
					V(side * -1.6, h - 0.25, 0),
				}
			end
			lay(l, room, pts, 0.62 - 0.05 * k, 0.16, g)
		end
		for i, b in tufts do
			local l = roots[(i - 1) % 4 + 1]
			local host = l.parts[5 + (i * 3) % 6]
			b.part.CFrame = host.CFrame * CFrame.new(0, 0.5, 0)
			open(b, (u - 0.45 - i * 0.03) / 0.3)
		end
	end)
	p.stopLoop("fx_rumble")
	return ok
end

-- 3. 空へ：枝が宝箱を抱いたまま、ぐんぐん伸びる ------------------------------------------

local function ascend(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st = p.st
	local folder = Instance.new("Folder")
	folder.Name = "Ascent"
	folder.Parent = run.folder
	-- 遠い地面：読み込み済みの地図の絵
	local ground = part(folder, {
		Name = "Ground",
		Size = V(2040, 1, 2040),
		CFrame = world * CFrame.new(0, GROUND, 0),
		Color = Color3.fromRGB(124, 146, 84),
		Material = Enum.Material.Grass,
	})
	local map = Workspace:FindFirstChild("MAP")
	local picture = if map then map:FindFirstChild("World Map", true) else nil
	if picture and picture:IsA("Decal") then
		local d = Instance.new("Decal")
		d.Texture = picture.Texture
		d.Face = Enum.NormalId.Top
		d.Color3 = Color3.fromRGB(214, 236, 196)
		d.Parent = ground
	end
	local sprite = Art.fx("clouds")
	if sprite then
		for i = 1, 16 do
			local a = i * 2.4
			local r = 30 + (i * 17) % 60
			local w = 40 + (i % 4) * 14
			local half = if i % 2 == 0 then 0 else 512
			Kit.sprite(
				folder,
				sprite,
				world:PointToWorldSpace(V(math.cos(a) * r, -350 + i * 19, math.sin(a) * r)),
				Vector2.new(w, w * 0.45),
				Rect.new(0, half, 1024, half + 512),
				Color3.new(1, 1, 1),
				i % 3 == 0
			)
		end
	end
	local strands, hugs, sides = {}, {}, {}
	for i = 1, 3 do
		strands[i] = limb(folder, 20, i)
	end
	for i = 1, 4 do
		hugs[i] = limb(folder, 8, i)
	end
	for i = 1, 9 do
		local a = i * 2.1
		local dir = V(math.cos(a), 0, math.sin(a))
		if dir.Z < -0.5 then
			dir = V(dir.X, 0, 0.3).Unit -- 手前の枝はカメラをふさぐ
		end
		local y = -285 + i * 28
		local tips = {}
		for k = 1, 3 do
			tips[k] = puff(
				folder,
				"leaf",
				world * CFrame.new(dir * (9 + k * 4) + V(0, y + 3 + k * 1.6, 2)),
				8 + k,
				LEAF[(i + k) % 3 + 1]
			)
		end
		sides[i] = { limb = limb(folder, 6, i), dir = dir, y = y, tips = tips }
	end
	local start = -300
	local lamp = part(folder, { Name = "RideLamp", Size = Vector3.one, CFrame = world, Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 206)
	light.Range = 22
	light.Brightness = 2.4
	light.Parent = lamp
	local streaks = FxVfx.emitter(
		part(folder, { Name = "Streaks", Size = V(60, 1, 60), CFrame = world, Transparency = 1 }),
		"streak",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(CREAM),
			Size = FxVfx.seq(2.2, 2.2),
			Transparency = NumberSequence.new(0.55),
			Lifetime = NumberRange.new(0.25, 0.4),
			Speed = NumberRange.new(150, 220),
			EmissionDirection = Enum.NormalId.Bottom,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Rate = FxVfx.count(60),
			Enabled = true,
		}
	)
	local ok = run.play(ASCENT, function(u, t)
		local y = start + (CLOUD_Y + 4 - start) * (0.35 * u + 0.65 * u * u)
		local wob = math.sin(t * 7) * run.calm
		local chest = CFrame.new(0, y, 0)
			* CFrame.Angles(math.rad(wob * 3), math.rad(-14 + 26 * u), math.rad(-9 + wob * 4))
		tools.setChest(st, chest, 4 + 2 * math.abs(math.sin(t * 16)))
		lamp.CFrame = world * CFrame.new(2, y + 6, -8);
		(streaks.Parent :: BasePart).CFrame = world * CFrame.new(0, y + 40, 0)
		-- 幹：より合わさった3本。下へ行くほど節を長くする
		for i, l in strands do
			local prev: Vector3? = nil
			for k = 0, #l.parts do
				local f = k / #l.parts
				local depth = 2 + (y - GROUND) * f * f
				local a = (y - depth) * 0.12 + i * math.pi * 2 / 3
				local r = 1.5 + 2.6 * math.min(1, f * 4)
				local pos = V(math.cos(a) * r, y - depth, 1.5 + math.sin(a) * r)
				if prev then
					local b = l.parts[k]
					local d = 2.2 + 3.4 * math.min(1, f * 3)
					b.Size = V((pos - prev).Magnitude + d * 0.5, d, d)
					b.CFrame = world * CFrame.lookAt((pos + prev) / 2, pos) * CFrame.Angles(0, math.rad(90), 0)
					b.Transparency = 0
				end
				prev = pos
			end
		end
		for i, l in hugs do
			local side = if i % 2 == 0 then 1 else -1
			local z = if i <= 2 then -1.7 else 1.5
			lay(l, world * chest, {
				V(0, -3, 1.5),
				V(side * 3, -1.9, z),
				V(side * 4.5, 0.4, z),
				V(side * 4, 2.8, z + 0.2),
				V(side * 2.7, 3.9, z),
			}, 0.95, 0.22, 1)
		end
		for _, s in sides do
			local g = smooth((y - s.y + 6) / 46)
			if g > 0 then
				lay(s.limb, world, {
					V(0, s.y - 8, 1.5),
					s.dir * 7 + V(0, s.y - 1, 1.5),
					s.dir * 15 + V(0, s.y + 3, 1.5),
					s.dir * 24 + V(0, s.y + 10, 1.5),
				}, 1.5, 0.35, g)
				for k, b in s.tips do
					open(b, (g - 0.35 - k * 0.12) / 0.4)
				end
			end
		end
		local eye = V(5.5 - 9 * u, y + 12, -11)
		FxCamera.cut(look(world, eye, V(0, y - 3.4, 0.5)), 74)
		if u > 0.86 then
			run.veil.fill(0.16) -- 雲に入る
		end
	end)
	folder:Destroy()
	return ok
end

-- 4〜. 雲の上の世界樹 -----------------------------------------------------------

type Twig = { limb: Limb, t: number, out: Vector3, buds: { BasePart }, puffs: { Puff } }
type Cloud = { part: BasePart, pos: Vector3 }
type Crown = {
	bow: { Limb },
	twigs: { Twig },
	puffs: { Puff },
	clouds: { Cloud },
	pose: (sag: number, force: boolean?) -> (),
}

-- 宝箱を乗せた弓の枝。sag だけ真ん中が下がる
local function bowPoints(sag: number): { Vector3 }
	local pull = sag * 0.35
	return {
		V(-62 + pull, 30, 10),
		V(-36 + pull, 11 - sag * 0.12, 4),
		V(-15 + pull * 0.6, 0.2 - sag * 0.55, 1),
		V(0, -2.4 - sag, 0),
		V(15 - pull * 0.6, 0.2 - sag * 0.55, 1),
		V(36 - pull, 11 - sag * 0.12, 4),
		V(62 - pull, 30, 10),
	}
end

local function crown(run: Kit.Run, world: CFrame): Crown
	local folder = run.folder
	local rng = Random.new(11)
	local bow = {}
	for i = 1, 3 do
		bow[i] = limb(folder, 26, i)
	end
	-- 弓から上へ出る小枝（つぼみ → 花）
	local twigs: { Twig } = {}
	for i = 1, 16 do
		local left = i % 2 == 0
		local k = (i + 1) // 2 -- 1〜7
		local t = if left then 0.05 + k * 0.045 else 0.95 - k * 0.045
		local out = V((if left then -1 else 1) * rng:NextNumber(3, 9), rng:NextNumber(6, 12), rng:NextNumber(-3, 10))
		local buds, puffs = {}, {}
		for n = 1, 4 do
			buds[n] = Kit.piece(folder, "bud", Enum.PartType.Ball, {
				Name = "Bud",
				Size = Vector3.one * rng:NextNumber(3, 4.2),
				Color = BLOSSOM[3],
				Material = Enum.Material.SmoothPlastic,
			})
			puffs[n] = puff(folder, "blossom", world, rng:NextNumber(6.5, 9.5), BLOSSOM[rng:NextInteger(1, #BLOSSOM)])
		end
		twigs[i] = { limb = limb(folder, 6, i), t = t, out = out, buds = buds, puffs = puffs }
	end
	-- まわりへ広がる大枝と、満開の花
	for i = 1, 13 do
		local a = math.rad(-52 + (i - 1) * 284 / 12) -- 手前（カメラの側）はあける
		local dir = V(math.cos(a), 0, math.sin(a))
		local long = rng:NextNumber(62, 92)
		local l = limb(folder, 10, i)
		lay(l, world, {
			V(0, -14, 8),
			dir * (long * 0.3) + V(0, -10, 8),
			dir * (long * 0.65) + V(0, -6 + rng:NextNumber(-2, 3), 8),
			dir * long + V(0, rng:NextNumber(0, 10), 8),
		}, 3.2, 0.7, 1)
		-- つぼみの小枝（満開の花が開くと、その中に隠れる）
		for k = 5, 10 do
			local host = l.parts[k]
			Kit.piece(folder, "bud", Enum.PartType.Ball, {
				Name = "Bud",
				Size = Vector3.one * rng:NextNumber(7, 10),
				CFrame = CFrame.new(host.Position + V(rng:NextNumber(-2, 2), 2.5, rng:NextNumber(-2, 2)))
					* CFrame.Angles(0, rng:NextNumber(0, 6), 0),
				Color = BLOSSOM[3],
				Material = Enum.Material.SmoothPlastic,
			})
		end
	end
	local puffs: { Puff } = {}
	for i = 1, 190 do
		local r = 7 + 88 * math.sqrt(i / 190)
		local a = i * 2.39996
		local x, z = math.cos(a) * r, math.sin(a) * r + 6
		if not (z < -9 and math.abs(x) < 26) then -- カメラの前はあける
			local y = -9 + r * 0.05 + rng:NextNumber(-2.5, 2.5) + math.max(0, z) * 0.05
			if z < 0 then
				y -= 3 + math.min(9, -z * 0.18)
			end
			local b = puff(
				folder,
				"blossom",
				world * CFrame.new(x, y, z),
				rng:NextNumber(14, 20) + r * 0.05,
				BLOSSOM[rng:NextInteger(1, #BLOSSOM)]
			)
			b.delay = r / 95 * 0.85
			table.insert(puffs, b)
		end
	end
	-- 雲海：下に敷く絵の床と、その上に立つ雲の絵（いつもカメラを向く）
	local floor = part(folder, {
		Name = "CloudFloor",
		Size = V(2040, 1, 2040),
		CFrame = world * CFrame.new(0, CLOUD_Y - 15, 0),
		Color = Color3.fromRGB(214, 204, 222),
		Material = Enum.Material.SmoothPlastic,
	})
	local sea = Art.fx("cloudsea")
	if sea then
		local t = Instance.new("Texture")
		t.Texture = sea
		t.Face = Enum.NormalId.Top
		t.StudsPerTileU = 210
		t.StudsPerTileV = 210
		t.Parent = floor
	end
	local clouds: { Cloud } = {}
	local sprite = Art.fx("clouds")
	if sprite then
		for i = 1, 84 do
			local r = 44 + 410 * (i / 84) ^ 1.5
			local a = i * 2.39996 + 0.6
			local w = rng:NextNumber(46, 66) * (1 + r / 170)
			local pos = V(math.cos(a) * r, CLOUD_Y - 8 + w * 0.12, math.sin(a) * r)
			if pos.Z < 0 and r < 110 then
				pos -= V(0, 9, 0) -- 手前の雲が枝とカメラにかぶらないように
			end
			local half = if i % 2 == 0 then 0 else 512
			local c = Kit.sprite(
				folder,
				sprite,
				world:PointToWorldSpace(pos),
				Vector2.new(w, w * 0.45),
				Rect.new(0, half, 1024, half + 512),
				Color3.new(1, 1, 1):Lerp(HAZE, math.min(0.45, r / 900)),
				i % 3 == 0
			)
			if r < 130 then
				table.insert(clouds, { part = c, pos = pos })
			end
		end
	end

	local last = math.huge
	local function pose(sag: number, force: boolean?)
		if not force and math.abs(sag - last) < 0.01 then
			return
		end
		last = sag
		local pts = bowPoints(sag)
		for i, l in bow do
			lay(l, world, pts, 1.35, 1.35, 1, { radius = 1.25, turns = 3.5, phase = i * 120 })
		end
		for _, w in twigs do
			local from = Kit.curve(pts, w.t)
			local tip = from + w.out
			lay(
				w.limb,
				world,
				{ from, from + w.out * V(0.75, 0.22, 0.7), from + w.out * V(1.15, 0.66, 1), tip },
				0.8,
				0.16,
				1
			)
			for n, b in w.buds do
				local u = 0.36 + n * 0.16
				local pos = from:Lerp(tip, u) + V(math.sin(n * 4 + w.t * 40) * 1.6, 1.1, math.cos(n * 5) * 1.4)
				b.CFrame = world * CFrame.new(pos) * CFrame.Angles(0, n * 1.7 + w.t * 25, 0)
				w.puffs[n].part.CFrame = world * CFrame.new(pos + V(0, 0.6, 0)) * CFrame.Angles(0, n * 2 + w.t * 30, 0)
			end
		end
	end
	pose(0, true)
	return { bow = bow, twigs = twigs, puffs = puffs, clouds = clouds, pose = pose }
end

-- 山場：しなる → 止まる → 打ち上げる → 開く → 満開 → 着地
local function launch(p: any, tools: any, run: Kit.Run, world: CFrame, tree: Crown): boolean
	local st, folder = p.st, run.folder
	local SAG = 9
	local glow = Instance.new("PointLight")
	glow.Color = CREAM
	glow.Range = 30
	glow.Brightness = 1
	local lamp = part(folder, { Name = "ChestLamp", Size = Vector3.one, CFrame = world, Transparency = 1 })
	glow.Parent = lamp

	-- ため：枝が弓のように下へしなり、箱が雲に沈む
	p.sfx("fx_tree_grow")
	p.loop("fx_rumble")
	run.exposure(1.3, -0.55)
	run.change(Workspace, 1, { GlobalWind = V(1, 0, 0) })
	FxCamera.move(look(world, V(0.6, -1.5, -19), V(0, -5.2, 0)), 1.55 / run.speed(), "inOut", 56)
	local beat = 0
	local ok = run.play(1.6, function(u, t)
		local sag = SAG * (1 - (1 - u) ^ 2.2)
		tree.pose(sag)
		local a = u * u * run.calm
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 60) * 0.1 * a, -sag, 0) * CFrame.Angles(0, 0, math.rad(math.sin(t * 47) * 4 * a)),
			3 + 7 * a * math.abs(math.sin(t * 27))
		)
		lamp.CFrame = world * CFrame.new(0, 3 - sag, -3)
		glow.Brightness = 1 + 2.5 * u
		FxCamera.shake(0.035 * a)
		if t > beat * 0.45 then
			beat += 1
			p.sfx("fx_heartbeat")
			FxVfx.ringUp(folder, world * CFrame.new(0, 1.8 - sag, -1), GOLD, 4 + beat, 0.4)
		end
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return false
	end
	tools.setChest(st, CFrame.new(0, -SAG - 0.3, 0), 0)
	p.wait(0.4) -- すべて止まる
	if run.over() then
		return false
	end

	-- 解放：枝がはね返り、宝箱が空へ飛ぶ。雲に大穴があく
	p.sfx("fx_tree_snap")
	p.sfx("fx_burst")
	p.sfx("fx_shockwave")
	p.impact(1, CREAM)
	FxCamera.shake(0.8)
	run.exposure(0.25, -0.25)
	Workspace.GlobalWind = V(40, 0, 10)
	run.change(Workspace, 2.5, { GlobalWind = V(8, 0, 3) })
	FxVfx.shockwave(folder, world * CFrame.new(0, -8, 0), CREAM, 90, 1.1)
	FxVfx.shockwave(folder, world * CFrame.new(0, -4, 0), GOLD, 50, 0.8)
	local gust = FxVfx.emitter(FxVfx.anchor(folder, world * CFrame.new(0, -12, 0)), "smoke", {
		Color = ColorSequence.new(Color3.fromRGB(255, 246, 244)),
		Size = FxVfx.seq(7, 20),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(40, 90),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 2.5,
		LightEmission = 0.3,
	})
	gust:Emit(FxVfx.count(26))

	local HIGH = 25
	local opened = false
	local rays: (() -> ())? = nil
	local columns: { Instance } = {}
	local clock = 0
	local spun = if Motion.reduced() then 0 else 360
	-- 雲の輪：外へ押し出されて、ゆっくり戻る
	local function parting(t: number)
		local edge = 100 * (1 - math.exp(-2.6 * t))
		for _, c in tree.clouds do
			local flat = V(c.pos.X, 0, c.pos.Z)
			local r = math.max(1, flat.Magnitude)
			local push = math.max(0, edge - r) * 0.62
			local lift = 13 * math.exp(-((r - edge) / 16) ^ 2) * math.exp(-1.1 * t)
			c.part.CFrame = c.part.CFrame.Rotation + (world * (c.pos + flat / r * push + V(0, lift, 0)))
		end
	end
	local function spring(t: number): number
		return SAG * math.exp(-2.6 * t) * math.cos(t * 12)
	end
	ok = run.play(1.95, function(_, t)
		clock = t
		tree.pose(spring(t))
		parting(t)
		local rise = math.clamp(t / 0.85, 0, 1)
		local y = -SAG + (HIGH + SAG) * (1 - (1 - rise) ^ 2.6)
		if t > 0.85 then
			y += 0.9 * math.sin((t - 0.85) * 3.2) -- いちばん高い所で一瞬ゆっくり
		end
		local turn = smooth(rise) * spun
		local lid = 0
		if t > 0.72 then
			lid = 150 * pop((t - 0.72) / 0.2) - 22 * smooth((t - 0.95) / 0.5)
		end
		local chest = CFrame.new(0, y, 0) * CFrame.Angles(math.rad(-turn), 0, math.rad(14 * math.sin(rise * math.pi)))
		tools.setChest(st, chest, math.max(0, lid))
		lamp.CFrame = world * CFrame.new(0, y + 3, -4)
		if t > 0.72 and not opened then
			opened = true
			p.sfx("fx_open")
			p.sfx("fx_pillar")
			p.impact(1, CREAM)
			FxVfx.impactFrame()
			FxLighting.flash(1)
			glow.Brightness = 4
			glow.Range = 45
			run.change(glow, 0.8, { Brightness = 1 })
			FxVfx.hitSparks(folder, world * CFrame.new(0, y + 2, 0), GOLD, 90, 80)
			FxVfx.burst(folder, world * CFrame.new(0, y + 2, 0), CREAM, 130, 44, 0.8)
			petals(folder, world * CFrame.new(0, y + 2, 0), V(3, 2, 3), {
				Speed = NumberRange.new(25, 60),
				Drag = 2,
				Size = FxVfx.seq(1, 0.7),
			}):Emit(FxVfx.count(150))
			rays = tools.lidRays(st, folder, GOLD, 11, 26, false)
			-- 空へ立つ光の柱（箱の中から上へ）と、雲の穴へ降る光
			local top = world:PointToWorldSpace(V(0, y + 1.5, 0.4))
			columns = {
				FxVfx.pillar(folder, top, 70, 7, GOLD),
				FxVfx.pillar(folder, world:PointToWorldSpace(V(0, -40, 3)), 40 + y, 16, GOLD),
			}
			for i = 1, 3 do
				task.delay(0.09 * i, function()
					if not run.over() then
						FxVfx.shockwave(
							folder,
							world * CFrame.new(0, y + 1, 0),
							if i == 2 then PINK else GOLD,
							26 * i,
							0.9
						)
					end
				end)
			end
		end
		local over = smooth((t - 0.12) / 0.75)
		local drift = math.max(0, t - 0.87)
		FxCamera.cut(
			look(
				world,
				V(-7 + 9 * over + 2.5 * drift, 1 + (HIGH + 9.5) * over, -20 + 3.5 * over - 1.5 * drift),
				V(0, math.max(0, y) * (0.94 - 0.03 * over) + 0.8 * over, 0)
			),
			62 + 8 * math.sin(math.min(1, t / 0.85) * math.pi)
		)
	end)
	local stopRays = rays
	if stopRays then
		stopRays()
	end
	for _, c in columns do
		for _, b in c:GetChildren() do
			if b:IsA("Beam") then
				FxVfx.tween(b, 0.5 / run.speed(), { Width0 = 0, Width1 = 0 })
			end
		end
	end
	if not ok then
		return false
	end

	-- 光が降った所から外へ、一気に満開。落ちてくる箱を枝が受け止める
	p.sfx("fx_tree_bloom")
	p.sfx("fx_feathers")
	petals(folder, world * CFrame.new(0, 26, 6), V(110, 8, 80), { Rate = FxVfx.count(90), Enabled = true })
	local shower = FxVfx.emitter(
		part(folder, { Name = "Shower", Size = V(70, 1, 60), CFrame = world * CFrame.new(0, 24, 6), Transparency = 1 }),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(GOLD),
			Size = FxVfx.seq(0.9, 0),
			Transparency = FxVfx.fade(),
			Lifetime = NumberRange.new(0.6, 1),
			Speed = NumberRange.new(30, 46),
			EmissionDirection = Enum.NormalId.Bottom,
		}
	)
	shower:Emit(FxVfx.count(160))
	FxVfx.shockwave(folder, world * CFrame.new(0, -3, 0), PINK, 100, 1.2)
	FxCamera.move(look(world, V(0, 27, -47), V(0, -1, 9)), 0.5 / run.speed(), "out", 66)
	local hits = 0
	local dip = 0
	local dipAt = 0
	ok = run.play(1.85, function(_, t)
		local sag = spring(clock + t) + dip * math.exp(-4 * (t - dipAt)) * math.cos((t - dipAt) * 15)
		tree.pose(sag)
		parting(clock + t)
		for _, b in tree.puffs do
			open(b, (t - b.delay) / 0.42)
		end
		for i, w in tree.twigs do
			for n, b in w.puffs do
				local u = (t - 0.1 - i * 0.02 - n * 0.04) / 0.4
				open(b, u)
				if u > 0.3 then
					w.buds[n].Transparency = 1
				end
			end
		end
		-- 箱：落ちる → 2回弾む
		local y, tilt = 0, 0
		local FALL = 0.62
		if t < FALL then
			y = HIGH * (1 - (t / FALL) ^ 2)
			tilt = 10 * math.sin(t * 9)
		elseif t < FALL + 0.42 then
			local u = (t - FALL) / 0.42
			y = 5 * 4 * u * (1 - u)
			tilt = -12 * math.sin(u * math.pi)
		elseif t < FALL + 0.7 then
			local u = (t - FALL - 0.42) / 0.28
			y = 1.8 * 4 * u * (1 - u)
			tilt = 7 * math.sin(u * math.pi)
		end
		local due = if t >= FALL + 0.7 then 3 elseif t >= FALL + 0.42 then 2 elseif t >= FALL then 1 else 0
		if due > hits then
			hits = due
			dip, dipAt = 4.4 / due, t
			p.sfx("fx_lid_slam")
			FxCamera.shake(0.55 / due)
			FxCamera.punch(5 / due)
			petals(folder, world * CFrame.new(0, 0, 0), V(8, 1, 6), {
				Speed = NumberRange.new(10, 26),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(70, 70),
			}):Emit(FxVfx.count(60 // due))
			if due == 1 then
				FxCamera.move(look(world, V(3, 5, -18), V(0, 3, 0)), 1.1 / run.speed(), "inOut", 56)
			end
		end
		tools.setChest(
			st,
			CFrame.new(0, y - sag * (if t < FALL then 0 else 1), 0) * CFrame.Angles(0, 0, math.rad(tilt * run.calm)),
			118 + 16 * math.sin(t * 16) * math.max(0, 1 - t / 1.6)
		)
		lamp.CFrame = world * CFrame.new(0, y + 4, -4)
	end)
	if not ok then
		return false
	end
	tree.pose(0, true)
	tools.setChest(st, CFrame.new(), 118)
	return true
end

function WorldTree.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "WorldTree")
	if not sprout(p, tools, run) then
		run.bail()
		return
	end
	run.veil.fill(0.14)
	FxCamera.move(look(run.room, V(-2, 9, -13), V(0, 14, 0)), 0.2, "inn", 66)
	p.wait(0.17)
	if run.bail() then
		return
	end

	-- 空へ
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(SKY)
	st.glow.Brightness = 2
	st.spot.Brightness = 0
	-- 夕日が、奥の左に来る向きにする
	local sun = Lighting:GetSunDirection()
	local world = CFrame.new(CENTER)
		* CFrame.Angles(0, math.atan2(sun.X, sun.Z), 0)
		* CFrame.Angles(0, math.rad(-24), 0)
	tools.moveStage(st, world)
	st.shots = SHOTS
	p.sfx("fx_tree_grow")
	run.loop("fx_meadow_wind")
	run.veil.recede(0.35, 0.5)
	if not ascend(p, tools, run, world) then
		run.bail()
		return
	end

	-- 雲の上
	local tree = crown(run, world)
	local fill = Instance.new("PointLight") -- 逆光の宝箱を手前から照らす
	fill.Color = Color3.fromRGB(255, 232, 210)
	fill.Range = 24
	fill.Brightness = 0.9
	fill.Parent = part(run.folder, {
		Name = "Fill",
		Size = Vector3.one,
		CFrame = world * CFrame.new(-4, 7, -14),
		Transparency = 1,
	})
	tools.setChest(st, CFrame.new(), 2)
	FxCamera.cut(look(world, V(-13, 6, -40), V(0, 5, 0)), 66)
	FxCamera.move(look(world, V(-4, 4.4, -29), V(0, 2.6, 0)), 1.7 / run.speed(), "out", 60)
	p.wait(0.12)
	run.veil.recede(0.7 / run.speed(), 0.55)
	if
		not run.play(1.35, function(_, t)
			tree.pose(0.7 * math.sin(t * 2.4))
			tools.setChest(st, CFrame.new(0, -0.7 * math.sin(t * 2.4), 0), 2)
		end)
	then
		run.bail()
		return
	end
	if not launch(p, tools, run, world, tree) then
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
	run.home(function()
		local sheet = Art.fx("petal") ~= nil
		Kit.wipe(
			run.veil.gui,
			if sheet then "petal" else "feather",
			if sheet then Color3.new(1, 1, 1) else PINK,
			if sheet then 256 else nil
		)
		p.sfx("fx_feathers")
	end)
end

return WorldTree
