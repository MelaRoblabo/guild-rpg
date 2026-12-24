--!strict
-- 読み込み画面「写本」の進行役。羅針盤（Compass）が本当の読み込みを見せている裏で舞台を作って描いておき、
--   読み込みが終わって絵が落ち着いたら、羅針盤の窓の向こうで始まる（start）。
--   初めて開く端末では、標準の素材・灯り・描く準備が後から届く。最初から見せると、自分で光る物（炎・窓）だけが
--   暗闇に浮かび、本は途中から現れる。描けたかを知る命令はないので、描き続けた時間とコマの滑らかさで見分ける。
--   ろうそくの灯る洋館の机に、古い本が1冊。題名が光り、表紙が開き、ページがめくれて、紙の世界が立ち上がる。
--   ページの縁の組み紐が、本当の読み込みに合わせて奥から手前へ金に染まる。その間に夜が明け、冒険者の馬車がギルドから城へ進む。
--   左右のひもが手前で結ばれると、金の光が広がり、カメラが紙の世界の上を朝日へ向かって飛ぶ。光が引くと、本物の地図の上を
--   窓の日差しへ向かって飛んでいて、そのまま街へ近づく（クライアントの Intro → MapCamera.fly）。
--   街に着く（LoadLanded）まで画面の部品は隠したまま、上下に帯を出しておく。
--   読み終わったあとに押すと近道：金の光で包んで、街のすぐ手前から始める（本の途中でも、地図の上を飛んでいる途中でも）。
--   舞台は Stage（パーツだけ。画像なし）、時間割は BookPlan。
--   読み込み中だけ Lighting の値を差し替え、地図へ切り替えるときに元へ戻す。後から届いた値も元の値として覚える。

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LoadingPlan = require("./LoadingPlan")
local Plan = require("./BookPlan")
local Stage = require("@self/Stage")

-- 画面の動きの値（ゲームの数値ではない）
local ORIGIN = CFrame.new(0, 3000, 0) -- 地図から離れた所に組む
local SAFETY = 60 -- 合図が来なくても閉じる秒
local FOV_STORY, FOV_GAME = 40, 70
local WIDE = 1.45 -- この縦横比より縦長なら、本が入るまでカメラを引く
local TITLE = "Send Heroes for Loot"
local LOADING = "NOW LOADING"
local START = "TAP TO START" -- 読み終わって、押せば近道できるようになったら
local SWAP = 0.25 -- 文字を入れ替えるとき、消える・現れるそれぞれの秒
local GOLD = Color3.fromHex("#f0c45a")
local CREAM = Color3.fromHex("#f3e3c0")
local GLOW = Color3.fromRGB(255, 222, 158)
local FONT_TITLE = Font.fromName("Merriweather", Enum.FontWeight.Heavy)
local FONT_BODY = Font.fromName("Nunito", Enum.FontWeight.Bold)
local FLECKS = 46 -- 画面の手前を舞う金の粉（切り替えをまたいで残り、つなぎになる）
local LIGHT_SET: { [string]: any } = {
	Ambient = Color3.fromRGB(16, 13, 16),
	OutdoorAmbient = Color3.fromRGB(16, 13, 16),
	Brightness = 0,
	ExposureCompensation = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0.2,
}

