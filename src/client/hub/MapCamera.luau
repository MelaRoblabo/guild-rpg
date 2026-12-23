--!strict
-- 3D マップのカメラ（D-270 ④⑤）。
--   右ドラッグ＝注目点の周りを回る、左ドラッグ＝地図の上を滑らせる、ホイール＝寄る。地図の外へは出ない。
--   タッチは Roblox の標準に合わせる：左半分＝その場に出るスティックで動く、右半分のドラッグ＝回る、ピンチ＝寄る（D-477）。
--   右ドラッグで向きを変えるのは Shift+P のフリーカメラに合わせた（D-270 ④）。
--   MapCamera.focus(pos) でその物へ移り、移ったあとは俯瞰でゆっくり旋回する。自分で動かしたら旋回をやめる。
--   タップ（動かさずに離した）は onTap に画面の位置を渡す（3D の物を選ぶのは World3D）。
--   キーボード（PC。Shift+P のフリーカメラと同じ感じ）：W・A・S・D＝地図の上を前後左右に動く、E・Q＝上げる・下げる、
--   Shift を押している間は速く。マップを見ているとき（keysAllowed が true）だけ効く（Q・E はほかの画面ではタブ：D-139）。
--   ゲームパッド（D-273）：左スティック＝地図の上を動く、右スティック＝回る、R2・L2＝寄る・離れる（倒した量・押し込んだ量で速さ）。
--   左スティックはマップが一番上のとき（mapOnTop）だけ。面を開いているときは面の操作に使うので、右スティックと R2・L2 だけ効く。
--   画面の部品の上で始まった入力（gameProcessed）はカメラに使わない。

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FlightPlan = require("./FlightPlan")

local MapCamera = {}

-- 画面の動きの値（ゲームの数値ではない）
local PITCH_MIN, PITCH_MAX = math.rad(22), math.rad(85)
local DIST_MIN, DIST_MAX = 18, 140
-- カメラは机の上から出さない（引いたり回したりしても机の下・床が見えないように）。机の天板の縁からこの分だけ内側、
-- 天板からこの高さまで
local ROOM_MARGIN = 8
local CAM_MAX_HEIGHT = 115
local FOCUS_DIST = 26 -- 物へ寄ったときの距離
local FOCUS_PITCH = math.rad(50)
local FOCUS_TIME = 0.8 -- 物へ移る秒
local RUSH = 2.2 -- 着く前に押したときの早送りの倍率（なめらかに上げる）
local ORBIT_SPEED = 0.04 -- 旋回の速さ（ラジアン／秒）
local ORBIT_RAMP = 1.2 -- 止まっていた旋回が、この秒で元の速さまで上がる
local ROTATE_SPEED = 0.006
local KEY_PAN = 0.6 -- W・A・S・D で1秒に動く量（今の距離に対する割合）
local KEY_ZOOM = 1.6 -- E・Q で1秒に変わる距離の倍率
local KEY_FAST = 2.5 -- Shift を押している間の速さの倍率
local PAD_DEAD = 0.18 -- スティックの遊び（これより小さい傾きは無視）
local PAD_ROTATE = 1.6 -- 右スティックを倒しきったときの回る速さ（ラジアン／秒）
local PAD_ZOOM = 1.5 -- R2・L2 を押しきったときの寄る速さ（E・Q に対する倍率）
local TAP_MOVE = 10 -- これより動いたらタップではない（画素）
local TAP_TIME = 0.45
-- 読み込み画面の窓が開くときの入り（D-431 → D-464 部屋から入る → D-465 地図の近くから）：
--   地図の上の低い所から、日の差す窓（西）の方を見て、回りながら今の俯瞰へ上がる。
--   遠くからだと机が宙に浮いて見えるので、机の縁が映らない近さから始める
local INTRO_TIME = 4.5
local INTRO_DIST = 70 -- 地図（半分の幅 105）の内側から
local INTRO_PITCH = math.rad(12) -- 地図の面すれすれから
local INTRO_YAW = math.rad(90) -- 東から西（窓）を向く
-- 入る物へ飛び込む（ギルドを開く前：D-432）：低く・近くへ、だんだん速く寄る。DIVE_OPEN で画面を開く（寄りきる少し前）
local DIVE_TIME = 0.9
local DIVE_DIST = 8
local DIVE_PITCH = math.rad(34)
local DIVE_OPEN = 0.72 -- 寄りきるまでの割合（この時に画面を切り替える）

