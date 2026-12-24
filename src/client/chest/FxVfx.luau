--!strict
-- 開封演出のエフェクトの部品（D-321）。光の玉・星の光・光の筋・衝撃波の輪・魔法陣・地割れ・羽根・吸い込み・破片・光の柱・
-- ふたの隙間の光線・集中線・画面の閃光。どれも folder（舞台）の中に作り、舞台を消せば一緒に消える。
--   - 絵は Art.fx（assets/fx を上げたもの。上げていなければ Roblox の標準の絵か、出さない）。色はここで付ける。
--   - 「点滅を減らす」（Motion.reduced：D-145）なら粒の数・閃光を減らす。画面全体の閃光は1秒3回まで。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")

local new = Create.new

local FxVfx = {}

local function tween(
	inst: Instance,
	seconds: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end
FxVfx.tween = tween

local function count(n: number): number
	return math.max(1, math.floor(n * (if Motion.reduced() then 0.4 else 1)))
end
FxVfx.count = count

function FxVfx.part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end
local part = FxVfx.part

local function later(seconds: number, fn: () -> ())
	task.delay(seconds, fn)
end

-- 見えない置き場（粒や光線の出どころ）
function FxVfx.anchor(parent: Instance, cf: CFrame): Part
	return part(parent, { Name = "FxAnchor", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = cf, Transparency = 1 })
end

-- 粒の出どころ（ParticleEmitter）。tex は Art.fx の鍵
function FxVfx.emitter(parent: Instance, tex: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Texture = Art.fx(tex) or Art.fx("sparkle") or ""
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new(a, b)
end
FxVfx.seq = seq

local function fade(): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
end
FxVfx.fade = fade

-- いっせいに飛び散る火花・星
function FxVfx.burst(parent: Instance, at: CFrame, color: Color3, n: number, speed: number, size: number?)
	local a = FxVfx.anchor(parent, at)
	local s = size or 0.5
	local sparks = FxVfx.emitter(a, "sparkle", {
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = fade(),
		Lifetime = NumberRange.new(0.4, 1.1),
		Speed = NumberRange.new(speed * 0.5, speed),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, -8, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-200, 200),
	})
	sparks:Emit(count(n))
	local flares = FxVfx.emitter(a, "flare", {
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 2.5), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = fade(),
		Lifetime = NumberRange.new(0.2, 0.5),
		Speed = NumberRange.new(speed * 0.2, speed * 0.5),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 4,
	})
	flares:Emit(count(math.ceil(n / 6)))
	later(1.4, function()
		a:Destroy()
	end)
end

-- 面を向く大きな光（星の光・光の玉・光の筋）。BillboardGui（studs の大きさ）。spin は1秒に回る度数
function FxVfx.glow(
	parent: Instance,
	adornee: BasePart,
	tex: string,
	color: Color3,
	size: number,
	opts: {
		spin: number?,
		dur: number?,
		grow: number?,
		offset: Vector3?,
		alpha: number?,
		z: number?,
		front: number?,
	}?
): (BillboardGui?, ImageLabel?)
	local img = Art.fx(tex)
	if img == nil then
		return nil, nil
	end
	local o = opts or {}
	local b = Instance.new("BillboardGui")
	b.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	b.Name = "Glow_" .. tex
	b.Adornee = adornee
	b.Size = UDim2.fromScale(size, size)
	b.LightInfluence = 0
	b.AlwaysOnTop = false
	b.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	b.StudsOffsetWorldSpace = o.offset or Vector3.zero
	-- front：カメラの側へ前に出す（板やカードと交わって切れ目が出ないように）
	b.StudsOffset = Vector3.new(0, 0, o.front or 0)
	b.Parent = parent
	local label = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = img,
		ImageColor3 = color,
		ImageTransparency = o.alpha or 0,
		ZIndex = o.z or 1,
		Parent = b,
	}) :: ImageLabel
	if o.spin and o.spin ~= 0 then
		local conn
		conn = RunService.RenderStepped:Connect(function(dt)
			if label.Parent == nil then
				conn:Disconnect()
				return
			end
			label.Rotation += (o.spin :: number) * dt
		end)
	end
	if o.grow then
		b.Size = UDim2.fromScale(size * 0.2, size * 0.2)
		tween(b, o.grow, { Size = UDim2.fromScale(size, size) }, Enum.EasingStyle.Back)
	end
	if o.dur then
		later(o.dur * 0.6, function()
			tween(label, o.dur :: number * 0.4, { ImageTransparency = 1 })
		end)
		later(o.dur :: number + 0.05, function()
			b:Destroy()
		end)
	end
	return b, label
