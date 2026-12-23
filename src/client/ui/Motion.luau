--!strict
-- 共通の動きの部品（D-269 ⑤、Guild UI「動きの部品」）。画面ごとに作り分けない。
--   Fly          物のアイコンが弧を描いて A から B へ飛び、着いた所が小さく弾む
--   CountUp      数字がカウントアップし、「+N」が浮かんで消える
--   Pulse        押せる・落とせる物がゆっくり脈打つ
--   Stamp        ハンコを押す（Hired・Closed など）
--   Shake        画面（部品）が一瞬揺れて元の位置へ戻る（ハンコを押したときと、宝箱一覧の一覧の段：D-363）
--   ReasonBubble 押せない理由の吹き出し（2秒）。操作を止めるときは中央に出すアラート（D-265 ②）
--   Burst        物から光の筋と粒が外へ飛ぶ（宝箱一覧の一覧の段で宝箱が開いた瞬間：D-363）。「点滅を減らす」なら出さない
-- 1つの動きは 0.3〜0.6 秒。続けて操作したら残りの動きは早送りする（D-269 ⑤）。
-- 「点滅を減らす」がオンなら、飛ぶ・弾むは短く弱くする（D-145）。
-- M8-FX の演出エンジン（D-147）とは別の、UI の小さな動き。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Art = require("./Art")
local Components = require("./Components")
local Create = require("./Create")
local Root = require("./Root")
local Session = require("../Session")
local Tokens = require("./Tokens")
local master = require("../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local Motion = {}

-- 長さ（秒）。D-269 ⑤：1つ 0.3〜0.6 秒
Motion.T = { fly = 0.55, bump = 0.3, count = 0.6, float = 0.9, stamp = 0.3, pulse = 0.6, bubble = 2 }

-- 動きに合わせた効果音（D-393）。Sfx は鳴らすときに読み込む
local function sfx(key: string)
	local Sfx = require("../audio/Sfx") :: any
	Sfx.play(key)
end

-- 進行中の動き（早送りで終わらせる）
local running: { [any]: () -> () } = {}

-- 「点滅を減らす」（D-145）
function Motion.reduced(): boolean
	local view = Session.view
	if view == nil then
		return false
	end
	local ok, prefs = pcall(Game.query.preferences, view, master)
	return ok and prefs ~= nil and prefs.lessFlashing == true
end

local function dur(t: number): number
	return if Motion.reduced() then t * 0.5 else t
end

-- 動きを描く層（Canvas のいちばん上。押せない）
local layer: Frame? = nil
function Motion.layer(): Frame
	if layer == nil or layer.Parent == nil then
		layer = new("Frame", {
			Name = "MotionLayer",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 900,
			Active = false,
			Parent = Root.canvas,
		})
	end
	return layer :: Frame
end

-- 画面の部品の中心を、Canvas の単位（基準の 1280×720）で
function Motion.center(g: GuiObject): Vector2
	local scale = Root.frame.scale
	if scale <= 0 then
		scale = 1
	end
	local origin = Root.canvas.AbsolutePosition
	return (g.AbsolutePosition + g.AbsoluteSize / 2 - origin) / scale
end

local function point(p: GuiObject | Vector2): Vector2
	if typeof(p) == "Vector2" then
		return p
	end
	return Motion.center(p :: GuiObject)
end

local function scaleOf(g: GuiObject): UIScale
	local s = g:FindFirstChild("MotionScale")
	if s and s:IsA("UIScale") then
		return s
	end
	return new("UIScale", { Name = "MotionScale", Parent = g })
end

-- 着いた所が小さく弾む
function Motion.bump(g: GuiObject, amount: number?)
	if g.Parent == nil then
		return
	end
	local s = scaleOf(g)
	local peak = 1 + (if Motion.reduced() then 0.06 else (amount or 0.15))
	local t = dur(Motion.T.bump) / 2
	local up =
		TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = peak })
	up.Completed:Once(function()
		TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
	end)
	up:Play()
end

