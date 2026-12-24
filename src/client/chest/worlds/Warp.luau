--!strict
-- 最大の開封演出「異空間ワープ」：ふたが音もなく開き、中の闇に白金の線が1本 → 黒いオーラが部屋をのむ → 煙の中の巨大な門に箱が吸われる →
--   裂け目の中を飛ぶ → ふっと止まって亜空間 → 箱の光が消え、空間じゅうにひびが走る → 止まる →
--   箱が一直線に飛んできて、空間をガラスのように突き破る。割れた向こうは元の部屋 → 目の前で止まり、どんと起き直って品が出る。
--   台本と絵コンテは docs/reports/chestfx/02_warp_*。
--   - 主役の形は「裂け目」。箱の中の細い線、門の裂け目、ひび、割れた穴と、同じ形が育つ。
--   - 亜空間でひびが走る面と、部屋で割れる面は、カメラから見て同じ所に置く（突き破る瞬間の白で入れ替える）。
--   - ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Art = require("../../ui/Art")
local Cracks = require("./WarpCracks")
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
local K = NumberSequenceKeypoint.new

local Warp = {}

local CENTER = V(6000, 1200, 6000) -- 地図から十分に離す
local WHITE = Color3.new(1, 1, 1)
local RIFT = Color3.fromRGB(255, 232, 190) -- 白金
local GOLD = Color3.fromRGB(255, 208, 128)
local VIOLET = Color3.fromRGB(134, 84, 255)
local NIGHT = Color3.fromRGB(9, 5, 17)
local PAPER = Color3.fromRGB(196, 170, 124)

-- 割れる面と、それを見るカメラ（亜空間と部屋で同じ）
local EYE = V(0, 3.6, -17)
local PANE = V(0, 3.6, -2)
local PANE_SCALE = 0.68
local FOV = 60
local FAR = 46 -- 亜空間で箱が光る所までの奥行き

local DEEP: FxWorld.Env = {
	lighting = {
		GlobalShadows = false,
		ClockTime = 9.4,
		GeographicLatitude = -30,
		Brightness = 1.1,
		Ambient = Color3.fromRGB(52, 46, 88),
		OutdoorAmbient = Color3.fromRGB(52, 46, 88),
		ColorShift_Top = Color3.fromRGB(0, 0, 0),
		EnvironmentDiffuseScale = 0.1,
		EnvironmentSpecularScale = 0.3,
	},
	atmosphere = { Density = 0, Offset = 0, Haze = 0, Glare = 0 },
	grade = { Brightness = 0, Saturation = -0.28, Contrast = 0.14, TintColor = Color3.fromRGB(248, 246, 255) },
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

-- 黒いオーラの煙（ふくらんでちぎれるコマ）。size は studs の幅
local function smokes(holder: Instance, size: number, life: number, speed: number, spread: number): ParticleEmitter
	return FxVfx.emitter(holder, "warp_smoke_4x4", {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Size = NumberSequence.new({ K(0, size * 0.3), K(0.4, size * 0.55, size * 0.1), K(1, size * 0.8) }),
		Transparency = NumberSequence.new({ K(0, 1), K(0.08, 0.05), K(0.65, 0.15), K(1, 1) }),
		Lifetime = NumberRange.new(life * 0.7, life),
		Speed = NumberRange.new(speed * 0.4, speed),
		SpreadAngle = Vector2.new(spread, spread),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-26, 26),
		Drag = 1.8,
		LightEmission = 0,
		Brightness = 4.2,
	})
end