end

-- 床に寝かせた絵（衝撃波の輪・魔法陣・地割れ）。Decal を上の面に貼った薄い板
function FxVfx.floor(
	parent: Instance,
	cf: CFrame,
	tex: string,
	color: Color3,
	size: number,
	alpha: number?
): (Part?, Decal?)
	local img = Art.fx(tex)
	if img == nil then
		return nil, nil
	end
	local p = part(parent, {
		Name = "Floor_" .. tex,
		Size = Vector3.new(size, 0.05, size),
		CFrame = cf,
		Transparency = 1,
	})
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Top
	d.Texture = img
	d.Color3 = color
	d.Transparency = alpha or 0
	d.Parent = p
	return p, d
end

-- 衝撃波の輪（床に広がって消える）。輪の絵がなければ光る円柱の縁で代わりにする
function FxVfx.shockwave(parent: Instance, cf: CFrame, color: Color3, radius: number, dur: number?)
	local t = dur or 0.6
	local p, d = FxVfx.floor(parent, cf, "ring", color, 1)
	if p and d then
		d.Color3 = Color3.new(math.min(1, color.R * 1.6), math.min(1, color.G * 1.6), math.min(1, color.B * 1.6))
		tween(p, t, { Size = Vector3.new(radius * 2, 0.05, radius * 2) }, Enum.EasingStyle.Quart)
		tween(d, t, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		later(t + 0.05, function()
			p:Destroy()
		end)
		return
	end
	local ring = part(parent, {
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 1, 1),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.3,
	})
	tween(ring, t, { Size = Vector3.new(0.1, radius * 2, radius * 2), Transparency = 1 }, Enum.EasingStyle.Quart)
	later(t + 0.05, function()
		ring:Destroy()
	end)
end

-- 縦の衝撃波（宝箱やカードのまわりに立つ輪）
function FxVfx.ringUp(parent: Instance, cf: CFrame, color: Color3, radius: number, dur: number?)
	local t = dur or 0.5
	local p, d = FxVfx.floor(parent, cf * CFrame.Angles(math.rad(90), 0, 0), "ring", color, 1)
	if p and d then
		tween(p, t, { Size = Vector3.new(radius * 2, 0.05, radius * 2) }, Enum.EasingStyle.Quart)
		tween(d, t, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		later(t + 0.05, function()
			p:Destroy()
		end)
	end
end

-- 回る床の絵（魔法陣）。止めるときは戻り値の関数を呼ぶ
function FxVfx.spinFloor(
	parent: Instance,
	cf: CFrame,
	tex: string,
	color: Color3,
	size: number,
	speed: number,
	alpha: number?
): (Part?, Decal?)
	local p, d = FxVfx.floor(parent, cf, tex, color, size, alpha)
	if p == nil then
		return nil, nil
	end
	local angle = 0
	local base = cf
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if p.Parent == nil then
			conn:Disconnect()
			return
		end
		angle += math.rad(speed) * dt
		p.CFrame = base * CFrame.Angles(0, angle, 0)
	end)
	return p, d
end

-- 吸い込み：まわりの球の面から光の粒が中心へ集まる（溜め）
function FxVfx.vortex(parent: Instance, at: CFrame, color: Color3, radius: number, rate: number): ParticleEmitter
	local a = part(
		parent,
		{ Name = "Vortex", Shape = Enum.PartType.Ball, Size = Vector3.one * radius * 2, CFrame = at, Transparency = 1 }
	)
	local e = FxVfx.emitter(a, "sparkle", {
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.5, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fade(),
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(radius * 1.2, radius * 1.8),
		Rate = count(rate),
	})
	e.Enabled = true
	return e
end

-- 羽根が舞う（群予告・最高の瞬間）
function FxVfx.feathers(parent: Instance, at: CFrame, color: Color3, n: number, spread: number)
	local a =
		part(parent, { Name = "Feathers", Size = Vector3.new(spread, 0.2, spread), CFrame = at, Transparency = 1 })
	local e = FxVfx.emitter(a, "feather", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.4) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0),
			NumberSequenceKeypoint.new(0.8, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(2.2, 3.4),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -2.5, 0),
		Drag = 1.2,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		LightEmission = 0.6,
	})
	e:Emit(count(n))
	later(3.6, function()
		a:Destroy()
	end)