export type FlyOpts = {
	from: GuiObject | Vector2,
	to: GuiObject | Vector2,
	visual: GuiObject?, -- 飛ばす物（なければ icon から作る）。層に移して、着いたら消す
	icon: string?, -- 「@キー」か記号
	size: number?, -- 飛ぶ物の大きさ（基準の単位）
	endSize: number?, -- 着く時の大きさ（既定は size の半分）
	duration: number?,
	delay: number?,
	arc: number?, -- 弧の高さ（基準の単位）
	keep: boolean?, -- 着いても消さない
	onArrive: (() -> ())?,
}

-- 物のアイコンが弧を描いて A から B へ飛ぶ。B が部品なら着いたときに弾む
function Motion.fly(o: FlyOpts)
	local a, b = point(o.from), point(o.to)
	local size = o.size or 72
	local endSize = o.endSize or size * 0.5
	local g: GuiObject
	if o.visual then
		g = o.visual
	else
		local t = Components.text({ text = o.icon or "•", size = math.floor(size * 0.8), color = C.inkLight })
		t.AutomaticSize = Enum.AutomaticSize.None
		g = t
	end
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.Size = UDim2.fromOffset(size, size)
	g.Position = UDim2.fromOffset(a.X, a.Y)
	g.ZIndex = 901
	Components.zAll(g, 902) -- 下地の部品は一段下（D-395）
	g.Parent = Motion.layer()
	local total = dur(o.duration or Motion.T.fly)
	local arc = o.arc or math.clamp((b - a).Magnitude * 0.25, 40, 200)
	local key = {}
	local elapsed = -(o.delay or 0)
	local conn: RBXScriptConnection
	local function finish()
		if running[key] == nil then
			return
		end
		running[key] = nil
		conn:Disconnect()
		g.Position = UDim2.fromOffset(b.X, b.Y)
		g.Size = UDim2.fromOffset(endSize, endSize)
		if not o.keep then
			g:Destroy()
		end
		sfx("fx_fly_land")
		if typeof(o.to) ~= "Vector2" then
			Motion.bump(o.to :: GuiObject)
		end
		if o.onArrive then
			task.spawn(o.onArrive)
		end
	end
	g.Visible = elapsed >= 0
	if g.Visible then
		sfx("fx_fly_start")
	end
	conn = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < 0 then
			return
		end
		if not g.Visible then
			sfx("fx_fly_start")
		end
		g.Visible = true
		local t = math.clamp(elapsed / total, 0, 1)
		local e = TweenService:GetValue(t, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		local p = a:Lerp(b, e) - Vector2.new(0, math.sin(math.pi * e) * arc)
		local s = size + (endSize - size) * e
		g.Position = UDim2.fromOffset(p.X, p.Y)
		g.Size = UDim2.fromOffset(s, s)
		if t >= 1 then
			finish()
		end
	end)
	running[key] = finish
end

-- 浮かんで消える文字（「+4」など）
function Motion.floatText(at: GuiObject | Vector2, text: string, color: Color3?, size: number?)
	local p = point(at)
	local t = Components.text({
		text = text,
		size = size or Tokens.text.title,
		color = color or C.numHi,
		font = Tokens.font.number,
		stroke = true,
	})
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.fromOffset(p.X, p.Y)
	t.ZIndex = 903
	t.Parent = Motion.layer()
	local d = dur(Motion.T.float)
	local tw = TweenService:Create(
		t,
		TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(p.X, p.Y - 48), TextTransparency = 1 }
	)
	local stroke = t:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(d), { Transparency = 1 }):Play()
	end
	tw.Completed:Once(function()
		t:Destroy()
	end)
	tw:Play()
end

export type CountOpts = {
	prefix: string?,
	suffix: string?,
	duration: number?,
	float: boolean?,
	format: ((number) -> string)?,
	-- 音を差し替える（出現率「1/N」）：上がっている間はループの音、止まったら決まりの音。刻みの音は鳴らさない
	loopSound: string?,
	endSound: string?,
}

