--!strict
-- マップの賑やかし（D-429）：ギルドの近くの草原にいる兎。姿を数で返すだけ（Roblox の骨は QuadRig が回す）。
--   - 暮らす：草をかじる（頭を下げて小刻みに動かす）・座ってあたりを見る・後ろ脚で立ち上がって見回す・
--     数回ぴょんと跳ねて少し先へ移る、をばらばらにくり返す。耳はときどきぴくりと動く。家の近く（WANDER）から離れない。
--   - 逃げる：馬車が近づくと（来なければ気まぐれに）耳を立てて一瞬固まり、速い跳ねで左右にジグザグに駆けて離れ、薄くなって消える。
-- 跳ね1回は、後ろ脚で蹴って体を伸ばし（後ろ脚は後ろへ、前脚は前へ）、前脚から着いて体を丸める。
-- Lune でテストするので Roblox の API を使わない。

local RabbitRun = {}

-- 見た目の値（地図の上の大きさ：体長 0.6 スタッド）
RabbitRun.WANDER = 2.2 -- 家からこの距離までを動き回る
RabbitRun.HOP_TIME = 0.3 -- 跳ね1回の秒
RabbitRun.HOP_LEN_MIN, RabbitRun.HOP_LEN_MAX = 0.28, 0.45
RabbitRun.HOP_HEIGHT = 0.14
RabbitRun.HOP_GAP = 0.08 -- 跳ねと跳ねの間（着いて丸まる）
RabbitRun.HOP_TURN = math.rad(35) -- 跳ねるごとに向きを変える幅
RabbitRun.HOPS_MIN, RabbitRun.HOPS_MAX = 2, 4
RabbitRun.NIBBLE_MIN, RabbitRun.NIBBLE_MAX = 1.6, 3.2 -- かじる秒
RabbitRun.LOOK_MIN, RabbitRun.LOOK_MAX = 0.8, 1.8 -- 座って見る秒
RabbitRun.REAR_TIME = 1.8 -- 立ち上がって見回す秒（上がる・下りるを含む）
RabbitRun.REAR_CHANCE = 0.2
RabbitRun.NIBBLE_NECK = math.rad(-45)
RabbitRun.CHEW = math.rad(4)
RabbitRun.REAR_PITCH = math.rad(50) -- 立ち上がる角度（後ろ足を軸に。深いと腰にしわが寄る）
RabbitRun.LEG_SWING = math.rad(40)
RabbitRun.HOP_PITCH = math.rad(12) -- 蹴り出しで頭が上がり、着地で下がる
RabbitRun.STRETCH = math.rad(14) -- 空中で丸めた背を伸ばす
RabbitRun.EAR_TWITCH = math.rad(-18) -- 耳をぴくりと倒す
RabbitRun.EAR_BACK = math.rad(-35) -- 走るときは耳を寝かせる
RabbitRun.IDLE_MIN, RabbitRun.IDLE_MAX = 16, 26 -- 馬車が来なくても、この秒ほどで気まぐれに走り去る
-- 逃げる
RabbitRun.FREEZE = 0.35
RabbitRun.DASH_HOP = 0.22
RabbitRun.DASH_LEN = 0.85
RabbitRun.DASH_HEIGHT = 0.18
RabbitRun.ZIGZAG = math.rad(28) -- 2回跳ねるごとに左右へ振る
RabbitRun.FADE_DELAY = 1.8
RabbitRun.FADE_TIME = 1
RabbitRun.FADE_IN = 0.8

