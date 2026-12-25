--!strict
-- 画面の質感と手応えの部品（D-525・D-526。冒険者の詳細 S-41 と編成 S-12 で使う）。
--   enter        開き方：枠が奥からせり出し、装備が順にはまり、下のボタンが上がり、最後に金のボタンを光が横切る
--   press        ボタンの手応え：深く沈んで弾み、離すと光が横切って火の粉が散る
--   card         人物のカード：裏からめくれて現れ、触ると傾いて箔と光沢が光る。枠は転生の回数で9段に変わる
--   surge        強くなった瞬間：枠を光が走り、人物の後ろが輝き、火の粉が散る
--   seat         装備がはまる：上から打ち込まれて止まり、光が横切る
--   rim          枠の金属に当たる光（右上が明るく、左下が暗い）
-- レイアウト（位置・大きさの最後の値）は変えない。「点滅を減らす」（D-145）なら、開く動き・火の粉・ゆらぎは出さない。
-- 画面は操作のたびに作り直されるので、動き続ける物は時計（os.clock）から位置を決める（作り直しても途切れない）。
-- ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Art = require("./Art")
local Components = require("./Components")
local Create = require("./Create")
local Motion = require("./Motion")
local Portrait = require("./Portrait")
local Root = require("./Root")
local Tokens = require("./Tokens")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local Rich = {}

