--!strict
-- 道の途中のキャンプ（D-344）を組み立てて片付ける動き（D-362）。場面の進みは world/CampTimeline、ここは部品を置くだけ。
--   テントは見本 ReplicatedStorage.MapModels.CampTent（Roblox の AI で生成したメッシュ）：
--     Base（地面の真ん中。主の部品）・Sheet（地面の敷布）・Poles（両端の骨組み）・Ridge（棟の木）・Canvas（布）。入口は -Z。
--   焚き火（薪・三脚と鍋・器・炎）は Roblox のブロックで作り、入口の前に置く。石の囲いは見本 MapModels.CampStone（岩のメッシュ）。
--   段取り：敷布が広がる → 骨組みと棟が起き上がる → 布が棟から下りる → 薪が落ちて組み上がる → 石が順に並ぶ → 火がつく →
--     三脚と鍋が立って湯気 → 完成（器が弾む） → 火が消えて煙 → 鍋・薪・石を片付ける → 布が上がって骨組みが倒れる。
--   毎フレーム、キャンプが始まってからの秒で形を決める（途中から見ても同じ場面）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CampTimeline = require("../world/CampTimeline")
local Create = require("../ui/Create")

local new = Create.new
local easeOut = CampTimeline.easeOut
local easeBack = CampTimeline.easeBack

local CampRig = {}

-- 見た目の値（ゲームの数値ではない）
local FIRE_FRONT = 1.9 -- 入口から焚き火までの距離（テントの真ん中から -Z へ）
local STONE_RING = 0.42
local STONE_SIZE = 0.2 -- 見本の岩がないときの丸い石
local STONE_LONG = 0.27 -- 岩の石の長い辺
-- 石ごとのばらつき { 大きさの倍率, 向き（度）, 前後の傾き（度）, 左右の傾き（度） }。同じ形が並んで見えないように
local STONE_VARY = {
	{ 1.0, 0, 4, -3 },
	{ 0.82, 70, -6, 5 },
	{ 1.12, 155, 3, 8 },
	{ 0.9, 230, -4, -6 },
	{ 1.05, 300, 7, 2 },
	{ 0.86, 40, -3, -8 },
	{ 1.15, 190, 5, 4 },
	{ 0.95, 120, -7, -2 },
}
local LOG_COUNT = 6 -- 円錐に組む薪の本数
local LOG_BASE = 0.24 -- 薪の根元の輪の半径
local LOG_TOP = 0.3 -- 薪の先が寄り合う高さ（鍋の底より下）
local LOG_OVER = 0.05 -- 寄り合うところから先が突き出す長さ
local LOG_THICK = 0.06
local LOG_DROP = 1.4 -- 薪が落ちてくる高さ
local TRIPOD_H = 0.9
local FLAME_SIZE = 0.38 -- 炎の粒の大きさ（燃えているとき）
local LIGHT = 2
local POT_IN = 0.8 -- 三脚と鍋が立つ秒
local WOOD = Color3.fromRGB(80, 55, 35)
local STONE = Color3.fromRGB(120, 116, 108)
local IRON = Color3.fromRGB(55, 52, 50)
local FLAME = Color3.fromRGB(255, 150, 60)

type Piece = { part: BasePart, rest: CFrame, size: Vector3 }
export type Rig = {
	model: Model,
	base: BasePart,
	tent: { [string]: Piece },
	canvasTop: number,
	logs: { Piece },
	stones: { Piece },
	tripod: { Piece },
	pot: Piece,
	bowl: Piece,
	core: BasePart,
	corePiece: Piece,
	fire: ParticleEmitter,
	light: PointLight,
	smoke: ParticleEmitter,
	steam: ParticleEmitter,
	sparks: ParticleEmitter,
	sparked: boolean,
}

