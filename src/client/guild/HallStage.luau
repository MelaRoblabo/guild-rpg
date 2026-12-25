--!strict
-- ギルドの模型（S-20）：地図の上のギルドの街から土台が浮き上がって広がり、その上に建物が乗って、屋根が開く。
--   - 建物は、読み終わったのを確かめてから乗せる（粗い形や穴のあいた形を見せない）。土台は床のすぐ下に残す。
--   - 模型は Studio に置いた ReplicatedStorage/MapModels/GuildHall（正面が +Z、足もとの中心が PrimaryPart）。
--       Building・Lights・Scaffold＝いつも出す / Roof＝開くと持ち上がって消える / Nora・Spots・Stands
--       Grow_<拡張の種類>/1..n＝拡張の段。買った段まで出す（1番目は初めからある物）
--       Spots/<場所>＝押せる範囲の見えない箱。中の Attachment「Tag」が札の止まる点
--       Stands/1..n＝待機中の冒険者の駒が立つ所
--       メッシュの RenderFidelity は Precise にする（Automatic だと粗い形に替わり、壁や床に穴があく。コードからは変えられない）
--   - 冒険者の人形は MapModels/GuildPawns の職業の系統ごと（warrior・scout・mage・support）
--   - カメラは開封演出の部品（FxCamera）を使う。地図の頭上の札もその間は消える。
--   - 画面の札とボタンは screens/guild/GuildHall。ここは 3D だけ。ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FxCamera = require("../chest/FxCamera")
local MapAmbience = require("../hub/MapAmbience")
local Motion = require("../ui/Motion")
local Root = require("../ui/Root")
local World3D = require("../hub/World3D")

local HallStage = {}

export type Pawn = { uid: string, line: string }
export type Look = { levels: { [string]: number }, pawns: { Pawn } }

local LIFT = 9 -- 地図から浮かせる高さ（隣のダンジョンの模型に隠れないように）
local START_SCALE = 0.5 -- 閉じるとき、街の大きさまで縮む
local FOV = 34
local PITCH = math.rad(38)
local TURN = math.rad(10) -- 真正面から少し横へ回る
local LOOK_Y = 1.6 -- 見る高さ（模型の足もとから）
local HALF_W, HALF_H = 9.4, 8.2 -- 画面に収める幅と高さの半分
local T = {
	pad = 0.5, -- 土台が浮き上がって広がる
	drop = 0.45, -- 建物が土台へ下りる
	camera = 1.05,
	roof = 0.75,
	lightAt = 0.05,
	lightGap = 0.07,
	ready = 0.45, -- 建物が乗ってから、札を出すまで
	close = 0.5,
}
-- 土台：建物の台（階段を除く）と同じ広さ。床のすぐ下に収まる
local PAD_SIZE, PAD_AT = Vector3.new(14.9, 0.42, 13), Vector3.new(0, 0.23, -0.5)
local PAD_START = 0.2 -- 街の大きさから広がる
local DROP, DROP_SCALE = 9, 0.72 -- 建物が現れる高さと大きさ
-- 乗るまで、建物を土台の裏に隠しておく大きさ。小さすぎると、質感の画像が粗いまま届く
local HIDE_SCALE = 0.42
local HIDE_AT = Vector3.new(0, -3.2, -1.2) -- カメラから見て土台の陰に入る位置
local PAD_LIGHT = 3 -- 建物が乗るまで土台を照らす明るさ（隣の模型の影で黒くならないように）
local LAND_SHAKE = 0.25 -- 乗った瞬間の画面の揺れ（小さく）
local LOAD_CAP = 5 -- 読み終わらなくても、この秒で乗せる
-- 開ききったあとの見回し：放っておくとゆっくり左右に振れ、指で回す・広げて寄ることもできる
local SWAY, SWAY_SECONDS = math.rad(8), 18 -- 振れ幅（片側）と1往復の時間
local REST = 3 -- 触ったあと、また振れ始めるまで
local YAW_MAX = math.rad(55)
local PITCH_MIN, PITCH_MAX = math.rad(22), math.rad(60)
local ZOOM_MIN = 0.45 -- いちばん寄ったときの距離の割合（1＝全体が入る）
local PAN_MAX = 7 -- 寄ったときに見る点を動かせる幅
-- 上に別の画面を重ねたとき：その場所へ寄って止まる（背景でそのあたりが見える）
local FOCUS_ZOOM = 0.5
local ABOVE_PANEL = Vector2.new(0, 0.33) -- 一覧の面の上の帯
local BESIDE_CARD = Vector2.new(-0.09, -0.02) -- 冒険者の詳細の、カードと面の間
local FOCUS_SPEED, HAND_SPEED = 4, 12 -- 目標へ追いつく速さ（寄る・戻る／指の操作）
local FOCUS_SECONDS = 1.6 -- 寄りきったら止める（画面の裏で動かし続けない）
local ROOF_UP = CFrame.new(0, 3.4, -3.2) * CFrame.Angles(math.rad(-10), 0, 0)

