--!strict
-- 別の世界の開封演出の共通の土台：途中で閉じる・飛ばす・早送りへの対応、後片付け、部屋へ戻る流れ、画面を横切る絵、模型の部品。
--   各演出（worlds の中）はこれを使って台本だけを書く。

local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Art = require("../../ui/Art")
local Create = require("../../ui/Create")
local FxCamera = require("../FxCamera")
local FxVfx = require("../FxVfx")
local FxWorld = require("../FxWorld")
local Motion = require("../../ui/Motion")

local Kit = {}

export type Run = {
	folder: Folder,
	veil: FxWorld.Veil,
	room: CFrame, -- 部屋での舞台の真ん中
	calm: number, -- 揺れの強さ（「点滅を減らす」なら小さい）
	speed: () -> number,
	over: () -> boolean, -- もう演じなくてよいか
	bail: () -> boolean, -- 途中で終わっていたら片付けて true
	play: (seconds: number, draw: (u: number, t: number) -> ()) -> boolean, -- 毎フレーム draw(0〜1, 秒)。最後まで演じたら true
	change: (inst: Instance, seconds: number, props: { [string]: any }) -> (), -- 光・風を変える（部屋へ戻るときに止まる）
	exposure: (seconds: number, value: number) -> (),
	onEnd: (undo: () -> ()) -> (), -- 部屋へ戻るときの後片付けを足す
	loop: (key: string) -> (), -- 繰り返す音（部屋へ戻るときに止まる）
	finish: () -> (), -- 部屋へ戻し終えたあとの片づけ（自分でつなぐ演出だけが呼ぶ。ふつうは home）
	home: (cover: (() -> ())?) -> (), -- 品を画面の同じ所に残したまま、部屋へ戻る
}

function Kit.start(p: any, tools: any, name: string): Run
	local st, ctx = p.st, p.ctx
	local room: CFrame = st.origin
	local stopped = false
	local changes: { Tween } = {}
	local loops: { string } = {}
	local ends: { () -> () } = {}
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = st.folder
	local veil = FxWorld.veil()

	local function speed(): number
		return math.max(1, ctx.speed())
	end
	local function over(): boolean
		return stopped or ctx.skipped() or not ctx.alive()
	end
	local function finish()
		if stopped then
			return
		end
		stopped = true
		for _, t in changes do
			t:Cancel() -- 途中の変化が、部屋へ戻したあとの値を書き換えないように
		end
		for _, key in loops do
			p.stopLoop(key)
		end
		for _, undo in ends do
			undo()
		end
		st.shots = nil
		folder:Destroy()
		FxWorld.leave()
	end
	st.leaveWorld = function()
		finish()
		veil.destroy()
	end
	local function bail(): boolean
		if not over() then
			return false
		end
		if ctx.alive() then
			tools.moveStage(st, room)
		end
		local leave = st.leaveWorld
		if leave then
			st.leaveWorld = nil
			leave()
		end
		return true
	end
	local function change(inst: Instance, seconds: number, props: { [string]: any })
		table.insert(changes, FxVfx.tween(inst, seconds / speed(), props))
	end

	return {
		folder = folder,
		veil = veil,
		room = room,
		calm = if Motion.reduced() then 0.4 else 1,
		speed = speed,
		over = over,
		bail = bail,
		play = function(seconds: number, draw: (u: number, t: number) -> ()): boolean
			local t = 0
			while t < seconds do
				if over() then
					return false
				end
				t = math.min(seconds, t + RunService.Heartbeat:Wait() * speed())
				if over() then
					return false
				end
				draw(t / seconds, t)
			end
			return true
		end,
		change = change,
		exposure = function(seconds: number, value: number)
			change(Lighting, seconds, { ExposureCompensation = value })
		end,
		onEnd = function(undo: () -> ())
			table.insert(ends, undo)
		end,
		loop = function(key: string)
			p.loop(key)
			table.insert(loops, key)
		end,
		finish = function()
			finish()
			veil.destroy()
			st.leaveWorld = nil
		end,
		home = function(cover: (() -> ())?)
			if cover then
				cover()
				p.wait(0.4)
			end
			veil.fill(0.4 / speed())
			p.wait(0.45)
			local camera = st.origin:ToObjectSpace(FxCamera.current())
			if ctx.alive() then
				tools.moveStage(st, room)
				FxCamera.cut(room * camera)
			end
			finish()
			veil.recede(0.6 / speed(), 0.5)
			p.wait(0.65)
			veil.destroy()
			st.leaveWorld = nil
		end,
	}
end

