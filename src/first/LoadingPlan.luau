--!strict
-- 読み込み画面（D-431）の数の部分：進み具合・目盛りの数・針の揺れ・終わりの動きの時間割。
-- 画面は ReplicatedFirst の Loading（init.client.luau）が作る。Lune でテストするので Roblox の API を使わない。
-- ここの値は画面の動きの値で、ゲームの数値ではない（D-431）。

local LoadingPlan = {}

LoadingPlan.TICKS = 64 -- 外周の目盛りの数（8つごとに長い目盛り）
LoadingPlan.MAJOR_EVERY = 8

-- 進み具合の内訳（合わせて 1）
LoadingPlan.BOOT = 0.12 -- ゲームの読み込み（game.Loaded）が終わるまで
LoadingPlan.CLIENT = 0.3 -- 画面のプログラムが立ち上がるまで（ここから Main が知らせる）
LoadingPlan.ASSETS = 0.55 -- 地図・模型・画面の絵の読み込み
LoadingPlan.DATA = 0.15 -- セーブ（今の状態）の受け取り

LoadingPlan.RATE = 5 -- 見せる進み具合が本当の値へ寄る速さ（1秒あたり）
LoadingPlan.CREEP = 0.012 -- 本当の値が止まっている間も、次の段の手前までゆっくり進める量（1秒あたり）
LoadingPlan.FILL_RATE = 14 -- 読み終わったあと、残りの目盛りを一気に灯す速さ

-- 終わりの動き（秒）。合図（LoadReady）から数える
LoadingPlan.LOCK = 0.4 -- 目盛りが全部灯り、針が北で止まるまで
LoadingPlan.CLEAR = 0.35 -- 羅針盤のガラスが澄んで、真ん中から地図が見える
LoadingPlan.OPEN = 0.8 -- 窓が画面いっぱいへ広がる
LoadingPlan.CLEAR_SHARE = 0.9 -- 澄み終わったときの窓の直径（羅針盤の直径に対して。縁の目盛りの内側）
LoadingPlan.OVERSHOOT = 1.15 -- 開き終わりの窓の直径（画面の対角に対して）

-- 本当の進み具合（Main が知らせる。0〜1）
function LoadingPlan.progress(assetsDone: number, assetsTotal: number, hasData: boolean): number
	local a = if assetsTotal > 0 then math.clamp(assetsDone / assetsTotal, 0, 1) else 1
	return LoadingPlan.CLIENT + LoadingPlan.ASSETS * a + LoadingPlan.DATA * (if hasData then 1 else 0)
end

-- 見せる進み具合：本当の値へなめらかに寄せる。止まっていても ceiling の手前まではゆっくり進める。戻らない
function LoadingPlan.approach(shown: number, target: number, ceiling: number, dt: number): number
	local s = shown
	if target > s then
		s += (target - s) * (1 - math.exp(-dt * LoadingPlan.RATE))
	end
	local cap = math.max(target, ceiling - 0.02)
	if s < cap then
		s = math.min(cap, s + LoadingPlan.CREEP * dt)
	end
	return math.clamp(math.max(s, shown), 0, 1)
end

-- 読み終わったあと：残りを速く満たす
function LoadingPlan.fill(shown: number, dt: number): number
	return math.min(1, shown + (1 - shown) * (1 - math.exp(-dt * LoadingPlan.FILL_RATE)) + dt * 0.5)
end

-- 灯っている目盛りの数（北から時計回り）
function LoadingPlan.ticksLit(shown: number): number
	return math.clamp(math.floor(shown * LoadingPlan.TICKS + 1e-6), 0, LoadingPlan.TICKS)
end

-- 目盛り i（1 から）の向き（度。北が 0、時計回り）
function LoadingPlan.tickAngle(i: number): number
	return (i - 1) * 360 / LoadingPlan.TICKS
end

function LoadingPlan.isMajor(i: number): boolean
	return (i - 1) % LoadingPlan.MAJOR_EVERY == 0
end

-- 読み込み中の針：北を探して揺れる（度）。2つの揺れを重ねて、決まった往復に見えないようにする
function LoadingPlan.needleSearch(t: number): number
	return 24 * math.sin(t * 1.25) + 8 * math.sin(t * 3.1 + 1.3) + 3 * math.sin(t * 7.7 + 0.4)
