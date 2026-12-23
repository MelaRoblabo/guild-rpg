--!strict
-- 3D マップのイベントの物：旅の商人（D-274）とレイドボス（D-275）とレアダンジョンの水晶の祠（D-304）。
--   見本は Studio で作った模型（ReplicatedStorage.MapModels の MerchantCaravan・RaidBossShadow・RareCrystalShrine）。
--   出ている間だけ地図の上の場所に置く。
--   - 商人：Game.query.merchantPresence。頭上の札＝待っている「Leaves in 2:31」／向かっている＝パーティの顔＋「Arrives in 0:12」／
--     着いている＝パーティの顔＋「Shopping」。
--   - レイドボス：Game.query.raidPresence。頭上の札＝出発できる間「Leaves in 2:31」／3分間の後に向かっているパーティがいれば
--     その顔＋「Arrives in」、着いて戦っている間（D-423）はその顔＋「Back in」。討伐したら去る。
--   - レアダンジョン（D-304）：出発できる3分間と、パーティが向かっている・中にいる間（帰り道に入るまで）。馬車は祠へ向かう。
--     頭上の札＝出発できる間「Leaves in 2:31」、3分間の後は「Back in」（最初に帰るパーティまで）。向かっている・中にいるパーティがいればその顔。
--     祠のまわりの宝石（Orbit の Crystal1〜）は浮いてゆっくり回る。
--   - 残り30秒から警告の色。札か物を触ると開く（World3D の onMerchant・onRaid）。
--   - 出てくるとき・去るときは、煙がふわっと立ち、物が膨らんで現れる／しぼんで消える。
--     水晶の祠だけは別の動き（D-304）：地面に金の魔法陣が広がって祠がせり上がり、去るときは宝石が光の粒になって散って沈む。
--   マップの GUI の印（旧 EventMarker）は出さない。予告の間も印は出さない（商人・レイドボス・水晶の祠：D-274・D-275・D-304）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Raid = require("@game/ReplicatedStorage/Core/Raid")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local PartyIcon = require("../ui/PartyIcon")
local Hints = require("../tutorial/Hints")
local Interrupts = require("../tutorial/Interrupts")
local Session = require("../Session")
local Sfx = require("../audio/Sfx")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")
local Fmt = require("../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local EventWorld = {}

local POP_SECONDS = 0.45 -- 膨らんで現れる・しぼんで消える長さ
local MIN_SCALE = 0.05
local BOARD_LIFT = 2.5 -- 物のいちばん上から札までの高さ
-- 見本の模型の名前
local MODEL_NAME = {
	merchant = "MerchantCaravan",
	smith = "SmithForge", -- 伝説の鍛冶屋（D-484）
	raid = "RaidBossShadow",
	rareDungeon = "RareCrystalShrine",
}
local RISE_SECONDS = 1.1 -- 水晶の祠がせり上がる長さ（D-304）
local SINK_SECONDS = 0.8 -- 水晶の祠が沈む長さ
local CIRCLE_SECONDS = 1.6 -- 魔法陣が広がって消えるまで
local ORBIT_SPEED = 0.6 -- 宝石が回る速さ（ラジアン／秒）
local GOLD = Color3.fromRGB(255, 214, 120) -- 魔法陣の金
local GEM = Color3.fromRGB(176, 150, 255) -- 宝石の光の粒
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local ENDING_SECONDS = master.K.mapEventEndingSeconds

type Crystal = { part: BasePart, angle: number, radius: number, height: number }

type Entry = {
	kind: string,
	slot: number,
	model: Model,
	board: BillboardGui,
	anchor: Part,
	phase: string,
	leaving: boolean,
	crystals: { Crystal }, -- 水晶の祠のまわりの宝石（D-304）。ほかの物は空
	core: BasePart?, -- 宝石が回る中心（水晶の祠の本体）
	stopPulse: (() -> ())?, -- 着いたのにまだ店を開いていない間、札が脈打つ（D-503）
}

local templates: { [string]: Model } = {}
local folder: Folder? = nil
local boardParent: Instance? = nil
local placeFor: ((placeId: string) -> BasePart?)? = nil
local groundY: (() -> number)? = nil
local facing: (() -> Vector3?)? = nil
local onOpen: ((kind: string, eventSlot: number) -> ())? = nil
local entries: { [string]: Entry } = {} -- "種類:時間帯" → 物
local opened: { [string]: boolean } = {} -- 着いたあとに店を開いた商人・鍛冶屋（D-503）
local leavingCrystals: { { crystals: { Crystal }, core: BasePart, t0: number } } = {} -- 散っていく宝石（D-304）
local first = true -- 最初の表示（読み込んだときから出ている物）は演出なし
local ENDING_TICKS = 3 -- 締め切り間近の時計の刻みは3回まで

-- 物が新しく出たとき（読み込んだときから出ている物は除く）。カメラを寄せるのに使う（D-427）
EventWorld.onAppear = nil :: ((kind: string, eventSlot: number) -> ())?
-- パーティが商人のところに着いた（向かっている → 買い物中。読み込んだときから着いている物は除く）。カメラを寄せる（D-432）
EventWorld.onArrive = nil :: ((kind: string, eventSlot: number) -> ())?
local endingTicks: { [Entry]: { n: number, sec: number } } = {} -- 物ごとの刻んだ回数と、最後に刻んだ残り秒

local function clock(s: number): string
	s = math.max(0, math.ceil(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- 煙をふわっと立てる（at：地図の上の足もと）
local function puff(at: Vector3, size: number)
	local f = folder
	if f == nil then
		return
	end
	local p: Part = new("Part", {
		Name = "MerchantPuff",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(size, 1, size),
		Position = at + Vector3.new(0, 0.5, 0),
		Parent = f,
	})
	local smoke: ParticleEmitter = new("ParticleEmitter", {
		Texture = SMOKE_TEXTURE,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(226, 212, 188), Color3.fromRGB(170, 150, 124)),
		LightEmission = 0.05,
		LightInfluence = 0.6,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.18),
			NumberSequenceKeypoint.new(1, size * 0.5),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.6, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(size * 0.25, size * 0.55),
		SpreadAngle = Vector2.new(180, 30),
		Acceleration = Vector3.new(0, size * 0.25, 0),
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Disc,
		Parent = p,
	})
	local spark: ParticleEmitter = new("ParticleEmitter", {
		Texture = SPARK_TEXTURE,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(255, 222, 150)),
		LightEmission = 0.7,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.04),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(size * 0.3, size * 0.7),
		SpreadAngle = Vector2.new(180, 60),
		Acceleration = Vector3.new(0, -size * 0.2, 0),
		EmissionDirection = Enum.NormalId.Top,
		Parent = p,
	})
	local reduced = Motion.reduced()
	smoke:Emit(if reduced then 8 else 22)
	if not reduced then
		spark:Emit(10)
	end
	task.delay(2, function()
		p:Destroy()
	end)
