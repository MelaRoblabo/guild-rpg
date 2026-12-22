--!strict
-- 3D マップ（D-270）。テーブルの上の地図（Workspace.MAP）と、その上のミニチュア（Workspace["MAP Object"]）。
--   - Guild・Dungeon01〜12・EventPlace01〜14 の位置は Studio で動かす。ここは名前で探して位置を読む。
--   - ダンジョン：解放済みは表示、次に解放するものは Highlight で半透明の黒、その先は出さない（D-270 ③）。
--   - 馬車：移動中・帰り道だけ地図の上を動く。速さは距離に関係なく探索の移動秒数で往復（D-270 ②）。目的地へ Beam の点線。
--     見本は ReplicatedStorage.MapModels.PartyCart（Studio で置いた模型。地面の真ん中が基準点、馬は +X。大理石の台座は D-359 で外し、車輪と蹄が地図に着く）。
--     見本は部品に分けてあり、馬は速歩で走り・キャンプ中は待機し、車輪は進んだ距離で回る（D-358：CartRig・CartGait）。
--     ギルド・ダンジョン・商人・レイドボスの模型に触れている間は出さない（模型にめり込むため：D-277）。
--   - 中でパーティが探索中のダンジョンは、模型がボードゲームの駒のように小さく跳ねる。
--   - 今日の日替わりのダンジョンは、上空に金の太陽のメダルが浮かび、全体から金の光の粒が立ちのぼる（D-305：DailyWorld）。
--   - ギルド・ダンジョンの中のパーティは、その物の上に BillboardGui でリーダーのアイコン（D-270 ⑥・D-271）。
--   - ゲームパッドのときは画面の中央に照準。重なった物の縁を光らせて名前の札を出し、A で開く（D-273 ④）。
--   - タップした物（ダンジョン・ギルド・馬車）は handlers に渡す。画面の変更はすべてこの端末の中だけ（サーバーへは送らない）。
--   - チュートリアル（D-373・D-375）：見捨てられた洞窟は Studio の MAP Object.TutorialCave。進行役（TutorialFlow）が
--     showCave で地面からせり上げ、collapseCave で揺らして沈め、そのあと古い墓地をせり上げる。チュートリアル中は古い墓地を隠す。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Expedition = require("@game/ReplicatedStorage/Core/Expedition")
local Game = require("@game/ReplicatedStorage/Core/Game")
local CampRig = require("./CampRig")
local CampTimeline = require("../world/CampTimeline")
local CartGait = require("../world/CartGait")
local CartRig = require("./CartRig")
local Components = require("../ui/Components")
local Motion = require("../ui/Motion")
local Create = require("../ui/Create")
local HubState = require("./HubState")
local CloudShadows = require("./CloudShadows")
local MapAmbience = require("./MapAmbience")
local MapCamera = require("./MapCamera")
local Wildlife = require("./Wildlife")
local DailyWorld = require("./DailyWorld")
local EventWorld = require("./EventWorld")
local PartyIcon = require("../ui/PartyIcon")
local Root = require("../ui/Root")
local Session = require("../Session")
local Sfx = require("../audio/Sfx")
local BattleSounds = require("./BattleSounds")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")
local Fmt = require("../ui/Fmt")

local new = Create.new
local CHILDREN = Create.Children

local World3D = {}

export type Handlers = {
	onDungeon: (dungeonId: string) -> (),
	onGuild: () -> (),
	onParty: (partyIndex: number) -> (),
	onMerchant: (eventSlot: number) -> (), -- 旅の商人（D-274）
	onSmith: (eventSlot: number) -> (), -- 伝説の鍛冶屋（D-484）
	onRaid: (eventSlot: number) -> (), -- レイドボス（D-275）・レアダンジョンの水晶の祠（D-304）
}

local DOT_TEXTURE = "rbxasset://textures/ui/traildot.png" -- Beam の点線（D-270 ②）
local CART_LIFT = 0.7 -- 地図の上から馬車の中心までの高さ（見本がないときの仮の Part の馬車）
local CART_TEMPLATE = "PartyCart" -- ReplicatedStorage.MapModels の馬車の見本
local BEAM_FROM_HEIGHT = 1 -- 見本の馬車の点線の出る高さ（地面から）
local CART_ICON_LIFT = 3 -- 馬車の上のアイコンを点線の点からどれだけ上に出すか（スタッド。D-290。画面の配置の値）
-- 馬車を隠し始める近さ。0 で馬車の真ん中が模型の足もとに入ったとき、1 で馬車の端（基準点から最も遠い所）が触れたとき（1 だと道の途中で消えた）
local CART_HIDE_REACH = 0.25
-- 探索中のダンジョンの模型の跳ね（ボードゲームの駒を指で持ち上げてトンと置くくらい）
local HOP_HEIGHT = 0.3 -- 1回目の跳ねの高さ（2回目はその HOP_SECOND 倍）
local HOP_SECOND = 0.45
local HOP_TIME = 0.3 -- 1回目の跳ねの長さ（秒）
local HOP_TILT = math.rad(3.5) -- 跳ねている間の傾き
local HOP_ROCK = math.rad(1.4) -- 着地のあとの揺り戻し
local HOP_ROCK_TIME = 0.26
local HOP_PAUSE_MIN, HOP_PAUSE_MAX = 0.6, 1.6 -- 跳ねと跳ねの間（秒）
local ICON_SIZE = 54 -- ギルド・ダンジョンの上のリーダーのアイコン
-- 道の途中のキャンプ（D-344）：馬車の横にテントと焚き火を出す（画面の配置の値）
local CAMP_SIDE = 3.6 -- 道から横へずらす距離（スタッド。馬車と重ならない）
local TENT_SIZE = Vector3.new(2.6, 2, 3) -- 幅・高さ・奥行き（地図の上で馬車と同じくらいに見える大きさ）
local TENT_COLOR = Color3.fromRGB(214, 196, 158)
local FIRE_COLOR = Color3.fromRGB(255, 150, 60)

local mapPart: BasePart? = nil
local folder: Instance? = nil
local guildObj: BasePart? = nil
local dungeonObjs: { [string]: BasePart } = {} -- dungeonId → 物（Dungeon01〜）

-- 深層（D-407）は地図に物を置かず、元のダンジョンの物を使う（馬車の行き先・カメラ）。触って開くのは元のダンジョン
local function deepObject(id: string?): BasePart?
	local d = if id then master.dungeons[id] else nil
	return if d and d.deepOf then dungeonObjs[d.deepOf] else nil
end
local eventPlaces: { BasePart } = {}
local hidden: { [BasePart]: boolean } = {}
local highlights: { [BasePart]: { Highlight } } = {}
local carts: { [number]: Model } = {}
-- 動いている馬車の上のリーダーのアイコン（全パーティ常に：D-290）。
-- 3D の板（BillboardGui）では馬車の上に出なかったので、画面の部品にして毎フレーム馬車の画面上の位置へ置く
local cartIconLayer: ScreenGui? = nil
local cartIcons: { [number]: Frame } = {}
local cartIconOn: { [number]: boolean } = {}
local cartMoving: { [number]: boolean } = {} -- 移動中・帰り道（模型に触れて隠れている間も true）
local camps: { [number]: Model } = {} -- キャンプ中の馬車の横のテントと焚き火（D-344）
local campRigs: { [number]: CampRig.Rig } = {} -- 組み立てて片付ける動きのあるキャンプ（D-362。見本 CampTent があるとき）
local cartRigs: { [number]: CartRig.Rig? } = {} -- 部品に分けた馬車の動かし方（D-358。見本が分けていなければ nil）
local cartIdle: { [number]: number } = {} -- 馬の待機の度合い（0＝移動、1＝キャンプ中の待機）
local lastStepAt: number? = nil
-- 賑やかしの生き物（D-429）に渡す、見えて走っている馬車の位置と進む向き（毎フレーム作り直す）
local wildCarts: { { pos: Vector3, dir: Vector3 } } = {}
local cartTemplate: Model? = nil
local cartRadius = 1.6 -- 馬車の足もとの半径（見本を読んだら見本の広がりから出す）
local beams: { [number]: Beam } = {}
local destAttach: { [BasePart]: Attachment } = {}
local boards: { [BasePart]: BillboardGui } = {}
local topAttach: { [BasePart]: Attachment } = {} -- 物の真上（板を付ける所）
local handlers: Handlers? = nil
local cartFolder: Folder? = nil
local boardFolder: Instance? = nil
local lastStatus: { [number]: any } = {}
-- 探索中のパーティの結果と場所（ダンジョンから出たときに Clear!／Fail... を出す：D-307）
local exploringResult: { [number]: { clear: boolean, place: BasePart } } = {}
local exploringIn: { [BasePart]: boolean } = {} -- 中でパーティが探索中のダンジョン
-- チュートリアル（D-373・D-375）
local CAVE_ID = master.tutorial.dungeon.id
local REVEAL_ID = master.tutorial.dungeon.chestPile -- 洞窟が崩れたあとに現れる古い墓地
local caveObj: BasePart? = nil
local tutorialHidden = false -- 古い墓地を隠している
-- 新しく解放したダンジョン（D-432）：カメラが寄るまで黒い影のまま待たせ、寄ってから光って現れる
local knownUnlocked: { [string]: boolean }? = nil -- 前の refresh で解放済みだった物（最初の refresh の前は nil）
local pendingReveal: { [string]: boolean } = {}
-- 遊んでいる間に新しいダンジョンが解放された（読み込み時の分は除く。ログインはカットインで知らせる：D-118）
World3D.onDungeonUnlocked = nil :: ((id: string) -> ())?
local RISE_DEPTH = 6 -- せり上げ・沈める深さ（スタッド。画面の動きの値）

