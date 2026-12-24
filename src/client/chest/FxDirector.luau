--!strict
-- 開封演出の再生役（D-321）。地図のテーブルの端に舞台（台座・魔法陣・宝箱）を出し、core が選んだ台本（ChestFx.script）を
-- 語彙の部品の順に再生する。カメラは FxCamera、光は FxLighting、エフェクトは FxVfx。
--   作りの考え方（v2）：
--   - 山を何度も作って最後に一番高い山（パレード）。1つの山＝溜め → 衝撃（画角の締め・揺れ・閃光・粒・輪）→ 余韻。
--   - 層を重ねる：光（ライト・ブルーム）＋粒（火花・星・羽根）＋形（輪・魔法陣・光線・光の柱）＋画面（集中線・閃光）。
--   - 期待の色は金の濃淡（D-321）。レアリティの色は昇格でだけ使い、実際の格より上は見せない（D-141）。
--   - 今は仮の舞台（Part の宝箱）：本番のモデルができたら buildStage を差し替える。
--   - 語彙の部品は FxDirector.elements に並べ、1つずつ差し替えられる（D-318）。
--   - 速める（ctx.speed）・飛ばす（ctx.skipped）・短い版（ctx.full = false）・「点滅を減らす」（D-145）に従う。
--   - 舞台はこの端末にだけ出す。片付けは release（明かす画面を閉じたとき）。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Art = require("../ui/Art")
local ChestCommon = require("../screens/chest/ChestCommon")
local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local FxCamera = require("./FxCamera")
local FxLighting = require("./FxLighting")
local FxVfx = require("./FxVfx")
local FxWorld = require("./FxWorld")
local Clockwork = require("./worlds/Clockwork")
local Meadow = require("./worlds/Meadow")
local Ocean = require("./worlds/Ocean")
local Pillar = require("./worlds/Pillar")
local Starforge = require("./worlds/Starforge")
local DragonHoard = require("./worlds/DragonHoard")
local Warp = require("./worlds/Warp")
local WorldTree = require("./worlds/WorldTree")
local Motion = require("../ui/Motion")
local Session = require("../Session")
local Sfx = require("../audio/Sfx")
local Tokens = require("../ui/Tokens")
local Upgrades = require("./Upgrades")
local Words = require("../ui/Words")
local master = require("../Master")
local Loc = require("../ui/Loc")

local C = Tokens.color
local new = Create.new
local tween = FxVfx.tween
local part = FxVfx.part

local FxDirector = {}

local STAGE_OFFSET = 26 -- 地図の右端から外へ
local GLOW = { -- 期待の光（金の濃淡：D-321。レアリティの色は使わない）
	Color3.fromRGB(255, 252, 240), -- 1 白
	Color3.fromRGB(255, 236, 180), -- 2 淡い金
	Color3.fromRGB(255, 214, 110), -- 3 金
	Color3.fromRGB(255, 186, 50), -- 4 強い金
}
local WHITE = Color3.new(1, 1, 1)
local SEAL_BLUE = Color3.fromRGB(120, 200, 255)
local STONE = Color3.fromRGB(150, 140, 120)
local FRAME_COLOR = { bronze = C.bronze, silver = Color3.fromRGB(205, 212, 222), gold = C.rewardGlow }
local TEMPO = { 0.55, 0.8, 1, 1.1 } -- 段ごとの間の長さの倍率
local LID_OPEN = 118

local function glow(level: number): Color3
	return GLOW[math.clamp(level, 1, 4)]
end

export type Ctx = {
	lineup: boolean?, -- 前に宝箱が並ぶ場面（D-470）を見せたか。見せたなら、その光から上げる
	holder: Frame,
	band: number,
	res: any,
	item: any?,
	level: number,
	full: boolean,
	speed: () -> number,
	skipped: () -> boolean,
	alive: () -> boolean,
}

-- 宝箱の部品（root からの相対で置く。ふたは蝶番で回る）
type ChestPart = { part: BasePart, rel: CFrame, lid: boolean }

type Shot = { pos: Vector3, look: Vector3, fov: number }
type Stage = {
	folder: Folder,
	origin: CFrame, -- 台座の上面の中心。-Z がカメラの側
	root: CFrame, -- 宝箱の今の置き場（浮かせる・跳ねさせるときに動かす）
	parts: { ChestPart },
	hingeRel: CFrame, -- root からの蝶番
	seam: Vector3, -- 合わせ目：X＝半幅、Y＝底からの高さ、Z＝半分の奥行き（模型の Body の属性 Seam）
	gapRel: CFrame, -- root からのふたの合わせ目の中央（光があふれる所）
	lidAngle: number,
	body: BasePart,
	glow: PointLight, -- 宝箱の中の光
	spot: SpotLight,
	seals: { BasePart },
	aura: ParticleEmitter, -- 期待の光の粒
	circle: Part?, -- 魔法陣（回る）
	circleSpeed: number,
	rays: ImageLabel?, -- 宝箱の後ろの光の筋（回る）
	vortex: ParticleEmitter?,
	card: BasePart?,
	cardBase: CFrame?,
	cardSpin: number,
	conns: { RBXScriptConnection },
	lanterns: { BasePart }, -- 台座のまわりを回る光る石
	shots: { [string]: Shot }?, -- 別の世界でのショット（SHOTS より先に見る）
	leaveWorld: (() -> ())?, -- 別の世界（FxWorld）にいる間の片付け
}

local stage: Stage? = nil
local lineupFolder: Folder? = nil -- 宝箱が並ぶ場面（D-470）の舞台。明かす舞台を作るとき・片付けで消す
local generation = 0
local quietCurrent: (() -> ())? = nil -- 今の舞台のループの音を止め、無音を戻す（片付けで呼ぶ）

local function mapTop(): (Vector3, Vector3)
	local map = Workspace:FindFirstChild("MAP")
	if map and map:IsA("BasePart") then
		return map.Position + Vector3.new(0, map.Size.Y / 2, 0), map.Size
	end
	return Vector3.new(0, 5, 0), Vector3.new(180, 1, 180)
end

function FxDirector.available(): boolean
	return Workspace:FindFirstChild("MAP") ~= nil
end

-- 宝箱の部品を root・ふたの角度に合わせて置き直す
local function pose(st: Stage)
	local hinge = st.root * st.hingeRel
	local lidCf = hinge * CFrame.Angles(math.rad(st.lidAngle), 0, 0)
	for _, cp in st.parts do
		if cp.lid then
			cp.part.CFrame = lidCf * cp.rel
		else
			cp.part.CFrame = st.root * cp.rel
		end
	end
end

local function addPart(st: Stage, p: BasePart, lid: boolean)
	local rel = if lid then (st.root * st.hingeRel):ToObjectSpace(p.CFrame) else st.root:ToObjectSpace(p.CFrame)
	table.insert(st.parts, { part = p, rel = rel, lid = lid })
end

-- 宝箱の合わせ目（Stage.seam）。金具・取っ手・蝶番は身の大きさに入るので、大きさからは決めずに属性を読む
local function seamOf(body: BasePart): Vector3
	local v = body:GetAttribute("Seam")
	return if typeof(v) == "Vector3" then v else Vector3.new(body.Size.X / 2, body.Size.Y, body.Size.Z / 2)
end