-- 舞台と光の絵を先に読み込む（初めて開いたときに、背景だけ遅れて出ないように）
task.spawn(function()
	local list = {}
	for _, image in
		{
			Art.scene("guild_hall"),
			Art.fx("orb"),
			Art.fx("rays"),
			Art.fx("cardback"),
			Art.fx("cardframe"),
			Art.fx("rainbow_pillar"),
			Art.fx("lightband"),
			Art.ui("special"),
		}
	do
		local label = Instance.new("ImageLabel")
		label.Image = image
		local decal = Instance.new("Decal") -- 3D に貼る絵は別に読み込まれる
		decal.Texture = image
		table.insert(list, label)
		table.insert(list, decal)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

local function tween(o: Instance, s: number, props: any, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t =
		TweenService:Create(o, TweenInfo.new(s, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- 部品がある間だけ、毎フレーム呼ぶ
local function eachFrame(owner: Instance, fn: (now: number, dt: number) -> ())
	local conn = RunService.RenderStepped:Connect(function(dt)
		fn(os.clock(), dt)
	end)
	owner.Destroying:Once(function()
		conn:Disconnect()
	end)
end

-- 0 から 1 まで動かす（遅れのあとに始め、終わりは必ず 1 を渡す）
local function drive(owner: Instance, delay: number, seconds: number, fn: (k: number) -> ())
	local t0 = os.clock() + delay
	fn(0)
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if owner.Parent == nil then
			conn:Disconnect()
			return
		end
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		fn(k)
		if k >= 1 then
			conn:Disconnect()
		end
	end)
end

local function ease(k: number, style: Enum.EasingStyle): number
	return TweenService:GetValue(k, style, Enum.EasingDirection.Out)
end

local function scaleOf(g: GuiObject, name: string): UIScale
	local s = g:FindFirstChild(name)
	if s and s:IsA("UIScale") then
		return s
	end
	return new("UIScale", { Name = name, Parent = g })
end

-- 光の帯が部品の上を1回横切る。parent は中身を並べない枠（下のボタンの入力は通す）
function Rich.sheen(parent: GuiObject, radius: number, z: number, strength: number?, delay: number?)
	if Motion.reduced() then
		return
	end
	local f: Frame = new("Frame", {
		Name = "Sheen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = z,
		[CHILDREN] = { Components.corner(radius) },
	})
	local peak = 1 - (strength or 0.6)
	local g: UIGradient = new("UIGradient", {
		Rotation = 20,
		Offset = Vector2.new(-1, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.38, 1),
			NumberSequenceKeypoint.new(0.5, peak),
			NumberSequenceKeypoint.new(0.62, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = f,
	})
	f.Parent = parent
	task.delay(delay or 0, function()
		if f.Parent then
			tween(g, 0.5, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine).Completed:Once(function()
				f:Destroy()
			end)
		end
	end)
end

-- 火の粉：部品の縁から舞い上がって消える。動きの層に描くので、部品が作り直されても残る
function Rich.embers(at: GuiObject, n: number, color: Color3?)
	if Motion.reduced() then
		return
	end
	local c = Motion.center(at)
	local half = at.AbsoluteSize / 2 / math.max(0.01, Root.frame.scale)
	for _ = 1, n do
		local side = math.random() * 2 - 1
		local x, y = c.X + side * half.X, c.Y + (math.random() - 0.3) * half.Y
		local s = 22 + math.random() * 30
		local dot: ImageLabel = new("ImageLabel", {
			Name = "Ember",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(s, s),
			BackgroundTransparency = 1,
			Image = Art.fx("orb") or "",
			ImageColor3 = (color or C.rewardGlow):Lerp(WHITE, math.random() * 0.5),
			ZIndex = 902,
			Parent = Motion.layer(),
		})
		local t = 0.45 + math.random() * 0.5
		tween(dot, t, {
			Position = UDim2.fromOffset(x + side * 40 + math.random(-24, 24), y - 50 - math.random() * 80),
			Size = UDim2.fromOffset(s * 0.2, s * 0.2),
		})
		tween(dot, t, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Once(
			function()
				dot:Destroy()
			end
		)
	end
end

---------------------------------------------------------------------------
-- ボタンの手応え

local released: { [string]: number } = {} -- 離した時刻（押すと画面が作り直されるので、新しいボタンで弾みの続きを見せる）
local CARRY = 0.6 -- 何秒前までの「離した」を引き継ぐか

-- Components.button の rich のときに呼ぶ。holder は外の枠、face は押す面、lip は厚み
function Rich.press(holder: Frame, face: TextButton, lip: number)
	local w, h = face.Size.X.Offset, face.Size.Y.Offset
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	local home = UDim2.fromOffset(w / 2, h / 2)
	face.Position = home
	local s = scaleOf(face, "PressScale")
	local main = face:GetAttribute("Sfx") == "ui_tap_main"
	local down = false
	local function spring()
		tween(face, 0.32, { Position = home }, Enum.EasingStyle.Back)
		tween(s, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	face.MouseButton1Down:Connect(function()
		down = true
		tween(face, 0.06, { Position = home + UDim2.fromOffset(0, lip) })
		tween(s, 0.06, { Scale = 0.95 })
	end)
	face.MouseButton1Up:Connect(function()
		if not down then
			return
		end
		down = false
		released[holder.Name] = os.clock()
		spring()
		Rich.sheen(holder, math.min(Tokens.radius.radiusBtn, h / 2), 4, 0.5)
		Rich.embers(face, if main then 12 else 5)
	end)
	face.MouseLeave:Connect(function()
		if down then
			down = false
			spring()
		end
	end)
	local last = released[holder.Name]
	if last and os.clock() - last < CARRY then
		released[holder.Name] = nil
		face.Position = home + UDim2.fromOffset(0, lip)
		s.Scale = 0.96
		spring()
	end
end

---------------------------------------------------------------------------
-- 人物のカード

-- 人物は「生きている人」ではなく「手元のレアカード」として見せる（絵を揺らす・息をさせる・影に沈めるのは合わなかった）。
-- 窓の中の小さな 3D の空間（ViewportFrame）に、厚みのあるカードを1枚置く。触らなければ止まっている。
--   指・マウスのある側へ傾き、箔と光沢がずれて光る。人物は枠より手前に浮き、頭が枠の上に出る
local CARD_W, CARD_H = 9.2, 12.3 -- カードの大きさ（スタッド）
local PLATE_W, PLATE_H = 8.9, 11.7 -- 地の板（枠の線の真ん中まで。枠の外へ出さない）
local CAM_D = 60 -- カメラとの距離（遠くして、傾けたときのゆがみを抑える）
local MARGIN = 0.13 -- 傾いた角と頭がはみ出す分の余白（窓の高さに対する割合）
local FIG_W, FIG = 8.5, 12.5 -- 人物の絵の見える幅と、絵の一辺（左右は枠の中で切る）
local FIG_Y = -5.75 -- 人物の絵の下の端（枠の下の内側）
local TILT_X, TILT_Y = 15, 10 -- いちばん傾いたときの角度（度）
local LAYER = 1.2 -- 板の重なりの順をつける間隔（スタッド）
local SOFT = 9 -- 傾きの追いつく速さ

-- 枠の色（転生の回数 0〜8）。基本職は6回、レア職は7回、上位ジョブは8回で上限レベルに届く（D-071・D-450）
local METAL = {
	[0] = Color3.fromRGB(132, 124, 120), -- 鉄
	[1] = Color3.fromRGB(205, 126, 78), -- 銅
	[2] = Color3.fromRGB(214, 222, 232), -- 銀
	[3] = Color3.fromRGB(255, 200, 84), -- 金
	[4] = Color3.fromRGB(92, 226, 150), -- 翠玉
	[5] = Color3.fromRGB(92, 172, 255), -- 蒼玉
	[6] = Color3.fromRGB(255, 92, 104), -- 紅玉
	[7] = Color3.fromRGB(190, 116, 255), -- 紫玉（虹の箔）
	[8] = WHITE, -- 虹（枠も虹。傾けると色が流れる。虹の箔）
}
local GRADE_MAX = 8
local BANDS = 16 -- 虹の枠を横に分ける数（1枚の絵には1色しか付けられないため）
-- 虹の枠の色。at＝上から 0〜1、shift＝傾きでずれる量
local function rainbow(at: number, shift: number): Color3
	return Color3.fromHSV((0.12 + at * 0.9 + shift) % 1, 0.52, 1)
end
-- 何人も並ぶ画面（編成・控え）の枠。段の色を並べるとうるさいので、全員同じ真鍮にする。
-- 小さいと細かい飾りの絵はつぶれるので、窓の縁と同じ太い真鍮の棒と角の飾りで組む（光は右上から）
type Bar = { x: number, y: number, w: number, h: number, color: Color3, turn: number? }
local COMMON_BARS: { Bar } = {}
do
	local rgb = Color3.fromRGB
	local X, Y, T = 4.45, 5.85, 0.6 -- 線の真ん中の位置と太さ（カードの面の座標）
	-- out：線の真ん中を外へずらす量
	local function edge(t: number, out: number, top: Color3, right: Color3, bottom: Color3, left: Color3)
		local x, y = X + out, Y + out
		table.insert(COMMON_BARS, { x = 0, y = -y, w = x * 2 + t, h = t, color = bottom })
		table.insert(COMMON_BARS, { x = -x, y = 0, w = t, h = y * 2 + t, color = left })
		table.insert(COMMON_BARS, { x = x, y = 0, w = t, h = y * 2 + t, color = right })
		table.insert(COMMON_BARS, { x = 0, y = y, w = x * 2 + t, h = t, color = top })
	end
	local dark = rgb(40, 22, 12)
	edge(T + 0.36, 0, dark, dark, dark, dark)
	edge(T, 0, rgb(226, 172, 92), rgb(206, 150, 76), rgb(132, 86, 42), rgb(154, 104, 52))
	edge(0.17, 0.12, rgb(255, 238, 190), rgb(255, 222, 158), rgb(186, 132, 70), rgb(212, 158, 88)) -- 照り
	for _, c in { { -X, Y }, { X, Y }, { -X, -Y }, { X, -Y } } do
		for _, d in { { 1.35, dark }, { 1.02, rgb(222, 166, 84) }, { 0.5, rgb(255, 242, 200) } } do
			table.insert(
				COMMON_BARS,
				{ x = c[1], y = c[2], w = d[1] :: number, h = d[1] :: number, color = d[2] :: Color3, turn = 45 }
			)
		end
	end
end
local FOIL_FROM = 7 -- この段から虹の箔が付く（ユニークはいつも付く）

-- カードに貼る絵（3D 用）は、画面で見えている絵とは別に読み込まれ、3〜5秒かかる（2026-12-25 に実測）。
-- 冒険者の一覧を開いたときに、上に並ぶ人から先に読んでおく
local WARM_MAX = 24
local warmed: { [string]: boolean } = {}
local sharp: { [string]: boolean } = {} -- 3D で細かい所まで描けた絵
function Rich.warmCards(appearanceIds: { string })
	local list = {}
	for i, id in appearanceIds do
		if i > WARM_MAX then
			break
		end
		local image = Portrait.image(id)
		if image and not warmed[image] then
			warmed[image] = true
			local decal = Instance.new("Decal")
			decal.Texture = image
			table.insert(list, decal)
			local label = Instance.new("ImageLabel") -- 届くまでの間に出す普通の絵も
			label.Image = image
			table.insert(list, label)
		end
	end
	if #list > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
		end)
	end
end

-- スマホでは、触っている間だけ傾ける
local touching = false
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		touching = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		touching = false
	end
end)

export type Actor = {
	key: string,
	attach: (panel: GuiObject, area: GuiObject?) -> (), -- area：この部品の上に指があれば傾く（なければカードの上）
	detach: () -> (),
	destroy: () -> (),
}

-- カードの2D の見た目（人物・枠・枠の上に出る頭）。parent はカードと同じ縦横比の枠
local HEAD_W, HEAD_Y, HEAD_TOP = 6.4, 3.6, FIG_Y + FIG - FIG * 2 / 512 -- 絵の端の画素は使わない（反対側の端の色がにじむ）
local FACE_TOP = PLATE_H / 2 - 0.05
local FRAME_W, FRAME_H = CARD_W * 1.08, CARD_H * 1.05
-- 位置と大きさはカードの面の座標
local function flat(
	parent: GuiObject,
	image: string?,
	w: number,
	h: number,
	x: number,
	y: number,
	z: number,
	color: Color3?
): ImageLabel
	return new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5 + x / CARD_W, 0.5 - y / CARD_H),
		Size = UDim2.fromScale(w / CARD_W, h / CARD_H),
		BackgroundTransparency = 1,
		Image = image or "",
		ImageColor3 = color or WHITE,
		ZIndex = z,
		Parent = parent,
	})
end
-- 共通の枠（2D）
local function flatBars(parent: GuiObject)
	for _, b in COMMON_BARS do
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + b.x / CARD_W, 0.5 - b.y / CARD_H),
			Size = UDim2.fromScale(b.w / CARD_W, b.h / CARD_H),
			Rotation = b.turn or 0,
			BackgroundColor3 = b.color,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = parent,
		})
	end