export type Act = {
	at: number, -- 始まる秒
	dur: number,
	kind: string, -- "nibble"・"look"・"rear"・"hop"
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	yaw: number, -- その間の向き
}
export type Rabbit = { acts: { Act }, idle: number, twitch: number }
export type Pose = {
	x: number,
	z: number,
	y: number,
	yaw: number,
	pitch: number,
	rear: number, -- 1 で後ろ足を軸に傾ける、0 で体の真ん中を軸に
	neck: number,
	legF: number,
	legH: number,
	spine: number,
	ears: number,
	tail: number,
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

function RabbitRun.plan(x: number, z: number, yaw: number, rand: () -> number): Rabbit
	local R = RabbitRun
	local acts: { Act } = {}
	local idle = between(rand, R.IDLE_MIN, R.IDLE_MAX)
	local t, cx, cz, cyaw = 0, x, z, yaw
	local function add(kind: string, dur: number, nx: number, nz: number)
		table.insert(acts, { at = t, dur = dur, kind = kind, x0 = cx, z0 = cz, x1 = nx, z1 = nz, yaw = cyaw })
		t += dur
		cx, cz = nx, nz
	end
	local still = 1 -- 跳ねずにいた行いの数（2つ続いたら必ず跳ねる。じっとしたままの兎にしない）
	while t < idle + 4 do
		local r = if still >= 2 then 1 else rand()
		still += 1
		if r < 0.4 then
			add("nibble", between(rand, R.NIBBLE_MIN, R.NIBBLE_MAX), cx, cz)
		elseif r < 0.4 + R.REAR_CHANCE then
			add("rear", R.REAR_TIME, cx, cz)
		elseif r < 0.75 then
			add("look", between(rand, R.LOOK_MIN, R.LOOK_MAX), cx, cz)
		else
			still = 0
			local n = math.floor(between(rand, R.HOPS_MIN, R.HOPS_MAX + 0.999))
			for _ = 1, n do
				-- 家から離れすぎたら家の方へ向き直す
				local hx, hz = x - cx, z - cz
				if hx * hx + hz * hz > R.WANDER * R.WANDER * 0.6 then
					cyaw = math.atan2(-hz, hx) + (rand() * 2 - 1) * R.HOP_TURN * 0.5
				else
					cyaw += (rand() * 2 - 1) * R.HOP_TURN
				end
				local len = between(rand, R.HOP_LEN_MIN, R.HOP_LEN_MAX)
				add("hop", R.HOP_TIME, cx + math.cos(cyaw) * len, cz - math.sin(cyaw) * len)
				add("look", R.HOP_GAP, cx, cz)
			end
		end
	end
	return { acts = acts, idle = idle, twitch = rand() * 10 }
end

-- 跳ね1回（u は 0〜1）の姿を p に書く
local function hop(p: Pose, u: number, height: number, amp: number)
	local R = RabbitRun
	local s = math.sin(u * math.pi)
	p.y = s * height
	p.pitch = math.cos(u * math.pi) * R.HOP_PITCH * amp
	p.legF = s * R.LEG_SWING * amp
	p.legH = -s * R.LEG_SWING * amp
	p.spine = s * R.STRETCH * amp
end

-- t 秒の姿。alertAt は逃げ出すきっかけの時刻（まだなら nil）、awayYaw は逃げる向き
function RabbitRun.pose(r: Rabbit, t: number, alertAt: number?, awayYaw: number?): Pose
	local R = RabbitRun
	local p: Pose = {
		x = 0,
		z = 0,
		y = 0,
		yaw = 0,
		pitch = 0,
		rear = 0,
		neck = 0,
		legF = 0,
		legH = 0,
		spine = 0,
		ears = 0,
		tail = 0,
		shown = smooth(t / R.FADE_IN),
	}
	-- 今の行い
	local stopAt = if alertAt then alertAt else math.huge
	local tt = math.min(t, stopAt)
	local act = r.acts[#r.acts]
	for _, a in r.acts do
		if tt < a.at + a.dur then
			act = a
			break
		end
	end
	local u = math.clamp((tt - act.at) / act.dur, 0, 1)
	p.yaw = act.yaw
	if act.kind == "hop" then
		p.x, p.z = lerp(act.x0, act.x1, u), lerp(act.z0, act.z1, u)
		hop(p, u, R.HOP_HEIGHT, 1)
	else
		p.x, p.z = act.x1, act.z1
		if act.kind == "nibble" then
			local down = smooth(u / 0.15) * (1 - smooth((u - 0.85) / 0.15))
			p.neck = R.NIBBLE_NECK * down + math.sin(tt * 14) * R.CHEW * down
		elseif act.kind == "rear" then
			local up = smooth(u / 0.25) * (1 - smooth((u - 0.75) / 0.25))
			p.pitch = R.REAR_PITCH * up
			p.rear = 1
			p.neck = -R.REAR_PITCH * 0.6 * up -- 頭は前を向いたまま
			p.legF = -R.LEG_SWING * 0.6 * up -- 前脚は胸に寄せる
			p.yaw = act.yaw + math.sin(tt * 1.7) * math.rad(20) * up
		end
	end
	-- 耳がときどきぴくりと動く
	local tw = math.max(0, math.sin(t * 1.9 + r.twitch) - 0.9) / 0.1
	p.ears = R.EAR_TWITCH * tw
	if alertAt == nil or t < alertAt then
		return p
	end
	-- 逃げる：耳を立てて固まり、ジグザグに駆ける
	local w = t - alertAt
	p.ears = 0
	p.neck = 0
	local run = w - R.FREEZE
	if run < 0 or awayYaw == nil then
		p.pitch, p.rear, p.legF = 0, 0, 0
		return p
	end
	local x, z = p.x, p.z
	local cycle = R.DASH_HOP
	local n = math.floor(run / cycle)
	local yaw = awayYaw
	for i = 0, n do
		local dir = awayYaw + (if math.floor(i / 2) % 2 == 0 then R.ZIGZAG else -R.ZIGZAG)
		local part = if i < n then 1 else (run - n * cycle) / cycle
		x += math.cos(dir) * R.DASH_LEN * part
		z -= math.sin(dir) * R.DASH_LEN * part
		yaw = dir
	end
	p.x, p.z = x, z
	p.yaw = yaw
	p.rear = 0
	hop(p, (run / cycle) % 1, R.DASH_HEIGHT, 1.2)
	p.ears = R.EAR_BACK
	p.shown = 1 - smooth((run - R.FADE_DELAY) / R.FADE_TIME)
	return p
end

-- 逃げ出してから消えるまでの秒
function RabbitRun.leaveLength(): number
	return RabbitRun.FREEZE + RabbitRun.FADE_DELAY + RabbitRun.FADE_TIME
end

return RabbitRun