end

-- 破片（石のかけら）が飛び散って落ちる
function FxVfx.debris(parent: Instance, at: Vector3, color: Color3, n: number, power: number)
	for _ = 1, count(n) do
		local s = 0.15 + math.random() * 0.35
		local p = Instance.new("Part")
		p.Size = Vector3.new(s, s * (0.6 + math.random()), s)
		p.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Color = color
		p.Material = Enum.Material.Slate
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Anchored = false
		p.Parent = parent
		local dir = Vector3.new(math.random() - 0.5, 0.6 + math.random() * 0.8, math.random() - 0.5).Unit
		p.AssemblyLinearVelocity = dir * power * (0.6 + math.random() * 0.6)
		p.AssemblyAngularVelocity =
			Vector3.new(math.random() * 20 - 10, math.random() * 20 - 10, math.random() * 20 - 10)
		later(1.6, function()
			p:Destroy()
		end)
	end
end

-- 光の柱（光の筋の絵の Beam。なければ光る円柱）
function FxVfx.pillar(parent: Instance, base: Vector3, height: number, width: number, color: Color3): Instance
	local img = Art.fx("beam")
	if img == nil then
		local p = part(parent, {
			Name = "Pillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height, width, width),
			CFrame = CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 0.2,
		})
		return p
	end
	local holder = part(
		parent,
		{ Name = "Pillar", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(base), Transparency = 1 }
	)
	local a0 = Instance.new("Attachment")
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, height, 0)
	a1.Parent = holder
	for i = 1, 2 do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.Texture = img
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureSpeed = if i == 1 then 1.5 else -0.8
		b.Width0 = width * (if i == 1 then 1 else 1.8)
		b.Width1 = width * (if i == 1 then 1 else 1.8)
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = 3
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new(if i == 1 then 0 else 0.5)
		b.Parent = holder
	end
	return holder
end

-- 少し開いたふたの口の真ん中（宝箱からの相対。x は左右）。大きく開くほど、手前のふちから箱の中へ寄る
function FxVfx.mouth(seam: Vector3, lid: number, x: number): Vector3
	local open = math.sin(math.rad(math.clamp(lid, 0, 90))) * seam.Z * 2
	local depth = math.clamp(lid / 45, 0, 1) * 0.65
	return Vector3.new(x, seam.Y + open * 0.45 * (1 - depth), -seam.Z * (1 - depth))
end

-- 宝箱の口からあふれる光線。毎フレーム宝箱に付いて動く。戻り値で消す
--   root   宝箱の位置（底の中心。-Z が手前）
--   lid    ふたの角度（度）
--   seam   合わせ目：X＝半幅、Y＝高さ、Z＝半分の奥行き
--   peek   true＝少しだけ開いた口から手前へ（ふたを突き抜けない）、false＝開いた口から上と奥へ
function FxVfx.lidRays(
	parent: Instance,
	root: () -> CFrame,
	lid: () -> number,
	seam: Vector3,
	color: Color3,
	n: number,
	length: number,
	peek: boolean
): () -> ()
	local holder =
		part(parent, { Name = "LidRays", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = root(), Transparency = 1 })
	local img = Art.fx("beam")
	local rows: { { a0: Attachment, a1: Attachment, beam: Beam, u: number, dir: Vector3 } } = {}
	for i = 1, n do
		local u = (i - 0.5) / n * 2 - 1 -- 口の左端から右端へ
		local ang = math.rad(70 * u)
		local dir = if peek
			then Vector3.new(u * 1.3, 0.35 + 0.25 * (1 - math.abs(u)), -0.6).Unit * length
			-- 上と奥（カメラと反対の側）へ。手前へ向けるとカードを突き抜けて見える
			else Vector3.new(math.sin(ang) * length, math.cos(ang) * length * 0.8 + 1, length * 0.45)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent = holder
		a1.Parent = holder
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.Texture = img or ""
		b.TextureSpeed = 2
		b.Width0 = 0.3
		b.Width1 = 1.6 + math.random() * 1.2
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = 4
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		b.Parent = holder
		table.insert(rows, { a0 = a0, a1 = a1, beam = b, u = u, dir = dir })
	end
	local function place()
		holder.CFrame = root()
		for _, r in rows do
			local from = if peek
				then FxVfx.mouth(seam, lid(), r.u * seam.X * 0.92)
				else Vector3.new(r.u * seam.X * 0.8, seam.Y - 0.05, 0)
			r.a0.Position = from
			r.a1.Position = from + r.dir
		end
	end
	place()
	local alive = true
	local follow = RunService.PreRender:Connect(place)
	task.spawn(function()
		while alive and holder.Parent do
			for _, r in rows do
				r.beam.Width1 = 1.2 + math.random() * 1.8
			end
			task.wait(0.05)
		end
		follow:Disconnect()
	end)
	return function()
		alive = false
		follow:Disconnect()
		holder:Destroy()
	end
