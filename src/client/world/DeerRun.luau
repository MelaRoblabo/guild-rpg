--!strict
-- マップの賑やかし（D-429）：馬車の行く先の道ばたにいる鹿。姿を数で返すだけ（Roblox の部品は QuadRig が動かす）。
--   - 草を食む：首を下げて食べ、ときどき頭を上げてあたりを見る。尾をときどき振る。
--   - 気づく：馬車が近づくと、さっと頭を上げて固まる（白い尻の毛が見えるよう尾を上げる）。
--   - 逃げる：馬車から離れる向きへ体を回し、跳ねるように駆ける（前脚の組と後ろ脚の組が交互に地面を蹴る跳躍。
--     空中で体が浮き、踏み切りで頭が上がり、着地で下がる）。少し走ったら薄くなって消える。
-- Lune でテストするので Roblox の API を使わない。

local DeerRun = {}

-- 見た目の値（地図の上の大きさ：体長 1.5 スタッド。馬の体長は約 1.9）
-- 食む
DeerRun.GRAZE_PERIOD = 7 -- 首を下げる・上げるの1周期（秒）
DeerRun.GRAZE_DOWN = 0.9 -- 首を下げる・上げるのにかかる秒
DeerRun.GRAZE_HOLD = 3.6 -- 下げたままの秒
DeerRun.GRAZE_NECK = math.rad(-150) -- 首を下げる角度（首の骨の合計。鼻先が地面に届くまで）
DeerRun.GRAZE_PITCH = math.rad(-5) -- 食むときは体の前も少し下げる
DeerRun.CHEW = math.rad(2.5)
DeerRun.LOOK = math.rad(8) -- 頭を上げている間に少し見回す
DeerRun.TAIL_FLICK = math.rad(-25)
-- 気づく
DeerRun.ALERT_UP = 0.25 -- 頭を上げる秒
DeerRun.FREEZE = 0.75 -- 固まる秒
DeerRun.ALERT_NECK = math.rad(12) -- 気づいたときの首（少し上げて伸ばす）
DeerRun.TAIL_UP = math.rad(-55) -- 気づいて尾を上げる
-- 逃げる
DeerRun.TURN_TIME = 0.35 -- 逃げる向きへ体を回す秒
DeerRun.BOUND = 0.5 -- 跳ね1回の秒
DeerRun.BOUND_HEIGHT = 0.32
DeerRun.RUN_SPEED = 5.2 -- 走る速さ（スタッド／秒）
DeerRun.ACCEL = 2.2 -- 走り出しの加速（大きいほど早く速さに乗る）
DeerRun.LEG_SWING = math.rad(38) -- 脚の振れ幅
DeerRun.RUN_PITCH = math.rad(9) -- 踏み切りで頭が上がり、着地で下がる
DeerRun.RUN_NECK = math.rad(-8) -- 走る間は首を少し前へ倒す
DeerRun.FADE_DELAY = 2 -- 走り出してから薄くなり始めるまで（秒）
DeerRun.FADE_TIME = 1.4
DeerRun.FADE_IN = 1.2 -- 現れて見えきるまで
DeerRun.IDLE_MIN, DeerRun.IDLE_MAX = 20, 32 -- 馬車が来なくても、この秒ほどで何かに驚いて逃げる

