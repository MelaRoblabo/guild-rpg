--!strict
-- 最大の開封演出「からくり宝箱」：宝箱に歯車の光が走る → 箱が開き続けて城になる → 門を3枚くぐる → 奥のばねで溜める →
--   城が巨大な宝箱のように開き、ばねが宝箱を打ち上げる → ばねの上で3回はねる → 歯車の台に着地して品が飛び出す → 部屋へ戻る。
--   台本と絵コンテは docs/reports/chestfx/09_clockwork_*。
--   - 主役の形は「歯車」。城の部品はすべて宝箱から出て、元の大きさになる（急に現れる物を作らない）。
--   - 屋根は宝箱のふたの模型を大きくした物。ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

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

local Clockwork = {}

local CENTER = V(-6000, 1200, -6000) -- 城の真ん中（地図から十分に離す）
local HALL = V(0, 0, 500) -- ばねの広間（城から離して建てる）
local GATES = V(0, 0, -500) -- 門の回廊
local HL = 9 -- 着地する歯車の台の高さ
local ROOF = 26 / 5.6 -- 宝箱のふた → 城の屋根の倍率

local GOLD = Color3.fromRGB(255, 200, 96)
local CREAM = Color3.fromRGB(255, 242, 206)
local AMBER = Color3.fromRGB(255, 166, 66)