-- 仮の舞台
local function buildStage(): Stage
	local top, size = mapTop()
	local origin = CFrame.new(top + Vector3.new(size.X / 2 + STAGE_OFFSET, 2.2, 0)) * CFrame.Angles(0, math.rad(90), 0)
	local folder = Instance.new("Folder")
	folder.Name = "ChestFxStage"
	part(folder, {
		Name = "Table",
		Size = Vector3.new(40, 2, 40),
		CFrame = origin * CFrame.new(0, -3.2, 0),
		Color = Color3.fromRGB(70, 44, 28),
		Material = Enum.Material.WoodPlanks,
	})
	-- 台座：2段の石と金の縁（形の情報量を足す）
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
		CFrame = origin * CFrame.new(0, -0.075, 0) * CFrame.Angles(0, 0, math.rad(90)), -- 上の面は台座の上の面より少し下（魔法陣を隠さない）
		Color = Color3.fromRGB(196, 158, 80),
		Material = Enum.Material.Metal,
	})
	local wood = Color3.fromRGB(110, 70, 38)
	local metal = Color3.fromRGB(160, 136, 88)
	local st: Stage = {
		folder = folder,
		origin = origin,
		root = origin,
		parts = {},
		hingeRel = CFrame.new(0, 2.8, 1.7),
		gapRel = CFrame.new(0, 2.9, -0.2),
		seam = Vector3.new(2.5, 2.8, 1.7),
		lidAngle = 0,
		body = nil :: any,
		glow = nil :: any,
		spot = nil :: any,
		seals = {},
		lanterns = {},
		aura = nil :: any,
		circle = nil,
		circleSpeed = 20,
		rays = nil,
		vortex = nil,
		card = nil,
		cardBase = nil,
		cardSpin = 0,
		conns = {},
	}
	-- 宝箱：本番の模型（ReplicatedStorage.FxAssets.Chest：Body・Lid の MeshPart、Body の中に Hinge・Lock・Gap の目印）があればそれ、
	-- なければ仮の箱（Part）。模型は底の中心が原点で、錠前が -Z（カメラの側）を向く
	local assets = ReplicatedStorage:FindFirstChild("FxAssets")
	local template = if assets then assets:FindFirstChild("Chest") else nil
	if template and template:IsA("Model") and template:FindFirstChild("Body") and template:FindFirstChild("Lid") then
		local chest = template:Clone()
		chest:PivotTo(origin)
		chest.Parent = folder
		local body = chest:FindFirstChild("Body") :: BasePart
		local lid = chest:FindFirstChild("Lid") :: BasePart
		local hinge = body:FindFirstChild("Hinge") :: Attachment?
		local lockAtt = body:FindFirstChild("Lock") :: Attachment?
		local gap = body:FindFirstChild("Gap") :: Attachment?
		if hinge then
			st.hingeRel = CFrame.new(origin:PointToObjectSpace(hinge.WorldPosition))
		end
		st.seam = seamOf(body)
		if gap then
			st.gapRel = CFrame.new(origin:PointToObjectSpace(gap.WorldPosition))
		end
		addPart(st, body, false)
		addPart(st, lid, true)
		-- 光・粒の土台：身と同じ大きさの見えない部品。模型の部品の向きに左右されず、-Z がいつも手前になる
		local core = part(chest, {
			Name = "Core",
			Size = body.Size,
			CFrame = origin * CFrame.new(origin:PointToObjectSpace(body.Position)),
			Transparency = 1,
			CastShadow = false,
		})
		addPart(st, core, false)
		st.body = core
		-- 封印の石4つ：模型の Body の中の目印 Seal1〜4（Studio で合わせた位置と向き）。大きさは Body の SealSize。
		-- 目印がなければ錠前のまわりに並べる
		local lockPos = if lockAtt then origin:PointToObjectSpace(lockAtt.WorldPosition) else Vector3.new(0, 1.4, -1.8)
		local lockCf = origin * CFrame.new(lockPos + Vector3.new(0, 0, -0.18))
		local sealSize = body:GetAttribute("SealSize")
		local fallback = {
			Vector3.new(-0.62, 0.4, 0),
			Vector3.new(0.62, 0.4, 0),
			Vector3.new(-0.62, -0.4, 0),
			Vector3.new(0.62, -0.4, 0),
		}
		for i = 1, 4 do
			local att = body:FindFirstChild("Seal" .. i) :: Attachment?
			local seal = part(chest, {
				Name = "Seal" .. i,
				Size = if typeof(sealSize) == "Vector3" then sealSize else Vector3.new(0.3, 0.3, 0.18),
				CFrame = if att
					then att.WorldCFrame
					else lockCf * CFrame.new(fallback[i]) * CFrame.Angles(0, 0, math.rad(45)),
				Color = SEAL_BLUE,
				Material = Enum.Material.Neon,
			})
			addPart(st, seal, false)
			table.insert(st.seals, seal)
		end
	else
		local chest = Instance.new("Model")
		chest.Name = "Chest"
		chest.Parent = folder
		local body = part(chest, {
			Name = "Body",
			Size = Vector3.new(5, 2.8, 3.4),
			CFrame = origin * CFrame.new(0, 1.4, 0),
			Color = wood,
			Material = Enum.Material.WoodPlanks,
		})
		st.body = body
		addPart(st, body, false)
		for _, x in { -2.1, 2.1 } do
			addPart(
				st,
				part(chest, {
					Name = "Band",
					Size = Vector3.new(0.35, 2.9, 3.5),
					CFrame = body.CFrame * CFrame.new(x, 0, 0),
					Color = metal,
					Material = Enum.Material.Metal,
				}),
				false
			)
		end
		addPart(
			st,
			part(chest, {
				Name = "Lid",
				Size = Vector3.new(5.1, 1.1, 3.5),
				CFrame = origin * CFrame.new(0, 3.35, 0),
				Color = wood,
				Material = Enum.Material.WoodPlanks,
			}),
			true
		)
		addPart(
			st,
			part(chest, {
				Name = "LidTrim",
				Size = Vector3.new(5.2, 0.25, 3.6),
				CFrame = origin * CFrame.new(0, 2.9, 0),
				Color = metal,
				Material = Enum.Material.Metal,
			}),
			true
		)
		local lock = part(chest, {
			Name = "Lock",
			Size = Vector3.new(0.9, 1.1, 0.4),
			CFrame = origin * CFrame.new(0, 2.5, -1.85),
			Color = Color3.fromRGB(210, 178, 92),
			Material = Enum.Material.Metal,
		})
		addPart(st, lock, false)
		for i, off in
			{
				Vector3.new(-1.1, 0.55, 0),
				Vector3.new(1.1, 0.55, 0),
				Vector3.new(-1.1, -0.55, 0),
				Vector3.new(1.1, -0.55, 0),
			}
		do
			local s = part(chest, {
				Name = "Seal" .. i,
				Size = Vector3.new(0.55, 0.55, 0.3),
				CFrame = lock.CFrame * CFrame.new(off) * CFrame.Angles(0, 0, math.rad(45)),
				Color = SEAL_BLUE,
				Material = Enum.Material.Neon,
			})
			addPart(st, s, false)
			table.insert(st.seals, s)
		end
	end
	local g = Instance.new("PointLight")
	g.Range = 16
	g.Brightness = 0
	g.Color = GLOW[3]
	g.Shadows = false
	local body = st.body
	g.Parent = body
	st.glow = g
	local spotHolder = FxVfx.anchor(folder, origin * CFrame.new(0, 18, -4) * CFrame.Angles(math.rad(-70), 0, 0))
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 38
	spot.Range = 34
	spot.Brightness = 0
	spot.Color = Color3.fromRGB(255, 236, 200)
	spot.Shadows = true
	spot.Parent = spotHolder
	st.spot = spot
	st.aura = FxVfx.emitter(body, "sparkle", {
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(0.5, 1.5),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = FxVfx.fade(),
		Color = ColorSequence.new(GLOW[3]),
	})
	-- 魔法陣（台座の上で回る。絵がなければ光る円板）
	local circle = FxVfx.floor(folder, origin * CFrame.new(0, 0.05, 0), "rune", GLOW[3], 8.6, 0.75) -- 台座（直径9）に収める
	if circle == nil then
		circle = part(folder, {
			Name = "MagicCircle",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.05, 8.4, 8.4),
			CFrame = origin * CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = GLOW[3],
			Material = Enum.Material.Neon,
			Transparency = 0.85,
		})
	end
	st.circle = circle
	-- 画面の情報量：いつも漂う火の粉、上から差す光の筋、台座のまわりを回る光る石
	FxVfx.ambient(folder, origin * CFrame.new(0, 5, 0), Color3.fromRGB(255, 200, 120))
	for i = -1, 1 do
		FxVfx.lightShaft(
			folder,
			origin:PointToWorldSpace(Vector3.new(i * 7, 26, 6)),
			origin:PointToWorldSpace(Vector3.new(i * 2, 0, 0)),
			6,
			Color3.fromRGB(255, 226, 170)
		)
	end
	local lanterns = st.lanterns
	for i = 1, 4 do
		local l = part(folder, {
			Name = "Lantern" .. i,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.45, 0.45, 0.45),
			CFrame = origin,
			Color = GLOW[2],
			Material = Enum.Material.Neon,
		})
		local pl = Instance.new("PointLight")
		pl.Range = 7
		pl.Brightness = 1.2
		pl.Color = GLOW[3]
		pl.Parent = l
		table.insert(lanterns, l)
	end
	pose(st)
	folder.Parent = Workspace
	-- 毎フレーム：魔法陣を回す・カードを回す・ピントを宝箱（カード）に合わせる
	local angle = 0
	table.insert(
		st.conns,
		RunService.RenderStepped:Connect(function(dt)
			angle += math.rad(st.circleSpeed) * dt
			local tt = os.clock()
			for i, l in lanterns do
				local a = tt * 0.6 + i * math.pi / 2
				l.CFrame = origin * CFrame.new(math.cos(a) * 6.2, 1.5 + math.sin(tt * 1.7 + i) * 0.5, math.sin(a) * 6.2)
			end
			local c = st.circle
			if c and c:FindFirstChildOfClass("Decal") then
				c.CFrame = origin * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, angle, 0)
			end
			local card, base = st.card, st.cardBase
			if card and base then
				card.CFrame = base * CFrame.Angles(0, math.rad(st.cardSpin), 0)
			end
			local cam = Workspace.CurrentCamera
			if cam then
				local target = if card then card.Position else body.Position
				local d = (cam.CFrame.Position - target).Magnitude
				FxLighting.focus(d, math.max(5, d * 0.45))
			end
		end)
	)
	return st
end

local function setLid(st: Stage, angle: number, seconds: number, style: Enum.EasingStyle?)
	local v = Instance.new("NumberValue")
	v.Value = st.lidAngle
	local conn = v.Changed:Connect(function(a)
		st.lidAngle = a
		pose(st)
	end)
	local t = TweenService:Create(
		v,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Value = angle }
	)
	t.Completed:Connect(function()
		conn:Disconnect()
		v:Destroy()
	end)
	t:Play()
end

-- 宝箱を動かす（浮かせる・跳ねる）。to は origin からの相対
local function moveChest(st: Stage, to: CFrame, seconds: number, style: Enum.EasingStyle?)
	local v = Instance.new("CFrameValue")
	v.Value = st.root
	local conn = v.Changed:Connect(function(cf)
		st.root = cf
		pose(st)
	end)
	local t = TweenService:Create(
		v,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = st.origin * to }
	)
	t.Completed:Connect(function()
		conn:Disconnect()
		v:Destroy()
	end)
	t:Play()
end

-- カード（額縁の板に品の絵。縁はレアリティの色、背景はエンチャントの紫：D-316）
local function makeCard(st: Stage, item: any?, rank: number): BasePart
	local card = part(st.folder, {
		Name = "Card",
		Size = Vector3.new(3.2, 4.2, 0.15),
		CFrame = st.origin * CFrame.new(0, 1.6, 0),
		Color = Color3.fromRGB(40, 30, 22),
		Material = Enum.Material.SmoothPlastic,
	})
	local gui = Instance.new("SurfaceGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(320, 420)
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.Parent = card
	local bg = new("Frame", {
		Name = "Bg",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch13,
		Visible = false,
		Parent = gui,
	}) :: Frame
	Components.stroke(ChestCommon.rarityColor(rank), 12).Parent = bg
	new("ImageLabel", {
		Name = "Pic",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.72, 0.72),
		BackgroundTransparency = 1,
		Image = if item then Art.equip(item) or "" else "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 2,
		Parent = bg,
	})
	-- 表の枠（白い絵をレアリティの色で塗る）
	new("ImageLabel", {
		Name = "Frame",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Art.fx("cardframe") or "",
		ImageColor3 = ChestCommon.rarityColor(rank),
		ZIndex = 3,
		Parent = bg,
	})
	-- 伏せた面（最後まで何が出たかは見せない）
	local face = new("ImageLabel", {
		Name = "Hidden",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(60, 42, 28),
		Image = Art.fx("cardback") or "",
		ScaleType = Enum.ScaleType.Stretch,
		Parent = gui,
	}) :: ImageLabel
	Components.stroke(ChestCommon.rarityColor(rank), 12).Parent = face
	-- 裏面（回るときに見える）
	local back = Instance.new("SurfaceGui")
	back.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	back.Face = Enum.NormalId.Back
	back.CanvasSize = Vector2.new(320, 420)
	back.LightInfluence = 0
	back.Brightness = 1.2
	back.Parent = card
	local bb = new("ImageLabel", {
		Name = "BackBg",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(60, 42, 28),
		Image = Art.fx("cardback") or "",
		ScaleType = Enum.ScaleType.Stretch,
		Parent = back,
	}) :: ImageLabel
	Components.stroke(ChestCommon.rarityColor(rank), 12).Parent = bb
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Brightness = 2
	light.Color = ChestCommon.rarityColor(rank)
	light.Parent = card
	st.card = card
	st.cardBase = card.CFrame
	st.cardSpin = 0
	return card
