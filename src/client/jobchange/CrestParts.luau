--!strict
-- ジョブチェンジの演出「紋章の門」（D-454）の部品。どれも舞台（RebirthStage の folder）の中に作り、舞台を消せば一緒に消える。
--   - 紋（crest）：刻みのある大きな輪＋内側の輪＋輪の上の丸い札（系統の印）。SurfaceGui で描く。印は顔に重ねない（D-454）
--   - 系統の印：戦士系＝斜めの剣・探索系＝矢・魔法系＝三日月と星・支援系＝盾（小さいと「×」や十字に見える形は使わない）
--   - かけら（shard）：紋の破片。光る薄いくさび形
--   - 職の武器（weapon）：札の印を大きくした物（大剣・大弓の矢・杖と星・大盾）。Part を組んで作り、先端を原点にして下を向く
--   - 翼（wings）：かけらを背中に並べた物（上位ジョブ）
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local TweenService = game:GetService("TweenService")

local Create = require("../ui/Create")
local FxVfx = require("../chest/FxVfx")

local new = Create.new
local part = FxVfx.part

local CrestParts = {}

local CANVAS = 600 -- 紋の SurfaceGui のキャンバス（正方形の画素）
local RING_Y = 0.56 -- キャンバスの中の輪の中心の高さ（割合）。上に札の場所を空ける
local RING_R = 0.36 -- 輪の半径（キャンバスの幅に対する割合）
local BADGE_R = 0.11 -- 札の半径
local BADGE_FILL = Color3.fromRGB(28, 22, 34)
local WHITE = Color3.new(1, 1, 1)
CrestParts.GOLD = Color3.fromRGB(255, 214, 110)
CrestParts.WING = Color3.fromRGB(214, 160, 70) -- 翼のかけら（光りすぎて塊に見えないよう金より暗く）

export type Crest = {
	part: Part,
	gui: SurfaceGui,
	radius: number, -- 輪の半径（スタッド）
	offset: CFrame, -- 輪の中心から板の中心へのずれ（輪の中心を合わせるとき CFrame に掛ける）
	cracks: Frame, -- ひびの線を入れる枠
}

local function lighten(c: Color3, k: number): Color3
	return c:Lerp(WHITE, k)
end
CrestParts.lighten = lighten

-- 0〜1 の座標の中に棒を置く（中心・長さ・太さは枠の幅に対する割合、角度は時計回りの度）
local function bar(
	parent: Instance,
	x: number,
	y: number,
	len: number,
	thick: number,
	deg: number,
	color: Color3
): Frame
	return new("Frame", {
		Name = "Ink",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(thick, len),
		Rotation = deg,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	}) :: Frame
end

local function dot(parent: Instance, x: number, y: number, d: number, color: Color3): Frame
	local f = bar(parent, x, y, d, d, 0, color)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	return f
end

-- 系統の印（札の中。parent は正方形の枠）
local function glyph(parent: Instance, line: string, color: Color3)
	if line == "warrior" then
		-- 斜めの剣1本（交差した2本は小さいと「×」に、立てた1本は十字に見えるため）。刃先は右上
		bar(parent, 0.55, 0.45, 0.72, 0.1, 45, color) -- 刃
		bar(parent, 0.3, 0.7, 0.34, 0.08, -45, color) -- 鍔
		bar(parent, 0.21, 0.79, 0.16, 0.07, 45, color) -- 柄
		dot(parent, 0.14, 0.86, 0.13, color) -- 柄頭
	elseif line == "scout" then
		-- 右上を向いた矢
		bar(parent, 0.47, 0.53, 0.72, 0.07, 45, color)
		local head = bar(parent, 0.7, 0.3, 0.22, 0.22, 45, color)
		head.Name = "Ink"
		for _, k in { 0, 0.11 } do
			bar(parent, 0.26 + k, 0.62 + k, 0.16, 0.05, -45 + 90, color)
			bar(parent, 0.33 + k, 0.71 + k, 0.16, 0.05, -45 + 90, color)
		end
	elseif line == "mage" then
		-- 三日月と小さな星（縦横に伸びる星は小さいと「＋」の十字に見えるため）
		dot(parent, 0.46, 0.54, 0.7, color)
		dot(parent, 0.6, 0.42, 0.6, BADGE_FILL)
		dot(parent, 0.74, 0.3, 0.14, color)
	else
		-- 盾（角の丸い盾と、真ん中の丸い鋲）
		local s = bar(parent, 0.5, 0.5, 0.66, 0.56, 0, color)
		new("UICorner", { CornerRadius = UDim.new(0.32, 0), Parent = s })
		dot(parent, 0.5, 0.46, 0.2, BADGE_FILL)
	end
