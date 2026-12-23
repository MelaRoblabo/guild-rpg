--!strict
-- 読み込み画面「写本」（D-482）から地図へ出たときの、街（ギルド）へ近づくカメラの道の数の部分。
--   地図の東の端の低い所から、日の差す窓（西）へ向かって飛び、ダンジョンの間を抜け、街を低く回り込んで、
--   いつもの「ギルドへ寄った構図」に着く。MapCamera.fly が使う。Lune でテストするので Roblox の API を使わない。
--   ここの値は画面の動きの値で、ゲームの数値ではない。

local FlightPlan = {}

-- t：秒、x・z：注目点（ギルドからのずれ）、d：注目点までの距離、pitch・yaw：度（yaw 90＝東から西を見る）
export type Key = { t: number, x: number, z: number, d: number, pitch: number, yaw: number }
export type Pose = { x: number, z: number, d: number, pitch: number, yaw: number }

FlightPlan.START = {
	{ t = 0, x = 42, z = 19, d = 58, pitch = 5, yaw = 86 },
	{ t = 1.4, x = 14, z = 14, d = 42, pitch = 5.5, yaw = 95 },
	{ t = 2.9, x = 0, z = 0, d = 26, pitch = 10, yaw = 102 },
	{ t = 4.4, x = 0, z = 0, d = 14, pitch = 20, yaw = 142 },
} :: { Key }
FlightPlan.TIME = 6.8 -- 着くまでの秒
-- 読み込みのあとに押したとき（近道）：街のすぐ手前から寄る
FlightPlan.NEAR = { t = 0, x = 5, z = 3, d = 46, pitch = 27, yaw = 166 } :: Key
FlightPlan.NEAR_TIME = 2
FlightPlan.END_YAW = 200 -- 着いたときの向き（はじめの俯瞰と同じ）

-- 着く構図（距離・角度）と、着いたあとの旋回の速さ（度／秒）を足した道。
-- 着く所の向きの速さを旋回に合わせるので、止まらずにそのまま回り続ける
function FlightPlan.keys(endDist: number, endPitch: number): { Key }
	local list = table.clone(FlightPlan.START)
	table.insert(list, { t = FlightPlan.TIME, x = 0, z = 0, d = endDist, pitch = endPitch, yaw = FlightPlan.END_YAW })
	return list
end

-- 近道の道（着く構図は同じ）
function FlightPlan.nearKeys(endDist: number, endPitch: number): { Key }
	return {
		FlightPlan.NEAR,
		{ t = FlightPlan.NEAR_TIME, x = 0, z = 0, d = endDist, pitch = endPitch, yaw = FlightPlan.END_YAW },
	}
end

-- i 番目の点での速さ：前後の区間の傾きから取る。向きが変わる所（傾きの符号が違う所）は 0 にして、行き過ぎない
local function slope(keys: { Key }, i: number, name: string, endVel: number): number
	local function seg(a: number): number
		local k0, k1 = keys[a] :: any, keys[a + 1] :: any
		return (k1[name] - k0[name]) / (k1.t - k0.t)
	end
	if i == #keys then
		return endVel
	elseif i == 1 then
		return seg(1) -- 飛び込んだ勢いのまま始まる
	end
	local a, b = seg(i - 1), seg(i)
	if a * b <= 0 then
		return 0
	end
	return 2 * a * b / (a + b)
end

function FlightPlan.at(keys: { Key }, t: number, endYawVel: number): Pose
	local n = #keys
	local time = math.clamp(t, keys[1].t, keys[n].t)
	local i = 1
	while i < n - 1 and time >= keys[i + 1].t do
		i += 1
	end
	local k0, k1 = keys[i], keys[i + 1]
	local h = k1.t - k0.t
	local u = (time - k0.t) / h
	local u2, u3 = u * u, u * u * u
	local function value(name: string): number
		local v = if name == "yaw" then endYawVel else 0
		return (2 * u3 - 3 * u2 + 1) * (k0 :: any)[name]
			+ (u3 - 2 * u2 + u) * h * slope(keys, i, name, v)
			+ (-2 * u3 + 3 * u2) * (k1 :: any)[name]
			+ (u3 - u2) * h * slope(keys, i + 1, name, v)
	end
	return { x = value("x"), z = value("z"), d = value("d"), pitch = value("pitch"), yaw = value("yaw") }
end

return FlightPlan
