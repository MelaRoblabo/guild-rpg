--!strict
-- 読み込み画面「羅針盤」（D-431）。どちらの画面を出すかは入口（init.client.luau）が決める。
--   ゲームの卓上の地図にある羅針図と航程線に合わせた、金の羅針盤の画面。すぐ出るように、画像を使わず
--   枠・線・文字だけで作る（読み込みを待つ物がない）。
--   - 読み込み中：航程線が羅針盤から画面の端へ引かれ、輪が互いに逆へ回り、針が北を探して揺れる。
--     外周の目盛りが進み具合に合わせて北から時計回りに灯り、灯る先に光の粒が走る。金の粉が舞い、題字に光が走る。
--   - 読み終わり（LoadReady）：残りの目盛りが一気に灯り、針が北で止まって光がはじける →
--     羅針盤のガラスが澄んで真ん中から地図が見え（LoadReveal）、その窓が縁ごと画面の外まで広がって消える（LoadDone）。
--     カメラは窓が開くのに合わせて、高い真上から地図の俯瞰へ降りる（クライアントの Intro → MapCamera.intro）。
--   進み具合と終わりの合図は、クライアントの入口（Main）が LocalPlayer の属性で渡す（LoadProgress・LoadReady）。
--   ゲームの設定で「点滅を減らす」（lessFlashing）なら、終わりは窓を開かず、薄くして消すだけにする
--   （設定はセーブにあるので、読み終わったときに Main が LoadLessMotion で知らせる）。
--   色・文字はデザインシステム（Guild UI）の値を写して使う（この画面は ReplicatedStorage より先に動くので、Tokens を読めない）。

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Plan = require("./LoadingPlan")

-- 羅針盤のあとに写本を出すときの受け渡し（入口が渡す）
export type Gate = {
	ask: (waited: number) -> "wait" | "book" | "map", -- 読み込みが終わってからの秒を渡し、次に出す物を聞く
	open: () -> (), -- 窓が開き始めた：写本を始める
	drop: () -> (), -- 写本は出さない：片付ける
}