end

local function ring(parent: Instance, r: number, thick: number, color: Color3, name: string): Frame
	local f = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, RING_Y),
		Size = UDim2.fromScale(r * 2, r * 2),
		BackgroundTransparency = 1,
		Parent = parent,
	}) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	new("UIStroke", { Color = color, Thickness = thick, Parent = f })
	return f
end

-- 紋を作る。cf は輪の中心（板の前の面 -Z が見せる側）。radius は輪の半径（スタッド）。
--   opts.gold：外の輪と札の縁を金に（上位ジョブ）。opts.ringOnly：札と内側の輪なし（床の輪・門の内側の輪）。
--   opts.face：SurfaceGui を貼る面（床に寝かせるときは Top）
function CrestParts.crest(
	parent: Instance,
	cf: CFrame,
	radius: number,
	color: Color3,
	line: string,
	opts: { gold: boolean?, ringOnly: boolean?, face: Enum.NormalId?, brightness: number? }?
): Crest
	local o = opts or {}
	local size = radius / RING_R
	local face = o.face or Enum.NormalId.Front
	-- 輪の中心を板の中心から下へずらしてあるので、板はその分だけ上へ（寝かせたときは奥へ）
	local shift = (RING_Y - 0.5) * size
	local offset = if face == Enum.NormalId.Top then CFrame.new(0, 0, -shift) else CFrame.new(0, shift, 0)
	local p = part(parent, {
		Name = "Crest",
		Size = if face == Enum.NormalId.Top then Vector3.new(size, 0.05, size) else Vector3.new(size, size, 0.05),
		CFrame = cf * offset,
		Transparency = 1,
	})
	local gui = new("SurfaceGui", {
		Name = "CrestGui",
		AutoLocalize = false, -- Roblox の自動翻訳は使わない（D-438）
		Face = face,
		CanvasSize = Vector2.new(CANVAS, CANVAS),
		LightInfluence = 0,
		Brightness = o.brightness or 2.2,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = p,
	}) :: SurfaceGui
	local rim = if o.gold then CrestParts.GOLD else color
	ring(gui, RING_R, CANVAS * 0.018, rim, "Outer")
	-- 刻み（外の輪の内側。少しずつ長さを変える）
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local rr = RING_R * 0.93
		bar(
			gui,
			0.5 + math.cos(a) * rr,
			RING_Y + math.sin(a) * rr,
			if i % 2 == 0 then 0.05 else 0.03,
			0.006,
			math.deg(a) + 90,
			rim
		).Name =
			"Tick"
	end
	if not o.ringOnly then
		ring(gui, RING_R * 0.8, CANVAS * 0.008, color, "Inner")
		-- 札：輪の上に丸い札、中に系統の印
		local badge = new("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, RING_Y - RING_R),
			Size = UDim2.fromScale(BADGE_R * 2, BADGE_R * 2),
			BackgroundColor3 = BADGE_FILL,
			ZIndex = 2,
			Parent = gui,
		}) :: Frame
		new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = badge })
		new("UIStroke", { Color = rim, Thickness = CANVAS * 0.012, Parent = badge })
		local holder = new("Frame", {
			Name = "Glyph",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.72, 0.72),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = badge,
		})
		glyph(holder, line, color)
		for _, g in holder:GetChildren() do
			if g:IsA("GuiObject") then
				g.ZIndex = 3
			end
		end
	end
	local cracks = new("Frame", {
		Name = "Cracks",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = gui,
	}) :: Frame
	return { part = p, gui = gui, radius = radius, offset = offset, cracks = cracks }
end

-- 紋の位置を輪の中心で合わせる
function CrestParts.place(c: Crest, cf: CFrame)
	c.part.CFrame = cf * c.offset