local function new(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

export type Book = {
	drawn: number, -- 裏で描いた秒
	smooth: number, -- 続けて滑らかに描けたコマ数
	failed: boolean,
	start: () -> (), -- 物語を始める
	drop: () -> (), -- 出さずに片付ける（地図へは羅針盤から入る）
}

return function(gui: ScreenGui): Book
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local rng = Random.new()

	-- 画面の上の物 ------------------------------------------------------------

	-- 入力を受け止める（後ろの地図を触らせない）。読み終わったあとに押すと近道する
	local catcher: TextButton = new("TextButton", {
		Name = "Catcher",
		AutoLocalize = false,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	-- 四隅を暗くする
	for _, e in
		{
			{ UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0), 90 },
			{ UDim2.fromScale(1, 0.34), UDim2.fromScale(0, 0.66), -90 },
			{ UDim2.fromScale(0.22, 1), UDim2.fromScale(0, 0), 0 },
			{ UDim2.fromScale(0.22, 1), UDim2.fromScale(0.78, 0), 180 },
		}
	do
		local f = new("Frame", {
			Name = "Vignette",
			Size = e[1],
			Position = e[2],
			BackgroundColor3 = Color3.fromRGB(10, 6, 4),
			BorderSizePixel = 0,
			Parent = gui,
		})
		new("UIGradient", {
			Rotation = e[3],
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.25),
				NumberSequenceKeypoint.new(0.5, 0.72),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = f,
		})
	end
	local text: Frame = new("Frame", {
		Name = "Text",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.965),
		Size = UDim2.fromScale(0.9, 0.13),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = gui,
	})
	local title: TextLabel = new("TextLabel", {
		Name = "Title",
		AutoLocalize = false,
		Size = UDim2.fromScale(1, 0.66),
		BackgroundTransparency = 1,
		FontFace = FONT_TITLE,
		Text = TITLE,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 1,
		ZIndex = 5,
		Parent = text,
	})
	new("UITextSizeConstraint", { MaxTextSize = 64, Parent = title })
	local titleStroke: UIStroke =
		new("UIStroke", { Color = Color3.fromHex("#1e1408"), Thickness = 2, Transparency = 1, Parent = title })
	local titleGrad: UIGradient = new("UIGradient", {
		Rotation = 20,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD),
			ColorSequenceKeypoint.new(0.44, GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 250, 230)),
			ColorSequenceKeypoint.new(0.56, GOLD),
			ColorSequenceKeypoint.new(1, GOLD),
		}),
		Parent = title,
	})
	local loading: TextLabel = new("TextLabel", {
		Name = "NowLoading",
		AutoLocalize = false,
		Position = UDim2.fromScale(0, 0.72),
		Size = UDim2.fromScale(1, 0.26),
		BackgroundTransparency = 1,
		FontFace = FONT_BODY,
		Text = LOADING,
		TextScaled = true,
		TextColor3 = CREAM,
		TextTransparency = 1,
		ZIndex = 5,
		Parent = text,
	})
	local loadingMax: UITextSizeConstraint = new("UITextSizeConstraint", { MaxTextSize = 22, Parent = loading })
	-- 金の光の幕（切り替えを包む）と、始まりの暗がり
	local glow: Frame = new("Frame", {
		Name = "Glow",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GLOW,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 8,
		Parent = gui,
	})
	local dark: Frame = new("Frame", {
		Name = "Dark",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 5, 4),
		BorderSizePixel = 0,
		ZIndex = 10,
		Parent = gui,
	})
	-- 地図の上を飛ぶ間の上下の帯（光の幕の裏で出し、着いたら引く）
	local bars: { Frame } = {}
	for i = 0, 1 do
		table.insert(
			bars,
			new("Frame", {
				Name = "Bar",
				AnchorPoint = Vector2.new(0, i),
				Position = UDim2.fromScale(0, i),
				Size = UDim2.fromScale(1, 0),
				BackgroundColor3 = Color3.fromRGB(8, 5, 4),
				BorderSizePixel = 0,
				ZIndex = 7,
				Parent = gui,
			})
		)
	end
	local function bar(k: number)
		for _, f in bars do
			f.Size = UDim2.fromScale(1, Plan.BAR * k)
		end
	end
	type Fleck = { frame: Frame, x: number, y: number, vx: number, vy: number, seed: number, base: number }
	local flecks: { Fleck } = {}
	for i = 1, FLECKS do
		local size = rng:NextNumber(2, 5.5)
		local f: Frame = new("Frame", {
			Name = "Fleck",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = if i % 3 == 0 then CREAM else GOLD,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 9,
			Parent = gui,
		})
		new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
		table.insert(flecks, {
			frame = f,
			x = rng:NextNumber(),
			y = rng:NextNumber(),
			vx = rng:NextNumber(-0.008, 0.008),
			vy = -rng:NextNumber(0.01, 0.03),
			seed = rng:NextNumber(0, 6.28),
			base = rng:NextNumber(0.25, 0.75),
		})
	end

	gui.Parent = playerGui
	local scene = Stage.build(ORIGIN, 7)

	-- 画面のほかの物を隠す ------------------------------------------------------
	-- この画面は 3D が見えているので、先に作られるゲームの画面（ScreenGui）は出しておけない。地図へ切り替えるときに戻す
	local released = false -- 地図へ切り替えたか
	local hidden: { [ScreenGui]: boolean } = {}
	local function hideGuis()
		for _, g in playerGui:GetChildren() do
			if
				g:IsA("ScreenGui")
				and g.Name ~= gui.Name
				and g.Enabled
				and not (released and g.Name == "MapVignette")
			then
				hidden[g] = true
				g.Enabled = false
			end
		end
	end
	local coreHidden = false
	local function core(on: boolean): boolean
		return pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, on)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, on)
		end)
	end

	-- 光を差し替える ------------------------------------------------------------
	local original: { [string]: any } = {}
	local written: { [string]: any } = {}
	local effects: { [PostEffect]: boolean } = {}
	local ours: { [Instance]: boolean } = {}
	local cc: ColorCorrectionEffect =
		new("ColorCorrectionEffect", { Name = "LoadGrade", Contrast = 0.08, Saturation = -0.04, Parent = Lighting })
	local bloom: BloomEffect =
		new("BloomEffect", { Name = "LoadBloom", Intensity = 0.5, Size = 28, Threshold = 1.25, Parent = Lighting })
	local dof: DepthOfFieldEffect = new("DepthOfFieldEffect", {
		Name = "LoadDof",
		FarIntensity = 0.75,
		NearIntensity = 0.35,
		FocusDistance = 56,
		InFocusRadius = 22,
		Parent = Lighting,
	})
	ours[cc], ours[bloom], ours[dof] = true, true, true
	local function light()
		for k, v in LIGHT_SET do
			local now = (Lighting :: any)[k]
			if written[k] == nil or now ~= written[k] then
				original[k] = now; -- 初めての値か、あとから届いた（サーバーの）値
				(Lighting :: any)[k] = v
				written[k] = (Lighting :: any)[k]
			end
		end
		for _, e in Lighting:GetChildren() do
			if e:IsA("PostEffect") and not ours[e] and e.Enabled then
				effects[e] = true
				e.Enabled = false
			end
		end
	end

	-- 地図へ渡す（光の幕が満ちている間に、全部を元へ戻す）。quiet は写本を出さずに片付けるとき（合図を出さない）
	local cam0Fov = FOV_GAME
	local function release(quiet: boolean?)
		if released then
			return
		end
		released = true
		RunService:UnbindFromRenderStep("LoadingBook")
		for k, v in original do
			(Lighting :: any)[k] = v
		end
		for e in effects do
			e.Enabled = true
		end
		for e in ours do
			e:Destroy()
		end
		-- 地図の四辺の暗がりは、切り替えと同時に戻す（ほかの部品は街に着いてから）
		for g in hidden do
			if g.Name == "MapVignette" then
				g.Enabled = true
			end
		end
		local cam = Workspace.CurrentCamera
		if cam then
			cam.FieldOfView = cam0Fov
		end
		scene.folder:Destroy()
		for _, c in gui:GetChildren() do
			if c.Name == "Vignette" or c.Name == "Text" then
				c:Destroy()
			end
		end
		if not quiet then
			player:SetAttribute("LoadReveal", true)
		end
	end
	local landed = false
	local function land()
		landed = true
		catcher.Visible = false
		for g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
	end
	local finished = false
	local conn: RBXScriptConnection
	local function finish()
		if finished then
			return
		end
		finished = true
		conn:Disconnect()
		release()
		land()
		player:SetAttribute("LoadDone", true)
		if coreHidden then
			core(true)
		end
		gui:Destroy()
	end

	-- カメラ --------------------------------------------------------------------
	local pose = { cf = CFrame.new(0, 3030, 40), fov = FOV_STORY }
	local function look(from: Vector3, to: Vector3): CFrame
		return ORIGIN * CFrame.lookAt(from, to)
	end
	local function camera(t: number, open: number, s: number, o: number, skipK: number)
		local cam = Workspace.CurrentCamera
		if cam == nil then
			return
		end
		local vp = cam.ViewportSize
		local far = math.max(1, WIDE / math.max(0.6, vp.X / math.max(1, vp.Y)))
		-- 表紙：真上に近い所からゆっくり寄る
		local c0 = Vector3.new(10.8, 3.5, 0.4)
		local k0 = Plan.easeOut(t / 2.4)
		local p0 = c0 + Vector3.new(-2.5 + 2 * k0, 41 - 4 * k0, 21 - k0) * (1 + (far - 1) * 0.35)
		-- 物語：低い所へ下りて正面から。ゆっくり横へ流れ、少しずつ寄る
		local sway = math.sin(t * 0.16 - 0.5) * 0.11
		local c1 = Vector3.new(0, 4.4, -2)
		local d = (57 - 4 * s) * far
		local pitch = math.rad(17.5 - 3 * s)
		local p1 = c1
			+ Vector3.new(math.sin(sway) * math.cos(pitch), math.sin(pitch), math.cos(sway) * math.cos(pitch)) * d
		local m = Plan.easeInOut(open)
		local from, to = p0:Lerp(p1, m), c0:Lerp(c1, m)
		local fov = FOV_STORY
		-- 飛び込む：紙の町の上をかすめて、朝日の中へ。だんだん速く、画角も広げて吸い込まれるように
		if o >= Plan.DIVE_AT then
			local k = Plan.clamp01((o - Plan.DIVE_AT) / (Plan.CUT - Plan.DIVE_AT))
			local e = k ^ 1.7
			local sun = scene.sun()
			local mid = Vector3.new(-1.5, 9.5, 17)
			from = from:Lerp(mid, e):Lerp(mid:Lerp(sun + Vector3.new(1.2, 0.2, 7), e), e)
			to = to:Lerp(sun, Plan.smooth(0, 0.7, k))
			fov = FOV_STORY + (FOV_GAME - FOV_STORY) * e
		end
		-- 押した：今の所から、本の世界へ吸い込まれる
		if skipK > 0 then
			from = from:Lerp(to, 0.45 * skipK)
			fov += (FOV_GAME - fov) * skipK
		end
		-- マウスに合わせて、ほんの少し覗き込む
		if UserInputService.MouseEnabled then
			local mp = UserInputService:GetMouseLocation()
			local mx = math.clamp(mp.X / math.max(1, vp.X) - 0.5, -0.5, 0.5)
			local my = math.clamp(mp.Y / math.max(1, vp.Y) - 0.5, -0.5, 0.5)
			from += Vector3.new(mx * 2.4, -my * 1.4, 0) * m
		end
		pose.cf, pose.fov = look(from, to), fov
		dof.FocusDistance = (from - to).Magnitude
	end

	-- 進める --------------------------------------------------------------------
	local book: Book
	local running = false -- 物語を始めたか（それまでは裏で最初の姿を描き続ける）
	local started: number? = nil
	local shown, s = 0, 0
	local closedAt: number? = nil
	local readyAt: number? = nil
	local reduced = false
	local burst = false
	local landedAt: number? = nil

	local skipAt: number? = nil -- 本の途中で押したとき
	local wipeAt: number? = nil -- 地図の上を飛ぶ途中で押したとき
	local wiped = false

	-- 近道（1回だけ）。読み込みが終わる前に押しても何もしない
	local function skip()
		local now = os.clock()
		if readyAt == nil or reduced or landed or skipAt or wipeAt or player:GetAttribute("LoadSkip") then
			return
		end
		if not released then
			player:SetAttribute("LoadSkip", true) -- 地図に出たら、街のすぐ手前から始める（Main）
			if closedAt == nil or now - closedAt < Plan.CUT - Plan.SKIP_IN then
				skipAt = now
			end
		elseif closedAt and now - closedAt - Plan.CUT < Plan.WIPE_UNTIL then
			wipeAt = now
		else
			player:SetAttribute("LoadSkip", true) -- もう街の近く：カメラがそのまま早送りする
		end
	end
	catcher.Activated:Connect(skip)
	local padConn = UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.ButtonA then
			skip()
		end
	end)
	gui.Destroying:Connect(function()
		padConn:Disconnect()
	end)

	-- 裏で描いておく：始まりの姿のまま、カメラと光を合わせて描き続け、落ち着いたかを数える
	local function warm(dt: number)
		hideGuis()
		light()
		if not coreHidden then
			coreHidden = core(false)
		end
		scene.update({ t = 0, open = 0, sinceOpen = 0, s = 0, o = -1, lit = true })
		camera(0, 0, 0, -1, 0)
		book.drawn += dt
		book.smooth = if dt <= LoadingPlan.WARM_FRAME then book.smooth + 1 else 0
	end

	local function step(dt: number)
		local now = os.clock()
		local begin = started or now
		started = begin
		local t = now - begin
		local o = if closedAt then now - closedAt else -1
		local skipK = if skipAt and not released then Plan.skip(now - skipAt) else 0

		if not landed then
			hideGuis()
		end
		if not released then
			light()
			if not coreHidden then
				coreHidden = core(false)
			end
		end

		-- 本当の進み具合（羅針盤と同じ合図・同じ寄せ方）
		-- 確かめる用：Workspace の属性 LoadingHold が "book" の間は、終わらせずに止めておく（true は羅針盤で止まる）
		local hold = Workspace:GetAttribute("LoadingHold") == "book"
		if readyAt == nil and ((player:GetAttribute("LoadReady") == true and not hold) or t > SAFETY) then
			readyAt = now
			reduced = player:GetAttribute("LoadLessMotion") == true
		end
		if readyAt then
			shown = LoadingPlan.fill(shown, dt)
		else
			local p = player:GetAttribute("LoadProgress")
			local target, ceil = 0, LoadingPlan.BOOT
			if typeof(p) == "number" then
				target, ceil = p, 1
			elseif game:IsLoaded() then
				target, ceil = LoadingPlan.BOOT, LoadingPlan.CLIENT
			end
			shown = math.min(0.96, LoadingPlan.approach(shown, target, ceil, dt)) -- 結び目は、本当に終わるまで閉じない
		end
		local sinceOpen = math.max(0, t - Plan.COVER)
		local open = Plan.clamp01(sinceOpen / Plan.OPEN)
		if open >= 1 then
			s = Plan.story(s, shown, dt)
		end
		if closedAt == nil and skipAt == nil and readyAt and s >= 1 then
			closedAt = now
			o = 0
		end

		-- 点滅を減らす設定：飛び込まず、暗くして切り替え、明るくする
		if reduced and readyAt then
			local r = now - (readyAt :: number)
			if not released then
				scene.update({ t = t, open = open, sinceOpen = sinceOpen, s = s, o = -1, lit = true })
				camera(t, open, s, -1, 0)
				dark.BackgroundTransparency = 1 - Plan.clamp01(r / 0.5)
				if r >= 0.6 then
					release()
				end
			else
				dark.BackgroundTransparency = Plan.clamp01((r - 0.75) / 0.5)
				if r >= 1.3 then
					finish()
				end
			end
			return
		end

		if not released then
			scene.update({ t = t, open = open, sinceOpen = sinceOpen, s = s, o = o, lit = true })
			camera(t, open, s, o, skipK)
			dark.BackgroundTransparency = 1 -- 始まりの暗がりは、裏で描いている間だけ（羅針盤の窓が幕の代わり）
			local a = Plan.smooth(0.55, 1, open) * (if o >= 0 then 1 - Plan.clamp01(o / 0.4) else 1) * (1 - skipK)
			title.TextTransparency = 1 - a
			titleStroke.Transparency = 1 - 0.8 * a
			titleGrad.Offset = Vector2.new(((t * 0.4) % 2.6) - 1.3, 0)
			-- 読み終わったら「押せる」と知らせる語に、いったん消してから入れ替える（少し明るく、金に）
			local swap, base = 1, 0.6
			if readyAt then
				local r = now - readyAt
				swap = if r < SWAP then 1 - r / SWAP else Plan.clamp01(r / SWAP - 1)
				if r >= SWAP then
					base = 0.75
					if loading.Text ~= START then
						loading.Text = START
						loading.TextColor3 = GOLD
						loading.Size = UDim2.fromScale(1, 0.38) -- 押す合図なので一回り大きく
						loadingMax.MaxTextSize = 32
					end
				end
			end
			loading.TextTransparency = 1 - a * swap * (base + 0.25 * math.sin(t * 2.6))
		end

		-- 金の粉：ふだんは漂い、飛び込むと画面の外へ流れ、地図に出たらゆっくり舞い落ちる
		if (o >= Plan.DIVE_AT or skipAt) and not burst then
			burst = true
			for _, f in flecks do
				local dx, dy = f.x - 0.42, f.y - 0.55
				local len = math.max(0.08, math.sqrt(dx * dx + dy * dy))
				local v = rng:NextNumber(0.25, 0.7)
				f.vx, f.vy = dx / len * v, dy / len * v
			end
		end
		for _, f in flecks do
			if released then
				f.vx *= math.exp(-dt * 5)
				f.vy = f.vy * math.exp(-dt * 5) + 0.05 * dt
			elseif burst then
				f.vx *= math.exp(dt * 1.4)
				f.vy *= math.exp(dt * 1.4)
			end
			f.x += f.vx * dt
			f.y += f.vy * dt
			if f.x < -0.04 or f.x > 1.04 or f.y < -0.04 or f.y > 1.04 then
				if burst and not released then
					-- 流れ去った粉は、真ん中の近くからまた出す
					f.x, f.y = 0.42 + rng:NextNumber(-0.12, 0.12), 0.55 + rng:NextNumber(-0.12, 0.12)
				elseif not released then
					f.x, f.y = rng:NextNumber(), 1.03
				end
			end
			f.frame.Position = UDim2.fromScale(f.x + math.sin(t * 0.7 + f.seed) * 0.006, f.y)
			local a = f.base * (0.45 + 0.55 * math.sin(t * 1.9 + f.seed)) * Plan.clamp01((t - 0.6) / 1)
			if burst then
				a = f.base
			end
			if released then
				a *= 1 - Plan.clamp01((o - Plan.CUT) / 2.4)
			end
			f.frame.BackgroundTransparency = 1 - math.max(0, a)
		end

		-- 本の途中で押した：光が満ちたら、切り替えの時まで飛ばす
		if skipAt and not released and now - skipAt >= Plan.SKIP_IN then
			closedAt = now - Plan.CUT
			o = Plan.CUT
		end
		-- 地図の上を飛ぶ途中で押した：光が満ちたら、カメラを街のすぐ手前へ移す（Main が合図を見て動かす）
		if wipeAt and not wiped and now - wipeAt >= Plan.WIPE_IN then
			wiped = true
			player:SetAttribute("LoadSkip", true)
		end
		if o >= 0 or skipK > 0 then
			local a = math.max(if o >= 0 then Plan.glow(o) else 0, skipK)
			if wipeAt then
				a = math.max(a, Plan.wipe(now - wipeAt))
			end
			glow.BackgroundTransparency = 1 - a
			if not released then
				-- 幕の前に、画面そのものを光であふれさせる
				local k = math.max(Plan.clamp01((o - Plan.CUT + 0.6) / 0.6), skipK)
				bloom.Intensity = 0.5 + 1.1 * k
				bloom.Threshold = 1.25 - 0.6 * k
				cc.Brightness = 0.2 * k * k
			end
			if o >= Plan.CUT and not released then
				glow.BackgroundTransparency = 0
				release()
			end
			-- 街に着いたら、帯を引いて部品を見せる
			if released and not landed then
				bar(1)
				if player:GetAttribute("LoadLanded") == true or o >= Plan.CUT + Plan.LAND_MAX then
					land()
					landedAt = now
				end
			elseif landedAt then
				local k = (now - landedAt) / Plan.BARS
				bar(1 - Plan.easeInOut(k))
				if k >= 1 then
					finish()
				end
			end
		end
	end

	-- 出さずに片付ける
	local function drop()
		if finished or running then
			return
		end
		finished = true
		conn:Disconnect()
		release(true)
		land()
		if coreHidden then
			core(true)
		end
		gui:Destroy()
	end
	book = {
		drawn = 0,
		smooth = 0,
		failed = false,
		start = function()
			running = true
		end,
		drop = drop,
	}
	warm(0)
	conn = RunService.PreRender:Connect(function(dt: number)
		local ok, err = pcall(if running then step else warm, dt)
		if not ok and not running then
			warn("[Loading] 写本を裏で描けない: " .. tostring(err))
			book.failed = true
			drop()
		elseif not ok then
			-- 途中で壊れても、画面に閉じ込めない
			warn("[Loading] 写本が止まった: " .. tostring(err))
			finish()
		end
	end)
	-- 地図のカメラ（GuildMapCamera）より後に上書きする
	RunService:BindToRenderStep("LoadingBook", Enum.RenderPriority.Last.Value, function()
		local cam = Workspace.CurrentCamera
		if cam and not released then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = pose.cf
			cam.FieldOfView = pose.fov
		end
	end)
	return book
end