local focus = Vector3.zero
local yaw, pitch, dist = math.rad(200), math.rad(58), 130
local bounds = { minX = -90, maxX = 90, minZ = -90, maxZ = 90, y = 5 }
-- カメラが動ける範囲（机の天板の上）。setBounds で Workspace.Table のいちばん大きい部品から取る
local camBox = { minX = -120, maxX = 120, minZ = -120, maxZ = 120, maxY = 120 }
local orbiting = false
local orbitVel = 0 -- 今の旋回の速さ。物へ移る間・面を開いた間も止めない（自分で動かしたときだけ 0 に）
type Pose = { f: Vector3, d: number, p: number, y: number? }
local tween: { t: number, from: Pose, to: Pose, time: number?, intro: boolean?, dive: boolean? }? = nil
local flight: { t: number, at: Vector3, keys: { FlightPlan.Key }, rate: number, rush: boolean }? = nil -- 街へ近づく入り（写本）
local enabled = false
local follow: (() -> Vector3?)? = nil -- 寄った物が動くとき（馬車）、その位置を毎フレーム返す

MapCamera.onTap = nil :: ((Vector2) -> ())?
MapCamera.keysAllowed = nil :: (() -> boolean)? -- キーボードで動かしてよいか（面を開いていないときなど）
MapCamera.mapOnTop = nil :: (() -> boolean)? -- マップが一番上か（ゲームパッドの左スティック・照準・A：D-273 ⑥）

-- 最後に触ったのがゲームパッドか（照準を出すかどうか：D-273 ④）
local padMode = false
local function isPad(t: Enum.UserInputType): boolean
	return t.Name:sub(1, 7) == "Gamepad"
end
UserInputService.LastInputTypeChanged:Connect(function(t)
	if isPad(t) then
		padMode = true
	elseif t ~= Enum.UserInputType.Focus and t ~= Enum.UserInputType.None then
		padMode = false
	end
end)
padMode = isPad(UserInputService:GetLastInputType())

function MapCamera.padMode(): boolean
	return padMode
end

-- マップが一番上で、画面の部品がゲームパッドで選ばれていないとき（左スティック・照準・A をマップに使う）
function MapCamera.mapAimAllowed(): boolean
	local top = MapCamera.mapOnTop == nil or (MapCamera.mapOnTop :: () -> boolean)()
	return enabled and top and GuiService.SelectedObject == nil
end

local function clampFocus(p: Vector3): Vector3
	return Vector3.new(math.clamp(p.X, bounds.minX, bounds.maxX), bounds.y, math.clamp(p.Z, bounds.minZ, bounds.maxZ))
end

local function stopAuto()
	orbiting = false
	tween = nil
	flight = nil
	follow = nil
	orbitVel = 0
end