end

-- 紋の色を変える（rim を渡すと外の輪・刻み・札の縁はその色）
function CrestParts.recolor(c: Crest, color: Color3, rim: Color3?)
	for _, d in c.gui:GetDescendants() do
		if d:IsA("UIStroke") then
			local parentName = d.Parent and d.Parent.Name or ""
			d.Color = if (parentName == "Outer" or parentName == "Badge") and rim then rim else color
		elseif d:IsA("Frame") and (d.Name == "Ink" or d.Name == "Tick") then
			d.BackgroundColor3 = if d.Name == "Tick" and rim then rim else color
		end
	end
end

-- 全体の透明度（0＝見える、1＝消える）。seconds 0 ならすぐ
function CrestParts.fade(c: Crest, alpha: number, seconds: number)
	for _, d in c.gui:GetDescendants() do
		local props: { [string]: any }? = nil
		if d:IsA("UIStroke") then
			props = { Transparency = alpha }
		elseif d:IsA("Frame") and (d.Name == "Ink" or d.Name == "Tick" or d.Name == "Crack" or d.Name == "Badge") then
			props = { BackgroundTransparency = alpha }
		end
		if props then
			if seconds <= 0 then
				for k, v in props do
					(d :: any)[k] = v
				end
			else
				FxVfx.tween(d, seconds, props)
			end
		end
	end
end

-- 端から崩して消す（一様に薄くしない：D-454 の決まり）。seconds の間に部品ごとにばらばらに消える
function CrestParts.erode(c: Crest, seconds: number)
	for _, d in c.gui:GetDescendants() do
		local delay = math.random() * seconds * 0.7
		local t = seconds * 0.3
		task.delay(delay, function()
			if d.Parent == nil then
				return
			end
			if d:IsA("UIStroke") then
				FxVfx.tween(d, t, { Transparency = 1 })
			elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
				FxVfx.tween(d, t, { BackgroundTransparency = 1, Size = d.Size + UDim2.fromScale(0.01, 0.01) })
			end
		end)
	end
end

-- ひびを1本入れる（輪の中心から外へ、ジグザグに）。seed でひびごとに形を変える
function CrestParts.crack(c: Crest, seed: number, color: Color3?)
	local rnd = Random.new(seed)
	local a = rnd:NextNumber(0, math.pi * 2)
	local x, y = 0.5, RING_Y
	local steps = 5
	for i = 1, steps do
		a += rnd:NextNumber(-0.5, 0.5)
		local len = RING_R * 1.15 / steps
		local nx, ny = x + math.cos(a) * len, y + math.sin(a) * len
		local seg = bar(
			c.cracks,
			(x + nx) / 2,
			(y + ny) / 2,
			len * 1.05,
			0.008 + 0.006 * (steps - i) / steps,
			math.deg(a) + 90,
			color or WHITE
		)
		seg.Name = "Crack"
		seg.ZIndex = 5
		x, y = nx, ny
	end
end

-- ひびだけ残して紋を消す（真っ暗の間）
function CrestParts.cracksOnly(c: Crest)
	for _, d in c.gui:GetDescendants() do
		if d:IsA("UIStroke") then
			d.Transparency = 1
		elseif d:IsA("Frame") and d.Name ~= "Crack" and d.Name ~= "Cracks" then
			d.BackgroundTransparency = 1
		end
	end
end

-- 輪の上の点（輪の中心 cf・半径 r・角度 a）。輪の面は cf の XY 面
function CrestParts.ringPoint(cf: CFrame, r: number, a: number): Vector3
	return cf:PointToWorldSpace(Vector3.new(math.cos(a) * r, math.sin(a) * r, 0))
end

-- かけら（紋の破片の光るくさび）。cf の位置に置く
function CrestParts.shard(parent: Instance, cf: CFrame, color: Color3, scale: number?): WedgePart
	local s = (scale or 1) * (0.55 + math.random() * 0.6)
	local w = Instance.new("WedgePart")
	w.Name = "Shard"
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.CastShadow = false
	w.Material = Enum.Material.Neon
	w.Color = color
	w.Size = Vector3.new(0.05, s * 1.5, s * 0.45)
	w.CFrame = cf * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
	w.Parent = parent
	return w