type Stage = {
	model: Model,
	pad: Model,
	padK: number, -- 土台の広がり（1＝建物の台と同じ）
	landed: boolean, -- 建物が土台に乗った（乗り始めた）
	base: CFrame,
	scale: number,
	roof: { { part: BasePart, at: CFrame } },
	roofK: number,
	lights: { { light: PointLight, bulb: BasePart, full: number } },
	pawns: { [string]: { model: BasePart, stand: BasePart } },
	town: { { part: BasePart, t: number } },
	shown: { [string]: number },
	exposure: number,
	yaw: number, -- 指で回した角度（目標）
	pitch: number,
	zoom: number,
	pan: Vector3, -- 見る点のずれ（模型の向きで）
	shift: Vector2, -- 寄った場所を画面の真ん中からずらす割合（右・上）
	now: { yaw: number, pitch: number, zoom: number, pan: Vector3, shift: Vector2 }, -- 目標へなめらかに追いつく今の値
	phase: number, -- 振れの進み
	focus: Vector3?, -- 寄っている場所（模型の向きで。nil は寄っていない）
	settle: number, -- 寄る動きの残りの秒
	speed: number,
	ready: boolean, -- 開ききった
	rest: number, -- また振れ始めるまでの残りの秒
}
local stage: Stage? = nil
local seq = 0

local function template(): Model?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	local m = models and models:FindFirstChild("GuildHall")
	return if m and m:IsA("Model") and m.PrimaryPart then m else nil
end

local function pawnModels(): Instance?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	return models and models:FindFirstChild("GuildPawns")
end

-- 模型とギルドの場所があるか（なければ画面は今までの絵を敷く）
function HallStage.available(): boolean
	return template() ~= nil and World3D.guild() ~= nil
end

-- 同じメッシュと画像の組につき1つだけ
local function uniqueMeshes(): { MeshPart }
	local list: { MeshPart }, seen: { [string]: boolean } = {}, {}
	for _, root in { template() :: Instance?, pawnModels() } do
		for _, d in if root then (root :: Instance):GetDescendants() else {} do
			if d:IsA("MeshPart") then
				local key = d.MeshId .. d.TextureID
				if not seen[key] then
					seen[key] = true
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

local loaded = false
local function load()
	if not loaded then
		pcall(ContentProvider.PreloadAsync, ContentProvider, uniqueMeshes())
		loaded = true
	end
end

