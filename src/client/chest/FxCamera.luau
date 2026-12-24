--!strict
-- 開封演出のカメラ（D-321）：ショット（寄る・回り込む・一気に寄る…）と画面揺れ。
--   - begin で地図のカメラ（MapCamera）を止めて受け取り、finish で元の位置・画角に戻して返す。
--   - 画面揺れは「揺れの強さ（trauma）」を足すと、ノイズで揺れて自然に収まる。強さの2乗で揺れる（小さい揺れは控えめ）。
--   - 演出の間は、地図の頭上の札（レイドボス・商人・ギルドなど）を隠す。札は何より手前に描かれるので、演出に映り込む。
--   - 「点滅を減らす」（Motion.reduced：D-145）がオンなら、揺れと画角の変化を弱める。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MapCamera = require("../hub/MapCamera")
local Motion = require("../ui/Motion")

local FxCamera = {}

local SHAKE_ANGLE = math.rad(2.2) -- 揺れの強さ 1 のときの最大の傾き
local SHAKE_MOVE = 0.35 -- 揺れの強さ 1 のときの最大のずれ（スタッド）
local SHAKE_DECAY = 1.6 -- 1秒に減る揺れの強さ
local SHAKE_FREQ = 18 -- 揺れの速さ

type Move = { from: CFrame, to: CFrame, fov0: number, fov1: number, t0: number, dur: number, ease: (number) -> number }

local active = false
local finishing = 0 -- 戻している途中の finish の番号（0 は戻していない）。戻す途中で begin されたら取り消す
local finishSeq = 0
local saved: { cf: CFrame, fov: number }? = nil
local base = CFrame.new()
local fov = 70
local move: Move? = nil
local trauma = 0
local hold = 0 -- この強さより下には減らない（地鳴りのように続く揺れ）
local kick = 0 -- 画角の一瞬の締め（度。衝撃の瞬間に狭め、すぐ戻る）
local seed = math.random() * 1000

local function easeOut(x: number): number
	return 1 - (1 - x) ^ 3
end
local function easeInOut(x: number): number
	return if x < 0.5 then 4 * x ^ 3 else 1 - (-2 * x + 2) ^ 3 / 2
end
local function easeIn(x: number): number
	return x ^ 3
end
FxCamera.EASE = {
	out = easeOut,
	inOut = easeInOut,
	inn = easeIn,
	linear = function(x: number): number
		return x
	end,
}

local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not active or cam == nil then
		return
	end
	local m = move
	if m then
		local k = if m.dur <= 0 then 1 else math.clamp((os.clock() - m.t0) / m.dur, 0, 1)
		local e = m.ease(k)
		base = m.from:Lerp(m.to, e)
		fov = m.fov0 + (m.fov1 - m.fov0) * e
		if k >= 1 then
			move = nil
		end
	end
	trauma = math.max(hold, trauma - SHAKE_DECAY * dt)
	kick *= math.exp(-dt * 9)
	local amt = trauma * trauma * (if Motion.reduced() then 0.3 else 1)
	local t = os.clock() * SHAKE_FREQ
	local function n(o: number): number
		return math.noise(seed + o, t) * 2
	end
	local shake = CFrame.new(n(1) * SHAKE_MOVE * amt, n(2) * SHAKE_MOVE * amt, 0)
		* CFrame.Angles(n(3) * SHAKE_ANGLE * amt, n(4) * SHAKE_ANGLE * amt, n(5) * SHAKE_ANGLE * amt)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = base * shake
	cam.FieldOfView = math.clamp(fov - kick, 10, 110)
end