-- 跳ねているダンジョン：動かす模型（物の子）と元の位置、次の跳ねの時刻
type Hop = {
	rest: { [Instance]: CFrame },
	rng: Random,
	startAt: number, -- 今の跳ねの始まり
	axis: Vector3, -- 傾ける軸（水平）
	moved: boolean,
}
local hops: { [BasePart]: Hop } = {}

-- ゲームパッドの照準（D-273 ④）
type Target = { kind: string, id: string?, index: number?, model: Instance }
local reticle: ScreenGui? = nil
local aimLabel: TextLabel? = nil
local aimLight: Highlight? = nil
local aimed: Target? = nil
local makeReticle: (parent: Instance) -> ()
local updateAim: () -> ()

local function topY(): number
	local m = mapPart
	return if m then m.Position.Y + m.Size.Y / 2 else 5
end

-- 物の見えている形（中の模型を含む）の範囲。外側の箱と模型の中心がずれていても、模型の真ん中を使う。
-- 模型の Part が多い（数百）ので、物ごとに一度だけ計算して覚える（プレイ中は物を動かさない）
local boundsCache: { [BasePart]: { Vector3 } } = {}
local function boundsOf(obj: BasePart): (Vector3, Vector3)
	local cached = boundsCache[obj]
	if cached then
		return cached[1], cached[2]
	end
	local minV, maxV = nil :: Vector3?, nil :: Vector3?
	local function add(part: BasePart)
		local half = part.Size / 2
		local cf = part.CFrame
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = cf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
					minV = if minV then minV:Min(c) else c
					maxV = if maxV then maxV:Max(c) else c
				end
			end
		end
	end
	local any = false
	for _, d in obj:GetDescendants() do
		if d:IsA("BasePart") then
			add(d)
			any = true
		end
	end
	if not any then
		add(obj) -- 仮の Part（中に模型がない）
	end
	boundsCache[obj] = { minV :: Vector3, maxV :: Vector3 }
	return minV :: Vector3, maxV :: Vector3
end

-- 物の地図の上の位置（模型の真ん中の足もと）
local function groundOf(obj: BasePart): Vector3
	local minV, maxV = boundsOf(obj)
	local c = (minV + maxV) / 2
	return Vector3.new(c.X, topY(), c.Z)
end

-- 物の真上（模型のいちばん上の少し上）に置いた Attachment。板（BillboardGui）をここに付ける
local function topOf(obj: BasePart): Attachment
	local a = topAttach[obj]
	if a and a.Parent then
		return a
	end
	local minV, maxV = boundsOf(obj)
	local c = (minV + maxV) / 2
	local att = new("Attachment", { Name = "BoardAnchor", Parent = obj }) :: Attachment
	att.WorldPosition = Vector3.new(c.X, maxV.Y + 2.5, c.Z)
	topAttach[obj] = att
	return att
end

-- 中に模型（子の Part）がある物は、外側の箱を見えなくする（位置と当たり判定のために残す）
local function hideShell(obj: BasePart)
	for _, d in obj:GetDescendants() do
		if d:IsA("BasePart") then
			obj.Transparency = 1
			return
		end
	end
end

-- 大型ダンジョンの門（D-441）：地図に専用の物（MAP Object/Great01〜）がないとき、解放の条件のダンジョンの隣に
-- 石の門を組んで置く（仮の模型）。外側は透明な箱（ほかのダンジョンの物と同じ形：触ると箱まで上る）
local GATE_SIZE = Vector3.new(3.2, 4, 1.2) -- 幅・高さ・奥行き（スタッド。地図の上でダンジョンの模型より小さく）
local GATE_STONE = Color3.fromRGB(58, 54, 66)
local GATE_GLOW = Color3.fromRGB(150, 110, 255)
local function makeGate(src: BasePart, parent: Instance, side: number, guildPos: Vector3?): BasePart
	local center = src.Position
	local away = if guildPos then Vector3.new(center.X - guildPos.X, 0, center.Z - guildPos.Z) else Vector3.new(1, 0, 0)
	if away.Magnitude < 0.01 then
		away = Vector3.new(1, 0, 0)
	end
	-- ギルドから見て外側へ、左右に振って隣に置く（同じダンジョンの隣に2つ置くときは反対の側）
	local dir = CFrame.Angles(0, math.rad(55 * side), 0):VectorToWorldSpace(away.Unit)
	local reach = math.max(src.Size.X, src.Size.Z) / 2 + GATE_SIZE.X
	local ground = center.Y - src.Size.Y / 2
	local pos = Vector3.new(center.X, ground + GATE_SIZE.Y / 2, center.Z) + dir * reach
	local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z) + dir * (reach * 2)) -- 門の正面を外へ
	local shell = new("Part", {
		Name = "GreatGate",
		Anchored = true,
		CanCollide = false,
		CastShadow = false,
		Transparency = 1,
		Size = GATE_SIZE,
		CFrame = cf,
	}) :: Part
	local model = new("Model", { Name = "Gate", Parent = shell }) :: Model
	local function stone(name: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material)
		new("Part", {
			Name = name,
			Anchored = true,
			CanCollide = false,
			Size = size,
			CFrame = cf * CFrame.new(offset),
			Color = color,
			Material = material,
			Parent = model,
		})
	end
	local w, h, d = GATE_SIZE.X, GATE_SIZE.Y, GATE_SIZE.Z
	local p, l = w * 0.22, h * 0.16 -- 柱の太さ・上の石の厚さ
	stone("PillarL", Vector3.new(p, h - l, d), Vector3.new(-(w - p) / 2, -l / 2, 0), GATE_STONE, Enum.Material.Slate)
	stone("PillarR", Vector3.new(p, h - l, d), Vector3.new((w - p) / 2, -l / 2, 0), GATE_STONE, Enum.Material.Slate)
	stone("Lintel", Vector3.new(w * 1.1, l, d * 1.15), Vector3.new(0, (h - l) / 2, 0), GATE_STONE, Enum.Material.Slate)
	stone("Portal", Vector3.new(w - 2 * p, h - l, d * 0.2), Vector3.new(0, -l / 2, 0), GATE_GLOW, Enum.Material.Neon)
	shell.Parent = parent
	return shell
end

-- 大型ダンジョンの物の見せ方（D-441）：ふだんはほかのダンジョンとほぼ同じ大きさ。
-- 面で選んでいる間と、パーティが中を探索している間は大きくする。いつもうっすら光の粒と明かり（ほかのダンジョンと分ける）
local GREAT_BIG = 1.6 -- 大きくしたときの倍率（見た目の調整用。ゲームの数値ではない）
local GREAT_EASE = 5 -- 大きさが目標へ近づく速さ（1秒あたり）
local GREAT_COLOR: { [string]: Color3 } = {
	gdg_azure_tomb = Color3.fromRGB(120, 175, 255),
	gdg_cursed_world_tree = Color3.fromRGB(190, 110, 255),
	gdg_fallen_angel_tower = Color3.fromRGB(255, 215, 130),
	gdg_rift_of_time = Color3.fromRGB(255, 90, 40),
}
type GreatLook = { model: Model, base: number, scale: number } -- base は置いたときの模型の倍率（取り込んだ模型は 1 とは限らない）
local greatLooks: { [string]: GreatLook } = {}
local selectedDungeon: string? = nil

-- 面で選んでいるダンジョン（DungeonPanel が開くとき id）。閉じるときは clearSelectedDungeon（別の面に替わっていたら消さない）
function World3D.setSelectedDungeon(id: string)
	selectedDungeon = id
end

function World3D.clearSelectedDungeon(id: string)
	if selectedDungeon == id then
		selectedDungeon = nil
	end
end

local function setupGreat(id: string, obj: BasePart)
	local model = obj:FindFirstChildWhichIsA("Model")
	if model == nil then
		return
	end
	-- 足もとを中心に大きくする（地図に沈まない）
	local cf, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(cf.Position.X, cf.Position.Y - size.Y / 2, cf.Position.Z)
	greatLooks[id] = { model = model, base = model:GetScale(), scale = 1 }
	local color = GREAT_COLOR[id] or Color3.fromRGB(200, 200, 255)
	new("ParticleEmitter", {
		Name = "GreatMotes",
		Color = ColorSequence.new(color),
		LightEmission = 1,
		Rate = 5,
		Lifetime = NumberRange.new(2, 3.5),
		Speed = NumberRange.new(0.3, 0.9),
		SpreadAngle = Vector2.new(25, 25),
		EmissionDirection = Enum.NormalId.Top,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = obj,
	})
	new("PointLight", { Name = "GreatGlow", Color = color, Brightness = 1.2, Range = 9, Parent = obj })
end