local SHOTS = {
	lid = { pos = V(-3.4, 4.2, -13), look = V(0, 4.2, 0), fov = 54 },
	card = { pos = V(0, 5.2, -13), look = V(0, 5.9, 0), fov = 46 },
	cardClose = { pos = V(0.5, 5, -9.6), look = V(0, 5.7, 0), fov = 42 },
	cardOrbitL = { pos = V(-8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
	cardOrbitR = { pos = V(8, 5, -9.6), look = V(0, 5.8, 0), fov = 46 },
}

-- 暗い広間。月の光を真上からの金の光として使う
local DARK: FxWorld.Env = {
	lighting = {
		ClockTime = 0,
		GeographicLatitude = 35,
		Brightness = 1.3,
		Ambient = Color3.fromRGB(58, 48, 40),
		OutdoorAmbient = Color3.fromRGB(66, 54, 44),
		ColorShift_Top = Color3.fromRGB(40, 24, 0),
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0.25,
	},
	atmosphere = {
		Density = 0.32,
		Offset = 0,
		Haze = 0,
		Glare = 0,
		Color = Color3.fromRGB(44, 26, 12),
		Decay = Color3.fromRGB(30, 16, 8),
	},
	grade = { Brightness = 0, Saturation = 0.08, Contrast = 0.1, TintColor = Color3.fromRGB(255, 248, 236) },
	bloom = { Intensity = 0.45, Size = 30, Threshold = 1.9 },
	rays = { Intensity = 0 },
	exposure = -0.35,
	sky = { CelestialBodiesShown = false, StarCount = 0 },
}

-- 部品 ----------------------------------------------------------------------

-- 模型の大きさと中心（assets/fx/mesh/fx_clock_build.py の出力）。中心は模型の向き（正面が +Z）のまま
type Shape = { key: string, size: Vector3, mid: Vector3 }
local SHAPE: { [string]: Shape } = {
	gearL = { key = "clock_gear_l", size = V(5.991, 5.999, 1.368), mid = Vector3.zero },
	gearS = { key = "clock_gear_s", size = V(3.989, 3.999, 0.96), mid = Vector3.zero },
	wall = { key = "clock_wall", size = V(12.14, 11, 2.36), mid = V(0, 5.5, 0) },
	tower = { key = "clock_tower", size = V(7.24, 24.2, 7.24), mid = V(0, 12.1, 0) },
	gate = { key = "clock_gate", size = V(14.24, 17, 5.4), mid = V(0, 8.5, 0) },
	door = { key = "clock_door", size = V(3.45, 9.89, 1.28), mid = V(1.745, 4.995, 0) },
	spring = { key = "clock_spring", size = V(6, 7.92, 6), mid = V(0, 4, 0) },
	flag = { key = "clock_flag", size = V(3.78, 6.6, 0.56), mid = V(1.61, 3.3, 0) },
	banner = { key = "clock_banner", size = V(3.1, 6.741, 0.34), mid = V(0, -3.229, 0) },
}
local MESHES: { string } = {}
for _, s in SHAPE do
	table.insert(MESHES, s.key)
end

type Piece = { part: BasePart, shape: Shape, scale: Vector3 }
local TURN = CFrame.Angles(0, math.pi, 0) -- 模型の正面を -Z（カメラの側）へ向ける

local function make(parent: Instance, kind: string, scale: Vector3): Piece
	local shape = SHAPE[kind]
	local b = Kit.piece(parent, shape.key, Enum.PartType.Block, {
		Name = kind,
		Size = shape.size * scale,
		Color = Color3.new(1, 1, 1),
		Material = Enum.Material.SmoothPlastic,
	})
	b.LocalTransparencyModifier = if Kit.has(shape.key) then 0 else 1 -- 模型が読めなかった部品は出さない（箱の形で見せない）
	return { part = b, shape = shape, scale = scale }
end

-- 部品を置く。at は模型の原点、k は全体の倍率
local function put(pc: Piece, at: CFrame, k: number?)
	local s = pc.scale * (k or 1)
	pc.part.Size = pc.shape.size * s
	pc.part.CFrame = at * TURN * CFrame.new(pc.shape.mid * s)
end

local function set(parent: Instance, kind: string, at: CFrame, scale: Vector3?): Piece
	local pc = make(parent, kind, scale or Vector3.one)
	put(pc, at)
	return pc
end

local function deg(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 行きすぎてから止まる（機械がはまる動き）
local function snap(x: number): number
	x = math.clamp(x, 0, 1)
	local c = 1.9
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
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

-- 手前から照らす大きな光（金の面を立たせる）
local function key(parent: Instance, from: Vector3, to: Vector3, color: Color3, power: number, angle: number)
	local holder =
		part(parent, { Name = "Key", Size = Vector3.one, CFrame = CFrame.lookAt(from, to), Transparency = 1 })
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Front
	l.Color = color
	l.Range = 60
	l.Angle = angle
	l.Brightness = power
	l.Shadows = true
	l.Parent = holder
	return l
end

local function dust(parent: Instance, cf: CFrame, n: number, spread: number, size: number)
	local e = FxVfx.emitter(FxVfx.anchor(parent, cf), "smoke", {
		Color = ColorSequence.new(Color3.fromRGB(196, 156, 104)),
		Size = FxVfx.seq(size * 0.5, size * 1.6),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(spread * 0.5, spread),
		SpreadAngle = Vector2.new(80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0.1,
		LightInfluence = 0.6,
	})
	e:Emit(FxVfx.count(n))
end

local function floorAt(parent: Instance, cf: CFrame, size: Vector3)
	part(parent, {
		Name = "Floor",
		Size = size,
		CFrame = cf * CFrame.new(0, -size.Y / 2, 0),
		Color = Color3.fromRGB(78, 50, 30),
		Material = Enum.Material.WoodPlanks,
	})
end

-- 用意 ----------------------------------------------------------------------

function Clockwork.images(): { string }
	local list = {}
	for _, name in { "clock_line", "clock_color", "clock_normal", "clock_rough", "sparkle", "beam", "ring", "smoke" } do
		local id = Art.fx(name)
		if id then
			table.insert(list, id)
		end
	end
	return list
end

local drawn = false
function Clockwork.prepareSounds()
	Sfx.prepare({ "fx_clock_wind", "fx_clock_build", "fx_clock_gate", "fx_clock_spring" })
	if not drawn then
		drawn = true
		task.spawn(Kit.draw, MESHES, 8)
	end
end

function Clockwork.warm(_folder: Instance, _origin: CFrame)
	Clockwork.prepareSounds()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Clockwork.images())
		end)
		Kit.draw(MESHES, 6) -- 間があくと表面の絵が外れることがあるので、出番の直前にも描く
	end)
end

-- 1. 部屋：歯車の光が走り、歯車がせり出して回る ------------------------------------------

type ChestGear = { piece: Piece, x: number, y: number, dir: number, teeth: number, at: number }

-- カチ、カチと1歯ずつ進む角度（度）。beats は進む時刻（ゼンマイの音の山に合わせる）
local BEATS = { 0.4, 0.8, 1.13, 1.35, 1.55, 1.75, 2.1 }
local function ticks(t: number, teeth: number): number
	local a = 0
	for _, b in BEATS do
		if t > b then
			a += snap((t - b) / 0.13) * 360 / teeth
		end
	end
	return a
end

local function awaken(p: any, tools: any, run: Kit.Run): ({ ChestGear }?, PointLight)
	local st, room, folder = p.st, run.room, run.folder
	tools.bare(st)
	st.aura.Enabled = false
	local light = lampAt(folder, room * CFrame.new(0, 2.6, -5), GOLD, 14, 0)
	FxCamera.cut(look(room, V(1.6, 2.7, -11), V(0, 1.7, 0)), 46)
	FxCamera.move(look(room, V(-0.7, 2.2, -8.6), V(0, 1.6, 0)), 2.2 / run.speed(), "inOut", 44)

	local gears: { ChestGear } = {
		{ piece = make(folder, "gearL", V(0.42, 0.42, 0.3)), x = -1.35, y = 1.1, dir = 1, teeth = 14, at = 0.62 },
		{ piece = make(folder, "gearS", V(0.44, 0.44, 0.36)), x = 0.68, y = 0.86, dir = -1.4, teeth = 10, at = 0.95 },
		{ piece = make(folder, "gearS", V(0.4, 0.4, 0.36)), x = 1.85, y = 1.75, dir = 1.4, teeth = 10, at = 1.25 },
	}
	-- 光の線：歯車の形をなぞって現れる
	local image = Art.fx("clock_line")
	local lines: { { label: ImageLabel, sweep: UIGradient, at: number } } = {}
	for i, g in gears do
		g.piece.part.Transparency = 1
		if image then
			local big = i == 1
			local d = (if big then 2.52 else g.piece.scale.X * 4) * 1.25
			local rect = if big then Rect.new(0, 0, 512, 512) else Rect.new(512, 0, 1024, 512)
			local _, label =
				Kit.panel(folder, image, room * CFrame.new(g.x, g.y, -1.96), Vector2.new(d, d), rect, GOLD, false);
			(label.Parent :: SurfaceGui).Brightness = 3
			local sweep = Instance.new("UIGradient")
			sweep.Rotation = 35 * i
			sweep.Transparency = NumberSequence.new(1)
			sweep.Parent = label
			table.insert(lines, { label = label, sweep = sweep, at = (i - 1) * 0.28 })
		end
	end
	p.sfx("fx_clock_wind")
	local clicks = 0
	local ok = run.play(2.2, function(_, t)
		light.Brightness = 2.2 * smooth(t / 0.8)
		for _, l in lines do
			local u = math.clamp((t - l.at) / 0.5, 0, 1)
			local fadeOut = math.clamp((t - l.at - 0.85) / 0.4, 0, 1)
			if u <= 0 then
				continue
			end
			local edge = math.clamp(u, 0.02, 0.97)
			l.sweep.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, fadeOut),
				NumberSequenceKeypoint.new(edge, fadeOut),
				NumberSequenceKeypoint.new(math.min(0.99, edge + 0.02), if u >= 1 then fadeOut else 1),
				NumberSequenceKeypoint.new(1, if u >= 1 then fadeOut else 1),
			})
		end
		for _, g in gears do
			local u = snap((t - g.at) / 0.22)
			if t < g.at then
				continue
			end
			g.piece.part.Transparency = 0
			put(g.piece, room * CFrame.new(g.x, g.y, -1.5 - 0.5 * u) * deg(0, 0, ticks(t, g.teeth) * g.dir))
		end
		-- 1歯ごとに、箱が小さく身ぶるいする
		local due = 0
		local jolt = 0
		for _, b in BEATS do
			if t > b then
				due += 1
				jolt = math.max(0, 1 - (t - b) / 0.12)
			end
		end
		if due > clicks then
			clicks = due
			FxCamera.shake(0.03 * run.calm)
			FxVfx.burst(folder, room * CFrame.new(-1.35, 1.1, -2.3), GOLD, 8, 7, 0.2)
		end
		tools.setChest(st, CFrame.Angles(0, 0, math.rad(1.1 * jolt * run.calm)), 0)
	end)
	return if ok then gears else nil, light
