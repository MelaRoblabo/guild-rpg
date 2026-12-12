--!strict
-- マップの賑やかし（D-429）：空を回る鷹の飛び方。位置・向き・翼の角度を数で返すだけ（Roblox の部品は BirdRig が動かす）。
--   - 飛び方：遠くからまっすぐ入り、注目点のまわりを大きな輪で何周か回り（上昇気流に乗る帆翔）、カメラから離れる向きへ
--     まっすぐ去る。現れるときは少しずつ見えてきて、去るときは上りながら薄くなって消える（BirdFlight.fade）。
--   - 輪を回る間は内側へ体を傾ける。入る・去るときは傾きをゆっくり戻す。
--   - 翼：ふだんは少し上げて滑空し、空気でわずかに揺れる。たまに数回だけ羽ばたく（打ち下ろしで体が少し浮く）。
--     翼の先（手首から先）は付け根より少し遅れてしなる。
-- 乱数は呼ぶ側が rand（0〜1 を返す関数）で渡す。Lune でテストするので Roblox の API を使わない。

local BirdFlight = {}

-- 見た目の値（地図の上の大きさ：鷹の翼の幅 2.2 スタッド。本当の比より大きくして、ふだんのカメラの距離でも鷹と分かるようにした）
BirdFlight.SPEED = 2.8 -- 飛ぶ速さ（スタッド／秒）
BirdFlight.RADIUS_MIN, BirdFlight.RADIUS_MAX = 9, 13 -- 輪の半径
-- 地図からの高さ。カメラのピントは地図の面に合わせてある（MapAmbience の被写界深度）ので、高く飛ぶとぼける。
-- 面の近くを飛び、模型の上では Wildlife が持ち上げて越えさせる
BirdFlight.HEIGHT_MIN, BirdFlight.HEIGHT_MAX = 3.8, 5
BirdFlight.LAPS_MIN, BirdFlight.LAPS_MAX = 1.6, 2.8 -- 回る周の数（半端な数で去る向きを変える）
BirdFlight.APPROACH = 26 -- 輪に入る前のまっすぐの長さ
BirdFlight.CLIMB = 5 -- 入るときは高い所から下り、去るときは上る
BirdFlight.FADE_IN = 3 -- 現れて見えきるまでの秒
BirdFlight.LEAVE_DELAY = 2.5 -- 輪を出てから薄くなり始めるまでの秒
BirdFlight.FADE_OUT = 5 -- 薄くなって消えるまでの秒
BirdFlight.CENTER_SPREAD = 6 -- 輪の中心を注目点からずらす幅
BirdFlight.BANK = math.rad(22) -- 輪を回る間の傾き
BirdFlight.BANK_TIME = 1.6 -- 傾く・戻すのにかかる秒
BirdFlight.WAVE = 0.25 -- 輪を回る間の高さのゆらぎ
-- 翼
BirdFlight.FLAP_HZ = 2.6 -- 羽ばたきの速さ（1秒の回数）
BirdFlight.FLAP_AMP = math.rad(34) -- 付け根の振れ幅
BirdFlight.TIP_AMP = math.rad(24) -- 翼の先の振れ幅（付け根に足す）
BirdFlight.TIP_LAG = 0.14 -- 翼の先の遅れ（周期の割合）
BirdFlight.GLIDE_UP = math.rad(7) -- 滑空中の翼の上げ（浅い V 字）
BirdFlight.GLIDE_TIP = math.rad(-4) -- 滑空中の翼の先（少し下げて先が反る）
BirdFlight.GLIDE_SWAY = math.rad(1.8) -- 滑空中に空気で揺れる幅
BirdFlight.HEAVE = 0.035 -- 打ち下ろしで体が浮く高さ
BirdFlight.BOUT_MIN, BirdFlight.BOUT_MAX = 3, 5 -- 1回に羽ばたく回数
BirdFlight.BOUT_GAP_MIN, BirdFlight.BOUT_GAP_MAX = 5, 11 -- 羽ばたきと羽ばたきの間（秒）
BirdFlight.ARRIVE_BEATS = 6 -- 入ってくるときに羽ばたく回数