end

-- レイドボスのまわりにいつも出す気配（足もとを這う暗い瘴気・昇る赤い火の粉・赤い光）。
-- 見本の模型（パッケージ）の中身に頼ると、模型の差し替えで消えてしまったので、コードで付ける（D-275）。
-- 模型の子に置くので、膨らむ・しぼむ（Model:ScaleTo）と一緒に大きさが変わり、模型と一緒に消える
local RAID_MIASMA = Color3.fromRGB(150, 40, 110)
local RAID_EMBER = Color3.fromRGB(255, 92, 60)
local function raidAura(model: Model, base: Vector3, width: number, height: number)
	local reduced = Motion.reduced()
	local p: Part = new("Part", {
		Name = "RaidAura",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(width * 0.9, 0.2, width * 0.9),
		Position = base + Vector3.new(0, 0.15, 0),
		Parent = model,
	})
	new("ParticleEmitter", {
		Name = "Miasma",
		Texture = SMOKE_TEXTURE,
		Color = ColorSequence.new(RAID_MIASMA, Color3.fromRGB(60, 10, 50)),
		LightEmission = 0.6,
		LightInfluence = 0.3,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, width * 0.22),
			NumberSequenceKeypoint.new(1, width * 0.45),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(2.2, 3.4),
		Rate = if reduced then 12 else 30,
		Speed = NumberRange.new(width * 0.03, width * 0.08),
		SpreadAngle = Vector2.new(180, 10),
		Acceleration = Vector3.new(0, height * 0.04, 0),
		Drag = 1,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20),
		EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		Parent = p,
	})
	new("ParticleEmitter", {
		Name = "Embers",
		Texture = SPARK_TEXTURE,
		Color = ColorSequence.new(Color3.fromRGB(255, 170, 90), RAID_EMBER),
		LightEmission = 0.8,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, width * 0.06),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(1.2, 2),
		Rate = if reduced then 0 else 20,
		Speed = NumberRange.new(height * 0.2, height * 0.4),
		SpreadAngle = Vector2.new(25, 25),
		Acceleration = Vector3.new(0, height * 0.05, 0),
		Drag = 0.5,
		EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Disc,
		Parent = p,
	})
	new("PointLight", {
		Color = RAID_EMBER,
		Brightness = 2.5,
		Range = math.max(width, height) * 1.2,
		Shadows = false,
		Parent = p,
	})