-- 画面をのむ煙：黒いオーラが画面の端から寄せて満ち、薄れていく。clear を呼ぶと晴れる
local function shroud(run: Kit.Run): () -> ()
	local image = Art.fx("warp_smoke_4x4")
	local labels: { ImageLabel } = {}
	local clearing = false
	if image == nil then
		return function() end
	end
	for i = 1, 8 do
		local l = Instance.new("ImageLabel")
		l.AutoLocalize = false
		l.BackgroundTransparency = 1
		l.Image = image
		l.ImageColor3 = Color3.fromRGB(190, 180, 210)
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.SizeConstraint = Enum.SizeConstraint.RelativeXX
		l.Rotation = i * 77
		l.ImageTransparency = 1
		l.ImageRectSize = Vector2.new(256, 256)
		l.ZIndex = 3
		l.Parent = run.veil.gui
		labels[i] = l
	end
	task.spawn(function()
		local t, seen = 0, 0
		while t < 6 and labels[1].Parent do
			local dt = RunService.RenderStepped:Wait() * run.speed()
			t += dt
			seen = math.clamp(seen + (if clearing then -dt / 0.7 else dt / 0.4), 0, 1)
			for i, l in labels do
				local a = i / #labels * math.pi * 2 + 0.4
				local far = 0.52 - 0.3 * smooth(t / 0.5) + (if clearing then 0.5 * (1 - seen) else 0)
				local cell = math.min(15, 6 + math.floor(t * 7))
				l.ImageRectOffset = Vector2.new(cell % 4 * 256, cell // 4 * 256)
				l.Position = UDim2.fromScale(0.5 + math.cos(a) * far, 0.5 + math.sin(a) * far * 1.1)
				local size = 0.62 + 0.16 * t
				l.Size = UDim2.fromScale(size, size)
				l.ImageTransparency = 1 - 0.92 * smooth(seen)
			end
			if clearing and seen <= 0 then
				break
			end
		end
		for _, l in labels do
			l:Destroy()
		end
	end)
	return function()
		clearing = true
	end
end

-- 舞う本と紙。cf(番号, 秒) の所に置く
type Litter = { rows: { BasePart }, pose: (cf: (i: number) -> CFrame) -> () }
local BOOK = V(1.796, 0.309, 1.289)
local SHEET = V(0.72, 0.364, 1)
local function litter(parent: Instance, books: number, papers: number, scale: number): Litter
	local rows: { BasePart } = {}
	for i = 1, books + papers do
		local isBook = i <= books
		local p = Kit.piece(parent, if isBook then "warp_book" else "warp_paper", Enum.PartType.Block, {
			Name = if isBook then "Book" else "Paper",
			Size = if isBook then BOOK * scale * 1.15 else SHEET * scale * 1.5,
			LocalTransparencyModifier = if Kit.has(if isBook then "warp_book" else "warp_paper") then 0 else 1,
		})
		if not isBook then
			p.Color = PAPER:Lerp(WHITE, (i % 4) * 0.09)
			p.Material = Enum.Material.SmoothPlastic
			if p:IsA("MeshPart") then
				p.TextureID = ""
			end
		end
		rows[i] = p
	end
	return {
		rows = rows,
		pose = function(cf)
			for i, p in rows do
				p.CFrame = cf(i)
			end
		end,
	}
end

-- 空間に走るひび。grow(t) で、線が順に（だんだん間を詰めて）伸びる
type Net = { grow: (t: number) -> number, glow: (k: number) -> () }
local CRACK_SECONDS = 1.7
local function net(parent: Instance, at: CFrame): Net
	local holder = part(parent, { Name = "Cracks", Size = Vector3.one * 0.2, CFrame = at, Transparency = 1 })
	local image = Art.fx("lightband") or ""
	local rows = {}
	local n = #Cracks.lines
	for i, line in Cracks.lines do
		local pts: { Vector3 } = {}
		local long = 0
		for k = 1, #line, 2 do
			pts[#pts + 1] = V(-line[k], line[k + 1], 0) * PANE_SCALE -- 模型は左右が逆
			if #pts > 1 then
				long += (pts[#pts] - pts[#pts - 1]).Magnitude
			end
		end
		local from = 0
		local segs = {}
		for k = 1, #pts - 1 do
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Position = pts[k]
			b.Position = pts[k]
			a.Parent = holder
			b.Parent = holder
			local beam = Instance.new("Beam")
			beam.Attachment0 = a
			beam.Attachment1 = b
			beam.FaceCamera = true
			beam.Segments = 1
			local wide = if i <= 11 then 0.3 else 0.17
			beam.Width0 = wide * (1 - 0.55 * from / long)
			from += (pts[k + 1] - pts[k]).Magnitude
			beam.Width1 = wide * (1 - 0.55 * from / long)
			beam.LightInfluence = 0
			beam.LightEmission = 0.6
			beam.Brightness = 2.6
			beam.Texture = image
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.Color = ColorSequence.new(RIFT)
			beam.Enabled = false
			beam.Parent = holder
			segs[k] = { beam = beam, tip = b, a = pts[k], b = pts[k + 1], till = from }
		end
		rows[i] = { segs = segs, long = long, start = (CRACK_SECONDS - 0.2) * ((i - 1) / n) ^ 0.5, done = false }
	end
	return {
		grow = function(t)
			local count = 0
			for _, r in rows do
				if t < r.start then
					continue
				end
				count += 1
				if r.done then
					continue
				end
				local u = math.min(1, (t - r.start) / 0.2)
				local reach = r.long * (1 - (1 - u) ^ 3)
				for _, s in r.segs do
					local l = (s.b - s.a).Magnitude
					local k = math.clamp((reach - (s.till - l)) / l, 0, 1)
					s.beam.Enabled = k > 0
					s.tip.Position = s.a:Lerp(s.b, k)
				end
				r.done = u >= 1
			end
			return count
		end,
		glow = function(k)
			for _, r in rows do
				for _, s in r.segs do
					s.beam.Brightness = 2.6 + 3 * k
				end
			end
		end,
	}
end

-- 割れて飛ぶ空間。骨の位置は、取り込みで縮んだ分（6800 → 2048）だけ伸ばす
local BONE = 6800 / 2048
type Shards = { fly: (t: number) -> (), cool: (k: number) -> (), fade: (k: number) -> () }
local function shards(parent: Instance, at: CFrame): Shards
	local rng = Random.new(5)
	local pieces: { BasePart } = {}
	local sets: { { Bone } } = {}
	for j, key in { "warp_pane", "warp_edge" } do
		local p = Kit.piece(parent, key, Enum.PartType.Block, {
			Name = key,
			Size = V(if j == 1 then 67.921 else 68, if j == 1 then 33.986 else 34, if j == 1 then 0.03 else 0.05)
				* PANE_SCALE,
			CFrame = at,
			Material = Enum.Material.Neon,
			Color = if j == 1 then Color3.fromRGB(236, 230, 255) else RIFT,
			LocalTransparencyModifier = if Kit.has(key) then 0 else 1,
		})
		if j == 2 and p:IsA("MeshPart") then
			p.TextureID = ""
		end
		local root = Instance.new("Bone")
		root.Name = "Root"
		root.Parent = p
		local set: { Bone } = {}
		for i, c in Cracks.shards do
			local b = Instance.new("Bone")
			b.Name = string.format("S%02d", i)
			b.Position = V(-c.X, c.Y, 0) * PANE_SCALE * BONE
			b.Parent = root
			set[i] = b
		end
		pieces[j] = p
		sets[j] = set
	end
	local rows = {}
	for i, c in Cracks.shards do
		local mid = V(-c.X, c.Y, 0) * PANE_SCALE
		local r = mid.Magnitude
		local out = if r > 0.01 then mid / r else V(0, 1, 0)
		rows[i] = {
			mid = mid,
			rest = CFrame.new(mid * BONE),
			-- 真ん中に近いほど、手前へ・外へ強く飛ぶ
			burst = out * (3.4 + 7 / (1 + r * 0.16)) * rng:NextNumber(0.75, 1.3)
				+ V(0, 0, -(1.5 + 9 / (1 + r * 0.14)) * rng:NextNumber(0.7, 1.25)),
			leave = out * rng:NextNumber(22, 36) + V(0, rng:NextNumber(-3, 5), rng:NextNumber(-7, 2)),
			axis = rng:NextUnitVector(),
			spin = rng:NextNumber(0.8, 2.6) / (1 + r * 0.05),
			delay = r * 0.006,
		}
	end
	return {
		fly = function(t)
			for i, r in rows do
				local s = math.max(0, t - r.delay)
				-- 一気に飛び散る → ゆっくり漂う → 画面の外へ流れ去る
				local k = 0.86 * (1 - math.exp(-8 * s)) + 0.16 * s
				local away = math.max(0, s - 0.8) ^ 2 * 0.62
				local turn = r.spin * (1 - math.exp(-6 * s)) + r.spin * 0.7 * s
				local move = CFrame.new(r.mid + r.burst * k + r.leave * away)
					* CFrame.fromAxisAngle(r.axis, turn)
					* CFrame.new(-r.mid)
				local cf = move * r.rest
				sets[1][i].CFrame = cf
				sets[2][i].CFrame = cf
			end
		end,
		cool = function(k) -- 割れた瞬間の白金が、紫へ冷めていく
			pieces[2].Color = RIFT:Lerp(Color3.fromRGB(112, 84, 190), k)
		end,
		fade = function(k)
			for _, p in pieces do
				p.Transparency = k
			end
		end,
	}
end

-- 用意 ----------------------------------------------------------------------

local MESHES = { "warp_gate", "warp_pane", "warp_edge", "warp_rock", "warp_book", "warp_paper", "night_dome" }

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

function Warp.images(): { string }
	return ids({
		"warp_space",
		"warp_rift",
		"warp_flow",
		"warp_smoke_4x4",
		"warp_gate_color",
		"warp_gate_normal",
		"warp_book_color",
		"warp_book_normal",
		"lightband",
		"sparkle",
		"streak",
		"orb",
	})
end

local function warmDraw(seconds: number)
	Kit.draw(
		MESHES,
		seconds,
		ids({ "lightband", "warp_flow" }),
		ids({ "warp_rift", "warp_smoke_4x4", "orb", "cardback" })
	)
end

local drawn = false
function Warp.prepareSounds()
	Sfx.prepare({ "fx_warp_aura", "fx_warp_suck", "fx_warp_void", "fx_warp_crack", "fx_warp_shatter" })
	if not drawn then
		drawn = true
		task.spawn(warmDraw, 6)
	end
end

function Warp.warm(_folder: Instance, _origin: CFrame)
	Warp.prepareSounds()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Warp.images())
		end)
		warmDraw(7)
	end)
end

-- 1〜2. 部屋：音もなく開いた箱の闇から、黒いオーラがあふれる -----------------------------------

local LID = 104

local function awaken(p: any, tools: any, run: Kit.Run): (() -> ())?
	local st, room, folder = p.st, run.room, run.folder
	tools.bare(st)
	st.aura.Enabled = false
	local grade = Lighting:FindFirstChild("MapGrade")
	run.change(st.glow, 0.6, { Brightness = 0 })

	-- 箱の中の闇と、奥に浮く白金の線
	local dark = part(folder, {
		Name = "Inside",
		Size = V(5.3, 0.06, 3.1),
		Color = Color3.new(0, 0, 0),
		Material = Enum.Material.Neon,
	})
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent = dark
	b.Parent = dark
	local line = Instance.new("Beam")
	line.Attachment0 = a
	line.Attachment1 = b
	line.FaceCamera = true
	line.Segments = 14
	line.Width0 = 0.16
	line.Width1 = 0.16
	line.LightInfluence = 0
	line.LightEmission = 1
	line.Brightness = 5
	line.Texture = Art.fx("lightband") or ""
	line.Color = ColorSequence.new(RIFT)
	line.Transparency = NumberSequence.new({ K(0, 1), K(0.3, 0), K(0.7, 0), K(1, 1) })
	line.ZOffset = 0.3
	line.Parent = dark
	local function follow(wide: number)
		dark.CFrame = st.root * CFrame.new(0, 1.72, 0)
		a.Position = V(-wide, 0.2, 0.2)
		b.Position = V(wide, 0.2, 0.2)
	end
	follow(0)

	FxCamera.cut(look(room, V(0.6, 6.4, -12.6), V(0, 2.1, 0)), 48)
	FxCamera.move(look(room, V(0, 6.1, -10.2), V(0, 1.9, 0)), 1.6 / run.speed(), "inOut", 46)
	local ok = run.play(1.55, function(_, t)
		tools.setChest(st, CFrame.new(), LID * smooth(t / 1.1))
		follow(1.9 * smooth((t - 0.55) / 0.8))
	end)
	if not ok then
		return nil
	end

	-- 噴き出す：煙が上がって机へこぼれ、部屋の色が抜けていく。本と紙が浮く
	p.sfx("fx_warp_aura")
	p.loop("fx_rumble")
	if grade then
		run.change(grade, 1, { Saturation = -0.72, TintColor = Color3.fromRGB(214, 200, 255), Brightness = -0.05 })
	end
	run.exposure(1.1, -0.2)
	local mouth = part(folder, {
		Name = "Mouth",
		Size = V(4.4, 0.2, 2.4),
		CFrame = room * CFrame.new(0, 2.2, 0),
		Transparency = 1,
	})
	local up = smokes(mouth, 5, 1.7, 15, 46)
	up.Rate = FxVfx.count(38)
	up.Enabled = true
	up:Emit(FxVfx.count(14))
	-- 煙の体：黒い煙だけでは暗い部屋に沈むので、薄い紫の煙を奥に重ねる
	local body = FxVfx.emitter(mouth, "smoke", {
		Color = ColorSequence.new(Color3.fromRGB(92, 66, 140), Color3.fromRGB(44, 32, 70)),
		Size = NumberSequence.new({ K(0, 1.4), K(1, 6.5, 1) }),
		Transparency = NumberSequence.new({ K(0, 1), K(0.12, 0.45), K(0.6, 0.62), K(1, 1) }),
		Lifetime = NumberRange.new(1, 1.8),
		Speed = NumberRange.new(4, 14),
		SpreadAngle = Vector2.new(75, 75),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-30, 30),
		Drag = 1.6,
		ZOffset = -2,
		LightEmission = 0.1,
		Rate = FxVfx.count(34),
		Enabled = true,
	})
	body:Emit(FxVfx.count(8))
	local spill = smokes(mouth, 6.5, 2, 13, 86)
	spill.Acceleration = V(0, -9, 0)
	spill.Rate = FxVfx.count(30)
	spill.Enabled = true
	local lamp = lampAt(folder, room * CFrame.new(0, 3.4, -0.6), VIOLET, 26, 0)
	local wall = lampAt(folder, room * CFrame.new(0, 7, 9), VIOLET, 40, 0) -- 奥を照らして、煙の形を浮かせる
	local rng = Random.new(8)
	local stuff = litter(folder, 5, 13, 1)
	local rows = {}
	for i in stuff.rows do
		local ang = i * 2.4
		rows[i] = {
			from = V(math.cos(ang) * rng:NextNumber(6, 11), -2, math.sin(ang) * rng:NextNumber(3, 9) + 2),
			rise = rng:NextNumber(4, 11),
			wait = rng:NextNumber(0, 0.4),
			spin = rng:NextUnitVector() * rng:NextNumber(1, 3.4),
			turn = rng:NextNumber(0, 6),
		}
	end
	local clear: (() -> ())? = nil
	ok = run.play(1.4, function(u, t)
		local shake = (0.35 + 0.65 * u) * run.calm
		tools.setChest(
			st,
			CFrame.new(math.sin(t * 61) * 0.05 * shake, 0.04 * math.abs(math.sin(t * 43)) * shake, 0)
				* CFrame.Angles(0, 0, math.rad(math.sin(t * 37) * 1.6 * shake)),
			LID + 4 * math.sin(t * 30) * shake
		)
		follow(1.9 + 0.5 * u)
		line.Width0 = 0.16 + 0.5 * u
		line.Width1 = line.Width0
		lamp.Brightness = 5 * smooth(t / 0.3)
		wall.Brightness = 5 * smooth(t / 0.4)
		FxCamera.shake(0.05 * shake)
		stuff.pose(function(i)
			local r = rows[i]
			local s = math.max(0, t - r.wait)
			local rise = r.rise * smooth(s / 1.5)
			local e = r.spin * s
			return room
				* CFrame.new(r.from + V(math.sin(s * 2 + i) * 0.5, rise, 0))
				* CFrame.Angles(e.X, e.Y + r.turn, e.Z)
		end)
		-- オーラに押されて、カメラが後ろへ下がる
		local back = 1 - (1 - math.min(1, t / 0.7)) ^ 3
		FxCamera.cut(
			look(
				room,
				V(0, 6.1 + 0.4 * back, -10.2 - 5.6 * back),
				V(0, 1.9 + 2.2 * back + 2 * smooth((t - 0.8) / 0.6), 0)
			),
			46 + 10 * back
		)
		if clear == nil and t > 0.95 then
			clear = shroud(run)
			run.veil.fill(0.42 / run.speed())
		end
	end)
	p.stopLoop("fx_rumble")
	if not ok then
		return nil
	end
	return clear or function() end
