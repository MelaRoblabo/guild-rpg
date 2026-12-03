--!strict
-- 道の途中のキャンプ（D-344）の段取り（D-362）。キャンプが始まってからの秒から、場面ごとの進み（0〜1）を返すだけ
-- （Roblox の部品は hub/CampRig が動かす）。
--   - 組み立て（馬車が止まる → 骨組み → 布 → 薪 → 石の囲い → 火がつく）と片付け（火が消える → 後片付け → テントを畳む →
--     馬車が動き出す）の長さは決まっている。キャンプが長いと、真ん中の料理の時間だけが伸びる。
--   - キャンプが組み立てと片付けの合計より短いときは、全体を同じ割合で縮める。
--   - 経過の秒から計算するので、途中から見ても（入り直し・ほかの画面から戻る）同じ場面が出る。
-- Lune でテストするので Roblox の API を使わない。

local CampTimeline = {}

-- 場面の秒（見た目の値。ゲームの数値ではない）
CampTimeline.SETUP = {
	{ "stop", 0.5 }, -- 馬車が止まる（馬は速歩から待機へ：D-358）
	{ "poles", 2.5 }, -- テントの骨組みが起き上がる
	{ "canvas", 2.5 }, -- 布が棟から下りて張られる
	{ "logs", 2 }, -- 薪が1本ずつ落ちて組み上がる
	{ "stones", 1.5 }, -- 石が順に置かれて輪になる
	{ "ignite", 1 }, -- 火花のあと炎が大きくなる
}
CampTimeline.TEARDOWN = {
	{ "out", 1.5 }, -- 火が小さくなり、煙が残る
	{ "clean", 1.5 }, -- 鍋・三脚・薪・石を片付ける
	{ "strike", 2.5 }, -- 布を畳み、骨組みを倒す
	{ "go", 0.5 }, -- 馬車が動き出す（待機から速歩へ）
}
CampTimeline.DONE = 1.5 -- 料理の最後の「完成」（器が弾んで湯気が立つ）

local function total(list: { { any } }): number
	local s = 0
	for _, x in list do
		s += x[2]
	end
	return s
end

local SETUP_TOTAL = total(CampTimeline.SETUP)
local TEARDOWN_TOTAL = total(CampTimeline.TEARDOWN)

export type Window = { from: number, to: number }

-- 場面ごとの時間（キャンプが始まってからの秒）。cook は料理（完成を含む）、done は料理の最後の完成の部分
function CampTimeline.windows(campSeconds: number): { [string]: Window }
	local T = math.max(campSeconds, 0)
	local fixed = SETUP_TOTAL + TEARDOWN_TOTAL
	local k = if T < fixed then T / fixed else 1
	local w: { [string]: Window } = {}
	local t = 0
	for _, s in CampTimeline.SETUP do
		w[s[1]] = { from = t, to = t + s[2] * k }
		t += s[2] * k
	end
	local cookEnd = T - TEARDOWN_TOTAL * k
	w.cook = { from = t, to = cookEnd }
	w.done = { from = math.max(t, cookEnd - CampTimeline.DONE * k), to = cookEnd }
	t = cookEnd
	for _, s in CampTimeline.TEARDOWN do
		w[s[1]] = { from = t, to = t + s[2] * k }
		t += s[2] * k
	end
	return w
end

local function progress(win: Window, t: number): number
	if t >= win.to then
		return 1
	end
	if t <= win.from or win.to <= win.from then
		return 0
	end
	return (t - win.from) / (win.to - win.from)
end

-- elapsed 秒たったときの場面ごとの進み（0＝まだ、1＝済んだ）
function CampTimeline.at(elapsed: number, campSeconds: number): { [string]: number }
	local p: { [string]: number } = {}
	for name, win in CampTimeline.windows(campSeconds) do
		p[name] = progress(win, elapsed)
	end
	return p
end

-- 遠征の記録（core の Expedition.Log）と今の時刻から、キャンプが始まってからの秒とキャンプの秒。キャンプ中でなければ nil
-- （Expedition.legAlong と同じく、片道の動く時間の半分を走ったところで止まる）
function CampTimeline.elapsed(log: any, now: number): (number?, number)
	local camp = log and log.campSeconds or 0
	if camp <= 0 then
		return nil, 0
	end
	local travel = log.travelSeconds
	local c = math.min(camp, travel)
	local half = (travel - c) / 2
	local t = now - log.departAt
	local legT: number? = nil
	if t >= 0 and t < travel then
		legT = t
	else
		local back = t - (travel + log.replaySeconds)
		if back >= 0 and t < log.totalSeconds then
			legT = back
		end
	end
	if legT == nil or legT < half or legT >= half + c then
		return nil, c
	end
	return legT - half, c
end

-- なめらかな出入り（見た目用）
function CampTimeline.easeOut(x: number): number
	local v = math.clamp(x, 0, 1)
	return 1 - (1 - v) ^ 3
end

-- 少し行き過ぎて戻る（落ちて弾む・起き上がって止まる）
function CampTimeline.easeBack(x: number): number
	local v = math.clamp(x, 0, 1)
	local c = 1.7
	return 1 + (c + 1) * (v - 1) ^ 3 + c * (v - 1) ^ 2
end

return CampTimeline
