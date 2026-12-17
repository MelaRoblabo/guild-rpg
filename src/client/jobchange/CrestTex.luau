--!strict
-- ジョブチェンジの演出「紋章の門」（D-454）で、roblox-vfx スキルの絵（Images.fx の jc_*）を使う部品。
--   - 板（disc）：魔法陣・点線の輪を、Part の面に貼って回す
--   - コマ送り（flip）：閃光・破片・衝撃波・火花を、1回だけ再生する（ParticleEmitter の Flipbook）
--   - 横長の光（flare）・武器の光の尾（trail）
--   絵は白黒。色はここで付ける。どれも舞台の folder の中に作り、舞台を消せば一緒に消える。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local Art = require("../ui/Art")
local Create = require("../ui/Create")
local FxVfx = require("../chest/FxVfx")
local Motion = require("../ui/Motion")

local new = Create.new
local tween = FxVfx.tween

local CrestTex = {}

export type Disc = { part: Part, image: ImageLabel, radius: number, alpha: number }

-- 絵を貼った板。cf は板の中心、face は絵を貼る面（Front＝-Z 向き、Top＝床）
function CrestTex.disc(
	parent: Instance,
	cf: CFrame,
	radius: number,
	tex: string,
	color: Color3,
	opts: { face: Enum.NormalId?, brightness: number?, alpha: number? }?
): Disc
	local o = opts or {}
	local face = o.face or Enum.NormalId.Front
	local d = radius * 2
	local p = FxVfx.part(parent, {
		Name = "JcDisc",
		Size = if face == Enum.NormalId.Top then Vector3.new(d, 0.05, d) else Vector3.new(d, d, 0.05),
		CFrame = cf,
		Transparency = 1,
	})
	local gui = new("SurfaceGui", {
		Name = "JcDiscGui",
		Face = face,
		CanvasSize = Vector2.new(512, 512),
		LightInfluence = 0,
		Brightness = o.brightness or 2.5,
		Parent = p,
	})
	local img = new("ImageLabel", {
		Name = "Tex",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Art.fx(tex) or "",
		ImageColor3 = color,
		ImageTransparency = o.alpha or 0,
		Parent = gui,
	}) :: ImageLabel
	return { part = p, image = img, radius = radius, alpha = o.alpha or 0 }
end

-- 板を隠す（open で出す）
function CrestTex.hide(d: Disc)
	d.image.ImageTransparency = 1
end

-- 板を小さい所から開く（Back で少し行き過ぎる）。隠してあれば元の濃さへ出す
function CrestTex.open(d: Disc, seconds: number)
	local full = d.part.Size
	d.part.Size = full * Vector3.new(0.15, if full.Y < 0.1 then 1 else 0.15, 0.15)
	tween(d.part, seconds, { Size = full }, Enum.EasingStyle.Back)
	tween(d.image, seconds * 0.5, { ImageTransparency = d.alpha })
end

function CrestTex.fade(d: Disc, alpha: number, seconds: number)
	tween(d.image, seconds, { ImageTransparency = alpha })
end

-- コマ送りを1回だけ再生する。at に置き、size（スタッド）・life（秒）。flat なら床に寝かせる（上向き）
function CrestTex.flip(
	parent: Instance,
	at: CFrame,
	tex: string,
	grid: number,
	color: Color3,
	size: number,
	life: number,
	opts: { flat: boolean?, count: number?, rotate: boolean?, emission: number? }?
)
	local o = opts or {}
	local a = FxVfx.anchor(parent, at)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = Art.fx(tex) or ""
	e.FlipbookLayout = if grid == 8 then Enum.ParticleFlipbookLayout.Grid8x8 else Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Color = ColorSequence.new(color)
	e.LightEmission = o.emission or 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new(size)
	e.Lifetime = NumberRange.new(life)
	e.Speed = NumberRange.new(if o.flat then 0.01 else 0)
	e.Rotation = if o.rotate then NumberRange.new(0, 360) else NumberRange.new(0)
	e.Transparency = NumberSequence.new(0)
	e.ZOffset = 1
	if o.flat then
		e.EmissionDirection = Enum.NormalId.Top
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	end
	e.Parent = a
	e:Emit(o.count or 1)
	task.delay(life + 0.2, function()
		a:Destroy()
	end)
end

-- 横長の光（カメラを向く）。size は横の長さ（スタッド）
function CrestTex.flare(parent: Instance, at: CFrame, color: Color3, size: number, life: number)
	local strength = if Motion.reduced() then 0.5 else 0
	local a = FxVfx.anchor(parent, at)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = Art.fx("jc_flare") or ""
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.2),
		NumberSequenceKeypoint.new(0.15, size),
		NumberSequenceKeypoint.new(1, size * 0.7),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, strength),
		NumberSequenceKeypoint.new(0.4, strength),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(life)
	e.Speed = NumberRange.new(0)
	e.ZOffset = 2
	e.Parent = a
	e:Emit(1)
	task.delay(life + 0.2, function()
		a:Destroy()
	end)
end

-- 武器が引く光の尾。model の pivot（先端）から上へ length の所に、幅 width で付ける
function CrestTex.trail(model: Model, length: number, width: number, color: Color3, life: number): Trail?
	local base = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if base == nil then
		return nil
	end
	local pivot = model:GetPivot()
	local top = pivot * CFrame.new(0, length * 0.85, 0)
	local a0 = Instance.new("Attachment")
	a0.WorldCFrame = top * CFrame.new(-width / 2, 0, 0)
	a0.Parent = base
	local a1 = Instance.new("Attachment")
	a1.WorldCFrame = top * CFrame.new(width / 2, 0, 0)
	a1.Parent = base
	local t = Instance.new("Trail")
	t.Attachment0 = a0
	t.Attachment1 = a1
	t.Texture = Art.fx("jc_energy_beam") or ""
	t.TextureMode = Enum.TextureMode.Stretch
	t.Color = ColorSequence.new(color)
	t.LightEmission = 1
	t.LightInfluence = 0
	t.FaceCamera = true
	t.Lifetime = life
	t.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	t.Parent = base
	return t
end

return CrestTex