end

-- 3. 煙の中の門。箱はふたを閉じて、裂け目へ吸われる ------------------------------------------

type Space = { dome: BasePart, tone: (k: number) -> (), stop: () -> () }

-- 亜空間の天球。模様が整っている所を正面に向ける
local function space(run: Kit.Run, world: CFrame): Space
	local dome = Kit.piece(run.folder, "night_dome", Enum.PartType.Ball, {
		Name = "SpaceDome",
		Size = Vector3.one * 2000,
		Material = Enum.Material.Neon,
		LocalTransparencyModifier = if Kit.has("night_dome") then 0 else 1,
	})
	if dome:IsA("MeshPart") then
		dome.TextureID = Art.fx("warp_space") or ""
	end
	local clock = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		dome.CFrame = world * CFrame.Angles(math.rad(38), 0, 0) * CFrame.Angles(0, 0.6 + clock * 0.012, 0)
	end)
	local function tone(k: number)
		dome.Color = Color3.fromRGB(10, 6, 18):Lerp(Color3.fromRGB(214, 206, 232), k)
	end
	tone(0)
	return {
		dome = dome,
		tone = tone,
		stop = function()
			conn:Disconnect()
		end,
	}
end

local GATE = 8.6 -- 門の大きさ（地図での大きさに対して）
local PORTAL = V(0, 18, 50) -- 裂け目の真ん中