export type Deer = { x: number, z: number, yaw: number, phase: number, idle: number }
export type Pose = {
	x: number,
	z: number,
	y: number, -- 地面からの浮き
	yaw: number, -- 向き（頭が +X を 0 として、地図の上で左回り）
	pitch: number, -- 前後の傾き（頭が上がるほど正）
	neck: number, -- 首（上げるほど正）
	legF: number, -- 前脚（前へ振るほど正）
	legH: number, -- 後ろ脚
	tail: number, -- 尾（上げるほど負）
	shown: number, -- 見え方（0〜1）
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(s: number): number
	s = math.clamp(s, 0, 1)
	return s * s * (3 - 2 * s)
end

-- 角度 a から b へ、近い方へ回して t だけ進めた角度
local function turnTo(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

function DeerRun.plan(x: number, z: number, yaw: number, rand: () -> number): Deer
	return {
		x = x,
		z = z,
		yaw = yaw,
		phase = rand() * DeerRun.GRAZE_PERIOD,
		idle = lerp(DeerRun.IDLE_MIN, DeerRun.IDLE_MAX, rand()),
	}
end

-- t 秒の姿。alertAt は気づいた時刻（まだなら nil）、awayYaw は逃げる向き
function DeerRun.pose(d: Deer, t: number, alertAt: number?, awayYaw: number?): Pose
	local D = DeerRun
	local p: Pose = {
		x = d.x,
		z = d.z,
		y = 0,
		yaw = d.yaw,
		pitch = 0,
		neck = 0,
		legF = 0,
		legH = 0,
		tail = 0,
		shown = smooth(t / D.FADE_IN),
	}
	-- 食む（首を下げて食べ、上げて見回す）
	local g = (t + d.phase) % D.GRAZE_PERIOD
	local down
	if g < D.GRAZE_DOWN then
		down = smooth(g / D.GRAZE_DOWN)
	elseif g < D.GRAZE_DOWN + D.GRAZE_HOLD then
		down = 1
	elseif g < 2 * D.GRAZE_DOWN + D.GRAZE_HOLD then
		down = 1 - smooth((g - D.GRAZE_DOWN - D.GRAZE_HOLD) / D.GRAZE_DOWN)
	else
		down = 0
	end
	local grazeNeck = D.GRAZE_NECK * down + math.sin(t * 9) * D.CHEW * down
	local look = math.sin(t * 0.9 + d.phase) * D.LOOK * (1 - down)
	local flick = math.max(0, math.sin(t * 1.3 + d.phase * 2) - 0.92) / 0.08
	p.neck = grazeNeck
	p.pitch = DeerRun.GRAZE_PITCH * down
	p.yaw = d.yaw + look * 0.3
	p.tail = D.TAIL_FLICK * flick
	if alertAt == nil or t < alertAt then
		return p
	end
	-- 気づく：さっと頭を上げ、尾を上げて固まる
	local u = t - alertAt
	local up = smooth(u / D.ALERT_UP)
	p.neck = lerp(grazeNeck, D.ALERT_NECK, up)
	p.pitch = lerp(p.pitch, 0, up)
	p.yaw = d.yaw
	p.tail = lerp(p.tail, D.TAIL_UP, up)
	local r = u - D.ALERT_UP - D.FREEZE
	if r < 0 or awayYaw == nil then
		return p
	end
	-- 逃げる：向きを変えながら跳ねて駆ける
	local yaw = turnTo(d.yaw, awayYaw, smooth(r / D.TURN_TIME))
	local dist = D.RUN_SPEED * (r - (1 - math.exp(-D.ACCEL * r)) / D.ACCEL)
	local ph = (r / D.BOUND) % 1 -- 0＝後ろ脚で踏み切る、0.5＝前脚で着地
	local s = math.sin(ph * 2 * math.pi)
	local ramp = smooth(r / 0.3) -- 走り出しは脚の振れも少しずつ
	p.yaw = yaw
	p.x = d.x + math.cos(awayYaw) * dist
	p.z = d.z - math.sin(awayYaw) * dist
	p.y = math.max(0, s) * D.BOUND_HEIGHT * ramp
	p.pitch = math.cos(ph * 2 * math.pi) * D.RUN_PITCH * ramp
	p.neck = lerp(D.ALERT_NECK, D.RUN_NECK, ramp)
	p.legF = s * D.LEG_SWING * ramp -- 空中で前脚を前へ伸ばす
	p.legH = -s * D.LEG_SWING * ramp -- 空中で後ろ脚を後ろへ伸ばす
	p.tail = D.TAIL_UP
	p.shown = 1 - smooth((r - D.FADE_DELAY) / D.FADE_TIME)
	return p
end

-- 気づいてから消えるまでの秒
function DeerRun.leaveLength(): number
	return DeerRun.ALERT_UP + DeerRun.FREEZE + DeerRun.FADE_DELAY + DeerRun.FADE_TIME
end

return DeerRun
