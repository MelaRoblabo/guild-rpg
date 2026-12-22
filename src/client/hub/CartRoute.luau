--!strict
-- 馬車の行き先への道案内（D-270 ②・D-277）。小さな妖精の光が馬車の先から行き先へふわふわ飛び、光の尾と粉を残す。
-- 道にはごく淡い光の粉が漂う（妖精が離れていても行き先が分かるように）。
--   - 馬車の模型の部品には付けない：馬車が模型の足もとで隠れている間も、案内は消えない。
--   - 行き先と向きごとに1つ。同じ所へ何台向かっていても重ねない（RoutePlan.start）。
--   毎フレーム：CartRoute.add を馬車の数だけ呼び、最後に CartRoute.draw。
--   add のなくなった案内は、粉が自然に消えるのを待ってから片付ける

local Workspace = game:GetService("Workspace")

local Art = require("../ui/Art")
local Motion = require("../ui/Motion")
local RoutePlan = require("./RoutePlan")

local CartRoute = {}

-- 見た目（画面の配置の値）
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local WARM = Color3.fromRGB(255, 240, 190) -- 月の光のような淡い金
local MINT = Color3.fromRGB(185, 255, 225) -- 妖精の翠
local BODY = Color3.fromRGB(235, 255, 225)
local HALO_RINGS = 9 -- 輪を重ねてぼかす枚数
local HALO_SIZE = 1.5
local DUST_WIDTH, DUST_TALL = 0.8, 0.5
local DUST_PER_STUD, DUST_MAX = 1.6, 70 -- 道に漂う粉の量（1秒あたり）
local LINGER = 3 -- 消えるまで待つ秒

type Guide = {
	folder: Folder,
	dust: Part,
	dustEmitter: ParticleEmitter,
	wisp: Part,
	wispEmitter: ParticleEmitter,
	trail: Trail,
	light: PointLight,
	halo: BillboardGui,
	plan: RoutePlan.Wisp,
	from: Vector3, -- 進む向きの始まり
	to: Vector3,
	ats: { number },
	dustFrom: number?,
	dustTo: Vector3?,
	idle: number, -- add がなくなってからの秒
}

local guides: { [Instance]: { [boolean]: Guide } } = {}
local root: Folder? = nil

local function keys(list: { { number } }): NumberSequence
	local out = {}
	for _, k in list do
		table.insert(out, NumberSequenceKeypoint.new(k[1], k[2], k[3] or 0))
	end
	return NumberSequence.new(out)
end

local function anchor(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false -- タップ・照準（World3D.hitBy）に当てない
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.Parent = parent
	return p
end

local function sparkle(parent: Part): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK_TEXTURE
	e.Color = ColorSequence.new(WARM, MINT)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Enabled = false
	e.Parent = parent
	return e
end

local function build(name: string): Guide
	local r = root
	if r == nil or r.Parent == nil then
		r = Instance.new("Folder");
		(r :: Folder).Name = "GuildRoutes";
		(r :: Folder).Parent = Workspace
		root = r
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = r

	-- 道に漂う粉：またたいて消える
	local dust = anchor("Dust", folder)
	local de = sparkle(dust)
	de.Shape = Enum.ParticleEmitterShape.Box
	de.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	de.EmissionDirection = Enum.NormalId.Top
	de.SpreadAngle = Vector2.new(40, 40)
	de.Speed = NumberRange.new(0.05, 0.25)
	de.Lifetime = NumberRange.new(1.6, 2.8)
	de.Size = keys({ { 0, 0 }, { 0.3, 0.21, 0.08 }, { 0.6, 0.1, 0.03 }, { 0.8, 0.18, 0.06 }, { 1, 0 } })
	de.Transparency = keys({ { 0, 1 }, { 0.25, 0.2 }, { 0.75, 0.35 }, { 1, 1 } })
	de.Brightness = 1.6

	-- 妖精：にじむ光の玉・こぼれる粉・細い尾・足もとの淡い照り返し
	local wisp = anchor("Fairy", folder)
	local we = sparkle(wisp)
	we.Rate = 12
	we.Lifetime = NumberRange.new(0.8, 1.6)
	we.Speed = NumberRange.new(0.2, 0.7)
	we.SpreadAngle = Vector2.new(180, 180)
	we.Acceleration = Vector3.new(0, -0.5, 0)
	we.Size = keys({ { 0, 0.35 }, { 1, 0 } })
	we.Transparency = keys({ { 0, 0.1 }, { 1, 1 } })
	we.Brightness = 2
	local halo = Instance.new("BillboardGui")
	halo.AutoLocalize = false
	halo.Name = "Halo"
	halo.LightInfluence = 0
	halo.Brightness = 1.6
	halo.Size = UDim2.fromScale(0, 0)
	halo.Adornee = wisp
	halo.Parent = wisp
	for i = 1, HALO_RINGS do
		local ring = Instance.new("Frame")
		ring.AutoLocalize = false
		local s = 1 - (i - 1) / HALO_RINGS
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(s, s)
		ring.BackgroundColor3 = MINT:Lerp(BODY, i / HALO_RINGS)
		ring.BackgroundTransparency = 0.97 - 0.3 * (i / HALO_RINGS) ^ 2
		ring.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = ring
		ring.Parent = halo
	end
	local star = Instance.new("ImageLabel")
	star.AutoLocalize = false
	star.Name = "Star"
	star.BackgroundTransparency = 1
	star.Image = Art.fx("flare") or ""
	star.ImageColor3 = BODY
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.5)
	star.Size = UDim2.fromScale(0.7, 0.7)
	star.Parent = halo
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 0.07, 0), Vector3.new(0, -0.07, 0)
	a0.Parent, a1.Parent = wisp, wisp
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.FaceCamera = true
	trail.Lifetime = 1.4
	trail.MinLength = 0.05
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Transparency = NumberSequence.new(0.45, 1)
	trail.Color = ColorSequence.new(BODY, MINT)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Enabled = false
	trail.Parent = wisp
	local light = Instance.new("PointLight")
	light.Color = BODY
	light.Range = 5
	light.Brightness = 0
	light.Shadows = false
	light.Parent = wisp

	return {
		folder = folder,
		dust = dust,
		dustEmitter = de,
		wisp = wisp,
		wispEmitter = we,
		trail = trail,
		light = light,
		halo = halo,
		plan = RoutePlan.new(),
		from = Vector3.zero,
		to = Vector3.zero,
		ats = {},
		idle = 0,
	}
