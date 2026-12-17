--!strict
-- ジョブチェンジの演出「紋章の門」（D-454。絵コンテ docs/reports/JobChangeFX/storyboard.md v1.0）。
--   転生の舞台（RebirthStage）の台座とカードだけを借り、紋が砕けて空の門になり、職の武器が降りて宿る流れを再生する。
--     #1 暗転・前の紋・カードが浮く → #2 ひび3回（だんだん強く）→ #3 真っ暗 → #4 砕ける（白黒のコマ・ジングル）
--     → #5 遠い引き：空に紋章の門 → #6 門が開き武器が降りる → #7 突き立つ（色みの白で止める）
--     → #8 武器がほどけて新しい紋＋ハンコ（上位ジョブは金の輪と翼）→ #9 門が崩れ火の粉が降る
--   - 形は紋だけ（光の柱・羽根・稲妻は使わない：転生と見分ける）。前の職の色は #4 まで、そのあと新しい職の色。金は上位ジョブだけ
--   - スキルの絵（CrestTex）：床と空の魔法陣・点線の輪・吸い込む光・閃光・破片・衝撃波・横長の光・武器の光の尾・火花
--   - 触ると速まる（ctx.speed）。「点滅を減らす」（D-145）なら白黒のコマを出さず、白い止めを弱める
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Create = require("../ui/Create")
local CrestParts = require("./CrestParts")
local CrestTex = require("./CrestTex")
local FxCamera = require("../chest/FxCamera")
local FxLighting = require("../chest/FxLighting")
local FxVfx = require("../chest/FxVfx")
local Motion = require("../ui/Motion")
local RebirthStage = require("../rebirth/RebirthStage")
local Sfx = require("../audio/Sfx")

local new = Create.new
local tween = FxVfx.tween

local CrestGate = {}

export type Colors = { tint: Color3, hi: Color3 }
export type Ctx = {
	holder: Frame, -- 全画面の透明な面（白黒のコマ・白い止め・集中線を描く）
	appearanceId: string,
	fromLine: string,
	toLine: string,
	from: Colors,
	to: Colors,
	upper: boolean, -- 上位ジョブ（金の輪と翼）
	speed: () -> number,
	alive: () -> boolean,
	onJingle: () -> (), -- 紋が砕ける瞬間（ジングル）
	onReveal: () -> (), -- 新しい紋ができた瞬間（職名のハンコ）
	onOutro: () -> (), -- 引きに戻る直前（ハンコを消す）
}

local CARD_Y = RebirthStage.CARD_Y
local CREST_R = 3.1 -- カードの後ろの紋の半径
local CREST_BEHIND = 0.5 -- カードの後ろへのずれ
local GATE_Y = 24 -- 空の門の高さ（台座の上面から）
local GATE_R = 19 -- 空の門の外の輪の半径
local WEAPON_LEN = 16
local WEAPON_BEHIND = 1.3 -- 武器はカードの少し後ろへ降りる（盾は幅があるのでもっと後ろ：SHIELD_BEHIND）
local SHIELD_BEHIND = 2.6
local SHARDS = 40

-- ショット（台座の向き。-Z がカメラの側）。RebirthStage のショットに足す物
local SHOTS: { [string]: { pos: Vector3, look: Vector3, fov: number } } = {
	crest = { pos = Vector3.new(0, CARD_Y + 1.4, -13), look = Vector3.new(0, CARD_Y + 1.4, 0), fov = 50 },
	sky = { pos = Vector3.new(7, 24, -78), look = Vector3.new(0, 15, 0), fov = 60 },
	skyLow = { pos = Vector3.new(5, 19, -68), look = Vector3.new(0, 10, 0), fov = 60 },
	skyEnd = { pos = Vector3.new(10, 28, -88), look = Vector3.new(0, 14, 0), fov = 62 },
}

local function shotOf(st: RebirthStage.Stage, name: string): (CFrame, number)
	local s = SHOTS[name]
	if s == nil then
		return RebirthStage.shot(st, name)
	end
	return CFrame.lookAt(st.origin:PointToWorldSpace(s.pos), st.origin:PointToWorldSpace(s.look)), s.fov
end

-- 画面全体の白黒のコマ（彩度を抜いて明暗を強く）。秒だけ出して消す
local function monoFrame(seconds: number)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CrestImpactFrame"
	cc.Saturation = -1
	cc.Contrast = 2.2
	cc.Brightness = 0.45
	cc.Parent = Lighting
	task.delay(seconds, function()
		cc:Destroy()
	end)