-- 土台：石の台と、その上の土の面。質感は建物の台に近い色
local function makePad(): Model
	local pad = Instance.new("Model")
	pad.Name = "HallPad"
	local function slab(name: string, material: Enum.Material, color: Color3)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Material = material
		p.Color = color
		p.Parent = pad
	end
	slab("Stone", Enum.Material.Slate, Color3.fromRGB(150, 132, 110))
	slab("Ground", Enum.Material.Ground, Color3.fromRGB(186, 146, 102))
	local lamp = Instance.new("Part")
	lamp.Name = "Lamp"
	lamp.Anchored = true
	lamp.CanCollide, lamp.CanQuery, lamp.CanTouch = false, false, false
	lamp.Transparency = 1
	lamp.Size = Vector3.one * 0.2
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 160)
	light.Range = 11 -- 下の地図には届かない
	light.Brightness = PAD_LIGHT
	light.Shadows = false
	light.Parent = lamp
	lamp.Parent = pad
	return pad
end

-- 模型の部品を先に読む。読んだだけでは描く準備まで進まないので、ごく小さく、ほぼ透明にしてギルドの街に置く。
--   準備ができたら地図の下へ移す（描かないが、場面に残すので捨てられない）。
--   建物の1つだけは街に残す：SurfaceAppearance の画像は、画面に描かれている間しか手もとに残らない
local WARM_SECONDS = 8
function HallStage.warm()
	if template() == nil then
		return
	end
	while World3D.guild() == nil do
		task.wait(0.2)
	end
	load()
	local guild = World3D.guild() :: BasePart
	local at = guild.Position + Vector3.new(0, guild.Size.Y / 2, 0)
	local bits: { MeshPart } = {}
	local kept = false
	for _, src in uniqueMeshes() do
		local bit = src:Clone()
		bit.Name = "HallWarm"
		bit.Size = bit.Size.Unit * 0.4
		bit.Position = at
		bit.Transparency = 0.98
		bit.CastShadow = false
		bit.Parent = Workspace
		if not kept and bit:FindFirstChildOfClass("SurfaceAppearance") and src:FindFirstAncestor("Building") then
			kept = true
		else
			table.insert(bits, bit)
		end
	end
	-- 土台の質感（素材の画像も、描かれるまで来ない）
	local pad = makePad()
	pad.Name = "HallWarm"
	for _, p in pad:GetChildren() do
		if p.Name == "Lamp" then
			p:Destroy()
		elseif p:IsA("BasePart") then
			p.Size = Vector3.one * 0.3
			p.Position = at - Vector3.new(0, 1, 0)
			p.Transparency = 0.98
			p.CastShadow = false
		end
	end
	pad.Parent = Workspace
	task.wait(WARM_SECONDS)
	for _, bit in bits do
		bit.Position = at - Vector3.new(0, 60, 0)
	end
end

-- 土台の広がり（k）と、浮き上がり（up：0＝地図の上、1＝浮いた高さ）
local function setPad(s: Stage, k: number, up: number)
	s.padK = k
	local at = s.base * CFrame.new(PAD_AT * Vector3.new(k, 1, k) - Vector3.new(0, LIFT * (1 - up), 0))
	local stone, ground = s.pad:FindFirstChild("Stone") :: BasePart, s.pad:FindFirstChild("Ground") :: BasePart
	stone.Size = Vector3.new(PAD_SIZE.X * k, PAD_SIZE.Y, PAD_SIZE.Z * k)
	stone.CFrame = at
	ground.Size = Vector3.new(math.max(0.1, PAD_SIZE.X * k - 0.7), 0.04, math.max(0.1, PAD_SIZE.Z * k - 0.7))
	ground.CFrame = at * CFrame.new(0, PAD_SIZE.Y / 2, 0)
	local lamp = s.pad:FindFirstChild("Lamp") :: BasePart?
	if lamp then
		lamp.CFrame = at * CFrame.new(0, 3.5, 0)
		local light = lamp:FindFirstChildOfClass("PointLight")
		if light and not s.landed then
			light.Brightness = PAD_LIGHT * math.clamp(up, 0, 1) ^ 4 -- 低いうちは地図を照らしてしまう
		end
	end
end

local function backOut(x: number): number
	local c = 1.2
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
end