-- 数字のカウントアップ。from と to が違えば「+N」を浮かべる
function Motion.countUp(label: TextLabel, from: number, to: number, o: CountOpts?)
	local opts: CountOpts = o or {}
	local fmt = opts.format or function(n: number): string
		return tostring(n)
	end
	local function show(n: number)
		label.Text = (opts.prefix or "") .. fmt(n) .. (opts.suffix or "")
	end
	if from == to then
		show(to)
		return
	end
	local total = dur(opts.duration or Motion.T.count)
	local key = {}
	local elapsed = 0
	local shown = from
	local conn: RBXScriptConnection
	local stopLoop: (() -> ())? = nil
	if opts.loopSound then
		local Sfx = require("../audio/Sfx") :: any
		stopLoop = Sfx.loop(opts.loopSound)
	end
	local function finish()
		if running[key] == nil then
			return
		end
		running[key] = nil
		conn:Disconnect()
		show(to)
		Motion.bump(label, 0.1)
		if stopLoop then
			stopLoop()
		end
		sfx(opts.endSound or "fx_count_end")
	end
	conn = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		local t = math.clamp(elapsed / total, 0, 1)
		local n = math.floor(from + (to - from) * t + 0.5)
		if n ~= shown then
			shown = n
			if stopLoop == nil then
				sfx("fx_count_tick")
			end
		end
		show(n)
		if t >= 1 then
			finish()
		end
	end)
	running[key] = finish
	if opts.float ~= false then
		local diff = to - from
		Motion.floatText(label, (if diff > 0 then "+" else "") .. fmt(diff), if diff > 0 then C.upDark else C.warnDark)
	end
end

-- 押せる・落とせる物がゆっくり脈打つ。戻り値で止める。
-- 縁（UIStroke）があれば縁を琥珀にして太さを脈打たせる（並べた中で大きさを変えると隣を押し出すため）。
-- 縁がなければ大きさを少しだけ脈打たせる
function Motion.pulse(g: GuiObject): () -> ()
	local stroke = g:FindFirstChildOfClass("UIStroke")
	if stroke then
		local color, thick = stroke.Color, stroke.Thickness
		stroke.Color = C.selAmber
		local tw = TweenService:Create(
			stroke,
			TweenInfo.new(Motion.T.pulse, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Thickness = if Motion.reduced() then thick + 2 else thick + 4 }
		)
		tw:Play()
		return function()
			tw:Cancel()
			if stroke.Parent then
				stroke.Color = color
				stroke.Thickness = thick
			end
		end
	end
	local s = scaleOf(g)
	local peak = if Motion.reduced() then 1.03 else 1.07
	local tw = TweenService:Create(
		s,
		TweenInfo.new(Motion.T.pulse, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = peak }
	)
	tw:Play()
	return function()
		tw:Cancel()
		s.Scale = 1
	end
end

-- 部品が一瞬揺れて元の位置へ戻る（ハンコの叩きつけ・宝箱一覧の一覧の段：D-363）。power は 1 で ±6 px ほど。
-- 「点滅を減らす」なら半分の揺れ
function Motion.shake(g: GuiObject, power: number?)
	local k = (power or 1) * (if Motion.reduced() then 0.5 else 1)
	local home = g.Position
	task.spawn(function()
		for _, o in { { 6, -4 }, { -5, 3 }, { 3, -2 }, { -1, 1 } } do
			if g.Parent == nil then
				return
			end
			g.Position = home + UDim2.fromOffset(o[1] * k, o[2] * k)
			task.wait(0.03)
		end
		g.Position = home
	end)
end