end

local function blackFrame(holder: Instance, seconds: number)
	local f = new("Frame", {
		Name = "BlackFrame",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = holder,
	})
	task.delay(seconds, function()
		f:Destroy()
	end)
end

-- 色みの白で止める（#7）。hold 秒そのまま、fadeSec で冷める
local function tintedWhite(holder: Instance, color: Color3, hold: number, fadeSec: number)
	local strength = if Motion.reduced() then 0.2 else 0.8
	local f = new("Frame", {
		Name = "TintedWhite",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = CrestParts.lighten(color, 0.7),
		BackgroundTransparency = 1 - strength,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = holder,
	})
	task.delay(hold, function()
		if f.Parent then
			tween(f, fadeSec, { BackgroundTransparency = 1 })
		end
	end)
	task.delay(hold + fadeSec + 0.05, function()
		f:Destroy()
	end)
end

local function setCardVisible(card: BasePart, visible: boolean)
	card.Transparency = if visible then 0 else 1
	for _, d in card:GetDescendants() do
		if d:IsA("SurfaceGui") or d:IsA("PointLight") then
			(d :: any).Enabled = visible
		end
	end
end

local function cardColor(card: BasePart, color: Color3)
	for _, d in card:GetDescendants() do
		if d:IsA("UIStroke") or d:IsA("PointLight") then
			(d :: any).Color = color
		end
	end
end

-- 降ってくる火の粉（#9）。area の上から下へ
local function fallingEmbers(parent: Instance, at: CFrame, size: Vector3, color: Color3, seconds: number)
	local a = FxVfx.part(parent, { Name = "EmberArea", Size = size, CFrame = at, Transparency = 1 })
	local e = FxVfx.emitter(a, "sparkle", {
		Color = ColorSequence.new(CrestParts.lighten(color, 0.4), color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1) }),
		Transparency = FxVfx.fade(),
		Lifetime = NumberRange.new(2.2, 3.2),
		Speed = NumberRange.new(4, 9),
		EmissionDirection = Enum.NormalId.Bottom,
		Shape = Enum.ParticleEmitterShape.Box,
		SpreadAngle = Vector2.new(15, 15),
		Rate = FxVfx.count(160),
		Enabled = true,
	})
	task.delay(seconds, function()
		e.Enabled = false
	end)
end

