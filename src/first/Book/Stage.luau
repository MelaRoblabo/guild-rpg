--!strict
-- 読み込み画面「写本」の舞台：洋館の机・古い本・飛び出す紙の世界・組み紐の縁飾り・光。
--   全部パーツで組む（画像・メッシュを読み込まない）。地図から遠く離れた、囲いの中に置く。
--   Stage.build が作り、Stage の update が「今の時点の姿」を決める。前の状態に頼らず、渡された値だけで決まる。

local Paper = require("./Paper")
local Plan = require("../BookPlan")

local Stage = {}

type Sheet = Paper.Sheet
type Piece = { sheet: Sheet, base: CFrame, at: number, dur: number, from: number, last: number }
type Bit = { part: Part, at: number, lit: boolean }
type Lamp = { light: PointLight, base: number, at: number }

local rgb = Color3.fromRGB
local NEON, METAL = Enum.Material.Neon, Enum.Material.Metal
local V3, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local rad = math.rad

-- 色
local PAGE = rgb(178, 150, 106)
local PAGE_EDGE = rgb(124, 98, 62)
local LEATHER = rgb(72, 26, 20)
local GOLD = rgb(236, 190, 104)
local GOLD_LIT = rgb(196, 98, 18)
local INK = rgb(92, 58, 32)
local WOOD = rgb(58, 36, 22)

-- 本の大きさ
local HX, HZ = 20, 13 -- 1ページの幅・奥行きの半分
local PIVOT = 2.05 -- 開くときの軸の高さ
local BASE = 1.35 -- 紙の世界の付け根の高さ
local HIDE = CF(0, -400, 0)
local KNOT_X, KNOT_Z = 18.4, 11.5 -- 縁飾りの道

-- 紙のギルドの真ん中（終わりにカメラが飛び込む先）
Stage.GUILD = V3(-9.5, 4.2, 2)
local SHADOW_MIN = 0.8 -- これより小さい面のパーツは影を落とさない（画面の動きの値）

local function pageHeight(x: number): number
	-- のどで低く、すぐ盛り上がって、外へなだらかに下がる
	local a = math.abs(x)
	if a < 4 then
		return 0.95 + 1.05 * math.sin(a / 4 * math.pi / 2)
	end
	return 2.0 - 0.45 * ((a - 4) / 16)
end

local function lamp(parent: Instance, at: Vector3, color: Color3, range: number, shadows: boolean): (PointLight, Part)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = V3(0.2, 0.2, 0.2)
	p.Position = at
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Shadows = shadows
	l.Brightness = 0
	l.Parent = p
	p.Parent = parent
	return l, p
end

-- 紙の絵 --------------------------------------------------------------------

local function mountain(s: Sheet, x: number, w: number, h: number, z: number, col: Color3, snow: Color3?)
	Paper.poly(s, {
		x - w,
		-1,
		x - w * 0.62,
		h * 0.34,
		x - w * 0.45,
		h * 0.4,
		x - w * 0.16,
		h * 0.86,
		x,
		h,
		x + w * 0.2,
		h * 0.74,
		x + w * 0.34,
		h * 0.7,
		x + w * 0.66,
		h * 0.28,
		x + w,
		-1,
	}, z, 0.16, col)
	if snow then
		Paper.poly(s, {
			x - w * 0.16,
			h * 0.86,
			x,
			h,
			x + w * 0.2,
			h * 0.74,
			x + w * 0.1,
			h * 0.68,
			x + w * 0.03,
			h * 0.77,
			x - w * 0.07,
			h * 0.66,
			x - w * 0.13,
			h * 0.75,
			x - w * 0.24,
			h * 0.71,
		}, z + 0.14, 0.12, snow)
	end
end

local function pine(s: Sheet, x: number, h: number, z: number, col: Color3)
	Paper.rect(s, x - h * 0.035, -0.6, h * 0.07, 0.6 + h * 0.25, z - 0.05, 0.1, rgb(84, 58, 38))
	for i = 0, 2 do
		local y = h * (0.16 + i * 0.24)
		local w = h * (0.27 - i * 0.065)
		Paper.poly(
			s,
			{ x - w, y, x + w, y, x, y + h * 0.38 },
			z + i * 0.07,
			0.12,
			col:Lerp(rgb(190, 205, 140), i * 0.1)
		)
	end
end

local function window(s: Sheet, x: number, y: number, w: number, h: number, z: number, col: Color3)
	Paper.rect(s, x - w / 2, y, w, h, z, 0.06, col, NEON)
	Paper.poly(s, { x - w / 2, y + h, x + w / 2, y + h, x, y + h + w * 0.7 }, z, 0.06, col, NEON)
end

local function tower(
	s: Sheet,
	x: number,
	w: number,
	h: number,
	z: number,
	wall: Color3,
	roof: Color3,
	roofH: number,
	lit: Color3?
)
	Paper.rect(s, x - w / 2, -0.8, w, h + 0.8, z, 0.2, wall)
	Paper.rect(s, x - w * 0.62, h - w * 0.32, w * 1.24, w * 0.36, z + 0.08, 0.26, wall:Lerp(rgb(255, 240, 205), 0.18))
	Paper.poly(
		s,
		{ x - w * 0.74, h, x + w * 0.74, h, x + w * 0.16, h + roofH * 0.5, x, h + roofH, x - w * 0.16, h + roofH * 0.5 },
		z + 0.12,
		0.2,
		roof
	)
	Paper.rect(s, x - 0.03, h + roofH - 0.1, 0.06, w * 0.7, z + 0.1, 0.06, GOLD, METAL)
	if lit then
		window(s, x, h * 0.66, w * 0.26, w * 0.4, z + 0.13, lit)
	end
end

local function house(s: Sheet, x: number, w: number, h: number, z: number, wall: Color3, roof: Color3, lit: Color3)
	Paper.rect(s, x - w / 2, -0.8, w, h + 0.8, z, 0.18, wall)
	Paper.poly(
		s,
		{ x - w * 0.62, h - 0.08, x + w * 0.62, h - 0.08, x + w * 0.4, h + w * 0.56, x - w * 0.4, h + w * 0.56 },
		z + 0.12,
		0.18,
		roof
	)
	Paper.rect(s, x + w * 0.16, h + w * 0.3, w * 0.13, w * 0.5, z - 0.02, 0.16, rgb(128, 96, 74))
	-- 木組み
	Paper.rect(s, x - w / 2, h * 0.52, w, 0.09, z + 0.11, 0.06, rgb(92, 58, 38))
	for _, k in { -0.47, 0, 0.47 } do
		Paper.rect(s, x + w * k - 0.05, 0, 0.1, h, z + 0.11, 0.06, rgb(92, 58, 38))
	end
	Paper.rect(s, x - w * 0.34, h * 0.16, w * 0.2, h * 0.28, z + 0.12, 0.06, lit, NEON)
	Paper.rect(s, x + w * 0.14, h * 0.16, w * 0.2, h * 0.28, z + 0.12, 0.06, lit, NEON)
end

local function battlement(s: Sheet, x: number, w: number, h: number, z: number, col: Color3)
	Paper.rect(s, x, -0.8, w, h + 0.8, z, 0.2, col)
	local n = math.max(2, math.floor(w / 0.8))
	local step = w / n
	for i = 0, n - 1 do
		Paper.rect(s, x + step * i, h, step * 0.55, 0.42, z, 0.2, col)
	end
end

-- 組み立てる ----------------------------------------------------------------