local function setRoof(s: Stage, k: number)
	s.roofK = k
	local ratio = s.model:GetScale() / s.scale -- 縮んでいる途中でも、建物の上に合わせる
	local at = s.model:GetPivot()
	local lift = CFrame.new():Lerp(ROOF_UP, k)
	local fade = math.clamp((k - 0.3) / 0.6, 0, 1) -- 上に残って中や題字を隠さないように、離れたら消す
	for _, r in s.roof do
		local cf = lift * r.at
		r.part.CFrame = at * (cf.Rotation + cf.Position * ratio)
		r.part.LocalTransparencyModifier = fade
		r.part.CastShadow = fade < 0.5
	end
end

local function setTown(s: Stage, alpha: number)
	for _, t in s.town do
		t.part.LocalTransparencyModifier = alpha
	end
end

-- 段の物を出す。pop なら、増えた段の物が小さい所から組み上がる
local function applyLevels(s: Stage, levels: { [string]: number }, pop: boolean)
	for _, g in s.model:GetChildren() do
		local kind = string.match(g.Name, "^Grow_(.+)$")
		if kind then
			local level = levels[kind] or 1
			local before = s.shown[kind] or 0
			s.shown[kind] = level
			for _, m in g:GetChildren() do
				local n = tonumber(m.Name) or 0
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") then
						d.LocalTransparencyModifier = if n <= level then 0 else 1
						d.CastShadow = n <= level
					end
				end
				if pop and n <= level and n > before and m:IsA("Model") and not Motion.reduced() then
					task.spawn(function()
						local full, at = m:GetScale(), m:GetPivot()
						local t = 0
						while t < 1 and m.Parent do
							t = math.min(1, t + RunService.Heartbeat:Wait() / 0.6)
							m:ScaleTo(full * math.max(0.05, backOut(t)))
							m:PivotTo(at + Vector3.new(0, (1 - t) * 1.6, 0))
						end
					end)
				end
			end
		end
	end
end

local function placePawns(s: Stage, pawns: { Pawn })
	for _, p in s.pawns do
		p.model:Destroy()
	end
	table.clear(s.pawns)
	local stands, figures = s.model:FindFirstChild("Stands"), pawnModels()
	if stands == nil or figures == nil then
		return
	end
	local ratio = s.model:GetScale() / s.scale
	for i, p in pawns do
		local stand = stands:FindFirstChild(tostring(i)) :: BasePart?
		local src = figures:FindFirstChild(p.line) :: BasePart?
		if stand == nil then
			break
		end
		if src then
			local c = src:Clone()
			c.Name = "Pawn"
			c.Size = src.Size * ratio
			-- 立つ向きを少しずつ変える（同じ人形が並んでも、そろって見えないように）
			local turn = math.rad((i * 47) % 70 - 35)
			c.CFrame = stand.CFrame
				* CFrame.new(0, c.Size.Y / 2 - stand.Size.Y / 2, 0)
				* CFrame.Angles(0, math.pi + turn, 0)
			c.Parent = s.model
			s.pawns[p.uid] = { model = c, stand = stand }
		end
	end
end

-- 進み（0〜1）を毎フレーム渡す
local function run(my: number, seconds: number, draw: (k: number) -> ())
	local t = 0
	while t < 1 do
		t = if seconds <= 0 then 1 else math.min(1, t + RunService.Heartbeat:Wait() / seconds)
		if my ~= seq then
			return
		end
		draw(t)
	end
end

local function cleanup(s: Stage)
	setTown(s, 0)
	s.model:Destroy()
	s.pad:Destroy()
	MapAmbience.pinFocus(nil)
	Lighting.ExposureCompensation = s.exposure
end