-- 毎フレーム：選んでいる・探索中の大型ダンジョンを大きく、ほかは元の大きさへ
local function stepGreat(dt: number)
	if next(greatLooks) == nil then
		return
	end
	local inside: { [string]: boolean } = {}
	for _, st in lastStatus do
		if st and st.dungeonId and st.state == "exploring" then
			inside[st.dungeonId] = true
		end
	end
	for id, look in greatLooks do
		local target = if selectedDungeon == id or inside[id] then GREAT_BIG else 1
		if math.abs(look.scale - target) > 0.001 then
			look.scale += (target - look.scale) * math.min(1, dt * GREAT_EASE)
			if math.abs(look.scale - target) < 0.005 then
				look.scale = target
			end
			look.model:ScaleTo(look.base * look.scale)
		end
	end
end

-- 模型の Part の角を、基準点からの水平の距離で測る（足もとの半径）
local function footRadiusOf(model: Model): number
	local pivot = model:GetPivot().Position
	local r = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local half = d.Size / 2
			for _, sx in { -1, 1 } do
				for _, sz in { -1, 1 } do
					for _, sy in { -1, 1 } do
						local c = d.CFrame:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
						r = math.max(r, Vector3.new(c.X - pivot.X, 0, c.Z - pivot.Z).Magnitude)
					end
				end
			end
		end
	end
	return r
end

-- 馬車の模型。見本（PartyCart）があれば複製する。なければ仮の Part で組む
local function makeCart(partyIndex: number): Model
	local tpl = cartTemplate
	if tpl then
		local c = tpl:Clone()
		c.Name = "Cart" .. partyIndex
		for _, d in c:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
			end
		end
		local root = c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart", true)
		if root then
			c.PrimaryPart = root
			local att = new("Attachment", { Name = "BeamFrom", Parent = root }) :: Attachment
			att.WorldPosition = c:GetPivot().Position + Vector3.new(0, BEAM_FROM_HEIGHT, 0)
		end
		return c
	end
	local m = new("Model", { Name = "Cart" .. partyIndex }) :: Model
	local body = new("Part", {
		Name = "Body",
		Size = Vector3.new(2.6, 1, 1.6),
		Color = Color3.fromRGB(120, 78, 44),
		Material = Enum.Material.Wood,
		Anchored = true,
		CanCollide = false,
		Parent = m,
	}) :: Part
	new("Part", {
		Name = "Cover",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.4, 1.7, 1.7),
		Color = Color3.fromRGB(236, 226, 205),
		Material = Enum.Material.Fabric,
		Anchored = true,
		CanCollide = false,
		CFrame = body.CFrame * CFrame.new(0, 0.55, 0),
		Parent = m,
	})
	for _, off in
		{
			Vector3.new(0.85, -0.45, 0.85),
			Vector3.new(-0.85, -0.45, 0.85),
			Vector3.new(0.85, -0.45, -0.85),
			Vector3.new(-0.85, -0.45, -0.85),
		}
	do
		new("Part", {
			Name = "Wheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.25, 0.9, 0.9),
			Color = Color3.fromRGB(45, 32, 22),
			Anchored = true,
			CanCollide = false,
			CFrame = body.CFrame * CFrame.new(off) * CFrame.Angles(0, math.rad(90), 0),
			Parent = m,
		})
	end
	m.PrimaryPart = body
	new("Attachment", { Name = "BeamFrom", Position = Vector3.new(0, 0.3, 0), Parent = body })
	return m
end

local function attachmentOn(obj: BasePart): Attachment
	local a = destAttach[obj]
	if a == nil or a.Parent == nil then
		-- 先に親を決めてから世界の位置を入れる（親より先に入れると物の中心からの位置になり、宙に浮いた）
		local att = new("Attachment", { Name = "CartTarget", Parent = obj }) :: Attachment
		att.WorldPosition = groundOf(obj) + Vector3.new(0, 0.3, 0) -- 物の下（地図の上）
		destAttach[obj] = att
		a = att
	end
	return a :: Attachment
end

-- ギルド・ダンジョンの上のリーダーのアイコンの板
local function boardOn(obj: BasePart): BillboardGui
	local b = boards[obj]
	if b and b.Parent then
		return b
	end
	b = new("BillboardGui", {
		Name = "Board_" .. obj.Name,
		Adornee = topOf(obj), -- 物の真上（模型の真ん中の上）
		AlwaysOnTop = true,
		Active = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- 子を親の上に描く（既定の Global では札の下地が文字を隠す）
		Size = UDim2.fromOffset(ICON_SIZE * 4 + 30, ICON_SIZE + 16),
		SizeOffset = Vector2.new(0, 0.5), -- 板の下の辺を物の真上に合わせる
		ResetOnSpawn = false,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = boardFolder,
	}) :: BillboardGui
	boards[obj] = b
	return b :: BillboardGui
end

-- 板の上のパーティのアイコン（押すとパーティの面）
local function iconButton(board: Instance, partyIndex: number): Frame
	local name = "Party" .. partyIndex
	local holder = board:FindFirstChild(name) :: Frame?
	if holder then
		return holder
	end
	local h: Frame = new("Frame", {
		Name = name,
		LayoutOrder = partyIndex,
		Size = UDim2.fromOffset(ICON_SIZE + 8, ICON_SIZE + 8),
		BackgroundTransparency = 1,
		Parent = board,
	})
	local icon = PartyIcon.make(ICON_SIZE)
	icon.Position = UDim2.fromOffset(4, 6)
	icon.Parent = h
	local tap: TextButton = new("TextButton", {
		Name = "Tap",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = h,
	})
	tap.Activated:Connect(function()
		if handlers then
			handlers.onParty(partyIndex)
		end
	end)
	return h
end

function World3D.mount(h: Handlers)
	handlers = h
	-- 地図と物が届くまで少し待つ（Workspace.StreamingEnabled はオフにしている：D-270）
	mapPart = Workspace:WaitForChild("MAP", 10) :: BasePart?
	folder = Workspace:WaitForChild("MAP Object", 10)
	local f = folder
	if mapPart then
		MapCamera.setBounds(mapPart :: BasePart)
	end
	if f then
		guildObj = (f:FindFirstChild("Guild") or f:FindFirstChild("Guid")) :: BasePart?
		for i, d in master.dungeonList do
			local obj = f:FindFirstChild(string.format("Dungeon%02d", i)) :: BasePart?
			if obj then
				dungeonObjs[d.id] = obj
				hideShell(obj)
			end
		end
		for i = 1, #master.mapEventPlaces do -- マスターデータの場所の数だけ（D-276）
			local p = f:FindFirstChild(string.format("EventPlace%02d", i)) :: BasePart?
			if p then
				p.Transparency = 1
				table.insert(eventPlaces, p)
			end
		end
		if guildObj then
			hideShell(guildObj :: BasePart)
		end
		-- 大型ダンジョン（D-441）：専用の物（Great01〜）がなければ、解放の条件のダンジョンの隣に仮の門
		local used: { [BasePart]: number } = {}
		for i, d in master.greatDungeonList do
			local obj = f:FindFirstChild(string.format("Great%02d", i)) :: BasePart?
			local src = dungeonObjs[d.unlockAfterClear] or deepObject(d.unlockAfterClear)
			if obj == nil and src then
				used[src] = (used[src] or 0) + 1
				local side = if used[src] % 2 == 1 then 1 else -1
				obj = makeGate(src, f, side, if guildObj then (guildObj :: BasePart).Position else nil)
			end
			if obj then
				dungeonObjs[d.id] = obj
				hideShell(obj)
				setupGreat(d.id, obj)
				obj.Parent = nil -- 解放するまで出さない（refresh で出す）
				hidden[obj] = true
			end
		end
		local cave = f:FindFirstChild("TutorialCave") :: BasePart?
		if cave then
			caveObj = cave
			dungeonObjs[CAVE_ID] = cave
			hideShell(cave)
			cave.Parent = nil -- 進行役が出すまで隠す
			hidden[cave] = true
		end
	end
	cartFolder = new("Folder", { Name = "GuildCarts", Parent = Workspace }) :: Folder
	-- 馬車の見本（ReplicatedStorage.MapModels.PartyCart）。Workspace に置いたままでも読む（その端末では地図から外す）
	local store = ReplicatedStorage:WaitForChild("MapModels", 10)
	local tpl = (store and store:FindFirstChild(CART_TEMPLATE)) or Workspace:FindFirstChild(CART_TEMPLATE)
	if tpl and tpl:IsA("Model") then
		cartTemplate = tpl
		cartRadius = footRadiusOf(tpl)
		if tpl:IsDescendantOf(Workspace) then
			tpl.Parent = nil
		end
	end
	-- 板（BillboardGui）は PlayerGui の直下に置く（フォルダの中だと押せない・出ないことがある）
	boardFolder = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	MapCamera.onTap = World3D.pick
	MapCamera.enable()
	MapAmbience.mount(mapPart) -- 光・色・被写界深度・埃
	CloudShadows.mount(mapPart) -- 上空を流れる雲と、模型にもかかる影（D-429）
	Wildlife.mount(
		mapPart,
		folder,
		{ -- 空を回る鷹・道でついばむスズメなど、たまに出る生き物（D-429）
			carts = function()
				return wildCarts
			end,
			roads = function()
				return World3D.wildRoads()
			end,
			guild = function()
				return if guildObj then groundOf(guildObj :: BasePart) else nil
			end,
		}
	)
	makeReticle(boardFolder :: Instance)
	cartIconLayer = new("ScreenGui", {
		Name = "CartIcons",
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None, -- 3D の位置（画面の左上が原点）にそのまま置くので、端末の欠けを避けない
		ResetOnSpawn = false,
		DisplayOrder = 5, -- メイン画面の部品（DisplayOrder 10）より下。面を開けば面が上になる
		Parent = boardFolder,
	}) :: ScreenGui
	RunService.RenderStepped:Connect(World3D.step)
	RunService.RenderStepped:Connect(updateAim)
	DailyWorld.mount() -- 日替わりのダンジョンの目印（D-305）
	-- 旅の商人（D-274）・レイドボス（D-275）・レアダンジョン（D-304）：ReplicatedStorage.MapModels の模型を見本に、出ている間だけ場所に置く
	EventWorld.mount(
		World3D.placeOf,
		topY,
		function(): Vector3?
			return if guildObj then groundOf(guildObj :: BasePart) else nil
		end,
		boardFolder :: Instance,
		function(kind: string, slot: number)
			local hd = handlers
			if hd == nil then
				return
			end
			if kind == "raid" or kind == "rareDungeon" then
				hd.onRaid(slot)
			elseif kind == "smith" then
				hd.onSmith(slot)
			else
				hd.onMerchant(slot)
			end
		end
	)