end

-- カードの色を格に合わせる（縁・裏の縁・光）
local function paintCard(card: BasePart, rank: number)
	local col = ChestCommon.rarityColor(rank)
	for _, g in card:GetDescendants() do
		if g:IsA("UIStroke") then
			g.Color = col
		elseif g:IsA("ImageLabel") and g.Name == "Frame" then
			g.ImageColor3 = col
		end
	end
	local light = card:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = col
		light.Brightness = 2 + rank * 0.6
	end
end

-- 伏せた面を開いて、品を見せる（最後の瞬間だけ）
local function revealFace(card: BasePart)
	local gui = card:FindFirstChildOfClass("SurfaceGui")
	if gui == nil then
		return
	end
	local bg = gui:FindFirstChild("Bg") :: GuiObject?
	local hidden = gui:FindFirstChild("Hidden") :: GuiObject?
	if bg then
		bg.Visible = true
	end
	if hidden then
		hidden.Visible = false
	end
end

local function makeLabel(card: BasePart): TextLabel
	local b = Instance.new("BillboardGui")
	b.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	b.Name = "Label"
	b.Size = UDim2.fromOffset(460, 80)
	b.StudsOffsetWorldSpace = Vector3.new(0, 3.1, 0)
	b.AlwaysOnTop = true
	b.LightInfluence = 0
	b.Parent = card
	local t = Components.text({ text = "", size = 52, color = C.inkLight, font = Tokens.font.number })
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.TextXAlignment = Enum.TextXAlignment.Center
	t.TextStrokeTransparency = 0.3
	t.Parent = b
	return t
end

-- カードを turns 回転させる（seconds かけて）
local function spinCard(st: Stage, seconds: number, turns: number, style: Enum.EasingStyle?)
	local v = Instance.new("NumberValue")
	v.Value = st.cardSpin % 360
	local conn = v.Changed:Connect(function(a)
		st.cardSpin = a
	end)
	local t = TweenService:Create(
		v,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = 360 * turns }
	)
	t.Completed:Connect(function()
		conn:Disconnect()
		v:Destroy()
		st.cardSpin = 0
	end)
	t:Play()
end

-- 再生の道具
export type Player = {
	st: Stage,
	sc: any,
	ctx: Ctx,
	wait: (seconds: number) -> (),
	tempo: number,
	shot: (name: string, seconds: number, ease: string?) -> (),
	impact: (power: number, color: Color3?) -> (), -- 衝撃（画角の締め・揺れ・集中線）
	sfx: (key: string) -> (), -- 効果音（D-393。飛ばしている間は鳴らさない）
	loop: (key: string) -> (), -- ループの効果音を鳴らし始める
	stopLoop: (key: string) -> (),
	hush: () -> (), -- 確定演出の無音（舞台の終わりか片付けで戻す）
	revealed: boolean, -- 最後の表の音（fx_reveal_rank_N）を鳴らしたか
}
FxDirector.elements = {} :: { [string]: (p: Player) -> () }
local E = FxDirector.elements

-- ショット（origin の向き。-Z がカメラの側）
local SHOTS: { [string]: Shot } = {
	map = { pos = Vector3.new(0, 30, -40), look = Vector3.new(0, 2, 0), fov = 60 },
	wide = { pos = Vector3.new(0, 7, -17), look = Vector3.new(0, 2, 0), fov = 55 },
	front = { pos = Vector3.new(0, 4.5, -10), look = Vector3.new(0, 2.2, 0), fov = 50 },
	low = { pos = Vector3.new(0, 1.2, -8.5), look = Vector3.new(0, 3.2, 0), fov = 58 },
	lock = { pos = Vector3.new(0.6, 3, -5.2), look = Vector3.new(0, 2.5, -1.8), fov = 44 },
	lid = { pos = Vector3.new(-2.5, 5.5, -5.5), look = Vector3.new(0, 3.2, 0), fov = 46 },
	orbitL = { pos = Vector3.new(-9, 5, -9), look = Vector3.new(0, 2.2, 0), fov = 52 },
	orbitR = { pos = Vector3.new(9, 6, -8), look = Vector3.new(0, 2.2, 0), fov = 52 },
	high = { pos = Vector3.new(0, 18, -7), look = Vector3.new(0, 1, 0), fov = 62 },
	float = { pos = Vector3.new(-3, 6, -9), look = Vector3.new(0, 4.5, 0), fov = 50 },
	card = { pos = Vector3.new(0, 5.6, -7.5), look = Vector3.new(0, 5.4, 0), fov = 40 },
	cardClose = { pos = Vector3.new(0.4, 5.5, -5.6), look = Vector3.new(0, 5.4, 0), fov = 36 },
	cardOrbitL = { pos = Vector3.new(-5.5, 6.2, -5.5), look = Vector3.new(0, 5.4, 0), fov = 42 },
	cardOrbitR = { pos = Vector3.new(5.5, 6.4, -5.5), look = Vector3.new(0, 5.4, 0), fov = 42 },
}

local function shotCFrame(st: Stage, name: string): (CFrame, number)
	if name == "lock" and #st.seals > 0 then
		-- 封印の石4つがすべて入るよう、石の真ん中を見て少し引く（宝箱の模型の大きさに合わせる）
		local sum = Vector3.zero
		for _, seal in st.seals do
			sum += st.origin:PointToObjectSpace(seal.Position)
		end
		local c = sum / #st.seals
		return CFrame.lookAt(
			st.origin:PointToWorldSpace(c + Vector3.new(0.5, 0.9, -6.2)),
			st.origin:PointToWorldSpace(c)
		),
			44
	end
	local s: Shot = (st.shots and st.shots[name]) or SHOTS[name] or SHOTS.front
	return CFrame.lookAt(st.origin:PointToWorldSpace(s.pos), st.origin:PointToWorldSpace(s.look)), s.fov
end

-- カードの前（カメラの側）に dist だけ出した、カメラを向く CFrame。カードと交わって切れ目が出ないように
local function inFront(card: BasePart, dist: number): CFrame
	local cam = Workspace.CurrentCamera
	local toCam = if cam then (cam.CFrame.Position - card.Position).Unit else Vector3.new(0, 0, -1)
	local pos = card.Position + toCam * dist
	return CFrame.lookAt(pos, pos - toCam)
end

local function gapCFrame(st: Stage): CFrame
	return st.root * st.gapRel
end

-- 少し開いたふたの、手前の口の真ん中（光・火花が吹き出す所）
local function mouthCFrame(st: Stage): CFrame
	return st.root * CFrame.new(FxVfx.mouth(st.seam, st.lidAngle, 0))
end

-- 口からあふれる光線（宝箱に付いて動く）。peek＝少しだけ開いた口から手前へ
local function lidRays(st: Stage, parent: Instance, color: Color3, n: number, length: number, peek: boolean): () -> ()
	return FxVfx.lidRays(parent, function(): CFrame
		return st.root
	end, function(): number
		return st.lidAngle
	end, st.seam, color, n, length, peek)
end

-- 停電：プツッと切れて真っ暗 → 鼓動3回（確定演出と、別の世界の演出の頭で使う）
local function outage(p: Player)
	local st = p.st
	-- 「プツッ」：電源が落ちたように画面も部品も全部消える。「あれ？」と思う間を置く（効果音もここで全部止める）
	local restore = FxVfx.powerOff()
	p.hush()
	p.sfx("fx_power_off")
	FxLighting.scene("black", 0)
	st.spot.Brightness = 0
	st.circleSpeed = 0
	st.aura.Enabled = false
	p.wait(1.4)
	restore()
	for beat = 1, 3 do
		p.sfx("fx_heartbeat")
		FxCamera.punch(2 + beat)
		FxCamera.shake(0.18 + 0.08 * beat)
		st.glow.Brightness = 3 + beat * 2
		local c = st.circle
		local d = if c then c:FindFirstChildOfClass("Decal") else nil
		if d then
			d.Transparency = 0.1
			tween(d, 0.4, { Transparency = 0.8 })
		end
		FxVfx.ringUp(st.folder, st.root * CFrame.new(0, 1.6, 0), glow(3), 3 + beat * 2, 0.4)
		p.wait(0.5 - 0.08 * beat)
		st.glow.Brightness = 0.5
	end
end