end

-- 2〜3. 箱が開き続けて城になる ----------------------------------------------------

type Item = {
	piece: Piece?,
	roof: { { part: BasePart, size: Vector3, rel: CFrame } }?, -- 屋根（宝箱のふたの模型）
	hinge: CFrame,
	home: CFrame, -- 城の真ん中からの場所
	at: number, -- 出てくる秒
	dur: number,
	group: string, -- いっしょに倒れるまとまり
	spin: number, -- 回る速さ（歯車。度/秒）
	from: CFrame, -- 出るときの向き
	landed: boolean,
}

type Castle = { items: { Item }, doors: { Item }, pose: (grow: number, open: number, clock: number) -> () }

-- 倒れるまとまり：軸の場所・向き・倒れる角度
local FALL: { [string]: { pivot: Vector3, turn: Vector3, delay: number } } = {
	front = { pivot = V(0, 0, -8), turn = V(-84, 0, 0), delay = 0 },
	back = { pivot = V(0, 0, 10), turn = V(82, 0, 0), delay = 0.05 },
	left = { pivot = V(-13, 0, 0), turn = V(0, 0, 80), delay = 0.1 },
	right = { pivot = V(13, 0, 0), turn = V(0, 0, -80), delay = 0.1 },
	farLeft = { pivot = V(-17, 0, -4), turn = V(-58, 0, 34), delay = 0.2 },
	farRight = { pivot = V(17, 0, -4), turn = V(-58, 0, -34), delay = 0.2 },
}

-- 重い物が倒れて、床で1回はねる
local function fallCurve(x: number): number
	if x <= 0 then
		return 0
	elseif x < 0.7 then
		return (x / 0.7) ^ 2.2
	elseif x < 1 then
		local u = (x - 0.7) / 0.3
		return 1 - 0.09 * 4 * u * (1 - u)
	end
	return 1
end

local function castle(p: any, run: Kit.Run, world: CFrame): Castle
	local st, folder = p.st, run.folder
	local rng = Random.new(9)
	local items: { Item } = {}
	local function add(kind: string, group: string, at: number, home: CFrame, scale: Vector3?, spin: number?): Item
		local item: Item = {
			piece = make(folder, kind, scale or Vector3.one),
			hinge = CFrame.identity,
			home = home,
			at = at,
			dur = 0.42,
			group = group,
			spin = spin or 0,
			from = deg(rng:NextInteger(-80, 80), rng:NextInteger(-160, 160), rng:NextInteger(-60, 60)),
			landed = false,
		}
		table.insert(items, item)
		return item
	end
	local TALL = V(1.15, 17 / 11, 1)
	add("wall", "back", 0.1, CFrame.new(0, 0, 9) * deg(0, 180, 0), V(2.1, 17 / 11, 1))
	for i, s in { -1, 1 } do
		local side = if s < 0 then "left" else "right"
		local far = if s < 0 then "farLeft" else "farRight"
		local late = i * 0.07
		add("wall", side, 0.4 + late, CFrame.new(s * 12.2, 0, 2) * deg(0, -s * 90, 0), TALL)
		add("tower", side, 0.7 + late, CFrame.new(s * 10.2, 0, -7.2), V(1, 1.08, 1))
		local outer = CFrame.new(s * 18.9, 0, -6.2) * deg(0, s * 14, 0)
		add("wall", far, 1.28 + late, outer)
		add("tower", far, 1.5 + late, CFrame.new(s * 26, 0, -4), V(0.88, 0.72, 0.88))
		-- 歯車：壁の座と塔の足もと
		add("gearL", far, 1.72 + late, outer * CFrame.new(0, 4.95, -1.15), V(0.86, 0.86, 0.86), s * 60)
		add("gearS", far, 1.78 + late, outer * CFrame.new(3.75, 2.75, -1.1), V(0.8, 0.8, 0.8), -s * 84)
		add("gearS", far, 1.84 + late, outer * CFrame.new(-3.6, 2.7, -1.1), V(0.72, 0.72, 0.8), -s * 84)
		add("gearL", side, 1.66 + late, CFrame.new(s * 10.2, 4.4, -10.3), V(0.74, 0.74, 0.74), s * 60)
		add("gearS", far, 1.9 + late, CFrame.new(s * 26, 3.4, -7.2), V(0.9, 0.9, 0.9), s * 84)
		add("banner", "front", 2.05 + late, CFrame.new(s * 5.95, 12, -9.15), V(0.55, 0.72, 0.6))
		add("flag", far, 2.62 + late, CFrame.new(s * 26, 17.2, -4) * deg(0, 180, 0), V(0.7, 0.7, 0.7))
	end
	add("gate", "front", 0.98, CFrame.new(0, 0, -7))
	local doors = {
		add("door", "front", 1.12, CFrame.new(3.5, 0, -7)),
		add("door", "front", 1.16, CFrame.new(-3.5, 0, -7) * deg(0, 180, 0)),
	}
	-- 屋根：宝箱のふたを大きくした物
	local roof = {}
	for _, cp in st.parts do
		if cp.lid then
			local c = cp.part:Clone()
			c.Parent = folder
			table.insert(roof, { part = c, size = cp.part.Size, rel = cp.rel })
		end
	end
	local lid: Item = {
		roof = roof,
		hinge = st.hingeRel,
		home = CFrame.new(0, 17 - 2.1 * ROOF * 1.25, 1),
		at = 2.05,
		dur = 0.5,
		group = "roof",
		spin = 0,
		from = CFrame.identity,
		landed = false,
	}
	table.insert(items, lid)
	add("flag", "roof", 2.6, CFrame.new(0, 25.4, 1) * deg(0, 180, 0), V(1.1, 1.1, 1.1))

	-- 暗がりで回る巨大な歯車（奥行きと、からくりの世界の気配）
	local giants: { { piece: Piece, at: CFrame, spin: number } } = {}
	for _, g in
		{
			{ pos = V(-46, 24, 62), s = 9.5, spin = 7 },
			{ pos = V(13, 44, 74), s = 9.5, spin = -7 },
			{ pos = V(66, 16, 66), s = 8.5, spin = 8 },
			{ pos = V(-92, 50, 88), s = 9, spin = -7 },
			{ pos = V(86, 66, 92), s = 9, spin = 6 },
		}
	do
		local pc = make(folder, "gearL", V(g.s, g.s, g.s * 0.6))
		table.insert(giants, { piece = pc, at = CFrame.new(g.pos), spin = g.spin })
	end

	local function groupAt(name: string, open: number): CFrame
		local f = FALL[name]
		if f == nil or open <= 0 then
			return CFrame.identity
		end
		local u = fallCurve((open - f.delay) / 0.8)
		return CFrame.new(f.pivot) * deg(f.turn.X * u, f.turn.Y * u, f.turn.Z * u) * CFrame.new(-f.pivot)
	end

	-- grow：組み上がりの秒、open：倒れる秒、clock：歯車の時計
	local function pose(grow: number, open: number, clock: number)
		for _, g in giants do
			put(g.piece, world * g.at * deg(0, 0, clock * g.spin))
		end
		for _, item in items do
			local raw = (grow - item.at) / item.dur
			local shown = raw > 0
			local u = snap(raw)
			local k = 0.06 + 0.94 * u
			local home = item.home
			if item.spin ~= 0 then
				home *= deg(0, 0, item.spin * clock)
			end
			-- 宝箱の中から弧を描いて出る
			local r = math.clamp(raw, 0, 1)
			local pos = V(0, 1.6, 0):Lerp(home.Position, u) + V(0, 5 * math.sin(r * math.pi) * (1 - r * 0.5), 0)
			local cf = CFrame.new(pos) * home.Rotation * CFrame.new():Lerp(item.from, (1 - r) ^ 1.5)
			local lift = 0
			local group: CFrame
			if item.group == "roof" then
				-- ふた：はね上がって開き、奥の壁といっしょに向こうへ落ちる
				lift = 118 * snap(open / 0.5)
				group = groupAt("back", open)
			else
				group = groupAt(item.group, open)
			end
			local pc = item.piece
			if pc then
				pc.part.Transparency = if shown and not (item.group == "roof" and open > 0) then 0 else 1
				put(pc, world * group * cf, k)
			elseif item.roof then
				local ks = V(ROOF, ROOF * 1.25, ROOF) * (1 / ROOF + (1 - 1 / ROOF) * u)
				local hinge = CFrame.new(item.hinge.Position * ks) * deg(lift, 0, 0)
				for _, b in item.roof do
					b.part.Transparency = if shown then 0 else 1
					b.part.Size = b.size * ks
					b.part.CFrame = world
						* group
						* CFrame.new(pos)
						* hinge
						* CFrame.new(b.rel.Position * ks)
						* b.rel.Rotation
				end
			end
		end
	end
	return { items = items, doors = doors, pose = pose }