-- 舞台の真ん中から見た位置・向きでカメラを作る
function Kit.look(origin: CFrame, pos: Vector3, at: Vector3): CFrame
	return CFrame.lookAt(origin:PointToWorldSpace(pos), origin:PointToWorldSpace(at))
end

-- なめらかな曲線（Catmull-Rom）。points を通り、t は 0〜1
function Kit.curve(points: { Vector3 }, t: number): Vector3
	local n = #points - 1
	local f = math.clamp(t, 0, 1) * n
	local i = math.min(math.floor(f), n - 1)
	local u = f - i
	local b, c = points[i + 1], points[i + 2]
	local a = points[i] or (b * 2 - c)
	local d = points[i + 3] or (c * 2 - b)
	return ((b * 2) + (c - a) * u + (a * 2 - b * 5 + c * 4 - d) * (u * u) + (b * 3 - a - c * 3 + d) * (u * u * u)) * 0.5
end

-- 画面を横切る絵（羽根・花びら）。sheet を渡すと、2×2 の絵から1枚ずつ使う
function Kit.wipe(holder: ScreenGui, tex: string, color: Color3, sheet: number?)
	local image = Art.fx(tex)
	if image == nil then
		return
	end
	local n = if Motion.reduced() then 14 else 40
	for i = 1, n do
		local size = math.random(140, 480)
		local y = math.random()
		local f = Create.new("ImageLabel", {
			Name = "WipePiece",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(-0.25, y),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = image,
			ImageRectSize = if sheet then Vector2.new(sheet, sheet) else Vector2.zero,
			ImageRectOffset = if sheet
				then Vector2.new(math.random(0, 1) * sheet, math.random(0, 1) * sheet)
				else Vector2.zero,
			ImageColor3 = color,
			Rotation = math.random(0, 360),
			ZIndex = 20,
			Parent = holder,
		})
		local wait = (i / n) * 0.45
		local seconds = 0.6 + math.random() * 0.35
		task.delay(wait, function()
			FxVfx.tween(
				f,
				seconds,
				{ Position = UDim2.fromScale(1.25, y + 0.15), Rotation = f.Rotation + 160 },
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut
			)
		end)
		task.delay(wait + seconds + 0.1, function()
			f:Destroy()
		end)
	end
end

-- 模型の部品：絵の表（Images.meshes）に模型があればそれを、なければ標準の形（shape）を使う
local templates: { [string]: BasePart } = {}

local loading: { [string]: boolean } = {}

function Kit.prepareMesh(key: string)
	local row = Art.mesh(key)
	if row == nil or templates[key] or loading[key] then
		return
	end
	loading[key] = true
	local ok, made = pcall(function(): MeshPart
		return AssetService:CreateMeshPartAsync(Content.fromUri(row.mesh))
	end)
	if ok and made then
		made.TextureID = row.texture or ""
		local look = if row.look then script.Parent.looks:FindFirstChild(row.look) else nil
		if look then
			look:Clone().Parent = made -- 切り抜きの絵は SurfaceAppearance でしか貼れない
		end
		templates[key] = made
	end
	loading[key] = nil
end

function Kit.piece(parent: Instance, key: string, shape: Enum.PartType, props: { [string]: any }): BasePart
	local template = templates[key]
	if template == nil then
		props.Shape = shape
		return FxVfx.part(parent, props)
	end
	local m = template:Clone()
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.CastShadow = false
	for k, v in props do
		if k ~= "Shape" then
			(m :: any)[k] = v
		end
	end
	m.Parent = parent
	return m
end

-- 模型がそろうまで待つ（seconds まで）。そろったら true
function Kit.await(keys: { string }, seconds: number): boolean
	local started = os.clock()
	while true do
		local all = true
		for _, key in keys do
			if templates[key] == nil then
				all = false
				task.spawn(Kit.prepareMesh, key)
			end
		end
		if all or os.clock() - started > seconds then
			return all
		end
		task.wait(0.05)
	end
end

function Kit.has(key: string): boolean
	return templates[key] ~= nil
end

-- 絵がそろうまで待つ（seconds まで）。読めない絵は待たない
function Kit.awaitImages(images: { string }, seconds: number)
	local started = os.clock()
	for _, id in images do
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ id })
			end)
		end)
	end
	while os.clock() - started < seconds do
		local all = true
		for _, id in images do
			local status = ContentProvider:GetAssetFetchStatus(id)
			if status == Enum.AssetFetchStatus.None or status == Enum.AssetFetchStatus.Loading then
				all = false
			end
		end
		if all then
			return
		end
		task.wait(0.05)
	end
end