local function gate(p: any, tools: any, run: Kit.Run, world: CFrame, clear: () -> ()): boolean
	local st = p.st
	local folder = Instance.new("Folder")
	folder.Name = "Gate"
	folder.Parent = run.folder
	Kit.piece(folder, "warp_gate", Enum.PartType.Block, {
		Name = "Gate",
		Size = V(7.5755, 10, 6.8929) * GATE,
		CFrame = world * CFrame.new(PORTAL + V(0, -0.17, 0.4) * GATE),
		LocalTransparencyModifier = if Kit.has("warp_gate") then 0 else 1,
	})
	-- 門の中：模型に描かれた渦を闇でふさぎ、裂け目を開く
	local hole = part(folder, {
		Name = "Hole",
		Size = V(1.9, 3.95, 0.12) * GATE,
		CFrame = world * CFrame.new(PORTAL + V(0, 0, 0.55) * GATE),
		Color = NIGHT,
		Material = Enum.Material.Neon,
	})
	local round = Instance.new("SpecialMesh")
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = hole
	local board, rift = Kit.panel(
		folder,
		Art.fx("warp_rift") or "",
		world * CFrame.new(PORTAL + V(0, 0, 0.3) * GATE),
		Vector2.new(17, 34),
		Rect.new(0, 0, 512, 1024),
		WHITE,
		false
	)
	local riftGui = rift.Parent :: SurfaceGui
	riftGui.Brightness = 2.2
	local _, halo = FxVfx.glow(folder, board, "orb", Color3.fromRGB(104, 58, 230), 66, { alpha = 1 })
	local front = lampAt(folder, world * CFrame.new(PORTAL + V(0, 0, -12)), VIOLET, 54, 0)
	local storm = {
		(lampAt(folder, world * CFrame.new(PORTAL + V(-30, 12, -14)), Color3.fromRGB(190, 170, 255), 60, 0)),
		(lampAt(folder, world * CFrame.new(PORTAL + V(30, 4, -14)), Color3.fromRGB(190, 170, 255), 60, 0)),
	}
	local key = lampAt(folder, world * CFrame.new(-6, 9, -9), Color3.fromRGB(226, 206, 255), 30, 1.6)
	-- 煙：門の足もとと両わきを隠す。奥から手前へ
	local puffs = {}
	local image = Art.fx("warp_smoke_4x4")
	local rng = Random.new(12)
	if image then
		for i = 1, 24 do
			local x = rng:NextNumber(-1, 1)
			local z = if i <= 15 then rng:NextNumber(30, 44) else rng:NextNumber(14, 26)
			local y = PORTAL.Y - 30 + math.abs(x) ^ 1.5 * 34 * rng:NextNumber(0.3, 1) - (if i <= 15 then 0 else 3)
			local size = rng:NextNumber(24, 36) * (if i <= 15 then 1 else 0.62)
			local cell = rng:NextInteger(9, 15)
			local holder = Kit.sprite(
				folder,
				image,
				world:PointToWorldSpace(V(x * (if i <= 15 then 46 else 34), y, z)),
				Vector2.new(size, size),
				Rect.new(cell % 4 * 256, cell // 4 * 256, cell % 4 * 256 + 256, cell // 4 * 256 + 256),
				Color3.fromRGB(196, 186, 226),
				i % 2 == 0
			)
			local label = holder:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
			label.Rotation = rng:NextNumber(0, 360)
			local gui = label.Parent :: BillboardGui
			gui.Brightness = 2.6
			puffs[i] = { label = label, rate = rng:NextNumber(-7, 7), turn = label.Rotation }
		end
	end
	local rows = {}
	local stuff = litter(folder, 7, 18, 1.35)
	for i in stuff.rows do
		local ang = i * 2.4
		local r = rng:NextNumber(6, 17)
		rows[i] = {
			from = V(math.cos(ang) * r, 6 + math.sin(ang) * r * 0.6, rng:NextNumber(-8, 26)),
			wait = rng:NextNumber(0, 0.55),
			spin = rng:NextUnitVector() * rng:NextNumber(1.5, 5),
		}
	end

	st.glow.Color = VIOLET
	st.glow.Brightness = 1.2
	local FLOAT = V(0, 1.4, 1)
	tools.setChest(st, CFrame.new(FLOAT), LID)
	p.wait(0.08)
	clear()
	run.veil.recede(0.6 / run.speed(), 0.5)
	-- 稲光は 1秒に2回まで
	local flashes = { 0.35, 1.25 }
	local thundered = 0
	local sucked = false
	local SPAN = 2.35
	local ok = run.play(SPAN, function(_, t)
		local open = smooth((t - 0.45) / 0.75)
		board.Size = V(17 * (0.25 + 0.75 * open), 34 * (0.4 + 0.6 * open), 0.05)
		rift.ImageTransparency = 1 - open
		if halo then
			halo.ImageTransparency = 1 - 0.42 * open
		end
		front.Brightness = 5 * open
		local bolt = 0
		for i, at in flashes do
			local s = t - at
			if s > 0 then
				if thundered < i then
					thundered = i
					p.sfx("fx_lightning")
				end
				bolt = math.max(bolt, math.exp(-7 * s) * (if Motion.reduced() then 0.35 else 1))
			end
		end
		storm[1].Brightness = 9 * bolt
		storm[2].Brightness = 6 * bolt
		for _, f in puffs do
			f.label.Rotation = f.turn + f.rate * t
		end
		-- 箱：ふたを閉じ、少し浮いて、引きのばされるように吸われる
		if not sucked and t > 0.75 then
			sucked = true
			p.sfx("fx_warp_suck")
		end
		local pull = math.clamp((t - 0.85) / (SPAN - 0.95), 0, 1) ^ 2.6
		local at = FLOAT:Lerp(PORTAL + V(0, -1.6, -1), pull) + V(0, 0.4 * math.sin(t * 2.4) * (1 - pull), 0)
		tools.setChest(
			st,
			CFrame.new(at)
				* CFrame.Angles(
					math.rad(-14 * smooth(t / 0.8) - 60 * pull),
					math.rad(-14 + 24 * t + 100 * pull),
					math.rad(10 * math.sin(t * 1.7))
				),
			LID * (1 - smooth((t - 0.25) / 0.45))
		)
		key.Brightness = 1.6 * (1 - pull)
		stuff.pose(function(i)
			local r = rows[i]
			local k = math.clamp((t - 0.6 - r.wait) / 1.25, 0, 1) ^ 2.2
			local e = r.spin * (t + 2 * k)
			return world * CFrame.new(r.from:Lerp(PORTAL + V(0, 0, 1), k)) * CFrame.Angles(e.X, e.Y, e.Z)
		end)
		FxCamera.shake((0.012 + 0.05 * pull) * run.calm)
		-- 見上げる → 箱を追って前へ、裂け目へ飛び込む
		local rise = smooth(t / 0.9)
		local dive = math.clamp((t - 1.45) / (SPAN - 1.45), 0, 1) ^ 3
		local eye = V(-2.4 + rise * 2.4, 1.6, -16):Lerp(PORTAL + V(0, 0, -5), dive)
		local aim = V(0, 4 + 12 * rise, 40):Lerp(PORTAL, smooth((t - 1.2) / 0.8))
		FxCamera.cut(look(world, eye, aim), 64 + 20 * dive)
	end)
	folder:Destroy()
	return ok
end

-- 4〜6. 裂け目の中 → 亜空間 → ひび -----------------------------------------------------------

local ROCK = V(2.334, 1.523, 1.577)

local function voyage(p: any, tools: any, run: Kit.Run, world: CFrame, sky: Space): boolean
	local st, folder = p.st, run.folder
	local rng = Random.new(21)
	-- 光の線の筒：奥の一点からカメラの後ろへまっすぐ流れる
	local flow = part(folder, { Name = "Flow", Size = Vector3.one * 0.2, CFrame = world, Transparency = 1 })
	local lines: { Beam } = {}
	for i = 1, 22 do
		local a = i / 22 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local r = if i % 2 == 0 then rng:NextNumber(8, 11) else rng:NextNumber(17, 25)
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Position = EYE + V(math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, 420)
		to.Position = EYE + V(math.cos(a) * r, math.sin(a) * r, -20)
		from.Parent = flow
		to.Parent = flow
		local beam = Instance.new("Beam")
		beam.Attachment0 = from
		beam.Attachment1 = to
		beam.FaceCamera = true
		beam.Segments = 10
		beam.Width0 = r * 0.4
		beam.Width1 = r * 0.62
		beam.LightInfluence = 0
		beam.LightEmission = 1
		beam.Brightness = 1.5
		beam.Texture = Art.fx("warp_flow") or ""
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = 120
		beam.TextureSpeed = rng:NextNumber(3, 4.6)
		beam.Color =
			ColorSequence.new(if i % 3 == 0 then Color3.fromRGB(255, 240, 220) else Color3.fromRGB(206, 190, 255))
		beam.Parent = flow
		lines[i] = beam
	end
	local function streaks(alpha: number)
		for _, b in lines do
			b.Enabled = alpha > 0.01
			b.Transparency = NumberSequence.new({ K(0, 1), K(0.12, 1 - alpha), K(0.85, 1 - alpha), K(1, 1) })
		end
	end
	streaks(0.24)
	-- 手前へまっすぐ飛んでくる光の線。1本ずつ帯を動かす
	local darts = {}
	for i = 1, FxVfx.count(96) do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = 5 + 24 * rng:NextNumber() ^ 0.7
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Parent = flow
		to.Parent = flow
		local beam = Instance.new("Beam")
		beam.Attachment0 = from
		beam.Attachment1 = to
		beam.FaceCamera = true
		beam.Segments = 8
		local wide = rng:NextNumber(0.12, 0.42) * (if i % 7 == 0 then 2 else 1)
		beam.Width0 = wide
		beam.Width1 = wide
		beam.LightInfluence = 0
		beam.LightEmission = 1
		beam.Brightness = rng:NextNumber(2, 5)
		beam.Texture = Art.fx("lightband") or ""
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Transparency = NumberSequence.new({ K(0, 1), K(0.75, 0.05), K(1, 1) })
		beam.Color = ColorSequence.new(
			({ WHITE, RIFT, Color3.fromRGB(176, 150, 255), Color3.fromRGB(120, 130, 255) })[i % 4 + 1]
		)
		beam.Parent = flow
		darts[i] = {
			beam = beam,
			from = from,
			to = to,
			at = EYE + V(math.cos(a) * r, math.sin(a) * r * 0.8, 0),
			long = rng:NextNumber(40, 130),
			fast = rng:NextNumber(230, 420),
			z = rng:NextNumber(0, 330),
		}
	end
	local function dart(t: number)
		for _, d in darts do
			local z = 300 - (d.z + d.fast * t) % 330
			d.from.Position = d.at + V(0, 0, z + d.long)
			d.to.Position = d.at + V(0, 0, z)
		end
	end
	dart(0)

	-- 岩：飛んでいる間は遠くにあり、止まるときに奥から流れてきて漂う
	local rocks = {}
	for i = 1, 38 do
		local z = rng:NextNumber(5, 98)
		local wide = 8 + (z + 17) * 0.62
		local x, y = rng:NextNumber(-1, 1) * wide * 1.5, rng:NextNumber(-1, 1) * wide * 0.75
		if math.abs(x) < 9 + z * 0.05 and math.abs(y) < 7 + z * 0.05 then
			x += if x < 0 then -12 else 12
		end
		local size = rng:NextNumber(0.7, 2.4) * (1 + z * 0.012)
		local r = Kit.piece(folder, "warp_rock", Enum.PartType.Ball, {
			Name = "Rock",
			Size = ROCK * size,
			Color = Color3.fromRGB(74, 70, 96):Lerp(Color3.fromRGB(40, 36, 66), z / 95),
			Material = Enum.Material.Slate,
			LocalTransparencyModifier = if Kit.has("warp_rock") then 0 else 1,
		})
		if r:IsA("MeshPart") then
			r.TextureID = ""
		end
		rocks[i] = {
			part = r,
			at = V(x, y + 3.6, z),
			spin = rng:NextUnitVector() * rng:NextNumber(0.1, 0.45),
			turn = rng:NextNumber(0, 6),
		}
	end
	local clock = 0
	local function drift(back: number)
		for i, r in rocks do
			local e = r.spin * clock
			r.part.CFrame = world
				* CFrame.new(r.at + V(math.sin(clock * 0.3 + i) * 0.5, math.cos(clock * 0.24 + i) * 0.4, back))
				* CFrame.Angles(e.X + r.turn, e.Y, e.Z)
		end
	end
	drift(500)
	lampAt(folder, world * CFrame.new(-22, 22, -8), Color3.fromRGB(150, 140, 255), 60, 2.6)
	lampAt(folder, world * CFrame.new(24, -14, 20), Color3.fromRGB(170, 70, 255), 60, 2.4)
	local star, starPart = lampAt(folder, world * CFrame.new(0, 3, FAR - 5), GOLD, 26, 0)
	local _, halo = FxVfx.glow(folder, starPart, "orb", GOLD, 24, { alpha = 1, front = -8 })
	local dust = FxVfx.emitter(
		part(folder, { Name = "Dust", Size = V(70, 34, 60), CFrame = world * CFrame.new(0, 4, 20), Transparency = 1 }),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(WHITE, Color3.fromRGB(190, 170, 255)),
			Size = NumberSequence.new({ K(0, 0), K(0.5, 0.34, 0.2), K(1, 0) }),
			Lifetime = NumberRange.new(2, 4),
			Speed = NumberRange.new(0.1, 0.5),
			SpreadAngle = Vector2.new(180, 180),
			Brightness = 2.5,
			Rate = FxVfx.count(26),
		}
	)

	local eye = look(world, EYE, EYE + V(0, 0, 1))
	local function chest(z: number, t: number, lid: number)
		tools.setChest(
			st,
			CFrame.new(0, 3.6, z)
				* CFrame.Angles(
					math.rad(-12 + 5 * math.sin(t * 0.9)),
					math.rad(18 + 9 * t),
					math.rad(9 * math.sin(t * 0.7))
				)
				* CFrame.new(0, -1.9, 0),
			lid
		)
	end
	st.glow.Color = GOLD
	st.glow.Brightness = 1
	sky.tone(0.55)
	run.veil.recede(0.22 / run.speed(), 0.5)
	local ok = run.play(1.3, function(u, t)
		dart(t + 0.8 * t * t) -- だんだん速く
		chest(FAR - 14 + 14 * u, t * 6, 0)
		FxCamera.shake((0.02 + 0.05 * u) * run.calm)
		FxCamera.cut(eye * CFrame.Angles(0, 0, math.rad(5 * math.sin(t * 2.2))), 78 + 26 * smooth(u))
	end)
	if not ok then
		return false
	end

	-- ふっと止まる：線が消え、岩が奥から流れてきて漂う。遠くに、星のように光る箱
	run.loop("fx_warp_void")
	dust.Enabled = true

	dust:Emit(FxVfx.count(40))
	local STILL = 2.3
	local roll = math.rad(5 * math.sin(1.3 * 2.2))
	ok = run.play(STILL, function(u, t)
		clock = t
		streaks(0.24 * (1 - smooth(t / 0.28)))
		if t < 0.5 then
			dart(1.3 + 0.8 * 1.3 * 1.3 + 0.12 * (1 - math.exp(-9 * t)))
			for _, d in darts do
				d.beam.Width0 *= 0.86
				d.beam.Width1 *= 0.86
				d.beam.Enabled = t < 0.4
			end
		end
		drift(460 * math.exp(-5.4 * t))
		sky.tone(0.55 + 0.45 * smooth(t / 0.5))
		chest(FAR, 7.8 + t, 0)
		local lit = smooth((t - 0.15) / 0.7)
		star.Brightness = 3.4 * lit
		if halo then
			halo.ImageTransparency = 1 - (0.42 + 0.06 * math.sin(t * 2.6)) * lit
		end
		local k = smooth(t / 0.5)
		FxCamera.cut(
			eye
				* CFrame.new(0.9 * math.sin(u * math.pi), 0.5 * math.sin(u * math.pi), -1.2 * math.sin(u * math.pi))
				* CFrame.Angles(0, 0, roll * (1 - k) - math.rad(7) * math.sin(u * math.pi)),
			104 - 44 * k
		)
	end)
	if not ok then
		return false
	end

	-- ため：箱の光が消え、箱からひびが1本、また1本。間が詰まって、画面の端まで届く
	local cracks = net(folder, world * CFrame.new(PANE + V(0, 0, -0.15)))
	local calls = { 1, 2, 3, 6, 14, 34 }
	local rung = 0
	p.loop("fx_rumble")
	ok = run.play(CRACK_SECONDS, function(u, t)
		clock = STILL + t
		drift(0)
		chest(FAR, 7.8 + STILL + t, 0)
		local out = 1 - smooth(t / 0.7)
		star.Brightness = 3.4 * (0.12 + 0.88 * out)
		st.glow.Brightness = out
		if halo then
			halo.ImageTransparency = 1 - 0.42 * out
		end
		sky.tone(0.42 + 0.58 * out)
		local n = cracks.grow(t)
		if rung < #calls and n >= calls[rung + 1] then
			rung += 1
			p.sfx(if rung == 1 then "fx_warp_crack" else "fx_warp_crack_" .. rung)
			FxCamera.shake(0.1 * run.calm)
		end
		cracks.glow(smooth(u) * 0.6)
		FxCamera.cut(eye, FOV - 1.5 * math.sin(u * math.pi))
	end)
	p.stopLoop("fx_rumble")
	p.stopLoop("fx_warp_void")
	if not ok then
		return false
	end

	-- 静止：何も動かない
	dust.TimeScale = 0
	sky.stop()
	p.wait(0.4)
	if run.over() then
		return false
	end

	-- 箱が奥から一直線に飛んでくる
	st.glow.Brightness = 3
	return run.play(0.15, function(u)
		local z = FAR + (PANE.Z + 1.5 - FAR) * u ^ 1.6
		tools.setChest(st, CFrame.new(0, 1.7, z) * CFrame.Angles(math.rad(-10), math.rad(8), math.rad(-9)), 0)
		cracks.glow(0.6 + 1.6 * u)
	end)