end

local function transform(p: any, tools: any, run: Kit.Run, world: CFrame, c: Castle, gears: { ChestGear }): boolean
	local st, folder = p.st, run.folder
	p.sfx("fx_clock_build")
	local shut = false
	local n = 0
	return run.play(3.7, function(_, t)
		c.pose(t, 0, t)
		for _, g in gears do
			put(
				g.piece,
				world * CFrame.new(g.x, g.y, -2) * deg(0, 0, t * 200 * g.dir),
				math.max(0.02, 1 - math.max(0, t - 0.6) * 2)
			)
			if t > 1.05 then
				g.piece.part.Transparency = 1
			end
		end
		-- はまるたびに、ほこりと火花
		for _, item in c.items do
			if not item.landed and t > item.at + item.dur * 0.55 then
				item.landed = true
				n += 1
				local foot = world * CFrame.new(item.home.X, math.max(0.3, item.home.Y), item.home.Z)
				if item.home.Y < 0.5 then
					dust(folder, foot, 7, 12, 3)
				end
				FxVfx.burst(folder, foot * CFrame.new(0, 4, -3), GOLD, 10, 16, 0.5)
				FxCamera.shake(0.09 * run.calm)
			end
		end
		local rattle = math.max(0, 1 - t / 2) * run.calm
		tools.setChest(
			st,
			CFrame.new(0, 0.25 * math.abs(math.sin(t * 17)) * rattle, 0)
				* CFrame.Angles(0, 0, math.rad(3 * math.sin(t * 31) * rattle)),
			if t < 1.4 then 60 * snap(t / 0.25) else 60 * (1 - smooth((t - 1.4) / 0.3))
		)
		-- 屋根がはまって、ガチン
		if not shut and t > 2.42 then
			shut = true
			p.sfx("fx_lid_slam")
			p.sfx("fx_shockwave")
			p.impact(0.6, GOLD)
			FxCamera.shake(0.6 * run.calm)
			FxVfx.shockwave(folder, world * CFrame.new(0, 0.4, -4), GOLD, 60, 0.8)
			for _, x in { -20, -8, 8, 20 } do
				dust(folder, world * CFrame.new(x, 0.5, -11), 9, 22, 5)
			end
		end
		-- 半周しながら引いて上がる
		local u = smooth(t / 2.7)
		local a = math.rad(-32 * math.sin(math.pi * u) - 9 * u)
		local d = 10.6 + 41 * smooth(t / 2.2)
		FxCamera.cut(
			look(world, V(math.sin(a) * d, 2.4 + 2.2 * u, -math.cos(a) * d), V(0, 1.7 + 10.6 * smooth(u * 1.1), 0)),
			46 + 6 * math.sin(math.pi * u)
		)
	end)