export type Bout = { at: number, beats: number }
export type Plan = {
	cx: number,
	cz: number,
	height: number,
	radius: number,
	turn: number, -- 回る向き（1 か -1）
	angle0: number, -- 輪に入る所の角度
	laps: number,
	approach: number,
	leave: number, -- 去るまっすぐの長さ（消えきるまで）
	speed: number,
	bouts: { Bout },
	-- 区切りの時刻（秒）
	tIn: number, -- 輪に入る
	tOut: number, -- 輪を出る
	total: number, -- 画面の外へ出て消える
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(s: number): number
	s = math.clamp(s, 0, 1)
	return s * s * (3 - 2 * s)
end

-- 注目点 (fx, fz) のまわりを回る1回の飛び方を決める。(awayX, awayZ) は去る向き（カメラから離れる向き。地図の上の向き）
function BirdFlight.plan(fx: number, fz: number, rand: () -> number, awayX: number?, awayZ: number?): Plan
	local B = BirdFlight
	local spreadA = rand() * math.pi * 2
	local spreadR = rand() * B.CENTER_SPREAD
	local radius = lerp(B.RADIUS_MIN, B.RADIUS_MAX, rand())
	local turn = if rand() < 0.5 then 1 else -1
	local angle0 = rand() * math.pi * 2
	local laps = lerp(B.LAPS_MIN, B.LAPS_MAX, rand())
	if awayX and awayZ and (awayX ~= 0 or awayZ ~= 0) then
		-- 輪を出る所の進む向き (-sin a, cos a)×turn が去る向きになるよう、周の数の端数を合わせる
		local aExit = math.atan2(-awayX * turn, awayZ * turn)
		local frac = ((aExit - angle0) * turn / (2 * math.pi)) % 1
		laps = math.floor(laps) + frac
		if laps < B.LAPS_MIN then
			laps += 1
		end
	end
	local speed = B.SPEED
	local tIn = B.APPROACH / speed
	local tOut = tIn + laps * 2 * math.pi * radius / speed
	local leave = (B.LEAVE_DELAY + B.FADE_OUT) * speed
	local total = tOut + B.LEAVE_DELAY + B.FADE_OUT
	-- 羽ばたき：入ってくるときに1回、輪の間はときどき、去るときに1回
	local bouts: { Bout } = { { at = 0, beats = B.ARRIVE_BEATS } }
	local t = tIn + lerp(B.BOUT_GAP_MIN, B.BOUT_GAP_MAX, rand()) * 0.5
	while t < tOut - 2 do
		table.insert(bouts, { at = t, beats = math.floor(lerp(B.BOUT_MIN, B.BOUT_MAX + 0.999, rand())) })
		t += lerp(B.BOUT_GAP_MIN, B.BOUT_GAP_MAX, rand())
	end
	table.insert(bouts, { at = tOut + 0.4, beats = B.BOUT_MIN })
	return {
		cx = fx + math.cos(spreadA) * spreadR,
		cz = fz + math.sin(spreadA) * spreadR,
		height = lerp(B.HEIGHT_MIN, B.HEIGHT_MAX, rand()),
		radius = radius,
		turn = turn,
		angle0 = angle0,
		laps = laps,
		approach = B.APPROACH,
		leave = leave,
		speed = speed,
		bouts = bouts,
		tIn = tIn,
		tOut = tOut,
		total = total,
	}
end

-- 輪の上の点と進む向き（角度 a）
local function onCircle(p: Plan, a: number): (number, number, number, number)
	local x = p.cx + math.cos(a) * p.radius
	local z = p.cz + math.sin(a) * p.radius
	local dx = -math.sin(a) * p.turn
	local dz = math.cos(a) * p.turn
	return x, z, dx, dz
end

-- t 秒の位置（地図の上からの高さ y）と進む向き (dx, dz)、輪の内側への傾きの強さ（0〜1）、輪の中心が左右どちらか（turn）
function BirdFlight.at(p: Plan, t: number): (number, number, number, number, number, number)
	local B = BirdFlight
	if t < p.tIn then
		-- まっすぐ入る（高い所から下りてくる）
		local x0, z0, dx, dz = onCircle(p, p.angle0)
		local back = (p.tIn - t) * p.speed
		local y = p.height + B.CLIMB * smooth(back / p.approach)
		local bank = 1 - smooth((p.tIn - t) / B.BANK_TIME)
		return x0 - dx * back, y, z0 - dz * back, dx, dz, bank
	elseif t <= p.tOut then
		local a = p.angle0 + p.turn * (t - p.tIn) * p.speed / p.radius
		local x, z, dx, dz = onCircle(p, a)
		local y = p.height + math.sin((t - p.tIn) * 0.45) * B.WAVE
		local bank = math.min(1, smooth((p.tOut - t) / B.BANK_TIME + 0.5))
		return x, y, z, dx, dz, bank
	else
		local a = p.angle0 + p.turn * p.laps * 2 * math.pi
		local x0, z0, dx, dz = onCircle(p, a)
		local fwd = (t - p.tOut) * p.speed
		local y = p.height + math.sin((p.tOut - p.tIn) * 0.45) * B.WAVE + B.CLIMB * smooth(fwd / p.leave)
		local bank = 1 - smooth((t - p.tOut) / B.BANK_TIME + 0.5)
		return x0 + dx * fwd, y, z0 + dz * fwd, dx, dz, math.max(0, bank)
	end
end

-- t 秒の見え方（0＝見えない、1＝見えている）。現れるときは少しずつ、去るときは輪を出て少ししてから薄くなって消える
function BirdFlight.fade(p: Plan, t: number): number
	local B = BirdFlight
	return smooth(t / B.FADE_IN) * (1 - smooth((t - p.tOut - B.LEAVE_DELAY) / B.FADE_OUT))
end

-- t 秒の翼の角度（付け根・翼の先。上げるほど正）と体の浮き
function BirdFlight.wings(p: Plan, t: number): (number, number, number)
	local B = BirdFlight
	-- 滑空：浅い V 字で、空気でわずかに揺れる
	local sway = math.sin(t * 1.7) * 0.6 + math.sin(t * 3.1 + 1.3) * 0.4
	local shoulder = B.GLIDE_UP + sway * B.GLIDE_SWAY
	local tip = B.GLIDE_TIP + sway * B.GLIDE_SWAY * 0.6
	local heave = 0
	for _, b in p.bouts do
		local ph = (t - b.at) * B.FLAP_HZ -- 何回目の羽ばたきか（小数）
		if ph >= 0 and ph < b.beats then
			-- はじめと終わりの半回で振れ幅を上げ下げする（急に動き出さない）
			local env = smooth(ph / 0.5) * smooth((b.beats - ph) / 0.5)
			local c = math.cos(ph * 2 * math.pi) -- 1＝いちばん上、-1＝いちばん下
			local ct = math.cos((ph - B.TIP_LAG) * 2 * math.pi)
			shoulder = lerp(shoulder, B.GLIDE_UP * 0.5 + c * B.FLAP_AMP, env)
			tip = lerp(tip, ct * B.TIP_AMP, env)
			-- 打ち下ろし（上から下へ）の間に体が浮く
			heave = math.max(0, -math.sin(ph * 2 * math.pi)) * B.HEAVE * env
			break
		end
	end
	return shoulder, tip, heave
end

return BirdFlight