-- 地図の範囲（MAP の Part）を渡す
function MapCamera.setBounds(mapPart: BasePart)
	local half = mapPart.Size / 2
	local c = mapPart.Position
	bounds = {
		minX = c.X - half.X + 4,
		maxX = c.X + half.X - 4,
		minZ = c.Z - half.Z + 4,
		maxZ = c.Z + half.Z - 4,
		y = c.Y + half.Y,
	}
	focus = Vector3.new(c.X, bounds.y, c.Z)
	-- 机（Studio に置いた Workspace.Table）の天板。なければ地図の外 30 まで
	local top: BasePart? = nil
	local tbl = Workspace:FindFirstChild("Table")
	if tbl then
		for _, d in tbl:GetDescendants() do
			if
				d:IsA("BasePart")
				and (top == nil or d.Size.X * d.Size.Z > (top :: BasePart).Size.X * (top :: BasePart).Size.Z)
			then
				top = d
			end
		end
	end
	if top then
		local th = top.Size / 2
		local tc = top.Position
		camBox = {
			minX = tc.X - th.X + ROOM_MARGIN,
			maxX = tc.X + th.X - ROOM_MARGIN,
			minZ = tc.Z - th.Z + ROOM_MARGIN,
			maxZ = tc.Z + th.Z - ROOM_MARGIN,
			maxY = bounds.y + CAM_MAX_HEIGHT,
		}
	else
		camBox = {
			minX = bounds.minX - 26,
			maxX = bounds.maxX + 26,
			minZ = bounds.minZ - 26,
			maxZ = bounds.maxZ + 26,
			maxY = bounds.y + CAM_MAX_HEIGHT,
		}
	end
end

-- カメラの位置を机の上の範囲に収める（向きは注目点を見たまま）
local function clampCam(p: Vector3): Vector3
	return Vector3.new(
		math.clamp(p.X, camBox.minX, camBox.maxX),
		math.min(p.Y, camBox.maxY),
		math.clamp(p.Z, camBox.minZ, camBox.maxZ)
	)
end

-- その物へ移って旋回する。getPos を渡すと、移ったあともその位置を追う（動く馬車）。
-- 移る間も旋回は続ける（画面を切り替えたり寄せる物を変えたりしても、回る動きが一瞬止まらないように）
-- toDist を渡すと、寄ったときの距離を変える（小さな生き物に近く寄る：管理者の道具）
function MapCamera.focus(pos: Vector3, getPos: (() -> Vector3?)?, toDist: number?)
	flight = nil
	tween = {
		t = 0,
		from = { f = focus, d = dist, p = pitch },
		to = { f = clampFocus(pos), d = toDist or FOCUS_DIST, p = FOCUS_PITCH },
	}
	follow = getPos
end

-- 物へ飛び込む（ギルドを開く前：D-432）。だんだん速く低く寄る。戻り値は画面を切り替えるまでの秒
-- （途中で触ってカメラが止まっても、呼んだ側はこの秒で開く）
function MapCamera.dive(pos: Vector3): number
	flight = nil
	tween = {
		t = 0,
		from = { f = focus, d = dist, p = pitch },
		to = { f = clampFocus(pos), d = DIVE_DIST, p = DIVE_PITCH },
		time = DIVE_TIME,
		dive = true,
	}
	follow = nil
	return DIVE_TIME * DIVE_OPEN
end

-- 読み込み画面の窓が開くときの入り（D-431）：高い真上から回りながら、今の俯瞰（注目点・距離・角度）へ降りる
function MapCamera.intro()
	-- 始めの向きは、今の向きにいちばん近い回り方になるよう 360° ずらす
	local y0 = INTRO_YAW
	while yaw - y0 > math.pi do
		y0 += 2 * math.pi
	end
	while y0 - yaw > math.pi do
		y0 -= 2 * math.pi
	end
	tween = {
		t = 0,
		from = { f = focus, d = INTRO_DIST, p = INTRO_PITCH, y = y0 },
		to = { f = focus, d = dist, p = pitch, y = yaw },
		time = INTRO_TIME,
		intro = true,
	}
	follow = nil
end

-- 読み込み画面「写本」のあとの入り：地図の上を低く飛び、ダンジョンの間を抜けて、街（at）を回り込みながら着く（FlightPlan）。
-- 着いた所は focus(at) と同じ構図で、そのまま旋回を続ける
-- near なら街のすぐ手前から短く寄る（読み込みのあとに押したときの近道）
function MapCamera.fly(at: Vector3, near: boolean?)
	stopAuto()
	local plan = if near then FlightPlan.nearKeys else FlightPlan.keys
	flight = { t = 0, at = at, keys = plan(FOCUS_DIST, math.deg(FOCUS_PITCH)), rate = 1, rush = false }