local function bare(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

local function block(parent: Instance, props: { [string]: any }): BasePart
	local p = new(props.Class or "Part", {
		Name = props.Name,
		Shape = props.Shape,
		Material = props.Material,
		Color = props.Color,
		Size = props.Size,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
		Parent = parent,
	}) :: BasePart
	bare(p)
	return p
end

local function piece(p: BasePart, rest: CFrame): Piece
	return { part = p, rest = rest, size = p.Size }
end

-- 見本から1つ作る。見本がないときは nil（呼ぶ側が古いテントを使う）
function CampRig.build(): Rig?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	local template = models and models:FindFirstChild("CampTent")
	if not (template and template:IsA("Model")) then
		return nil
	end
	local model = template:Clone()
	model.Name = "Camp"
	local base = model.PrimaryPart or model:FindFirstChild("Base") :: BasePart?
	if base == nil then
		return nil
	end
	local origin = base.CFrame
	local tent: { [string]: Piece } = {}
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") then
			bare(c)
			if c ~= base then
				tent[c.Name] = piece(c, origin:ToObjectSpace(c.CFrame))
			end
		end
	end
	local canvas = tent.Canvas
	local canvasTop = if canvas then canvas.rest.Position.Y + canvas.size.Y / 2 else 2

	-- 焚き火（入口の前）
	local fc = CFrame.new(0, 0, -FIRE_FRONT)
	-- 石は見本 MapModels.CampStone（岩のメッシュ）を、1つずつ大きさと向きを変えて置く。見本がなければ丸い石
	local rock = (models :: Instance):FindFirstChild("CampStone")
	local stones: { Piece } = {}
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local p: BasePart
		local h: number
		if rock and rock:IsA("BasePart") then
			p = rock:Clone()
			p.Name = "Stone"
			local long = math.max(rock.Size.X, rock.Size.Z)
			local v = STONE_VARY[k % #STONE_VARY + 1]
			p.Size = rock.Size * (STONE_LONG * v[1] / long)
			p.Parent = model
			bare(p)
			h = p.Size.Y
			table.insert(
				stones,
				piece(
					p,
					fc
						* CFrame.new(math.cos(a) * STONE_RING, h * 0.4, math.sin(a) * STONE_RING)
						* CFrame.Angles(math.rad(v[3]), -a + math.rad(v[2]), math.rad(v[4]))
				)
			)
		else
			p = block(model, {
				Name = "Stone",
				Shape = Enum.PartType.Ball,
				Material = Enum.Material.Slate,
				Color = STONE,
				Size = Vector3.one * STONE_SIZE,
			})
			table.insert(
				stones,
				piece(p, fc * CFrame.new(math.cos(a) * STONE_RING, STONE_SIZE * 0.35, math.sin(a) * STONE_RING))
			)
		end
	end
	-- 薪は円錐（ティピー）に組む：根元を輪に置き、先を真ん中の上で寄せ合う。先は寄せたところから少し突き出す
	local logs: { Piece } = {}
	local tip = (fc * CFrame.new(0, LOG_TOP, 0)).Position
	for k = 0, LOG_COUNT - 1 do
		local a = k / LOG_COUNT * math.pi * 2 + 0.3
		local r = LOG_BASE * (if k % 2 == 0 then 1 else 0.88) -- 根元の輪を少し不ぞろいに
		local foot = (fc * CFrame.new(math.cos(a) * r, 0.03, math.sin(a) * r)).Position
		local dir = (tip - foot).Unit
		local len = (tip - foot).Magnitude + LOG_OVER
		local p = block(model, {
			Name = "Log",
			Shape = Enum.PartType.Cylinder,
			Material = Enum.Material.Wood,
			Color = WOOD,
			Size = Vector3.new(len, LOG_THICK, LOG_THICK),
		})
		local mid = foot + dir * (len / 2)
		-- 円柱の軸は X。lookAt の -Z を X に回す
		table.insert(logs, piece(p, CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0)))
	end
	local core = block(model, {
		Name = "FireCore",
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.Neon,
		Color = FLAME,
		Size = Vector3.one * 0.22,
	})
	core.CastShadow = false
	local corePiece = piece(core, fc * CFrame.new(0, 0.14, 0))
	-- 炎と煙は粒子で（Fire・Smoke は大きさの下限が大きく、この縮尺では大きすぎる）
	local fire = new("ParticleEmitter", {
		Name = "Flame",
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(230, 80, 30)),
		LightEmission = 1,
		Transparency = NumberSequence.new(0.15, 1),
		Size = NumberSequence.new(FLAME_SIZE, 0.04),
		Lifetime = NumberRange.new(0.35, 0.6),
		Rate = 40,
		Speed = NumberRange.new(0.6, 1.1),
		SpreadAngle = Vector2.new(12, 12),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Parent = core,
	}) :: ParticleEmitter
	local light = new("PointLight", { Color = FLAME, Brightness = 0, Range = 7, Parent = core }) :: PointLight
	local smoke = new("ParticleEmitter", {
		Name = "Smoke",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(150, 146, 140)),
		Transparency = NumberSequence.new(0.5, 1),
		Size = NumberSequence.new(0.15, 0.7),
		Lifetime = NumberRange.new(1.2, 2),
		Rate = 8,
		Speed = NumberRange.new(0.6, 1),
		SpreadAngle = Vector2.new(10, 10),
		Parent = core,
	}) :: ParticleEmitter
	local sparks = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 130), FLAME),
		LightEmission = 1,
		Size = NumberSequence.new(0.12, 0),
		Lifetime = NumberRange.new(0.3, 0.7),
		Speed = NumberRange.new(1.5, 3.5),
		SpreadAngle = Vector2.new(50, 50),
		Acceleration = Vector3.new(0, -3, 0),
		Parent = core,
	}) :: ParticleEmitter
	local apex = fc * CFrame.new(0, TRIPOD_H, 0)
	local tripod: { Piece } = {}
	for k = 0, 2 do
		local a = k / 3 * math.pi * 2
		local foot = (fc * CFrame.new(math.cos(a) * 0.5, 0, math.sin(a) * 0.5)).Position
		local top = apex.Position
		local p = block(model, {
			Name = "Tripod",
			Material = Enum.Material.Metal,
			Color = IRON,
			Size = Vector3.new(0.035, 0.035, (top - foot).Magnitude),
		})
		table.insert(tripod, piece(p, CFrame.lookAt((top + foot) / 2, top)))
	end
	local pot = block(model, {
		Name = "Pot",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Metal,
		Color = IRON,
		Size = Vector3.new(0.22, 0.3, 0.3),
	})
	local potPiece = piece(pot, apex * CFrame.new(0, -0.42, 0) * CFrame.Angles(0, 0, math.pi / 2))
	local steam = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(240, 240, 235)),
		Transparency = NumberSequence.new(0.55, 1),
		Size = NumberSequence.new(0.15, 0.5),
		Lifetime = NumberRange.new(0.8, 1.4),
		Rate = 6,
		Speed = NumberRange.new(0.5, 0.9),
		EmissionDirection = Enum.NormalId.Right, -- 鍋の円柱の軸（X）が上を向いている
		SpreadAngle = Vector2.new(15, 15),
		Parent = pot,
	}) :: ParticleEmitter
	local bowl = block(model, {
		Name = "Bowl",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(150, 105, 60),
		Size = Vector3.new(0.1, 0.22, 0.22),
	})
	local bowlPiece = piece(bowl, fc * CFrame.new(0.75, 0.05, -0.2) * CFrame.Angles(0, 0, math.pi / 2))

	local rig: Rig = {
		model = model,
		base = base,
		tent = tent,
		canvasTop = canvasTop,
		logs = logs,
		stones = stones,
		tripod = tripod,
		pot = potPiece,
		bowl = bowlPiece,
		core = core,
		corePiece = corePiece,
		fire = fire,
		light = light,
		smoke = smoke,
		steam = steam,
		sparks = sparks,
		sparked = false,
	}
	return rig
