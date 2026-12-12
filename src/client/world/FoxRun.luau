--!strict
-- マップの賑やかし（D-429）：道のそばの草地にいる狐。姿を数で返すだけ（Roblox の骨は QuadRig が回す）。
--   - 暮らす：鼻を下げて地面を嗅ぎながら小走りする（対角の脚を一緒に出す速歩）・立ち止まって嗅ぐ・頭を上げて耳を澄ます、
--     をばらばらにくり返し、ときどきネズミ捕りの跳びかかりをする。家（出た所）から離れすぎない。
--   - 跳びかかり：身をかがめて狙い、高く跳び上がって空中で前へ回り、鼻先から草むらへ飛び込む。しばらく頭を突っ込んだまま
--     探ってから、起き上がる。初めの数手のうちに必ず1回する（狐らしさの見せ場）。
--   - 逃げる：馬車が近づくと（来なければ気まぐれに）頭を上げて一瞬固まり、尾をまっすぐ伸ばして跳ねるように駆け、薄くなって消える。
-- Lune でテストするので Roblox の API を使わない。

local FoxRun = {}

-- 見た目の値（地図の上の大きさ：体長 1.2 スタッド。尾が体長の4割）
FoxRun.WANDER = 2.6 -- 家からこの距離までを動き回る
FoxRun.TROT_SPEED = 1.1 -- 小走りの速さ（スタッド／秒）
FoxRun.TROT_LEN_MIN, FoxRun.TROT_LEN_MAX = 1.2, 2.6
FoxRun.STRIDE = 0.5 -- 小走りの1歩き（脚が一回りする間に進む長さ）
FoxRun.TROT_SWING = math.rad(24)
FoxRun.TROT_BOB = 0.015
FoxRun.TROT_NECK = math.rad(-20) -- 小走りのときも鼻を少し下げて嗅ぐ
FoxRun.TURN_TIME = 0.35 -- 向きを変えるのにかかる秒
FoxRun.TURN_MAX = math.rad(70) -- 小走りのたびに向きを変える幅
FoxRun.SNIFF_MIN, FoxRun.SNIFF_MAX = 1.0, 2.0
FoxRun.SNIFF_NECK = math.rad(-48)
FoxRun.LISTEN_MIN, FoxRun.LISTEN_MAX = 0.9, 1.6
FoxRun.LISTEN_NECK = math.rad(12)
FoxRun.LISTEN_LOOK = math.rad(18) -- 耳を澄ますときに左右を向く幅
FoxRun.POUNCE_FIRST = 3 -- この数の行いのうちに必ず1回跳びかかる
FoxRun.POUNCE_CHANCE = 0.15
-- 跳びかかり（秒は始まりからの区切り）
FoxRun.CROUCH = 0.7 -- かがんで狙う
FoxRun.LEAP = 0.65 -- 空中
FoxRun.DIG = 1.1 -- 頭を突っ込んで探る
FoxRun.RISE = 0.5 -- 起き上がる
FoxRun.LEAP_LEN = 1.0
FoxRun.LEAP_HEIGHT = 0.6
FoxRun.LEAP_UP = math.rad(40) -- 跳び上がるときの体の向き（頭が上）
FoxRun.LEAP_DOWN = math.rad(-65) -- 落ちるときの体の向き（頭から）
FoxRun.DIG_PITCH = math.rad(-30) -- 鼻を草むらへ突っ込んだ体の向き
FoxRun.CROUCH_DROP = 0.06
FoxRun.IDLE_MIN, FoxRun.IDLE_MAX = 22, 34 -- 馬車が来なくても、この秒ほどで気まぐれに去る
FoxRun.FADE_IN = 0.8
-- 逃げる
FoxRun.FREEZE = 0.45
FoxRun.RUN_SPEED = 3.2
FoxRun.RUN_HZ = 2.6 -- 駆ける脚の回る速さ（1秒の回数）
FoxRun.RUN_SWING = math.rad(38)
FoxRun.RUN_BOB = 0.08
FoxRun.RUN_PITCH = math.rad(6)
FoxRun.RUN_TAIL = math.rad(-12) -- 尾をまっすぐ後ろへ伸ばす
FoxRun.FADE_DELAY = 1.4
FoxRun.FADE_TIME = 0.8