-- 地図の頭上の札（PlayerGui の直下の BillboardGui）を隠す・戻す。演出の途中で出た札も隠す。
--   Enabled は札の持ち主が出し入れに使うので触らず、見える距離を 0 に近づけて消す
local HIDDEN = 0.01
local boards: { [BillboardGui]: number } = {}
local boardsAdded: RBXScriptConnection? = nil
local function hideBoards(on: boolean)
	if boardsAdded then
		boardsAdded:Disconnect()
		boardsAdded = nil
	end
	for b, distance in boards do
		b.MaxDistance = distance
	end
	table.clear(boards)
	local pg = (Players.LocalPlayer :: Player):FindFirstChildOfClass("PlayerGui")
	if not on or pg == nil then
		return
	end
	local function hide(b: Instance)
		if b:IsA("BillboardGui") then
			boards[b] = b.MaxDistance
			b.MaxDistance = HIDDEN
		end
	end
	for _, b in pg:GetChildren() do
		hide(b)
	end
	boardsAdded = pg.ChildAdded:Connect(hide)
end

function FxCamera.begin()
	if active then
		-- 前の演出の「地図へ戻す」途中なら取り消して、そのまま続けて使う（戻し終わりに地図のカメラへ
		-- 返されて、次の演出のカメラが動かなくなるのを防ぐ）。saved は最初の地図の位置のまま
		if finishing ~= 0 then
			finishing = 0
			move = nil
			trauma, hold, kick = 0, 0, 0
		end
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	MapCamera.suspend(true)
	hideBoards(true)
	saved = { cf = cam.CFrame, fov = cam.FieldOfView }
	base, fov = cam.CFrame, cam.FieldOfView
	trauma, hold, move = 0, 0, nil
	active = true
	RunService:BindToRenderStep("ChestFxCamera", Enum.RenderPriority.Camera.Value + 2, step)
end

-- 元の地図のカメラへ戻す（seconds かけて戻ってから地図のカメラに返す）
function FxCamera.finish(seconds: number?)
	if not active then
		return
	end
	local s = saved
	finishSeq += 1
	local my = finishSeq
	finishing = my
	local function done()
		if finishing ~= my then
			return -- 戻す途中で次の演出が begin した
		end
		finishing = 0
		active = false
		RunService:UnbindFromRenderStep("ChestFxCamera")
		local cam = Workspace.CurrentCamera
		if cam and s then
			cam.FieldOfView = s.fov
		end
		MapCamera.suspend(false)
		hideBoards(false)
	end
	if s and (seconds or 0) > 0 then
		FxCamera.move(s.cf, seconds :: number, "inOut", s.fov)
		task.delay(seconds :: number, done)
	else
		done()
	end
end

function FxCamera.isActive(): boolean
	return active
end

function FxCamera.current(): CFrame
	return base
end

-- すぐその位置へ（切り替えのカット）
function FxCamera.cut(cf: CFrame, newFov: number?)
	move = nil
	base = cf
	if newFov then
		fov = if Motion.reduced() then (fov + newFov) / 2 else newFov
	end
end

-- seconds かけてその位置へ。ease は "out"・"inOut"・"inn"・"linear"
function FxCamera.move(cf: CFrame, seconds: number, ease: string?, newFov: number?)
	local target = newFov or fov
	if newFov and Motion.reduced() then
		target = (fov + newFov) / 2
	end
	move = {
		from = base,
		to = cf,
		fov0 = fov,
		fov1 = target,
		t0 = os.clock(),
		dur = seconds,
		ease = FxCamera.EASE[ease or "out"] or easeOut,
	}
end

-- 衝撃の瞬間に画角を一瞬締める（度）。止まったように見せる「ヒットストップ」の代わり
function FxCamera.punch(degrees: number)
	kick = math.max(kick, degrees * (if Motion.reduced() then 0.3 else 1))
end

-- 揺れを足す（0〜1）。sustain を渡すと、その強さを下限にして続ける（地鳴り。0 で止める）
function FxCamera.shake(amount: number, sustain: number?)
	trauma = math.clamp(trauma + amount, 0, 1)
	if sustain ~= nil then
		hold = math.clamp(sustain, 0, 1)
	end
end

return FxCamera