end

local function show(p: BasePart, on: boolean, alpha: number?)
	p.Transparency = if on then (alpha or 0) else 1
end

local function seg(x: number, a: number, b: number): number
	return math.clamp((x - a) / (b - a), 0, 1)
end

-- 形を決める。at はテントの基準点（入口が -Z）、e はキャンプが始まってからの秒、campSeconds はキャンプの秒
function CampRig.pose(rig: Rig, at: CFrame, e: number, campSeconds: number, clock: number)
	local w = CampTimeline.windows(campSeconds)
	local p = CampTimeline.at(e, campSeconds)
	rig.base.CFrame = at

	-- テント：骨組みと棟は地面の線を軸に起き上がる（立てるとき）・倒れる（畳むとき）
	local up = easeBack(p.poles) * (1 - easeOut(seg(p.strike, 0.45, 1)))
	local frameCf = at * CFrame.Angles(math.rad(-90) * (1 - up), 0, 0)
	local frameOn = p.poles > 0 and p.strike < 1
	for _, name in { "Poles", "Ridge" } do
		local t = rig.tent[name]
		if t then
			t.part.CFrame = frameCf * t.rest
			show(t.part, frameOn)
		end
	end
	local sheet = rig.tent.Sheet
	if sheet then
		local s = math.min(seg(p.poles, 0, 0.4), 1 - seg(p.strike, 0.85, 1))
		sheet.part.Size = Vector3.new(sheet.size.X * math.max(s, 0.01), sheet.size.Y, sheet.size.Z * math.max(s, 0.01))
		sheet.part.CFrame = at * sheet.rest
		show(sheet.part, s > 0)
	end
	-- 布：棟から下へ広がる（畳むときは棟へ上がる）。張ったあとは風で少しだけ揺れる
	local canvas = rig.tent.Canvas
	if canvas then
		local s = easeOut(p.canvas) * (1 - easeOut(seg(p.strike, 0, 0.5)))
		local sway = if s >= 1 then 1 + 0.012 * math.sin(clock * 2.3) else 1
		local h = canvas.size.Y * math.max(s, 0.02)
		canvas.part.Size = Vector3.new(canvas.size.X * sway, h, canvas.size.Z * (0.6 + 0.4 * s))
		local rest = canvas.rest
		canvas.part.CFrame = at * CFrame.new(rest.Position.X, rig.canvasTop - h / 2, rest.Position.Z) * rest.Rotation
		show(canvas.part, s > 0)
	end

	-- 焚き火
	local clean = p.clean
	for k, l in rig.logs do
		local n = #rig.logs
		local d = seg(p.logs, (k - 1) / n, k / n) -- 1本ずつ落ちる
		local gone = seg(clean, 0.3 + (k - 1) * 0.08, 0.38 + (k - 1) * 0.08)
		local y = LOG_DROP * (1 - easeBack(d)) - 0.25 * gone
		l.part.CFrame = at * CFrame.new(0, y, 0) * l.rest
		show(l.part, d > 0 and gone < 1)
	end
	for k, s in rig.stones do
		local n = #rig.stones
		local a = seg(p.stones, (k - 1) / n, math.min(k / n + 0.15, 1))
		local b = 1 - seg(clean, 0.6 + (k - 1) * 0.04, 0.7 + (k - 1) * 0.04)
		local sc = easeBack(a) * b
		s.part.Size = s.size * math.max(sc, 0.01)
		s.part.CFrame = at * s.rest
		show(s.part, sc > 0.02)
	end
	-- 火：火花のあと大きくなり、消えるときは小さくなって煙が残る
	local burn = easeOut(p.ignite) * (1 - easeOut(p.out))
	local flicker = 1 + 0.08 * math.sin(clock * 13) + 0.05 * math.sin(clock * 7.3)
	rig.core.CFrame = at * rig.corePiece.rest
	show(rig.core, burn > 0.05, 1 - burn)
	rig.fire.Enabled = burn > 0.05
	rig.fire.Size = NumberSequence.new(FLAME_SIZE * math.max(burn, 0.2) * flicker, 0.04)
	rig.light.Brightness = LIGHT * burn * flicker
	if p.ignite > 0 and p.ignite < 1 and not rig.sparked then
		rig.sparks:Emit(14)
		rig.sparked = true
	elseif p.ignite <= 0 then
		rig.sparked = false
	end
	rig.smoke.Enabled = p.out > 0.2 and clean < 0.6

	-- 料理：三脚と鍋が立ち、湯気。完成で器が弾む。片付けの始めに消える
	local stand = seg(e, w.cook.from, w.cook.from + POT_IN)
	local potOff = seg(clean, 0, 0.3)
	for _, t in rig.tripod do
		t.part.CFrame = at * t.rest
		show(t.part, stand > 0 and potOff < 1, potOff)
	end
	local drop = 0.6 * (1 - easeBack(seg(stand, 0.4, 1)))
	rig.pot.part.CFrame = at * CFrame.new(0, drop, 0) * rig.pot.rest
	show(rig.pot.part, stand > 0.4 and potOff < 1, potOff)
	rig.steam.Enabled = stand >= 1 and p.out <= 0
	local bowlIn = p.done
	local hop = 0.25 * math.sin(math.pi * seg(bowlIn, 0, 0.6))
	rig.bowl.part.CFrame = at * CFrame.new(0, hop, 0) * rig.bowl.rest
	show(rig.bowl.part, bowlIn > 0 and potOff < 1, potOff)
end

return CampRig