-- 今の角度・寄りのカメラの位置と、見る点。幅と高さの両方が入る距離（端末の縦横の比で決める）
local function shotOf(s: Stage, cam: Camera): (CFrame, Vector3)
	local n = s.now
	local view = cam.ViewportSize
	local fov = if Motion.reduced() then (70 + FOV) / 2 else FOV
	local half = math.tan(math.rad(fov) / 2)
	local dist = math.max(HALF_W / (half * (view.X / math.max(1, view.Y))) + 4, HALF_H / half) * n.zoom
	local yaw = TURN + n.yaw + SWAY * math.sin(s.phase)
	local at = (s.base * CFrame.new(n.pan + Vector3.new(0, LOOK_Y, 0))).Position
	local dir = s.base:VectorToWorldSpace(
		Vector3.new(math.sin(yaw) * math.cos(n.pitch), math.sin(n.pitch), math.cos(yaw) * math.cos(n.pitch))
	)
	local h = 2 * dist * half
	local w = h * view.X / math.max(1, view.Y)
	return CFrame.lookAt(at + dir * dist, at) * CFrame.new(-n.shift.X * w, -n.shift.Y * h, 0), at
end

-- 毎フレーム（ギルドの画面が一番上にある間だけ画面から呼ぶ）
function HallStage.orbit(dt: number)
	local s, cam = stage, Workspace.CurrentCamera
	if s == nil or cam == nil then
		return
	end
	FxCamera.begin() -- 上に重ねた画面の演出（転生・転職）が地図へ返していたら、取り直す
	s.rest = math.max(0, s.rest - dt)
	if s.rest <= 0 and s.focus == nil and not Motion.reduced() then
		s.phase += dt * 2 * math.pi / SWAY_SECONDS
	end
	local n = s.now
	local k = if Motion.reduced() then 1 else 1 - math.exp(-dt * s.speed)
	n.yaw += (s.yaw - n.yaw) * k
	n.pitch += (s.pitch - n.pitch) * k
	n.zoom += ((if s.focus then FOCUS_ZOOM else s.zoom) - n.zoom) * k
	n.pan = n.pan:Lerp(s.focus or s.pan, k)
	n.shift = n.shift:Lerp(if s.focus then s.shift else Vector2.zero, k)
	local shot, at = shotOf(s, cam)
	FxCamera.cut(shot, if Motion.reduced() then nil else FOV)
	cam.CFrame = shot -- 同じフレームの札の位置とそろえる
	MapAmbience.pinFocus(at, 9)
end

-- 寄る動き。ギルドの画面が上に隠れている間は orbit が呼ばれないので、ここで止まるまで進める
local moving = false
local function settle(s: Stage)
	if moving or not s.ready then
		return
	end
	moving = true
	task.spawn(function()
		while stage == s and s.focus and s.settle > 0 do
			local dt = RunService.RenderStepped:Wait()
			if stage == s and s.focus and s.ready then
				s.settle -= dt
				HallStage.orbit(dt)
			end
		end
		moving = false
	end)
end

local function focusAt(world: Vector3, shift: Vector2)
	local s = stage
	if s then
		s.focus = s.base:PointToObjectSpace(world) - Vector3.new(0, LOOK_Y, 0)
		s.shift = shift
		s.settle, s.speed = FOCUS_SECONDS, FOCUS_SPEED
		settle(s)
	end
end

-- 場所（Spots の名前）へ寄る。under＝画面の下のほうを一覧の面が覆う画面：場所を上の見えている帯へ出す
function HallStage.focus(id: string, under: boolean?)
	local s = stage
	local spots = s and s.model:FindFirstChild("Spots")
	local box = spots and spots:FindFirstChild(id) :: BasePart?
	local home = template()
	if s and box and home then
		-- 開く途中は模型が縮んでいるので、元の模型の中の位置から求める
		local at = home:GetPivot():PointToObjectSpace(((home :: any).Spots[id] :: BasePart).Position)
		focusAt(s.base:PointToWorldSpace(at), if under then ABOVE_PANEL else Vector2.zero)
	end
end