end

-- key：行き先の物。a・b：道のギルド側・行き先側の端（地図の面の上）。along：馬車の位置（0＝ギルド側、1＝行き先側）
function CartRoute.add(key: Instance, a: Vector3, b: Vector3, along: number, returning: boolean)
	local pair = guides[key]
	if pair == nil then
		pair = {}
		guides[key] = pair
	end
	local g = pair[returning]
	if g == nil then
		g = build(`{key.Name}{if returning then "Back" else ""}`)
		pair[returning] = g
	end
	g.from, g.to = if returning then b else a, if returning then a else b
	local gone = if returning then 1 - along else along
	table.insert(g.ats, math.clamp(gone, 0, 1) * (b - a).Magnitude)
end

local function show(g: Guide, shown: number)
	g.halo.Size = UDim2.fromScale(HALO_SIZE * shown, HALO_SIZE * shown)
	g.light.Brightness = 0.6 * shown
	local on = shown > 0.2
	if g.wispEmitter.Enabled ~= on then
		g.wispEmitter.Enabled = on
		g.trail.Enabled = on
	end
end

local function drawOne(g: Guide, clock: number, dt: number)
	local d = g.to - g.from
	local length = d.Magnitude
	local start = RoutePlan.start(g.ats)
	table.clear(g.ats)
	if length < 0.01 then
		show(g, 0)
		g.dustEmitter.Enabled = false
		return
	end
	local dir = d.Unit
	-- 道の粉：馬車の先から行き先まで
	local rest = length - start
	g.dustEmitter.Enabled = rest > 0.5
	local moved = g.dustFrom == nil or math.abs(start - g.dustFrom) > 0.4 or g.dustTo ~= g.to
	if rest > 0.5 and moved then
		g.dustFrom, g.dustTo = start, g.to
		local mid = g.from + dir * (start + rest / 2) + Vector3.new(0, 0.6, 0)
		g.dust.Size = Vector3.new(DUST_WIDTH, DUST_TALL, rest)
		g.dust.CFrame = CFrame.lookAt(mid, mid + dir)
		g.dustEmitter.Rate = math.min(DUST_MAX, rest * DUST_PER_STUD)
	end
	-- 妖精
	local again = RoutePlan.step(g.plan, start, length, dt)
	local side, height = RoutePlan.sway(g.plan.at, clock)
	if Motion.reduced() then
		side = 0
	end
	g.wisp.CFrame =
		CFrame.new(g.from + dir * math.max(0, g.plan.at) + dir:Cross(Vector3.yAxis) * side + Vector3.new(0, height, 0))
	show(g, g.plan.shown)
	if again then
		g.trail:Clear() -- 行き先から馬車へ戻るときに、長い線を引かない
	end
end

function CartRoute.draw(clock: number, dt: number)
	for key, pair in guides do
		for returning, g in pair do
			if #g.ats > 0 then
				g.idle = 0
				drawOne(g, clock, dt)
			else
				if g.idle == 0 then
					g.dustEmitter.Enabled = false
					show(g, 0)
				end
				g.idle += dt
				if g.idle > LINGER then
					g.folder:Destroy()
					pair[returning] = nil
				end
			end
		end
		if next(pair) == nil then
			guides[key] = nil
		end
	end
end

return CartRoute
