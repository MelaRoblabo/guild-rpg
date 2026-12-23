--!strict
-- 読み込み画面「写本」（Book：D-482）の数の部分：物語の進み・起き上がる紙の角度・組み紐の形・終わりの時間割。
-- 画面は Book（init.luau・Stage.luau）が作る。Lune でテストするので Roblox の API を使わない。
-- ここの値は画面の動きの値で、ゲームの数値ではない。

local BookPlan = {}

-- 時間（秒）
BookPlan.COVER = 1.5 -- 閉じた表紙と題名を見せる
BookPlan.OPEN = 1.3 -- 表紙が開く
BookPlan.STORY_MIN = 4.6 -- 物語（紙の世界が立ち上がり、組み紐が金になる）にかける最短の秒

-- 終わり（組み紐が閉じてから）
BookPlan.WAVE = 0.55 -- 金の光が本の上を広がる
BookPlan.DIVE_AT = 0.35 -- 紙の世界の上を、朝日へ向かって飛び始める
BookPlan.CUT = 2.1 -- 本物の地図へ切り替える（光が画面を満たしている間）
BookPlan.GLOW_IN = 0.3 -- 光が満ちるまで
BookPlan.GLOW_HOLD = 0.1 -- 満ちたまま（切り替えの1〜2コマを隠す）
BookPlan.GLOW_OUT = 0.9 -- 光が引く
-- 地図に出たあと：カメラが街へ近づく間は画面の部品を隠し、上下に帯を出す。着いたら帯が引いて部品が現れる
BookPlan.LAND_MAX = 9 -- 着いた合図が来なくても、切り替えからこの秒で部品を戻す
BookPlan.BARS = 0.55 -- 帯が引く秒
BookPlan.BAR = 0.11 -- 帯の太さ（画面の高さに対して）

-- 読み終わったあとに押したとき（近道：D-506）。どこで押しても、金の光で包んでから街の近くへつなぐ
BookPlan.SKIP_IN = 0.45 -- 本の途中：紙の世界へ吸い込まれながら光が満ちるまで
BookPlan.WIPE_IN = 0.3 -- 地図の上を飛ぶ途中：光が満ちるまで（満ちたら街の近くへ移る）
BookPlan.WIPE_HOLD = 0.08
BookPlan.WIPE_OUT = 0.8
BookPlan.WIPE_UNTIL = 4.2 -- 切り替えからこの秒を過ぎて押したら、もう街の近くなので光で包まず早送りにする

function BookPlan.clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

function BookPlan.smooth(a: number, b: number, x: number): number
	local v = math.clamp((x - a) / (b - a), 0, 1)
	return v * v * (3 - 2 * v)
end

function BookPlan.easeOut(x: number): number
	local v = math.clamp(x, 0, 1)
	return 1 - (1 - v) ^ 3
end

function BookPlan.easeInOut(x: number): number
	local v = math.clamp(x, 0, 1)
	return if v < 0.5 then 4 * v * v * v else 1 - (-2 * v + 2) ^ 3 / 2
end

-- 少し行き過ぎて戻る（紙が起き上がって止まる）
function BookPlan.easeBack(x: number): number
	local v = math.clamp(x, 0, 1) - 1
	local c = 1.9
	return 1 + (c + 1) * v * v * v + c * v * v
end

-- 物語の進み（0〜1）。本当の進み具合 target を追い越さず、最短の秒より速くは進まない
function BookPlan.story(s: number, target: number, dt: number): number
	local rate = 1 / BookPlan.STORY_MIN
	return math.clamp(math.max(s, math.min(target, s + rate * dt)), 0, 1)
end

-- 組み紐：2本のひもが交わりながら進む。u は進んだ長さ（0〜halfs。1 ごとに1回交わる）。
-- 返すのは、道の真ん中からの横のずれ（-1〜1）と、下をくぐる所か（くぐる所は描かず、編んで見せる）
BookPlan.GAP = 0.2
function BookPlan.braid(strand: number, u: number): (number, boolean)
	local side = if strand == 1 then 1 else -1
	local k = math.floor(u + 0.5)
	local near = math.abs(u - k) < BookPlan.GAP
	local under = near and (k % 2 == (if strand == 1 then 0 else 1))
	return side * math.sin(u * math.pi), under
end

-- 縁飾りの道（本の右半分）：奥の真ん中 → 右奥の角 → 右手前の角 → 手前の真ん中。角は丸い。
-- d は奥の真ん中からの長さ。返すのは位置（x, z）と外向き（nx, nz）
function BookPlan.borderLength(hx: number, hz: number, r: number): number
	return 2 * (hx - r) + 2 * (hz - r) + math.pi * r
end
function BookPlan.border(d: number, hx: number, hz: number, r: number): (number, number, number, number)
	local a = hx - r
	local q = math.pi * r / 2
	local b = 2 * (hz - r)
	if d <= a then
		return d, -hz, 0, -1
	elseif d <= a + q then
		local th = (d - a) / r
		return a + r * math.sin(th), -hz + r - r * math.cos(th), math.sin(th), -math.cos(th)
	elseif d <= a + q + b then
		return hx, -hz + r + (d - a - q), 1, 0
	elseif d <= a + 2 * q + b then
		local th = (d - a - q - b) / r
		return a + r * math.cos(th), hz - r + r * math.sin(th), math.cos(th), math.sin(th)
	end
	return math.max(0, a - (d - a - 2 * q - b)), hz, 0, 1
end

-- 光の幕の濃さ（組み紐が閉じてから o 秒）
function BookPlan.glow(o: number): number
	local P = BookPlan
	if o < P.CUT then
		local k = P.clamp01((o - (P.CUT - P.GLOW_IN)) / (P.GLOW_IN - 0.05))
		return k * k
	end
	return 1 - P.smooth(P.CUT + P.GLOW_HOLD, P.CUT + P.GLOW_HOLD + P.GLOW_OUT, o)
end

-- 本の途中で押したときの光の濃さと吸い込まれ具合（押してから x 秒。0〜1）
function BookPlan.skip(x: number): number
	local k = BookPlan.clamp01(x / (BookPlan.SKIP_IN - 0.05))
	return k * k
end

-- 地図の上を飛ぶ途中で押したときの光の濃さ（押してから x 秒）
function BookPlan.wipe(x: number): number
	local P = BookPlan
	if x < P.WIPE_IN then
		return P.smooth(0, P.WIPE_IN - 0.04, x)
	end
	return 1 - P.smooth(P.WIPE_IN + P.WIPE_HOLD, P.WIPE_IN + P.WIPE_HOLD + P.WIPE_OUT, x)
end

return BookPlan
