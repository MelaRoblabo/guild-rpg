--!strict
-- マップの賑やかし（D-429）：地図の上空を流れる雲。雲の「影」が地図を風下へ横切る道すじを数で返すだけ
-- （雲そのものは、影から太陽の方へ上った所に CloudShadows が置く）。
--   - 影は地図の風上の外から入り、地図を渡って風下の外へ抜ける。入る前と抜けたあとに雲を薄くして出し入れする
--     （雲が薄いと影が消えるので、薄くするのは影が地図の外にいる間だけ）。
--   - 1つの雲は、大きさ・向き・高さの違う「かたまり」を PUFFS 個寄せて作る（同じ模型でも毎回ちがう形になる）。
--     かたまりは少しずつ違う速さで流れ、横にもゆっくり揺れ、それぞれ回るので、渡るうちに雲の形がゆっくり崩れて変わる。
-- Lune でテストするので Roblox の API を使わない。

local CloudDrift = {}

CloudDrift.WIND_YAW = math.rad(32) -- 風下の向き（地図の上で、+X を 0 として左回り）
CloudDrift.SPEED = 0.9 -- 流れる速さ（スタッド／秒）
CloudDrift.SIZE_MIN, CloudDrift.SIZE_MAX = 18, 30 -- 雲全体の幅（スタッド。夕方の低い日差しで影は約3倍に伸びる）
-- 地図からの高さ。夕方の低い日差し（高さ約20°）では、雲は影から高さの約2.7倍だけ太陽の方へ離れて浮かぶので、
-- 部屋の壁（380）の内側で見えるように低めにする。カメラは影から雲より近いので、雲が地図を隠すことはない
CloudDrift.HEIGHT_MIN, CloudDrift.HEIGHT_MAX = 70, 95
CloudDrift.LANE = 0.8 -- 地図の幅のうち、影の通る筋を選ぶ範囲（端を通る雲は少なくする）
CloudDrift.FADE = 8 -- 出し入れで薄くする秒
-- かたまり
CloudDrift.PUFFS_MIN, CloudDrift.PUFFS_MAX = 3, 6
CloudDrift.PUFF_SIZE_MIN, CloudDrift.PUFF_SIZE_MAX = 0.4, 0.75 -- 雲全体の幅に対する、かたまりの幅
CloudDrift.PUFF_SPREAD_ALONG = 0.45 -- かたまりを寄せる広さ（雲全体の幅に対して。風の向きに長め）
CloudDrift.PUFF_SPREAD_ACROSS = 0.28
CloudDrift.PUFF_RISE = 0.12 -- 高さのばらつき（雲全体の幅に対して）
CloudDrift.PUFF_SPEED = 0.05 -- かたまりごとの速さの違い（±割合。渡りきるまでに 10 スタッドほどずれる）
CloudDrift.SWAY = 0.12 -- 横の揺れ（雲全体の幅に対して）
CloudDrift.SWAY_HZ_MIN, CloudDrift.SWAY_HZ_MAX = 0.004, 0.012 -- 揺れの速さ（1秒あたりの往復）
CloudDrift.SPIN = math.rad(1.5) -- かたまりが回る速さ（度／秒の最大）

export type Puff = {
	along: number, -- 雲の真ん中からの位置（風の向き・その直角の向き）
	across: number,
	rise: number, -- 雲の高さからの上下
	size: number, -- 幅（スタッド）
	speed: number, -- 速さの違い（割合）
	sway: number, -- 横の揺れの幅（スタッド）
	swayHz: number,
	phase: number,
	yaw: number,
	spin: number,
}

export type Cloud = {
	x0: number, -- 影の出発点（地図の真ん中から）
	z0: number,
	dx: number, -- 進む向き（長さ1）
	dz: number,
	length: number, -- 出てから消えるまでの秒
	size: number,
	height: number,
	puffs: { Puff },
}

local function between(rand: () -> number, a: number, b: number): number
	return a + (b - a) * rand()