end

-- 飛んでいる途中で押した：まだ遠ければ街のすぐ手前へ移る（画面は光で包まれている）。もう近ければ、そのまま早送り
function MapCamera.skipFlight()
	local fl = flight
	if fl == nil then
		return
	end
	if fl.keys[#fl.keys].t - fl.t > FlightPlan.NEAR_TIME then
		MapCamera.fly(fl.at, true)
	else
		fl.rush = true
	end
end

-- 入りの動きの途中か（ログインのまとめは、入りが終わってから出す）
function MapCamera.introPlaying(): boolean
	if flight then
		return true
	end
	local tw = tween
	return tw ~= nil and tw.intro == true
end

-- 今の注目点とカメラまでの距離（被写界深度のピント合わせに使う）
function MapCamera.state(): (Vector3, number)
	return focus, dist
end

function MapCamera.enable()
	enabled = true
end

-- 開封演出（D-321）がカメラを使う間は止める。止めている間はカメラに触らず、入力も受けない
local suspended = false
function MapCamera.suspend(on: boolean)
	suspended = on
end
function MapCamera.isSuspended(): boolean
	return suspended
end

-- 地図の上を滑らせる（画面の動きを地面の向きに直す）
local function pan(delta: Vector2)
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local k = dist * 0.0028
	focus = clampFocus(focus - right * delta.X * k + forward * delta.Y * k)
end

local function rotate(delta: Vector2)
	yaw -= delta.X * ROTATE_SPEED
	pitch = math.clamp(pitch + delta.Y * ROTATE_SPEED * 0.8, PITCH_MIN, PITCH_MAX)
end

local function zoom(factor: number)
	dist = math.clamp(dist * factor, DIST_MIN, DIST_MAX)
end

-- マウス
local mouseMode: string? = nil
local downAt: Vector2? = nil
local downTime = 0
local moved = 0
local lastPos: Vector2? = nil

-- ドラッグの間はマウスをその場に固定する（Roblox のカメラの右ドラッグと同じ）。
-- 固定しないと動いた量（Delta）が 0 のまま届くことがあり、ドラッグしてもカメラが動かなかった
local function endDrag()
	mouseMode = nil
	downAt = nil
	lastPos = nil
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

UserInputService.InputBegan:Connect(function(input, gp)
	if not enabled or suspended or gp then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 then
		mouseMode = if t == Enum.UserInputType.MouseButton2 then "rotate" else "pan"
		downAt = Vector2.new(input.Position.X, input.Position.Y)
		downTime = os.clock()
		moved = 0
		lastPos = downAt
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	end
end)

UserInputService.InputChanged:Connect(function(input, gp)
	if not enabled or suspended then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseWheel and not gp then
		stopAuto()
		zoom(if input.Position.Z > 0 then 0.88 else 1.14)
	elseif t == Enum.UserInputType.MouseMovement and mouseMode then
		local d = Vector2.new(input.Delta.X, input.Delta.Y)
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		if d.Magnitude == 0 and lastPos then
			d = pos - lastPos -- 固定できなかったときは位置の差で動かす
		end
		lastPos = pos
		moved += d.Magnitude
		if moved > TAP_MOVE then
			stopAuto()
			if mouseMode == "rotate" then
				rotate(d)
			else
				pan(d)
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local t = input.UserInputType
	if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2) and mouseMode then
		local wasTap = t == Enum.UserInputType.MouseButton1 and moved <= TAP_MOVE and os.clock() - downTime <= TAP_TIME
		local at = downAt
		endDrag()
		if wasTap and at and MapCamera.onTap then
			MapCamera.onTap(at)
		end
	end
end)