end

-- 4. 門を3枚くぐる --------------------------------------------------------------

local GATE_GAP = 15
local function gates(p: any, run: Kit.Run, world: CFrame, c: Castle): boolean
	local folder = run.folder
	local site = world * CFrame.new(GATES)
	-- 回廊
	local set3 = Instance.new("Folder")
	set3.Name = "Gates"
	set3.Parent = folder
	floorAt(set3, site * CFrame.new(0, 0, 25), V(16, 1, 90))
	local leaves: { { l: Piece, r: Piece, z: number } } = {}
	local wheels: { { piece: Piece, at: CFrame, spin: number } } = {}
	for i = 0, 2 do
		local z = i * GATE_GAP
		set(set3, "gate", site * CFrame.new(0, 0, z))
		local l, r = make(set3, "door", Vector3.one), make(set3, "door", Vector3.one)
		table.insert(leaves, { l = l, r = r, z = z })
		lampAt(set3, site * CFrame.new(0, 8, z + 6), GOLD, 22, 0.8)
		lampAt(set3, site * CFrame.new(0, 5, z - 5), CREAM, 14, 0.4)
		for _, s in { -1, 1 } do
			set(set3, "wall", site * CFrame.new(s * 7.6, 0, z + 7.5) * deg(0, -s * 90, 0), V(1.12, 1.35, 1))
			table.insert(wheels, {
				piece = make(set3, "gearL", V(0.9, 0.9, 0.8)),
				at = site * CFrame.new(s * 6.4, 6.7, z + 7.5) * deg(0, s * 90, 0),
				spin = s * 150,
			})
		end
	end
	-- 奥からあふれる光（やわらかい光の玉を重ねる）
	local orb = Art.fx("orb")
	if orb then
		for i, size in { 34, 20, 11 } do
			Kit.sprite(
				set3,
				orb,
				site:PointToWorldSpace(V(0, 5.5, 46 + i)),
				Vector2.new(size, size),
				Rect.new(0, 0, 0, 0),
				if i == 3 then CREAM else GOLD,
				false
			)
		end
	end
	lampAt(set3, site * CFrame.new(0, 6, 41), GOLD, 26, 2)
	local function swing(leaf: { l: Piece, r: Piece, z: number }, u: number)
		local a = 82 * u
		put(leaf.l, site * CFrame.new(3.5, 0, leaf.z) * deg(0, a, 0))
		put(leaf.r, site * CFrame.new(-3.5, 0, leaf.z) * deg(0, 180 - a, 0))
	end
	for _, leaf in leaves do
		swing(leaf, 0)
	end

	-- 城の正門へ走り出す。目の前まで来たら、同じ門のある回廊へつなぐ
	local start = world:ToObjectSpace(FxCamera.current())
	p.sfx("fx_clock_gate")
	local homes = {}
	for i, d in c.doors do
		homes[i] = d.home
	end
	local ok = run.play(0.8, function(u, t)
		local a = 82 * smooth((t - 0.34) / 0.5)
		c.doors[1].home = homes[1] * deg(0, a, 0)
		c.doors[2].home = homes[2] * deg(0, -a, 0)
		c.pose(10, 0, 3.7 + t)
		local goal = look(CFrame.identity, V(0, 4.6, -13), V(0, 5, 0))
		FxCamera.cut(world * start:Lerp(goal, u ^ 2.4), 46 + 22 * u ^ 2)
	end)
	for i, d in c.doors do
		d.home = homes[i]
	end
	if not ok then
		return false
	end
	local heard = 1
	ok = run.play(1.35, function(u, t)
		local z = -6 + 46 * (0.42 * u + 0.58 * u ^ 2.3)
		for i, leaf in leaves do
			local near = (z - (leaf.z - GATE_GAP * 0.85)) / 7
			swing(leaf, if i == 1 then math.max(0.92, smooth(0.8 + t)) else snap(near))
			if i > heard and near > 0 then
				heard = i
				p.sfx("fx_clock_gate")
				FxCamera.shake(0.12 * run.calm)
				FxVfx.burst(set3, site * CFrame.new(0, 5, leaf.z), GOLD, 26, 20, 0.5)
			end
		end
		for _, w in wheels do
			put(w.piece, w.at * deg(0, 0, w.spin * t * (1 + u)))
		end
		FxCamera.cut(
			look(site, V(0, 4.6, z), V(0, 5, z + 10)) * CFrame.Angles(0, 0, math.rad(4 * math.sin(u * 5) * run.calm)),
			68 + 16 * u
		)
		if u > 0.86 then
			run.veil.fill(0.14 / run.speed())
		end
	end)
	set3:Destroy()
	return ok
end

-- 5. 城の奥：ばねで溜める ----------------------------------------------------------

local CHEST_ON = 1.15 -- ばねの上の端から、宝箱の底まで（歯車の台の厚み）

local function platform(parent: Instance, k: number): (Piece, Piece)
	return make(parent, "spring", V(1.25 * k, 1, 1.25 * k)), make(parent, "gearL", V(1.9 * k, 1.9 * k, 1.4))
end

-- ばねを top の高さまで伸ばし、歯車の台を載せる
local function press(spring: Piece, plate: Piece, at: CFrame, top: number, spin: number)
	spring.scale = V(spring.scale.X, math.max(0.05, top / 8), spring.scale.Z)
	put(spring, at)
	put(plate, at * CFrame.new(0, top + 0.5, 0) * deg(90, 0, spin))
end