end

-- half は地図の半分の幅。through を渡すと、影の通り道がその点（地図の真ん中から）を通るようにし、
-- 返す2つ目の値はそこに着く秒
function CloudDrift.plan(rand: () -> number, half: number, through: { x: number, z: number }?): (Cloud, number)
	local D = CloudDrift
	local dx, dz = math.cos(D.WIND_YAW), -math.sin(D.WIND_YAW)
	local size = between(rand, D.SIZE_MIN, D.SIZE_MAX)
	-- 風に直角な向き
	local sx, sz = -dz, dx
	local lane
	if through then
		lane = through.x * sx + through.z * sz
	else
		lane = (rand() * 2 - 1) * half * D.LANE
	end
	-- 地図（外接円）の外から外まで。かたまりの広がりと、速さの違いでずれる分も見込む
	local reach = half * math.sqrt(2) + size * 1.5
	local length = 2 * reach / D.SPEED
	reach += D.SPEED * D.PUFF_SPEED * length
	length = 2 * reach / D.SPEED
	local x0, z0 = sx * lane - dx * reach, sz * lane - dz * reach
	local puffs: { Puff } = {}
	local n = math.floor(between(rand, D.PUFFS_MIN, D.PUFFS_MAX + 0.999))
	for i = 1, n do
		-- 最初のかたまりは真ん中で大きく、あとは周りに小さめに
		local k = if i == 1 then 0 else 1
		table.insert(puffs, {
			along = (rand() * 2 - 1) * size * D.PUFF_SPREAD_ALONG * k,
			across = (rand() * 2 - 1) * size * D.PUFF_SPREAD_ACROSS * k,
			rise = (rand() * 2 - 1) * size * D.PUFF_RISE * k,
			size = size * (if i == 1 then D.PUFF_SIZE_MAX else between(rand, D.PUFF_SIZE_MIN, D.PUFF_SIZE_MAX)),
			speed = (rand() * 2 - 1) * D.PUFF_SPEED,
			sway = (rand() * 2 - 1) * size * D.SWAY,
			swayHz = between(rand, D.SWAY_HZ_MIN, D.SWAY_HZ_MAX),
			phase = rand() * math.pi * 2,
			yaw = rand() * math.pi * 2,
			spin = (rand() * 2 - 1) * D.SPIN,
		})
	end
	local cloud: Cloud = {
		x0 = x0,
		z0 = z0,
		dx = dx,
		dz = dz,
		length = length,
		size = size,
		height = between(rand, D.HEIGHT_MIN, D.HEIGHT_MAX),
		puffs = puffs,
	}
	local at = 0
	if through then
		at = ((through.x - x0) * dx + (through.z - z0) * dz) / D.SPEED
	end
	return cloud, at
end

-- t 秒の雲全体の影の中心（地図の真ん中から）と見え方（0〜1）
function CloudDrift.at(c: Cloud, t: number): (number, number, number)
	local D = CloudDrift
	local d = t * D.SPEED
	local shown = math.clamp(math.min(t, c.length - t) / D.FADE, 0, 1)
	return c.x0 + c.dx * d, c.z0 + c.dz * d, shown
end

-- t 秒の i 番目のかたまりの影の中心（地図の真ん中から）・雲の高さからの上下・向き
function CloudDrift.puff(c: Cloud, i: number, t: number): (number, number, number, number)
	local p = c.puffs[i]
	local half = c.length / 2 -- 地図の真ん中を通るころに、決めた並びになる（速さの違いは真ん中からのずれ）
	local along = p.along + CloudDrift.SPEED * p.speed * (t - half)
	local across = p.across + p.sway * math.sin(t * p.swayHz * math.pi * 2 + p.phase)
	local x, z = CloudDrift.at(c, t)
	local sx, sz = -c.dz, c.dx
	return x + c.dx * along + sx * across, z + c.dz * along + sz * across, p.rise, p.yaw + p.spin * t
end

return CloudDrift