end

-- マップイベントの場所（Studio の EventPlace01〜）
function World3D.eventPlace(index: number): BasePart?
	return eventPlaces[((index - 1) % math.max(1, #eventPlaces)) + 1]
end

-- マップイベントの場所の id → 地図の上の Part
function World3D.placeOf(placeId: string): BasePart?
	for i, pl in master.mapEventPlaces do
		if pl.id == placeId then
			return World3D.eventPlace(i)
		end
	end
	return nil
end

-- 探索の行き先の物（商人へ向かうパーティは商人の場所：D-274。レアダンジョンは水晶の祠の場所：D-304。ほかはダンジョン）
local function destOf(e: any): BasePart?
	if e == nil then
		return nil
	end
	if e.merchant or e.smith then
		return World3D.placeOf(e.placeId)
	end
	local pile = e.chestPile
	if e.eventSlot and type(pile) == "string" and string.sub(pile, 1, #Chest.RARE_PREFIX) == Chest.RARE_PREFIX then
		return World3D.placeOf(Game.query.mapEventAt(e.eventSlot, master, Session.view).placeId)
	end
	if e.raidDamage and e.eventSlot then
		return World3D.placeOf(Game.query.mapEventAt(e.eventSlot, master, Session.view).placeId) -- レイドボスの場所（D-275）
	end
	return dungeonObjs[e.dungeonId] or deepObject(e.dungeonId)
end

function World3D.dungeonObject(id: string): BasePart?
	return dungeonObjs[id] or deepObject(id)
end

function World3D.guild(): BasePart?
	return guildObj
end

-- 画面の位置（基準の単位）。飛ばす動き（Motion.fly）の行き先に使う
function World3D.screenPoint(obj: BasePart?): Vector2?
	local cam = Workspace.CurrentCamera
	if obj == nil or cam == nil then
		return nil
	end
	local v, onScreen = cam:WorldToViewportPoint(obj.Position)
	if not onScreen then
		return nil
	end
	local inset = game:GetService("GuiService"):GetGuiInset()
	local scale = math.max(Root.frame.scale, 0.01)
	local origin = Root.canvas.AbsolutePosition
	return (Vector2.new(v.X, v.Y) - inset - origin) / scale
end

function World3D.focusGuild()
	if guildObj then
		MapCamera.focus(groundOf(guildObj :: BasePart))
	end
end

-- ギルドへ飛び込む（ギルドを開く前：D-432）。戻り値は画面を切り替えるまでの秒（ギルドがなければ nil）
function World3D.diveGuild(): number?
	if guildObj then
		return MapCamera.dive(groundOf(guildObj :: BasePart))
	end
	return nil
end

function World3D.focusDungeon(id: string)
	local obj = dungeonObjs[id] or deepObject(id)
	if obj then
		MapCamera.focus(groundOf(obj))
	end
end

-- 物と中の模型をまとめて動かす（せり上げ・沈める）。frame(a) が 0〜1 の進みから高さのずれと透明度を返す
local function animateGroup(
	obj: BasePart,
	seconds: number,
	frame: (a: number) -> (number, number?),
	onDone: (() -> ())?
)
	local rest: { [BasePart]: { cf: CFrame, tr: number } } = {}
	for _, d in obj:GetDescendants() do
		if d:IsA("BasePart") then
			rest[d] = { cf = d.CFrame, tr = d.Transparency }
		end
	end
	rest[obj] = { cf = obj.CFrame, tr = obj.Transparency }
	local start = os.clock()
	local conn: RBXScriptConnection
	local function apply(a: number)
		local dy, fade = frame(a)
		for part, r in rest do
			part.CFrame = CFrame.new(0, dy, 0) * r.cf
			if fade and part ~= obj then
				part.Transparency = r.tr + (1 - r.tr) * fade
			end
		end
	end
	apply(0)
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - start) / seconds, 0, 1)
		apply(a)
		if a >= 1 then
			conn:Disconnect()
			for part, r in rest do -- 元の位置に戻す（隠すときは呼ぶ側が外す）
				part.CFrame = r.cf
				part.Transparency = r.tr
			end
			if onDone then
				onDone()
			end
		end
	end)
end

local function riseCurve(a: number): number
	-- 下から出て、少し行き過ぎて戻る（Back の動き）
	local s = 1.6
	local t = a - 1
	return -RISE_DEPTH * (1 - (1 + (s + 1) * t * t * t + s * t * t))
end

local function rise(obj: BasePart)
	animateGroup(obj, 0.9, function(a)
		return riseCurve(a), nil
	end)
end

-- 洞窟を出す（D-373）。animate のときは地面からせり上げ、カメラを寄せる
function World3D.showCave(animate: boolean)
	local cave = caveObj
	if cave == nil or folder == nil then
		return
	end
	if hidden[cave] then
		cave.Parent = folder
		hidden[cave] = nil
	end
	if animate then
		MapCamera.focus(groundOf(cave))
		rise(cave)
	end
end

-- 洞窟が崩れて消え、古い墓地が現れる（D-375・D-新4）。終わったら onDone
function World3D.collapseCave(onDone: () -> ())
	local cave = caveObj
	local function reveal()
		tutorialHidden = false
		World3D.refresh(Session.view)
		local g = dungeonObjs[REVEAL_ID]
		if g and not hidden[g] then
			MapCamera.focus(groundOf(g))
			rise(g)
			task.delay(1.2, onDone)
		else
			onDone()
		end
	end
	if cave == nil or hidden[cave] then
		reveal()
		return
	end
	MapCamera.focus(groundOf(cave))
	-- 揺れてから沈み、薄れて消える
	animateGroup(cave, 1.6, function(a)
		local shake = if a < 0.4 then math.sin(a * 90) * 0.25 else 0
		local sink = if a < 0.4 then 0 else -RISE_DEPTH * ((a - 0.4) / 0.6) ^ 2
		local fade = if a < 0.4 then 0 else (a - 0.4) / 0.6
		return shake + sink, fade
	end, function()
		cave.Parent = nil
		hidden[cave] = true
		task.delay(0.3, reveal)
	end)
end

-- チュートリアル中は古い墓地を隠す（D-375）
function World3D.setTutorialHidden(on: boolean)
	if tutorialHidden == on then
		return
	end
	tutorialHidden = on
	World3D.refresh(Session.view)
end

-- ダンジョンから出たときの結果のハンコ（D-307）：物の上に「Clear!」（金）か「Fail...」（赤）を、
-- 共通のハンコの動き（D-269）で押して数秒見せる。踏破のときは金の光の粒も弾ける
local RESULT_SECONDS = 2.6
-- 物の上にハンコを押す（帰還の結果・解放：D-269 ⑤）。sparkle なら金の粒を散らす
local function stampOn(place: BasePart, text: string, color: Color3, sparkle: boolean)
	local parent = boardFolder
	if parent == nil then
		return
	end
	local minV, maxV = boundsOf(place)
	local c = (minV + maxV) / 2
	local top = Vector3.new(c.X, maxV.Y, c.Z)
	local anchor: Part = new("Part", {
		Name = "ResultAnchor",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(0.2, 0.2, 0.2),
		Position = top + Vector3.new(0, 4, 0),
		Parent = Workspace,
	})
	local b: BillboardGui = new("BillboardGui", {
		Name = "ResultStamp",
		Adornee = anchor,
		AlwaysOnTop = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- 子を親の上に描く（既定の Global では札の下地が文字を隠す）
		Size = UDim2.fromOffset(240, 240),
		Parent = parent,
	})
	local holder: Frame = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = b,
	})
	Motion.stamp(holder, text, color, 210)
	if sparkle and not Motion.reduced() then
		local spark: ParticleEmitter = new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Enabled = false,
			Color = ColorSequence.new(Color3.fromRGB(255, 222, 130), Color3.fromRGB(255, 180, 80)),
			LightEmission = 0.9,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) }),
			Lifetime = NumberRange.new(0.7, 1.3),
			Speed = NumberRange.new(5, 11),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -4, 0),
			Drag = 1.5,
			Parent = anchor,
		})
		spark:Emit(36)
	end
	task.delay(RESULT_SECONDS, function()
		b:Destroy()
		anchor:Destroy()
	end)