end
-- metal がなければ共通の枠。戻り値は枠の絵
local function flatLayers(parent: GuiObject, img: string, metal: Color3?): ImageLabel?
	local function figure(w: number, bottom: number, top: number, z: number)
		local label = flat(parent, img, w, top - bottom, 0, (top + bottom) / 2, z)
		local px = 512 / FIG
		label.ImageRectOffset = Vector2.new((FIG - w) / 2 * px, (FIG_Y + FIG - top) * px)
		label.ImageRectSize = Vector2.new(w * px, (top - bottom) * px)
	end
	figure(FIG_W, FIG_Y, FACE_TOP, 2)
	local frame: ImageLabel? = nil
	if metal then
		frame = flat(parent, Art.fx("cardframe"), FRAME_W, FRAME_H, 0, 0, 3, metal)
	else
		flatBars(parent)
	end
	figure(HEAD_W, HEAD_Y, HEAD_TOP, 4)
	return frame
end

-- 動かない小さなカード（控えの列・持ち上げたカード・飛ばすカード）。枠は共通の真鍮。
-- 正方形などの枠の中に、カードの縦横比で真ん中に収まる
function Rich.flatCard(appearanceId: string, tint: Color3): Frame
	local root: Frame = new("Frame", {
		Name = "FlatCard",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local inner: Frame = new("Frame", {
		Name = "Inner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.94, 0.94),
		BackgroundTransparency = 1,
		[CHILDREN] = { new("UIAspectRatioConstraint", { AspectRatio = CARD_W / CARD_H }) },
		Parent = root,
	})
	new("Frame", {
		Name = "Plate",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(PLATE_W / CARD_W, PLATE_H / CARD_H),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 1,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(tint:Lerp(BLACK, 0.35), tint:Lerp(BLACK, 0.8)),
			}),
		},
		Parent = inner,
	})
	local img = Portrait.image(appearanceId)
	if img then
		flatLayers(inner, img)
	else
		flatBars(inner)
	end
	return root