-- 待機中の冒険者の人形へ寄る
function HallStage.focusPawn(uid: string)
	local s = stage
	local p = s and s.pawns[uid]
	if p then
		focusAt(p.stand.Position + Vector3.new(0, 0.7, 0), BESIDE_CARD)
	end
end

-- ギルドの画面に戻った：元の見え方へ引く
function HallStage.unfocus()
	local s = stage
	if s and s.focus then
		s.focus = nil
		s.speed = FOCUS_SPEED
		s.rest = 1
	end
end

-- 模型が開いているか（上に重ねる画面は、開いていれば背景の絵を敷かずに模型を透かす）
function HallStage.isOpen(): boolean
	return stage ~= nil
end

-- 指・マウスで回す（画面の幅に対する割合）
function HallStage.turn(dx: number, dy: number)
	local s = stage
	if s then
		s.rest, s.speed = REST, HAND_SPEED
		s.yaw = math.clamp(s.yaw - dx * math.rad(130), -YAW_MAX, YAW_MAX)
		s.pitch = math.clamp(s.pitch + dy * math.rad(90), PITCH_MIN, PITCH_MAX)
	end
end

-- 寄る・引く（ratio < 1 で寄る）。画面のその点の下にある場所が、指の下に残るように見る点をずらす
function HallStage.zoom(ratio: number, screenPos: Vector2)
	local s, cam = stage, Workspace.CurrentCamera
	if s == nil or cam == nil then
		return
	end
	s.rest, s.speed = REST, HAND_SPEED
	local zoom = math.clamp(s.zoom * ratio, ZOOM_MIN, 1)
	local ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
	local from, dir = s.base:PointToObjectSpace(ray.Origin), s.base:VectorToObjectSpace(ray.Direction)
	if dir.Y < -0.05 then
		local hit = from + dir * ((LOOK_Y - from.Y) / dir.Y)
		local flat = Vector3.new(hit.X, 0, hit.Z)
		s.pan = flat + (s.pan - flat) * (zoom / s.zoom)
	end
	s.zoom = zoom
	-- 引ききったら真ん中へ戻る
	local reach = PAN_MAX * (1 - zoom) / (1 - ZOOM_MIN)
	if s.pan.Magnitude > reach then
		s.pan = if reach <= 0 then Vector3.zero else s.pan.Unit * reach
	end
end