local function wind(p: any, tools: any, run: Kit.Run, world: CFrame): boolean
	local st = p.st
	local site = world * CFrame.new(HALL)
	local hall = Instance.new("Folder")
	hall.Name = "Hall"
	hall.Parent = run.folder
	floorAt(hall, site, V(90, 1, 70))
	local spring, plate = platform(hall, 1)
	local wheels: { { piece: Piece, at: CFrame, dir: number } } = {}
	local function wheel(kind: string, at: CFrame, scale: number, dir: number)
		table.insert(wheels, { piece = make(hall, kind, V(scale, scale, scale)), at = site * at, dir = dir })
	end
	for _, s in { -1, 1 } do
		wheel("gearL", CFrame.new(s * 11.6, 4.2, 1.5), 1.9, s)
		wheel("gearS", CFrame.new(s * 7.4, 12, 5.5), 1.7, -s * 1.4)
		set(hall, "wall", site * CFrame.new(s * 8, 0, 10), V(1.33, 1.7, 1))
		set(hall, "wall", site * CFrame.new(s * 24, 0, 10), V(1.33, 1.7, 1))
		set(hall, "tower", site * CFrame.new(s * 16, 0, 6.5))
		set(hall, "banner", site * CFrame.new(s * 4.6, 16.4, 8.2), V(1.1, 1.1, 1.1))
	end
	wheel("gearL", CFrame.new(0, 13, 8.4), 1.05, 1.8)
	key(hall, site * V(-14, 22, -20), site * V(0, 6, 2), CREAM, 1.7, 60)
	key(hall, site * V(18, 12, -14), site * V(0, 5, 3), AMBER, 0.7, 70)
	lampAt(hall, site * CFrame.new(0, 14, 5), AMBER, 26, 0.6)
	local leak = lampAt(hall, site * CFrame.new(0, 8, -3.4), GOLD, 16, 0)
	FxVfx.ambient(hall, site * CFrame.new(0, 8, 0), GOLD)

	tools.moveStage(st, site)
	st.glow.Color = GOLD
	st.glow.Brightness = 1
	local function set5(top: number, turn: number, shake: number, lid: number)
		press(spring, plate, site, top, turn)
		for _, w in wheels do
			put(w.piece, w.at * deg(0, 0, turn * 1.1 * w.dir))
		end
		tools.setChest(st, CFrame.new(shake * 0.08, top + CHEST_ON, 0) * CFrame.Angles(0, 0, math.rad(shake * 2)), lid)
	end
	FxCamera.cut(look(site, V(0, 10, -25), V(0, 8.4, 0)), 52)
	FxCamera.move(look(site, V(0, 6.6, -15), V(0, 6.5, 0)), 1.9 / run.speed(), "inOut", 44)
	run.veil.recede(0.4 / run.speed(), 0.5)
	p.sfx("fx_clock_wind")
	p.loop("fx_rumble")
	local stop: (() -> ())? = nil
	local clicks = 0
	local ok = run.play(1.95, function(u, t)
		-- 1歯ごとに、ぎりっと縮む
		local steps = ticks(t, 1) / 360 / #BEATS
		if #BEATS * steps > clicks + 0.5 then
			clicks += 1
			FxCamera.shake((0.03 + 0.05 * u) * run.calm)
			FxVfx.hitSparks(hall, site * CFrame.new(8.2 * (if clicks % 2 == 0 then 1 else -1), 6.5, 0), GOLD, 14, 22)
		end
		leak.Brightness = 1.8 * u ^ 2
		local a = u * u * run.calm
		set5(8.6 - 5 * steps, steps * 190, math.sin(t * 61) * a, 1 + 3 * a * math.abs(math.sin(t * 27)))
		if stop == nil and u > 0.4 then
			stop = tools.lidRays(st, hall, GOLD, 7, 9, true)
		end
	end)
	p.stopLoop("fx_rumble")
	if stop then
		stop()
	end
	if ok then
		-- 音も動きも止まる
		set5(3.45, 190, 0, 0)
		leak.Brightness = 0.25
		p.wait(0.35)
	end
	hall:Destroy()
	return ok and not run.over()
end

-- 6〜8. 城が開き、宝箱が打ち上がって踊り、着地する --------------------------------------

type Flyer = { piece: Piece, a: number, spin: number, tilt: CFrame, big: boolean }

local BOTTOM = 5.6 -- はねるときに、ばねがいちばん縮む高さ（台の上の端）
local TOP_REST = HL - CHEST_ON
-- はね方：始まる秒・続く秒・高さ
local HOPS = {
	{ at = 0, dur = 1.05, from = 4, to = BOTTOM, peak = 21 },
	{ at = 1.05, dur = 0.8, from = BOTTOM, to = BOTTOM, peak = 9 },
	{ at = 1.85, dur = 0.62, from = BOTTOM, to = TOP_REST, peak = 5 },
}
local LAND = 2.47