end

local function showResult(place: BasePart, clear: boolean)
	stampOn(
		place,
		if clear then Words.clear else Words.fail,
		if clear then Tokens.color.coinGold else Tokens.color.warnDark,
		clear
	)
	Sfx.play(if clear then "map_result_clear" else "map_result_fail") -- ハンコと同時にジングル（ハンコの音は Motion.stamp が鳴らす）
end

-- 新しく解放したダンジョンを見せる（D-432）：黒い影が消えて光り、「Unlocked」のハンコ。次のダンジョンの影がせり上がる。
-- カメラが寄ってから呼ぶ（Hub の寄せる順番待ち）
function World3D.revealDungeon(id: string)
	if not pendingReveal[id] then
		return
	end
	pendingReveal[id] = nil
	local before = table.clone(hidden)
	World3D.refresh(Session.view)
	local obj = dungeonObjs[id]
	if obj then
		stampOn(obj, Words.unlocked, Tokens.color.coinGold, true)
	end
	Sfx.play("dungeon_unlock")
	-- 次のダンジョンの黒い影が、地面からせり上がって現れる
	if not Motion.reduced() then
		for o in before do
			if hidden[o] == nil and o.Parent ~= nil then
				rise(o)
			end
		end
	end
end

-- 解放の見せ場を待っているか（寄せる順番待ちで、もう見せた物を飛ばす）
function World3D.revealPending(id: string): boolean
	return pendingReveal[id] == true
end

-- マップイベントの物（水晶の祠など）へ寄る（D-307）
function World3D.focusEvent(kind: string, eventSlot: number)
	local m = EventWorld.model(kind, eventSlot)
	if m then
		local p = m:GetPivot().Position
		MapCamera.focus(Vector3.new(p.X, topY(), p.Z))
	end
end

-- パーティの今いる所：移動中・帰り道は馬車（模型に入って隠れている間も、馬車の位置は毎フレーム動いている）、
-- 探索中・商人のところは行き先の物、待機中はギルド
local function partyPos(partyIndex: number): Vector3?
	local s = lastStatus[partyIndex]
	local cart = carts[partyIndex]
	if s and (s.state == "moving" or s.state == "returning") and cart and cartMoving[partyIndex] then
		return cart:GetPivot().Position
	end
	if s and (s.state == "exploring" or s.state == "returning") then
		local dest = destOf(Game.query.expeditionOf(Session.view, partyIndex))
		if dest then
			return groundOf(dest)
		end
	end
	return if guildObj then groundOf(guildObj :: BasePart) else nil
end

-- パーティのいる所（馬車か、ギルド・ダンジョン）へ寄り、プレイヤーが次に何かを選ぶか、カメラを動かすまで追い続ける
-- （出発 → 馬車 → ダンジョン → 馬車 → ギルドと、居場所が変わってもそのパーティから離れない）
function World3D.focusParty(partyIndex: number)
	local pos = partyPos(partyIndex)
	if pos == nil then
		return
	end
	MapCamera.focus(pos, function(): Vector3?
		return partyPos(partyIndex)
	end)
end

-- 光線が当たった物（馬車・ギルド・ダンジョン）
local function hitBy(ray: Ray): Target?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = {}
	if folder then
		table.insert(list, folder :: Instance)
	end
	if cartFolder then
		table.insert(list, cartFolder :: Instance)
	end
	local mf = EventWorld.folder()
	if mf then
		table.insert(list, mf :: Instance)
	end
	params.FilterDescendantsInstances = list
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if hit == nil then
		return nil
	end
	local inst: Instance? = hit.Instance
	-- 旅の商人（D-274）・レイドボス（D-275）
	local evKind, slot = EventWorld.hit(inst)
	if evKind and slot then
		return { kind = evKind, index = slot, model = EventWorld.model(evKind, slot) :: Model }
	end
	-- 馬車
	for i, c in carts do
		if inst and inst:IsDescendantOf(c) then
			return { kind = "party", index = i, model = c }
		end
	end
	-- ダンジョン・ギルド（物の直下の箱まで上る）
	while inst and inst.Parent ~= folder do
		inst = inst.Parent
	end
	if inst == nil then
		return nil
	end
	if inst == guildObj then
		return { kind = "guild", model = inst }
	end
	for id, obj in dungeonObjs do
		if obj == inst and not hidden[obj] then
			return { kind = "dungeon", id = id, model = obj }
		end
	end
	return nil
end

local function open(t: Target?)
	local h = handlers
	if t == nil or h == nil then
		return
	end
	Sfx.play("map_tap_object") -- 地図の上の物に触れた（木の駒を触る音）
	if t.kind == "party" then
		h.onParty(t.index :: number)
	elseif t.kind == "guild" then
		h.onGuild()
	elseif t.kind == "merchant" then
		h.onMerchant(t.index :: number)
	elseif t.kind == "smith" then
		h.onSmith(t.index :: number)
	elseif t.kind == "raid" or t.kind == "rareDungeon" then
		h.onRaid(t.index :: number)
	else
		h.onDungeon(t.id :: string)
	end
end

-- タップした物を選ぶ
function World3D.pick(at: Vector2)
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	open(hitBy(cam:ScreenPointToRay(at.X, at.Y)))
end

-- 照準の札の名前
local function targetName(t: Target): string
	if t.kind == "party" then
		return PartyIcon.name(Session.view, t.index :: number)
	elseif t.kind == "guild" then
		return Words.guild
	elseif t.kind == "merchant" then
		return Words.merchant
	elseif t.kind == "smith" then
		return Words.smith.title
	elseif t.kind == "raid" then
		return Words.raidBoss
	elseif t.kind == "rareDungeon" then
		return Words.rareDungeon
	end
	local d = master.dungeons[t.id :: string]
	return if d then d.nameEn else ""
end

-- 縁を光らせる所：見えている模型（外側の箱は透明なので、子の Model・Part）
local function lightTarget(t: Target): Instance
	if
		t.kind == "party"
		or t.kind == "merchant"
		or t.kind == "smith"
		or t.kind == "raid"
		or t.kind == "rareDungeon"
	then
		return t.model
	end
	for _, c in t.model:GetChildren() do
		if c:IsA("Model") or c:IsA("BasePart") then
			return c
		end
	end
	return t.model
end

function makeReticle(parent: Instance)
	local C = Tokens.color
	local gui = new("ScreenGui", {
		Name = "MapReticle",
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None, -- 3D の位置（画面の左上が原点）にそのまま置くので、端末の欠けを避けない
		ResetOnSpawn = false,
		Enabled = false,
		Parent = parent,
	}) :: ScreenGui
	local ring = new("Frame", {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			Components.corner(17),
			new("UIStroke", { Color = C.inkLight, Thickness = 3, Transparency = 0.15 }),
		},
		Parent = gui,
	})
	new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = C.inkLight,
		[CHILDREN] = { Components.corner(3) },
		Parent = ring,
	})
	local label = Components.text({
		text = "",
		size = 24,
		color = C.inkLight,
		font = Tokens.font.display,
	})
	label.Name = "AimName"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0.5, 30)
	label.BackgroundColor3 = C.ch10
	label.BackgroundTransparency = 0.2
	label.Visible = false
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
		Parent = label,
	})
	Components.corner(10).Parent = label
	label.Parent = gui
	reticle = gui
	aimLabel = label
	aimLight = new("Highlight", {
		Name = "Aim",
		FillTransparency = 1,
		OutlineColor = C.selAmber,
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		Enabled = false,
		Parent = cartFolder,
	}) :: Highlight
end

-- 毎フレーム：照準の下の物を調べる
function updateAim()
	local gui, label, light = reticle, aimLabel, aimLight
	if gui == nil or label == nil or light == nil then
		return
	end
	local cam = Workspace.CurrentCamera
	local on = cam ~= nil and MapCamera.padMode() and MapCamera.mapAimAllowed()
	gui.Enabled = on
	local t: Target? = nil
	if on and cam then
		local vp = cam.ViewportSize
		t = hitBy(cam:ViewportPointToRay(vp.X / 2, vp.Y / 2))
	end
	aimed = t
	if t then
		light.Adornee = lightTarget(t)
		light.Enabled = true
		label.Text = Fmt.src(targetName(t)) -- 決まった語・ダンジョン名は表から（D-438）
		label.Visible = true
	else
		light.Enabled = false
		light.Adornee = nil
		label.Visible = false
	end
end

-- A：照準の物を開く（D-273 ④）
UserInputService.InputBegan:Connect(function(input, gp)
	if gp or input.KeyCode ~= Enum.KeyCode.ButtonA then
		return
	end
	if aimed and MapCamera.padMode() and MapCamera.mapAimAllowed() then
		open(aimed)
	end
end)