-- 開く。開ききったら onReady（札を出す）
function HallStage.open(look: Look, onReady: () -> ())
	local src, guild, cam = template(), World3D.guild(), Workspace.CurrentCamera
	if src == nil or guild == nil or cam == nil then
		onReady()
		return
	end
	seq += 1
	local my = seq
	local old = stage
	if old then
		cleanup(old) -- 閉じる途中でまた開いた
	end
	FxCamera.begin()
	local model = src:Clone()
	-- 正面を、今のカメラの側へ向ける（カメラを大きく回さずに済む）
	local flat = cam.CFrame.Position - guild.Position
	local yaw = math.atan2(flat.X, flat.Z)
	local ground = Vector3.new(guild.Position.X, guild.Position.Y - guild.Size.Y / 2, guild.Position.Z)
	local base = CFrame.new(ground + Vector3.new(0, LIFT, 0)) * CFrame.Angles(0, yaw, 0)
	local s: Stage = {
		model = model,
		pad = makePad(),
		padK = 0,
		landed = false,
		base = base,
		scale = model:GetScale(),
		roof = {},
		roofK = 0,
		lights = {},
		pawns = {},
		town = {},
		shown = {},
		exposure = Lighting.ExposureCompensation,
		yaw = 0,
		pitch = PITCH,
		zoom = 1,
		pan = Vector3.zero,
		shift = Vector2.zero,
		now = { yaw = 0, pitch = PITCH, zoom = 1, pan = Vector3.zero, shift = Vector2.zero },
		phase = 0,
		rest = 0,
		focus = nil,
		settle = 0,
		speed = HAND_SPEED,
		ready = false,
	}
	stage = s
	for _, d in guild:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(s.town, { part = d, t = d.Transparency })
		end
	end
	local pivot = model:GetPivot()
	local roof = model:FindFirstChild("Roof")
	for _, d in if roof then roof:GetDescendants() else {} do
		if d:IsA("BasePart") then
			table.insert(s.roof, { part = d, at = pivot:ToObjectSpace(d.CFrame) })
		end
	end
	local bulbs = model:FindFirstChild("Lights")
	for _, b in if bulbs then bulbs:GetChildren() else {} do
		local l = b:FindFirstChildOfClass("PointLight")
		if b:IsA("BasePart") and l then
			table.insert(s.lights, { light = l, bulb = b, full = l.Brightness })
			l.Brightness = 0
		end
	end
	table.sort(s.lights, function(a, b)
		return (a.bulb:GetAttribute("Order") or 0) < (b.bulb:GetAttribute("Order") or 0)
	end)
	local function finish()
		s.ready = true
		if s.focus then
			settle(s) -- 開いている途中に、もう次の画面が重なっていた
		end
		onReady()
	end
	applyLevels(s, look.levels, false)
	placePawns(s, look.pawns)
	local quick = Motion.reduced()
	setPad(s, if quick then 1 else PAD_START, if quick then 1 else 0)
	s.pad.Parent = Workspace
	-- 乗るまでは土台の裏に隠して、描く準備だけ進める
	local function tuck()
		local k = math.clamp(s.padK, 0.05, 1)
		model:ScaleTo(s.scale * HIDE_SCALE * k)
		model:PivotTo(s.pad:FindFirstChild("Stone").CFrame * CFrame.new(HIDE_AT * k))
	end
	tuck()
	model.Parent = Workspace
	-- 読み終わるまで待つ。先読み（warm）が済んでいればすぐ返る
	local function waitLoaded()
		if loaded then
			return
		end
		task.spawn(load)
		local t = 0
		while not loaded and t < LOAD_CAP and my == seq do
			t += task.wait()
		end
		task.wait(0.3) -- 届いた形と画像が画面に出るまで
	end

	local shot, at = shotOf(s, cam)
	MapAmbience.pinFocus(at, 9)

	FxCamera.move(shot, if quick then 0 else T.camera, "inOut", FOV)
	if quick then
		setTown(s, 1)
		task.spawn(function()
			waitLoaded()
			task.wait(0.1)
			if my ~= seq then
				return
			end
			s.landed = true;
			(s.pad:FindFirstChild("Lamp") :: Instance):Destroy()
			model:ScaleTo(s.scale)
			model:PivotTo(base)
			setRoof(s, 1)
			for _, l in s.lights do
				l.light.Brightness = l.full
			end
			finish()
		end)
		return
	end
	task.spawn(function()
		run(my, T.pad, function(k)
			setPad(s, PAD_START + (1 - PAD_START) * backOut(k), 1 - (1 - k) ^ 3)
			tuck()
			setTown(s, math.min(1, k * 3))
		end)
		waitLoaded()
		if my ~= seq then
			return
		end
		s.landed = true
		run(my, T.drop, function(k)
			model:ScaleTo(s.scale * (DROP_SCALE + (1 - DROP_SCALE) * (1 - (1 - k) ^ 2)))
			model:PivotTo(base + Vector3.new(0, DROP * (1 - k * k), 0))
			setRoof(s, 0)
		end)
		if my ~= seq then
			return
		end
		FxCamera.shake(LAND_SHAKE)
		local lamp = s.pad:FindFirstChild("Lamp")
		local light = lamp and lamp:FindFirstChildOfClass("PointLight")
		if light then
			TweenService:Create(light, TweenInfo.new(0.6), { Brightness = 0 }):Play()
		end
		for i, l in s.lights do
			task.delay(T.lightAt + T.lightGap * i, function()
				if my == seq then
					TweenService:Create(l.light, TweenInfo.new(0.35), { Brightness = l.full }):Play()
				end
			end)
		end
		task.delay(T.ready, function()
			if my == seq then
				finish()
			end
		end)
		run(my, T.roof, function(k)
			setRoof(s, 1 - (1 - k) ^ 3)
		end)
	end)