end

-- 部屋に少しだけ残る物：吸われた本が1冊、机にぱたんと落ちる。紫の粒が消える
local function souvenir(p: any, room: CFrame)
	local st = p.st
	local book = Kit.piece(st.folder, "warp_book", Enum.PartType.Block, {
		Name = "LastBook",
		Size = BOOK * 1.9,
		LocalTransparencyModifier = if Kit.has("warp_book") then 0 else 1,
	})
	local cover = book:FindFirstChildOfClass("SurfaceAppearance")
	if cover then
		cover.Color = Color3.fromRGB(120, 112, 116) -- 品を見せる明るい光の下で、白く光りすぎないように
	end
	local motes = FxVfx.emitter(book, "sparkle", {
		Color = ColorSequence.new(RIFT, VIOLET),
		Size = NumberSequence.new({ K(0, 0.36, 0.2), K(1, 0) }),
		Lifetime = NumberRange.new(0.4, 1),
		Speed = NumberRange.new(0.3, 1.6),
		SpreadAngle = Vector2.new(180, 180),
		Brightness = 4,
		Rate = 26,
		Enabled = true,
	})
	task.spawn(function()
		local t = 0
		local landed = false
		while t < 1.6 and book.Parent do
			t += RunService.Heartbeat:Wait()
			local fall = math.min(1, t / 0.62)
			local s = math.max(0, t - 0.62)
			local y = 11 * (1 - fall ^ 2) - 1.97 + 0.35 * math.abs(math.sin(s * 16)) * math.exp(-9 * s)
			book.CFrame = room
				* CFrame.new(8.6 - 0.8 * fall, y, 7.5)
				* CFrame.Angles(math.rad(150 * (1 - fall)), math.rad(24 + 60 * (1 - fall)), math.rad(70 * (1 - fall)))
			if fall >= 1 and not landed then
				landed = true
				p.sfx("fx_fly_land")
				motes.Enabled = false
			end
		end
	end)