-- 状態が変わったとき（0.1秒ごと）：ダンジョンの見え方とパーティの置き場所
function World3D.refresh(view: any)
	if view == nil or folder == nil then
		return
	end
	-- ダンジョン：解放済み＝表示、次＝黒の Highlight、その先＝出さない（D-270 ③）
	-- 遊んでいる間に解放した物は、見せ場（revealDungeon）までは黒い影のまま（D-432）
	local fresh: { string } = {}
	local known = knownUnlocked
	local nowUnlocked: { [string]: boolean } = {}
	for id, on in view.unlockedDungeons or {} do
		if on == true then
			nowUnlocked[id] = true
			if known and not known[id] and dungeonObjs[id] and not tutorialHidden then
				pendingReveal[id] = true
				table.insert(fresh, id)
			end
		end
	end
	knownUnlocked = nowUnlocked
	local nextFound = false
	for _, d in master.dungeonList do
		local obj = dungeonObjs[d.id]
		if obj then
			local unlocked = nowUnlocked[d.id] == true and not pendingReveal[d.id]
			local show = (unlocked or not nextFound) and not (tutorialHidden and d.id == REVEAL_ID)
			local dark = not unlocked and not nextFound
			if not unlocked then
				nextFound = true
			end
			if show and hidden[obj] then
				obj.Parent = folder
				hidden[obj] = nil
			elseif not show and not hidden[obj] then
				obj.Parent = nil
				hidden[obj] = true
			end
			-- 黒の Highlight は、見えている模型（子の Model・Part）に付ける。外側の箱は透明なので、箱に付けても塗られない
			local hls = highlights[obj]
			if dark and hls == nil then
				local list: { Highlight } = {}
				local targets: { Instance } = {}
				for _, c in obj:GetChildren() do
					if c:IsA("Model") or c:IsA("BasePart") then
						table.insert(targets, c)
					end
				end
				if #targets == 0 then
					table.insert(targets, obj) -- 仮の Part
				end
				for _, t in targets do
					table.insert(
						list,
						new("Highlight", {
							Name = "NextDungeon",
							FillColor = Color3.new(0, 0, 0),
							FillTransparency = 0.35,
							OutlineTransparency = 1,
							DepthMode = Enum.HighlightDepthMode.Occluded,
							Adornee = t,
							Parent = obj,
						}) :: Highlight
					)
				end
				highlights[obj] = list
			elseif not dark and hls then
				for _, hl in hls do
					hl:Destroy()
				end
				highlights[obj] = nil
			end
		end
	end
	-- 大型ダンジョンの門（D-441）：解放したら出す（次の候補の黒い影は出さない。普通のダンジョンの並びの外）
	for _, d in master.greatDungeonList do
		local obj = dungeonObjs[d.id]
		if obj then
			local show = nowUnlocked[d.id] == true and not pendingReveal[d.id] and not tutorialHidden
			if show and hidden[obj] then
				obj.Parent = folder
				hidden[obj] = nil
			elseif not show and not hidden[obj] then
				obj.Parent = nil
				hidden[obj] = true
			end
		end
	end
	-- 新しく解放した物は、寄せる順番待ちへ（受け手がいなければすぐ見せる）
	for _, id in fresh do
		local cb = World3D.onDungeonUnlocked
		if cb then
			task.defer(cb, id)
		else
			task.defer(World3D.revealDungeon, id)
		end
	end
	-- パーティ：ギルド・ダンジョンの中ならアイコン、移動中なら馬車
	local inPlace: { [BasePart]: { [number]: boolean } } = {}
	table.clear(exploringIn)
	local battles: { [Instance]: boolean } = {} -- 戦っている所の物（音を鳴らす：BattleSounds）
	for _, party in view.parties or {} do
		local i = party.index
		local s = HubState.status(view, i)
		-- ダンジョン・レアダンジョンを探索している間、レイドボスと戦っている間（商人は除く）
		if s.state == "exploring" and not s.merchant and not s.smith then
			local e = Game.query.expeditionOf(view, i)
			local kind = if s.raid then "raid" elseif s.rareSlot then "rareDungeon" else nil
			local obj: Instance? = if kind and e and e.eventSlot then EventWorld.model(kind, e.eventSlot) else nil
			obj = obj or destOf(e)
			if obj and not (obj:IsA("BasePart") and hidden[obj :: BasePart]) then
				battles[obj] = true
			end
		end
		-- ダンジョン（レアダンジョンを含む。商人・レイドは除く）から出たら結果のハンコ（D-307）
		local prev = lastStatus[i]
		if s.state == "exploring" and not s.merchant and not s.smith and not s.raid then
			local e = Game.query.expeditionOf(view, i)
			local place = destOf(e)
			if e and place then
				exploringResult[i] = { clear = e.log and e.log.result == "clear", place = place }
			end
		elseif prev and prev.state == "exploring" and exploringResult[i] then
			local r = exploringResult[i]
			showResult(r.place, r.clear)
			exploringResult[i] = nil
		else
			exploringResult[i] = nil
		end
		lastStatus[i] = s
		-- 馬車がギルドを出た・ギルドに帰り着いた（ログイン直後の最初の1回は鳴らさない）
		if prev and prev.state == "waiting" and s.state == "moving" then
			Sfx.play("map_cart_depart")
		elseif prev and prev.state == "returning" and s.state == "waiting" then
			Sfx.play("map_cart_return")
		end
		if s.state == "exploring" and s.dungeonId and not s.merchant and not s.smith and not s.rareSlot then
			local d = dungeonObjs[s.dungeonId] or deepObject(s.dungeonId) -- 深層は元のダンジョンの物（D-407）
			if d and not hidden[d] then
				exploringIn[d] = true -- 中で探索している（模型が跳ねる）
			end
		end
		local place: BasePart? = nil
		if s.state == "waiting" then
			place = guildObj
		elseif s.state == "exploring" and s.dungeonId and not s.merchant and not s.smith and not s.rareSlot then
			-- 商人のところ・レアダンジョンの中にいるときは、商人・水晶の祠の頭上の札に顔を出す（D-274・D-304）
			place = dungeonObjs[s.dungeonId] or deepObject(s.dungeonId)
		end
		if place then
			inPlace[place] = inPlace[place] or {}
			inPlace[place][i] = true
			local icon = iconButton(boardOn(place), i):FindFirstChild("PartyIcon") :: Frame
			PartyIcon.set(icon, view, i, PartyIcon.stateOf(s))
		end
		-- 馬車
		local moving = s.state == "moving" or s.state == "returning"
		local cart = carts[i]
		if moving and cart == nil then
			cart = makeCart(i)
			carts[i] = cart
			cartRigs[i] = CartRig.new(cart)
		end
		cartMoving[i] = moving
		if cart and not moving then
			cart.Parent = nil -- 動いている間に出すか隠すかは step で決める（模型に触れている間は隠す）
		end
		-- 馬車の上のリーダーのアイコン（D-290）：動いている馬車には、どのパーティを選んでいても常に出す。
		-- 置く場所と、模型に触れて馬車を隠している間に隠すのは step で決める
		cartIconOn[i] = moving
		if moving and cartIconLayer then
			local h = cartIcons[i]
			if h == nil or h.Parent == nil then
				h = iconButton(cartIconLayer :: ScreenGui, i)
				h.AnchorPoint = Vector2.new(0.5, 1)
				h.Visible = false
				cartIcons[i] = h
			end
			local icon = (h :: Frame):FindFirstChild("PartyIcon") :: Frame
			PartyIcon.set(icon, view, i, PartyIcon.stateOf(s))
		elseif cartIcons[i] then
			cartIcons[i].Visible = false
		end
		-- 点線（馬車 → 目的地）
		local beam = beams[i]
		if moving and cart and s.dungeonId then
			local dest = if s.state == "moving" then destOf(Game.query.expeditionOf(view, i)) else guildObj
			if dest then
				if beam == nil then
					beam = new("Beam", {
						Name = "Route" .. i,
						Texture = DOT_TEXTURE,
						TextureMode = Enum.TextureMode.Static,
						TextureLength = 1.2,
						TextureSpeed = 0.6,
						Width0 = 0.6,
						Width1 = 0.6,
						FaceCamera = true,
						LightEmission = 0.6,
						Color = ColorSequence.new(Color3.fromRGB(255, 205, 90)),
						Transparency = NumberSequence.new(0.1),
						Segments = 1,
					}) :: Beam
					beams[i] = beam
				end
				local b = beam :: Beam
				b.Attachment0 = (cart.PrimaryPart :: BasePart):FindFirstChild("BeamFrom") :: Attachment
				b.Attachment1 = attachmentOn(dest)
				b.Parent = cart.PrimaryPart
			end
		elseif beam then
			beam.Parent = nil
		end
	end
	-- いなくなったパーティのアイコンを消す
	for obj, board in boards do
		for _, c in board:GetChildren() do
			if c:IsA("Frame") then
				local idx = tonumber(string.match(c.Name, "^Party(%d+)$"))
				if idx and not (inPlace[obj] and inPlace[obj][idx]) then
					c:Destroy()
				end
			end
		end
	end
	-- 日替わりのダンジョン（D-305）：今日の特性が付いていて、地図に出ているもの
	local daily: { [string]: DailyWorld.Shown } = {}
	for _, row in Game.query.dailyTraits(Session.now(), master).today do
		local obj = dungeonObjs[row.dungeonId]
		if obj and not hidden[obj] then
			local minV, maxV = boundsOf(obj)
			daily[row.dungeonId] = { minV = minV, maxV = maxV }
		end
	end
	DailyWorld.refresh(daily)
	EventWorld.refresh(view)
	BattleSounds.update(battles)