end

-- 拡張を買った・待機の人が変わった
function HallStage.update(look: Look)
	local s = stage
	if s then
		applyLevels(s, look.levels, true)
		placePawns(s, look.pawns)
	end
end

-- 閉じる：屋根が戻り、街の大きさへ縮んで地図に下りる。カメラは地図へ返す
function HallStage.close()
	local s = stage
	if s == nil then
		return
	end
	seq += 1
	local my = seq
	s.ready = false
	s.focus = nil
	local seconds = if Motion.reduced() then 0 else T.close
	FxCamera.finish(seconds)
	MapAmbience.pinFocus(nil)
	local from, wide = s.roofK, s.padK
	-- 建物が下りている途中で閉じたら、今の高さと大きさから縮む
	local size0, high = s.model:GetScale(), s.model:GetPivot().Y - s.base.Y
	local lamp = s.pad:FindFirstChild("Lamp")
	local light = lamp and lamp:FindFirstChildOfClass("PointLight")
	if s.landed and light then
		TweenService:Create(light, TweenInfo.new(seconds * 0.4), { Brightness = 0 }):Play()
	end
	task.spawn(function()
		run(my, seconds, function(k)
			local e = k * k
			setPad(s, wide * (1 - (1 - START_SCALE) * e), 1 - e)
			if s.landed then
				s.model:ScaleTo(size0 + (s.scale * START_SCALE - size0) * e)
				s.model:PivotTo(s.base + Vector3.new(0, high * (1 - e) - LIFT * e, 0))
				setRoof(s, from * (1 - math.min(1, k * 2.2)))
			else
				-- まだ乗っていない：土台だけ戻る
				s.model:ScaleTo(s.scale * 0.02)
				s.model:PivotTo((s.pad:FindFirstChild("Stone") :: BasePart).CFrame * CFrame.new(0, -0.1, 0))
			end
			setTown(s, 1 - math.max(0, k * 3 - 2))
		end)
		if my == seq then
			cleanup(s)
			stage = nil
		end
	end)
end

-- 3D の位置 → 画面の位置（基準の単位）
local function toCanvas(p: Vector3): Vector2
	local cam = Workspace.CurrentCamera :: Camera
	local v = cam:WorldToViewportPoint(p)
	local inset = game:GetService("GuiService"):GetGuiInset()
	return (Vector2.new(v.X, v.Y) - inset - Root.canvas.AbsolutePosition) / math.max(Root.frame.scale, 0.01)
end

-- 場所の札の止まる点と、押せる範囲（左上・右下）
function HallStage.spot(id: string): (Vector2?, Vector2?, Vector2?)
	local s = stage
	local spots = s and s.model:FindFirstChild("Spots")
	local box = spots and spots:FindFirstChild(id) :: BasePart?
	if box == nil then
		return nil, nil, nil
	end
	local b = box :: BasePart
	local tag = b:FindFirstChild("Tag") :: Attachment?
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	for _, x in { -0.5, 0.5 } do
		for _, y in { -0.5, 0.5 } do
			for _, z in { -0.5, 0.5 } do
				local p = toCanvas((b.CFrame * CFrame.new(b.Size * Vector3.new(x, y, z))).Position)
				lo, hi = lo:Min(p), hi:Max(p)
			end
		end
	end
	return toCanvas(if tag then tag.WorldPosition else b.Position), lo, hi
end

-- 駒の頭の上の画面の位置
function HallStage.pawnPoint(uid: string): Vector2?
	local s = stage
	local p = s and s.pawns[uid]
	return if p then toCanvas(p.stand.Position + Vector3.new(0, 1.5, 0)) else nil
end

return HallStage