export type Act = {
	at: number,
	dur: number,
	kind: string, -- "trot"・"sniff"・"listen"・"pounce"
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	yaw0: number, -- 前の向き（ここからゆっくり向き直す）
	yaw: number,
}
export type Fox = { acts: { Act }, idle: number, sway: number }
export type Pose = {
	x: number,
	z: number,
	y: number,
	yaw: number,
	pitch: number,
	neck: number,
	legF: number, -- 左の前脚・後ろ脚
	legH: number,
	legFR: number, -- 右の前脚・後ろ脚
	legHR: number,
	spine: number,
	tail: number,
	tail2: number,
	shown: number,
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(s: number): number
	s = math.clamp(s, 0, 1)
	return s * s * (3 - 2 * s)
end

local function between(rand: () -> number, a: number, b: number): number
	return a + (b - a) * rand()
end

-- a から b へ、近い回り方で t だけ回した角度
local function turnTo(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

-- 跳びかかり1回の長さ（秒）
function FoxRun.pounceLength(): number
	return FoxRun.CROUCH + FoxRun.LEAP + FoxRun.DIG + FoxRun.RISE
end

function FoxRun.plan(x: number, z: number, yaw: number, rand: () -> number): Fox
	local F = FoxRun
	local acts: { Act } = {}
	local idle = between(rand, F.IDLE_MIN, F.IDLE_MAX)
	local t, cx, cz, cyaw = 0, x, z, yaw
	local function add(kind: string, dur: number, nx: number, nz: number, nyaw: number)
		table.insert(
			acts,
			{ at = t, dur = dur, kind = kind, x0 = cx, z0 = cz, x1 = nx, z1 = nz, yaw0 = cyaw, yaw = nyaw }
		)
		t += dur
		cx, cz, cyaw = nx, nz, nyaw
	end
	local pounced = false
	local n = 0
	while t < idle + 4 do
		n += 1
		local r = rand()
		local mustPounce = not pounced and n >= F.POUNCE_FIRST
		if mustPounce or (n > 1 and r < F.POUNCE_CHANCE) then
			pounced = true
			-- 家から離れていれば家の方へ跳ぶ
			local hx, hz = x - cx, z - cz
			local ny = if hx * hx + hz * hz > (F.WANDER * 0.5) ^ 2
				then math.atan2(-hz, hx)
				else cyaw + (rand() * 2 - 1) * F.TURN_MAX * 0.5
			add("pounce", F.pounceLength(), cx + math.cos(ny) * F.LEAP_LEN, cz - math.sin(ny) * F.LEAP_LEN, ny)
		elseif r < 0.65 or n == 1 then
			local hx, hz = x - cx, z - cz
			local ny = if hx * hx + hz * hz > (F.WANDER * 0.6) ^ 2
				then math.atan2(-hz, hx) + (rand() * 2 - 1) * F.TURN_MAX * 0.3
				else cyaw + (rand() * 2 - 1) * F.TURN_MAX
			local len = between(rand, F.TROT_LEN_MIN, F.TROT_LEN_MAX)
			add("trot", len / F.TROT_SPEED + F.TURN_TIME, cx + math.cos(ny) * len, cz - math.sin(ny) * len, ny)
		elseif r < 0.87 then
			add("sniff", between(rand, F.SNIFF_MIN, F.SNIFF_MAX), cx, cz, cyaw)
		else
			add("listen", between(rand, F.LISTEN_MIN, F.LISTEN_MAX), cx, cz, cyaw)
		end
	end
	return { acts = acts, idle = idle, sway = rand() * 10 }
end

-- 跳びかかりの姿（w は始まりからの秒）を p に書く
local function pounce(p: Pose, a: Act, w: number)
	local F = FoxRun
	p.yaw = turnTo(a.yaw0, a.yaw, smooth(w / F.TURN_TIME)) -- かがみながら獲物の方へ向き直す
	p.x, p.z = a.x0, a.z0
	if w < F.CROUCH then
		-- かがんで狙う：後ろ脚を溜め、頭を上げて前を見る
		local c = smooth(w / (F.CROUCH * 0.5))
		p.y = -F.CROUCH_DROP * c
		p.legH = math.rad(18) * c
		p.legHR = p.legH
		p.neck = math.rad(10) * c
		p.tail = math.rad(-6) * c
		return
	end
	w -= F.CROUCH
	if w < F.LEAP then
		-- 跳ぶ：上へ伸び上がり、空中で前へ回って頭から落ちる
		local u = w / F.LEAP
		p.x, p.z = lerp(a.x0, a.x1, u), lerp(a.z0, a.z1, u)
		p.y = 4 * F.LEAP_HEIGHT * u * (1 - u)
		p.pitch = lerp(F.LEAP_UP, F.LEAP_DOWN, smooth(u))
		p.legF = math.rad(50) -- 前脚をそろえて前へ
		p.legFR = p.legF
		p.legH = math.rad(-45) * (1 - u * 0.4) -- 後ろ脚は蹴った形
		p.legHR = p.legH
		p.spine = math.rad(10)
		p.tail = math.rad(-25) * (1 - u) -- 尾で舵をとる
		p.tail2 = math.rad(-15)
		return
	end
	w -= F.LEAP
	p.x, p.z = a.x1, a.z1
	if w < F.DIG then
		-- 鼻を草むらへ突っ込んで探る（後ろ足は立ったまま、尾が揺れる）
		local u = w / F.DIG
		p.pitch = lerp(F.LEAP_DOWN * 0.6, F.DIG_PITCH, smooth(u / 0.3))
		p.neck = math.rad(-25) + math.sin(w * 9) * math.rad(4)
		p.legF = math.rad(30)
		p.legFR = p.legF
		p.legH = math.rad(-15)
		p.legHR = p.legH
		p.tail = math.rad(-20) + math.sin(w * 6) * math.rad(8)
		p.tail2 = math.sin(w * 6 - 0.8) * math.rad(10)
		return
	end
	w -= F.DIG
	-- 起き上がる
	local u = 1 - smooth(w / F.RISE)
	p.pitch = F.DIG_PITCH * u
	p.neck = math.rad(-25) * u
	p.legF = math.rad(30) * u
	p.legFR = p.legF
	p.legH = math.rad(-15) * u
	p.legHR = p.legH
	p.tail = math.rad(-20) * u
end

-- t 秒の姿。alertAt は逃げ出すきっかけの時刻（まだなら nil）、awayYaw は逃げる向き
function FoxRun.pose(f: Fox, t: number, alertAt: number?, awayYaw: number?): Pose
	local F = FoxRun
	local p: Pose = {
		x = 0,
		z = 0,
		y = 0,
		yaw = 0,
		pitch = 0,
		neck = 0,
		legF = 0,
		legH = 0,
		legFR = 0,
		legHR = 0,
		spine = 0,
		tail = math.sin(t * 1.3 + f.sway) * math.rad(4),
		tail2 = math.sin(t * 1.3 + f.sway - 0.7) * math.rad(5),
		shown = smooth(t / F.FADE_IN),
	}
	local stopAt = if alertAt then alertAt else math.huge
	local tt = math.min(t, stopAt)
	local act = f.acts[#f.acts]
	for _, a in f.acts do
		if tt < a.at + a.dur then
			act = a
			break
		end
	end
	local w = math.clamp(tt - act.at, 0, act.dur)
	if act.kind == "trot" then
		-- はじめに向き直してから、対角の脚をそろえて小走りする
		local turn = smooth(w / F.TURN_TIME)
		p.yaw = turnTo(act.yaw0, act.yaw, turn)
		local run = math.max(0, w - F.TURN_TIME)
		local len = math.sqrt((act.x1 - act.x0) ^ 2 + (act.z1 - act.z0) ^ 2)
		local u = if len > 0 then math.clamp(run * F.TROT_SPEED / len, 0, 1) else 1
		p.x, p.z = lerp(act.x0, act.x1, u), lerp(act.z0, act.z1, u)
		local moving = smooth(run / 0.2) * (1 - smooth((u - 0.9) / 0.1))
		local ph = run * F.TROT_SPEED / F.STRIDE * 2 * math.pi
		local s = math.sin(ph) * F.TROT_SWING * moving
		p.legF, p.legHR = s, s
		p.legFR, p.legH = -s, -s
		p.y = math.abs(math.cos(ph)) * F.TROT_BOB * moving
		p.neck = F.TROT_NECK
	elseif act.kind == "pounce" then
		pounce(p, act, w)
	else
		p.x, p.z = act.x1, act.z1
		p.yaw = act.yaw
		local u = w / act.dur
		local on = smooth(u / 0.15) * (1 - smooth((u - 0.85) / 0.15))
		if act.kind == "sniff" then
			p.neck = F.SNIFF_NECK * on + math.sin(tt * 7) * math.rad(3) * on
			p.yaw = act.yaw + math.sin(tt * 1.1) * math.rad(8) * on
		else
			p.neck = F.LISTEN_NECK * on
			p.yaw = act.yaw + math.sin(w * 2.2) * F.LISTEN_LOOK * on
			p.tail = 0
		end
	end
	if alertAt == nil or t < alertAt then
		return p
	end
	-- 逃げる：頭を上げて固まり、尾を伸ばして跳ねるように駆ける
	local e = t - alertAt
	local settle = smooth(e / 0.2)
	p.pitch = lerp(p.pitch, 0, settle)
	p.y = lerp(p.y, 0, settle)
	p.neck = lerp(p.neck, math.rad(15), settle)
	p.legF, p.legFR, p.legH, p.legHR = 0, 0, 0, 0
	p.spine = 0
	p.tail, p.tail2 = 0, 0
	local run = e - F.FREEZE
	if run < 0 or awayYaw == nil then
		return p
	end
	p.yaw = awayYaw
	p.x += math.cos(awayYaw) * F.RUN_SPEED * run
	p.z -= math.sin(awayYaw) * F.RUN_SPEED * run
	local ph = run * F.RUN_HZ * 2 * math.pi
	local s = math.sin(ph) * F.RUN_SWING
	p.legF, p.legFR = s, s * 0.8 -- 前脚・後ろ脚の組が交互に地面を蹴る
	p.legH, p.legHR = -s, -s * 0.8
	p.y = math.max(0, math.sin(ph + 0.6)) * F.RUN_BOB
	p.pitch = math.cos(ph) * F.RUN_PITCH
	p.spine = math.sin(ph) * math.rad(8)
	p.neck = math.rad(-8)
	p.tail = F.RUN_TAIL
	p.shown = 1 - smooth((run - F.FADE_DELAY) / F.FADE_TIME)
	return p
end

-- 逃げ出してから消えるまでの秒
function FoxRun.leaveLength(): number
	return FoxRun.FREEZE + FoxRun.FADE_DELAY + FoxRun.FADE_TIME
end

return FoxRun