end

-- grade＝転生の回数（0〜8。枠の色と★）。foil＝いつも虹の箔を付ける。
-- common＝何人も並ぶ画面：枠は共通の真鍮、★と箔は出さない
export type Look = { grade: number?, foil: boolean?, common: boolean? }

-- panel は肖像の窓（HireCommon.portrait など）。中の Frame（窓の枠）を隠して、同じ場所にカードを置く。
-- 画面は操作のたびに作り直されるが、カードは作り直さずに付け替える（prev。読み込み直しでちらつかないように）
function Rich.card(
	panel: GuiObject,
	appearanceId: string,
	tint: Color3,
	look: Look,
	prev: Actor?,
	area: GuiObject?
): Actor?
	local common = look.common == true
	local grade = if common then 0 else math.clamp(look.grade or 0, 0, GRADE_MAX)
	local foilAlways = look.foil == true and not common
	local key = appearanceId .. tint:ToHex() .. grade .. tostring(foilAlways) .. tostring(common)
	if prev and prev.key == key then
		prev.attach(panel, area)
		return prev
	end
	if prev then
		prev.destroy()
	end
	local img = Portrait.image(appearanceId)
	if img == nil then
		return nil
	end
	local owner = panel
	local reduced = Motion.reduced()
	local hit = area
	local metal = METAL[grade]
	local holo = foilAlways or grade >= FOIL_FROM
	local clip: Frame = new("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1 + MARGIN * 2.4, 1 + MARGIN * 2),
		BackgroundTransparency = 1,
		ZIndex = 3,
	})
	local cam = Instance.new("Camera")
	local view: ViewportFrame = new("ViewportFrame", {
		Name = "View",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		-- 光を当てず、絵の色をそのまま出す
		Ambient = WHITE,
		LightColor = BLACK,
		CurrentCamera = cam,
		Parent = clip,
	})
	cam.Parent = view
	-- 板を1枚足す。order は重なりの順（大きいほど上）。
	-- 透ける絵は、カメラに近い板ほど上に描かれる。傾けても順が入れ替わらないよう、カメラの側へ寄せて順を決める。
	-- 近づけた分だけ小さくする（near）ので、画面で見える位置と大きさは変わらない
	local function near(order: number): number
		return 1 - order * LAYER / CAM_D
	end
	local eye = Vector3.new(0, 0, -CAM_D)
	local function toward(cf: CFrame, order: number): CFrame
		return cf.Rotation + eye + (cf.Position - eye) * near(order)
	end
	local pieces: { { part: Part, offset: CFrame, order: number } } = {}
	local function piece(w: number, h: number, x: number, y: number, order: number, visible: boolean?): Part
		local part: Part = new("Part", {
			Anchored = true,
			CanCollide = false,
			Material = Enum.Material.SmoothPlastic,
			Transparency = if visible then 0 else 1, -- 見えない板には、貼った絵だけが見える
			Size = Vector3.new(w * near(order), h * near(order), if visible then 0.16 else 0.02),
			Parent = view,
		})
		table.insert(pieces, { part = part, offset = CFrame.new(x, y, if visible then 0 else -0.12), order = order })
		return part
	end
	local function paste(part: Part, image: string?, z: number, color: Color3?, transparency: number?): Texture
		return new("Texture", {
			Face = Enum.NormalId.Front,
			Texture = image or "",
			Color3 = color or WHITE,
			Transparency = transparency or 0,
			StudsPerTileU = part.Size.X,
			StudsPerTileV = part.Size.Y,
			ZIndex = z,
			Parent = part,
		})
	end
	-- 本体：裏の面・職の色の地・光の筋・虹の箔・枠
	local body = piece(PLATE_W, PLATE_H, 0, 0, 0, true)
	body.Color = tint:Lerp(BLACK, 0.45)
	new("Decal", { Face = Enum.NormalId.Back, Texture = Art.fx("cardback") or "", Parent = body })
	local room = paste(body, Art.scene("guild_hall"), 1, tint:Lerp(WHITE, 0.5), 0.15)
	room.StudsPerTileU = CARD_H * 1.15 * 1024 / 576
	room.StudsPerTileV = CARD_H * 1.15
	local rays = paste(body, Art.fx("rays"), 2, tint:Lerp(WHITE, 0.6), 0.2)
	rays.StudsPerTileU = 17
	rays.StudsPerTileV = 17
	local foil = paste(body, if holo then Art.fx("rainbow_pillar") else nil, 3, nil, 1)
	foil.StudsPerTileU = CARD_W * 1.6
	foil.StudsPerTileV = CARD_H * 0.8
	-- 人物：枠の下に敷き、頭の真ん中だけをもう1枚、枠の上に重ねる（枠から乗り出して見える）
	local function figure(w: number, bottom: number, top: number, order: number): Texture
		local tex = paste(piece(w, top - bottom, 0, (top + bottom) / 2, order), img, 1)
		local n = near(order)
		tex.StudsPerTileU = FIG * n
		tex.StudsPerTileV = FIG * n
		tex.OffsetStudsU = (FIG - w) / 2 * n
		tex.OffsetStudsV = (FIG_Y + FIG - top) * n
		return tex
	end
	local face = figure(FIG_W, FIG_Y, FACE_TOP, 1)
	local bands: { Texture } = {}
	if common then
		for i, b in COMMON_BARS do
			-- 画面の右はカメラから見て -X
			local bar = piece(b.w, b.h, -b.x, b.y, 2 + i * 0.01, true)
			if b.turn then
				local q = pieces[#pieces]
				q.offset *= CFrame.Angles(0, 0, math.rad(b.turn))
			end
			bar.Color = b.color
		end
	elseif grade == GRADE_MAX then
		local h, n = FRAME_H / BANDS, near(2)
		for b = 1, BANDS do
			local tex = paste(
				piece(FRAME_W, h, 0, FRAME_H / 2 - (b - 0.5) * h, 2),
				Art.fx("cardframe"),
				1,
				rainbow((b - 0.5) / BANDS, 0)
			)
			tex.StudsPerTileV = FRAME_H * n
			tex.OffsetStudsV = (b - 1) * h * n
			bands[b] = tex
		end
	else
		paste(piece(FRAME_W, FRAME_H, 0, 0, 2), Art.fx("cardframe"), 1, metal)
	end
	local head = figure(HEAD_W, HEAD_Y, HEAD_TOP, 3)
	-- 届く途中の粗い絵は見せない（端に線が出る）
	face.Transparency = 1
	head.Transparency = 1

	-- 3D に貼る絵が届くまでは、同じ位置に同じ重なりで普通の絵を出しておく（見た目は完成と同じ。傾きだけ待つ）
	local still: Frame = new("Frame", {
		Name = "Still",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = clip,
	})
	local flatFrame = flatLayers(still, img, if common then nil else metal)
	if grade == GRADE_MAX then
		local keys = {}
		for k = 0, 10 do
			table.insert(keys, ColorSequenceKeypoint.new(k / 10, rainbow(k / 10, 0)))
		end
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(keys), Parent = flatFrame })
	end
	-- 裏の面も、3D の絵が届くまでは普通の絵で見せる（無地の板が見えないように）
	local flatBack = flat(clip, Art.fx("cardback"), CARD_W, CARD_H, 0, 0, 2)
	flatBack.Position = UDim2.fromScale(0.5, 0.5)
	flatBack.Visible = false

	-- ★（転生の回数。5つからは小さくして1列に収める）
	local star = if grade <= 4 then 1.25 else 0.98
	for i = 1, grade do
		local x = (i - (grade + 1) / 2) * star
		local ink = Color3.fromRGB(60, 34, 14)
		paste(piece(star * 1.2, star * 1.2, x, -5.2, 4), Art.ui("special"), 1, ink)
		paste(piece(star * 0.88, star * 0.88, x, -5.17, 5), Art.ui("special"), 1, C.rewardGlow)
		flat(still, Art.ui("special"), star * 1.2, star * 1.2, x, -5.2, 5, ink)
		flat(still, Art.ui("special"), star * 0.88, star * 0.88, x, -5.17, 6, C.rewardGlow)
	end
	-- 表面の光沢：ふだんはカードの外にあり、傾けると横切る
	local TOP = 6
	local coatNear = near(TOP)
	local coat = piece(CARD_W - 0.3, CARD_H - 0.4, 0, 0, TOP)
	local gloss = paste(coat, Art.fx("lightband"), 1, nil, 0.45)
	gloss.StudsPerTileU = 7 * coatNear

	local loaded = false
	task.spawn(function()
		local from = os.clock()
		pcall(function()
			ContentProvider:PreloadAsync({ face })
		end)
		-- 読み終えても、描き始めは粗い絵から細かくなる。ほぼ見えない濃さで描かせておき、そろってから入れ替える
		face.Transparency = 0.98
		head.Transparency = 0.98
		-- 初めて使う絵は、細かくなるまで1.6秒ほどかかる（2026-12-25 に実測）。一度そろえば次からはすぐ
		task.wait(if sharp[img] then 0.3 else 2.4)
		sharp[img] = true
		face.Transparency = 0
		head.Transparency = 0
		loaded = true
		still:Destroy()
		flatBack:Destroy()
		-- 待たせたときは、触れるようになった合図に光沢をもう一度流す
		if not reduced and clip.Parent and os.clock() - from > 1.5 then
			local to = owner
			drive(to, 0, 0.6, function(k)
				to:SetAttribute("Sweep", k)
			end)
		end
	end)

	local tx, ty = 0, 0 -- 今の傾き（-1〜1）
	-- 指・マウスがカードの上にあれば、その位置（-1〜1）。なければ nil
	local function pointer(): (number?, number?)
		if reduced or not loaded then
			return nil, nil
		end
		if not UserInputService.MouseEnabled and not touching then
			return nil, nil
		end
		local at = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local half: Vector2
		local c: Vector2
		if hit then
			c, half = hit.AbsolutePosition + hit.AbsoluteSize / 2, hit.AbsoluteSize / 2
		else
			c = clip.AbsolutePosition + clip.AbsoluteSize / 2
			half = Vector2.new(CARD_W, CARD_H) / 2 * (clip.AbsoluteSize.Y / cam:GetAttribute("H"))
		end
		local x, y = (at.X - c.X) / half.X, (at.Y - c.Y) / half.Y
		if math.abs(x) > 1 or math.abs(y) > 1 then
			return nil, nil
		end
		return x, y
	end
	local drawn = "" -- 前に描いた姿勢。同じなら何も書き換えない（止まっているカードを描き直させない）
	local function pose(_: number, dt: number)
		local size, whole = clip.AbsoluteSize, owner.AbsoluteSize
		if size.Y < 1 or whole.Y < 1 then
			return
		end
		local h = CARD_H * 1.05 * size.Y / whole.Y -- 窓の高さがカードの高さ。少し小さめに（下のボタンに触れないように）
		cam:SetAttribute("H", h)
		local x, y = pointer()
		local k = 1 - math.exp(-SOFT * dt)
		tx += ((x or 0) - tx) * k
		ty += ((y or 0) - ty) * k
		if x == nil and math.abs(tx) + math.abs(ty) < 0.004 then
			tx, ty = 0, 0
		end
		local flare = (owner:GetAttribute("Flare") :: number?) or 0
		local sweep = (owner:GetAttribute("Sweep") :: number?) or 0 -- 光沢が横切る（0〜1）
		local turn = (owner:GetAttribute("Turn") :: number?) or 0 -- めくる角度（度）
		local now = string.format(
			"%.4f %.4f %.3f %.3f %.2f %.3f %d %d %s",
			tx,
			ty,
			flare,
			sweep,
			turn,
			h,
			size.X,
			size.Y,
			tostring(still.Parent ~= nil)
		)
		if now == drawn then
			return
		end
		drawn = now
		cam.FieldOfView = math.deg(2 * math.atan(h / 2 / CAM_D))
		cam.CFrame = CFrame.lookAt(eye, Vector3.zero)
		local cf = CFrame.Angles(math.rad(-ty * TILT_Y), math.rad(tx * TILT_X + turn), 0)
		for _, q in pieces do
			q.part.CFrame = toward(cf * q.offset, q.order)
		end
		-- 奥の景色・光・箔は、傾きに合わせてずれる（カードの奥に空間があるように見える）
		room.OffsetStudsU = (room.StudsPerTileU - PLATE_W) / 2 + tx * 0.7
		room.OffsetStudsV = (room.StudsPerTileV - PLATE_H) / 2 + ty * 0.5
		rays.OffsetStudsU = (17 - PLATE_W) / 2 + tx * 0.35
		rays.OffsetStudsV = (17 - PLATE_H) / 2 + 2 + ty * 0.25
		rays.Transparency = math.clamp(0.35 - flare * 0.35, 0, 1)
		if holo then
			foil.OffsetStudsV = 2 + ty * 5 + tx * 4 + flare * 6
			foil.OffsetStudsU = tx * 4
			foil.Transparency = 0.72 - 0.2 * math.min(1, math.abs(tx) + math.abs(ty)) - 0.25 * flare
		end
		-- 光沢の帯の真ん中（カードの面の座標）
		local at = if sweep > 0 and sweep < 1
			then (sweep * 2 - 1) * 9
			else (if tx >= 0 then 9 - tx * 11 else -9 - tx * 11)
		local half = 3.5
		local lo, hi = math.max(at - half, -CARD_W / 2 + 0.2), math.min(at + half, CARD_W / 2 - 0.2)
		if hi - lo > 0.05 then
			coat.Size = Vector3.new((hi - lo) * coatNear, (CARD_H - 0.4) * coatNear, 0.02)
			-- 画面の右はカメラから見て -X
			coat.CFrame = toward(cf * CFrame.new(-(lo + hi) / 2, 0, -0.12), TOP)
			gloss.OffsetStudsU = (lo - (at - half)) * coatNear
			gloss.Transparency = 0.45
		else
			gloss.Transparency = 1
		end
		-- 影は、めくれている間は細くなる
		local shadow = owner:FindFirstChild("Shadow")
		if shadow and shadow:IsA("GuiObject") then
			local w = 0.8 * math.abs(math.cos(math.rad(turn)))
			shadow.Size = UDim2.new(w, shadow.Size.X.Offset, 1, shadow.Size.Y.Offset)
			shadow.Position = UDim2.new((1 - w) / 2, shadow.Position.X.Offset, 0, shadow.Position.Y.Offset)
		end
		for b, tex in bands do
			tex.Color3 = rainbow((b - 0.5) / BANDS, tx * 0.3 + ty * 0.2)
		end
		if still.Parent then
			local c = math.cos(math.rad(turn))
			still.Size = UDim2.fromScale(CARD_W * size.Y / (h * size.X) * math.max(c, 0), CARD_H / h)
			still.Visible = c > 0.02
			flatBack.Size = UDim2.fromScale(PLATE_W * size.Y / (h * size.X) * math.max(-c, 0), PLATE_H / h)
			flatBack.Visible = c < -0.02
		end
	end
	local function attach(to: GuiObject, over: GuiObject?)
		owner = to
		hit = over
		drawn = ""
		local frame = to:FindFirstChild("Frame")
		if frame and frame:IsA("GuiObject") then
			frame.Visible = false
		end
		clip.Parent = to
		pose(0, 0)
	end
	eachFrame(clip, pose)
	attach(panel, area)
	return {
		key = key,
		attach = attach,
		detach = function()
			clip.Parent = nil
		end,
		destroy = function()
			clip:Destroy()
		end,
	}