end

-- 画面の集中線（GUI。holder の上に一瞬）
function FxVfx.speedLines(holder: Instance, color: Color3?, dur: number?)
	local img = Art.fx("speed")
	if img == nil or Motion.reduced() then
		return
	end
	local t = dur or 0.45
	local l = new("ImageLabel", {
		Name = "SpeedLines",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.6, 1.6),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundTransparency = 1,
		Image = img,
		ImageColor3 = color or Color3.new(1, 1, 1),
		ImageTransparency = 0.15,
		ZIndex = 4,
		Parent = holder,
	}) :: ImageLabel
	tween(l, t, { ImageTransparency = 1, Size = UDim2.fromScale(1.25, 1.25), Rotation = math.random(-8, 8) })
	later(t + 0.05, function()
		l:Destroy()
	end)
end

-- 画面全体の閃光（GUI）。1秒3回まで（D-145）。「点滅を減らす」なら弱く
local lastFlash = 0
function FxVfx.screenFlash(holder: Instance, color: Color3, strength: number)
	if os.clock() - lastFlash < 0.34 then
		return
	end
	lastFlash = os.clock()
	local k = if Motion.reduced() then strength * 0.3 else strength
	local f = new("Frame", {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BackgroundTransparency = 1 - math.clamp(k, 0, 1),
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = holder,
	})
	tween(f, 0.35, { BackgroundTransparency = 1 })
	later(0.4, function()
		f:Destroy()
	end)
end

-- 格闘ゲーム風の火花の筋（速さの向きに伸びる鋭い火花）
function FxVfx.hitSparks(parent: Instance, at: CFrame, color: Color3, n: number, speed: number)
	local a = FxVfx.anchor(parent, at)
	local e = FxVfx.emitter(a, "streak", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, color),
		}),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) }),
		Squash = NumberSequence.new(-1.2),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.15, 0.35),
		Speed = NumberRange.new(speed * 0.6, speed),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 6,
	})
	e:Emit(count(n))
	later(0.6, function()
		a:Destroy()
	end)
end

-- 衝撃の閃き（ギザギザの白い光が一瞬ふくらんで消える）。白い芯と色の外側の2枚重ね
function FxVfx.impactBurst(
	parent: Instance,
	adornee: BasePart,
	color: Color3,
	size: number,
	offset: Vector3?,
	front: number?
)
	for i, c in { color, Color3.new(1, 1, 1) } do
		local s = if i == 1 then size else size * 0.55
		local b, l = FxVfx.glow(parent, adornee, "impact", c, s, { offset = offset, z = i, front = front })
		if b and l then
			l.Rotation = math.random(0, 360)
			b.Size = UDim2.fromScale(s * 0.3, s * 0.3)
			tween(b, 0.07, { Size = UDim2.fromScale(s, s) }, Enum.EasingStyle.Quad)
			later(0.07, function()
				tween(l, 0.18, { ImageTransparency = 1, Rotation = l.Rotation + 25 })
			end)
			later(0.3, function()
				b:Destroy()
			end)
		end
	end
end

-- 衝撃のコマ（一瞬だけ画面を白黒の強い明暗にする。格闘ゲームの「インパクトフレーム」）。点滅の数え方は screenFlash と共通
local Lighting = game:GetService("Lighting")
function FxVfx.impactFrame()
	if Motion.reduced() or os.clock() - lastFlash < 0.34 then
		return
	end
	lastFlash = os.clock()
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "FxImpactFrame"
	cc.Saturation = -1
	cc.Contrast = 1.6
	cc.Brightness = 0.15
	cc.Parent = Lighting
	later(0.07, function()
		cc:Destroy()
	end)