end

-- 読み終わったあとの針：今の角度から北（0）へ、行き過ぎて戻りながら止まる（度）
function LoadingPlan.needleSettle(from: number, t: number): number
	return from * math.exp(-t * 7) * math.cos(t * 16)
end

-- なめらかに始まり、なめらかに止まる（0〜1）
function LoadingPlan.easeInOut(x: number): number
	local v = math.clamp(x, 0, 1)
	return if v < 0.5 then 4 * v * v * v else 1 - (-2 * v + 2) ^ 3 / 2
end

-- 速く始まり、ゆっくり止まる
function LoadingPlan.easeOut(x: number): number
	local v = math.clamp(x, 0, 1)
	return 1 - (1 - v) ^ 3
end

-- ゆっくり始まり、速く抜ける
function LoadingPlan.easeIn(x: number): number
	local v = math.clamp(x, 0, 1)
	return v * v
end

export type Outro = {
	locked: number, -- 0〜1：目盛りを満たし針を止める段の進み
	clear: number, -- 0〜1：ガラスが澄む段の進み
	open: number, -- 0〜1：窓が広がる段の進み
	hole: number, -- 窓の直径（羅針盤の直径を 1 とした値）
	done: boolean,
}

-- 合図から o 秒の、終わりの動きの状態。compassD は羅針盤の直径、diag は画面の対角（画素）
function LoadingPlan.outro(o: number, compassD: number, diag: number): Outro
	local P = LoadingPlan
	local locked = math.clamp(o / P.LOCK, 0, 1)
	local clear = math.clamp((o - P.LOCK) / P.CLEAR, 0, 1)
	local open = math.clamp((o - P.LOCK - P.CLEAR) / P.OPEN, 0, 1)
	local hole = 0
	if o > P.LOCK then
		hole = P.CLEAR_SHARE * P.easeOut(clear)
		if open > 0 then
			local full = diag * P.OVERSHOOT / math.max(compassD, 1)
			hole = P.CLEAR_SHARE + (full - P.CLEAR_SHARE) * P.easeIn(open)
		end
	end
	return { locked = locked, clear = clear, open = open, hole = hole, done = o >= P.LOCK + P.CLEAR + P.OPEN }
end

-- 窓が開き始める（LoadReveal を出す）秒
function LoadingPlan.revealAt(): number
	return LoadingPlan.LOCK
end

-- 動き全体の秒
function LoadingPlan.total(): number
	return LoadingPlan.LOCK + LoadingPlan.CLEAR + LoadingPlan.OPEN
end

-- 羅針盤の次に何を出すか。写本（3D）は、読み込みが全部終わり、裏で描いた絵が落ち着いてから見せる。
-- 3D の物が描けたかを知る命令は Roblox にないので、「描き続けた秒」と「続けて滑らかに描けたコマ数」で決める。
LoadingPlan.WARM_SETTLE = 0.3 -- 読み込みが終わってから、少なくとも待つ秒
LoadingPlan.WARM_DRAWN = 1.5 -- 裏で描き続ける最短の秒
LoadingPlan.WARM_FRAME = 1 / 20 -- これより長くかかったコマは「まだ準備中」とみなす
LoadingPlan.WARM_SMOOTH = 20 -- 続けて滑らかに描けたコマ数
LoadingPlan.WARM_GIVE_UP = 3 -- 読み込みが終わってからこの秒で落ち着かなければ、写本を出さずに地図へ入る

-- waited：読み込みが終わってからの秒、drawn：写本を裏で描いた秒、smooth：続けて滑らかだったコマ数、
-- failed：写本を作れなかった
function LoadingPlan.nextScreen(waited: number, drawn: number, smooth: number, failed: boolean): "wait" | "book" | "map"
	local P = LoadingPlan
	if failed then
		return "map"
	elseif waited >= P.WARM_SETTLE and drawn >= P.WARM_DRAWN and smooth >= P.WARM_SMOOTH then
		return "book"
	elseif waited >= P.WARM_GIVE_UP then
		return "map"
	end
	return "wait"
end

return LoadingPlan