end

-- 膨らむ／しぼむ（from → to の大きさ）。終わったら done
-- from・to は見本の大きさに対する割合（見本は Studio で拡大してあるので、ScaleTo には見本の倍率を掛ける）
local function scaleModel(model: Model, from: number, to: number, done: (() -> ())?)
	local t0 = os.clock()
	local base = model:GetAttribute("BaseScale") :: number?
	if base == nil then
		base = model:GetScale()
		model:SetAttribute("BaseScale", base)
	end
	local b = base :: number
	model:ScaleTo(b * math.max(from, MIN_SCALE))
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / POP_SECONDS, 0, 1)
		-- 現れるときは少し行き過ぎて戻る（back out）、消えるときはなめらかに
		local e = if to > from then 1 + 2.2 * (k - 1) ^ 3 + 1.2 * (k - 1) ^ 2 else k * k
		if model.Parent then
			model:ScaleTo(b * math.max(from + (to - from) * e, MIN_SCALE))
		end
		if k >= 1 then
			conn:Disconnect()
			if done then
				done()
			end
		end
	end)
end

-- 水晶の祠の足もとの金の魔法陣（D-304）：広がって回り、薄れて消える
local function magicCircle(at: Vector3, size: number)
	local f = folder
	if f == nil then
		return
	end
	local d = size * 1.25
	local p: Part = new("Part", {
		Name = "RareCircle",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(d, 0.05, d),
		Position = at + Vector3.new(0, 0.08, 0),
		Parent = f,
	})
	local gui: SurfaceGui = new("SurfaceGui", {
		Face = Enum.NormalId.Top,
		CanvasSize = Vector2.new(400, 400),
		LightInfluence = 0,
		Brightness = 2,
		Parent = p,
	})
	local BASE = { 0.94, 0.72, 0.52 } -- 外の輪・内の輪・菱形の大きさ
	local rings: { Frame } = {}
	for i, scale in BASE do
		local square = i == 3
		local children: { Instance } = { new("UIStroke", { Color = GOLD, Thickness = if i == 1 then 10 else 6 }) }
		if not square then
			table.insert(children, Components.corner(999))
		end
		rings[i] = new("Frame", {
			Name = "Ring" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(scale, scale),
			BackgroundTransparency = 1,
			Rotation = if square then 45 else 0,
			[CHILDREN] = children,
			Parent = gui,
		})
	end
	local reduced = Motion.reduced()
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / CIRCLE_SECONDS, 0, 1)
		local grow = math.clamp(k / 0.3, 0, 1)
		local scale = 1 - (1 - grow) ^ 3
		local fade = math.clamp((k - 0.55) / 0.45, 0, 1)
		for i, r in rings do
			r.Size = UDim2.fromScale(BASE[i] * scale, BASE[i] * scale)
			if not reduced then
				r.Rotation = (if i == 3 then 45 else 0) + (if i == 2 then -1 else 1) * k * 90
			end
			local st = r:FindFirstChildOfClass("UIStroke")
			if st then
				st.Transparency = fade
			end
		end
		if k >= 1 then
			conn:Disconnect()
			p:Destroy()
		end
	end)
