--!strict
-- 他のプレイヤーの馬車の位置とまとめ方（D-026・D-108・D-127・D-213 ⑮、11章（システム）§6.1）。純粋な関数（Lune でテストする）。
--   position：公開情報（departAt・travelSeconds・totalSeconds）と今の時刻から、
--     行き（moving、along 0→1）・ダンジョンの中（exploring、along 1）・帰り（returning、along 1→0）。帰ったら nil。
--   cluster：近くに重なる馬車を1つにまとめる（「＋3」：D-127）。並びの最初の馬車の位置に置く。

local OtherCarts = {}

export type Pos = { state: "moving" | "exploring" | "returning", along: number, camping: boolean? }

-- D-344：片道 travel 秒のうち camp 秒は道の真ん中で止まる（core の Expedition.legAlong と同じ。Lune でテストするので複製）
local function legAlong(t: number, travel: number, camp: number?): (number, boolean)
	local c = math.clamp(camp or 0, 0, travel)
	local move = travel - c
	if c <= 0 or move <= 0 then
		if move <= 0 and c > 0 then
			return 0.5, t < travel
		end
		return math.clamp(t / math.max(travel, 1e-9), 0, 1), false
	end
	local half = move / 2
	if t < half then
		return t / move, false
	elseif t < half + c then
		return 0.5, true
	end
	return math.clamp((t - c) / move, 0, 1), false
end

function OtherCarts.position(p: any, now: number): Pos?
	local t = now - p.departAt
	local travel = math.max(p.travelSeconds, 1)
	if t >= p.totalSeconds then
		return nil
	end
	if t < travel then
		local along, camping = legAlong(math.max(t, 0), travel, p.campSeconds)
		return { state = "moving", along = along, camping = camping or nil }
	end
	local backFrom = p.totalSeconds - travel
	if t < backFrom then
		return { state = "exploring", along = 1 }
	end
	local along, camping = legAlong(t - backFrom, travel, p.campSeconds)
	return { state = "returning", along = 1 - along, camping = camping or nil }
end

export type Point = { x: number, y: number, key: any }
export type Group = { x: number, y: number, keys: { any } }

-- points の順に見て、すでにあるまとまりの中心から radius 以内なら同じまとまりへ入れる
function OtherCarts.cluster(points: { Point }, radius: number): { Group }
	local groups: { Group } = {}
	for _, p in points do
		local joined = false
		for _, g in groups do
			local dx, dy = p.x - g.x, p.y - g.y
			if dx * dx + dy * dy <= radius * radius then
				table.insert(g.keys, p.key)
				joined = true
				break
			end
		end
		if not joined then
			table.insert(groups, { x = p.x, y = p.y, keys = { p.key } })
		end
	end
	return groups
end

return OtherCarts