end

-- 稲妻（2点の間に走る電撃。dur 秒のあいだ形を変えながら光る）
function FxVfx.lightning(parent: Instance, from: Vector3, to: Vector3, color: Color3, dur: number, width: number?)
	local img = Art.fx("lightning")
	local holder = part(
		parent,
		{ Name = "Lightning", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(from), Transparency = 1 }
	)
	local a0 = Instance.new("Attachment")
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.WorldPosition = to
	a1.Parent = holder
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Texture = img or ""
	b.TextureMode = Enum.TextureMode.Stretch
	b.FaceCamera = true
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Brightness = 5
	b.Width0 = width or 1.2
	b.Width1 = width or 1.2
	b.Segments = 12
	b.Color = ColorSequence.new(color)
	b.Parent = holder
	task.spawn(function()
		local t0 = os.clock()
		while holder.Parent and os.clock() - t0 < dur do
			b.CurveSize0 = (math.random() - 0.5) * 4
			b.CurveSize1 = (math.random() - 0.5) * 4
			b.Transparency = NumberSequence.new(math.random() * 0.4)
			task.wait(0.04)
		end
		holder:Destroy()
	end)
end

-- 気の揺らぎ（光が炎のように立ちのぼる）。止めるときは戻り値の Enabled を false に
function FxVfx.aura(parent: Instance, at: CFrame, color: Color3, size: Vector3, rate: number): ParticleEmitter
	local a = part(parent, { Name = "Aura", Size = size, CFrame = at, Transparency = 1 })
	local e = FxVfx.emitter(a, "wisp", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 2.4) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(0.6, 1.1),
		Speed = NumberRange.new(3, 6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(10, 10),
		Rate = count(rate),
		LightEmission = 0.9,
	})
	e.Enabled = true
	return e
end

-- 舞台にいつも漂うもの（火の粉・ほこりの光）。画面の情報量を足す
function FxVfx.ambient(parent: Instance, at: CFrame, color: Color3): ParticleEmitter
	local a = part(parent, { Name = "Ambient", Size = Vector3.new(30, 12, 30), CFrame = at, Transparency = 1 })
	local e = FxVfx.emitter(a, "sparkle", {
		Shape = Enum.ParticleEmitterShape.Box,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0.18),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new(0.2),
		Lifetime = NumberRange.new(3, 6),
		Speed = NumberRange.new(0.3, 1.2),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 0.4, 0),
		Rate = count(26),
		LightEmission = 1,
	})
	e.Enabled = true
	return e
end

-- 上から差す光の筋（光の柱の絵を薄く）
function FxVfx.lightShaft(parent: Instance, top: Vector3, bottom: Vector3, width: number, color: Color3)
	local img = Art.fx("beam")
	if img == nil then
		return
	end
	local holder =
		part(parent, { Name = "Shaft", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(top), Transparency = 1 })
	local a0 = Instance.new("Attachment")
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.WorldPosition = bottom
	a1.Parent = holder
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Texture = img
	b.TextureSpeed = 0.15
	b.Width0 = width * 0.5
	b.Width1 = width
	b.FaceCamera = true
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Brightness = 1
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.5, 0.75),
		NumberSequenceKeypoint.new(1, 0.95),
	})
	b.Parent = holder
end

-- 「プツッ」と電源が落ちたような暗転（ブラウン管が消えるように横線→点→真っ黒）。画面の部品も全部隠れる。
-- 戻り値の関数を呼ぶと、すぐに元へ戻す（パッと点く）
function FxVfx.powerOff(): () -> ()
	local Players = game:GetService("Players")
	local pg = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Name = "FxPowerOff"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None -- 黒は端末の欠けの所まで覆う
	gui.DisplayOrder = 1000
	gui.ResetOnSpawn = false
	local black = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Parent = gui,
	})
	local line = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = if Motion.reduced() then 0.7 else 0.1,
		BorderSizePixel = 0,
		Parent = black,
	})
	gui.Parent = pg
	tween(line, 0.07, { Size = UDim2.new(1, 0, 0, 3) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	later(0.08, function()
		tween(line, 0.08, { Size = UDim2.fromOffset(4, 3) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	later(0.17, function()
		tween(line, 0.12, { BackgroundTransparency = 1 })
	end)
	return function()
		gui:Destroy()
	end
end

return FxVfx