end

-- カードが裏からめくれて現れ、止まると光沢が横切る
function Rich.deal(panel: GuiObject, delay: number)
	if Motion.reduced() then
		return
	end
	drive(panel, delay + 0.05, 0.55, function(k)
		panel:SetAttribute("Turn", 180 * (1 - ease(k, Enum.EasingStyle.Back)))
	end)
	drive(panel, delay + 0.5, 0.6, function(k)
		panel:SetAttribute("Sweep", k)
	end)
end

---------------------------------------------------------------------------
-- 枠に当たる光

-- 窓の縁：光の来る側（右上）を明るく、遠い側を暗くする。
-- ゆらさない（枠の裏で何かが点滅しているように見えた）
function Rich.rim(panel: GuiObject)
	local frame = panel:FindFirstChild("Frame")
	local rim = frame and frame:FindFirstChild("Rim")
	if not (rim and rim:IsA("ImageLabel")) then
		return
	end
	new("UIGradient", {
		Rotation = 115, -- 右上から左下へ
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 226)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 226, 188)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 116, 92)),
		}),
		Parent = rim,
	})
end

---------------------------------------------------------------------------
-- 開き方

-- 部品の大きさ（基準の単位）。親に対する割合で決まる部品は、実際の大きさから求める
local function extent(g: GuiObject): Vector2
	local size = g.Size
	if size.X.Scale == 0 and size.Y.Scale == 0 then
		return Vector2.new(size.X.Offset, size.Y.Offset)
	end
	return g.AbsoluteSize / math.max(0.01, Root.frame.scale)
