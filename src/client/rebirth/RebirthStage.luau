--!strict
-- 転生の演出の 3D の舞台（D-322 ③）。宝箱の開封と同じ場所（地図のテーブルの端の台座：D-321）に、顔のカードを浮かべる。
--   流れ（約6秒。触ると速まる）：
--     1. 静けさ：台座の上に前の顔のカード。青白い魔法陣がゆっくり回る。
--     2. 溜め：魔法陣が速まり、光の粒が吸い込まれ、稲妻がカードへ走る。カメラが寄り、揺れが強まる。
--     3. 呑み込む：光の柱がカードを包み、画面が白く閃く。カードが速く回り、横を向いた瞬間に新しい顔へ替わる。
--     4. 生まれ変わる：衝撃波・火花・羽根・閃きの光。カメラの寄りと画角の打ち。
--     5. 余韻：新しい顔のカードがゆっくり回って正面で止まる。
--   - 顔を残したとき・ユニークは顔は替わらず、同じ流れで光だけ（変化を見せる形。当たり外れは煽らない：D-322 ⑧）。
--   - 色は転生の青白（魂）から、生まれ変わる瞬間に金。宝箱の期待の色（金の濃淡）の段は使わない。
--   - カメラ・光・エフェクトは宝箱の部品（FxCamera・FxLighting・FxVfx）を使う。「点滅を減らす」（D-145）に従う。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Components = require("../ui/Components")
local Create = require("../ui/Create")
local CutInBoard = require("../chest/CutInBoard")
local FxCamera = require("../chest/FxCamera")
local FxLighting = require("../chest/FxLighting")
local FxVfx = require("../chest/FxVfx")
local Motion = require("../ui/Motion")
local Portrait = require("../ui/Portrait")
local Sfx = require("../audio/Sfx")

local new = Create.new
local part = FxVfx.part

local RebirthStage = {}

local STAGE_OFFSET = 26 -- 地図の右端から外へ（宝箱の舞台と同じ）
local SOUL = Color3.fromRGB(150, 210, 255) -- 魂の青白
local SOUL_HI = Color3.fromRGB(220, 240, 255)
local GOLD = Color3.fromRGB(255, 214, 110)
local WHITE = Color3.new(1, 1, 1)
local FACE_BRIGHTNESS = 1.3 -- 顔の絵の明るさ（場面を暗くした分は毎フレーム戻す：FxLighting.guiBrightness）
local CARD_Y = 4.6 -- カードの中心の高さ（台座の上面から）

export type Ctx = {
	holder: Frame, -- 全画面の透明な面（集中線・閃光・帯を描く）
	from: string, -- 前の顔
	to: string, -- 新しい顔（顔を残したときは from と同じ）
	speed: () -> number,
	alive: () -> boolean,
	-- ジョブチェンジ（D-453）で使うときだけ：
	tint: Color3?, -- 溜めの色（省略時は魂の青白）。新しい職の系統の色
	tintHi: Color3?, -- 溜めの明るい色
	short: boolean?, -- 短い版（約4秒）
	onReveal: (() -> ())?, -- 弾ける瞬間（職名のハンコを押す）
}

export type Stage = {
	folder: Folder,
	origin: CFrame,
	card: BasePart,
	cardSpin: number,
	cardLift: number,
	circleSpeed: number,
	conns: { RBXScriptConnection },
}

local stage: Stage? = nil
local generation = 0
local stopCharge: (() -> ())? = nil -- 溜めの音（ループ）

local function endCharge()
	if stopCharge then
		stopCharge()
		stopCharge = nil
	end
end

local function mapTop(): (Vector3, Vector3)
	local map = Workspace:FindFirstChild("MAP")
	if map and map:IsA("BasePart") then
		return map.Position + Vector3.new(0, map.Size.Y / 2, 0), map.Size
	end
	return Vector3.new(0, 5, 0), Vector3.new(180, 1, 180)
end

function RebirthStage.available(): boolean
	return Workspace:FindFirstChild("MAP") ~= nil