end

local function neon(parent: Instance, props: { [string]: any }): Part
	props.Material = props.Material or Enum.Material.Neon
	return part(parent, props)
end

-- 職の武器。先端（下の端）を原点にして、上へ伸びる。length は全体の長さ（スタッド）。
--   色は系統の色（刃・矢じりなどは明るく、縁と飾りは gold のとき金）
function CrestParts.weapon(parent: Instance, line: string, color: Color3, gold: boolean, length: number): Model
	local m = Instance.new("Model")
	m.Name = "JobWeapon"
	local L = length
	local hi = lighten(color, 0.55)
	local trim = if gold then CrestParts.GOLD else lighten(color, 0.2)
	local dark = Color3.fromRGB(70, 40, 36)
	local base = CFrame.new()
	if line == "warrior" then
		-- 大剣：太い刃・先は菱形・反った鍔・大きな柄頭（十字に見せない）
		local bw = L * 0.11
		neon(m, {
			Name = "Blade",
			Size = Vector3.new(bw, L * 0.6, L * 0.025),
			CFrame = base * CFrame.new(0, L * 0.38, 0),
			Color = hi,
		})
		neon(m, {
			Name = "Fuller",
			Size = Vector3.new(bw * 0.18, L * 0.52, L * 0.03),
			CFrame = base * CFrame.new(0, L * 0.4, 0),
			Color = color,
		})
		neon(m, {
			Name = "Tip",
			Size = Vector3.new(bw * 0.707, bw * 0.707, L * 0.025),
			CFrame = base * CFrame.new(0, L * 0.08, 0) * CFrame.Angles(0, 0, math.rad(45)),
			Color = hi,
		})
		for _, sgn in { 1, -1 } do
			neon(m, {
				Name = "Guard",
				Size = Vector3.new(L * 0.17, L * 0.035, L * 0.05),
				CFrame = base * CFrame.new(sgn * L * 0.08, L * 0.7, 0) * CFrame.Angles(0, 0, math.rad(sgn * 14)),
				Color = trim,
			})
		end
		part(m, {
			Name = "Grip",
			Size = Vector3.new(L * 0.035, L * 0.16, L * 0.035),
			CFrame = base * CFrame.new(0, L * 0.8, 0),
			Color = dark,
			Material = Enum.Material.Fabric,
		})
		neon(m, {
			Name = "Pommel",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * L * 0.075,
			CFrame = base * CFrame.new(0, L * 0.9, 0),
			Color = trim,
		})
	elseif line == "scout" then
		-- 大弓の矢：菱形の矢じり・細い矢柄・3枚の羽根
		neon(m, {
			Name = "Head",
			Size = Vector3.new(L * 0.12, L * 0.12, L * 0.02),
			CFrame = base * CFrame.new(0, L * 0.085, 0) * CFrame.Angles(0, 0, math.rad(45)),
			Color = hi,
		})
		part(m, {
			Name = "Shaft",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(L * 0.82, L * 0.03, L * 0.03),
			CFrame = base * CFrame.new(0, L * 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = trim,
			Material = Enum.Material.Neon,
		})
		for i = 0, 2 do
			neon(m, {
				Name = "Fletch",
				Size = Vector3.new(L * 0.012, L * 0.14, L * 0.07),
				CFrame = base * CFrame.new(0, L * 0.88, 0) * CFrame.Angles(0, math.rad(i * 120), 0) * CFrame.new(
					0,
					0,
					L * 0.04
				) * CFrame.Angles(math.rad(-12), 0, 0),
				Color = color,
			})
		end
	elseif line == "mage" then
		-- 杖と星：長い杖の上にきらめく星
		part(m, {
			Name = "Staff",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(L * 0.74, L * 0.04, L * 0.04),
			CFrame = base * CFrame.new(0, L * 0.37, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = dark,
			Material = Enum.Material.Wood,
		})
		neon(m, {
			Name = "Ferrule",
			Size = Vector3.new(L * 0.05, L * 0.05, L * 0.05),
			CFrame = base * CFrame.new(0, L * 0.02, 0) * CFrame.Angles(0, 0, math.rad(45)),
			Color = trim,
		})
		neon(m, {
			Name = "Core",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * L * 0.09,
			CFrame = base * CFrame.new(0, L * 0.86, 0),
			Color = WHITE,
		})
		-- 8方向に等しく伸びる光（縦横だけ長いと十字に見えるため）
		for _, deg in { 0, 45, 90, 135 } do
			neon(m, {
				Name = "Ray",
				Size = Vector3.new(L * 0.025, L * 0.24, L * 0.025),
				CFrame = base * CFrame.new(0, L * 0.86, 0) * CFrame.Angles(0, 0, math.rad(deg)),
				Color = hi,
			})
		end
		neon(m, {
			Name = "Collar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(L * 0.03, L * 0.07, L * 0.07),
			CFrame = base * CFrame.new(0, L * 0.74, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = trim,
		})
	else
		-- 大盾：上が四角く下がとがった盾（下の先を原点に）。表は金属で、縁だけ光らせる（丸い光る板は光の玉に見えたため）
		local w = L * 0.46
		local h = L * 0.42
		local face = lighten(color, 0.15)
		part(m, {
			Name = "Face",
			Size = Vector3.new(w, h, L * 0.03),
			CFrame = base * CFrame.new(0, w * 0.5 + h / 2, 0),
			Color = face,
			Material = Enum.Material.Metal,
		})
		part(m, {
			Name = "Point",
			Size = Vector3.new(w * 0.707, w * 0.707, L * 0.03),
			CFrame = base * CFrame.new(0, w * 0.5, 0) * CFrame.Angles(0, 0, math.rad(45)),
			Color = face,
			Material = Enum.Material.Metal,
		})
		local top = w * 0.5 + h
		neon(m, {
			Name = "RimTop",
			Size = Vector3.new(w * 1.04, L * 0.03, L * 0.04),
			CFrame = base * CFrame.new(0, top, -L * 0.005),
			Color = trim,
		})
		for _, sgn in { 1, -1 } do
			neon(m, {
				Name = "RimSide",
				Size = Vector3.new(L * 0.03, h, L * 0.04),
				CFrame = base * CFrame.new(sgn * w / 2, w * 0.5 + h / 2, -L * 0.005),
				Color = trim,
			})
			neon(m, {
				Name = "RimPoint",
				Size = Vector3.new(L * 0.03, w * 0.72, L * 0.04),
				CFrame = base
					* CFrame.new(sgn * w * 0.25, w * 0.25, -L * 0.005)
					* CFrame.Angles(0, 0, math.rad(sgn * 45)),
				Color = trim,
			})
		end
		neon(m, {
			Name = "Boss",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * w * 0.22,
			CFrame = base * CFrame.new(0, w * 0.5 + h * 0.55, -L * 0.02),
			Color = hi,
		})
	end
	m.WorldPivot = base
	m.Parent = parent
	return m
end

-- 武器を透明にしていく（ほどける）。seconds で消える
function CrestParts.dissolve(m: Model, seconds: number)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			task.delay(math.random() * seconds * 0.5, function()
				if p.Parent then
					TweenService:Create(p, TweenInfo.new(seconds * 0.5), { Transparency = 1 }):Play()
				end
			end)
		end
	end
end

-- 翼（背中の左右にかけらを並べた物）。center はカードの中心（-Z がカメラの側）。広がった形の CFrame の一覧を返す
function CrestParts.wingTargets(center: CFrame, span: number): { CFrame }
	local out = {}
	for _, side in { -1, 1 } do
		for row = 0, 3 do
			local n = 7 - row
			for k = 0, n - 1 do
				local t = k / math.max(1, n - 1)
				local x = side * (1.6 + t * span)
				local y = 0.8 + row * -0.75 + math.sin(t * math.pi) * span * 0.28 + t * 0.4
				local cf = center
					* CFrame.new(x, y, 0.9 + t * 0.4)
					* CFrame.Angles(0, 0, math.rad(side * (-30 - t * 40)))
					* CFrame.Angles(0, math.rad(90), 0)
				table.insert(out, cf)
			end
		end
	end
	return out
end

return CrestParts