end

-- 枠：奥（小さく・少し下）からせり出す
local function rise(panel: GuiObject, delay: number, fromX: number)
	local s = scaleOf(panel, "EnterScale")
	local home, anchor, size = panel.Position, panel.AnchorPoint, extent(panel)
	drive(panel, delay, 0.34, function(k)
		local e = ease(k, Enum.EasingStyle.Back)
		local v = 0.82 + 0.18 * e
		s.Scale = v
		-- 縮めても枠の真ん中が動かないように、基準点の分を戻す
		panel.Position = home
			+ UDim2.fromOffset(
				size.X * (1 - v) * (0.5 - anchor.X) + fromX * (1 - e),
				size.Y * (1 - v) * (0.5 - anchor.Y) + 26 * (1 - e)
			)
	end)
end

-- 下の段：画面の下から上がる
local function lift(row: GuiObject, delay: number)
	local home = row.Position
	drive(row, delay, 0.32, function(k)
		row.Position = home + UDim2.fromOffset(0, 190 * (1 - ease(k, Enum.EasingStyle.Back)))
	end)
end

export type Enter = {
	left: GuiObject?,
	cards: { GuiObject }?, -- 順にめくれるカード（何人も並ぶ画面）
	right: GuiObject?,
	rows: { GuiObject }, -- 下から上がる段
	bars: { GuiObject }, -- 伸びる棒の中身（Fill）
	wells: { GuiObject }, -- 順にはまる物（装備の絵）
	main: GuiObject?, -- 最後に光る金のボタン
}
function Rich.enter(e: Enter)
	if Motion.reduced() then
		return
	end
	local left = e.left
	if left then
		rise(left, 0, -30)
		Rich.deal(left, 0)
	end
	if e.right then
		rise(e.right, 0.04, if left then 50 else 0)
	end
	for i, c in e.cards or {} do
		Rich.deal(c, 0.1 + (i - 1) * 0.09)
	end
	for _, r in e.rows do
		lift(r, 0.1)
	end
	for i, b in e.bars do
		local size = b.Size
		drive(b, 0.12 + i * 0.03, 0.35, function(k)
			b.Size =
				UDim2.new(size.X.Scale * ease(k, Enum.EasingStyle.Quart), size.X.Offset, size.Y.Scale, size.Y.Offset)
		end)
	end
	for i, w in e.wells do
		Rich.seat(w, 0.14 + i * 0.06, false)
	end
	local main = e.main
	if main then
		Rich.sheen(main, Tokens.radius.radiusBtn, 4, 0.75, 0.5)
	end