end

-- 青紫の光の粒が弾ける（水晶の祠が去るとき：D-304）
local function shatter(at: Vector3, size: number)
	local f = folder
	if f == nil then
		return
	end
	local p: Part = new("Part", {
		Name = "RareShatter",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(size * 0.6, size * 0.6, size * 0.6),
		Position = at,
		Parent = f,
	})
	local spark: ParticleEmitter = new("ParticleEmitter", {
		Texture = SPARK_TEXTURE,
		Enabled = false,
		Color = ColorSequence.new(GEM, GOLD),
		LightEmission = 0.9,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.07),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(size * 0.4, size * 0.9),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, size * 0.15, 0),
		Drag = 2,
		Shape = Enum.ParticleEmitterShape.Sphere,
		Parent = p,
	})
	spark:Emit(if Motion.reduced() then 12 else 40)
	task.delay(2, function()
		p:Destroy()
	end)
end

-- 模型を上下に動かす（from → to。1 が地面の上に立った位置、0 が depth だけ下）。終わったら done
local function slide(
	model: Model,
	rest: CFrame,
	depth: number,
	from: number,
	to: number,
	seconds: number,
	done: (() -> ())?
)
	local t0 = os.clock()
	model:PivotTo(rest - Vector3.new(0, depth * (1 - from), 0))
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		-- せり上がるときは少し行き過ぎて戻る、沈むときはだんだん速く
		local e = if to > from then 1 + 2.2 * (k - 1) ^ 3 + 1.2 * (k - 1) ^ 2 else k * k
		if model.Parent then
			model:PivotTo(rest - Vector3.new(0, depth * (1 - (from + (to - from) * e)), 0))
		end
		if k >= 1 then
			conn:Disconnect()
			if done then
				done()
			end
		end
	end)
end

-- 宝石を祠のまわりに回す（毎フレーム）。spread：散る割合（0＝回っているだけ、1＝散りきった）
local function placeCrystals(core: BasePart, crystals: { Crystal }, t: number, spread: number)
	local c = core.Position
	for i, cr in crystals do
		local a = cr.angle + t * ORBIT_SPEED
		local r = cr.radius * (1 + spread * 1.6)
		local h = cr.height + math.sin(t * 1.8 + i) * 0.3 + spread * 2
		cr.part.CFrame = CFrame.new(c.X + math.cos(a) * r, c.Y + h, c.Z + math.sin(a) * r)
			* CFrame.Angles(0, -a + t * 1.5, math.rad(12))
		cr.part.Transparency = 0.1 + 0.9 * spread
	end
end

-- 頭上の札（触ると開く）
local function makeBoard(anchor: Part, kind: string, eventSlot: number): BillboardGui
	local b: BillboardGui = new("BillboardGui", {
		Name = if kind == "raid"
			then "RaidBoard"
			elseif kind == "rareDungeon" then "RareBoard"
			elseif kind == "smith" then "SmithBoard"
			else "MerchantBoard",
		Adornee = anchor,
		AlwaysOnTop = true,
		Active = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- 子を親の上に描く（既定の Global では札の下地が文字を隠す）
		Size = UDim2.fromOffset(280, 64),
		SizeOffset = Vector2.new(0, 0.5),
		Parent = boardParent,
	})
	local btn: TextButton = new("TextButton", {
		Name = "Open",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = b,
	})
	btn:SetAttribute("Sfx", "map_tap_object") -- 地図の物を触った音（D-393）
	btn.Activated:Connect(function()
		if onOpen then
			(onOpen :: (string, number) -> ())(kind, eventSlot)
		end
	end)
	local icon = PartyIcon.make(48)
	icon.LayoutOrder = 1
	icon.Visible = false
	icon.Parent = btn
	local chip = Components.chip("@time", "", C.bronzeHi)
	chip.Name = "Timer"
	chip.LayoutOrder = 2
	chip.Parent = btn
	return b
