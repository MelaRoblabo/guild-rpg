--!strict
-- 馬車の道案内をする妖精の光（CartRoute。D-491）の飛び方。Roblox API を使わない純粋な処理（Lune でテストする）。
-- 距離はどれも「進む向きに、道の始まりから何スタッドか」（行きはギルド、帰りは行き先が始まり）。

local RoutePlan = {}

RoutePlan.CLEAR = 1.8 -- 馬車のこれだけ先から飛び始める
RoutePlan.SPEED = 6 -- 妖精の速さ（スタッド／秒。馬車は 1.6）
RoutePlan.FADE = 0.6 -- 現れる・消えるのにかかる秒
RoutePlan.REST = 0.8 -- 着いて消えてから、また馬車の先に現れるまでの秒

-- at：今いる所、shown：見えている度合い（0〜1）、rest：休む残りの秒
export type Wisp = { at: number, shown: number, rest: number }

function RoutePlan.new(): Wisp
	return { at = -1, shown = 0, rest = 0 }
end

-- 同じ道に何台いても案内は1つ：いちばん後ろの馬車の先から（ほかの馬車の道も含まれる）
function RoutePlan.start(cartAts: { number }): number
	local least = math.huge
	for _, at in cartAts do
		least = math.min(least, at)
	end
	return least + RoutePlan.CLEAR
end

-- 1フレーム進める。戻り値は、馬車の先に現れ直したか（尾を切る合図）
function RoutePlan.step(w: Wisp, start: number, length: number, dt: number): boolean
	if start >= length then -- もう着く（案内する道がない）
		w.shown = math.max(0, w.shown - dt / RoutePlan.FADE)
		return false
	end
	if w.rest > 0 then
		w.rest -= dt
		if w.rest > 0 then
			return false
		end
		w.at = -1
	end
	if w.at < 0 then
		w.at = start
		w.shown = 0
		w.rest = 0
		return true
	end
	w.at = math.min(length, math.max(w.at, start) + RoutePlan.SPEED * dt)
	if w.at >= length then
		w.shown = math.max(0, w.shown - dt / RoutePlan.FADE)
		if w.shown <= 0 then
			w.rest = RoutePlan.REST
		end
	else
		w.shown = math.min(1, w.shown + dt / RoutePlan.FADE)
	end
	return false
end

-- ふわふわ飛ぶ揺れ：道の横へのずれと、地図からの高さ
function RoutePlan.sway(at: number, clock: number): (number, number)
	return math.sin(at * 0.75) * 0.6 + math.sin(clock * 1.7) * 0.15, 1.3 + math.sin(at * 1.15 + 1) * 0.35
end

return RoutePlan