-- 光の筋と粒が、部品の中心から外へ飛んで消える（宝箱一覧の一覧の段：D-363）。動きの層に描くので、
-- スクロールの枠で切れない。size は飛ぶ距離の目安（Canvas の単位）。「点滅を減らす」なら何も出さない
local BURST_T = 0.45 -- 筋が伸びて消える秒（画面の動きの値。ゲームの数値ではない）
local BURST_RAYS = 8
local BURST_DOTS = 14
function Motion.burst(at: GuiObject | Vector2, color: Color3?, size: number?)
	if Motion.reduced() then
		return
	end
	local col = color or C.rewardGlow
	local sz = size or 60
	local c = point(at)
	local holder: Frame = new("Frame", {
		Name = "Burst",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(c.X, c.Y),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Parent = Motion.layer(),
	})
	-- 光の筋：中心から外へ伸びながら消える
	for i = 1, BURST_RAYS do
		local pivot: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(0, 0),
			BackgroundTransparency = 1,
			Rotation = (i - 1) * 360 / BURST_RAYS,
			Parent = holder,
		})
		local ray: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(0, -sz * 0.25),
			Size = UDim2.fromOffset(5, 0),
			BackgroundColor3 = col,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			[CHILDREN] = { Components.corner(3) },
			Parent = pivot,
		})
		TweenService:Create(ray, TweenInfo.new(BURST_T, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(5, sz * 0.8),
			Position = UDim2.fromOffset(0, -sz * 0.35),
		}):Play()
		TweenService:Create(
			ray,
			TweenInfo.new(BURST_T, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 1 }
		):Play()
	end
	-- 光の粒：散らばって少し浮きながら消える
	local longest = 0
	for _ = 1, BURST_DOTS do
		local a = math.random() * math.pi * 2
		local d = sz * (0.7 + math.random() * 0.8)
		local ps = 6 + math.random() * 5
		local t = BURST_T + math.random() * 0.3
		longest = math.max(longest, t)
		local dot: Frame = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(ps, ps),
			BackgroundColor3 = col,
			BorderSizePixel = 0,
			[CHILDREN] = { Components.corner(ps) },
			Parent = holder,
		})
		TweenService:Create(dot, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(math.cos(a) * d, math.sin(a) * d - sz * 0.3),
			Size = UDim2.fromOffset(ps * 0.4, ps * 0.4),
		}):Play()
		TweenService:Create(dot, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()
	end
	task.delay(longest + 0.05, function()
		holder:Destroy()
	end)
end

-- ハンコ（Hired・Clear!・REBORN など：D-269）。parent の中央に押す。
--   絵（Images.stamps：かすれのあるゴム印）があれば絵、なければ丸の枠と語。
--   動き：影が縮みながら濃くなる → 上から振り下ろして叩きつける（少し潰れて戻る）→ 下の画面が揺れ、
--   インクの粒が飛び、輪が広がる → インクが紙に染みて濃くなる。「動きを減らす」なら薄く出して濃くするだけ
local STAMP_FALL = 0.2 -- 振り下ろす秒（画面の動きの値。ゲームの数値ではない）
local STAMP_SOAK = 0.5 -- インクが染みる秒
function Motion.stamp(parent: GuiObject, text: string, color: Color3?, size: number?): Frame
	local sz = size or 320
	local col = color or C.warn
	local reduced = Motion.reduced()
	local stamp: Frame = new("Frame", {
		Name = "Stamp",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(sz, sz),
		Rotation = -12,
		BackgroundTransparency = 1,
		ZIndex = 30,
		Parent = parent,
	})
	local image = Art.stamp(text)
	local ink: GuiObject
	if image then
		local img: ImageLabel = new("ImageLabel", {
			Name = "Ink",
			Image = image,
			ImageColor3 = col,
			ImageTransparency = 1,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 31,
			Parent = stamp,
		})
		ink = img
	else
		-- 絵がない語：丸の枠と語（前の形）
		local ring: Frame = new("Frame", {
			Name = "Ink",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 31,
			[CHILDREN] = {
				Components.corner(sz / 2),
				Components.stroke(col, math.max(4, math.floor(sz / 32))),
			},
			Parent = stamp,
		})
		local word = Components.text({
			text = text,
			size = math.clamp(math.floor(sz / 8), 21, 40),
			color = col,
			font = Tokens.font.display,
		})
		word.AutomaticSize = Enum.AutomaticSize.None
		word.Size = UDim2.fromScale(1, 1)
		word.ZIndex = 32
		word.Parent = ring
		ink = ring
	end
	local function setInk(t: number)
		if ink:IsA("ImageLabel") then
			ink.ImageTransparency = t
		else
			local st = ink:FindFirstChildOfClass("UIStroke")
			if st then
				st.Transparency = t
			end
			for _, d in ink:GetDescendants() do
				if d:IsA("TextLabel") then
					d.TextTransparency = t
				end
			end
		end
	end
	local s = new("UIScale", { Scale = 1, Parent = stamp })
	if reduced then
		sfx("fx_stamp")
		setInk(0.5)
		task.delay(0.15, function()
			if stamp.Parent then
				setInk(0)
			end
		end)
		return stamp
	end
	-- 振り下ろし始めは薄く、叩きつけるにつれて濃くなる（大きなハンコで画面を覆わない）
	setInk(0.85)
	if ink:IsA("ImageLabel") then
		TweenService:Create(
			ink,
			TweenInfo.new(STAMP_FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ ImageTransparency = 0.3 }
		):Play()
	else
		setInk(0.35)
	end
	-- 影：押す場所に、振り下ろす間に縮みながら濃くなる
	local shadow: Frame = new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, sz * 0.04, 0.5, sz * 0.06),
		Size = UDim2.fromOffset(sz * 1.5, sz * 1.5),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.95,
		ZIndex = 29,
		[CHILDREN] = { Components.corner(sz) },
		Parent = parent,
	})
	TweenService:Create(
		shadow,
		TweenInfo.new(STAMP_FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = UDim2.fromOffset(sz * 0.95, sz * 0.95), BackgroundTransparency = 0.6 }
	):Play()
	-- 振り下ろす：大きく・傾いて・薄い → 叩きつける
	s.Scale = 2.4
	stamp.Rotation = -26
	local fall = TweenService:Create(
		s,
		TweenInfo.new(STAMP_FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = 0.9 }
	)
	TweenService:Create(stamp, TweenInfo.new(STAMP_FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Rotation = -12,
	}):Play()
	fall.Completed:Once(function()
		if stamp.Parent == nil then
			shadow:Destroy()
			return
		end
		sfx("fx_stamp")
		-- 押した瞬間：少し潰れて戻る・影が消える・インクが濃くなる
		TweenService:Create(s, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		TweenService:Create(shadow, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
		task.delay(0.16, function()
			shadow:Destroy()
		end)
		setInk(0.12)
		task.delay(0.05, function()
			if stamp.Parent == nil then
				return
			end
			-- インクが紙に染みて濃くなる
			local from = 0.12
			local t0 = os.clock()
			while stamp.Parent and os.clock() - t0 < STAMP_SOAK do
				setInk(from * (1 - (os.clock() - t0) / STAMP_SOAK))
				task.wait()
			end
			if stamp.Parent then
				setInk(0)
			end
		end)
		-- 下の画面が揺れる（parent を短く揺らして元の位置へ）
		Motion.shake(parent, sz / 320)
		-- 輪が広がって消える
		local ring: Frame = new("Frame", {
			Name = "Shock",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(sz * 0.9, sz * 0.9),
			BackgroundTransparency = 1,
			ZIndex = 29,
			[CHILDREN] = { Components.corner(sz), Components.stroke(col, math.max(3, math.floor(sz / 40)), 0.2) },
			Parent = parent,
		})
		local rs = ring:FindFirstChildOfClass("UIStroke") :: UIStroke
		TweenService:Create(
			ring,
			TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(sz * 1.45, sz * 1.45) }
		):Play()
		TweenService:Create(rs, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		task.delay(0.42, function()
			ring:Destroy()
		end)
		-- インクの粒が縁から飛ぶ
		local splat = Art.stamp("splat")
		for i = 1, 7 do
			local a = (i / 7) * math.pi * 2 + math.random() * 0.6
			local d0 = sz * 0.42
			local d1 = sz * (0.62 + math.random() * 0.18)
			local ps = sz * (0.06 + math.random() * 0.05)
			local dot: GuiObject
			if splat then
				dot = new("ImageLabel", {
					Image = splat,
					ImageColor3 = col,
					BackgroundTransparency = 1,
					Rotation = math.random(0, 359),
				})
			else
				dot = new("Frame", {
					BackgroundColor3 = col,
					[CHILDREN] = { Components.corner(ps) },
				})
			end
			dot.Name = "Splat"
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.new(0.5, math.cos(a) * d0, 0.5, math.sin(a) * d0)
			dot.Size = UDim2.fromOffset(ps, ps)
			dot.ZIndex = 30
			dot.Parent = parent
			local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(dot, info, {
				Position = UDim2.new(0.5, math.cos(a) * d1, 0.5, math.sin(a) * d1),
				Size = UDim2.fromOffset(ps * 0.6, ps * 0.6),
			}):Play()
			TweenService:Create(
				dot,
				TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				if dot:IsA("ImageLabel") then { ImageTransparency = 1 } else { BackgroundTransparency = 1 }
			):Play()
			task.delay(0.37, function()
				dot:Destroy()
			end)
		end
	end)
	fall:Play()
	return stamp
end

-- 吹き出し（1行。12語まで：D-264 ③）
local function bubble(text: string, big: boolean): Frame
	local b: Frame = new("Frame", {
		Name = if big then "Alert" else "Reason",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(0, if big then 72 else 52),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch75,
		ZIndex = 950,
		[CHILDREN] = {
			Components.corner(if big then 16 else 12),
			Components.stroke(C.ch16, if big then 3 else 2),
			Components.padding(0, 20, 0, 20),
		},
		Parent = Motion.layer(),
	})
	local t = Components.text({
		text = text,
		size = if big then Tokens.text.body else Tokens.text.label,
		color = C.inkDark,
	})
	t.AnchorPoint = Vector2.new(0, 0.5)
	t.Position = UDim2.fromScale(0, 0.5)
	t.ZIndex = 951
	t.Parent = b
	return b
end

local function fadeOut(b: Frame, after: number)
	task.delay(after, function()
		if b.Parent == nil then
			return
		end
		local d = 0.25
		TweenService:Create(b, TweenInfo.new(d), { BackgroundTransparency = 1 }):Play()
		for _, x in b:GetDescendants() do
			if x:IsA("TextLabel") then
				TweenService:Create(x, TweenInfo.new(d), { TextTransparency = 1 }):Play()
			elseif x:IsA("UIStroke") then
				TweenService:Create(x, TweenInfo.new(d), { Transparency = 1 }):Play()
			end
		end
		task.delay(d, function()
			b:Destroy()
		end)
	end)
end

local currentReason: Frame? = nil

-- 押せない理由の吹き出し：押した所の上に1行、2秒（D-264 ②）
function Motion.reason(anchor: GuiObject, text: string)
	if currentReason then
		currentReason:Destroy()
	end
	local b = bubble(text, false)
	currentReason = b
	sfx("ui_disabled")
	local scale = math.max(Root.frame.scale, 0.01)
	local top = (anchor.AbsolutePosition - Root.canvas.AbsolutePosition) / scale
	local cx = top.X + anchor.AbsoluteSize.X / scale / 2
	local w = Root.canvas.AbsoluteSize.X / scale
	b.Position = UDim2.fromOffset(math.clamp(cx, 160, w - 160), math.max(top.Y - 10, Root.bandBottom() + 60))
	Motion.bump(b, 0.08)
	fadeOut(b, Motion.T.bubble)
end

-- 操作を止めるときのアラート：画面の中央に出す（D-265 ②「Can't add to a party on an adventure」）
function Motion.alert(text: string)
	if currentReason then
		currentReason:Destroy()
	end
	local b = bubble(text, true)
	currentReason = b
	sfx("fx_alert")
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(0.5, 0.42)
	Motion.bump(b, 0.08)
	fadeOut(b, Motion.T.bubble)
end

-- 残りの動きを早送りで終わらせる
function Motion.finishAll()
	local list = {}
	for _, f in running do
		table.insert(list, f)
	end
	for _, f in list do
		f()
	end
end

-- 続けて操作したら残りは早送り（D-269 ⑤）
UserInputService.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
		task.defer(Motion.finishAll)
	end
end)

return Motion