-- 確定演出（最大だけ）：止まる → 鼓動3回 → 光の柱が落ちる（地割れ・破片・羽根）
E.lock = function(p)
	local st = p.st
	outage(p)
	local base = st.origin.Position
	local pillar = FxVfx.pillar(st.folder, base + Vector3.new(0, 60, 0), 60, 7, Color3.fromRGB(255, 240, 200))
	p.sfx("fx_pillar")
	if pillar:IsA("BasePart") then
		-- 空から落ちてくる（光の柱の根元を地面まで下げる）
		tween(
			pillar,
			0.22,
			{ CFrame = pillar.CFrame - Vector3.new(0, 60, 0) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
	end
	p.wait(0.22)
	p.impact(1, WHITE)
	p.sfx("fx_impact")
	FxVfx.impactFrame()
	FxVfx.impactBurst(st.folder, st.body, glow(4), 30, Vector3.new(0, 2, 0))
	FxVfx.hitSparks(st.folder, st.origin * CFrame.new(0, 1, 0), glow(4), 80, 60)
	FxVfx.screenFlash(p.ctx.holder, WHITE, 0.9)
	FxVfx.shockwave(st.folder, st.origin * CFrame.new(0, 0.1, 0), glow(4), 22, 0.8)
	p.sfx("fx_shockwave")
	FxVfx.floor(st.folder, st.origin * CFrame.new(0, 0.06, 0), "crack", glow(4), 14, 0)
	FxVfx.debris(st.folder, base + Vector3.new(0, 0.5, 0), Color3.fromRGB(120, 112, 100), 28, 26)
	FxVfx.burst(st.folder, st.origin * CFrame.new(0, 2, 0), glow(4), 90, 30, 0.8)
	FxVfx.feathers(st.folder, st.origin * CFrame.new(0, 14, 0), glow(4), 60, 16)
	p.sfx("fx_feathers")
	local _, rays =
		FxVfx.glow(st.folder, st.body, "rays", glow(4), 26, { spin = 25, grow = 0.5, alpha = 0.15, front = -5 })
	st.rays = rays
	FxLighting.scene("dark", 0.5)
	st.spot.Brightness = 5
	st.circleSpeed = 90
	p.shot("high", 0.9, "inOut")
	p.wait(1.1)
end

-- 予告：暗転と地鳴り。光の粒が宝箱に吸い込まれ始める
E.omen = function(p)
	local st = p.st
	-- 暗転はプツッと切る（ゆっくり暗くしない）。一瞬だけ真っ黒になってから戻る
	local restore = FxVfx.powerOff()
	p.sfx("fx_power_off")
	FxLighting.scene("dark", 0)
	task.wait(0.22)
	restore()
	p.loop("fx_rumble") -- 地鳴りはふたが開くまで続ける
	FxCamera.shake(0.3, 0.22)
	st.spot.Brightness = 3.5
	st.circleSpeed = 60
	local smoke = FxVfx.emitter(st.body, "smoke", {
		LightEmission = 0.2,
		Color = ColorSequence.new(Color3.fromRGB(200, 180, 150)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1, 1.6),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(180, 10),
	})
	smoke:Emit(FxVfx.count(14))
	st.vortex = FxVfx.vortex(st.folder, st.root * CFrame.new(0, 2, 0), glow(p.sc.hold or 2), 7, 40)
	p.shot("low", 0.9 * p.tempo, "inOut")
	p.wait(1.0 * p.tempo)
	FxCamera.shake(0, 0)
end

-- ステップアップ：封印の石が1つずつ割れる（割れるたびに光が白 → 金へ、衝撃が大きく）
E.seals = function(p)
	local st = p.st
	p.shot("lock", 0.35 * p.tempo)
	p.wait(0.35 * p.tempo)
	for i = 1, p.sc.seals do
		local s = st.seals[i]
		local col = glow(i)
		p.sfx("fx_seal_break_" .. math.min(i, 4))
		FxVfx.burst(st.folder, s.CFrame, col, 24 + 16 * i, 10 + 6 * i, 0.4)
		FxVfx.glow(st.folder, s, "flare", col, 3 + 2 * i, { dur = 0.45, grow = 0.12 })
		FxVfx.debris(st.folder, s.Position, SEAL_BLUE, 4 + i, 8)
		FxVfx.hitSparks(st.folder, s.CFrame, col, 14 + 8 * i, 30)
		FxVfx.impactBurst(st.folder, s, col, 2.5 + 1.2 * i)
		if i == 4 then
			p.sfx("fx_impact")
			FxVfx.impactFrame()
		end
		s.Transparency = 1
		st.glow.Brightness = 1 + i * 1.5
		st.glow.Color = col
		p.impact(0.3 + 0.18 * i, if i == 4 then col else nil)
		if i == 4 then
			FxVfx.ringUp(st.folder, st.root * CFrame.new(0, 2.5, -1.9), col, 8, 0.5)
			FxVfx.screenFlash(p.ctx.holder, col, 0.6)
			FxLighting.flash(0.6)
		end
		p.wait((0.45 - 0.05 * i) * p.tempo)
	end
end

-- 擬似連：箱が跳ね、ふたが弾けて光線が噴き出し、叩きつけるように閉じる。回数ごとに大きく、3回目のあとは箱が浮く
E.falseStarts = function(p)
	local st = p.st
	local n = p.sc.falseStarts
	for k = 1, n do
		local col = glow(k + 1)
		local up = 0.8 + 0.7 * k
		p.shot(if k % 2 == 1 then "orbitL" else "orbitR", 0.3 * p.tempo)
		-- 溜め：小刻みに震え、稲妻が走る
		FxCamera.shake(0.12 + 0.05 * k)
		p.sfx("fx_lid_rattle")
		p.sfx("fx_lightning")
		for _ = 1, 1 + k do
			local a = math.random() * math.pi * 2
			FxVfx.lightning(
				st.folder,
				st.body.Position + Vector3.new(0, 0.8, 0),
				st.body.Position + Vector3.new(math.cos(a) * 5, 1 + math.random() * 3, math.sin(a) * 5),
				col,
				0.35,
				0.9
			)
		end
		for _ = 1, 4 do
			moveChest(
				st,
				CFrame.new((math.random() - 0.5) * 0.25, 0.05, 0)
					* CFrame.Angles(0, 0, math.rad((math.random() - 0.5) * 6)),
				0.05
			)
			task.wait(0.05)
		end
		-- 跳ねて、ふたが弾ける
		moveChest(
			st,
			CFrame.new(0, up, 0) * CFrame.Angles(math.rad(-6), math.rad(8 * k), 0),
			0.22,
			Enum.EasingStyle.Back
		)
		setLid(st, 22 + 12 * k, 0.18, Enum.EasingStyle.Quad)
		task.wait(0.12)
		local stopRays = lidRays(st, st.folder, col, 5 + 3 * k, 9 + 3 * k, true)
		p.sfx("fx_lid_burst")
		FxVfx.glow(
			st.folder,
			st.body,
			"flare",
			col,
			8 + 4 * k,
			{ dur = 0.5, grow = 0.1, offset = Vector3.new(0, 1.4, -0.9) } -- 開いた口の手前
		)
		FxVfx.burst(st.folder, mouthCFrame(st), col, 30 + 20 * k, 14, 0.45)
		FxVfx.hitSparks(st.folder, mouthCFrame(st), col, 20 + 10 * k, 35)
		FxVfx.impactBurst(st.folder, st.body, col, 6 + 2 * k, Vector3.new(0, 1.8, 0))
		st.glow.Brightness = 6 + 3 * k
		st.glow.Color = col
		st.circleSpeed += 40
		p.impact(0.35 + 0.12 * k, col)
		p.wait(0.42 * p.tempo)
		-- 叩きつけるように閉じる
		stopRays()
		setLid(st, 0, 0.1, Enum.EasingStyle.Quad)
		moveChest(st, CFrame.new(), 0.14, Enum.EasingStyle.Quad)
		task.wait(0.14)
		p.sfx("fx_lid_slam")
		FxCamera.shake(0.5 + 0.12 * k)
		FxCamera.punch(4)
		FxVfx.shockwave(st.folder, st.origin * CFrame.new(0, 0.08, 0), col, 8 + 3 * k, 0.5)
		FxVfx.impactBurst(st.folder, st.body, WHITE, 5 + 2 * k, Vector3.new(0, -1, -1.5))
		FxVfx.debris(st.folder, st.origin.Position + Vector3.new(0, 0.3, 0), STONE, 6 + 3 * k, 10)
		st.glow.Brightness = 2
		p.wait(0.3 * p.tempo)
	end
	if n >= 3 then
		-- 3回目のあと：箱が浮いて回り、光をまとう
		moveChest(st, CFrame.new(0, 2.4, 0) * CFrame.Angles(0, math.rad(180), 0), 0.9 * p.tempo, Enum.EasingStyle.Sine)
		p.shot("float", 0.9 * p.tempo, "inOut")
		st.aura.Rate = FxVfx.count(60)
		st.aura.Enabled = true
		p.wait(0.9 * p.tempo)
		moveChest(st, CFrame.new(0, 2.4, 0), 0.25, Enum.EasingStyle.Sine)
		p.wait(0.25)
	end
end

-- カットイン：その品で強くなる冒険者の板が飛び込む（台詞なし。枠の色で信頼度）
E.cutIn = function(p)
	local view = Session.view
	local item = p.ctx.item
	local best = if view and item then Upgrades.forItem(view, item.uid, master, ChestCommon.deps)[1] else nil
	local adv = if best and view then view.adventurers[best.advUid] else nil
	if adv == nil then
		return
	end
	local col = FRAME_COLOR[p.sc.cutIn] or C.bronze
	local camCf = FxCamera.current()
	local board = part(p.st.folder, {
		Name = "CutIn",
		Size = Vector3.new(4.6, 5.6, 0.1),
		CFrame = camCf * CFrame.new(-10, 0, -8),
		Color = col,
		Material = Enum.Material.Neon,
	})
	local gui = Instance.new("SurfaceGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(300, 380)
	gui.LightInfluence = 0
	gui.Parent = board
	local bust = ChestCommon.bust(Vector2.new(280, 360), adv.appearanceId)
	bust.Position = UDim2.fromOffset(10, 10)
	bust.Parent = gui
	FxVfx.glow(p.st.folder, board, "rays", col, 12, { spin = 40, dur = 1.2, alpha = 0.3 })
	tween(
		board,
		0.24,
		{ CFrame = camCf * CFrame.new(-2.6, -0.3, -8) * CFrame.Angles(0, 0, math.rad(-6)) },
		Enum.EasingStyle.Back
	)
	p.sfx("fx_cutin")
	task.wait(0.2)
	p.impact(0.35, col)
	p.wait(0.95 * p.tempo)
	tween(board, 0.18, { CFrame = camCf * CFrame.new(10, 0, -8) }, Enum.EasingStyle.Quad)
	task.delay(0.22, function()
		board:Destroy()
	end)
	p.wait(0.15)
end

-- チャンスボタン：箱が浮いて震え、光が吸い込まれる中で Open を押す（大以上）
E.chance = function(p)
	local st = p.st
	p.shot("front", 0.4)
	if st.root.Position.Y - st.origin.Position.Y < 1 then
		moveChest(st, CFrame.new(0, 1.2, 0), 0.5, Enum.EasingStyle.Sine)
	end
	local vx = st.vortex
	if vx then
		vx.Rate = FxVfx.count(90)
		vx.Enabled = true
	else
		st.vortex = FxVfx.vortex(st.folder, st.root * CFrame.new(0, 2, 0), glow(p.sc.hold or 3), 7, 60)
	end
	local pressed = false
	local btn = Components.button({
		kind = "gold",
		width = 320,
		icon = "@chest",
		label = Words.open,
		name = "FxOpen",
		glyph = "A",
		onClick = function()
			pressed = true
		end,
	})
	local face = btn:FindFirstChild("Face")
	if face then
		face:SetAttribute("Sfx", "none") -- 押した音はふたが開く fx_open（E.open）で鳴らす
	end
	p.loop("fx_chance_loop")
	btn.AnchorPoint = Vector2.new(0.5, 1)
	btn.Position = UDim2.new(0.5, 0, 1, -150)
	btn.ZIndex = 25
	btn.Parent = p.ctx.holder
	Motion.pulse(btn)
	local aura =
		FxVfx.aura(st.folder, st.origin * CFrame.new(0, 0.5, 0), glow(p.sc.hold or 3), Vector3.new(6, 0.5, 4), 30)
	local t0 = os.clock()
	local nextArc = 0
	while not pressed and not p.ctx.skipped() and p.ctx.alive() do
		local k = math.min(1, (os.clock() - t0) / 3)
		FxCamera.shake(0.03 + 0.04 * k)
		st.glow.Brightness = 2 + 3 * k + math.sin(os.clock() * 12)
		if os.clock() > nextArc then
			nextArc = os.clock() + 0.25 - 0.15 * k
			p.sfx("fx_lightning")
			local a = math.random() * math.pi * 2
			FxVfx.lightning(
				st.folder,
				st.body.Position + Vector3.new(0, 1, 0),
				st.body.Position + Vector3.new(math.cos(a) * 4.5, math.random() * 3, math.sin(a) * 4.5),
				glow(p.sc.hold or 3),
				0.2,
				0.8
			)
		end
		task.wait(0.05)
	end
	aura.Enabled = false
	p.stopLoop("fx_chance_loop")
	btn:Destroy()
	FxCamera.punch(6)
end

-- 品のカードが、回りながら宝箱から飛び出す（開く演出の締め。別の世界の演出でも使う）
local function popCard(p: Player)
	local st, sc = p.st, p.sc
	makeCard(st, p.ctx.item, sc.climbFrom)
	st.cardBase = st.root * CFrame.new(0, 1.6, 0)
	spinCard(st, 0.6 * p.tempo, 2, Enum.EasingStyle.Quad)
	p.sfx("fx_card_spin")
	local v = Instance.new("CFrameValue")
	v.Value = st.cardBase :: CFrame
	local conn = v.Changed:Connect(function(cf)
		st.cardBase = cf
	end)
	local t = TweenService:Create(
		v,
		TweenInfo.new(0.6 * p.tempo, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Value = st.origin * CFrame.new(0, 5.4, -0.5) }
	)
	t.Completed:Connect(function()
		conn:Disconnect()
		v:Destroy()
	end)
	t:Play()
	if st.root.Position.Y - st.origin.Position.Y > 0.5 then
		moveChest(st, CFrame.new(), 0.5, Enum.EasingStyle.Bounce)
	end
	p.shot("card", 0.6 * p.tempo)
	p.wait(0.65 * p.tempo)
end

-- 開く：ふたが吹き飛ぶように開き、光線と光の筋があふれ、カードが回りながら飛び出す
E.open = function(p)
	local st, sc = p.st, p.sc
	local col = glow(sc.level)
	local vx = st.vortex
	if vx then
		vx.Enabled = false
	end
	p.stopLoop("fx_rumble")
	p.shot("lid", 0.22 * p.tempo)
	p.wait(0.15 * p.tempo)
	p.sfx("fx_open")
	setLid(st, LID_OPEN, 0.4, Enum.EasingStyle.Back)
	task.wait(0.06)
	p.sfx("fx_burst")
	p.sfx("fx_impact")
	local stopRays = lidRays(st, st.folder, col, 6 + 3 * sc.level, 10 + 4 * sc.level, false)
	task.delay(0.45, stopRays) -- カードが出る前に消す（光線がカードを突き抜けて見えないように）
	FxVfx.impactFrame()
	FxVfx.impactBurst(st.folder, st.body, col, 9 + 4 * sc.level, Vector3.new(0, 2, 0))
	FxVfx.hitSparks(st.folder, gapCFrame(st), col, 30 + 15 * sc.level, 40)
	if sc.level >= 2 then
		FxVfx.aura(st.folder, st.origin * CFrame.new(0, 1, 0), col, Vector3.new(6, 0.5, 4), 20 + 10 * sc.level)
	end
	FxVfx.glow(
		st.folder,
		st.body,
		"flare",
		col,
		10 + 5 * sc.level,
		{ dur = 0.7, grow = 0.12, offset = Vector3.new(0, 1.3, 0) }
	)
	if st.rays == nil then
		local _, rays = FxVfx.glow(
			st.folder,
			st.body,
			"rays",
			col,
			10 + 5 * sc.level,
			{ spin = 18, grow = 0.4, alpha = 0.25, offset = Vector3.new(0, 2.6, 1), front = -5 } -- カードより奥（交わって切れ目が出ないように）
		)
		st.rays = rays
	end
	FxVfx.burst(st.folder, gapCFrame(st), col, 40 + 30 * sc.level, 18 + 4 * sc.level, 0.55)
	st.glow.Brightness = 10
	FxLighting.scene("reveal", 0.3)
	FxLighting.flash(0.4 + 0.15 * sc.level)
	p.impact(0.35 + 0.15 * sc.level, col)
	if sc.level >= 2 then
		FxVfx.shockwave(st.folder, st.origin * CFrame.new(0, 0.08, 0), col, 10 + 5 * sc.level, 0.6)
		p.sfx("fx_shockwave")
	end
	if sc.level >= 3 then
		FxVfx.ringUp(st.folder, st.root * CFrame.new(0, 3, 0), col, 10, 0.6)
		FxVfx.debris(st.folder, st.origin.Position + Vector3.new(0, 0.4, 0), STONE, 14, 16)
		FxVfx.screenFlash(p.ctx.holder, col, 0.5)
	end
	popCard(p)
end

-- 昇格：カードが回るたびに格が1つ上がる（縁・光・札・光の筋の色が変わる）。最後の回転はゆっくり、止まったら大爆発
-- D-141：climbFrom から実際の格まで。実際より上は見せない
E.climb = function(p)
	local st, sc = p.st, p.sc
	local card = st.card
	if card == nil then
		return
	end
	local label = makeLabel(card)
	local function show(rank: number)
		local col = ChestCommon.rarityColor(rank)
		label.Text = ChestCommon.rarityLabel(rank)
		label.TextColor3 = col
		paintCard(card, rank)
		local rays = st.rays
		if rays then
			rays.ImageColor3 = col
		end
	end
	show(sc.climbFrom)
	p.wait(0.3 * p.tempo)
	local steps = sc.rank - sc.climbFrom
	for i = 1, steps do
		local rank = sc.climbFrom + i
		local last = i == steps
		local spin = if last then 0.95 * p.tempo else 0.4 * p.tempo
		spinCard(st, spin, if last then 2 else 1, if last then Enum.EasingStyle.Quint else Enum.EasingStyle.Quad)
		p.sfx("fx_card_spin")
		if last then
			p.shot("cardClose", spin, "inOut")
		else
			p.shot(if i % 2 == 1 then "cardOrbitL" else "cardOrbitR", spin, "out")
		end
		p.wait(spin * (if last then 0.82 else 0.55))
		show(rank)
		if last then
			revealFace(card) -- 最後の回転で初めて品が見える（閃光で入れ替わりを隠す）
			p.sfx("fx_reveal_rank_" .. math.clamp(rank, 1, 6))
			p.revealed = not p.ctx.skipped()
			p.sfx("fx_impact")
			FxVfx.impactFrame()
		else
			p.sfx("fx_climb_" .. math.clamp(rank - 1, 1, 5)) -- 格が1つ上がる（格ごとに高い音）
		end
		local col = ChestCommon.rarityColor(rank)
		FxVfx.hitSparks(st.folder, card.CFrame, col, if last then 60 else 24, if last then 50 else 30)
		FxVfx.impactBurst(st.folder, card, col, if last then 16 else 8, nil, 1.5)
		FxVfx.burst(
			st.folder,
			card.CFrame,
			col,
			(if last then 120 else 40) + 10 * rank,
			if last then 30 else 16,
			if last then 0.8 else 0.5
		)
		FxVfx.ringUp(st.folder, inFront(card, 1.2), col, if last then 14 else 6, if last then 0.7 else 0.4)
		FxVfx.glow(
			st.folder,
			card,
			"flare",
			col,
			if last then 22 else 9,
			{ dur = if last then 0.9 else 0.35, grow = 0.1, front = 1.5 }
		)
		p.impact(if last then 0.85 else 0.35, col)
		if last then
			FxVfx.screenFlash(p.ctx.holder, col, 0.8)
			FxLighting.flash(1)
			FxVfx.shockwave(st.folder, st.origin * CFrame.new(0, 0.08, 0), col, 26, 0.8)
			p.sfx("fx_shockwave")
			label.TextSize = 80
			tween(label, 0.35, { TextSize = 52 }, Enum.EasingStyle.Back)
			if sc.level >= 3 or rank >= 4 then
				FxVfx.feathers(st.folder, st.origin * CFrame.new(0, 13, 0), col, 50 + 10 * sc.level, 14)
				p.sfx("fx_feathers")
			end
		end
		p.wait(if last then 0.5 else 0.15)
	end
	if steps == 0 then
		-- 上がらない（小）：1回転して表を見せる
		local spin = 0.45 * p.tempo
		spinCard(st, spin, 1, Enum.EasingStyle.Quad)
		p.sfx("fx_card_spin")
		p.wait(spin * 0.6)
		revealFace(card)
		p.sfx("fx_reveal_rank_" .. math.clamp(sc.rank, 1, 6))
		p.revealed = not p.ctx.skipped()
		local col = ChestCommon.rarityColor(sc.rank)
		FxVfx.burst(st.folder, card.CFrame, col, 30, 12, 0.45)
		FxVfx.hitSparks(st.folder, card.CFrame, col, 18, 25)
		FxVfx.impactBurst(st.folder, card, col, 7, nil, 1.5)
		p.impact(0.25, col)
		p.wait(0.3)
	end
end

-- エンチャント開眼：紫の粒が吸い込まれ → 弾けて背景が紫に染まる（高ランクは効果の語）
E.enchant = function(p)
	local st, sc = p.st, p.sc
	local card = st.card
	local item = p.ctx.item
	if card == nil or sc.enchantTier <= 0 or item == nil then
		return
	end
	local purple = if sc.enchantTier >= 3
		then C.enchantHigh
		elseif sc.enchantTier == 2 then C.enchantMid
		else C.enchantLow
	local bright = C.enchantHigh
	local v = FxVfx.vortex(st.folder, card.CFrame, bright, 4, 30 * sc.enchantTier)
	p.wait((0.25 + 0.15 * sc.enchantTier) * p.tempo)
	v.Enabled = false
	local gui = card:FindFirstChildOfClass("SurfaceGui")
	local bg = if gui then gui:FindFirstChild("Bg") :: Frame? else nil
	if bg then
		tween(bg, 0.3, { BackgroundColor3 = ChestCommon.equipBg(item, C.ch13) })
	end
	FxVfx.burst(st.folder, card.CFrame, bright, 30 + 30 * sc.enchantTier, 14, 0.5)
	p.sfx("fx_enchant")
	FxVfx.ringUp(st.folder, inFront(card, 1.2), bright, 4 + 3 * sc.enchantTier, 0.5)
	local aura = FxVfx.emitter(card, "sparkle", {
		Rate = FxVfx.count(20 * sc.enchantTier),
		Speed = NumberRange.new(1, 3),
		Lifetime = NumberRange.new(0.8, 1.4),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = FxVfx.fade(),
		Color = ColorSequence.new(bright),
	})
	aura.Enabled = true
	p.impact(0.2 + 0.15 * sc.enchantTier, purple)
	if sc.enchantTier >= 3 then
		FxVfx.screenFlash(p.ctx.holder, bright, 0.5)
		local label = card:FindFirstChild("Label") :: BillboardGui?
		local t = if label then label:FindFirstChildOfClass("TextLabel") else nil
		local mod = ChestCommon.topModifier(item) -- 複数あれば一番ランクの高いもの（D-410）
		if t and mod then
			t.Text = Loc.modifierDesc(mod) -- 効果の行は表から（D-437）
			t.TextColor3 = bright
			t.TextSize = 72
			tween(t, 0.3, { TextSize = 52 }, Enum.EasingStyle.Back)
		end
	end
	p.wait(0.55 * p.tempo)
end

-- 余韻（大以上）：カードのまわりをゆっくり回り込み、光と羽根の中で見せる
E.finale = function(p)
	local st, sc = p.st, p.sc
	if sc.level < 3 or st.card == nil then
		return
	end
	local col = ChestCommon.rarityColor(sc.rank)
	p.sfx("fx_finale_sting")
	if sc.level >= 4 then
		FxVfx.spinFloor(st.folder, st.origin * CFrame.new(0, 0.3, 0), "rune", col, 16, -30, 0.4)
		FxVfx.spinFloor(st.folder, st.origin * CFrame.new(0, 8.5, 0), "rune", col, 7, 50, 0.3)
		FxVfx.feathers(st.folder, st.origin * CFrame.new(0, 14, 0), col, 40, 18)
		p.sfx("fx_feathers")
	end
	p.shot("cardOrbitR", 1.1 * p.tempo, "inOut")
	p.wait(0.6 * p.tempo)
	p.shot("card", 0.7 * p.tempo, "inOut")
	p.wait(0.6 * p.tempo)
end

-- 別の世界の演出（最大だけ。docs/reports/ChestFx_max8_design.md）。キーは台本の world
local WORLDS: { [string]: (p: any, tools: Meadow.Tools) -> () } = {
	meadow = Meadow.run,
	worldtree = WorldTree.run,
	ocean = Ocean.run,
	clockwork = Clockwork.run,
	pillar = Pillar.run,
	starforge = Starforge.run,
	dragon = DragonHoard.run,
	warp = Warp.run,
}

-- 別の世界の絵を、舞台ができた瞬間から用意する
local WARM: { [string]: (folder: Instance, origin: CFrame) -> () } = {
	meadow = Meadow.warm,
	worldtree = WorldTree.warm,
	ocean = Ocean.warm,
	clockwork = Clockwork.warm,
	pillar = Pillar.warm,
	starforge = Starforge.warm,
	dragon = DragonHoard.warm,
	warp = Warp.warm,
}

-- 舞台の宝箱（とカード）を、その場所へ移す。ショットは origin からの相対なので、画面の中の見え方は変わらない
local function moveStage(st: Stage, origin: CFrame)
	local card = st.cardBase
	if card then
		st.cardBase = origin * st.origin:ToObjectSpace(card)
	end
	st.root = origin * st.origin:ToObjectSpace(st.root)
	st.origin = origin
	pose(st)
end

-- 宝箱の位置（舞台の真ん中からの相対）とふたの角度を、その場で決める（毎フレーム動かす踊り用）
local function setChest(st: Stage, at: CFrame, lid: number)
	st.root = st.origin * at
	st.lidAngle = lid
	pose(st)
end

-- 部屋の飾り（封印の石・台座のまわりの光る石）を外す
local function bare(st: Stage)
	for _, list in { st.seals, st.lanterns } do
		for _, s in list do
			s:Destroy()
		end
		table.clear(list)
	end
end

-- 別の世界：停電から品が見えるまでを、その世界で演じて部屋へ戻る
E.world = function(p)
	local run = WORLDS[p.sc.world]
	if run == nil then
		return
	end
	run(p, {
		outage = outage,
		moveStage = moveStage,
		setChest = setChest,
		setLid = setLid,
		lidRays = lidRays,
		bare = bare,
		popCard = popCard,
		climb = E.climb,
	})
	if p.ctx.alive() and not p.ctx.skipped() then
		FxLighting.scene("reveal", 0)
		p.shot("card", 0.8, "inOut")
	end
end

local function order(sc: any, full: boolean): { string }
	local list = {}
	if full and sc.world then
		return { "world", "enchant" }
	end
	if full then
		if sc.lock then
			table.insert(list, "lock")
		end
		if sc.omen then
			table.insert(list, "omen")
		end
		table.insert(list, "seals")
		if sc.falseStarts > 0 then
			table.insert(list, "falseStarts")
		end
		if sc.cutIn ~= "none" then
			table.insert(list, "cutIn")
		end
		if sc.chance then
			table.insert(list, "chance")
		end
	end
	table.insert(list, "open")
	table.insert(list, "climb")
	table.insert(list, "enchant")
	if full then
		table.insert(list, "finale")
	end
	return list
end

local function letterbox(holder: Frame)
	for _, top in { true, false } do
		local bar = new("Frame", {
			Name = "Letterbox",
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			Position = UDim2.fromScale(0, if top then 0 else 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = holder,
		})
		tween(bar, 0.3, { Size = UDim2.fromScale(1, 0.12) })
	end
end

local function cleanup(st: Stage)
	local leave = st.leaveWorld
	if leave then
		st.leaveWorld = nil
		leave()
	end
	FxWorld.leave()
	for _, c in st.conns do
		c:Disconnect()
	end
	st.folder:Destroy()
end

function FxDirector.play(ctx: Ctx, done: () -> ())
	generation += 1
	local sc = ctx.res.fxScript
	if sc == nil then
		sc = {
			level = ctx.level,
			rank = ctx.res.rank or 1,
			climbFrom = ctx.res.rank or 1,
			enchantTier = if ctx.item then ChestCommon.enchantTier(ctx.item) else 0,
			omen = false,
			seals = 1,
			falseStarts = 0,
			cutIn = "none",
			chance = false,
			lock = false,
			hold = 0,
			holdFrom = 0,
		}
	end
	-- 3D の強さは「小」を 1 として数える（段の番号は一覧の段の分だけ1つ上：D-363）
	sc = table.clone(sc)
	sc.level = math.max(1, sc.level - (ChestFx.SMALL - 1))
	local old = stage
	if old then
		cleanup(old)
	end
	local lf = lineupFolder
	if lf then
		lineupFolder = nil
		lf:Destroy()
	end
	local st = buildStage()
	stage = st
	local warm = if ctx.full and sc.world then WARM[sc.world] else nil
	if warm then
		warm(st.folder, st.origin)
	end
	FxCamera.begin()
	FxLighting.begin()
	letterbox(ctx.holder)
	local tempo = TEMPO[math.clamp(sc.level, 1, #TEMPO)]
	local myGen = generation
	local loops: { [string]: () -> () } = {}
	local hushed = false
	local function stopLoop(key: string)
		local stop = loops[key]
		if stop then
			loops[key] = nil
			stop()
		end
	end
	-- 舞台の終わり・飛ばした・片付け：ループの音を止め、無音（hush）を戻す
	local function quiet()
		for key in loops do
			stopLoop(key)
		end
		if hushed then
			hushed = false
			if myGen == generation then
				Sfx.hush(false)
			end
		end
	end
	quietCurrent = quiet
	local p: Player = {
		st = st,
		sc = sc,
		ctx = ctx,
		tempo = tempo,
		wait = function(seconds: number)
			if ctx.skipped() or not ctx.alive() then
				return
			end
			task.wait(seconds / math.max(1, ctx.speed()))
		end,
		shot = function(name: string, seconds: number, ease: string?)
			local cf, fov = shotCFrame(st, name)
			if ctx.skipped() then
				FxCamera.cut(cf, fov)
			else
				FxCamera.move(cf, seconds / math.max(1, ctx.speed()), ease or "out", fov)
			end
		end,
		impact = function(power: number, color: Color3?)
			if ctx.skipped() then
				return
			end
			FxCamera.punch(3 + 7 * power)
			FxCamera.shake(0.2 + 0.6 * power)
			if power >= 0.5 then
				FxVfx.speedLines(ctx.holder, color, 0.35 + 0.2 * power)
			end
		end,
		sfx = function(key: string)
			if ctx.skipped() or not ctx.alive() then
				return
			end
			Sfx.play(key)
		end,
		loop = function(key: string)
			if ctx.skipped() or not ctx.alive() or loops[key] then
				return
			end
			loops[key] = Sfx.loop(key)
		end,
		stopLoop = stopLoop,
		hush = function()
			if ctx.skipped() or not ctx.alive() then
				return
			end
			hushed = true
			Sfx.hush(true)
		end,
		revealed = false,
	}
	-- 期待の光（保留の光）。保留変化なら一段下から上げる
	local hold = sc.hold or 0
	-- 並ぶ場面で見せた光から始める（確変なら弱い光 1 から：D-470）。並ぶ場面がなければ holdFrom
	local from = if ctx.lineup then (sc.lineup or sc.holdFrom or hold) else (sc.holdFrom or hold)
	if hold > 0 then
		st.aura.Color = ColorSequence.new(glow(math.max(1, from)))
		st.aura.Rate = FxVfx.count(8 * math.max(1, from))
		st.aura.Enabled = true
	end
	st.spot.Brightness = 1.5
	FxLighting.scene("dim", 0.4)
	-- 並ぶ場面から来たとき：暗転の間に引きの絵へ切り替え、暗転を明ける（寄った絵から舞台の宝箱が大写しにならない）
	local dip = ctx.holder:FindFirstChild("LineupDip")
	if dip and dip:IsA("Frame") then
		local cf, fov = shotCFrame(st, "wide")
		FxCamera.cut(cf, fov)
		tween(dip, 0.3, { BackgroundTransparency = 1 })
		task.delay(0.35, function()
			dip:Destroy()
		end)
	else
		p.shot("wide", 0.8, "inOut")
	end
	p.sfx("fx_stage_in")
	p.wait(0.8)
	if hold > 0 and from < hold and (ctx.full or ctx.lineup) then
		-- 保留変化：光が一段ずつ上がる。2段以上の上がり（確変：D-470）は1段ごとに強く打つ
		local jump = hold - from >= 2
		for lv = math.max(1, from + 1), hold do
			p.sfx("chest_hold_up")
			st.aura.Color = ColorSequence.new(glow(lv))
			st.aura.Rate = FxVfx.count(10 * lv)
			st.glow.Brightness = if jump then lv * 1.5 else st.glow.Brightness
			FxVfx.burst(st.folder, st.root * CFrame.new(0, 1.6, 0), glow(lv), if jump then 60 else 40, 10, 0.5)
			FxVfx.ringUp(st.folder, st.root * CFrame.new(0, 1.6, 0), glow(lv), if jump then 4 + lv * 2 else 6, 0.4)
			p.impact(if jump then 0.35 + 0.12 * lv else 0.3, glow(lv))
			if jump and lv == hold then
				p.sfx("chest_sleeper") -- 確変：弱い光から本当の光まで上がり切った一打
				FxLighting.flash(0.6)
				FxVfx.screenFlash(ctx.holder, glow(lv), 0.5)
			end
			p.wait(if jump then 0.45 else 0.35)
		end
	end
	p.shot("front", 0.6 * tempo)
	p.wait(0.4 * tempo)
	for _, name in order(sc, ctx.full) do
		if not ctx.alive() then
			quiet()
			return
		end
		local fn = FxDirector.elements[name]
		if fn then
			fn(p)
		end
	end
	if ctx.skipped() then
		st.lidAngle = LID_OPEN
		st.root = st.origin
		pose(st)
		local card = st.card or makeCard(st, ctx.item, sc.rank)
		paintCard(card, sc.rank)
		revealFace(card)
		st.cardBase = st.origin * CFrame.new(0, 5.4, -0.5)
		st.cardSpin = 0
		local cf, fov = shotCFrame(st, "card")
		FxCamera.cut(cf, fov)
	end
	quiet()
	if ctx.skipped() and ctx.alive() and not p.revealed then
		Sfx.play("fx_reveal_rank_" .. math.clamp(sc.rank, 1, 6)) -- 飛ばしたときも、表が見えた瞬間の音は1回鳴らす
	end
	if ctx.alive() then
		done()
	end
end

-- 宝箱が並ぶ場面（D-470）。レア演出の前に、この回に明かす宝箱（最大5つ）を一覧の開封順に左から並べる。
-- それぞれ台本の lineup の光（0 なし〜4 強い金）で光らせて期待を煽る。確変の箱（本当は強いのに lineup = 1）はここでは弱く見せる。
-- 終わったら舞台は残したまま done()。最初の明かす舞台（play）を作るときに消える
export type LineupCtx = {
	holder: Frame,
	results: { any }, -- 明かす順の開封の結果（fxScript を持つ）
	speed: () -> number,
	skipped: () -> boolean,
	alive: () -> boolean,
}
local LINEUP_GAP = 6.4 -- 宝箱の間（台座の直径 4.4 ＋ すき間）
local LINEUP_ARC = 0.9 -- 外の宝箱ほど奥へ下げる量（真ん中から k 個目で k² × これ。弧に並べて舞台らしく）
local LINEUP_SCALE = 0.55 -- 明かす舞台の宝箱に対する大きさ
local LINEUP_FOV = 38 -- 縦の画角（度）。横に入りきらないときはカメラを引く（画角は変えない＝ゆがまない）
local LINEUP_PED = 1.0 -- 台座の高さ（宝箱はこの上に乗る）
local LINEUP_TILT = 0.3 -- カメラの見下ろし（高さ ÷ 距離）

-- i 番目の宝箱の台の上の位置（台の座標。+X が画面の左、+Z が奥）
local function lineupSlot(i: number, n: number): Vector3
	local k = (n + 1) / 2 - i
	return Vector3.new(k * LINEUP_GAP, 0, k * k * LINEUP_ARC)
end

-- 列の全体が入るカメラ（D-470）。端末の画面の縦横比で横の画角が変わるので、毎回 ViewportSize から距離を決める。
-- いちばん横に狭いのはタブレット（4:3）。上下は黒帯（letterbox 12%）で隠れるが、列は横に長いので横で決まる。
-- 台座の四隅と宝箱の上を実際に画面へ投げ、いちばん外の点が横の半分の LINEUP_FILL に来る距離にする
local LINEUP_FILL = 0.8 -- 端の台座が横の半分のどこまで来てよいか（光の玉・光線の広がりの分を残す）
local function lineupCamera(origin: CFrame, n: number, closer: number): CFrame
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local aspect = math.max(1, vp.X / math.max(1, vp.Y))
	local tanH = math.tan(math.rad(LINEUP_FOV / 2)) * aspect
	local edgeBack = ((n - 1) / 2) ^ 2 * LINEUP_ARC
	local look = Vector3.new(0, LINEUP_PED + 1.4, edgeBack * 0.35)
	local function at(dist: number): CFrame
		return CFrame.lookAt(look + Vector3.new(0, dist * LINEUP_TILT, -dist), look)
	end
	-- 画面の横の半分に対して、いちばん外の点がどこに来るか（1 で端）
	local function worst(cf: CFrame): number
		local w = 0
		for i = 1, n do
			local c = lineupSlot(i, n)
			for _, dx in { -2.4, 2.4 } do
				for _, dz in { -2.4, 2.4 } do
					for _, y in { 0, LINEUP_PED + 1.8 } do
						local q = cf:PointToObjectSpace(c + Vector3.new(dx, y, dz))
						if q.Z < -0.1 then
							w = math.max(w, math.abs(q.X) / -q.Z / tanH)
						end
					end
				end
			end
		end
		return w
	end
	local dist = 14
	for _ = 1, 4 do -- 外の点の位置は距離にほぼ反比例するので、数回で合う
		dist = math.max(dist * worst(at(dist)) / LINEUP_FILL, 12)
	end
	local cf = at(dist * closer)
	return origin * cf
end

local function lineupChest(folder: Instance, cf: CFrame): (Model, BasePart)
	local assets = ReplicatedStorage:FindFirstChild("FxAssets")
	local template = if assets then assets:FindFirstChild("Chest") else nil
	if template and template:IsA("Model") and template:FindFirstChild("Body") then
		local m = template:Clone()
		m:ScaleTo(m:GetScale() * LINEUP_SCALE) -- 模型は元の大きさから縮めてある。今の倍率に掛ける
		m:PivotTo(cf)
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			end
		end
		m.Parent = folder
		return m, m:FindFirstChild("Body") :: BasePart
	end
	local m = Instance.new("Model")
	m.Name = "Chest"
	local body = part(m, {
		Name = "Body",
		Size = Vector3.new(2.2, 1.3, 1.5),
		CFrame = cf * CFrame.new(0, 0.65, 0),
		Color = Color3.fromRGB(110, 70, 38),
		Material = Enum.Material.WoodPlanks,
	})
	m.PrimaryPart = body
	m.Parent = folder
	return m, body
end

-- 宝箱1つ分の台座（明かす舞台の台座を小さくした形：石の2段と金の縁）
local function lineupPedestal(folder: Instance, at: CFrame)
	local function disc(name: string, h: number, d: number, y: number, color: Color3, mat: Enum.Material)
		part(folder, {
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, d, d),
			CFrame = at * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = mat,
		})
	end
	disc("PedestalBase", 0.5, 4.8, 0.25, Color3.fromRGB(78, 74, 70), Enum.Material.Basalt)
	disc("Pedestal", 0.5, 4.2, 0.75, Color3.fromRGB(112, 104, 96), Enum.Material.Marble)
	disc("PedestalRim", 0.08, 4.35, LINEUP_PED - 0.05, Color3.fromRGB(196, 158, 80), Enum.Material.Metal)
end

-- 閉じたふたの隙間から漏れる光（D-470）。ふたと胴の合わせ目（胴の上の縁：手前の辺と左右の辺）に光る線を引き、
-- そこから光の刃を手前と外へ短く広げる（上へ立てるとたてがみのように見えた。中央の目印 Gap は奥にあるので使わない）
local function seamLight(folder: Instance, body: BasePart, base: CFrame, color: Color3, lv: number)
	local img = Art.fx("beam")
	-- 合わせ目の高さの台の向きの座標（X が宝箱の幅＝画面の左右、-Z が手前）。胴は台座の上に底を置いている
	local edge = seamOf(body) * (if body:GetAttribute("Seam") then LINEUP_SCALE else 1) -- 属性は元の大きさの値
	local seam = base * CFrame.new(0, LINEUP_PED + edge.Y, 0)
	local hw, hd = edge.X, edge.Z
	local edges = {
		{ name = "SeamFront", size = Vector3.new(hw * 2, 0.06, 0.06), at = Vector3.new(0, 0, -hd) },
		{ name = "SeamLeft", size = Vector3.new(0.06, 0.06, hd * 2), at = Vector3.new(hw, 0, 0) },
		{ name = "SeamRight", size = Vector3.new(0.06, 0.06, hd * 2), at = Vector3.new(-hw, 0, 0) },
	}
	local front: BasePart? = nil
	for _, e in edges do
		local line = part(folder, {
			Name = e.name,
			Size = e.size,
			CFrame = seam * CFrame.new(e.at),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 1,
		})
		tween(line, 0.25, { Transparency = 0.05 })
		if e.name == "SeamFront" then
			front = line
		end
	end
	-- 合わせ目の手前の真ん中に小さな点の光（胴の前の面を照らす。横長の光の絵は芯が丸い塊に見えたので使わない）
	if front then
		local l = Instance.new("PointLight")
		l.Range = 4 + lv
		l.Brightness = 2
		l.Color = color
		l.Shadows = false
		l.Parent = front
	end
	if img == nil then
		return
	end
	local holder = FxVfx.anchor(folder, seam)
	local beams = {}
	local function blade(from: Vector3, dir: Vector3)
		local a0 = Instance.new("Attachment")
		a0.Position = from
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.Position = from + dir * (0.8 + lv * 0.22 + math.random() * 0.35)
		a1.Parent = holder
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.Texture = img
		b.TextureSpeed = 1.5
		b.Width0 = 0.12
		b.Width1 = 0.7 + lv * 0.15
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = 3
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		b.Parent = holder
		table.insert(beams, b)
	end
	-- 手前の辺：手前へ、端ほど外へ、少しだけ上
	local n = 3 + lv
	for j = 1, n do
		local u = (j - 0.5) / n * 2 - 1
		blade(Vector3.new(u * hw, 0, -hd), Vector3.new(u * 0.5, 0.18 + math.random() * 0.12, -1).Unit)
	end
	-- 左右の辺：外へ（少し手前・少し上）
	for _, side in { 1, -1 } do
		for j = 1, 2 do
			local w = (j - 0.5) / 2 * 2 - 1
			blade(Vector3.new(side * hw, 0, w * hd), Vector3.new(side, 0.2 + math.random() * 0.1, -0.3).Unit)
		end
	end
	-- 漏れる光がちらつく
	task.spawn(function()
		while holder.Parent do
			for _, b in beams do
				b.Width1 = (0.7 + lv * 0.15) * (0.75 + math.random() * 0.5)
			end
			task.wait(0.06)
		end
	end)
end

-- 光の段ごとの見せ方（D-470）。炎のように揺らぐ粒は使わず、足もとの魔法陣・後ろの光の玉・立ちのぼる小さな星で光らせる。
-- 1 白：魔法陣と光の玉だけ（確変の箱もこれ）／2：はねて星がはじける／3：ふたの隙間から光線・輪・揺れ／4：光の柱と閃光
local function lineupLight(
	folder: Instance,
	body: BasePart,
	base: CFrame,
	lv: number,
	spot: SpotLight,
	sfx: (string) -> ()
)
	local color = glow(lv)
	local foot = base * CFrame.new(0, LINEUP_PED + 0.03, 0)
	local rune, runeDecal = FxVfx.spinFloor(folder, foot, "rune", color, 3.2 + lv * 0.5, 30 + lv * 12, 1)
	if runeDecal then
		tween(runeDecal, 0.35, { Transparency = 0.22 - lv * 0.05 })
	end
	if rune then
		rune.Size = Vector3.new(0.5, 0.05, 0.5)
		tween(rune, 0.35, { Size = Vector3.new(3.2 + lv * 0.5, 0.05, 3.2 + lv * 0.5) }, Enum.EasingStyle.Back)
	end
	FxVfx.glow(folder, body, "orb", color, 4 + lv * 1.6, {
		offset = Vector3.new(0, 0.4, 0),
		front = -1.2, -- 宝箱の後ろに
		alpha = 0.2 - lv * 0.04,
		grow = 0.35,
	})
	local light = Instance.new("PointLight")
	light.Range = 7 + lv * 3
	light.Color = color
	light.Brightness = 0
	light.Shadows = false
	light.Parent = body
	tween(light, 0.35, { Brightness = 1.2 + lv * 1.4 })
	-- 上からの光も光の色と強さに（光らない箱は暗いまま残り、差が見える）
	tween(spot, 0.35, { Brightness = 2 + lv * 0.8, Color = color:Lerp(Color3.fromRGB(255, 230, 190), 0.4) })
	local motes = FxVfx.emitter(FxVfx.anchor(folder, foot * CFrame.new(0, 0.6, 0)), "sparkle", {
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.22 + lv * 0.05),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(0.8, 1.6 + lv * 0.5),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(15, 15),
		Rate = 4 + lv * 5,
		LightEmission = 1,
	})
	motes.Enabled = true
	if lv >= 2 then
		FxVfx.burst(folder, body.CFrame * CFrame.new(0, 0.8, 0), color, 10 * lv, 5 + lv * 2, 0.35)
		sfx("chest_hold_up")
	else
		sfx("chest_hold")
	end
	if lv >= 3 then
		sfx("chest_lineup_hot") -- 強い光で期待を煽る
		seamLight(folder, body, base, color, lv)
		FxVfx.ringUp(folder, foot, color, 2.5 + lv, 0.5)
		FxCamera.shake(0.08 * lv)
	end
	if lv >= 4 then
		FxVfx.pillar(folder, foot.Position, 30, 2.6, color)
		FxVfx.glow(folder, body, "flare", color, 9, { spin = 40, offset = Vector3.new(0, 1, 0), front = 1, dur = 0.8 })
		FxLighting.flash(0.3)
	end
end

function FxDirector.lineup(ctx: LineupCtx, done: () -> ())
	generation += 1
	local old = stage
	if old then
		stage = nil
		cleanup(old)
	end
	if lineupFolder then
		(lineupFolder :: Folder):Destroy()
	end
	local n = #ctx.results
	local top, size = mapTop()
	local origin = CFrame.new(top + Vector3.new(size.X / 2 + STAGE_OFFSET, 2.2, 0)) * CFrame.Angles(0, math.rad(90), 0)
	local folder = Instance.new("Folder")
	folder.Name = "ChestFxLineup"
	lineupFolder = folder
	part(folder, {
		Name = "Table",
		Size = Vector3.new(60, 2, 40),
		CFrame = origin * CFrame.new(0, -1.2, 6),
		Color = Color3.fromRGB(70, 44, 28),
		Material = Enum.Material.WoodPlanks,
	})
	-- 列の下に深い赤の布（宝物を並べる台らしく。弧の奥まで覆う）
	part(folder, {
		Name = "Runner",
		Size = Vector3.new(n * LINEUP_GAP + 6, 0.12, 9 + ((n - 1) / 2) ^ 2 * LINEUP_ARC),
		CFrame = origin * CFrame.new(0, -0.14, ((n - 1) / 2) ^ 2 * LINEUP_ARC / 2),
		Color = Color3.fromRGB(92, 22, 28),
		Material = Enum.Material.Fabric,
	})
	-- 後ろに深い色の幕（部屋の暖炉や壁がぼやけて濁らないように。舞台の奥を閉じる）
	part(folder, {
		Name = "Curtain",
		Size = Vector3.new(120, 60, 1),
		CFrame = origin * CFrame.new(0, 10, ((n - 1) / 2) ^ 2 * LINEUP_ARC + 9),
		Color = Color3.fromRGB(34, 9, 12),
		Material = Enum.Material.Fabric,
	})
	FxVfx.ambient(folder, origin * CFrame.new(0, 5, 4), Color3.fromRGB(255, 200, 120))
	folder.Parent = Workspace
	FxCamera.begin()
	FxLighting.begin()
	letterbox(ctx.holder)
	FxLighting.scene("dim", 0.4)
	local function wait(seconds: number)
		if ctx.skipped() or not ctx.alive() then
			return
		end
		task.wait(seconds / math.max(1, ctx.speed()))
	end
	local function sfx(key: string)
		if not ctx.skipped() and ctx.alive() then
			Sfx.play(key)
		end
	end
	local wideCf = lineupCamera(origin, n, 1)
	FxCamera.cut(wideCf, LINEUP_FOV)
	FxLighting.focus((wideCf.Position - origin.Position).Magnitude, 22) -- ピントは列の全体に
	-- 1. 台座の上へ、宝箱が左から順に落ちてきて、落ちたところに上から光が差す
	local bodies: { BasePart } = {}
	local bases: { CFrame } = {}
	local spots: { SpotLight } = {}
	for i = 1, n do
		local base = origin * CFrame.new(lineupSlot(i, n))
		bases[i] = base
		lineupPedestal(folder, base)
		local rest = base * CFrame.new(0, LINEUP_PED, 0)
		local m, body = lineupChest(folder, rest * CFrame.new(0, 14, 0))
		bodies[i] = body
		local spotHolder = FxVfx.anchor(folder, base * CFrame.new(0, 14, -4) * CFrame.Angles(math.rad(-74), 0, 0))
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Angle = 28
		spot.Range = 22
		spot.Brightness = 0
		spot.Color = Color3.fromRGB(255, 230, 190)
		spot.Parent = spotHolder
		spots[i] = spot
		if ctx.skipped() then
			m:PivotTo(rest)
			spot.Brightness = 1.1
		else
			local v = Instance.new("CFrameValue")
			v.Value = rest * CFrame.new(0, 14, 0)
			v.Changed:Connect(function(cf)
				if m.Parent then
					m:PivotTo(cf)
				end
			end)
			local t = TweenService:Create(
				v,
				TweenInfo.new(0.32 / math.max(1, ctx.speed()), Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
				{ Value = rest }
			)
			t:Play()
			t.Completed:Connect(function()
				v:Destroy()
			end)
			task.delay(0.12 / math.max(1, ctx.speed()), function()
				if ctx.alive() then
					FxCamera.shake(0.1)
					FxVfx.burst(folder, rest * CFrame.new(0, 0.2, 0), Color3.fromRGB(200, 180, 150), 8, 4, 0.35)
					tween(spot, 0.25, { Brightness = 1.1 }) -- 光るまでは控えめ
				end
			end)
			sfx("chest_lineup_land")
		end
		wait(0.22)
	end
	wait(0.4)
	-- 2. 左から順に、それぞれの光（lineup）で光る。光らない箱もある。光っている間、カメラはゆっくり寄る
	if not ctx.skipped() then
		FxCamera.move(lineupCamera(origin, n, 0.93), (0.5 * n + 1.4) / math.max(1, ctx.speed()), "inOut", LINEUP_FOV)
	end
	for i, res in ctx.results do
		local sc = res.fxScript
		local lv = if sc then (sc.lineup or sc.holdFrom or 0) else 0
		local body = bodies[i]
		if lv > 0 and body then
			lineupLight(folder, body, bases[i], lv, spots[i], sfx)
			wait(0.3 + 0.07 * lv)
		else
			wait(0.2)
		end
	end
	wait(1.1)
	-- 3. 最初に明かす宝箱へ寄り、暗転して明かす舞台へ（舞台は作り直すので、寄った絵から切り替えずに暗転でつなぐ）
	local first = bodies[1]
	if first and not ctx.skipped() and ctx.alive() then
		local to = CFrame.lookAt(first.Position + origin:VectorToWorldSpace(Vector3.new(0, 3, -7)), first.Position)
		FxCamera.move(to, 0.5 / math.max(1, ctx.speed()), "inn", LINEUP_FOV - 6)
		task.wait(0.25 / math.max(1, ctx.speed()))
		local dip: Frame = new("Frame", {
			Name = "LineupDip",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = ctx.holder,
		})
		tween(dip, 0.25 / math.max(1, ctx.speed()), { BackgroundTransparency = 0 })
		task.wait(0.27 / math.max(1, ctx.speed()))
	end
	if ctx.alive() then
		done()
	end
end

function FxDirector.release()
	local q = quietCurrent
	quietCurrent = nil
	if q then
		q()
	end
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
		local lf = lineupFolder
		lineupFolder = nil
		if lf then
			lf:Destroy()
		end
		FxCamera.finish(0.6)
		FxLighting.finish(0.6)
	end)
end

return FxDirector