end

-- 顔のカード（表も裏も同じ顔。回っている途中で替える）
local function setFace(card: BasePart, appearanceId: string)
	local img = Portrait.image(appearanceId) or ""
	for _, g in card:GetDescendants() do
		if g:IsA("ImageLabel") and g.Name == "Face" then
			g.Image = img
		end
	end
end

local function makeCard(folder: Folder, origin: CFrame, appearanceId: string, hi: Color3, base: Color3): BasePart
	local card = part(folder, {
		Name = "FaceCard",
		Size = Vector3.new(3.4, 3.8, 0.12),
		CFrame = origin * CFrame.new(0, CARD_Y, 0),
		Color = Color3.fromRGB(30, 26, 22),
		Material = Enum.Material.SmoothPlastic,
	})
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
		gui.Face = face
		gui.CanvasSize = Vector2.new(340, 380)
		gui.LightInfluence = 0
		gui.Brightness = FACE_BRIGHTNESS
		gui.Parent = card
		local bg = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(40, 34, 28),
			Parent = gui,
		}) :: Frame
		Components.stroke(hi, 10).Parent = bg
		CutInBoard.backlight(bg, base, 1) -- 顔の後ろから光が当たっている地
		new("ImageLabel", {
			Name = "Face",
			ZIndex = 3,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			Parent = bg,
		})
	end
	local light = Instance.new("PointLight")
	light.Name = "CardLight"
	light.Range = 12
	light.Brightness = 1.5
	light.Color = base
	light.Parent = card
	setFace(card, appearanceId)
	return card
end

-- plain：魔法陣・光の筋・漂う光の粒を置かない（台座とカードだけ。ジョブチェンジの紋章の門：D-454）
local function buildStage(from: string, tint: Color3, tintHi: Color3, plain: boolean?): Stage
	local top, size = mapTop()
	local origin = CFrame.new(top + Vector3.new(size.X / 2 + STAGE_OFFSET, 2.2, 0)) * CFrame.Angles(0, math.rad(90), 0)
	local folder = Instance.new("Folder")
	folder.Name = "RebirthStage"
	part(folder, {
		Name = "Table",
		Size = Vector3.new(40, 2, 40),
		CFrame = origin * CFrame.new(0, -3.2, 0),
		Color = Color3.fromRGB(70, 44, 28),
		Material = Enum.Material.WoodPlanks,
	})
	part(folder, {
		Name = "PedestalBase",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 11, 11),
		CFrame = origin * CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(78, 74, 70),
		Material = Enum.Material.Basalt,
	})
	part(folder, {
		Name = "Pedestal",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 9, 9),
		CFrame = origin * CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(112, 104, 96),
		Material = Enum.Material.Marble,
	})
	part(folder, {
		Name = "PedestalRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.13, 9.3, 9.3),
		CFrame = origin * CFrame.new(0, -0.075, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(150, 180, 210),
		Material = Enum.Material.Metal,
	})
	local st: Stage = {
		folder = folder,
		origin = origin,
		card = makeCard(folder, origin, from, tintHi, tint),
		cardSpin = 0,
		cardLift = 0,
		circleSpeed = 12,
		conns = {},
	}
	-- 魔法陣（台座の上で回る）と、上から差す光の筋・漂う光の粒
	local circle: Part? = nil
	if not plain then
		circle = FxVfx.floor(folder, origin * CFrame.new(0, 0.05, 0), "rune", tint, 8.6, 0.6)
		FxVfx.ambient(folder, origin * CFrame.new(0, 5, 0), tint)
		for i = -1, 1 do
			FxVfx.lightShaft(
				folder,
				origin:PointToWorldSpace(Vector3.new(i * 7, 26, 6)),
				origin:PointToWorldSpace(Vector3.new(i * 2, 0, 0)),
				6,
				tintHi
			)
		end
	end
	local spotHolder = FxVfx.anchor(folder, origin * CFrame.new(0, 18, -4) * CFrame.Angles(math.rad(-70), 0, 0))
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 38
	spot.Range = 34
	spot.Brightness = 1.4
	spot.Color = tintHi
	spot.Shadows = true
	spot.Parent = spotHolder
	folder.Parent = Workspace
	local faces: { SurfaceGui } = {}
	for _, g in st.card:GetChildren() do
		if g:IsA("SurfaceGui") then
			table.insert(faces, g)
		end
	end
	local angle = 0
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function(dt)
			angle += math.rad(st.circleSpeed) * dt
			if circle then
				circle.CFrame = origin * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, angle, 0)
			end
			local bright = FxLighting.guiBrightness(FACE_BRIGHTNESS)
			for _, g in faces do
				g.Brightness = bright
			end
			local bob = math.sin(os.clock() * 1.6) * 0.15
			st.card.CFrame = origin
				* CFrame.new(0, CARD_Y + bob + st.cardLift, 0)
				* CFrame.Angles(0, math.rad(st.cardSpin), 0)
			local cam = Workspace.CurrentCamera
			if cam then
				local d = (cam.CFrame.Position - st.card.Position).Magnitude
				FxLighting.focus(d, math.max(5, d * 0.45))
			end
		end)
	)
	return st