end

---------------------------------------------------------------------------
-- 強くなった瞬間

-- 装備がはまる。strong なら火の粉と光も出す（付け替えたとき）
function Rich.seat(well: GuiObject, delay: number, strong: boolean)
	if Motion.reduced() then
		return
	end
	local s = scaleOf(well, "SeatScale")
	local home, size, anchor = well.Position, extent(well), well.AnchorPoint
	local from = if strong then 1.7 else 0
	drive(well, delay, if strong then 0.2 else 0.24, function(k)
		local e = if strong
			then TweenService:GetValue(k, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			else ease(k, Enum.EasingStyle.Back)
		local v = from + (1 - from) * e
		s.Scale = v
		well.Position = home
			+ UDim2.fromOffset(size.X * (1 - v) * (0.5 - anchor.X), size.Y * (1 - v) * (0.5 - anchor.Y))
	end)
	if strong then
		task.delay(delay + 0.2, function()
			local card = well.Parent
			if card and card:IsA("GuiObject") then
				Rich.sheen(card, 8, 6, 0.7)
				Rich.embers(well, 10)
			end
		end)
	end
end

-- power 0〜1（装備＝1、Lv アップ＝0.5 くらい）。panel＝能力の窓、portrait＝肖像の窓
-- small：何人も並ぶ画面の1人分（枠の光は panel だけ、線は細く）
function Rich.surge(panel: GuiObject, portrait: GuiObject, power: number, small: boolean?)
	-- カードの奥の光と箔（card が毎フレーム Flare を読む）
	local peak = if Motion.reduced() then 0.3 else power
	drive(portrait, 0, 0.9, function(k)
		portrait:SetAttribute(
			"Flare",
			peak * (if k < 0.15 then k / 0.15 else 1 - ease((k - 0.15) / 0.85, Enum.EasingStyle.Quad))
		)
	end)
	if Motion.reduced() then
		return
	end
	-- 光沢が横切る。装備で強くなったときは、カードが1回転する
	drive(portrait, 0, 0.6, function(k)
		portrait:SetAttribute("Sweep", k)
	end)
	if power >= 1 then
		drive(portrait, 0, 0.7, function(k)
			portrait:SetAttribute("Turn", 360 * (1 - ease(k, Enum.EasingStyle.Quart)))
		end)
	end
	-- 枠を走る光：縁の線のグラデーションを1周回す
	local thin = if small then 0.6 else 1
	for _, target in if small then { panel } else { panel, portrait } do
		-- 余白（UIPadding）のある枠では、余白の分を外へ広げて縁に合わせる
		local pad = target:FindFirstChildOfClass("UIPadding")
		local px, py = if pad then pad.PaddingLeft.Offset else 0, if pad then pad.PaddingTop.Offset else 0
		local side = if target == portrait then 0.1 else 0 -- カードは窓より細い
		local ring: Frame = new("Frame", {
			Name = "Surge",
			Position = UDim2.new(side, 4 - px, 0, 4 - py),
			Size = UDim2.new(1 - side * 2, px * 2 - 8, 1, py * 2 - 8),
			BackgroundTransparency = 1,
			ZIndex = 5,
			[CHILDREN] = { Components.corner(8) },
			Parent = target,
		})
		-- 広くにじむ光と、細く明るい芯の2本
		local lines = {}
		for _, l in { { w = 18 * thin, t = 0.6, core = false }, { w = 7 * thin, t = 0, core = true } } do
			local line: Frame = new("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				[CHILDREN] = { Components.corner(8) },
				Parent = ring,
			})
			local stroke = Components.stroke(WHITE, l.w)
			local g: UIGradient = new("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, C.ctaGoldLow),
					ColorSequenceKeypoint.new(0.8, C.rewardGlow),
					ColorSequenceKeypoint.new(1, if l.core then WHITE else C.rewardGlow),
				}),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.45, 1),
					NumberSequenceKeypoint.new(1, l.t),
				}),
				Parent = stroke,
			})
			stroke.Parent = line
			table.insert(lines, { stroke = stroke, g = g, w = l.w })
		end
		drive(ring, 0, 0.8, function(k)
			for _, l in lines do
				l.g.Rotation = -90 + 360 * ease(k, Enum.EasingStyle.Quad)
				l.stroke.Thickness = l.w * (1 - k * k) + 0.5
			end
			if k >= 1 then
				ring:Destroy()
			end
		end)
	end
	Rich.embers(portrait, math.floor(8 + 14 * power))
