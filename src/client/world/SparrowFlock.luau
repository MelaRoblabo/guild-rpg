--!strict
-- マップの賑やかし（D-429）：馬車の道でついばむスズメの群れ。位置・向き・姿を数で返すだけ（Roblox の部品は Wildlife が動かす）。
--   - 地面：1羽ずつばらばらに、跳ねて少し進む・向きを変える・頭を下げてついばむ（2〜3回続けて）をくり返す。
--   - 飛び立つ：馬車が近づく（または しばらくして気まぐれに）と、1羽ずつ少しずれて一斉に飛び立つ。
--     馬車から離れる向き（羽ごとに少し散らす）へ、はじめは急に上り、細かく羽ばたきながら波を打って離れ、薄くなって消える。
-- 乱数は呼ぶ側が rand（0〜1 を返す関数）で渡す。Lune でテストするので Roblox の API を使わない。

local SparrowFlock = {}

-- 見た目の値（地図の上の大きさ：体長 0.7 スタッド。0.4 では寄っても黒い点にしか見えなかったので、本当の比よりかなり大きくした）
SparrowFlock.COUNT_MIN, SparrowFlock.COUNT_MAX = 5, 8
SparrowFlock.SPREAD_ALONG = 1.9 -- 群れの広がり（道に沿って・半分）
SparrowFlock.SPREAD_ACROSS = 0.85 -- 群れの広がり（道を横切って・半分）
SparrowFlock.GAP = 0.55 -- 鳥どうしの最小の間
-- 地面の動き
SparrowFlock.ACT_GAP_MIN, SparrowFlock.ACT_GAP_MAX = 0.5, 1.8 -- 動きと動きの間（秒）
SparrowFlock.HOP_TIME = 0.16 -- 1回の跳ねの秒
SparrowFlock.HOP_HEIGHT = 0.12
SparrowFlock.HOP_LEN = 0.2 -- 1回の跳ねで進む長さ
SparrowFlock.HOP_TURN = math.rad(50) -- 跳ねながら向きを変える幅（±）
SparrowFlock.PECK_DOWN = 0.07 -- 頭を下げる秒
SparrowFlock.PECK_UP = 0.11 -- 頭を戻す秒
SparrowFlock.PECK_PITCH = math.rad(38) -- ついばむときに体を前へ倒す角度
SparrowFlock.WANDER = 1.4 -- 群れの真ん中から離れすぎない（これより離れたら真ん中へ向かって跳ねる）
-- 飛び立ち
SparrowFlock.STAGGER = 0.35 -- 1羽ずつずれる幅（秒）
SparrowFlock.SCATTER = math.rad(45) -- 逃げる向きの散らばり（±）
SparrowFlock.FLY_SPEED = 4.5 -- 離れる速さ（スタッド／秒）
SparrowFlock.FLY_RISE = 2.6 -- 上る高さ
SparrowFlock.RISE_RATE = 2.4 -- 上り方（大きいほど早く上りきる）
SparrowFlock.BOUND = 0.18 -- 波打つ高さ（スズメは羽ばたきと翼を畳む滑空を交互にする）
SparrowFlock.BOUND_HZ = 2.2
SparrowFlock.FLAP_HZ = 9 -- 羽ばたきの速さ
SparrowFlock.FLAP_AMP = math.rad(55)
SparrowFlock.TAKEOFF_PITCH = math.rad(35) -- 飛び立つ瞬間に頭を上げる角度
SparrowFlock.FADE_DELAY = 1.4 -- 飛び立ってから薄くなり始めるまで（秒）
SparrowFlock.FADE_TIME = 1.2
SparrowFlock.IDLE_MIN, SparrowFlock.IDLE_MAX = 18, 30 -- 馬車が来なくても、この秒ほどで気まぐれに飛び立つ

export type Act = { at: number, kind: string, turn: number } -- kind: "hop" | "peck"
export type Bird = { x: number, z: number, yaw: number, acts: { Act }, delay: number, scatter: number }
export type Flock = { cx: number, cz: number, birds: { Bird }, idle: number }

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(s: number): number
	s = math.clamp(s, 0, 1)
	return s * s * (3 - 2 * s)
end