end

local function cleanup(st: Stage)
	for _, c in st.conns do
		c:Disconnect()
	end
	st.folder:Destroy()
end

-- 値を時間をかけて動かす（NumberValue 経由）
local function animate(from: number, to: number, seconds: number, style: Enum.EasingStyle, set: (number) -> ())
	local v = Instance.new("NumberValue")
	v.Value = from
	local conn = v.Changed:Connect(set)
	local t = TweenService:Create(v, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), { Value = to })
	t.Completed:Connect(function()
		conn:Disconnect()
		v:Destroy()
	end)
	t:Play()
end

-- ショット（origin の向き。-Z がカメラの側）
local SHOTS: { [string]: { pos: Vector3, look: Vector3, fov: number } } = {
	map = { pos = Vector3.new(0, 30, -40), look = Vector3.new(0, 2, 0), fov = 60 },
	wide = { pos = Vector3.new(0, 7, -17), look = Vector3.new(0, CARD_Y - 1, 0), fov = 55 },
	front = { pos = Vector3.new(0, CARD_Y + 0.4, -10), look = Vector3.new(0, CARD_Y, 0), fov = 48 },
	low = { pos = Vector3.new(-1.5, 1.2, -8), look = Vector3.new(0, CARD_Y + 1, 0), fov = 58 },
	close = { pos = Vector3.new(0.3, CARD_Y + 0.6, -9.5), look = Vector3.new(0, CARD_Y + 0.4, 0), fov = 42 },
	high = { pos = Vector3.new(0, 18, -7), look = Vector3.new(0, 2, 0), fov = 62 },
	orbitR = { pos = Vector3.new(6, CARD_Y + 1.6, -6), look = Vector3.new(0, CARD_Y, 0), fov = 46 },
}

local function shot(st: Stage, name: string): (CFrame, number)
	local s = SHOTS[name]
	return CFrame.lookAt(st.origin:PointToWorldSpace(s.pos), st.origin:PointToWorldSpace(s.look)), s.fov
end