-- 模型の表面の絵は、画面に一度描かれるまで白いまま。目に見えない小ささでカメラの前に置き、先に描いておく
--   bands は光の帯（Beam）の絵、pictures は板や床に貼る絵。これらも、初めて描くときはしばらく白い四角になる
function Kit.draw(keys: { string }, seconds: number, bands: { string }?, pictures: { string }?)
	local rail = FxVfx.part(workspace, { Name = "WarmPiece", Size = Vector3.one * 0.001, Transparency = 1 })
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0.002, 0)
	a0.Parent = rail
	a1.Parent = rail
	for _, id in bands or {} do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 1
		b.Width0 = 0.002
		b.Width1 = 0.002
		b.Texture = id
		b.Parent = rail
	end
	local pieces: { [string]: BasePart } = {}
	for _, key in keys do
		task.spawn(Kit.prepareMesh, key)
	end
	if pictures and #pictures > 0 then
		local gui = Instance.new("BillboardGui")
		gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
		gui.Size = UDim2.fromOffset(2, 2)
		gui.Adornee = rail
		gui.Parent = rail
		for _, id in pictures do
			local image = Instance.new("ImageLabel")
			image.AutoLocalize = false
			image.Size = UDim2.fromScale(1, 1)
			image.BackgroundTransparency = 1
			image.ImageTransparency = 0.95
			image.Image = id
			image.Parent = gui
			local t = Instance.new("Texture")
			t.Face = Enum.NormalId.Back -- カメラの側
			t.Texture = id
			t.Transparency = 0.9
			t.Parent = rail
		end
	end
	local started = os.clock()
	while os.clock() - started < seconds do
		local camera = workspace.CurrentCamera
		if camera then
			rail.CFrame = camera.CFrame * CFrame.new(0.02, -0.36, -1.2)
		end
		for i, key in keys do
			local m = pieces[key]
			if m == nil and templates[key] then -- 読めた物から描く
				m = Kit.piece(workspace, key, Enum.PartType.Block, { Name = "WarmPiece" })
				m.Size *= 0.003 / m.Size.Magnitude -- 画面で1〜2点。目に見えない
				pieces[key] = m
			end
			if m and camera then
				m.CFrame = camera.CFrame * CFrame.new((i - #keys / 2) * 0.01, -0.36, -1.2)
			end
		end
		RunService.PreRender:Wait()
	end
	for _, m in pieces do
		m:Destroy()
	end
	rail:Destroy()
end

-- 絵を貼った動かせる板（神殿・海草・水しぶき）。向きは cf のとおりで、-Z の側から見える。label の透明度・色は後から変えてよい
function Kit.panel(
	parent: Instance,
	image: string,
	cf: CFrame,
	size: Vector2,
	rect: Rect,
	color: Color3,
	flip: boolean
): (BasePart, ImageLabel)
	local board =
		FxVfx.part(parent, { Name = "Panel", Size = Vector3.new(size.X, size.Y, 0.05), CFrame = cf, Transparency = 1 })
	local gui = Instance.new("SurfaceGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(rect.Width, rect.Height)
	gui.LightInfluence = 0
	gui.MaxDistance = 0
	gui.Parent = board
	local label = Create.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = image,
		ImageRectSize = Vector2.new(if flip then -rect.Width else rect.Width, rect.Height),
		ImageRectOffset = Vector2.new(if flip then rect.Max.X else rect.Min.X, rect.Min.Y),
		ImageColor3 = color,
		Parent = gui,
	}) :: ImageLabel
	return board, label
end

-- いつもカメラを向く、大きな絵の板（雲）。rect は絵の中の使う所、size は studs
function Kit.sprite(
	parent: Instance,
	image: string,
	pos: Vector3,
	size: Vector2,
	rect: Rect,
	color: Color3,
	flip: boolean
): BasePart
	local holder = FxVfx.part(parent, {
		Name = "Sprite",
		Size = Vector3.one * 0.2,
		CFrame = CFrame.new(pos),
		Transparency = 1,
	})
	local gui = Instance.new("BillboardGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Size = UDim2.fromScale(size.X, size.Y)
	gui.LightInfluence = 0
	gui.MaxDistance = math.huge
	gui.Adornee = holder
	gui.Parent = holder
	local wide = rect.Width
	Create.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = image,
		ImageRectSize = Vector2.new(if flip then -wide else wide, rect.Height),
		ImageRectOffset = Vector2.new(if flip then rect.Max.X else rect.Min.X, rect.Min.Y),
		ImageColor3 = color,
		Parent = gui,
	})
	return holder
end

return Kit