end

local function setChip(chip: Frame, icon: string, text: string, color: Color3?)
	local labels = {}
	-- 中身は札の中の列（D-395：札の下地の部品と分けた）
	for _, c in (chip:FindFirstChild("Row") or chip):GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(labels, c)
		end
	end
	if labels[1] then
		Components.setText(labels[1], icon)
	end
	if labels[2] then
		labels[2].Text = Fmt.src(text) -- 決まった語は表から（D-438）
		labels[2].TextColor3 = color or C.inkLight
	end
end

-- 地図の上に物を置く（足もとを地図の上に、ギルドの方を向く）
local function spawn(kind: string, p: any): Entry?
	local tpl, place = templates[kind], placeFor and (placeFor :: (string) -> BasePart?)(p.placeId)
	if tpl == nil or place == nil then
		return nil
	end
	local model = tpl:Clone()
	model.Name = MODEL_NAME[kind] .. "_" .. p.eventSlot
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
		end
	end
	local cf, size = model:GetBoundingBox()
	local pivotToBottom = model:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
	local y = if groundY then (groundY :: () -> number)() else place.Position.Y
	local base = Vector3.new(place.Position.X, y, place.Position.Z)
	local look = facing and (facing :: () -> Vector3?)()
	local dir = if look then Vector3.new(look.X - base.X, 0, look.Z - base.Z) else Vector3.zero
	local pos = base + Vector3.new(0, pivotToBottom, 0)
	local rot = if dir.Magnitude > 0.01 then CFrame.lookAt(pos, pos + dir) else CFrame.new(pos)
	model:PivotTo(rot)
	model.Parent = folder
	local anchor: Part = new("Part", {
		Name = "BoardAnchor",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(0.2, 0.2, 0.2),
		Position = base + Vector3.new(0, size.Y + BOARD_LIFT, 0),
		Parent = model,
	})
	if kind == "raid" then
		raidAura(model, base, math.max(size.X, size.Z), size.Y)
	end
	local crystals: { Crystal } = {}
	local core = model.PrimaryPart
	local orbit = model:FindFirstChild("Orbit")
	if core and orbit then
		for _, c in orbit:GetChildren() do
			if c:IsA("BasePart") then
				local d = c.Position - core.Position
				table.insert(crystals, {
					part = c,
					angle = math.atan2(d.Z, d.X),
					radius = Vector3.new(d.X, 0, d.Z).Magnitude,
					height = d.Y,
				})
			end
		end
	end
	local entry: Entry = {
		kind = kind,
		slot = p.eventSlot,
		model = model,
		board = makeBoard(anchor, kind, p.eventSlot),
		anchor = anchor,
		phase = p.phase,
		leaving = false,
		crystals = crystals,
		core = core,
	}
	if not first then
		if kind == "rareDungeon" then
			-- 金の魔法陣が広がり、祠が下からせり上がる（D-304。地図より下は机に隠れて見えない）
			magicCircle(base, math.max(size.X, size.Z))
			Sfx.play("map_rare_appear")
			if not Motion.reduced() then
				slide(model, rot, size.Y * 1.05, 0, 1, RISE_SECONDS)
			end
		else
			puff(base, math.max(size.X, size.Z))
			scaleModel(model, MIN_SCALE, 1)
			Sfx.play(if kind == "raid" then "map_raid_appear" else "map_merchant_appear")
		end
		local cb = EventWorld.onAppear
		if cb then
			task.defer(cb, kind, p.eventSlot) -- entries に入ってから呼ぶ
		end
	end
	return entry
end