end

-- カードが上から打ち込まれて止まる（控えから入れた・並び替えた）。delay のあとに現れる
function Rich.slam(face: GuiObject, delay: number)
	if Motion.reduced() then
		return
	end
	local s = scaleOf(face, "SlamScale")
	local home, size, anchor = face.Position, extent(face), face.AnchorPoint
	face.Visible = false
	drive(face, delay, 0.16, function(k)
		if k > 0 then
			face.Visible = true
		end
		local v = 1.45 - 0.45 * TweenService:GetValue(k, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		s.Scale = v
		face.Position = home
			+ UDim2.fromOffset(size.X * (1 - v) * (0.5 - anchor.X), size.Y * (1 - v) * (0.5 - anchor.Y))
	end)
	drive(face, delay + 0.16, 0.6, function(k)
		face:SetAttribute("Sweep", k)
	end)
	task.delay(delay + 0.16, function()
		if face.Parent then
			Rich.embers(face, 14)
		end
	end)
end

-- 縁の線に当たる金属の光（右上が明るく、左下が暗い）
function Rich.metal(stroke: UIStroke)
	new("UIGradient", {
		Rotation = 115,
		Color = ColorSequence.new(WHITE, Color3.fromRGB(150, 140, 135)),
		Parent = stroke,
	})
end

return Rich