-- ウィンドウの外でボタンを離したとき
UserInputService.WindowFocusReleased:Connect(function()
	if mouseMode then
		endDrag()
	end
end)

-- タッチ（Roblox の標準のカメラに合わせる：D-477）
--   画面の左半分で始めた指＝その場に出るスティック（ダイナミックサムスティック）で地図の上を動く。倒した量で速さ。
--   右半分で始めた指＝ドラッグで回る。2本指＝ピンチで寄る・離れる（滑らせない）。
--   動かさずに離した指はタップ（左右どちらでも onTap）。スティックは指が少し動いてから出す（タップで一瞬出ないように）
type TouchRec = { pos: Vector2, start: Vector2, time: number, moved: number, role: string }
local touches: { [InputObject]: TouchRec } = {}
local lastPinch: number? = nil
local pinching = false
local STICK_RADIUS = 70 -- スティックを倒しきる距離（画素。画面の動きの値）
local stickInput: InputObject? = nil
local stickVec = Vector2.zero -- 今の倒し具合（-1〜1。上が負）
local stickGui: ScreenGui? = nil

local function round(f: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
end

local function stickParts(): (Frame, Frame)
	local g = stickGui
	if g == nil or g.Parent == nil then
		local player = game:GetService("Players").LocalPlayer
		local ng = Instance.new("ScreenGui")
		ng.AutoLocalize = false
		ng.Name = "MapThumbstick"
		ng.IgnoreGuiInset = true
		ng.ScreenInsets = Enum.ScreenInsets.None
		ng.ResetOnSpawn = false
		ng.DisplayOrder = 5
		local ring = Instance.new("Frame")
		ring.Name = "Ring"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2)
		ring.BackgroundColor3 = Color3.new(0, 0, 0)
		ring.BackgroundTransparency = 0.6
		ring.Visible = false
		round(ring)
		local rs = Instance.new("UIStroke")
		rs.Color = Color3.new(1, 1, 1)
		rs.Transparency = 0.5
		rs.Thickness = 3
		rs.Parent = ring
		ring.Parent = ng
		local knob = Instance.new("Frame")
		knob.Name = "Knob"
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Size = UDim2.fromOffset(60, 60)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.BackgroundTransparency = 0.35
		knob.Visible = false
		round(knob)
		knob.Parent = ng
		ng.Parent = player:WaitForChild("PlayerGui")
		stickGui = ng
		g = ng
	end
	local gg = g :: ScreenGui
	return gg:FindFirstChild("Ring") :: Frame, gg:FindFirstChild("Knob") :: Frame
end

-- 画面の点（InputObject.Position は上の帯の下から数える）を、帯を含めた画面の点に直す
local function screenPoint(p: Vector2): Vector2
	local inset = GuiService:GetGuiInset()
	return p + inset
end

local function hideStick()
	stickInput = nil
	stickVec = Vector2.zero
	if stickGui and stickGui.Parent then
		local ring, knob = stickParts()
		ring.Visible = false
		knob.Visible = false
	end
end

local function touchCount(): number
	local n = 0
	for _ in touches do
		n += 1
	end
	return n
end

local function twoTouches(): (Vector2?, Vector2?)
	local a, b = nil, nil
	for _, r in touches do
		if a == nil then
			a = r.pos
		elseif b == nil then
			b = r.pos
		end
	end
	return a, b
end

UserInputService.TouchStarted:Connect(function(input, gp)
	if not enabled or gp then
		return
	end
	local p = Vector2.new(input.Position.X, input.Position.Y)
	local cam = Workspace.CurrentCamera
	local half = if cam then cam.ViewportSize.X / 2 else math.huge
	touches[input] = {
		pos = p,
		start = p,
		time = os.clock(),
		moved = 0,
		role = if screenPoint(p).X < half then "move" else "look",
	}
	if touchCount() >= 2 then
		-- 2本目が来たらピンチだけにする（スティック・回すは止める）
		pinching = true
		lastPinch = nil
		hideStick()
	end
end)