local function despawn(key: string, e: Entry)
	e.leaving = true
	e.board:Destroy()
	local cf, size = e.model:GetBoundingBox()
	if e.kind == "rareDungeon" then
		-- 宝石が光の粒になって散り、祠が沈む（D-304）
		local core = e.core
		shatter(cf.Position, math.max(size.X, size.Z))
		Sfx.play("map_rare_leave")
		if core and #e.crystals > 0 then
			table.insert(leavingCrystals, { crystals = e.crystals, core = core, t0 = os.clock() })
		end
		slide(e.model, e.model:GetPivot(), size.Y * 1.05, 1, 0, SINK_SECONDS, function()
			e.model:Destroy()
		end)
		entries[key] = nil
		return
	end
	puff(Vector3.new(cf.Position.X, cf.Position.Y - size.Y / 2, cf.Position.Z), math.max(size.X, size.Z))
	if e.kind == "merchant" or e.kind == "smith" then
		Sfx.play("map_merchant_leave")
	elseif e.kind == "raid" then
		-- 討伐して去るときだけ鳴らす（倒せずに去るときは RaidWatch の失敗の札とハンコ）
		--   Game.query.raid は使わない：出発していない時間帯だと HP の見込みを計算し、端末に送らない seed が要るため止まる
		local r = Raid.stateFor(Session.view, e.slot)
		if r and r.defeated then
			Sfx.play("map_raid_defeat")
		end
	end
	scaleModel(e.model, 1, MIN_SCALE, function()
		e.model:Destroy()
	end)
	entries[key] = nil
end

-- getPlace：場所の id → 地図の上の Part（World3D の EventPlace01〜）。ground：地図の上の高さ。
-- face：物が向く所（ギルド）。open：物を触ったとき（種類と時間帯の番号）
function EventWorld.mount(
	getPlace: (placeId: string) -> BasePart?,
	ground: () -> number,
	face: () -> Vector3?,
	parentGui: Instance,
	open: (kind: string, eventSlot: number) -> ()
)
	placeFor, groundY, facing, boardParent, onOpen = getPlace, ground, face, parentGui, open
	folder = new("Folder", { Name = "MapEventObjects", Parent = Workspace }) :: Folder
	-- 水晶の祠のまわりの宝石を回す・散らす（D-304）。「動きを減らす」なら回さない（D-145）
	RunService.RenderStepped:Connect(function()
		local t = if Motion.reduced() then 0 else os.clock()
		for _, e in entries do
			local core = e.core
			if core and #e.crystals > 0 and not e.leaving then
				placeCrystals(core, e.crystals, t, 0)
			end
		end
		for i = #leavingCrystals, 1, -1 do
			local l = leavingCrystals[i]
			local k = math.clamp((os.clock() - l.t0) / SINK_SECONDS, 0, 1)
			if l.core.Parent then
				placeCrystals(l.core, l.crystals, t, k)
			end
			if k >= 1 then
				table.remove(leavingCrystals, i)
			end
		end
	end)
	-- 見本は ReplicatedStorage.MapModels（Studio で置いた模型）。Workspace に置いたままでも読む（その端末では地図から外す）
	local store = ReplicatedStorage:WaitForChild("MapModels", 10)
	for kind, name in MODEL_NAME do
		local tpl = (store and store:FindFirstChild(name)) or Workspace:FindFirstChild(name)
		if tpl and tpl:IsA("Model") then
			templates[kind] = tpl
			if tpl:IsDescendantOf(Workspace) then
				tpl.Parent = nil
			end
		end
	end
	-- 鍛冶屋の模型がまだ置かれていないプレイスでは、商人の馬車で代わりに出す（出ないと鍛冶屋に行けないため）
	templates.smith = templates.smith or templates.merchant
end

-- 光線が当たったら、その物の種類と時間帯の番号
function EventWorld.hit(inst: Instance?): (string?, number?)
	for _, e in entries do
		if inst and not e.leaving and inst:IsDescendantOf(e.model) then
			return e.kind, e.slot
		end
	end
	return nil, nil