-- gui：入口が作った ScreenGui（この中に作る）
-- gate：あれば、窓の向こうに出す物（写本か地図か）を聞く。なければ地図へ入る
return function(gui: ScreenGui, gate: Gate?)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	-- 画面は横向き専用（D-353）。場所の設定（StarterGui）でも横にしてあるが、念のため最初に決める
	playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

	-- 画面の動きの値（ゲームの数値ではない）
	local BG = Color3.fromHex("#120d08") -- 背景（Guild UI の bg000 より少し暖かく）
	local GOLD = Color3.fromHex("#f0c45a") -- coinGold
	local GOLD_DIM = Color3.fromHex("#5c4524") -- 灯っていない目盛り
	local GOLD_DEEP = Color3.fromHex("#a8781f")
	local CREAM = Color3.fromHex("#f3e3c0") -- inkLight
	local NEEDLE_RED = Color3.fromHex("#c8452a")
	local NEEDLE_DARK = Color3.fromHex("#3a2614") -- inkDark
	local FONT_TITLE = Font.fromName("Merriweather", Enum.FontWeight.Heavy) -- Guild UI の display
	local FONT_BODY = Font.fromName("Nunito", Enum.FontWeight.Bold) -- body
	local TITLE = "Send Heroes for Loot"
	local LOADING = "NOW LOADING"
	local COMPASS_SHARE = 0.56 -- 羅針盤の直径（画面の短い辺に対して）
	local COMPASS_Y = 0.43 -- 羅針盤の真ん中の高さ（画面の高さに対して）
	local LINES = 16 -- 航程線（真ん中を通る線。32 方位）
	local DASHES = 48
	local MOTES = 42 -- 金の粉
	local DRAW_TIME = 0.9 -- 航程線を引く秒
	local SAFETY = 60 -- 合図が来なくても閉じる秒（読み込みが壊れても画面に閉じ込めない）

	local reduced = false -- 読み終わったときに LoadLessMotion から決める

	-- 部品 ----------------------------------------------------------------------

	local function new(className: string, props: { [string]: any }): any
		local inst = Instance.new(className)
		local parent = props.Parent
		for k, v in props do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
		if parent then
			inst.Parent = parent
		end
		return inst
	end

	-- 消していくときに、もとの透明度から一緒に薄くする物の一覧
	type Fade = { inst: Instance, prop: string, base: number }
	local outerFx: { Fade } = {} -- 縁（目盛り・外の輪）・航程線・光：窓が広がる間に消す
	local innerFx: { Fade } = {} -- ガラスの中（星・針・文字・中の輪）：澄む段で消す
	local function track(list: { Fade }, inst: Instance, prop: string)
		table.insert(list, { inst = inst, prop = prop, base = (inst :: any)[prop] })
	end
	local function applyFade(list: { Fade }, a: number)
		for _, f in list do
			(f.inst :: any)[f.prop] = 1 - (1 - f.base) * a
		end
	end

	local function circle(parent: Instance, scale: number, z: number): Frame
		return new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(scale, scale),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = z,
			Parent = parent,
		}) :: Frame
	end

	local function round(f: GuiObject)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	end

	local function ring(
		parent: Instance,
		scale: number,
		thick: number,
		color: Color3,
		transparency: number,
		z: number,
		list: { Fade }
	): Frame
		local f = circle(parent, scale, z)
		round(f)
		local s = new("UIStroke", {
			Color = color,
			Thickness = thick,
			Transparency = transparency,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = f,
		})
		track(list, s, "Transparency")
		return f
	end

	-- 画面 ----------------------------------------------------------------------

	local stage: Frame = new("Frame", {
		Name = "Stage",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- 背景：真ん中に丸い窓のある幕。窓の外を太い縁取りで塗る（窓が 0 の間は全部を覆う）
	local cover: Frame = new("Frame", {
		Name = "Cover",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, COMPASS_Y),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = stage,
	})
	round(cover)
	local coverStroke: UIStroke = new("UIStroke", {
		Color = BG,
		Thickness = 4000,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = cover,
	})
	-- 窓の縁の光（開く間だけ）
	local rim: Frame = new("Frame", {
		Name = "Rim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, COMPASS_Y),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = stage,
	})
	round(rim)
	local rimStroke: UIStroke = new("UIStroke", {
		Color = GOLD,
		Thickness = 3,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = rim,
	})

	-- 羅針盤の置き場（大きさは画面に合わせて画素で決める。中の部品は割合で置く）
	local holder: Frame = new("Frame", {
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, COMPASS_Y),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = stage,
	})

	-- ろうそくの明かりのような、真ん中のやわらかい光（薄い丸を重ねる）
	local glow: Frame = new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = holder,
	})
	-- 段が見えないよう、ごく薄い丸をたくさん重ねる（外ほど大きく・暗い色）
	local GLOW_STEPS = 18
	local GLOW_ALPHA = 0.987 -- 1枚の透明度
	local glowRings: { Frame } = {}
	for i = 1, GLOW_STEPS do
		local k = (i - 1) / (GLOW_STEPS - 1)
		local g = circle(glow, 2.9 - 1.85 * k, 2)
		round(g)
		g.BackgroundColor3 = GOLD_DEEP:Lerp(GOLD, k)
		g.BackgroundTransparency = GLOW_ALPHA
		track(outerFx, g, "BackgroundTransparency")
		table.insert(glowRings, g)
	end

	-- 航程線：羅針盤の真ん中から画面の端まで。真ん中ほど濃く、端で消える
	local lines: Frame = new("Frame", {
		Name = "Lines",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, COMPASS_Y),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = stage,
	})
	local lineParts: { { frame: Frame, order: number } } = {}
	for k = 0, LINES - 1 do
		local main = k % 4 == 0
		local half = k % 2 == 0
		local l: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, if main then 2 else 1),
			Rotation = k * 180 / LINES,
			BackgroundColor3 = GOLD,
			BackgroundTransparency = if main then 0.35 elseif half then 0.55 else 0.72,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = lines,
		})
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.22, 0.75),
				NumberSequenceKeypoint.new(0.42, 0),
				NumberSequenceKeypoint.new(0.58, 0),
				NumberSequenceKeypoint.new(0.78, 0.75),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = l,
		})
		track(outerFx, l, "BackgroundTransparency")
		-- 引く順：東西南北 → 斜め → 細かい方位
		table.insert(lineParts, { frame = l, order = if main then 0 elseif half then 1 else 2 })
	end

	-- 羅針盤 --------------------------------------------------------------------

	local compass: Frame = new("Frame", {
		Name = "Body",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = holder,
	})
	local compassScale: UIScale = new("UIScale", { Scale = 1, Parent = compass })

	-- ガラスの奥（航程線を隠す暗い盤面）
	local disk = circle(compass, 0.94, 4)
	round(disk)
	disk.BackgroundColor3 = BG
	disk.BackgroundTransparency = 0.06
	track(innerFx, disk, "BackgroundTransparency")
	local diskShade = circle(compass, 0.94, 4)
	round(diskShade)
	diskShade.BackgroundColor3 = GOLD_DEEP
	diskShade.BackgroundTransparency = 0.9
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = diskShade,
	})
	track(innerFx, diskShade, "BackgroundTransparency")

	-- 縁：二重の輪
	ring(compass, 1, 3, GOLD, 0.05, 8, outerFx)
	ring(compass, 0.955, 1, GOLD, 0.45, 8, outerFx)
	ring(compass, 1.07, 1, GOLD, 0.7, 8, outerFx)

	-- 外の輪の刻み（ゆっくり時計回り）
	local bezel = circle(compass, 1.07, 8)
	for i = 1, 24 do
		local a = math.rad(i * 15)
		local n: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + 0.5 * math.sin(a), 0.5 - 0.5 * math.cos(a)),
			Size = UDim2.fromOffset(5, 5),
			Rotation = i * 15 + 45,
			BackgroundColor3 = GOLD,
			BackgroundTransparency = if i % 6 == 0 then 0.05 else 0.5,
			BorderSizePixel = 0,
			ZIndex = 8,
			Parent = bezel,
		})
		track(outerFx, n, "BackgroundTransparency")
	end

	-- 目盛り（進み具合）。動かさない（北から時計回りに灯る）
	type Tick = { frame: Frame, lit: boolean, litAt: number }
	local ticks: { Tick } = {}
	local tickRing = circle(compass, 1, 9)
	local TICK_R = 0.445
	for i = 1, Plan.TICKS do
		local a = math.rad(Plan.tickAngle(i))
		local major = Plan.isMajor(i)
		local f: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + TICK_R * math.sin(a), 0.5 - TICK_R * math.cos(a)),
			Size = UDim2.new(0, if major then 3 else 2, if major then 0.05 else 0.026, 0),
			Rotation = Plan.tickAngle(i),
			BackgroundColor3 = GOLD_DIM,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			ZIndex = 9,
			Parent = tickRing,
		})
		table.insert(ticks, { frame = f, lit = false, litAt = 0 })
	end
	-- 灯る先を走る光の粒
	local spark = circle(tickRing, 0.05, 10)
	round(spark)
	spark.BackgroundColor3 = Color3.fromRGB(255, 240, 200)
	spark.BackgroundTransparency = 0.05
	local sparkHalo = circle(spark, 2.6, 10)
	round(sparkHalo)
	sparkHalo.BackgroundColor3 = GOLD
	sparkHalo.BackgroundTransparency = 0.7
	track(outerFx, spark, "BackgroundTransparency")
	track(outerFx, sparkHalo, "BackgroundTransparency")

	-- 点線の輪（反時計回り）
	local dashRing = circle(compass, 1, 7)
	local DASH_R = 0.395
	for i = 1, DASHES do
		local a = math.rad(i * 360 / DASHES)
		local d: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + DASH_R * math.sin(a), 0.5 - DASH_R * math.cos(a)),
			Size = UDim2.new(0.026, 0, 0, 2),
			Rotation = i * 360 / DASHES,
			BackgroundColor3 = GOLD,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 7,
			Parent = dashRing,
		})
		track(innerFx, d, "BackgroundTransparency")
	end
	ring(compass, 0.73, 1, GOLD, 0.45, 7, innerFx)
	ring(compass, 0.71, 1, GOLD, 0.75, 7, innerFx)

	-- 中の輪（時計回りに少し速く）：小さなひし形 8 つ
	local innerRing = circle(compass, 1, 7)
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		local r = 0.205
		local m: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + r * math.sin(a), 0.5 - r * math.cos(a)),
			Size = UDim2.fromOffset(5, 5),
			Rotation = 45,
			BackgroundColor3 = GOLD,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 7,
			Parent = innerRing,
		})
		track(innerFx, m, "BackgroundTransparency")
	end
	ring(innerRing, 0.41, 1, GOLD, 0.6, 7, innerFx)

	-- 方位の星：四角を 45 度ずらして重ねた八芒星を 2 重に
	local function square(scale: number, rot: number, thick: number, transparency: number)
		local f: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(scale, scale),
			Rotation = rot,
			BackgroundColor3 = GOLD,
			BackgroundTransparency = 0.94,
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = compass,
		})
		local s = new("UIStroke", {
			Color = GOLD,
			Thickness = thick,
			Transparency = transparency,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = f,
		})
		track(innerFx, f, "BackgroundTransparency")
		track(innerFx, s, "Transparency")
	end
	square(0.382, 45, 2, 0.1)
	square(0.382, 0, 1, 0.55)
	square(0.2, 22.5, 1, 0.45)
	square(0.2, 67.5, 1, 0.45)

	-- 方位の文字
	for i, letter in { "N", "E", "S", "W" } do
		local a = math.rad((i - 1) * 90)
		local r = 0.315
		local tl: TextLabel = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + r * math.sin(a), 0.5 - r * math.cos(a)),
			Size = UDim2.fromScale(0.09, 0.09),
			BackgroundTransparency = 1,
			FontFace = FONT_TITLE,
			Text = letter,
			TextScaled = true,
			TextColor3 = if letter == "N" then Color3.fromRGB(255, 226, 150) else GOLD,
			TextTransparency = if letter == "N" then 0 else 0.3,
			ZIndex = 7,
			Parent = compass,
		})
		track(innerFx, tl, "TextTransparency")
	end

	-- 針：細い軸の先に、北は赤いひし形の矢じり、南は焦げ茶の軸と金の石突き
	local needle = circle(compass, 1, 11)
	local function needleBar(north: boolean)
		local f: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, if north then 1 else 0),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.018, if north then 0.2 else 0.22),
			BackgroundColor3 = if north then NEEDLE_RED else NEEDLE_DARK,
			BorderSizePixel = 0,
			ZIndex = 11,
			Parent = needle,
		})
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = f })
		new("UIGradient", {
			Rotation = 90,
			Color = if north
				then ColorSequence.new(Color3.fromRGB(255, 170, 130), Color3.fromRGB(255, 255, 255))
				else ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 140, 110)),
			Parent = f,
		})
		local s = new("UIStroke", { Color = GOLD, Thickness = 1, Transparency = 0.3, Parent = f })
		track(innerFx, f, "BackgroundTransparency")
		track(innerFx, s, "Transparency")
	end
	needleBar(true)
	needleBar(false)
	-- 矢じり（北）：ひし形を縦に2つ重ねて細長く見せる
	for i, sz in { 0.062, 0.044 } do
		local d: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5 - 0.2 - (i - 1) * 0.03),
			Size = UDim2.fromScale(sz, sz),
			Rotation = 45,
			BackgroundColor3 = if i == 1 then NEEDLE_RED else Color3.fromRGB(255, 120, 80),
			BorderSizePixel = 0,
			ZIndex = 11,
			Parent = needle,
		})
		local s =
			new("UIStroke", { Color = Color3.fromRGB(255, 226, 150), Thickness = 1.5, Transparency = 0.1, Parent = d })
		track(innerFx, d, "BackgroundTransparency")
		track(innerFx, s, "Transparency")
	end
	-- 石突き（南）
	local butt = circle(needle, 0.034, 11)
	butt.Position = UDim2.fromScale(0.5, 0.5 + 0.22)
	round(butt)
	butt.BackgroundColor3 = GOLD_DEEP
	butt.BackgroundTransparency = 0
	track(innerFx, butt, "BackgroundTransparency")
	local hub = circle(needle, 0.06, 12)
	round(hub)
	hub.BackgroundColor3 = GOLD
	hub.BackgroundTransparency = 0
	track(innerFx, hub, "BackgroundTransparency")
	local hubDot = circle(hub, 0.45, 12)
	round(hubDot)
	hubDot.BackgroundColor3 = NEEDLE_DARK
	hubDot.BackgroundTransparency = 0
	track(innerFx, hubDot, "BackgroundTransparency")

	-- 光がはじける（読み終わったとき）
	-- 光：薄い丸を重ねた、真ん中ほど明るいやわらかい光
	local flash = circle(holder, 0.3, 13)
	local flashRings: { Frame } = {}
	for i = 1, 7 do
		local f = circle(flash, 1 - (i - 1) * 0.13, 13)
		round(f)
		f.BackgroundColor3 = Color3.fromRGB(255, 236, 190):Lerp(Color3.fromRGB(255, 255, 245), (i - 1) / 6)
		f.BackgroundTransparency = 1
		table.insert(flashRings, f)
	end
	local ping = ring(holder, 1, 3, Color3.fromRGB(255, 232, 170), 1, 13, {})
	local pingStroke = ping:FindFirstChildOfClass("UIStroke") :: UIStroke

	-- 金の粉 --------------------------------------------------------------------

	type Mote = {
		frame: Frame,
		x: number,
		y: number,
		vy: number,
		sway: number,
		hz: number,
		phase: number,
		base: number,
		vx: number,
	}
	local dust: Frame = new("Frame", {
		Name = "Dust",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = stage,
	})
	local rng = Random.new()
	local motes: { Mote } = {}
	for _ = 1, MOTES do
		local size = rng:NextNumber(2, 5)
		local f: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = if rng:NextNumber() < 0.3 then CREAM else GOLD,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = dust,
		})
		round(f)
		table.insert(motes, {
			frame = f,
			x = rng:NextNumber(),
			y = rng:NextNumber(),
			vy = rng:NextNumber(0.012, 0.035),
			sway = rng:NextNumber(0.004, 0.018),
			hz = rng:NextNumber(0.15, 0.5),
			phase = rng:NextNumber(0, math.pi * 2),
			base = rng:NextNumber(0.25, 0.7),
			vx = 0,
		})
	end

	-- 文字 ----------------------------------------------------------------------

	local textBox: Frame = new("Frame", {
		Name = "Text",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.76),
		Size = UDim2.fromScale(1, 0.2),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = stage,
	})
	local title: TextLabel = new("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(1, 0.36),
		BackgroundTransparency = 1,
		FontFace = FONT_TITLE,
		Text = TITLE,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 1,
		ZIndex = 6,
		Parent = textBox,
	})
	new("UITextSizeConstraint", { MaxTextSize = 64, Parent = title })
	local titleStroke: UIStroke =
		new("UIStroke", { Color = Color3.fromHex("#1e1408"), Thickness = 2, Transparency = 1, Parent = title })
	local titleGrad: UIGradient = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD),
			ColorSequenceKeypoint.new(0.42, GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 250, 230)),
			ColorSequenceKeypoint.new(0.58, GOLD),
			ColorSequenceKeypoint.new(1, GOLD),
		}),
		Rotation = 20,
		Offset = Vector2.new(-1, 0),
		Parent = title,
	})

	local loadingRow: Frame = new("Frame", {
		Name = "NowLoading",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(1, 0.16),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = textBox,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = loadingRow,
	})
	local letters: { TextLabel } = {}
	for i = 1, #LOADING do
		local ch = string.sub(LOADING, i, i)
		local cell: Frame = new("Frame", {
			LayoutOrder = i,
			Size = UDim2.fromScale(if ch == " " then 0.008 else 0.018, 1),
			BackgroundTransparency = 1,
			ZIndex = 6,
			Parent = loadingRow,
		})
		local tl: TextLabel = new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			FontFace = FONT_BODY,
			Text = ch,
			TextScaled = true,
			TextColor3 = CREAM,
			TextTransparency = 1,
			ZIndex = 6,
			Parent = cell,
		})
		new("UITextSizeConstraint", { MaxTextSize = 26, Parent = tl })
		table.insert(letters, tl)
	end

	-- 大きさ（画面に合わせる）-----------------------------------------------------

	local compassD = 300
	local diag = 1000
	local function layout()
		local size = stage.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		compassD = math.floor(math.min(size.X, size.Y) * COMPASS_SHARE)
		diag = size.Magnitude
		holder.Size = UDim2.fromOffset(compassD, compassD)
		coverStroke.Thickness = diag * 1.2
	end
	stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	-- 出す --------------------------------------------------------------------

	gui.Parent = playerGui
	layout()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
	-- 読み込み中はチャットとプレイヤー一覧を隠す（終わったら Roblox の標準どおりに戻す）
	local hidCore = false
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				hidCore = true
				return
			end
			task.wait(0.1)
		end
	end)

	-- 動き ----------------------------------------------------------------------

	local started = os.clock()
	local shown = 0
	local signalAt: number? = nil -- 読み込みが終わった時
	local readyAt: number? = nil -- 終わりの動きを始めた時
	local toBook = false -- 窓の向こうは写本か
	local needleFrom = 0
	local needleAngle = 0
	local revealed = false
	local burst = false
	local spin = { bezel = 0, dash = 0, inner = 0 }
	local finished = false

	local function target(): (number, number)
		-- 本当の進み具合と、止まっていてもそこまでは進めてよい上限
		local p = player:GetAttribute("LoadProgress")
		if typeof(p) == "number" then
			return p, 1
		end
		if game:IsLoaded() then
			return Plan.BOOT, Plan.CLIENT
		end
		return 0, Plan.BOOT
	end

	local function finish()
		if finished then
			return
		end
		finished = true
		if toBook then
			-- 続きは写本が受け持つ（LoadReveal・LoadDone も写本が出す）
			gui:Destroy()
			return
		end
		if gate then
			gate.drop()
		end
		player:SetAttribute("LoadReveal", true)
		player:SetAttribute("LoadDone", true)
		if hidCore then
			pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true)
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
			end)
		end
		gui:Destroy()
	end

	local conn: RBXScriptConnection
	local function step(dt: number)
		local now = os.clock()
		local t = now - started
		-- 確かめる用：Workspace の属性 LoadingHold が true の間は読み込み中の画面のまま止める（Studio で見た目を見る）
		local hold = workspace:GetAttribute("LoadingHold") == true
		local late = t > SAFETY
		if signalAt == nil and ((player:GetAttribute("LoadReady") == true and not hold) or late) then
			signalAt = now
			reduced = player:GetAttribute("LoadLessMotion") == true
		end
		if signalAt and readyAt == nil then
			-- 動きを減らす設定と、読み込みが時間切れのときは、写本を出さない
			local to = if gate == nil or reduced or late then "map" else gate.ask(now - signalAt)
			if to ~= "wait" then
				readyAt = now
				needleFrom = needleAngle
				toBook = to == "book"
				if gate and not toBook then
					gate.drop()
				end
			end
		end
		local o = if readyAt then now - readyAt else -1
		local outro = if o >= 0 then Plan.outro(o, compassD, diag) else nil

		-- 進み具合と目盛り
		if outro then
			shown = Plan.fill(shown, dt)
		else
			local tg, ceil = target()
			shown = Plan.approach(shown, tg, ceil, dt)
		end
		local lit = Plan.ticksLit(shown)
		for i, tk in ticks do
			local on = i <= lit
			if on ~= tk.lit then
				tk.lit = on
				tk.litAt = now
			end
			local f = tk.frame
			if on then
				local k = math.clamp((now - tk.litAt) / 0.35, 0, 1)
				-- 灯った瞬間は白く強く、すぐ金に落ち着く
				f.BackgroundColor3 = Color3.fromRGB(255, 250, 230):Lerp(GOLD, k)
				f.BackgroundTransparency = 0
			else
				f.BackgroundColor3 = GOLD_DIM
				f.BackgroundTransparency = 0.2
			end
		end
		local headA = math.rad(shown * 360)
		spark.Position = UDim2.fromScale(0.5 + TICK_R * math.sin(headA), 0.5 - TICK_R * math.cos(headA))
		spark.Visible = shown > 0.004 and shown < 0.999

		-- 航程線を引く（入ってすぐの 1 秒）
		for _, p in lineParts do
			local k = if reduced then 1 else Plan.easeOut((t - p.order * 0.16) / DRAW_TIME)
			p.frame.Size = UDim2.fromOffset(diag * 1.05 * math.max(k, 0), p.frame.Size.Y.Offset)
		end

		-- 輪を回す（読み終わると速く回して止める感じに）
		local boost = if outro then 1 + 5 * outro.locked else 1
		if not reduced then
			spin.bezel += dt * 6 * boost
			spin.dash -= dt * 10 * boost
			spin.inner += dt * 16 * boost
			bezel.Rotation = spin.bezel
			dashRing.Rotation = spin.dash
			innerRing.Rotation = spin.inner
			lines.Rotation = math.sin(t * 0.12) * 1.5
		end

		-- 針
		if outro then
			needleAngle = if reduced then 0 else Plan.needleSettle(needleFrom, o)
		else
			needleAngle = if reduced then 0 else Plan.needleSearch(t)
		end
		needle.Rotation = needleAngle

		-- 光のゆらぎ（ろうそく）
		local flicker = 0.5 + 0.5 * math.sin(t * 2.3) * math.sin(t * 3.7 + 1)
		for i, g in glowRings do
			if outro == nil then
				g.BackgroundTransparency = GLOW_ALPHA - 0.004 * flicker * (i / #glowRings)
			end
		end

		-- 文字：はじめにふわっと出す。NOW LOADING は波のように明るさが渡る
		local textIn = math.clamp((t - 0.25) / 0.6, 0, 1)
		local textOut = if outro then 1 - math.clamp(o / 0.4, 0, 1) else 1
		title.TextTransparency = 1 - textIn * textOut
		titleStroke.Transparency = 1 - 0.8 * textIn * textOut
		title.Position = UDim2.fromScale(0.5, (1 - Plan.easeOut(textIn)) * 0.06 + (1 - textOut) * 0.05)
		titleGrad.Offset = Vector2.new(((t * 0.45) % 2.4) - 1.2, 0)
		for i, tl in letters do
			local wave = 0.5 + 0.5 * math.sin(t * 3.2 - i * 0.5)
			tl.TextTransparency = 1 - (0.45 + 0.55 * wave) * textIn * textOut
			tl.Position = if reduced then UDim2.new() else UDim2.fromOffset(0, -2.5 * wave)
		end

		-- 金の粉
		for _, m in motes do
			if outro and outro.locked >= 1 and not reduced then
				-- はじけたあと：羅針盤の真ん中から外へ飛ぶ
				m.x += m.vx * dt
				m.y += m.vy * dt
			elseif not reduced then
				m.y -= m.vy * dt
				if m.y < -0.03 then
					m.y = 1.03
					m.x = rng:NextNumber()
				end
			end
			local sx = if reduced then 0 else math.sin(t * m.hz * 6.28 + m.phase) * m.sway
			m.frame.Position = UDim2.fromScale(m.x + sx, m.y)
			local tw = 0.5 + 0.5 * math.sin(t * (1.5 + m.hz * 4) + m.phase)
			local a = (1 - m.base) * (0.35 + 0.65 * tw) * math.clamp(t / 0.8, 0, 1)
			if outro then
				a *= 1 - outro.open
			end
			m.frame.BackgroundTransparency = 1 - a
		end

		if outro == nil then
			return
		end

		-- 読み終わり：光がはじけて、窓が開く
		if o >= Plan.revealAt() and not burst then
			burst = true
			for _, m in motes do
				local dx = m.x - 0.5
				local dy = m.y - COMPASS_Y
				local len = math.max(math.sqrt(dx * dx + dy * dy), 0.05)
				local sp = rng:NextNumber(0.5, 1.4)
				m.vx = dx / len * sp
				m.vy = dy / len * sp
			end
		end
		if o >= Plan.revealAt() and not revealed then
			revealed = true
			if toBook and gate then
				gate.open()
			else
				player:SetAttribute("LoadReveal", true)
			end
		end
		local fo = o - Plan.revealAt()
		if fo >= 0 and not reduced then
			local k = math.clamp(fo / 0.45, 0, 1)
			local fs = 0.4 + 1.3 * Plan.easeOut(k)
			flash.Size = UDim2.fromScale(fs, fs)
			for _, f in flashRings do
				f.BackgroundTransparency = 1 - 0.22 * (1 - k) ^ 2
			end
			local kp = math.clamp(fo / 0.6, 0, 1)
			ping.Size = UDim2.fromScale(1 + 0.9 * Plan.easeOut(kp), 1 + 0.9 * Plan.easeOut(kp))
			pingStroke.Transparency = 0.1 + 0.9 * kp
			pingStroke.Thickness = 4 - 3 * kp
		end

		if reduced then
			-- 動きを減らす：窓は開かず、幕ごと薄くして消す
			local a = 1 - math.clamp((o - Plan.revealAt()) / 0.4, 0, 1)
			coverStroke.Transparency = 1 - a
			applyFade(innerFx, a)
			applyFade(outerFx, a)
			for _, tk in ticks do
				tk.frame.BackgroundTransparency = 1 - a
			end
			if o >= Plan.revealAt() + 0.45 then
				conn:Disconnect()
				finish()
			end
			return
		end

		-- 窓（幕の穴）と、羅針盤の大きさ
		local holeD = outro.hole * compassD
		cover.Size = UDim2.fromOffset(holeD, holeD)
		local grow = math.max(1, outro.hole / Plan.CLEAR_SHARE)
		compassScale.Scale = grow
		glow.Size = UDim2.fromScale(grow, grow)
		-- ガラスの中は澄む段で消え、縁は広がりながら消える
		applyFade(innerFx, 1 - Plan.easeOut(outro.clear))
		local outerA = 1 - Plan.easeIn(outro.open)
		applyFade(outerFx, outerA)
		for _, tk in ticks do
			tk.frame.BackgroundTransparency = 1 - outerA
		end
		rim.Size = UDim2.fromOffset(holeD, holeD)
		rimStroke.Transparency = if outro.hole > 0 then 0.25 + 0.75 * outro.open else 1
		rimStroke.Thickness = 2 + 4 * outro.open
		lines.Rotation += 8 * outro.open
		if outro.done then
			conn:Disconnect()
			finish()
		end
	end
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local ok, err = pcall(step, dt)
		if not ok then
			-- 途中で壊れても、画面に閉じ込めない
			warn("[Loading] 羅針盤が止まった: " .. tostring(err))
			conn:Disconnect()
			if toBook and gate and not revealed then
				gate.open()
			end
			finish()
		end
	end)
end