-- (cx, cz) を真ん中に、道の向き (ax, az)（長さ1）に沿った群れを決める。地面の動きは length 秒ぶん先に決めておく
function SparrowFlock.plan(cx: number, cz: number, ax: number, az: number, rand: () -> number, length: number): Flock
	local S = SparrowFlock
	local n = math.floor(lerp(S.COUNT_MIN, S.COUNT_MAX + 0.999, rand()))
	local birds: { Bird } = {}
	local tries = 0
	while #birds < n and tries < 200 do
		tries += 1
		local u = (rand() * 2 - 1) * S.SPREAD_ALONG
		local v = (rand() * 2 - 1) * S.SPREAD_ACROSS
		local x, z = cx + ax * u - az * v, cz + az * u + ax * v
		local ok = true
		for _, b in birds do
			if (b.x - x) ^ 2 + (b.z - z) ^ 2 < S.GAP * S.GAP then
				ok = false
				break
			end
		end
		if ok then
			local acts: { Act } = {}
			local t = rand() * S.ACT_GAP_MAX
			while t < length do
				if rand() < 0.45 then
					table.insert(acts, { at = t, kind = "hop", turn = (rand() * 2 - 1) * S.HOP_TURN })
					t += S.HOP_TIME
				else
					-- ついばむ：2〜3回続けて
					local pecks = if rand() < 0.5 then 2 else 3
					for _ = 1, pecks do
						table.insert(acts, { at = t, kind = "peck", turn = 0 })
						t += S.PECK_DOWN + S.PECK_UP + 0.04
					end
				end
				t += lerp(S.ACT_GAP_MIN, S.ACT_GAP_MAX, rand())
			end
			table.insert(birds, {
				x = x,
				z = z,
				yaw = rand() * math.pi * 2,
				acts = acts,
				delay = rand() * S.STAGGER,
				scatter = (rand() * 2 - 1) * S.SCATTER,
			})
		end
	end
	return { cx = cx, cz = cz, birds = birds, idle = lerp(S.IDLE_MIN, S.IDLE_MAX, rand()) }
end

-- 地面にいる鳥の t 秒の姿：位置 (x, z)・地面からの高さ・向き（yaw。頭が +X を 0 として、地図の上で左回り）・前への倒れ
function SparrowFlock.ground(f: Flock, b: Bird, t: number): (number, number, number, number, number)
	local S = SparrowFlock
	local x, z, yaw = b.x, b.z, b.yaw
	local y, pitch = 0, 0
	for _, a in b.acts do
		if a.at > t then
			break
		end
		local u = t - a.at
		if a.kind == "hop" then
			-- 群れの真ん中から離れすぎたら、真ん中へ向きを変えて跳ねる
			local tx, tz = f.cx - x, f.cz - z
			local turnTo = if tx * tx + tz * tz > S.WANDER * S.WANDER then math.atan2(-tz, tx) - yaw else a.turn
			local s = math.min(1, u / S.HOP_TIME)
			local newYaw = yaw + turnTo * smooth(s * 2)
			local step = S.HOP_LEN * s
			if u < S.HOP_TIME then
				y = math.sin(s * math.pi) * S.HOP_HEIGHT
				return x + math.cos(newYaw) * step, z - math.sin(newYaw) * step, y, newYaw, 0
			end
			yaw = yaw + turnTo
			x += math.cos(yaw) * S.HOP_LEN
			z -= math.sin(yaw) * S.HOP_LEN
		elseif u < S.PECK_DOWN + S.PECK_UP then
			local d = if u < S.PECK_DOWN then u / S.PECK_DOWN else 1 - (u - S.PECK_DOWN) / S.PECK_UP
			pitch = smooth(d) * S.PECK_PITCH
		end
	end
	return x, z, y, yaw, pitch
end

-- 飛び立って u 秒の姿：(x, z)・地面からの高さ・向き・頭の上げ・羽ばたき（翼の角度）・見え方（0〜1）。
-- 飛び立った所 (x0, z0)、逃げる向き（awayYaw。散らばりは鳥ごとに足す）
function SparrowFlock.flight(
	b: Bird,
	u: number,
	x0: number,
	z0: number,
	awayYaw: number
): (number, number, number, number, number, number, number)
	local S = SparrowFlock
	local yaw = awayYaw + b.scatter
	-- はじめは止まった所から加速する
	local dist = S.FLY_SPEED * (u - (1 - math.exp(-3 * u)) / 3)
	local x = x0 + math.cos(yaw) * dist
	local z = z0 - math.sin(yaw) * dist
	local rise = S.FLY_RISE * (1 - math.exp(-S.RISE_RATE * u))
	local bound = math.sin(u * S.BOUND_HZ * 2 * math.pi) * S.BOUND * smooth((u - 0.4) / 0.4)
	local pitch = S.TAKEOFF_PITCH * (1 - smooth(u / 0.5))
	-- 波の上りで羽ばたき、下りで翼を畳む（羽ごとに位相をずらす）
	local beating = math.cos(u * S.BOUND_HZ * 2 * math.pi) > -0.3 or u < 0.5
	local wing = if beating then math.cos((u + b.delay) * S.FLAP_HZ * 2 * math.pi) * S.FLAP_AMP else -math.rad(10)
	local shown = 1 - smooth((u - S.FADE_DELAY) / S.FADE_TIME)
	return x, z, rise + bound, yaw, pitch, wing, shown
end

-- 飛び立ちを始めてから全羽が消えるまでの秒
function SparrowFlock.flightLength(): number
	return SparrowFlock.STAGGER + SparrowFlock.FADE_DELAY + SparrowFlock.FADE_TIME
end

return SparrowFlock