UserInputService.TouchMoved:Connect(function(input)
	local r = touches[input]
	if r == nil then
		return
	end
	local p = Vector2.new(input.Position.X, input.Position.Y)
	local d = p - r.pos
	r.pos = p
	r.moved += d.Magnitude
	if pinching then
		local a, b = twoTouches()
		if a and b then
			stopAuto()
			local gap = (a - b).Magnitude
			if lastPinch and gap > 0 then
				zoom(lastPinch / gap)
			end
			lastPinch = gap
		end
		return
	end
	if r.moved <= TAP_MOVE or suspended then
		return
	end
	stopAuto()
	if r.role == "look" then
		rotate(d)
	else
		-- スティック：指を置いた所を中心に、倒した量で動く
		local off = p - r.start
		local m = off.Magnitude
		stickVec = if m > 0 then off.Unit * math.min(1, m / STICK_RADIUS) else Vector2.zero
		stickInput = input
		local ring, knob = stickParts()
		local c = screenPoint(r.start)
		ring.Position = UDim2.fromOffset(c.X, c.Y)
		local k = c + stickVec * STICK_RADIUS
		knob.Position = UDim2.fromOffset(k.X, k.Y)
		ring.Visible = true
		knob.Visible = true
	end
end)

UserInputService.TouchEnded:Connect(function(input)
	local r = touches[input]
	if r == nil then
		return
	end
	touches[input] = nil
	if stickInput == input then
		hideStick()
	end
	local n = touchCount()
	if n < 2 then
		lastPinch = nil
	end
	if n == 0 then
		local wasPinch = pinching
		pinching = false
		if not wasPinch and r.moved <= TAP_MOVE and os.clock() - r.time <= TAP_TIME and MapCamera.onTap then
			MapCamera.onTap(r.start)
		end
	end
end)

local function ease(x: number): number
	return 1 - (1 - x) ^ 3
end

-- 入り（D-431）：ゆっくり動き出して、速く降り、ゆっくり止まる
local function easeIntro(x: number): number
	return if x < 0.5 then 4 * x * x * x else 1 - (-2 * x + 2) ^ 3 / 2
end