local function letterbox(holder: Frame)
	for _, isTop in { true, false } do
		local bar = new("Frame", {
			Name = "Letterbox",
			AnchorPoint = Vector2.new(0, if isTop then 0 else 1),
			Position = UDim2.fromScale(0, if isTop then 0 else 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = holder,
		})
		FxVfx.tween(bar, 0.3, { Size = UDim2.fromScale(1, 0.12) })
	end
end

-- ほかの演出（ジョブチェンジの紋章の門：D-454）が舞台だけを借りるとき。前の舞台を片付けて、台座とカードを建てる。
--   片付けは release。カードの位置は st.cardLift・st.cardSpin で動かす
function RebirthStage.open(from: string, tint: Color3, tintHi: Color3): Stage
	generation += 1
	endCharge()
	local old = stage
	if old then
		cleanup(old)
	end
	local st = buildStage(from, tint, tintHi, true)
	stage = st
	return st
end

RebirthStage.CARD_Y = CARD_Y
RebirthStage.letterbox = letterbox

-- ショットの位置と画角（origin の向き。-Z がカメラの側）
function RebirthStage.shot(st: Stage, name: string): (CFrame, number)
	return shot(st, name)
end

-- 演出を再生する。終わったら done（舞台は残す。片付けは release）
function RebirthStage.play(ctx: Ctx, done: () -> ())
	generation += 1
	endCharge()
	local old = stage
	if old then
		cleanup(old)
	end
	-- 新しい顔の絵を先に読み込む（回っている途中で替えたときに黒くならないように）
	task.spawn(function()
		local ids = {}
		for _, id in { ctx.from, ctx.to } do
			local img = Portrait.image(id)
			if img then
				local probe = Instance.new("ImageLabel")
				probe.Image = img
				table.insert(ids, probe)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(ids)
		end)
	end)
	local soul = ctx.tint or SOUL -- この再生の溜めの色（ジョブチェンジは職の系統の色：D-453）
	local soulHi = ctx.tintHi or SOUL_HI
	local short = ctx.short == true
	local st = buildStage(ctx.from, soul, soulHi)
	stage = st
	local reduced = Motion.reduced()
	local changed = ctx.from ~= ctx.to
	local function wait(s: number)
		if ctx.alive() then
			task.wait(s / math.max(1, ctx.speed()))
		end
	end
	local function move(name: string, s: number, ease: string?)
		local cf, fov = shot(st, name)
		FxCamera.move(cf, s / math.max(1, ctx.speed()), ease or "out", fov)
	end
	local function cardAt(y: number): CFrame
		return st.origin * CFrame.new(0, y, 0)
	end
	FxCamera.begin()
	FxLighting.begin()
	letterbox(ctx.holder)
	local cf0, fov0 = shot(st, "map")
	FxCamera.cut(cf0, fov0)
	FxLighting.scene("dim", 0.4)

	-- 1. 静けさ
	move("wide", if short then 0.6 else 1.0, "inOut")
	wait(if short then 0.6 else 1.1)
	if not ctx.alive() then
		return
	end

	-- 2. 溜め：魔法陣が速まり、光が吸い込まれ、稲妻が走る
	FxLighting.scene("dark", 0.8)
	stopCharge = Sfx.loop("rebirth_charge_loop")
	move("front", 1.6, "inOut")
	animate(12, 220, 1.6, Enum.EasingStyle.Quad, function(v)
		st.circleSpeed = v
	end)
	animate(0, 0.6, 1.6, Enum.EasingStyle.Sine, function(v)
		st.cardLift = v
	end)
	local vortex = FxVfx.vortex(st.folder, cardAt(CARD_Y), soul, 7, if reduced then 30 else 90)
	local aura = FxVfx.aura(st.folder, st.origin * CFrame.new(0, 0.5, 0), soul, Vector3.new(7, 0.5, 7), 40)
	FxVfx.spinFloor(st.folder, st.origin * CFrame.new(0, 0.12, 0), "rune", soulHi, 12, -40, 0.5)
	local light = st.card:FindFirstChild("CardLight") :: PointLight?
	for i = 1, if short then 3 else 5 do
		if not ctx.alive() then
			endCharge()
			return
		end
		local a = i * 1.3
		local from = st.origin:PointToWorldSpace(Vector3.new(math.cos(a) * 4.2, 0.2, math.sin(a) * 4.2))
		FxVfx.lightning(st.folder, from, st.card.Position, soulHi, 0.18, 0.12 + 0.03 * i)
		Sfx.play("rebirth_lightning")
		FxCamera.shake(0.08 + 0.06 * i)
		if light then
			light.Brightness = 1.5 + i * 0.8
		end
		wait(0.3)
	end

	-- 3. 呑み込む：光の柱・白い閃き・速い回転。横を向いた瞬間に顔を替える
	endCharge()
	local pillar = FxVfx.pillar(st.folder, st.origin.Position, 30, 5, soulHi)
	Sfx.play("fx_pillar")
	FxVfx.screenFlash(ctx.holder, WHITE, if reduced then 0.3 else 0.85)
	FxLighting.flash(1)
	FxCamera.punch(8)
	FxCamera.shake(0.7)
	FxVfx.speedLines(ctx.holder, soulHi, 0.5)
	vortex.Enabled = false
	local spinTime = 1.1 / math.max(1, ctx.speed())
	animate(0, 360 * 5, spinTime, Enum.EasingStyle.Quad, function(v)
		st.cardSpin = v
	end)
	-- 4回半ほど回ったところ（横を向く）で替える
	task.delay(spinTime * 0.55, function()
		if changed and ctx.alive() then
			setFace(st.card, ctx.to)
		end
	end)
	move("low", spinTime, "out")
	wait(1.1)
	if not ctx.alive() then
		return
	end

	-- 4. 生まれ変わる：衝撃波・火花・羽根・閃き。色は金へ。光の柱は消す（カードの前を横切らない）
	pillar:Destroy()
	st.cardSpin = 0
	for _, s in st.card:GetDescendants() do
		if s:IsA("UIStroke") then
			s.Color = GOLD
		end
	end
	if light then
		light.Color = GOLD
		light.Brightness = 5
	end
	aura.Color = ColorSequence.new(GOLD)
	FxLighting.scene("reveal", 0.3)
	FxVfx.impactFrame()
	FxVfx.impactBurst(st.folder, st.card, GOLD, 9, nil, 1.5)
	Sfx.play("rebirth_reveal")
	FxVfx.shockwave(st.folder, st.origin * CFrame.new(0, 0.1, 0), GOLD, 20, 0.8)
	Sfx.play("fx_shockwave")
	FxVfx.ringUp(st.folder, cardAt(CARD_Y + st.cardLift), GOLD, 6, 0.5)
	FxVfx.hitSparks(st.folder, cardAt(CARD_Y + st.cardLift), GOLD, if reduced then 30 else 80, 50)
	FxVfx.burst(st.folder, cardAt(CARD_Y + st.cardLift), soulHi, if reduced then 30 else 80, 26, 0.7)
	FxVfx.feathers(st.folder, st.origin * CFrame.new(0, 14, 0), GOLD, if reduced then 20 else 50, 14)
	Sfx.play("fx_feathers")
	FxVfx.glow(st.folder, st.card, "rays", GOLD, 14, { spin = 25, dur = 2.4, grow = 0.4, front = -5, alpha = 0.3 })
	FxCamera.punch(10)
	FxCamera.shake(0.9)
	local cfc, fovc = shot(st, "close")
	FxCamera.cut(cfc, fovc + 8)
	if ctx.onReveal then
		ctx.onReveal()
	end
	FxCamera.move(cfc, 0.5 / math.max(1, ctx.speed()), "out", fovc)
	animate(st.circleSpeed, 18, 1.5, Enum.EasingStyle.Quad, function(v)
		st.circleSpeed = v
	end)
	wait(1.0)

	-- 5. 余韻：ゆっくり回って正面で止まる（短い版は省く）
	if short then
		if ctx.alive() then
			done()
		end
		return
	end
	move("orbitR", 1.2, "inOut")
	animate(0, 360, 1.2, Enum.EasingStyle.Sine, function(v)
		st.cardSpin = v
	end)
	wait(1.3)
	st.cardSpin = 0
	if ctx.alive() then
		done()
	end
end

-- 舞台を片付けてカメラと光を戻す（演出の画面を閉じたとき）
function RebirthStage.release()
	endCharge()
	local gen = generation
	task.delay(0.12, function()
		if gen ~= generation then
			return
		end
		local st = stage
		stage = nil
		if st then
			cleanup(st)
		end
		FxCamera.finish(0.6)
		FxLighting.finish(0.6)
	end)
end

return RebirthStage