function CrestGate.play(ctx: Ctx, done: () -> ())
	local reduced = Motion.reduced()
	local function k(s: number): number
		return s / math.max(1, ctx.speed())
	end
	local function wait(s: number): boolean
		if ctx.alive() then
			task.wait(k(s))
		end
		return ctx.alive()
	end
	local st = RebirthStage.open(ctx.appearanceId, ctx.from.tint, ctx.from.hi)
	local folder = st.folder
	local origin = st.origin
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local function move(name: string, s: number, ease: string?)
		local cf, fov = shotOf(st, name)
		FxCamera.move(cf, k(s), ease or "out", fov)
	end
	local function cut(name: string, extraFov: number?)
		local cf, fov = shotOf(st, name)
		FxCamera.cut(cf, fov + (extraFov or 0))
	end

	FxCamera.begin()
	FxLighting.begin()
	RebirthStage.letterbox(ctx.holder)
	cut("map")
	FxLighting.scene("dim", 0.4)

	-- カードの後ろの紋（カードの浮き沈みについていく）
	local crest = CrestParts.crest(folder, st.card.CFrame, CREST_R, ctx.from.tint, ctx.fromLine)
	CrestParts.fade(crest, 1, 0)
	local follow: CrestParts.Crest? = crest
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function()
			local c = follow
			if c then
				CrestParts.place(c, at(0, CARD_Y + st.cardLift, CREST_BEHIND))
			end
		end)
	)

	-- #0 地図から台座へ
	Sfx.play("fx_stage_in")
	move("wide", 0.5, "inOut")
	if not wait(0.45) then
		return
	end

	-- #1 暗転：前の紋が浮かび、カードが浮く。床に紋の輪が3重、粒が吸い込まれる
	FxLighting.scene("dark", 0.8)
	Sfx.play("fx_heartbeat")
	Sfx.play("fx_rumble")
	CrestParts.fade(crest, 0, k(0.5))
	move("crest", 1.6, "inOut")
	local liftValue = Instance.new("NumberValue")
	liftValue.Value = 0
	liftValue.Changed:Connect(function(v)
		st.cardLift = v
	end)
	liftValue.Parent = folder
	tween(liftValue, k(1.6), { Value = 0.9 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local floorRings: { CrestParts.Crest } = {}
	for i = 1, 3 do
		task.delay(k(0.15 * (i - 1)), function()
			if not ctx.alive() then
				return
			end
			local r = 4.2 + (i - 1) * 1.5
			local ringCf = at(0, 0.06 + i * 0.01, 0)
			local c = CrestParts.crest(folder, ringCf, r, ctx.from.tint, ctx.fromLine, {
				ringOnly = true,
				face = Enum.NormalId.Top,
				brightness = 1.6,
			})
			local full = c.part.Size
			c.part.Size = full * Vector3.new(0.2, 1, 0.2)
			tween(c.part, k(0.5), { Size = full }, Enum.EasingStyle.Quart)
			table.insert(floorRings, c)
		end)
	end
	local spin = 0
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function(dt)
			spin += dt * 0.6
			for i, c in floorRings do
				if c.part.Parent then
					c.part.CFrame = at(0, 0.06 + i * 0.01, 0)
						* CFrame.Angles(0, spin * (if i % 2 == 0 then -1 else 1), 0)
				end
			end
		end)
	)
	local suck = FxVfx.vortex(folder, at(0, CARD_Y, 0), ctx.from.hi, 7, if reduced then 30 else 80)
	-- 床の魔法陣（輪の内側で回る）と、紋のまわりで逆に回る点線の輪。光が紋へ吸い込まれる
	local floorSigil = CrestTex.disc(folder, at(0, 0.05, 0), 6.5, "jc_floor_sigil", ctx.from.tint, {
		face = Enum.NormalId.Top,
		brightness = 1.8,
	})
	CrestTex.open(floorSigil, k(0.6))
	local dashRing =
		CrestTex.disc(folder, at(0, CARD_Y, CREST_BEHIND + 0.05), CREST_R * 1.45, "jc_dash_ring", ctx.from.hi, {
			alpha = 0.45,
			brightness = 1.1,
		})
	CrestTex.open(dashRing, k(0.5))
	local spinDisc = 0
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function(dt)
			spinDisc += dt
			if floorSigil.part.Parent then
				floorSigil.part.CFrame = at(0, 0.05, 0) * CFrame.Angles(0, -spinDisc * 0.4, 0)
			end
			if dashRing.part.Parent then
				dashRing.part.CFrame = at(0, CARD_Y + st.cardLift, CREST_BEHIND + 0.05)
					* CFrame.Angles(0, 0, spinDisc * 0.9)
			end
		end)
	)
	for i = 0, 2 do
		task.delay(k(0.2 + i * 0.45), function()
			if ctx.alive() then
				CrestTex.flip(
					folder,
					at(0, CARD_Y + st.cardLift, -0.2),
					"jc_charge_in_4x4",
					4,
					ctx.from.tint,
					9,
					k(0.9)
				)
			end
		end)
	end
	if not wait(1.6) then
		return
	end

	-- #2 ひびが3回。そのたびにカメラの打ち・集中線（だんだん強く）
	for i = 1, 3 do
		CrestParts.crack(crest, i)
		Sfx.play("fx_seal_break_" .. i)
		FxCamera.punch(2 + i * 2)
		FxCamera.shake(0.12 + 0.1 * i)
		FxVfx.speedLines(ctx.holder, ctx.from.hi, 0.3)
		FxLighting.flash(0.25 * i)
		if not wait(0.37) then
			return
		end
	end

	-- #3 真っ暗：紋もカードも消え、ひびの光だけ（無音）
	suck.Enabled = false
	FxLighting.scene("black", 0.12)
	CrestParts.cracksOnly(crest)
	setCardVisible(st.card, false)
	for _, c in floorRings do
		c.part:Destroy()
	end
	table.clear(floorRings)
	floorSigil.part:Destroy()
	dashRing.part:Destroy()
	if not wait(0.3) then
		return
	end

	-- #4 砕ける：白黒のコマ → 黒 → 白黒（2フレームずつ）。かけらが画面いっぱいに飛ぶ。ジングル
	local center = at(0, CARD_Y + st.cardLift, CREST_BEHIND)
	follow = nil
	crest.part:Destroy()
	setCardVisible(st.card, true)
	FxLighting.scene("dark", 0.05)
	ctx.onJingle()
	Sfx.play("fx_seal_break_4")
	FxCamera.shake(0.85)
	FxCamera.punch(10)
	if not reduced then
		local f = 1 / 30
		monoFrame(f * 2)
		task.delay(f * 2, function()
			blackFrame(ctx.holder, f * 2)
		end)
		task.delay(f * 4, function()
			monoFrame(f * 2)
		end)
	end
	FxVfx.speedLines(ctx.holder, Color3.new(1, 1, 1), 0.5)
	-- 閃光・とげの衝撃波・細かい破片（スキルの絵）。カメラの近くで重なると真っ暗から1コマで画面が明るい塊になるので、
	-- 「点滅を減らす」なら出さない（D-145。紋のかけらは飛ぶ）
	if not reduced then
		local burstAt = center * CFrame.new(0, 0, -0.8)
		CrestTex.flip(folder, burstAt, "jc_impact_4x4", 4, CrestParts.lighten(ctx.from.hi, 0.5), 13, k(0.45))
		CrestTex.flip(folder, burstAt, "jc_shock_spiked_4x4", 4, ctx.from.hi, 20, k(0.55))
		CrestTex.flip(folder, burstAt, "jc_shatter_4x4", 4, CrestParts.lighten(ctx.from.tint, 0.3), 16, k(0.6), {
			count = 3,
			rotate = true,
		})
	end
	local shards: { WedgePart } = {}
	for i = 1, SHARDS do
		local a = (i / SHARDS) * math.pi * 2 + math.random() * 0.2
		local p = CrestParts.ringPoint(center, CREST_R * (0.6 + math.random() * 0.5), a)
		local s = CrestParts.shard(folder, CFrame.new(p), CrestParts.lighten(ctx.from.tint, 0.3))
		table.insert(shards, s)
		local dir = (p - center.Position).Unit
		local fly = p + dir * (3 + math.random() * 4.5) - center.LookVector * (math.random() * 2)
		tween(s, k(0.55), {
			CFrame = CFrame.new(fly) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
		}, Enum.EasingStyle.Quart)
	end
	if not wait(0.25) then
		return
	end

	-- #5 遠い引きに切る：かけらが新しい色になって空へ昇り、紋章の門を描く。空と地図が新しい色に染まる
	cut("sky")
	move("sky", 1.4, "out")
	FxLighting.scene("dim", 0.6)
	FxLighting.tint(ctx.to.tint, k(0.9), 0.45)
	local gateCf = at(0, GATE_Y, 0) * CFrame.Angles(math.rad(-72), 0, 0) * CFrame.Angles(0, 0, math.pi)
	for i, s in shards do
		local a = (i / #shards) * math.pi * 2
		local target = CrestParts.ringPoint(gateCf, GATE_R * (0.95 + math.random() * 0.1), a)
		task.delay(k(math.random() * 0.35), function()
			if s.Parent == nil then
				return
			end
			tween(s, k(0.35), { Color = ctx.to.hi })
			tween(
				s,
				k(0.9),
				{ CFrame = CFrame.new(target) * CFrame.Angles(0, a, 0) },
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.InOut
			)
		end)
	end
	local gates: { CrestParts.Crest } = {}
	for i, r in { GATE_R, GATE_R * 0.8, GATE_R * 0.6 } do
		task.delay(k(0.55 + (i - 1) * 0.2), function()
			if not ctx.alive() then
				return
			end
			local c = CrestParts.crest(folder, gateCf, r, ctx.to.tint, ctx.toLine, {
				ringOnly = i > 1,
				gold = ctx.upper and i == 1,
				brightness = 3,
			})
			local fullSize, fullCf = c.part.Size, c.part.CFrame
			c.part.Size = fullSize * 0.15
			tween(c.part, k(0.45), { Size = fullSize, CFrame = fullCf }, Enum.EasingStyle.Back)
			table.insert(gates, c)
		end)
	end
	-- 門の裏で回る大きな魔法陣と、外で逆に回る点線の輪（スキルの絵）
	local gateSigil =
		CrestTex.disc(folder, gateCf * CFrame.new(0, 0, 0.6), GATE_R * 1.1, "jc_gate_sigil", ctx.to.tint, {
			brightness = 2.2,
			alpha = 0.1,
		})
	local gateDash = CrestTex.disc(
		folder,
		gateCf * CFrame.new(0, 0, 0.3),
		GATE_R * 1.35,
		"jc_dash_ring",
		if ctx.upper then CrestParts.GOLD else ctx.to.hi,
		{ brightness = 2, alpha = 0.25 }
	)
	CrestTex.hide(gateSigil)
	CrestTex.hide(gateDash)
	task.delay(k(0.45), function()
		if ctx.alive() then
			CrestTex.open(gateSigil, k(0.6))
			CrestTex.open(gateDash, k(0.7))
		end
	end)
	local gateSpin = 0
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function(dt)
			gateSpin += dt * 0.35
			if gateSigil.part.Parent then
				gateSigil.part.CFrame = gateCf * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, 0, -gateSpin * 0.5)
			end
			if gateDash.part.Parent then
				gateDash.part.CFrame = gateCf * CFrame.new(0, 0, 0.3) * CFrame.Angles(0, 0, gateSpin * 0.8)
			end
			for i, c in gates do
				if i > 1 and c.part.Parent then
					local dirSign = if i == 2 then 1 else -1
					CrestParts.place(c, gateCf * CFrame.Angles(0, 0, gateSpin * dirSign))
				end
			end
		end)
	)
	if not wait(1.4) then
		return
	end
	for _, s in shards do
		tween(s, k(0.3), { Transparency = 1 })
	end

	-- #6 門が開き、職の武器が台座へまっすぐ降りる
	local gateAnchor = FxVfx.anchor(folder, gateCf)
	FxVfx.glow(folder, gateAnchor, "orb", ctx.to.hi, GATE_R * 1.1, { grow = k(0.4), alpha = 0.1 })
	FxVfx.glow(folder, gateAnchor, "flare", Color3.new(1, 1, 1), GATE_R * 0.7, { grow = k(0.3), spin = 20 })
	CrestTex.flare(folder, gateCf * CFrame.new(0, 0, -1), CrestParts.lighten(ctx.to.hi, 0.4), GATE_R * 2.6, k(0.9))
	Sfx.play("fx_pillar")
	local weapon = CrestParts.weapon(folder, ctx.toLine, ctx.to.tint, ctx.upper, WEAPON_LEN)
	local landY = if ctx.toLine == "support" then 0 else -1.2
	local behind = if ctx.toLine == "support" then SHIELD_BEHIND else WEAPON_BEHIND
	local startY = GATE_Y - 2
	weapon:PivotTo(at(0, startY, behind))
	local fall = Instance.new("NumberValue")
	fall.Value = startY
	fall.Changed:Connect(function(y)
		if weapon.Parent then
			weapon:PivotTo(at(0, y, behind))
		end
	end)
	fall.Parent = folder
	CrestTex.trail(weapon, WEAPON_LEN, 2.4, ctx.to.hi, k(0.35))
	if not wait(0.35) then
		return
	end
	move("skyLow", 0.9, "inOut")
	tween(fall, k(0.85), { Value = landY }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	if not wait(0.85) then
		return
	end

	-- #7 突き立つ：台座に切り、色みの白で止める。足もとから紋の輪が地図のテーブルへ走る
	cut("low", 6)
	move("low", 0.6, "out")
	Sfx.play("fx_shockwave")
	FxCamera.shake(1)
	FxCamera.punch(12)
	tintedWhite(ctx.holder, ctx.to.tint, k(0.4), k(0.35))
	local wave = CrestParts.crest(folder, at(0, 0.12, 0), 4, ctx.to.tint, ctx.toLine, {
		ringOnly = true,
		face = Enum.NormalId.Top,
		brightness = 3,
	})
	local waveSize = wave.part.Size
	tween(wave.part, k(0.9), { Size = waveSize * Vector3.new(12, 1, 12) }, Enum.EasingStyle.Quart)
	task.delay(k(0.35), function()
		CrestParts.erode(wave, k(0.55))
	end)
	FxVfx.hitSparks(folder, at(0, 0.5, WEAPON_BEHIND), ctx.to.hi, if reduced then 30 else 80, 45)
	-- 突き立つ所の閃光・床を走る衝撃波・火花（スキルの絵）
	if not reduced then
		CrestTex.flip(
			folder,
			at(0, 1.2, behind - 0.6),
			"jc_impact_4x4",
			4,
			CrestParts.lighten(ctx.to.hi, 0.5),
			12,
			k(0.4)
		)
	end
	CrestTex.flip(folder, at(0, 0.15, 0), "jc_shockwave_4x4", 4, ctx.to.hi, 46, k(0.7), { flat = true })
	CrestTex.flip(folder, at(0, 1.5, behind - 0.6), "jc_sparks_8x8", 8, ctx.to.hi, 14, k(0.8))
	if not wait(0.6) then
		return
	end

	-- #8 武器がほどけ、かけらがカードの後ろで新しい紋になる。止め → 職名のハンコ
	move("crest", 0.5, "out")
	CrestParts.dissolve(weapon, k(0.6))
	local newCenter = at(0, CARD_Y + st.cardLift, CREST_BEHIND)
	for i = 1, 24 do
		local from = at((math.random() - 0.5) * 1.2, math.random() * WEAPON_LEN * 0.8, WEAPON_BEHIND)
		local s = CrestParts.shard(folder, from, ctx.to.hi, 0.8)
		local a = (i / 24) * math.pi * 2
		tween(s, k(0.45), { CFrame = CFrame.new(CrestParts.ringPoint(newCenter, CREST_R, a)) }, Enum.EasingStyle.Quad)
		task.delay(k(0.5), function()
			if s.Parent then
				s:Destroy()
			end
		end)
	end
	if not wait(0.45) then
		return
	end
	local newCrest = CrestParts.crest(folder, newCenter, CREST_R, ctx.to.tint, ctx.toLine, { gold = ctx.upper })
	follow = newCrest
	local nSize = newCrest.part.Size
	newCrest.part.Size = nSize * 0.1
	tween(newCrest.part, k(0.12), { Size = nSize }, Enum.EasingStyle.Back)
	cardColor(st.card, if ctx.upper then CrestParts.GOLD else ctx.to.tint)
	FxLighting.scene("reveal", 0.3)
	FxLighting.flash(0.8)
	CrestTex.flare(folder, newCenter * CFrame.new(0, 0, -1.5), CrestParts.lighten(ctx.to.hi, 0.4), 16, k(0.8))
	FxVfx.burst(folder, at(0, CARD_Y + st.cardLift, 0), ctx.to.hi, if reduced then 30 else 70, 16, 0.5)
	if ctx.upper then
		-- 上位ジョブ：金の輪がもう1つ開き、金のかけらが背中で翼になる
		local goldRing =
			CrestParts.crest(folder, newCenter * CFrame.new(0, 0, 0.1), CREST_R * 1.25, CrestParts.GOLD, ctx.toLine, {
				ringOnly = true,
				gold = true,
			})
		local gSize = goldRing.part.Size
		goldRing.part.Size = gSize * 0.3
		tween(goldRing.part, k(0.3), { Size = gSize }, Enum.EasingStyle.Back)
		local cardCenter = at(0, CARD_Y + st.cardLift, 0)
		for _, target in CrestParts.wingTargets(cardCenter, 4.6) do
			local s = CrestParts.shard(folder, cardCenter, CrestParts.WING, 0.8)
			tween(s, k(0.5), { CFrame = target }, Enum.EasingStyle.Back)
		end
		FxCamera.shake(0.4)
	end
	if not wait(if ctx.upper then 0.6 else 0.3) then
		return
	end
	ctx.onReveal()
	if not wait(if ctx.upper then 1.4 else 0.9) then
		return
	end

	-- #9 遠い引きに戻る：空の門が崩れて火の粉が地図に降る。台座に紋の焼け跡。色が戻る
	ctx.onOutro()
	cut("skyEnd")
	for _, c in gates do
		CrestParts.erode(c, k(1.0))
	end
	CrestTex.fade(gateSigil, 1, k(0.9))
	CrestTex.fade(gateDash, 1, k(0.6))
	fallingEmbers(folder, at(0, GATE_Y, -10), Vector3.new(40, 1, 40), ctx.to.tint, k(0.8))
	local scorch = CrestParts.crest(folder, at(0, 0.07, 0), 4.4, ctx.to.tint, ctx.toLine, {
		ringOnly = true,
		face = Enum.NormalId.Top,
		brightness = 1.2,
	})
	task.delay(k(0.4), function()
		CrestParts.erode(scorch, k(0.8))
	end)
	FxLighting.tint(nil, k(1.0))
	FxLighting.scene("dim", k(1.0))
	if not wait(1.0) then
		return
	end
	done()
end

-- 3D の舞台が使えるか（地図があるか）
CrestGate.available = RebirthStage.available
CrestGate.release = RebirthStage.release

return CrestGate