end

function EventWorld.model(kind: string, eventSlot: number): Model?
	local e = entries[kind .. ":" .. eventSlot]
	return if e then e.model else nil
end

-- まだ地図に出ていて、去りかけていないか（D-427：閉じたときに寄せる前に確かめる）
function EventWorld.present(kind: string, eventSlot: number): boolean
	local e = entries[kind .. ":" .. eventSlot]
	return e ~= nil and not e.leaving
end

function EventWorld.folder(): Folder?
	return folder
end

-- 締め切り間近（警告の色）に入ったら、1秒ごとに時計を刻む（3回まで）
local function endingTick(e: Entry, left: number)
	if left > ENDING_SECONDS or left <= 0 then
		return
	end
	local t = endingTicks[e]
	if t == nil then
		t = { n = 0, sec = -1 }
		endingTicks[e] = t
	end
	local sec = math.ceil(left)
	if t.n < ENDING_TICKS and sec ~= t.sec then
		t.n += 1
		t.sec = sec
		Sfx.play("map_event_ending")
	end
end

local function timerText(left: number): (string, Color3?)
	return Fmt.src(Words.leavesIn) .. " " .. clock(left), if left <= ENDING_SECONDS then C.warn else nil
end

-- 店を開いた：札の脈打ちを止める（D-503）
function EventWorld.markOpened(kind: string, eventSlot: number)
	local key = kind .. ":" .. eventSlot
	opened[key] = true
	local e = entries[key]
	if e and e.stopPulse then
		e.stopPulse()
		e.stopPulse = nil
	end
end