function Stage.build(origin: CFrame, seed: number): any
	local rng = Random.new(seed)
	local folder = Instance.new("Folder")
	folder.Name = "LoadingBook"
	local room = Instance.new("Folder")
	room.Name = "Room"
	room.Parent = folder
	local world = Instance.new("Model")
	world.Name = "World"
	world.Parent = folder

	local lamps: { [string]: Lamp } = {}
	local function addLamp(
		name: string,
		at: Vector3,
		color: Color3,
		range: number,
		base: number,
		when: number,
		shadows: boolean?
	)
		local l, p = lamp(room, (origin * CF(at)).Position, color, range, shadows == true)
		lamps[name] = { light = l, base = base, at = when }
		return p
	end

	-- 部屋 ------------------------------------------------------------------
	local rm = Paper.sheet(room)
	-- 囲い（外の空・日の光を入れない）
	for _, b in
		{
			{ V3(260, 4, 260), V3(0, -60, 0) },
			{ V3(260, 4, 260), V3(0, 110, 0) },
			{ V3(260, 180, 4), V3(0, 25, -74) },
			{ V3(260, 180, 4), V3(0, 25, 110) },
			{ V3(4, 180, 260), V3(-110, 25, 0) },
			{ V3(4, 180, 260), V3(110, 25, 0) },
		}
	do
		Paper.block(rm, b[1], CF(b[2]), rgb(20, 13, 10))
	end
	-- 机
	for i = -5, 5 do
		local c = WOOD:Lerp(rgb(86, 54, 32), rng:NextNumber(0, 0.5))
		Paper.block(rm, V3(150, 2, 9.85), CF(rng:NextNumber(-3, 3), -1.45, i * 9.9 - 4), c, Enum.Material.Wood)
	end
	-- 奥の本棚
	for row = 0, 4 do
		local y = -14 + row * 15
		Paper.block(rm, V3(150, 1.2, 9), CF(0, y, -66), rgb(46, 27, 17), Enum.Material.Wood)
		local x = -70
		while x < 70 do
			if x > -46 and x < -16 then
				x = -16 -- 窓の所はあける
			end
			local w = rng:NextNumber(1.3, 3.4)
			local h = rng:NextNumber(8, 12.5)
			local hue = ({ rgb(104, 38, 28), rgb(58, 66, 44), rgb(44, 54, 78), rgb(122, 84, 42), rgb(76, 50, 36) })[rng:NextInteger(
				1,
				5
			)]
			local tilt = if rng:NextNumber() < 0.12 then rad(7) else 0
			Paper.block(rm, V3(w, h, 6), CF(x + w / 2, y + 0.6 + h / 2, -66) * ANG(0, 0, tilt), hue)
			if rng:NextNumber() < 0.45 then
				Paper.block(
					rm,
					V3(w + 0.04, 0.35, 0.2),
					CF(x + w / 2, y + 0.6 + h * 0.78, -62.95) * ANG(0, 0, tilt),
					GOLD,
					METAL
				)
			end
			x += w + (if rng:NextNumber() < 0.1 then 3 else 0.08)
		end
	end
	-- ひし形の格子の窓（夜は月明かり、終わりに朝日が差す）
	local panes: { Part } = {}
	local win = CF(-31, 22, -62)
	table.insert(panes, Paper.block(rm, V3(24, 38, 0.6), win, rgb(40, 52, 84), NEON))
	for i = -7, 7 do
		for _, a in { 34, -34 } do
			-- 窓の枠の中だけに渡す（はみ出すと、となりの本棚に重なる）
			local sx, cy = -math.sin(rad(a)), math.cos(rad(a))
			local x0 = i * 6.4
			local lo, hi = -19 / cy, 19 / cy
			local u1, u2 = (-12.5 - x0) / sx, (12.5 - x0) / sx
			lo, hi = math.max(lo, math.min(u1, u2)), math.min(hi, math.max(u1, u2))
			if hi - lo > 0.5 then
				local mid = (lo + hi) / 2
				local at = CF(x0 + sx * mid, cy * mid, 0.6) * ANG(0, 0, rad(a))
				Paper.block(rm, V3(0.45, hi - lo, 0.4), win * at, rgb(26, 17, 12))
			end
		end
	end
	for _, e in
		{
			{ V3(9, 90, 3), V3(-16, 0, 1.6) },
			{ V3(9, 90, 3), V3(16, 0, 1.6) },
			{ V3(90, 40, 3), V3(0, 39, 1.4) },
			{ V3(90, 40, 3), V3(0, -39, 1.4) },
		}
	do
		Paper.block(rm, e[1], win * CF(e[2]), rgb(52, 31, 20), Enum.Material.Wood)
	end

	-- ろうそく
	local flames: { { part: Part, home: CFrame, y: number, seed: number } } = {}
	local function candle(x: number, z: number, h: number, r: number)
		Paper.block(rm, V3(0.5, r * 3.6, r * 3.6), CF(x, -0.2, z) * ANG(0, 0, rad(90)), rgb(150, 108, 52), METAL).Shape =
			Enum.PartType.Cylinder
		Paper.block(rm, V3(h, r * 2, r * 2), CF(x, h / 2, z) * ANG(0, 0, rad(90)), rgb(222, 200, 160)).Shape =
			Enum.PartType.Cylinder
		for _ = 1, 4 do -- 垂れたろう
			local a = rng:NextNumber(0, math.pi * 2)
			local dl = rng:NextNumber(0.2, 0.55) * h
			Paper.block(
				rm,
				V3(dl, 0.42, 0.42),
				CF(x + math.cos(a) * r * 0.95, h - dl / 2, z + math.sin(a) * r * 0.95) * ANG(0, 0, rad(90)),
				rgb(228, 208, 170)
			).Shape =
				Enum.PartType.Cylinder
		end
		-- 炎：小さくなる玉を重ねたしずくの形
		for q, b in { { 0.62, 0.5 }, { 0.78, 0.86 }, { 0.64, 1.28 }, { 0.44, 1.66 }, { 0.24, 1.94 } } do
			local col = rgb(255, 196, 104):Lerp(rgb(232, 140, 48), (q - 1) / 4)
			local f = Paper.block(rm, V3(b[1], b[1], b[1]), CF(x, h + b[2], z), col, NEON)
			f.Shape = Enum.PartType.Ball
			table.insert(flames, { part = f, home = origin * CF(x, h, z), y = b[2], seed = x * 1.7 + z })
		end
	end
	candle(-28, -6, 10, 1.3)
	candle(-31.5, -1.5, 6, 1.1)
	candle(29, -10, 8, 1.3)
	addLamp("candleL", V3(-27, 14, -3), rgb(255, 200, 146), 60, 1.5, -1, true)
	addLamp("candleR", V3(28, 12, -7), rgb(255, 194, 138), 46, 0.8, -1)
	-- 机の上のお宝（金貨の山）
	for _ = 1, 34 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, 1) ^ 0.7 * 5.2
		local lift = math.max(0, 1.5 - d * 0.4) * rng:NextNumber(0, 1)
		Paper.block(
			rm,
			V3(0.24, 1.7, 1.7),
			CF(27.5 + math.cos(a) * d * 0.8, -0.3 + lift, 9 + math.sin(a) * d * 0.7)
				* ANG(rng:NextNumber(-0.3, 0.3), 0, rad(90) + rng:NextNumber(-0.3, 0.3)),
			rgb(232, 178, 72),
			METAL
		).Shape =
			Enum.PartType.Cylinder
	end
	Paper.place(rm, origin)

	-- 本 --------------------------------------------------------------------
	local right, left = Paper.sheet(folder), Paper.sheet(folder)
	for _, side in { { right, 1 }, { left, -1 } } do
		local s, k = side[1] :: Sheet, side[2] :: number
		Paper.block(
			s,
			V3(HX + 1.2, 0.36, HZ * 2 + 1.6),
			CF(k * (HX + 1.2) / 2, -0.2, 0),
			LEATHER,
			Enum.Material.Leather
		)
		for i = 1, 3 do -- 紙の束（小口の線）
			Paper.block(
				s,
				V3(HX - 0.15 * i, 0.32, HZ * 2 - 0.12 * i),
				CF(k * (HX - 0.15 * i) / 2, 0.16 + (i - 1) * 0.34, 0),
				if i % 2 == 0 then PAGE_EDGE else PAGE_EDGE:Lerp(PAGE, 0.5)
			)
		end
		-- ページの面：のどで沈み、ふくらむ曲面を細い板でつなぐ
		local xs = { 0, 0.6, 1.3, 2.1, 3, 4, 6.5, 10, 14, 17, HX - 0.5 }
		for i = 1, #xs - 1 do
			local a, b = xs[i], xs[i + 1]
			local ya, yb = pageHeight(a), pageHeight(b)
			local len = math.sqrt((b - a) ^ 2 + (yb - ya) ^ 2)
			local tilt = math.atan2(yb - ya, b - a)
			Paper.block(
				s,
				V3(len + 0.03, 0.7, HZ * 2 - 0.5),
				CF(k * (a + b) / 2, (ya + yb) / 2, 0) * ANG(0, 0, k * tilt) * CF(0, -0.35, 0),
				PAGE:Lerp(rgb(150, 112, 70), math.max(0, 1 - a / 2.6) * 0.55)
			)
		end
	end
	Paper.block(right, V3(1.4, 0.36, HZ * 2 + 1.6), CF(0, -0.24, 0), LEATHER, Enum.Material.Leather)

	-- 表紙の飾り（左の板の外側。閉じているときに上になる）
	local OUT = -0.42
	local cx = -(HX + 1.2) / 2 - 0.2
	local function trim(w: number, h: number, x: number, z: number)
		Paper.block(left, V3(w, 0.1, h), CF(cx + x, OUT, z), GOLD, METAL)
	end
	for _, f in { { 9.3, 12.6, 0.28 }, { 8.7, 12, 0.12 } } do
		local a, b, w = f[1], f[2], f[3]
		trim(a * 2, w, 0, -b)
		trim(a * 2, w, 0, b)
		trim(w, b * 2, -a, 0)
		trim(w, b * 2, a, 0)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local d =
				Paper.block(left, V3(0.2, 2.6, 2.6), CF(cx + x * 9, OUT, z * 12.3) * ANG(0, 0, rad(90)), GOLD, METAL)
			d.Shape = Enum.PartType.Cylinder
			local g = Paper.block(
				left,
				V3(0.3, 1.1, 1.1),
				CF(cx + x * 9, OUT, z * 12.3) * ANG(0, 0, rad(90)),
				rgb(190, 30, 34),
				Enum.Material.SmoothPlastic
			)
			g.Shape = Enum.PartType.Cylinder
		end
	end
	-- 真ん中の紋：1本のひもが自分をくぐる結び目（上と下を高さで編む）
	local function knotPoint(a: number, size: number): Vector3
		local r = 1 + 0.5 * math.cos(3 * a)
		return V3(r * math.cos(2 * a) * size, math.sin(3 * a) * 0.16, r * math.sin(2 * a) * size)
	end
	local KN = 66
	for i = 1, KN do
		local a, b = knotPoint((i - 1) / KN * math.pi * 2, 2.5), knotPoint(i / KN * math.pi * 2, 2.5)
		local at = V3(cx, OUT - 0.1, 0.2)
		Paper.block(left, V3(0.42, 0.2, (b - a).Magnitude + 0.12), CFrame.lookAt(at + (a + b) / 2, at + b), GOLD, METAL)
	end
	local ringSeg = 40
	for i = 1, ringSeg do
		local a = i / ringSeg * math.pi * 2
		Paper.block(
			left,
			V3(0.16, 0.1, 4.5 * 2 * math.pi / ringSeg + 0.05),
			CF(cx, OUT, 0.2) * ANG(0, a, 0) * CF(4.5, 0, 0),
			GOLD,
			METAL
		)
	end
	-- 題名（表紙）
	local titles: { TextLabel } = {}
	local grads: { UIGradient } = {}
	for i, line in { "Send Heroes", "for Loot" } do
		local face = Paper.block(
			left,
			V3(16.4, 4, 0.05),
			CFrame.fromMatrix(V3(cx, OUT - 0.02, if i == 1 then -7.9 else 8.2), V3(1, 0, 0), V3(0, 0, -1), V3(0, 1, 0)),
			LEATHER
		)
		face.Transparency = 0.98
		local sg = Instance.new("SurfaceGui")
		sg.AutoLocalize = false -- ゲーム名は訳さない（D-438）
		sg.Face = Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 25 -- 文字は 100 画素までなので、粗くして大きく見せる
		sg.LightInfluence = 0.25
		sg.Brightness = 1.6
		sg.Parent = face
		local tl = Instance.new("TextLabel")
		tl.AutoLocalize = false
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 1
		tl.FontFace = Font.fromName("Merriweather", Enum.FontWeight.Heavy)
		tl.Text = line
		tl.TextScaled = true
		tl.TextColor3 = Color3.new(1, 1, 1)
		tl.Parent = sg
		local g = Instance.new("UIGradient")
		g.Rotation = 18
		g.Parent = tl
		table.insert(titles, tl)
		table.insert(grads, g)
	end
	Paper.place(right, origin)

	-- めくれるページ（表紙のあとを追って次々に）
	local leaves: { { sheet: Sheet, delay: number } } = {}
	local LEAF_N, LEAF_W = 7, (HX - 0.7) / 7
	for i = 1, 7 do
		local s = Paper.sheet(folder)
		for _ = 1, LEAF_N do
			Paper.block(s, V3(LEAF_W + 0.05, 0.05, HZ * 2 - 0.6), CF(), PAGE:Lerp(rgb(255, 244, 214), 0.25))
		end
		table.insert(leaves, { sheet = s, delay = i * 0.075 })
	end

	-- 組み紐の縁飾り（読み込みに合わせて、奥の真ん中から左右へ金に染まり、手前の真ん中で閉じる）
	local bits: { Bit } = {}
	local knot = Instance.new("Folder")
	knot.Name = "Knot"
	knot.Parent = folder
	local ks = Paper.sheet(knot)
	local R = 2.6
	local L = Plan.borderLength(KNOT_X, KNOT_Z, R)
	local HALFS = 34
	local SUB = 4
	local AMP = 0.62
	local function knotAt(strand: number, u: number, k: number): (Vector3, boolean)
		local off, under = Plan.braid(strand, u)
		local x, z, nx, nz = Plan.border(u / HALFS * L, KNOT_X, KNOT_Z, R)
		local px = x + nx * off * AMP
		return V3(px * k, pageHeight(px) + 0.05, z + nz * off * AMP), under
	end
	for _, k in { 1, -1 } do
		for strand = 1, 2 do
			for i = 0, HALFS * SUB - 1 do
				local ua, ub = i / SUB, (i + 1) / SUB
				local _, under = knotAt(strand, (ua + ub) / 2, k)
				if not under then
					local a, b = knotAt(strand, ua, k), knotAt(strand, ub, k)
					local p = Paper.block(ks, V3(0.3, 0.1, (b - a).Magnitude + 0.1), CFrame.lookAt((a + b) / 2, b), INK)
					p.CastShadow = false
					table.insert(bits, { part = p, at = (i + 0.5) / (HALFS * SUB), lit = false })
				end
			end
		end
	end
	Paper.place(ks, origin)
	-- 縁を走る光の粒（左右に1つずつ）
	local sparks: { { part: Part, light: PointLight, k: number } } = {}
	for _, k in { 1, -1 } do
		local l, p = lamp(folder, origin.Position, rgb(255, 196, 96), 15, false)
		p.Shape = Enum.PartType.Ball
		p.Size = V3(0.7, 0.7, 0.7)
		p.Material = NEON
		p.Color = rgb(255, 232, 170)
		table.insert(sparks, { part = p, light = l, k = k })
	end

	-- 紙の世界 ----------------------------------------------------------------
	local pieces: { Piece } = {}
	local function piece(x: number, z: number, at: number, dur: number, from: number, yaw: number?): Sheet
		local s = Paper.sheet(world)
		table.insert(pieces, {
			sheet = s,
			base = origin * CF(x, BASE, z) * ANG(0, rad(yaw or 0), 0),
			at = at,
			dur = dur,
			from = rad(from),
			last = -1,
		})
		return s
	end

	-- 夜空の幕（重なる弧）と星
	local sky: { { parts: { BasePart }, night: Color3, dawn: Color3 } } = {}
	local stars: { Part } = {}
	for i, c in
		{
			{ 19, rgb(20, 30, 64), rgb(198, 104, 74) },
			{ 16.4, rgb(28, 44, 88), rgb(226, 142, 84) },
			{ 13.6, rgb(42, 64, 116), rgb(246, 184, 108) },
		}
	do
		local s = piece(0, -12.4 + i * 0.35, (i - 1) * 0.03, 0.16, 88)
		local r = c[1] :: number
		local pts = { -r, -0.6 }
		for a = 0, 48 do -- ふちを雲の形に波打たせる（小さな弧をつなぐ）
			local th = math.pi - a / 48 * math.pi
			local rr = r + 0.75 * math.abs(math.sin(a / 48 * math.pi * (7 + i)))
			table.insert(pts, rr * math.cos(th))
			table.insert(pts, rr * math.sin(th) * 0.92)
		end
		table.insert(pts, r)
		table.insert(pts, -0.6)
		Paper.poly(s, pts, 0, 0.16, c[2] :: Color3)
		table.insert(sky, { parts = table.clone(s.parts), night = c[2] :: Color3, dawn = c[3] :: Color3 })
		-- 星は、それぞれの幕の見えている所に散らす
		for _ = 1, 26 do
			local th = rng:NextNumber(0.12, math.pi - 0.12)
			local d = if i == 3 then rng:NextNumber(6, 13) else rng:NextNumber(r - 2.1, r - 0.3)
			local size = rng:NextNumber(0.1, 0.24)
			local p = Paper.rect(s, 0, 0, size, size, 0.12, 0.05, rgb(255, 236, 196), NEON)
			local rel = CF(d * math.cos(th), d * math.sin(th) * 0.92, 0.12) * ANG(0, 0, rad(45))
			s.rels[#s.rels] = rel
			table.insert(stars, p)
		end
	end

	-- 月と太陽の輪（中世の回し絵。読み込みが進むほど夜が明ける）
	local wheel = Paper.sheet(world)
	for i = 1, 60 do
		local a = i / 60 * math.pi * 2
		Paper.block(wheel, V3(0.12, 11.4 * 2 * math.pi / 60 + 0.03, 0.08), ANG(0, 0, a) * CF(11.4, 0, 0), GOLD, METAL)
		if i % 5 == 0 then
			Paper.block(wheel, V3(0.7, 0.1, 0.08), ANG(0, 0, a) * CF(11, 0, 0), GOLD, METAL)
		end
	end
	Paper.disc(wheel, 9.3, 0, 1.75, 0.05, 0.12, rgb(168, 184, 214), NEON)
	Paper.disc(wheel, 9.9, 0.55, 1.45, 0.14, 0.1, rgb(42, 64, 116)) -- 月の欠け
	local moonShade = wheel.parts[#wheel.parts]
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local w = if i % 2 == 0 then 1.25 else 0.7
		local c, d = math.cos(a), math.sin(a)
		Paper.poly(wheel, {
			-9.3 + c * 1.9 - d * 0.34,
			d * 1.9 + c * 0.34,
			-9.3 + c * 1.9 + d * 0.34,
			d * 1.9 - c * 0.34,
			-9.3 + c * (1.9 + w),
			d * (1.9 + w),
		}, 0.05, 0.1, rgb(214, 116, 30), NEON)
	end
	Paper.disc(wheel, -9.3, 0, 1.8, 0.05, 0.12, rgb(240, 158, 62), NEON)

	-- 山なみ（奥ほど淡い）
	local m1 = piece(0, -9.5, 0.05, 0.13, 88)
	for _, m in { { -15, 5, 6.4 }, { -8.6, 5, 8.6 }, { -1.5, 5, 7.2 }, { 5.6, 5.4, 9.6 }, { 13.6, 5.4, 7.6 } } do
		mountain(m1, m[1], m[2], m[3], 0, rgb(84, 104, 146), rgb(206, 216, 232))
	end
	local m2 = piece(0, -8.3, 0.09, 0.13, 88)
	for _, m in { { -17, 3.6, 4 }, { -11.5, 4.4, 5.4 }, { -4.4, 4.2, 4.6 }, { 2.4, 4.2, 5.2 }, { 16, 3.8, 5 } } do
		mountain(m2, m[1], m[2], m[3], 0, rgb(56, 74, 110))
	end

	-- 城（岩山の上。旅の終わり）
	local crag = piece(9.5, -7.1, 0.5, 0.12, 88)
	Paper.poly(
		crag,
		{ -7, -1, -5.6, 1, -4.4, 1.5, -3.6, 3.1, 3.4, 3.4, 4.3, 1.9, 5.6, 1.4, 6.8, -1 },
		0,
		0.2,
		rgb(70, 62, 74)
	)
	local castle = piece(9.5, -6.6, 0.54, 0.13, 88)
	local STONE, DARK = rgb(188, 168, 140), rgb(142, 124, 112)
	local SPIRE = rgb(96, 40, 58)
	local WARM = rgb(232, 132, 40)
	tower(castle, 0, 2.3, 10.2, -0.5, DARK, SPIRE, 4.2, WARM)
	tower(castle, -2.6, 1.5, 7.8, -0.35, DARK, SPIRE, 3, WARM)
	tower(castle, 2.7, 1.6, 8.6, -0.35, DARK, SPIRE, 3.2, WARM)
	battlement(castle, -3.6, 7.2, 5.4, -0.15, STONE)
	tower(castle, -4, 1.5, 6.2, 0.05, STONE, SPIRE, 2.4, WARM)
	tower(castle, 4, 1.5, 6.2, 0.05, STONE, SPIRE, 2.4, WARM)
	for _, x in { -2, 0, 2 } do
		window(castle, x, 4, 0.36, 0.5, 0.02, WARM)
	end
	local gate = piece(9.5, -5.7, 0.58, 0.12, 88)
	battlement(gate, -3.2, 6.4, 2.9, 0, STONE:Lerp(rgb(120, 96, 80), 0.25))
	window(gate, 0, -0.4, 1.5, 1.4, 0.13, rgb(255, 150, 54))
	for i = -1, 1 do
		Paper.rect(gate, i * 0.4 - 0.04, -0.4, 0.08, 2.3, 0.18, 0.05, rgb(52, 32, 24))
	end

	-- 魔法使いの塔
	local wiz = piece(-15, -6.6, 0.4, 0.12, 88, 8)
	Paper.poly(wiz, { -3, -1, -1.6, 0.9, 1.7, 1.1, 3, -1 }, -0.1, 0.18, rgb(58, 70, 78))
	Paper.poly(wiz, { -0.9, 0, 0.9, 0, 0.62, 7.4, -0.62, 7.4 }, 0, 0.2, rgb(126, 128, 146))
	tower(wiz, 0, 1.7, 8.2, 0.05, rgb(140, 142, 160), rgb(52, 74, 122), 4.4, rgb(120, 216, 255))
	window(wiz, 0, 3, 0.34, 0.5, 0.13, rgb(120, 216, 255))

	-- 森（奥・中・手前）
	local GREEN = { rgb(30, 66, 62), rgb(42, 88, 68), rgb(72, 112, 66) }
	for i, f in { { -5.6, 0.2 }, { -4.2, 0.24 }, { -2.8, 0.28 } } do
		local s = piece(-2.8, f[1], f[2], 0.11, 88)
		for j = 0, 6 do
			local h = rng:NextNumber(3.4, 5) - i * 0.35
			pine(s, -6 + j * 1.75 + (i % 2) * 0.8, h, rng:NextNumber(-0.1, 0.1), GREEN[i])
		end
	end

	-- 魔物のほら穴（紫に光る口と目）
	local cave = piece(12.8, 0.6, 0.44, 0.12, 88, -10)
	Paper.poly(
		cave,
		{ -3.6, -1, -3.1, 1.5, -2, 2.9, -1.2, 3, -0.4, 4.1, 0.9, 3.6, 1.6, 3.7, 2.7, 2.1, 3.5, -1 },
		0,
		0.22,
		rgb(88, 74, 84)
	)
	Paper.poly(
		cave,
		{ -1.7, -0.6, -1.5, 1.4, -0.7, 2.3, 0.6, 2.3, 1.4, 1.4, 1.6, -0.6 },
		0.12,
		0.06,
		rgb(112, 52, 190),
		NEON
	)
	Paper.poly(
		cave,
		{ -1.35, -0.6, -1.15, 1.2, -0.5, 1.95, 0.4, 1.95, 1.05, 1.2, 1.25, -0.6 },
		0.17,
		0.06,
		rgb(24, 14, 34)
	)
	for _, x in { -0.42, 0.32 } do
		Paper.poly(
			cave,
			{ x - 0.2, 1.2, x + 0.2, 1.05, x + 0.1, 0.92, x - 0.12, 0.98 },
			0.23,
			0.05,
			rgb(255, 92, 60),
			NEON
		)
	end
	for i, x in { -1.1, -0.4, 0.3, 0.95 } do -- 牙
		Paper.poly(
			cave,
			{ x - 0.2, 2.02 - math.abs(i - 2.5) * 0.24, x + 0.2, 2.02 - math.abs(i - 2.5) * 0.24, x, 1.35 },
			0.24,
			0.05,
			rgb(196, 182, 160)
		)
	end

	-- ギルドの街（旅の始まり。本物のジオラマと同じ赤い屋根）
	local LIT = rgb(232, 140, 44)
	local RED = rgb(166, 52, 38)
	local wallS = piece(-9.5, 0.4, 0.12, 0.12, 88)
	house(wallS, -2.7, 1.9, 1.8, 0, rgb(206, 176, 128), RED:Lerp(rgb(90, 30, 28), 0.3), LIT)
	house(wallS, 2.8, 1.9, 2, 0, rgb(206, 176, 128), RED:Lerp(rgb(90, 30, 28), 0.3), LIT)
	tower(wallS, 0.9, 1.5, 5, 0.1, rgb(218, 190, 142), RED, 2.6, LIT)
	local hall = piece(-9.5, 1.7, 0.15, 0.12, 88)
	house(hall, -0.4, 3.2, 2.5, 0, rgb(226, 198, 150), RED, LIT)
	Paper.poly(hall, { -1.4, 3.1, 0.6, 3.1, -0.4, 4.9 }, 0.24, 0.12, rgb(190, 66, 46))
	window(hall, -0.4, 3.25, 0.4, 0.4, 0.33, LIT)
	window(hall, -0.4, 0, 0.7, 0.9, 0.17, rgb(255, 150, 60))
	local front = piece(-9.5, 3.2, 0.18, 0.12, 88)
	battlement(front, -3.7, 2.5, 0.85, 0, rgb(170, 146, 114))
	battlement(front, 1.2, 2.5, 0.85, 0, rgb(170, 146, 114))
	tower(front, -1.1, 0.62, 1.5, 0.08, rgb(182, 156, 120), RED, 0.9)
	tower(front, 1.1, 0.62, 1.5, 0.08, rgb(182, 156, 120), RED, 0.9)
	tower(front, -3.7, 0.7, 1.4, 0.08, rgb(182, 156, 120), RED, 1)
	tower(front, 3.7, 0.7, 1.4, 0.08, rgb(182, 156, 120), RED, 1)

	-- 手前の丘と木（ページに落ちる影がよく見えるので、小さくても影を残す）
	local keepShadow: { [BasePart]: boolean } = {}
	for i, h in { { -15.4, 5.4, 0.22, 1 }, { 13.8, 6, 0.3, -1 }, { 3.4, 7.6, 0.26, 1 } } do
		local s = piece(h[1], h[2], h[3], 0.11, 88)
		Paper.poly(
			s,
			{ -4, -1, -2.8, 0.2, -1, 0.85, 1, 0.8, 2.8, 0.15, 4, -1 },
			0,
			0.2,
			rgb(110, 118, 62):Lerp(rgb(150, 120, 60), i * 0.12)
		)
		for j, x in { -1.7, -0.2, 1.4 } do
			pine(
				s,
				x * h[4],
				2.3 + (j % 2) * 0.7 - (if i == 3 then 0.9 else 0),
				0.16,
				GREEN[3]:Lerp(GREEN[2], j * 0.25)
			)
		end
		for _, p in s.parts do
			keepShadow[p] = true
		end
	end

	-- つり下がる雲
	local clouds: { { sheet: Sheet, x: number, y: number, z: number, at: number, seed: number } } = {}
	for i, c in { { -9, 14.2, -7.4, 0.3, 1 }, { 3.2, 16, -9, 0.36, 0.8 }, { 15.5, 12.8, -4, 0.42, 0.9 } } do
		local s = Paper.sheet(world)
		local k = c[5]
		for _, d in { { -1.7, 0, 0.8 }, { -0.5, 0.45, 1.15 }, { 0.9, 0.25, 0.95 }, { 1.9, -0.1, 0.6 } } do
			Paper.disc(s, d[1] * k, d[2] * k, d[3] * k, d[1] * 0.03, 0.14, rgb(214, 208, 210))
		end
		Paper.rect(s, -0.02, 1 * k, 0.04, 30, -0.05, 0.04, rgb(150, 126, 90))
		table.insert(clouds, { sheet = s, x = c[1], y = c[2], z = c[3], at = c[4], seed = i * 2.1 })
	end

	-- 金の道（ギルド → 城）
	local ROAD = {
		V3(-8.2, 0, 4.6),
		V3(-3.5, 0, 6.4),
		V3(2.2, 0, 4.4),
		V3(6.8, 0, 3.6),
		V3(7.4, 0, 0.4),
		V3(6, 0, -2.4),
		V3(9.3, 0, -4.6),
	}
	local function roadAt(u: number): Vector3
		-- なめらかにつなぐ（Catmull-Rom）
		local n = #ROAD - 1
		local f = math.clamp(u, 0, 0.9999) * n
		local i = math.floor(f)
		local t = f - i
		local p0, p1 = ROAD[math.max(1, i)], ROAD[i + 1]
		local p2, p3 = ROAD[math.min(#ROAD, i + 2)], ROAD[math.min(#ROAD, i + 3)]
		local p = 0.5
			* (
				(2 * p1)
				+ (p2 - p0) * t
				+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
				+ (3 * p1 - p0 - 3 * p2 + p3) * t * t * t
			)
		return V3(p.X, pageHeight(p.X), p.Z)
	end
	local road: { Bit } = {}
	local rs = Paper.sheet(knot)
	local RN = 64
	for i = 1, RN do
		if i % 3 ~= 0 then -- 点線（地図の道と同じ）
			local a, b = roadAt((i - 1) / RN), roadAt(i / RN)
			local p =
				Paper.block(rs, V3(0.34, 0.1, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CF(0, 0.06, 0), INK)
			p.CastShadow = false
			table.insert(road, { part = p, at = i / RN, lit = false })
		end
	end
	Paper.place(rs, origin)

	-- 冒険者の馬車（紙人形の芝居のように、ひょこひょこ進む）
	local wagon = Paper.sheet(world)
	do
		local s = wagon
		local BR = rgb(96, 58, 34)
		Paper.rect(s, -1.5, 0.45, 2, 0.5, 0, 0.14, BR)
		Paper.poly(
			s,
			{ -1.6, 0.9, -1.75, 1.7, -1.2, 2.15, -0.1, 2.15, 0.45, 1.75, 0.45, 0.9 },
			0.05,
			0.14,
			rgb(226, 206, 166)
		)
		for _, x in { -1.05, 0.1 } do
			Paper.disc(s, x, 0.42, 0.42, 0.12, 0.1, rgb(66, 40, 26))
			Paper.disc(s, x, 0.42, 0.2, 0.18, 0.08, GOLD, METAL)
		end
		-- 馬
		Paper.poly(
			s,
			{ 0.95, 0.75, 0.9, 1.25, 1.95, 1.3, 2.3, 1.85, 2.45, 2, 2.75, 1.65, 2.65, 1.52, 2.35, 1.5, 2.2, 0.8 },
			0,
			0.12,
			rgb(122, 78, 48)
		)
		for _, x in { 1, 1.3, 1.9, 2.12 } do
			Paper.rect(s, x, 0, 0.13, 0.85, 0, 0.1, rgb(104, 64, 40))
		end
		Paper.rect(s, 0.4, 0.85, 0.7, 0.07, 0.04, 0.06, BR)
		-- 御者と旗・灯り
		Paper.poly(s, { 0.35, 1, 0.95, 1, 0.8, 1.85, 0.5, 1.85 }, 0.12, 0.1, rgb(46, 78, 120))
		Paper.disc(s, 0.65, 2.05, 0.23, 0.12, 0.1, rgb(226, 178, 136))
		Paper.rect(s, -1.45, 2, 0.07, 1.7, 0, 0.07, BR)
		Paper.poly(s, { -1.45, 3.7, -1.45, 2.95, -2.6, 3.32 }, 0, 0.06, RED)
		-- 歩く戦士（剣と盾）と魔法使い（とんがり帽子）
		Paper.poly(s, { 3.1, 0, 3.6, 0, 3.55, 1.1, 3.15, 1.1 }, 0.1, 0.12, rgb(150, 152, 164))
		Paper.disc(s, 3.35, 1.32, 0.24, 0.1, 0.12, rgb(186, 188, 200))
		Paper.poly(s, { 3.62, 0.9, 3.74, 0.9, 3.98, 2.25, 3.9, 2.3 }, 0.16, 0.06, rgb(240, 240, 250), METAL)
		Paper.disc(s, 3.12, 0.72, 0.3, 0.2, 0.08, RED)
		Paper.poly(s, { -2.75, 0, -2.05, 0, -2.25, 1.15, -2.6, 1.15 }, 0.1, 0.12, rgb(86, 58, 120))
		Paper.disc(s, -2.42, 1.32, 0.22, 0.1, 0.12, rgb(226, 178, 136))
		Paper.poly(s, { -2.85, 1.42, -2, 1.42, -2.5, 2.25 }, 0.14, 0.1, rgb(70, 44, 104))
		Paper.rect(s, -1.98, 0, 0.07, 1.7, 0.16, 0.06, BR)
		Paper.disc(s, -1.95, 1.8, 0.16, 0.16, 0.12, rgb(120, 216, 255), NEON)
		Paper.disc(s, 0.95, 1.95, 0.15, 0.2, 0.12, rgb(255, 214, 130), NEON)
	end
	local wagonLight, wagonLamp = lamp(folder, origin.Position, rgb(255, 180, 88), 9, false)

	-- 竜（胴は1枚、翼は2枚が羽ばたく）
	local DR, DR2 = rgb(150, 40, 34), rgb(196, 78, 44)
	local body = Paper.sheet(world)
	Paper.ribbon(body, {
		{ -6.4, 0.5, 0.05 },
		{ -5.4, -0.1, 0.13 },
		{ -4.2, -0.35, 0.22 },
		{ -3, -0.15, 0.34 },
		{ -1.8, 0.1, 0.56 },
		{ -0.6, 0.12, 0.78 },
		{ 0.6, 0.1, 0.76 },
		{ 1.5, 0.35, 0.52 },
		{ 2.2, 0.95, 0.36 },
		{ 2.8, 1.5, 0.29 },
		{ 3.5, 1.75, 0.27 },
	}, 0, 0.16, DR)
	Paper.poly(
		body,
		{ 3.2, 1.45, 3.25, 2.1, 3.7, 2.2, 4.4, 1.95, 5, 1.75, 4.95, 1.58, 4.2, 1.55, 4.8, 1.3, 4.7, 1.2, 3.9, 1.25 },
		0.04,
		0.16,
		DR2
	)
	Paper.poly(body, { 3.35, 2.1, 3.65, 2.15, 2.6, 2.8 }, 0.04, 0.12, rgb(224, 196, 150))
	Paper.disc(body, 3.95, 1.9, 0.09, 0.14, 0.05, rgb(255, 220, 90), NEON)
	Paper.poly(body, { -6.3, 0.35, -6.3, 0.65, -7.4, 1.1, -7, 0.4, -7.3, -0.1 }, 0, 0.12, DR2)
	for i = 0, 6 do
		local x = -2.6 + i * 0.62
		Paper.poly(
			body,
			{ x - 0.22, 0.4 + 0.05 * i, x + 0.22, 0.4 + 0.05 * i, x - 0.16, 1.02 + 0.05 * i },
			-0.04,
			0.1,
			DR2
		)
	end
	Paper.poly(body, { -0.9, -0.3, -0.2, -0.4, -0.5, -1.3, -0.95, -1.35, -0.75, -1.1 }, 0.06, 0.12, DR)
	Paper.poly(body, { 0.6, -0.3, 1.1, -0.2, 1.0, -1.1, 0.5, -1.2, 0.75, -0.95 }, 0.06, 0.12, DR)
	local wings: { Sheet } = {}
	for _ = 1, 2 do
		local w = Paper.sheet(world)
		Paper.poly(
			w,
			{ 0.9, 0, 0.6, 2.4, 1.1, 4.6, -0.4, 3.9, -1.2, 4.5, -1.7, 3.1, -2.9, 3.2, -2.5, 1.8, -3, 1.2, -1.6, 0 },
			0,
			0.1,
			DR2
		)
		Paper.poly(w, { 0.95, 0, 0.62, 2.4, 1.15, 4.7, 0.75, 4.4, 0.35, 2.4, 0.6, 0 }, 0.08, 0.1, DR)
		Paper.poly(w, { -0.1, 0.1, -1.15, 4.4, -0.5, 0.1 }, 0.08, 0.08, DR)
		Paper.poly(w, { -0.9, 0.1, -2.8, 3.1, -1.3, 0.1 }, 0.08, 0.08, DR)
		table.insert(wings, w)
	end

	-- 光 --------------------------------------------------------------------
	addLamp("gutter", V3(0, 5, 2), rgb(255, 196, 110), 34, 2.4, 0)
	addLamp("guild", V3(-9.5, 5, 2.9), rgb(255, 170, 84), 12, 0.8, 0.15)
	addLamp("skyBack", V3(-5, 8, -10), rgb(120, 152, 226), 19, 1.1, 0.06)
	addLamp("castle", V3(9.5, 6, -7.6), rgb(255, 150, 74), 13, 1.5, 0.55)
	addLamp("castleFront", V3(9.5, 4.5, -3.4), rgb(255, 176, 104), 9, 0.55, 0.58)
	addLamp("forest", V3(-3, 3.6, -3.5), rgb(120, 210, 170), 10, 0.5, 0.24)
	addLamp("cave", V3(12.8, 2.8, 2.4), rgb(170, 96, 255), 9, 1.3, 0.46)
	addLamp("wizard", V3(-14.6, 6.4, -4.8), rgb(110, 200, 255), 9, 0.9, 0.42)
	local sunPart = addLamp("sun", V3(0, 0, 0), rgb(255, 184, 96), 30, 1.5, 0)
	addLamp("dawn", V3(-6, 22, 16), rgb(255, 206, 148), 54, 0.55, 0)
	addLamp("cover", V3(3, 20, 11), rgb(255, 210, 160), 40, 1.7, -1)
	addLamp("fill", V3(2, 13, 24), rgb(255, 206, 160), 36, 0.5, -1)
	addLamp("shelf", V3(34, 17, -50), rgb(255, 176, 104), 44, 1, -1)
	addLamp("window", V3(-28, 20, -50), rgb(120, 146, 220), 46, 1.4, -1)

	local lastLeaf = -1
	local lastOpen = -1
	local self = {
		folder = folder,
		world = world,
		lamps = lamps,
		-- 紙の太陽の今の場所（舞台の原点から。カメラが飛び込む先）
		sun = function(): Vector3
			return origin:PointToObjectSpace(sunPart.Position)
		end,
	}

	type State = {
		t: number, -- 始まってからの秒
		open: number, -- 表紙の開き（0〜1）
		sinceOpen: number, -- 開き始めてからの秒
		s: number, -- 物語の進み（0〜1）
		o: number, -- 組み紐が閉じてからの秒（まだなら -1）
		lit: boolean?, -- 始まりから灯りがともっている（裏で描いて、灯りの準備を済ませてある）
	}
	function self.update(st: State)
		local t, s, o = st.t, st.s, st.o
		local dawn = Plan.smooth(0.62, 1, s) * 0.8 + (if o > 0 then 0.2 * Plan.clamp01(o / 0.8) else 0)

		-- 本
		if st.open ~= lastOpen then
			lastOpen = st.open
			local a = -math.pi * (1 - Plan.easeInOut(st.open))
			Paper.place(left, origin * CF(0, PIVOT, 0) * ANG(0, 0, a) * CF(0, -PIVOT, 0))
		end
		-- 縁飾り・道は、本が開ききるまで隠す（閉じた本の上に浮かないように）
		local vis = if st.open > 0.97 then 1 else 0
		if knot:GetAttribute("Shown") ~= vis then
			knot:SetAttribute("Shown", vis)
			Paper.place(ks, if vis == 1 then origin else origin * HIDE)
			Paper.place(rs, if vis == 1 then origin else origin * HIDE)
		end
		-- 題字に光が走る
		local sweep = Plan.clamp01((t - 0.35) / 1.1)
		for _, g in grads do
			local c = math.clamp(sweep * 1.5 - 0.25, 0.02, 0.98)
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(232, 176, 82)),
				ColorSequenceKeypoint.new(math.max(0.001, c - 0.018), rgb(232, 176, 82)),
				ColorSequenceKeypoint.new(c, rgb(255, 250, 226)),
				ColorSequenceKeypoint.new(math.min(0.999, c + 0.018), rgb(150, 104, 50)),
				ColorSequenceKeypoint.new(1, if sweep >= 1 then rgb(232, 176, 82) else rgb(150, 104, 50)),
			})
		end
		for _, tl in titles do
			tl.TextTransparency = if st.open > 0.5 then 1 else 1 - Plan.clamp01((t - 0.25) / 0.5)
		end

		-- めくれるページ：根元が先に、先が遅れて回る（紙のしなり）
		local leafT = st.sinceOpen
		if leafT ~= lastLeaf and (lastLeaf < 3 or leafT < 3) then
			lastLeaf = leafT
			for _, lf in leaves do
				local k = (leafT - 0.18 - lf.delay) / 1.05
				local cfs = lf.sheet.rels
				if k <= 0 or k >= 1 then
					Paper.place(lf.sheet, origin * HIDE)
				else
					local pos = V3(0, PIVOT - 0.1, 0)
					for i = 1, LEAF_N do
						local lag = (i - 1) / LEAF_N * 0.24
						local a = math.pi * Plan.easeInOut(Plan.clamp01(k * 1.24 - lag))
						local dir = V3(math.cos(a), math.sin(a), 0)
						cfs[i] = CF(pos + dir * LEAF_W / 2) * ANG(0, 0, a)
						pos += dir * LEAF_W
					end
					Paper.place(lf.sheet, origin)
				end
			end
		end

		-- 起き上がる紙
		for _, p in pieces do
			local k = Plan.clamp01((s - p.at) / p.dur)
			if k ~= p.last then
				p.last = k
				if k <= 0 then
					Paper.place(p.sheet, origin * HIDE)
				else
					Paper.place(p.sheet, p.base * ANG(p.from * (1 - Plan.easeBack(k)), 0, 0))
				end
			end
		end

		-- 空・星・月と太陽
		for _, c in sky do
			local col = c.night:Lerp(c.dawn, dawn)
			for _, p in c.parts do
				p.Color = col
			end
		end
		moonShade.Color = sky[3].night:Lerp(sky[3].dawn, dawn)
		for i, p in stars do
			p.Transparency = math.max(dawn, 0.25 + 0.3 * math.sin(t * 1.7 + i * 2.3))
		end
		local wk = Plan.easeOut((s - 0.07) / 0.12)
		local turn = rad(112 - 158 * Plan.smooth(0.2, 1, s) - (if o > 0 then 10 * Plan.easeOut(o / 1.2) else 0))
		local wheelAt = origin * CF(-1, BASE + 0.4 - (1 - wk) * 26, -10.7)
		Paper.place(wheel, wheelAt * ANG(0, 0, turn))
		sunPart.CFrame = wheelAt * ANG(0, 0, turn) * CF(-9.3, 0, 1.8)

		-- 雲：糸でつられて下りてきて、ゆっくり揺れる
		for _, c in clouds do
			local k = Plan.easeBack((s - c.at) / 0.16)
			Paper.place(
				c.sheet,
				origin
					* CF(c.x + math.sin(t * 0.35 + c.seed) * 0.5, c.y + (1 - k) * 24, c.z)
					* ANG(0, math.sin(t * 0.5 + c.seed) * 0.12, math.sin(t * 0.8 + c.seed) * 0.03)
			)
		end

		-- 組み紐：染まる
		for _, b in bits do
			local on = b.at <= s and s > 0
			if on ~= b.lit then
				b.lit = on
				b.part.Material = if on then NEON else Enum.Material.SmoothPlastic
				b.part.Color = if on then GOLD_LIT else INK
			end
		end
		local heat = if o >= 0 then math.max(0, 1 - o / 0.9) else 0
		if o >= 0 then
			for _, b in bits do
				b.part.Color = GOLD_LIT:Lerp(rgb(255, 246, 214), heat)
			end
		end
		for _, sp in sparks do
			local on = s > 0.001 and st.open > 0.97
			local x, z = Plan.border(math.min(s, 1) * L, KNOT_X, KNOT_Z, R)
			sp.part.CFrame = origin * CF(x * sp.k, pageHeight(x) + 0.45, z)
			local fade = if o >= 0 then math.max(0, 1 - o / 0.5) else 1
			sp.part.Transparency = if on then 1 - fade else 1
			sp.light.Brightness = if on then 3.2 * fade + 5 * heat else 0
		end

		-- 馬車と道
		local go = Plan.smooth(0.3, 1, s)
		for _, b in road do
			local on = s > 0.3 and b.at <= go
			if on ~= b.lit then
				b.lit = on
				b.part.Material = if on then NEON else Enum.Material.SmoothPlastic
				b.part.Color = if on then rgb(200, 100, 20) else INK
			end
		end
		if s < 0.26 then
			Paper.place(wagon, origin * HIDE)
			wagonLight.Brightness = 0
		else
			local rise = Plan.easeBack((s - 0.26) / 0.06)
			local p = roadAt(go * 0.97)
			local q = roadAt(math.min(1, go * 0.97 + 0.02))
			local flip = if q.X < p.X then 180 else 0
			local hop = math.abs(math.sin(go * 90)) * 0.2
			Paper.place(
				wagon,
				origin
					* CF(p.X, p.Y + hop, p.Z)
					* ANG(rad(80) * (1 - rise), rad(flip), math.sin(go * 90) * 0.05)
					* CF(0, 0, 0)
					* CF(0, 0, 0)
			)
			wagonLamp.CFrame = origin * CF(p.X, p.Y + 2.4, p.Z + 1.3)
			wagonLight.Brightness = 1.8 * Plan.clamp01(rise)
		end

		-- 竜：城の上を大きく回る。翼を打つ
		local dk = Plan.clamp01((s - 0.64) / 0.1)
		if dk <= 0 then
			Paper.place(body, origin * HIDE)
			for _, w in wings do
				Paper.place(w, origin * HIDE)
			end
		else
			local a = t * 0.62
			local px, pz = 2 + 11 * math.cos(a), -4 + 4.2 * math.sin(a)
			local py = 13.4 + 1.1 * math.sin(a * 2) - (1 - Plan.easeOut(dk)) * 12
			local dx, dz = -11 * math.sin(a), 4.2 * math.cos(a)
			local head = CFrame.lookAt(V3(px, py, pz), V3(px + dx, py + 0.6 * math.cos(a * 2), pz + dz))
				* ANG(0, rad(90), 0)
			-- 紙なので、真横より少しだけこちらへ傾けて見せる
			local base = origin * head * ANG(rad(-14), 0, 0)
			Paper.place(body, base)
			local flap = math.sin(t * 5.2)
			for i, w in wings do
				local sgn = if i == 1 then 1 else -1
				Paper.place(w, base * CF(0, 0.55, sgn * 0.12) * ANG(sgn * rad(34 + 38 * flap), 0, 0))
			end
		end

		-- 光
		for _, f in flames do
			local n = math.noise(t * 2.4, f.seed) + 0.4 * math.noise(t * 7, f.seed + 9)
			local up = f.y * (1 + 0.16 * n) * (if st.lit then 1 else Plan.easeOut((t - 0.05) / 0.5))
			f.part.CFrame = f.home * ANG(0.07 * n * f.y, 0, 0.1 * n * f.y) * CF(0, up, 0)
		end
		local fl = 1 + 0.16 * math.noise(t * 2.4, 3.3)
		local lightUp = if st.lit then 1 else Plan.easeOut((t - 0.05) / 0.9)
		for _, l in lamps do
			local on = if l.at < 0 then lightUp * fl else Plan.clamp01((s - l.at) / 0.08)
			l.light.Brightness = l.base * on
		end
		lamps.cover.light.Brightness = lamps.cover.base * lightUp * fl * (1 - Plan.easeInOut(st.open))
		-- 飛び込む先の太陽とギルドから、光があふれる
		local sunFlood = 1
		if o >= 0 then
			local k = Plan.clamp01((o - Plan.DIVE_AT) / (Plan.CUT - Plan.DIVE_AT))
			lamps.guild.light.Brightness = lamps.guild.base * (1 + 2 * k * k)
			sunFlood = 1 + 5 * k * k
		end
		lamps.gutter.light.Brightness = lamps.gutter.base
			* (math.sin(math.pi * Plan.clamp01(st.sinceOpen / 1.8)) * 1.1 + 0.07 * Plan.clamp01(st.sinceOpen))
		lamps.skyBack.light.Color = rgb(120, 152, 226):Lerp(rgb(255, 170, 104), dawn)
		lamps.sun.light.Brightness = lamps.sun.base * dawn * sunFlood
		lamps.dawn.light.Brightness = lamps.dawn.base * dawn
		lamps.window.light.Color = rgb(120, 146, 220):Lerp(rgb(255, 178, 96), dawn)
		lamps.window.light.Brightness = (0.9 + 1.3 * dawn) * lightUp
		for _, p in panes do
			p.Color = rgb(32, 40, 60):Lerp(rgb(168, 98, 42), dawn)
		end
	end

	-- 影を減らす（スマホの負担を軽くする）。影を作る光は左のろうそく1本だけなので、
	--   奥で光の届かない部屋・背景の幕と山・宙の物・ページに貼り付いた飾りと、影が見えないほど小さいパーツは影を落とさない
	for _, list in { rm.parts, ks.parts, rs.parts, wheel.parts, m1.parts, m2.parts, body.parts } do
		for _, p in list do
			if list ~= rm.parts or math.abs(origin:PointToObjectSpace(p.Position).Z) > 40 or p.Size.X > 200 then
				p.CastShadow = false
			end
		end
	end
	for _, c in sky do
		for _, p in c.parts do
			p.CastShadow = false
		end
	end
	for _, group in { clouds :: { any }, wings :: { any } } do
		for _, c in group do
			for _, p in (c.sheet or c).parts do
				p.CastShadow = false
			end
		end
	end
	for _, p in folder:GetDescendants() do
		if p:IsA("BasePart") and p.CastShadow and not keepShadow[p] then
			local v = p.Size
			local face = math.max(v.X * v.Y, v.Y * v.Z, v.Z * v.X) -- いちばん広い面
			p.CastShadow = face >= SHADOW_MIN
		end
	end

	folder.Parent = workspace
	return self
end

return Stage