RunService:BindToRenderStep("GuildMapCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not enabled or suspended then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local fl = flight
	if fl then
		if fl.rush then
			fl.rate = math.min(RUSH, fl.rate + dt * 4)
		end
		fl.t += dt * fl.rate
		local v = FlightPlan.at(fl.keys, fl.t, math.deg(ORBIT_SPEED))
		focus = clampFocus(fl.at + Vector3.new(v.x, 0, v.z))
		dist, pitch, yaw = v.d, math.rad(v.pitch), math.rad(v.yaw)
		if fl.t >= fl.keys[#fl.keys].t then
			flight = nil
			orbiting = true
			orbitVel = ORBIT_SPEED
		end
	end
	local tw = tween
	-- 動く物を追うときは、行き先をその物の今の位置にする
	local target = if follow then follow() else nil
	-- 旋回：物へ移っている間も回り続ける。止まっていたとき（自分で動かした後）はなめらかに速さを上げる
	if fl == nil and ((tw and not tw.intro) or orbiting) then
		orbitVel = math.min(ORBIT_SPEED, orbitVel + ORBIT_SPEED * dt / ORBIT_RAMP)
		yaw += dt * orbitVel
	end
	if tw then
		tw.t += dt
		if target then
			tw.to.f = clampFocus(target)
		end
		local x = math.clamp(tw.t / (tw.time or FOCUS_TIME), 0, 1)
		local a = if tw.intro then easeIntro(x) elseif tw.dive then x * x * x else ease(x)
		focus = tw.from.f:Lerp(tw.to.f, a)
		dist = tw.from.d + (tw.to.d - tw.from.d) * a
		pitch = tw.from.p + (tw.to.p - tw.from.p) * a
		local y0, y1 = tw.from.y, tw.to.y
		if y0 and y1 then
			yaw = y0 + (y1 - y0) * ease(x)
		end
		if x >= 1 then
			tween = nil
			orbiting = not tw.intro -- 入りのあとは、入る前と同じく止まったまま
		end
	elseif orbiting then
		if target then
			focus = clampFocus(target)
		elseif follow then
			follow = nil -- 追っていた物がなくなった（ギルド・ダンジョンに入った）
		end
	end
	-- タッチのスティック（画面の左半分：上に倒すと前へ）。速さはゲームパッドの左スティックと同じ
	if stickVec ~= Vector2.zero then
		local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
		local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		local step = dist * KEY_PAN * dt
		focus = clampFocus(focus - forward * stickVec.Y * step + right * stickVec.X * step)
	end
	-- キーボード（W・A・S・D・E・Q、Shift で速く）
	local allowed = MapCamera.keysAllowed == nil or (MapCamera.keysAllowed :: () -> boolean)()
	if allowed and UserInputService:GetFocusedTextBox() == nil then
		local function down(k: Enum.KeyCode): number
			return if UserInputService:IsKeyDown(k) then 1 else 0
		end
		local fwd = down(Enum.KeyCode.W) - down(Enum.KeyCode.S)
		local side = down(Enum.KeyCode.D) - down(Enum.KeyCode.A)
		local up = down(Enum.KeyCode.E) - down(Enum.KeyCode.Q)
		if fwd ~= 0 or side ~= 0 or up ~= 0 then
			stopAuto()
			local fast = if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
					or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
				then KEY_FAST
				else 1
			local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
			local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
			local step = dist * KEY_PAN * fast * dt
			focus = clampFocus(focus + forward * fwd * step + right * side * step)
			if up ~= 0 then
				zoom(KEY_ZOOM ^ (up * fast * dt))
			end
		end
	end
	-- ゲームパッド（D-273）
	if allowed and UserInputService.GamepadEnabled then
		local ls, rs, r2, l2 = Vector2.zero, Vector2.zero, 0, 0
		for _, io in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			local k = io.KeyCode
			if k == Enum.KeyCode.Thumbstick1 then
				ls = Vector2.new(io.Position.X, io.Position.Y)
			elseif k == Enum.KeyCode.Thumbstick2 then
				rs = Vector2.new(io.Position.X, io.Position.Y)
			elseif k == Enum.KeyCode.ButtonR2 then
				r2 = io.Position.Z
			elseif k == Enum.KeyCode.ButtonL2 then
				l2 = io.Position.Z
			end
		end
		local function dead(v: Vector2): Vector2
			local m = v.Magnitude
			if m < PAD_DEAD then
				return Vector2.zero
			end
			return v.Unit * math.min(1, (m - PAD_DEAD) / (1 - PAD_DEAD))
		end
		ls = if MapCamera.mapAimAllowed() then dead(ls) else Vector2.zero
		rs = dead(rs)
		local zin = (if r2 > PAD_DEAD then r2 else 0) - (if l2 > PAD_DEAD then l2 else 0)
		if ls ~= Vector2.zero or rs ~= Vector2.zero or zin ~= 0 then
			stopAuto()
			local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
			local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
			local step = dist * KEY_PAN * dt
			focus = clampFocus(focus + forward * ls.Y * step + right * ls.X * step)
			yaw -= rs.X * PAD_ROTATE * dt
			pitch = math.clamp(pitch - rs.Y * PAD_ROTATE * 0.6 * dt, PITCH_MIN, PITCH_MAX)
			if zin ~= 0 then
				zoom(KEY_ZOOM ^ (-zin * PAD_ZOOM * dt))
			end
		end
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local offset = Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), math.cos(pitch) * math.cos(yaw)) * dist
	cam.CFrame = CFrame.lookAt(clampCam(focus + offset), focus)
end)

return MapCamera