local function release(p: any, tools: any, run: Kit.Run, world: CFrame, c: Castle): boolean
	local st, folder = p.st, run.folder
	local spring, plate = platform(folder, 0.95)
	local flyers: { Flyer } = {}
	local many = 14
	for i = 1, many do
		local big = i % 2 == 0
		local s = if big then 0.5 else 0.55
		flyers[i] = {
			piece = make(folder, if big then "gearL" else "gearS", V(s, s, s)),
			a = i / many * math.pi * 2,
			spin = if big then 1 else -1.4,
			tilt = deg(math.random(0, 360), math.random(0, 360), 0),
			big = big,
		}
	end
	-- 手前をかすめる歯車
	local near: { { piece: Piece, from: Vector3, to: Vector3 } } = {}
	for i = 1, if Motion.reduced() then 1 else 3 do
		local s = ({ -1, 1, -1 })[i]
		near[i] = {
			piece = make(folder, "gearL", V(1.1, 1.1, 1.1)),
			from = V(s * 4, 8 + i * 3, -8),
			to = V(s * (13 + i * 4), 10 + i * 6, -62),
		}
	end
	local core = lampAt(folder, world * CFrame.new(0, 8, 0), GOLD, 60, 2.2)
	local lamp, lampPart = lampAt(folder, world, CREAM, 22, 0.55)

	tools.moveStage(st, world * CFrame.new(0, HL, 0))
	st.shots = SHOTS
	st.glow.Color = GOLD
	st.glow.Brightness = 1.6
	p.sfx("fx_clock_spring")
	p.sfx("fx_burst")
	p.sfx("fx_shockwave")
	p.impact(1, CREAM)
	FxVfx.impactFrame()
	FxLighting.flash(1)
	FxCamera.shake(0.9 * run.calm)
	run.exposure(0.2, -0.1)
	FxVfx.shockwave(folder, world * CFrame.new(0, 0.5, 0), CREAM, 90, 1)
	FxVfx.hitSparks(folder, world * CFrame.new(0, 14, 0), GOLD, 90, 90)
	FxVfx.burst(folder, world * CFrame.new(0, 12, 0), GOLD, 150, 60, 1.1)
	local column = FxVfx.pillar(folder, world:PointToWorldSpace(V(0, 0, 0)), 90, 11, GOLD)
	for _, b in column:GetChildren() do
		if b:IsA("Beam") then
			run.change(b, 0.9, { Width0 = 0, Width1 = 0 })
		end
	end
	run.change(core, 1.2, { Brightness = 0.7 })
	local stop = tools.lidRays(st, folder, GOLD, 9, 16, false)

	-- 宝箱の後ろで回る光の筋と、舞い上がる金の粉
	local behind = part(folder, { Name = "Behind", Size = Vector3.one, CFrame = world, Transparency = 1 })
	local _, sun = FxVfx.glow(folder, behind, "rays", GOLD, 38, { spin = 26, alpha = 0.3 })
	FxVfx.glow(folder, behind, "orb", AMBER, 24, { alpha = 0.45 })
	local storm = FxVfx.emitter(
		part(folder, { Name = "Storm", Size = V(70, 1, 50), CFrame = world * CFrame.new(0, 1, 4), Transparency = 1 }),
		"sparkle",
		{
			Shape = Enum.ParticleEmitterShape.Box,
			Color = ColorSequence.new(CREAM, AMBER),
			Size = FxVfx.seq(1, 0),
			Transparency = FxVfx.fade(),
			Lifetime = NumberRange.new(1.2, 2.4),
			Speed = NumberRange.new(10, 30),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(14, 14),
			Rate = FxVfx.count(130),
			Enabled = true,
		}
	)
	storm:Emit(FxVfx.count(120))

	local hop = 1
	local crash = false
	local landed = false
	local function gearsAt(t: number)
		for _, f in flyers do
			local r = 24 * (1 - math.exp(-2.6 * t)) + 2
			local a = f.a + t * 0.9
			local ring = CFrame.new(
				math.cos(a) * r,
				HL + 9 * (1 - math.exp(-3 * t)) + 3 * math.sin(a * 2 + t),
				math.sin(a) * r
			) * f.tilt * deg(t * 170 * f.spin, t * 90, 0)
			-- 着地のあと：かみ合って、品の後ろの輪になる
			local h = f.a
			local halo = CFrame.new(math.cos(h) * 5.9, HL + 5.5 + math.sin(h) * 5.9, 5)
				* deg(0, 0, math.deg(h) + t * 46 * f.spin)
			local u = smooth((t - LAND - 0.05 - (f.a % 1) * 0.1) / 0.55)
			put(f.piece, world * ring:Lerp(halo, u))
		end
	end
	local ok = run.play(3.05, function(_, t)
		c.pose(10, t, 3.7 + t)
		gearsAt(t)
		if not crash and t > 0.62 then
			crash = true
			p.sfx("fx_lid_slam")
			FxCamera.shake(0.5 * run.calm)
			for i = 0, 9 do
				local a = i / 10 * math.pi * 2
				dust(folder, world * CFrame.new(math.cos(a) * 26, 0.5, math.sin(a) * 22), 8, 26, 6)
			end
		end
		for _, n in near do
			put(n.piece, world * CFrame.new(n.from:Lerp(n.to, (t / 0.95) ^ 1.3)) * deg(t * 260, t * 190, 40))
			n.piece.part.Transparency = if t < 0.95 then 0 else 1
		end
		-- 宝箱：ばねの上で3回はねる
		while hop < #HOPS and t >= HOPS[hop].at + HOPS[hop].dur do
			hop += 1
			p.sfx("fx_clock_spring")
			FxCamera.shake(0.3 * run.calm)
			FxCamera.punch(4)
			FxVfx.shockwave(folder, world * CFrame.new(0, BOTTOM + 1, 0), GOLD, 20 + 6 * hop, 0.7)
			FxVfx.burst(folder, world * CFrame.new(0, BOTTOM + 2, 0), GOLD, 50, 26, 0.7)
		end
		local h = HOPS[hop]
		local u = math.clamp((t - h.at) / h.dur, 0, 1)
		local seat = h.from + (h.to - h.from) * u + h.peak * 4 * u * (1 - u)
		if t >= LAND then
			seat = TOP_REST - 0.7 * math.exp(-7 * (t - LAND)) * math.sin((t - LAND) * 22)
		end
		-- ばねは宝箱を追って伸び、伸びきると下でゆれて待つ
		local reach = math.min(seat, 15 + 1.2 * math.sin(t * 24))
		press(spring, plate, world, reach, t * 120)
		local turn = if t < 1.85 then 360 * smooth(t / 1.85) * (if Motion.reduced() then 0 else 1) else 0
		local sway = if t < LAND then math.sin(t * 5.2) * 13 * run.calm else 0
		tools.setChest(
			st,
			CFrame.new(0, seat + CHEST_ON - HL, 0) * CFrame.Angles(math.rad(sway * 0.5), math.rad(turn), math.rad(sway)),
			if t < LAND
				then 118 * snap(t / 0.3) + 22 * math.sin(t * 19) * math.min(1, t)
				else 118 + 14 * math.exp(-6 * (t - LAND)) * math.sin((t - LAND) * 30)
		)
		lampPart.CFrame = world * CFrame.new(0, seat + 5, -6)
		behind.CFrame = world * CFrame.new(0, seat + 3.6, 7)
		if not landed and t >= LAND then
			landed = true
			stop()
			storm.Rate = FxVfx.count(30)
			if sun then
				run.change(sun, 0.8, { ImageTransparency = 0.62 }) -- 品より前に出ないように
			end
			p.sfx("fx_lid_slam")
			p.sfx("fx_impact")
			p.impact(0.8, CREAM)
			FxCamera.shake(0.7 * run.calm)
			FxVfx.shockwave(folder, world * CFrame.new(0, HL + 0.3, 0), CREAM, 34, 0.7)
			FxVfx.hitSparks(folder, world * CFrame.new(0, HL + 0.6, -1), GOLD, 60, 50)
		end
		-- カメラ：いちばん引いた画 → 箱について上がり、寄る → 正面
		local wide = smooth((t - 0.6) / 0.75)
		local front = smooth((t - 2.0) / 0.6)
		local d = 56 - 36 * wide - 7 * front
		local side = -7 * (1 - front) - 4 * wide * (1 - front)
		local y = 7 + (seat - 2) * wide * (1 - front) * 0.7 + (HL + 5.2 - 7) * front
		local aim = 14 * (1 - wide) + (seat + 3) * wide * (1 - front) + (HL + 4.4) * wide * front
		FxCamera.cut(look(world, V(side, y, -d), V(0, aim, 0)), 54 - 4 * wide - 4 * front)
	end)
	if not ok then
		return false
	end
	run.change(core, 0.8, { Brightness = 0.45 })
	run.change(lamp, 0.8, { Brightness = 0.3 })
	run.exposure(0.8, -0.45)
	-- 品が見えている間も、後ろの歯車の輪は回りつづける
	local began = os.clock()
	local conn = RunService.Heartbeat:Connect(function()
		if folder.Parent then
			local t = 3.05 + (os.clock() - began)
			gearsAt(t)
			press(spring, plate, world, TOP_REST, 3.05 * 120)
		end
	end)
	run.onEnd(function()
		conn:Disconnect()
	end)
	return true