end

-- 地図の上の模型の足もと（丸い台座なので楕円で見る）。cf の向きで、half は X・Z の半径
type Blocker = { cf: CFrame, half: Vector2 }

-- 物の足もと。いちばん大きい模型の Part を、その Part の向きのまま測る
-- （模型は回して置いてあるので、世界の軸で囲むと角の分だけ大きくなり、道の途中で消えた）
local footCache: { [BasePart]: Blocker } = {}
local function footOf(obj: BasePart): Blocker
	local cached = footCache[obj]
	if cached then
		return cached
	end
	local best: BasePart? = nil
	for _, d in obj:GetDescendants() do
		if d:IsA("BasePart") and (best == nil or d.Size.X * d.Size.Z > best.Size.X * best.Size.Z) then
			best = d
		end
	end
	local foot: Blocker
	if best and best.CFrame.UpVector.Y > 0.99 then
		local b = best :: BasePart
		foot = { cf = b.CFrame, half = Vector2.new(b.Size.X / 2, b.Size.Z / 2) }
	else
		local minV, maxV = boundsOf(obj) -- 傾いた模型・仮の Part は世界の軸で囲む
		local size = maxV - minV
		foot = { cf = CFrame.new((minV + maxV) / 2), half = Vector2.new(size.X / 2, size.Z / 2) }
	end
	footCache[obj] = foot
	return foot
end

-- 地図の上の出来事の物の足もと。水晶の祠のまわりを回る宝石（Orbit）は入れない：
-- 入れると宝石が回るたびに足もとが伸び縮みし、道の終わり（visibleRoad）が毎フレーム前後して、
-- 馬車が進む・止まるを繰り返し、脚も早送り・停止を繰り返した（道が短い＝ギルドに近い祠ほど目立つ）
local function eventFoot(m: Model): Blocker
	local pivot = m:GetPivot()
	local rot = pivot.Rotation
	local orbit = m:FindFirstChild("Orbit")
	local minV, maxV = nil :: Vector3?, nil :: Vector3?
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and not (orbit and d:IsDescendantOf(orbit)) then
			local h = d.Size / 2
			for _, s in
				{
					Vector3.new(1, 1, 1),
					Vector3.new(1, 1, -1),
					Vector3.new(1, -1, 1),
					Vector3.new(-1, 1, 1),
					Vector3.new(-1, -1, 1),
					Vector3.new(-1, 1, -1),
					Vector3.new(1, -1, -1),
					Vector3.new(-1, -1, -1),
				}
			do
				local lp = pivot:PointToObjectSpace(d.CFrame:PointToWorldSpace(h * s))
				minV = if minV then minV:Min(lp) else lp
				maxV = if maxV then maxV:Max(lp) else lp
			end
		end
	end
	if minV == nil or maxV == nil then
		local cf, size = m:GetBoundingBox()
		return { cf = cf, half = Vector2.new(size.X / 2, size.Z / 2) }
	end
	local c = (minV + maxV) / 2
	local size = maxV - minV
	return { cf = CFrame.new(pivot:PointToWorldSpace(c)) * rot, half = Vector2.new(size.X / 2, size.Z / 2) }
end

local function blockerShapes(): { Blocker }
	local list: { Blocker } = {}
	local function addBounds(obj: BasePart)
		table.insert(list, footOf(obj))
	end
	if guildObj then
		addBounds(guildObj :: BasePart)
	end
	for _, obj in dungeonObjs do
		if not hidden[obj] then
			addBounds(obj)
		end
	end
	-- 旅の商人・レイドボス・水晶の祠（出ている間だけ。大きさが変わる動きの途中もあるので毎回測る）
	local mf = EventWorld.folder()
	if mf then
		for _, m in mf:GetChildren() do
			if m:IsA("Model") then
				table.insert(list, eventFoot(m))
			end
		end
	end
	return list
end

-- 馬車（pos）が、どれかの模型の足もとに入っているか（馬車の足もとの半径の CART_HIDE_REACH 倍まで手前で入ったとみなす）
local function touchesAny(pos: Vector3, list: { Blocker }): boolean
	local reach = cartRadius * CART_HIDE_REACH
	for _, b in list do
		local lp = b.cf:PointToObjectSpace(pos)
		local ax, az = b.half.X + reach, b.half.Y + reach
		if ax > 0 and az > 0 and (lp.X / ax) ^ 2 + (lp.Z / az) ^ 2 < 1 then
			return true
		end
	end
	return false
end

-- 道 a → b が、模型の足もと（touchesAny と同じ楕円）の縁を通る割合 t（0〜1）。
-- 入るとき（enter）は小さい方、出るときは大きい方。縁を通らなければ nil
local function edgeT(a: Vector3, b: Vector3, foot: Blocker, enter: boolean): number?
	local reach = cartRadius * CART_HIDE_REACH
	local ax, az = foot.half.X + reach, foot.half.Y + reach
	if ax <= 0 or az <= 0 then
		return nil
	end
	local la, lb = foot.cf:PointToObjectSpace(a), foot.cf:PointToObjectSpace(b)
	local x0, z0 = la.X / ax, la.Z / az
	local dx, dz = (lb.X - la.X) / ax, (lb.Z - la.Z) / az
	local qa = dx * dx + dz * dz
	if qa < 1e-9 then
		return nil
	end
	local qb = 2 * (x0 * dx + z0 * dz)
	local qc = x0 * x0 + z0 * z0 - 1
	local disc = qb * qb - 4 * qa * qc
	if disc < 0 then
		return nil
	end
	local r = math.sqrt(disc)
	local t = if enter then (-qb - r) / (2 * qa) else (-qb + r) / (2 * qa)
	return if t >= 0 and t <= 1 then t else nil
end

-- 馬車が見えて走る道：ギルドの足もとから出た所 → 行き先の足もとに入る所。
-- 中心どうしを結ぶと、模型に入って馬車が消えてから中心に着くまで「消えたのに何も起きない」時間ができた。
-- 縁から縁を走らせ、馬車が消える＝到着（帰りは消える＝ギルドに帰った）にする
local function visibleRoad(g: Vector3, p: Vector3, list: { Blocker }): (Vector3, Vector3)
	local t0, t1 = 0, 1
	for _, b in list do
		if touchesAny(g, { b }) then
			local t = edgeT(g, p, b, false)
			if t and t > t0 then
				t0 = t
			end
		end
		if touchesAny(p, { b }) then
			local t = edgeT(g, p, b, true)
			if t and t < t1 then
				t1 = t
			end
		end
	end
	if t1 - t0 < 0.05 then -- 模型どうしがほとんど重なっているときは今までどおり中心から中心
		return g, p
	end
	return g:Lerp(p, t0), g:Lerp(p, t1)
end

-- 探索中のダンジョンの模型を、ボードゲームの駒のように小さく跳ねさせる（中で暴れている様子）。
-- 1回トンと跳ね（少し傾く）、小さくもう1回跳ね、着地で少し揺り戻して、しばらく止まる。
-- 動かすのは物の子の模型だけ（外側の箱・板・点線の行き先は動かさない）
local function hopOffset(h: Hop, t: number, pivot: Vector3): CFrame?
	local u = t - h.startAt
	if u < 0 then
		return nil
	end
	local y, angle = 0, 0
	local t2 = HOP_TIME * 0.6
	if u < HOP_TIME then
		local v = u / HOP_TIME
		y = HOP_HEIGHT * 4 * v * (1 - v)
		angle = HOP_TILT * math.sin(math.pi * v)
	elseif u < HOP_TIME + t2 then
		local v = (u - HOP_TIME) / t2
		y = HOP_HEIGHT * HOP_SECOND * 4 * v * (1 - v)
		angle = -HOP_TILT * HOP_SECOND * math.sin(math.pi * v)
	elseif u < HOP_TIME + t2 + HOP_ROCK_TIME then
		local v = (u - HOP_TIME - t2) / HOP_ROCK_TIME
		angle = HOP_ROCK * math.sin(2 * math.pi * v) * (1 - v)
	else
		return nil -- 止まっている
	end
	return CFrame.new(pivot + Vector3.new(0, y, 0)) * CFrame.fromAxisAngle(h.axis, angle) * CFrame.new(-pivot)
end

local function placeHop(h: Hop, offset: CFrame?)
	for inst, cf in h.rest do
		local to = if offset then offset * cf else cf
		if inst:IsA("Model") then
			inst:PivotTo(to)
		elseif inst:IsA("BasePart") then
			inst.CFrame = to
		end
	end
	h.moved = offset ~= nil
end

local function nextHop(h: Hop, from: number)
	h.startAt = from + h.rng:NextNumber(HOP_PAUSE_MIN, HOP_PAUSE_MAX)
	local a = h.rng:NextNumber(0, 2 * math.pi)
	h.axis = Vector3.new(math.cos(a), 0, math.sin(a))
end