end

-- 7〜8. 突き破る：割れた向こうは元の部屋。箱は目の前で止まり、起き直る -----------------------------

local function burst(p: any, tools: any, run: Kit.Run): Shards?
	local st, room = p.st, run.room
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.leave()
	FxLighting.scene("reveal", 0)
	tools.moveStage(st, room)
	local folder = Instance.new("Folder")
	folder.Name = "Burst"
	folder.Parent = run.folder
	local broken = shards(folder, room * CFrame.new(PANE))
	broken.fly(0)

	p.sfx("fx_warp_shatter")
	p.sfx("fx_shockwave")
	p.sfx("fx_open")
	-- 画面が白くなるのは、ここの1回だけ
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		for _, g in sheet:GetChildren() do
			g:Destroy()
		end
		sheet.BackgroundColor3 = if Motion.reduced()
			then Color3.fromRGB(196, 186, 164)
			else Color3.fromRGB(255, 250, 238)
		sheet.BackgroundTransparency = if Motion.reduced() then 0.4 else 0.05
		FxVfx.tween(sheet, 0.4 / run.speed(), { BackgroundTransparency = 1 })
	end
	p.impact(1, GOLD)
	FxCamera.shake(1.1 * run.calm)
	local heart, heartPart = lampAt(folder, room * CFrame.new(0, 4, 1), GOLD, 46, 7)
	run.change(heart, 1.5, { Brightness = 0 })
	local _, bang = FxVfx.glow(folder, heartPart, "orb", GOLD, 46, { alpha = 0.1 })
	if bang then
		run.change(bang, 1.3, { ImageTransparency = 1 })
	end
	local chips = FxVfx.emitter(FxVfx.anchor(folder, room * CFrame.new(PANE)), "sparkle", {
		Color = ColorSequence.new(RIFT, VIOLET),
		Size = NumberSequence.new({ K(0, 0.9, 0.5), K(0.6, 0.5, 0.3), K(1, 0) }),
		Lifetime = NumberRange.new(0.7, 2),
		Speed = NumberRange.new(8, 46),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2.6,
		Rotation = NumberRange.new(0, 90),
		RotSpeed = NumberRange.new(-200, 200),
		Brightness = 4,
	})
	chips:Emit(FxVfx.count(110))
	FxVfx.hitSparks(folder, room * CFrame.new(PANE), RIFT, 60, 70)
	st.glow.Color = GOLD
	st.glow.Brightness = 3.4
	local stopRays = tools.lidRays(st, folder, GOLD, 8, 12, false)

	local NEAR = -9.8 -- 目の前で止まる所
	local SLAM = 1.32
	local clock = 0
	local slammed = false
	-- 開いた箱の中にたまった光
	local pool = part(folder, { Name = "Pool", Size = Vector3.one * 0.2, Transparency = 1 })
	local _, inner = FxVfx.glow(folder, pool, "orb", GOLD, 8.5, { alpha = 0.05 })
	if inner then
		run.change(inner, 1.5, { ImageTransparency = 0.75 })
	end
	-- 破片は、品が出たあとも流れ続ける
	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function(dt)
		clock += dt * run.speed()
		broken.fly(clock)
		broken.cool(smooth((clock - 0.12) / 0.6))
		if clock > 1.9 then
			broken.fade(math.clamp((clock - 1.9) / 0.5, 0, 1))
		end
		if clock > 2.5 and conn then
			conn:Disconnect()
			conn = nil
			folder:Destroy()
		end
	end)
	run.onEnd(function()
		if conn then
			conn:Disconnect()
			conn = nil
		end
	end)
	local ok = run.play(1.6, function(_, t)
		-- 突っこむ → 鼻先で止まって大きく前のめり（ゆっくり見せる） → はね戻って、どんと起き直る
		local hit = 1 - (1 - math.min(1, t / 0.2)) ^ 3
		local home = smooth((t - 0.8) / (SLAM - 0.8))
		local z = (PANE.Z + 1.5 + (NEAR - PANE.Z - 1.5) * hit - 0.5 * smooth((t - 0.2) / 0.6)) * (1 - home)
		local y = (1.7 + 0.5 * hit) * (1 - home) + 3.4 * math.sin(math.pi * math.clamp((t - 0.8) / (SLAM - 0.8), 0, 1))
		local lean = -10 - 24 * snap((t - 0.08) / 0.35)
		local s = math.max(0, t - SLAM)
		if t >= SLAM then
			y = 0.5 * math.abs(math.sin(s * 15)) * math.exp(-9 * s)
			if not slammed then
				slammed = true
				task.delay(0.25 / run.speed(), souvenir, p, room)
				p.sfx("fx_impact")
				p.impact(0.7, GOLD)
				FxCamera.shake(0.5 * run.calm)
				FxVfx.shockwave(folder, room * CFrame.new(0, 0.1, 0), GOLD, 15, 0.6)
			end
		end
		tools.setChest(
			st,
			CFrame.new(0, y, z)
				* CFrame.Angles(
					math.rad(lean * (1 - home) + 5 * math.sin(s * 24) * math.exp(-8 * s)),
					math.rad((8 - 14 * smooth(t / 0.7)) * (1 - home)),
					math.rad((-9 + 15 * smooth(t / 0.8)) * (1 - home))
				),
			112 * snap(t / 0.16) + 10 * math.sin(t * 24) * math.exp(-4 * t)
		)
		pool.CFrame = st.root * CFrame.new(0, 2.1, 0)
		local back = 1 - (1 - math.min(1, t / 0.45)) ^ 3
		local settle = smooth((t - 0.75) / 0.8)
		FxCamera.cut(
			look(
				room,
				(EYE + V(0, 0.4, -0.9) * back):Lerp(V(0, 5.2, -13.6), settle),
				(EYE + V(0, 0, 17)):Lerp(V(0, 5, 0), settle)
			),
			FOV + 5 * back * (1 - settle) - 10 * settle
		)
	end)
	stopRays()
	return if ok then broken else nil
end

function Warp.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "Warp")
	Kit.await(MESHES, 3)
	Kit.awaitImages(Warp.images(), 2.5)
	if run.bail() then
		return
	end
	local sheet = run.veil.gui:FindFirstChildOfClass("Frame")
	if sheet then
		sheet.BackgroundColor3 = NIGHT
	end
	local clear = awaken(p, tools, run)
	if clear == nil then
		run.bail()
		return
	end
	for _, c in run.folder:GetChildren() do
		c:Destroy()
	end
	FxWorld.apply(DEEP)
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
		focus.FarIntensity = far * 0.2
		run.onEnd(function()
			focus.FarIntensity = far
		end)
	end
	local sky = space(run, world)
	run.onEnd(sky.stop)
	if not gate(p, tools, run, world, clear) or not voyage(p, tools, run, world, sky) then
		run.bail()
		return
	end
	if burst(p, tools, run) == nil then
		run.bail()
		return
	end
	tools.popCard(p)
	if run.bail() then
		return
	end
	tools.climb(p)
	if run.bail() then
		return
	end
	run.finish()
end

return Warp