end

-- 9. 部屋へ：歯車が画面を横切り、机の上で1つだけ回っている --------------------------------

local function gearWipe(holder: ScreenGui)
	local image = Art.fx("clock_line")
	if image == nil then
		return
	end
	local n = if Motion.reduced() then 8 else 22
	for i = 1, n do
		local size = math.random(200, 620)
		local y = math.random()
		local g = Instance.new("ImageLabel")
		g.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(-0.3, y)
		g.Size = UDim2.fromOffset(size, size)
		g.BackgroundTransparency = 1
		g.Image = image
		g.ImageRectSize = Vector2.new(512, 512)
		g.ImageRectOffset = Vector2.new(if i % 2 == 0 then 512 else 0, 0)
		g.ImageColor3 = if i % 3 == 0 then CREAM else GOLD
		g.ZIndex = 20
		g.Parent = holder
		local wait = i / n * 0.4
		local seconds = 0.6 + math.random() * 0.3
		task.delay(wait, function()
			FxVfx.tween(
				g,
				seconds,
				{ Position = UDim2.fromScale(1.3, y), Rotation = 300 },
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut
			)
		end)
		task.delay(wait + seconds + 0.1, function()
			g:Destroy()
		end)
	end
end

local function souvenir(st: any, room: CFrame)
	local pc = make(st.folder, "gearS", V(0.3, 0.3, 0.36))
	local began = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if pc.part.Parent == nil then
			conn:Disconnect()
			return
		end
		local t = os.clock() - began
		put(pc, room * CFrame.new(3.7, 0.62, -1.6) * deg(0, t * 150, 0))
	end)
end

function Clockwork.run(p: any, tools: any)
	local st = p.st
	local run = Kit.start(p, tools, "Clockwork")
	Kit.await(MESHES, 3)
	if run.bail() then
		return
	end
	local gears = awaken(p, tools, run)
	if gears == nil then
		run.bail()
		return
	end

	-- 暗い広間へ。歯車がはじける火花の間に、同じ見え方のまま移る
	local world = CFrame.new(CENTER)
	local folder = run.folder
	FxVfx.hitSparks(folder, run.room * CFrame.new(0, 1.6, -2.2), GOLD, 50, 40)
	FxVfx.screenFlash(run.veil.gui, GOLD, 0.35)
	local camera = run.room:ToObjectSpace(FxCamera.current())
	for _, ch in folder:GetChildren() do
		if ch.Name == "Panel" or ch.Name == "Lamp" then
			ch:Destroy()
		end
	end
	FxWorld.apply(DARK)
	st.glow.Color = GOLD
	st.glow.Brightness = 1.4
	st.spot.Brightness = 0
	tools.moveStage(st, world)
	FxCamera.cut(world * camera, 46)
	floorAt(folder, world, V(420, 1, 420))
	for i = 0, 4 do -- 正門の階段
		local step = part(folder, {
			Name = "Step",
			Size = V(12 + i * 1.6, 1 - i * 0.2, 1.4),
			CFrame = world * CFrame.new(0, -0.6, -10.6 - i * 1.3),
			Color = Color3.fromRGB(96, 70, 40),
			Material = Enum.Material.WoodPlanks,
		})
		task.delay((1.2 + i * 0.08) / run.speed(), function() -- 床からせり上がる
			if step.Parent then
				run.change(step, 0.3, { CFrame = step.CFrame + V(0, (1 - i * 0.2) / 2 + 0.58, 0) })
			end
		end)
	end
	key(folder, world * V(-22, 34, -44), world * V(0, 10, 0), CREAM, 2.4, 80)
	key(folder, world * V(30, 22, -36), world * V(4, 10, 0), AMBER, 1.2, 80)
	lampAt(folder, world * CFrame.new(0, 5, -14), GOLD, 24, 0.5)
	FxVfx.ambient(folder, world * CFrame.new(0, 8, -12), GOLD)
	local c = castle(p, run, world)
	c.pose(0, 0, 0)
	if not transform(p, tools, run, world, c, gears) then
		run.bail()
		return
	end
	if not gates(p, run, world, c) or not wind(p, tools, run, world) then
		run.bail()
		return
	end
	if not release(p, tools, run, world, c) then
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
	local room = run.room
	run.home(function()
		gearWipe(run.veil.gui)
		p.sfx("fx_clock_wind")
	end)
	if p.ctx.alive() then
		souvenir(st, room)
	end
end

return Clockwork
