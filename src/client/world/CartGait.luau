--!strict
-- 馬車の馬の歩様と車輪（D-358）。角度・高さを数で返すだけ（Roblox の部品は CartRig が動かす）。
--   - 移動中は速歩（2拍子）：対角の脚（左前と右後・右前と左後）がそろって出る。
--     脚の位相は時間ではなく「進んだ距離」で進めるので、速さが変わっても蹄が地面で滑らない。
--   - 地面に着いている間は進んだぶんだけ脚が後ろへ回り、離れたら持ち上げて前へ振り出す。
--   - 車輪は 回転角 ＝ 進んだ距離 ÷ 半径（滑らない）。
--   - キャンプ中（D-344）は待機：4本で立ち、左後ろ脚を休め、ときどき首を下げて草を食む。尾はときどき払う。
--   - 移動と待機は idle（0＝移動、1＝待機）で混ぜる。切り替えは CartGait.blend で少しずつ。
-- Lune でテストするので Roblox の API を使わない。

local CartGait = {}

-- 速歩の形（見た目の値。馬車の見本の大きさに合わせた：馬の体長 約1.9 スタッド）
CartGait.STRIDE = 0.96 -- 1周期で進む距離（スタッド）。1.6 スタッド/秒（D-343）で 0.6 秒に1周期
CartGait.DUTY = 0.45 -- 1周期のうち脚が地面に着いている割合（速歩）
CartGait.LIFT = 0.06 -- 振り出す脚を持ち上げる高さ（膝を畳む代わり）
CartGait.BOB = 0.016 -- 胴の上下（対角の脚が着くたびに沈む。1周期に2回）
CartGait.PITCH = math.rad(1.0) -- 胴の前後の揺れ
CartGait.NOD = math.rad(2) -- 首のうなずき（移動中）
CartGait.TAIL_SWAY = math.rad(5) -- 尾の左右の揺れ（いつも）
CartGait.TAIL_FLICK = math.rad(16) -- 尾を払う強さ（待機中）
-- 待機
CartGait.GRAZE_PERIOD = 9 -- 草を食む周期（秒）
CartGait.GRAZE_DOWN = 1.2 -- 首を下げる・上げるのにかかる秒
CartGait.GRAZE_HOLD = 3.3 -- 下げたままの秒
CartGait.GRAZE_NECK = math.rad(38) -- 首を下げる角度
CartGait.GRAZE_HEAD = math.rad(18) -- 頭をさらに下げる角度
CartGait.CHEW = math.rad(2.5) -- 草を噛む小さな動き
CartGait.REST_LEG = 10 -- 休める脚（左後ろ）を前へ出す角度（度）
CartGait.BLEND_TIME = 0.5 -- 移動と待機を切り替える秒

-- 脚ごとの位相のずれ（速歩：対角の脚がそろう）
CartGait.OFFSET = {
	LegFL = 0,
	LegHR = 0,
	LegFR = 0.5,
	LegHL = 0.5,
}

local function smooth(s: number): number
	local v = math.clamp(s, 0, 1)
	return v * v * (3 - 2 * v)
end

-- 振り幅（度）：地面に着いている間に蹄が進む距離（STRIDE × DUTY）を、脚の長さ len の振り子で後ろへ送る
function CartGait.amplitude(len: number): number
	local s = math.clamp(CartGait.STRIDE * CartGait.DUTY / (2 * len), 0, 1)
	return math.deg(math.asin(s))
end

-- 脚の角度（度。前へ振るほど正）と持ち上げる高さ。移動中のもの
function CartGait.leg(dist: number, offset: number, len: number): (number, number)
	local amp = CartGait.amplitude(len)
	local u = (dist / CartGait.STRIDE + offset) % 1
	if u < CartGait.DUTY then
		return amp * (1 - 2 * u / CartGait.DUTY), 0
	end
	local s = (u - CartGait.DUTY) / (1 - CartGait.DUTY)
	return -amp + 2 * amp * smooth(s), CartGait.LIFT * math.sin(math.pi * s)
end

-- 移動と待機を混ぜた脚の角度と持ち上げ。休める脚（左後ろ）だけ待機で前へ出す
function CartGait.legPose(name: string, dist: number, len: number, idle: number): (number, number)
	local ang, lift = CartGait.leg(dist, CartGait.OFFSET[name] or 0, len)
	local rest = if name == "LegHL" then CartGait.REST_LEG else 0
	return ang * (1 - idle) + rest * idle, lift * (1 - idle)
end

-- 胴の上下と前後の傾き
function CartGait.body(dist: number, idle: number): (number, number)
	local a = 4 * math.pi * dist / CartGait.STRIDE
	local w = 1 - idle
	return w * CartGait.BOB * math.cos(a), w * CartGait.PITCH * math.sin(a)
end

-- 草を食む度合い（0＝首を上げている、1＝下げている）。t は秒
function CartGait.graze(t: number): number
	local g = t % CartGait.GRAZE_PERIOD
	local d, h = CartGait.GRAZE_DOWN, CartGait.GRAZE_HOLD
	if g < d then
		return smooth(g / d)
	elseif g < d + h then
		return 1
	elseif g < d + h + d then
		return 1 - smooth((g - d - h) / d)
	end
	return 0
end

-- 首と頭の角度（ラジアン。下げるほど負）
function CartGait.neckHead(dist: number, t: number, idle: number): (number, number)
	local a = 4 * math.pi * dist / CartGait.STRIDE
	local g = idle * CartGait.graze(t)
	local neck = (1 - idle) * CartGait.NOD * math.sin(a + 0.6) - CartGait.GRAZE_NECK * g
	local head = -CartGait.GRAZE_HEAD * g - g * CartGait.CHEW * math.sin(t * 8)
	return neck, head
end

-- 尾の左右（ラジアン）と前後（ラジアン）
function CartGait.tail(dist: number, t: number, idle: number): (number, number)
	local flick = math.max(0, math.sin(t * 0.7)) ^ 6 * math.sin(t * 11)
	local side = CartGait.TAIL_SWAY * math.sin(t * 2.1) + idle * CartGait.TAIL_FLICK * flick
	local a = 4 * math.pi * dist / CartGait.STRIDE
	return side, (1 - idle) * math.rad(3) * math.sin(a)
end

-- 車輪の回転角（ラジアン）。進む向き（+X）に転がる向き
function CartGait.wheel(dist: number, radius: number): number
	return -dist / radius
end

-- 行き・帰りを通した、ギルドを出てから進んだ距離。along は道の上の位置（0＝ギルド、1＝ダンジョン）
function CartGait.distance(along: number, returning: boolean, length: number): number
	local a = math.clamp(along, 0, 1)
	return if returning then length * (2 - a) else length * a
end

-- 待機の度合いを target へ dt 秒ぶん近づける
function CartGait.blend(current: number, target: number, dt: number): number
	local step = dt / CartGait.BLEND_TIME
	if current < target then
		return math.min(target, current + step)
	end
	return math.max(target, current - step)
end

return CartGait