-- 0.1 秒ごと：出ている商人・レイドボス・水晶の祠をそろえ、頭上の札を更新する
function EventWorld.refresh(view: any)
	if view == nil or folder == nil then
		return
	end
	local now = Session.now()
	-- チュートリアル中はマップイベントの模型・札を出さない（イベント自体は世界で起きている：D-378）
	local quiet = not Interrupts.allowed("mapEvent")
	local seen: { [string]: boolean } = {}
	local function ensure(kind: string, p: any): Entry?
		local key = kind .. ":" .. p.eventSlot
		seen[key] = true
		local e = entries[key]
		if e == nil then
			e = spawn(kind, p)
			entries[key] = e
			if e then
				-- 初めて出たレイド・レアダンジョン・鍛冶屋で受付嬢が1行（D-455。2回目からは何もしない。商人は案内なし）
				if kind == "raid" then
					Hints.trigger("raidAppeared")
				elseif kind == "rareDungeon" then
					Hints.trigger("rareDungeonAppeared")
				elseif kind == "smith" then
					Hints.trigger("smithAppeared") -- D-484
				end
			end
		end
		if e then
			local before = e.phase
			e.phase = p.phase
			if (kind == "merchant" or kind == "smith") and before == "coming" and p.phase == "here" and not first then
				Sfx.play("fx_toast") -- 馬車の鈴（着いた）
				local cb = EventWorld.onArrive
				if cb then
					task.defer(cb, kind, p.eventSlot)
				end
			end
		end
		return e
	end
	local function parts(e: Entry): (Frame, Frame)
		local btn = e.board:FindFirstChild("Open") :: TextButton
		return btn:FindFirstChild("PartyIcon") :: Frame, btn:FindFirstChild("Timer") :: Frame
	end
	-- 商人と鍛冶屋は同じ動き（D-274・D-484）。違うのは、着いている間の札の印と語
	local function visitor(kind: string, p: any, atWork: string, icon0: string, word: string)
		local e = ensure(kind, p)
		if e then
			local icon, chip = parts(e)
			if p.phase == "open" then
				icon.Visible = false
				endingTick(e, p.closesIn or 0)
				local text, color = timerText(p.closesIn or 0)
				setChip(chip, "@time", text, color)
			else
				icon.Visible = true
				PartyIcon.set(icon, view, p.partyIndex, if p.phase == "coming" then "moving" else atWork)
				if p.phase == "coming" then
					setChip(chip, "@time", Fmt.src(Words.arrivesIn) .. " " .. clock(p.arriveIn or 0))
				else
					setChip(chip, icon0, word, C.okGreen)
					if e.stopPulse == nil and not opened[kind .. ":" .. p.eventSlot] then
						e.stopPulse = Motion.pulse(chip) -- 開くまで目立たせる（D-503）
					end
				end
			end
		end
	end
	if not quiet then
		for _, p in Game.query.merchantPresence(view, now, master) do
			visitor("merchant", p, "shopping", "@merchant", Words.openShop)
		end
		for _, p in Game.query.smithPresence(view, now, master) do
			visitor("smith", p, "forging", "@anvil", Words.openForge)
		end
	end
	for _, p in if quiet then {} else Game.query.raidPresence(view, now, master) do
		local e = ensure("raid", p)
		if e then
			local icon, chip = parts(e)
			if p.phase == "open" then
				icon.Visible = false
				endingTick(e, p.closesIn or 0)
				local text, color = timerText(p.closesIn or 0)
				setChip(chip, "@time", text, color)
			elseif #p.coming > 0 then
				icon.Visible = true
				PartyIcon.set(icon, view, p.coming[1], "moving")
				setChip(chip, "@time", Fmt.src(Words.arrivesIn) .. " " .. clock(p.arriveIn or 0))
			else
				-- 着いて戦っている（D-423）：水晶の祠の中にいるときと同じ形（パーティの顔＋Back in）
				icon.Visible = true
				PartyIcon.set(icon, view, p.fighting[1], "exploring")
				setChip(chip, "@time", Fmt.src(Words.backIn) .. " " .. clock(p.backIn or 0))
			end
		end
	end
	-- レアダンジョン（D-304）：出発できる3分間と、パーティが向かっている・中にいる間（帰り道に入るまで）水晶の祠を出す
	local rares: { [number]: { party: number?, inside: boolean, backIn: number } } = {}
	for _, x in view.expeditions or {} do
		local pile = x.chestPile
		if x.eventSlot and type(pile) == "string" and string.sub(pile, 1, #Chest.RARE_PREFIX) == Chest.RARE_PREFIX then
			local travel = if x.log then x.log.travelSeconds or 0 else 0
			if now < x.returnAt - travel then -- まだ帰り道に入っていない
				local r = rares[x.eventSlot]
				if r == nil or x.partyIndex < (r.party or math.huge) then
					rares[x.eventSlot] = {
						party = x.partyIndex,
						inside = now >= x.departAt + travel,
						backIn = math.min(if r then r.backIn else math.huge, x.returnAt - now),
					}
				elseif r then
					r.backIn = math.min(r.backIn, x.returnAt - now)
				end
			end
		end
	end
	local cur = if quiet then nil else Game.query.mapEvent(now, master, view).current
	local openSlot = if cur and cur.open and cur.kind == "rareDungeon" then cur.eventSlot else nil
	if openSlot and rares[openSlot] == nil then
		rares[openSlot] = { party = nil, inside = false, backIn = 0 }
	end
	for slot, r in rares do
		local placeId = if slot == openSlot then cur.placeId else Game.query.mapEventAt(slot, master, view).placeId
		local e = ensure("rareDungeon", { eventSlot = slot, placeId = placeId, phase = "open" })
		if e then
			local icon, chip = parts(e)
			icon.Visible = r.party ~= nil
			if r.party then
				PartyIcon.set(icon, view, r.party, if r.inside then "exploring" else "moving")
			end
			if slot == openSlot then
				endingTick(e, cur.closesIn or 0)
				local text, color = timerText(cur.closesIn or 0)
				setChip(chip, "@time", text, color)
			else
				setChip(chip, "@time", Fmt.src(Words.backIn) .. " " .. clock(r.backIn))
			end
		end
	end
	for key, e in entries do
		if not seen[key] then
			endingTicks[e] = nil
			despawn(key, e)
		end
	end
	first = false
end

return EventWorld
