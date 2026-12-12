--!strict
-- マップの賑やかし（D-429）：V 字に並んで地図の上を渡っていくガンの群れ。位置・向き・翼の角度を数で返すだけ
-- （Roblox の部品は BirdRig が動かす）。
--   - 群れは見ている所（注目点）の近くを通るまっすぐな道で、遠くから入って反対側へ抜ける。入るときは少しずつ見えてきて、
--     抜けるときは薄くなって消える。
--   - 並びは先頭の1羽から左右へ斜め後ろに伸びる V 字。左右の長さは群れごとに違い、1羽ずつ前後・左右・上下にゆっくり揺れて、
--     並びが少しずつ崩れては戻る。
--   - 翼はずっと羽ばたく（ガンは滑空より羽ばたいて渡る）。1羽ずつ羽ばたきの速さと拍がずれる。
-- 乱数は呼ぶ側が rand（0〜1 を返す関数）で渡す。Lune でテストするので Roblox の API を使わない。

local GooseFlock = {}

-- 見た目の値（地図の上の大きさ：ガンの翼の幅 1.5 スタッド）
GooseFlock.COUNT_MIN, GooseFlock.COUNT_MAX = 7, 13
GooseFlock.SPEED = 4.2 -- 飛ぶ速さ（スタッド／秒。鷹より速くまっすぐ）
GooseFlock.REACH = 42 -- 注目点から入る所・抜ける所までの長さ
GooseFlock.OFFSET = 8 -- 通り道を注目点からずらす幅
-- 地図からの高さ。ピントは地図の面に合わせてある（MapAmbience の被写界深度）ので、面の近くを飛ぶ。模型の上は Wildlife が持ち上げる
GooseFlock.HEIGHT_MIN, GooseFlock.HEIGHT_MAX = 4.5, 6
GooseFlock.GAP = 1.5 -- V 字の隣どうしの間（斜めの長さ）
GooseFlock.V_ANGLE = math.rad(34) -- V 字の開き（進む向きからの角度）
GooseFlock.WOBBLE = 0.22 -- 1羽ずつの揺れ（前後・左右）
GooseFlock.BOB = 0.12 -- 上下の揺れ
GooseFlock.WOBBLE_HZ = 0.12
GooseFlock.FADE = 2.5 -- 入る・抜けるときに薄くする秒
-- 翼
GooseFlock.FLAP_HZ = 2.8
GooseFlock.FLAP_SPREAD = 0.08 -- 羽ばたきの速さの違い（±割合）
GooseFlock.FLAP_AMP = math.rad(32)
GooseFlock.FLAP_UP = math.rad(4) -- 羽ばたきの真ん中を少し上へ
-- 翼の先は曲げない（模型の分け方が翼の前後で割れたので、付け根と先を一緒に回す）
GooseFlock.TIP_AMP = 0
GooseFlock.TIP_LAG = 0.14
GooseFlock.HEAVE = 0.03

export type Goose = {
	back: number, -- 先頭から後ろへの距離
	side: number, -- 右（+）・左（-）への距離
	rise: number,
	hz: number,
	phase: number,
	wob: number, -- 揺れの拍
}

export type Flock = {
	x0: number, -- 先頭の出発点
	z0: number,
	dx: number, -- 進む向き（長さ1）
	dz: number,
	height: number,
	length: number, -- 出てから消えるまでの秒
	geese: { Goose },
}

local function between(rand: () -> number, a: number, b: number): number
	return a + (b - a) * rand()
end

-- fx, fz は注目点
function GooseFlock.plan(fx: number, fz: number, rand: () -> number): Flock
	local G = GooseFlock
	local a = rand() * math.pi * 2
	local dx, dz = math.cos(a), math.sin(a)
	local off = (rand() * 2 - 1) * G.OFFSET
	local cx, cz = fx - dz * off, fz + dx * off
	local n = math.floor(between(rand, G.COUNT_MIN, G.COUNT_MAX + 0.999))
	-- 左右の数（先頭を除く）を少し片寄らせる
	local rest = n - 1
	local right = math.floor(rest / 2 + 0.5 + (rand() * 2 - 1) * rest * 0.2)
	right = math.clamp(right, 1, rest - 1)
	local geese: { Goose } = {}
	local function add(back: number, side: number)
		table.insert(geese, {
			back = back,
			side = side,
			rise = (rand() * 2 - 1) * 0.15,
			hz = G.FLAP_HZ * (1 + (rand() * 2 - 1) * G.FLAP_SPREAD),
			phase = rand(),
			wob = rand() * math.pi * 2,
		})
	end
	add(0, 0)
	local cb, sb = math.cos(G.V_ANGLE), math.sin(G.V_ANGLE)
	for i = 1, right do
		add(i * G.GAP * cb, i * G.GAP * sb)
	end
	for i = 1, rest - right do
		add(i * G.GAP * cb, -i * G.GAP * sb)
	end
	local tail = math.max(right, rest - right) * G.GAP * cb
	return {
		x0 = cx - dx * G.REACH,
		z0 = cz - dz * G.REACH,
		dx = dx,
		dz = dz,
		height = between(rand, G.HEIGHT_MIN, G.HEIGHT_MAX),
		length = (2 * G.REACH + tail) / G.SPEED,
		geese = geese,
	}
end

-- t 秒の i 番目のガンの位置（x, 地図からの高さ, z）・見え方（0〜1）
function GooseFlock.at(f: Flock, i: number, t: number): (number, number, number, number)
	local G = GooseFlock
	local g = f.geese[i]
	local d = t * G.SPEED
	local w = t * G.WOBBLE_HZ * math.pi * 2 + g.wob
	local back = g.back + math.sin(w) * G.WOBBLE
	local side = g.side + math.sin(w * 0.77 + 1.3) * G.WOBBLE
	-- 右は進む向きを地図の上で右へ90°回した向き
	local rx, rz = -f.dz, f.dx
	local x = f.x0 + f.dx * (d - back) + rx * side
	local z = f.z0 + f.dz * (d - back) + rz * side
	local y = f.height + g.rise + math.sin(w * 1.31 + 0.4) * G.BOB
	-- 見え方は1羽ずつ、自分が入ってから・抜けるまでで決める
	local own = t - g.back / G.SPEED -- この1羽が入ってからの秒
	local shown = math.clamp(math.min(own, 2 * G.REACH / G.SPEED - own) / G.FADE, 0, 1)
	return x, y, z, shown
end

-- t 秒の i 番目のガンの翼（付け根・先の角度、体の浮き）
function GooseFlock.wings(f: Flock, i: number, t: number): (number, number, number)
	local G = GooseFlock
	local g = f.geese[i]
	local ph = t * g.hz + g.phase
	local c = math.cos(ph * 2 * math.pi)
	local ct = math.cos((ph - G.TIP_LAG) * 2 * math.pi)
	local heave = math.max(0, -math.sin(ph * 2 * math.pi)) * G.HEAVE
	return G.FLAP_UP + c * G.FLAP_AMP, ct * G.TIP_AMP, heave
end

return GooseFlock