local function stepHops(now: number)
	for obj in exploringIn do
		if hops[obj] == nil then
			boundsOf(obj) -- 足もと・板の位置は止まっている形で先に測っておく
			local rest: { [Instance]: CFrame } = {}
			for _, c in obj:GetChildren() do
				if c:IsA("Model") then
					rest[c] = c:GetPivot()
				elseif c:IsA("BasePart") then
					rest[c] = c.CFrame
				end
			end
			local seed = 0
			for _, ch in { string.byte(obj.Name, 1, -1) } do
				seed += ch
			end
			local h: Hop = { rest = rest, rng = Random.new(seed), startAt = 0, axis = Vector3.xAxis, moved = false }
			nextHop(h, now - HOP_PAUSE_MIN) -- 始まってすぐ跳ねることもある（ダンジョンごとにずらす）
			hops[obj] = h
		end
	end
	for obj, h in hops do
		if not exploringIn[obj] then
			if h.moved then
				placeHop(h, nil) -- 探索が終わったら元の位置に戻す
			end
			hops[obj] = nil
		else
			local offset = hopOffset(h, now, groundOf(obj))
			if offset then
				placeHop(h, offset)
			elseif h.moved then
				placeHop(h, nil)
			end
			if now > h.startAt + HOP_TIME * 1.6 + HOP_ROCK_TIME then
				nextHop(h, now)
			end
		end
	end
end

-- キャンプ（D-344）：A 字のテント（くさび2つ）と焚き火。足もと（地図の上）が原点
local function makeCamp(): Model
	local m = new("Model", { Name = "Camp" }) :: Model
	local base = new("Part", {
		Name = "Base",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Transparency = 1,
		Size = Vector3.new(0.2, 0.2, 0.2),
		Parent = m,
	}) :: Part
	m.PrimaryPart = base
	local w, h, d = TENT_SIZE.X, TENT_SIZE.Y, TENT_SIZE.Z
	for _, side in { -1, 1 } do
		new("WedgePart", {
			Name = "Tent",
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			Color = TENT_COLOR,
			Material = Enum.Material.Fabric,
			Size = Vector3.new(d, h, w / 2),
			CFrame = CFrame.new(0, h / 2, side * w / 4) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0),
			Parent = m,
		})
	end
	local fire = new("Part", {
		Name = "Fire",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Color = FIRE_COLOR,
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.7, 0.7, 0.7),
		CFrame = CFrame.new(w * 0.9, 0.35, 0),
		Parent = m,
	}) :: Part
	new(
		"Fire",
		{ Size = 2.6, Heat = 5, Color = FIRE_COLOR, SecondaryColor = Color3.fromRGB(255, 220, 120), Parent = fire }
	)
	new("PointLight", { Color = FIRE_COLOR, Brightness = 2, Range = 8, Parent = fire })
	return m
end

-- e：キャンプが始まってからの秒、campSeconds：キャンプの秒（D-362。分かるときは組み立てて片付ける動きを見せる）
local function placeCamp(i: number, pos: Vector3, dir: Vector3?, e: number?, campSeconds: number?, clock: number)
	local ground = Vector3.new(pos.X, topY(), pos.Z)
	local fwd = if dir and dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, 0, 1)
	local side = Vector3.new(-fwd.Z, 0, fwd.X) -- 道の横
	local at = ground + side * CAMP_SIDE
	if e and campSeconds then
		local rig = campRigs[i]
		if rig == nil then
			rig = CampRig.build() :: any
			campRigs[i] = rig
		end
		if rig then
			-- 入口（-Z）を進む向きへ向け、焚き火は入口の前（道の横。馬車の陰に隠れない）
			CampRig.pose(rig, CFrame.lookAt(at, at + fwd), e, campSeconds, clock)
			if rig.model.Parent ~= cartFolder then
				rig.model.Parent = cartFolder
			end
			return
		end
	end
	local camp = camps[i]
	if camp == nil then
		camp = makeCamp()
		camps[i] = camp
	end
	camp:PivotTo(CFrame.lookAt(at, at + fwd))
	if camp.Parent ~= cartFolder then
		camp.Parent = cartFolder
	end
end

local function hideCamp(i: number)
	local camp = camps[i]
	if camp and camp.Parent then
		camp.Parent = nil
	end
	local rig = campRigs[i]
	if rig and rig.model.Parent then
		rig.model.Parent = nil
	end
end

-- 毎フレーム：馬車を道の上で動かす（行きはギルド→ダンジョン、帰りはダンジョン→ギルド。along で位置）
-- 賑やかしの生き物（D-429）が使う道：ギルドから、見えているダンジョンそれぞれへの、馬車が見えて走る区間
function World3D.wildRoads(): { { a: Vector3, b: Vector3 } }
	local list = {}
	local g = guildObj
	if g == nil then
		return list
	end
	local blockers = blockerShapes()
	local from = groundOf(g)
	for _, obj in dungeonObjs do
		if not hidden[obj] then
			local a, b = visibleRoad(from, groundOf(obj), blockers)
			table.insert(list, { a = a, b = b })
		end
	end
	return list
end

function World3D.step()
	local view = Session.view
	if view == nil or guildObj == nil then
		return
	end
	-- 秒より細かい今の時刻で位置を出す（Session.now は秒で切り捨てるので、馬車がカクついた）
	local now = Workspace:GetServerTimeNow()
	local clock = os.clock()
	local dt = math.min(clock - (lastStepAt or clock), 0.1)
	lastStepAt = clock
	stepHops(clock)
	stepGreat(dt)
	local blockers: { Blocker }? = nil -- 模型の足もとの範囲（このフレームで一度だけ集める）
	local camping: { [number]: boolean } = {}
	table.clear(wildCarts)
	for i, cart in carts do
		if cartMoving[i] and cart.PrimaryPart then
			local e = Game.query.expeditionOf(view, i)
			local d = destOf(e)
			if e and e.log and d then
				local pr = Expedition.progressAt(e.log, now)
				-- 大型ダンジョン（D-441）：層のログは層の終わりのあと「帰り道」に読める。帰り道に入る（phase = "returning"）
				-- までは、キャンプで選ぶのを待っている間も含めてダンジョンの中にいるので、帰る馬車を地図に出さない
				local inGreat = e.great ~= nil and e.great.phase ~= "returning"
				local inGreatAfterLayer = inGreat and (pr.phase == "inbound" or pr.phase == "returned")
				local along = if inGreatAfterLayer
					then 1
					elseif pr.phase == "outbound" then pr.ratio
					elseif pr.phase == "inbound" then 1 - pr.ratio
					elseif pr.phase == "returned" then 0
					else 1
				local returning = not inGreatAfterLayer and (pr.phase == "inbound" or pr.phase == "returned")
				if blockers == nil then
					blockers = blockerShapes()
				end
				-- 縁から縁を走る（消える＝到着）
				local g, p = visibleRoad(groundOf(guildObj :: BasePart), groundOf(d), blockers :: { Blocker })
				local lift = if cartTemplate then 0 else CART_LIFT -- 見本は地面が基準点
				local pos = g:Lerp(p, math.clamp(along, 0, 1)) + Vector3.new(0, lift, 0)
				local toward = if returning then g else p
				local dir = Vector3.new(toward.X - pos.X, 0, toward.Z - pos.Z)
				local cf = if dir.Magnitude > 0.01
					then CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.rad(90), 0)
					else CFrame.new(pos)
				if pr.camping then
					camping[i] = true
					local ce, cs = CampTimeline.elapsed(e.log, now)
					placeCamp(i, pos, Vector3.new(p.X - g.X, 0, p.Z - g.Z), ce, cs, clock)
				end
				local hide = inGreatAfterLayer or touchesAny(pos, blockers :: { Blocker })
				if not hide and not pr.camping and dir.Magnitude > 0.01 then
					table.insert(wildCarts, { pos = pos, dir = dir.Unit })
				end
				local parent: Instance? = if hide then nil else cartFolder
				if cart.Parent ~= parent then
					cart.Parent = parent
				end
				-- 馬は速歩で走り、キャンプ中は待機（D-358）。車輪は進んだ距離で回す。隠している間は動かさない
				local rig = cartRigs[i]
				if rig == nil then
					cart:PivotTo(cf)
				elseif not hide then
					local length = Vector3.new(p.X - g.X, 0, p.Z - g.Z).Magnitude
					local idle = CartGait.blend(cartIdle[i] or 0, if pr.camping then 1 else 0, dt)
					cartIdle[i] = idle
					-- 草を食む時刻はパーティごとにずらす（そろって首を下げないように）
					CartRig.pose(rig, cf, CartGait.distance(along, returning, length), clock + i * 1.7, idle)
				end
				-- 馬車の上のアイコン（D-290）：画面上の位置へ。隠している間・画面の外では出さない
				local icon = cartIcons[i]
				local cam = Workspace.CurrentCamera
				if icon and cam then
					local top = pos + Vector3.new(0, BEAM_FROM_HEIGHT + CART_ICON_LIFT, 0)
					local v, onScreen = cam:WorldToViewportPoint(top)
					icon.Visible = cartIconOn[i] == true and not hide and onScreen
					icon.Position = UDim2.fromOffset(v.X, v.Y)
				end
			end
		end
	end
	for i in camps do
		if not camping[i] then
			hideCamp(i)
		end
	end
	for i in campRigs do
		if not camping[i] then
			hideCamp(i)
		end
	end
end

return World3D
