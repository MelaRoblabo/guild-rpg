--!strict
-- マップの賑やかし（D-429）：ぼーっと地図を見ているだけでも面白いように、本物らしく動く生き物をランダムでたまに出す。
--   - いつも出すのではなく、間をあけてたまに。今カメラが見ている所のまわりに出す（見ていない所に出しても見えない）。
--   - カメラを寄せているときだけ出す（引いていると点になって見えないため。寄るまで待つ）。
--   - 鷹：注目点のまわりを大きな輪で回り、たまに羽ばたく。模型の上はゆっくり上って越える（BirdFlight・BirdRig）。
--   - スズメ：見えて走っている馬車の行く先の道（なければ注目点に近い道）でついばみ、馬車が近づくと一斉に飛び立つ
--     （SparrowFlock）。地面では立った姿の模型、飛び立つ瞬間に翼を分けた飛ぶ姿の模型へ替える。
--   - 鹿：馬車の行く先の道ばたで草を食み、馬車が近づくと頭を上げて固まり、跳ねて逃げる（DeerRun・QuadRig）。
--   - 兎：ギルドの近くの草地で草をかじり・跳ね・立ち上がって見回し、馬車が近づくとジグザグに逃げる（RabbitRun・QuadRig）。
--   - 狐：見ている所に近い道のそばの草地で、嗅ぎながら小走りし、ネズミ捕りの跳びかかりをする。馬車が近づくと駆け去る（FoxRun・QuadRig）。
--   - 渡り鳥：ガンの群れが V 字に並んで、見ている所の近くをまっすぐ渡っていく（GooseFlock・BirdRig）。
--   - ほかの生き物はここに足していく。
--   - 足もとに柔らかい影を敷く（blobs）。小さな生き物は Roblox の日差しの影がほとんど出ず、地図から浮いて見えたため。
--     影は地図の面の上に、太陽と反対の向きへ高さのぶんずらして置き、高く飛ぶほど薄く広くする。
--   - 画面の変更はこの端末の中だけ。触っても何も起きない（CanQuery を切る）。
--   - 管理者の道具（AdminTool の Wild の行）から Wildlife.spawnNow で今すぐ出し、カメラで追える（プロモーションの撮影用）。
--   - Studio では Workspace の属性 WildlifeSpawn に種類（"hawk"・"sparrows"・"deer"・"rabbit"・"fox"・"geese"）を入れると、すぐに出す（見た目の確かめ用）。
-- ここの値は見た目の調整用（ゲームの数値ではない）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Lighting = game:GetService("Lighting")

local Art = require("../ui/Art")
local BirdFlight = require("../world/BirdFlight")
local BirdRig = require("./BirdRig")
local MapCamera = require("./MapCamera")
local DeerRun = require("../world/DeerRun")
local FoxRun = require("../world/FoxRun")
local GooseFlock = require("../world/GooseFlock")
local RabbitRun = require("../world/RabbitRun")
local QuadRig = require("./QuadRig")
local SparrowFlock = require("../world/SparrowFlock")

local Wildlife = {}

local FIRST_MIN, FIRST_MAX = 20, 45 -- 地図を開いてから最初に出るまで（秒）
local GAP_MIN, GAP_MAX = 45, 110 -- 1つ去ってから次が出るまで（秒）
-- 寄ったときだけ出す（D-429）：生き物は本物らしい大きさなので、カメラを引くと点になって見えない。
-- カメラの距離がこれより遠い間は出さず、寄るまで待つ（ここで約 20 画素の鷹）
local SHOW_DIST = 55
-- 模型（ギルド・ダンジョン）の上を越える：模型のいちばん上から CLEAR だけ上を飛ぶ。縁の手前 LIFT_REACH から上り始め、
-- 上る・下る速さは CLIMB_RATE・SINK_RATE まで（急に持ち上がらないように。帆翔の鷹はゆっくり高さを変える）
local CLEAR = 1.4
local LIFT_REACH = 12
local CLIMB_RATE = 0.9 -- スタッド／秒
local SINK_RATE = 0.6
-- 鷹はカメラの注目点のまわりを回る。注目点が FOLLOW_FAR より離れたら、輪の中心を FOLLOW_SPEED で寄せる
local FOLLOW_FAR = 12
local FOLLOW_SPEED = 2 -- スタッド／秒

-- スズメ：馬車の行く先の、馬車が SPARROW_AHEAD_MIN〜MAX 秒で着く所に出す（馬車はどこへも 1.6 スタッド／秒：D-343）。
-- 馬の鼻先（馬車の基準点から CART_FRONT 前）が、いちばん近いスズメから FLEE_DIST まで来たら飛び立つ
-- （群れの真ん中で測ると、端の鳥は馬に触れるまで逃げなかった）。馬車が近くにいなければ、注目点から ROAD_NEAR までの道に出す
local CART_SPEED = 1.6
local SPARROW_AHEAD_MIN, SPARROW_AHEAD_MAX = 7, 12
local CART_NEAR = 30 -- 注目点からこれより遠い馬車は使わない
local ROAD_NEAR = 22
local CART_FRONT = 1.6
local FLEE_DIST = 5
local SPARROW_LIFT = 0.2 -- 飛ぶ姿の基準点（胴の真ん中）の、足もとからの高さ
local SPARROW_FADE_IN = 1 -- 現れて見えきるまでの秒
-- 鹿：馬車が DEER_AHEAD_MIN〜MAX 秒で着く所の道ばた（道から DEER_SIDE_MIN〜MAX 横）で草を食む。
-- 馬の鼻先が DEER_ALERT まで来たら気づいて固まり、馬車と道から離れる向きへ逃げる
local DEER_AHEAD_MIN, DEER_AHEAD_MAX = 9, 15
local DEER_SIDE_MIN, DEER_SIDE_MAX = 1.6, 2.6
local DEER_ALERT = 9
-- 兎：注目点から RABBIT_NEAR 以内にギルドがあれば、ギルドの模型の縁から RABBIT_RING 外の、道から RABBIT_OFF_ROAD 離れた草地に出す
-- （動き回る輪 WANDER が模型にかからない所。道は横切ってよい）。
-- 馬の鼻先が RABBIT_ALERT まで来たら逃げる
local RABBIT_NEAR = 26
local RABBIT_RING_MIN, RABBIT_RING_MAX = 2.6, 5.5
local RABBIT_OFF_ROAD = 1
local RABBIT_ALERT = 5
-- 出す物の割合（置けなかったときは鷹）
-- 狐：注目点に近い道から横へこの幅の草地に出す（道は陸の上を通るので、水の上に出さない）
local FOX_SIDE_MIN, FOX_SIDE_MAX = 2.4, 4.2
local FOX_ALERT = 6
-- 足もとの影（見た目の調整用）
local BLOB_ALPHA = 1 -- 地面にいるときの濃さ（0〜1。影の絵そのものが薄いので、絵を2枚重ねたうえで最大）
local BLOB_SPREAD = 1.25 -- 体の大きさに対する影の広さ
local BLOB_MIN_SIDE = 0.55 -- 細い体でも影が線にならないよう、短い辺は長い辺のこの割合まで広げる
local BLOB_FADE_HEIGHT = 10 -- この高さで影がいちばん薄くなる
local BLOB_FAR_ALPHA = 0.25 -- 高く飛んでいるときの濃さ（地面の時の割合）
local BLOB_LIFT = 0.03 -- 地図の面から浮かせる高さ（ちらつき防止）
local CHANCE = { sparrows = 0.2, deer = 0.2, rabbit = 0.15, fox = 0.15, geese = 0.15, hawk = 0.15 }

type Obstacle = { x: number, z: number, r: number, top: number } -- 地図の上の模型の足もと（半径）と高さ（地図から）
export type Source = {
	carts: () -> { { pos: Vector3, dir: Vector3 } }, -- 見えて走っている馬車（位置・進む向き）
	roads: () -> { { a: Vector3, b: Vector3 } }, -- 馬車が見えて走る道（ギルド→ダンジョン）
	guild: () -> Vector3?, -- ギルドの足もと
}

-- 出ている生き物。step が false を返したら片付ける
type Active = { step: (now: number, dt: number) -> boolean, model: Instance }

local rng = Random.new()
local folder: Folder? = nil
local mapTop = 5
local active: { Active } = {}
local nextAt = math.huge
local obstacles: { Obstacle } = {}
local lastStep: number? = nil
local blobs: { [Model]: { part: Part, decals: { Decal } } } = {}
local source: Source? = nil

local function rand(): number
	return rng:NextNumber()
end

local function template(name: string): Model?
	local models = ReplicatedStorage:FindFirstChild("MapModels")
	local m = models and models:FindFirstChild(name)
	return if m and m:IsA("Model") then m else nil
end

type Hawk = {
	model: Model,
	rig: BirdRig.Rig?,
	plan: BirdFlight.Plan,
	born: number,
	lift: number, -- 模型を越えるために今足している高さ（なめらかに変える）
	parts: { BasePart },
	shown: number, -- 今の見え方（同じ値なら透明度を書かない）
}

-- 模型の部品を、触れない・当たらない形にして返す（はじめは見えない）
local function partsOf(model: Instance): { BasePart }
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.LocalTransparencyModifier = 1
			table.insert(parts, d)
		end
	end
	return parts
end

-- 見え方（0〜1）を部品の透明度にする（手元だけ）。細かく刻み、変わったときだけ書く
local function setShown(parts: { BasePart }, shown: number, last: number): number
	local v = math.floor(math.clamp(shown, 0, 1) * 40 + 0.5) / 40
	if v ~= last then
		for _, part in parts do
			part.LocalTransparencyModifier = 1 - v
		end
	end
	return v
end

-- MAP Object の模型の足もとと高さを読む（地図を開いたときに1回。プレイ中は模型を動かさない）
local function readObstacles(objects: Instance?)
	table.clear(obstacles)
	if objects == nil then
		return
	end
	for _, c in objects:GetChildren() do
		if c:IsA("BasePart") then
			local mn, mx = c.Position - c.Size / 2, c.Position + c.Size / 2
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					mn = mn:Min(d.Position - d.Size / 2)
					mx = mx:Max(d.Position + d.Size / 2)
				end
			end
			local top = mx.Y - mapTop
			if top > 1 then
				local mid = (mn + mx) / 2
				table.insert(obstacles, { x = mid.X, z = mid.Z, r = math.max(mx.X - mn.X, mx.Z - mn.Z) / 2, top = top })
			end
		end
	end
end

-- (x, z) を高さ y で飛ぶとき、模型を越えるのに足す高さ。縁に近づくにつれて滑らかに上げる
local function liftAt(x: number, z: number, y: number): number
	local lift = 0
	for _, o in obstacles do
		local d = math.sqrt((x - o.x) ^ 2 + (z - o.z) ^ 2) - o.r
		if d < LIFT_REACH then
			local s = math.clamp((LIFT_REACH - d) / LIFT_REACH, 0, 1)
			s = s * s * (3 - 2 * s)
			lift = math.max(lift, (o.top + CLEAR - y) * s)
		end
	end
	return lift
end

local function stepHawk(a: Hawk, now: number, dt: number): boolean
	local t = now - a.born
	local p = a.plan
	if t >= p.total then
		return false
	end
	-- カメラが離れたら、輪の中心をゆっくり注目点へ寄せる（見ている所の上を回る）。去り始めたら寄せない
	local focus = MapCamera.state()
	local fx, fz = focus.X - p.cx, focus.Z - p.cz
	local far = math.sqrt(fx * fx + fz * fz)
	if far > FOLLOW_FAR and t < p.tOut then
		local move = math.min(far - FOLLOW_FAR, FOLLOW_SPEED * dt)
		p.cx += fx / far * move
		p.cz += fz / far * move
	end
	local x, y, z, dx, dz, bank = BirdFlight.at(p, t)
	local want = liftAt(x, z, y)
	a.lift = if want > a.lift then math.min(want, a.lift + CLIMB_RATE * dt) else math.max(want, a.lift - SINK_RATE * dt)
	y += a.lift
	-- 現れる・去るときの薄さ（部品の透明度を手元だけで変える）
	a.shown = setShown(a.parts, BirdFlight.fade(p, t), a.shown)
	local shoulder, tip, heave = BirdFlight.wings(p, t)
	-- 頭（+X）を進む向きへ、輪の内側へ傾ける
	local yaw = math.atan2(-dz, dx)
	local roll = p.turn * BirdFlight.BANK * bank
	local cf = CFrame.new(x, mapTop + y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(roll, 0, 0)
	local rig = a.rig
	if rig then
		BirdRig.pose(rig, cf, shoulder, tip, heave)
	else
		a.model:PivotTo(cf)
	end
	return true
end

local function spawnHawk(now: number)
	local tpl = template("WildHawk")
	if tpl == nil or folder == nil then
		return
	end
	local model = tpl:Clone()
	local focus = MapCamera.state()
	-- 去る向き：カメラから離れる向き（カメラの見ている向きを地図の上に落とす）
	local look = (Workspace.CurrentCamera :: Camera).CFrame.LookVector
	local plan = BirdFlight.plan(focus.X, focus.Z, rand, look.X, look.Z)
	local h: Hawk = {
		model = model,
		rig = BirdRig.new(model),
		plan = plan,
		born = now,
		lift = 0,
		parts = partsOf(model),
		shown = -1,
	}
	model.Parent = folder
	table.insert(active, {
		model = model,
		step = function(now2: number, dt: number): boolean
			return stepHawk(h, now2, dt)
		end,
	})
end

-- スズメの群れ ---------------------------------------------------------------

type Sparrow = {
	bird: SparrowFlock.Bird,
	ground: Model,
	fly: Model,
	rig: BirdRig.Rig?,
	groundParts: { BasePart },
	flyParts: { BasePart },
	shown: number,
	flying: boolean,
	x0: number, -- 飛び立った所
	z0: number,
}
type Flock = {
	plan: SparrowFlock.Flock,
	birds: { Sparrow },
	born: number,
	fleeAt: number?,
	awayYaw: number?,
	fromX: number,
	fromZ: number,
	model: Folder,
}

-- 点 (x, z) が模型の足もとに入っているか（少し広めに見る）
local function insideObstacle(x: number, z: number, margin: number): boolean
	for _, o in obstacles do
		if (x - o.x) ^ 2 + (z - o.z) ^ 2 < (o.r + margin) ^ 2 then
			return true
		end
	end
	return false
end

-- 生き物を置く道の上の所と道の向き（長さ1）を探す。見えて走っている馬車があれば、その馬車が aheadMin〜aheadMax 秒で
-- 着く所。なければ注目点にいちばん近い道の上。置ける所がなければ nil
local function roadSpot(aheadMin: number, aheadMax: number): (Vector3?, Vector3?)
	local src = source
	if src == nil then
		return nil, nil
	end
	local focus = MapCamera.state()
	-- 見えて走っている馬車の行く先
	local carts = src.carts()
	local order = {}
	for _, c in carts do
		local d = (c.pos - focus) * Vector3.new(1, 0, 1)
		if d.Magnitude < CART_NEAR then
			table.insert(order, c)
		end
	end
	for _ = 1, #order do
		local c = table.remove(order, rng:NextInteger(1, #order)) :: any
		local ahead = CART_SPEED * (aheadMin + rand() * (aheadMax - aheadMin))
		local at = c.pos + c.dir * ahead
		if not insideObstacle(at.X, at.Z, 1.5) then
			return at, c.dir
		end
	end
	-- 馬車がいなければ、注目点にいちばん近い道の上
	local best: Vector3?, bestDir: Vector3?, bestD = nil, nil, ROAD_NEAR
	for _, r in src.roads() do
		local ab = (r.b - r.a) * Vector3.new(1, 0, 1)
		local len = ab.Magnitude
		if len > 1 then
			local u = math.clamp((focus - r.a):Dot(ab) / (len * len), 0.1, 0.9)
			local pt = r.a + ab * u
			local d = ((pt - focus) * Vector3.new(1, 0, 1)).Magnitude
			if d < bestD and not insideObstacle(pt.X, pt.Z, 1.5) then
				best, bestDir, bestD = pt, ab.Unit, d
			end
		end
	end
	return best, bestDir
end

local function stepFlock(f: Flock, now: number): boolean
	local t = now - f.born
	-- 馬車が近づいたら（来なければ気まぐれに）飛び立つ
	if f.fleeAt == nil then
		local src = source
		if src then
			for _, c in src.carts() do
				local nose = c.pos + c.dir * CART_FRONT
				for _, s in f.birds do
					if (nose.X - s.x0) ^ 2 + (nose.Z - s.z0) ^ 2 < FLEE_DIST * FLEE_DIST then
						f.fleeAt = now
						f.fromX, f.fromZ = c.pos.X, c.pos.Z
						break
					end
				end
				if f.fleeAt then
					break
				end
			end
		end
		if f.fleeAt == nil and t > f.plan.idle then
			f.fleeAt = now
			local a = rand() * math.pi * 2
			f.fromX, f.fromZ = f.plan.cx - math.cos(a), f.plan.cz - math.sin(a)
		end
	end
	local alive = false
	for _, s in f.birds do
		local b = s.bird
		local startAt = if f.fleeAt then f.fleeAt + b.delay else math.huge
		if now < startAt then
			alive = true
			local x, z, y, yaw, pitch = SparrowFlock.ground(f.plan, b, t)
			s.x0, s.z0 = x, z
			s.shown = setShown(s.groundParts, t / SPARROW_FADE_IN, s.shown)
			s.ground:PivotTo(CFrame.new(x, mapTop + y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, -pitch))
		else
			if not s.flying then
				-- 飛び立つ瞬間に飛ぶ姿へ替える
				s.flying = true
				setShown(s.groundParts, 0, -1)
				s.shown = -1
			end
			local u = now - startAt
			local away = math.atan2(-(s.z0 - f.fromZ), s.x0 - f.fromX)
			local x, z, y, yaw, pitch, wing, shown = SparrowFlock.flight(b, u, s.x0, s.z0, away)
			if shown > 0 then
				alive = true
			end
			s.shown = setShown(s.flyParts, shown, s.shown)
			local cf = CFrame.new(x, mapTop + SPARROW_LIFT + y, z)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.Angles(0, 0, pitch)
			local rig = s.rig
			if rig then
				BirdRig.pose(rig, cf, wing, 0, 0)
			else
				s.fly:PivotTo(cf)
			end
		end
	end
	return alive
end

local function spawnSparrows(now: number): boolean
	local groundTpl, flyTpl = template("WildSparrow"), template("WildSparrowFly")
	if groundTpl == nil or flyTpl == nil or folder == nil then
		return false
	end
	local at, dir = roadSpot(SPARROW_AHEAD_MIN, SPARROW_AHEAD_MAX)
	if at == nil or dir == nil then
		return false
	end
	local plan = SparrowFlock.plan(at.X, at.Z, dir.X, dir.Z, rand, SparrowFlock.IDLE_MAX + 2)
	local group = Instance.new("Folder")
	group.Name = "Sparrows"
	local f: Flock = { plan = plan, birds = {}, born = now, fromX = at.X, fromZ = at.Z, model = group }
	for _, b in plan.birds do
		local g = groundTpl:Clone()
		local fl = flyTpl:Clone()
		local s: Sparrow = {
			bird = b,
			ground = g,
			fly = fl,
			rig = BirdRig.new(fl),
			groundParts = partsOf(g),
			flyParts = partsOf(fl),
			shown = -1,
			flying = false,
			x0 = b.x,
			z0 = b.z,
		}
		g.Parent = group
		fl.Parent = group
		table.insert(f.birds, s)
	end
	group.Parent = folder
	table.insert(active, {
		model = group,
		step = function(now2: number, _dt: number): boolean
			return stepFlock(f, now2)
		end,
	})
	return true
end

-- 鹿 -----------------------------------------------------------------------

type DeerState = {
	plan: DeerRun.Deer,
	model: Model,
	rig: QuadRig.Rig?,
	parts: { BasePart },
	shown: number,
	born: number,
	alertAt: number?, -- 気づいた時刻（生まれてからの秒）
	awayYaw: number?,
	sideX: number, -- 道から鹿の方への向き（逃げる向きに混ぜる）
	sideZ: number,
}

local function stepDeer(d: DeerState, now: number): boolean
	local t = now - d.born
	if d.alertAt == nil then
		local fromX: number?, fromZ: number? = nil, nil
		local src = source
		if src then
			for _, c in src.carts() do
				local nose = c.pos + c.dir * CART_FRONT
				if (nose.X - d.plan.x) ^ 2 + (nose.Z - d.plan.z) ^ 2 < DEER_ALERT * DEER_ALERT then
					fromX, fromZ = c.pos.X, c.pos.Z
					break
				end
			end
		end
		if fromX == nil and t > d.plan.idle then
			fromX, fromZ = d.plan.x - d.sideX, d.plan.z - d.sideZ -- 道の方で何かに驚いた
		end
		if fromX and fromZ then
			d.alertAt = t
			-- 馬車から離れる向きに、道から離れる向きを混ぜる（道を横切って逃げない）
			local ax, az = d.plan.x - fromX, d.plan.z - fromZ
			local len = math.max(0.01, math.sqrt(ax * ax + az * az))
			ax, az = ax / len + d.sideX * 1.2, az / len + d.sideZ * 1.2
			d.awayYaw = math.atan2(-az, ax)
		end
	end
	local p = DeerRun.pose(d.plan, t, d.alertAt, d.awayYaw)
	if d.alertAt and t > d.alertAt + DeerRun.leaveLength() then
		return false
	end
	d.shown = setShown(d.parts, p.shown, d.shown)
	local cf = CFrame.new(p.x, mapTop, p.z) * CFrame.Angles(0, p.yaw, 0)
	local rig = d.rig
	if rig then
		QuadRig.pose(rig, cf, p)
	else
		d.model:PivotTo(cf * CFrame.new(0, p.y, 0))
	end
	return true
end

local function spawnDeer(now: number): boolean
	local tpl = template("WildDeer")
	if tpl == nil or folder == nil then
		return false
	end
	local at, dir = roadSpot(DEER_AHEAD_MIN, DEER_AHEAD_MAX)
	if at == nil or dir == nil then
		return false
	end
	-- 道の左右どちらかの道ばた
	local side = if rand() < 0.5 then 1 else -1
	local sx, sz = -dir.Z * side, dir.X * side
	local off = DEER_SIDE_MIN + rand() * (DEER_SIDE_MAX - DEER_SIDE_MIN)
	local x, z = at.X + sx * off, at.Z + sz * off
	if insideObstacle(x, z, 1.2) then
		return false
	end
	-- 道に沿った向きから少しずらして立つ
	local yaw = math.atan2(-dir.Z, dir.X) + (if rand() < 0.5 then 0 else math.pi) + (rand() * 2 - 1) * math.rad(50)
	local model = tpl:Clone()
	local d: DeerState = {
		plan = DeerRun.plan(x, z, yaw, rand),
		model = model,
		rig = QuadRig.new(model),
		parts = partsOf(model),
		shown = -1,
		born = now,
		sideX = sx,
		sideZ = sz,
	}
	model.Parent = folder
	table.insert(active, {
		model = model,
		step = function(now2: number, _dt: number): boolean
			return stepDeer(d, now2)
		end,
	})
	return true
end

-- 兎 -----------------------------------------------------------------------

type RabbitState = {
	plan: RabbitRun.Rabbit,
	model: Model,
	rig: QuadRig.Rig?,
	parts: { BasePart },
	shown: number,
	born: number,
	alertAt: number?,
	awayYaw: number?,
	homeX: number,
	homeZ: number,
}

local function stepRabbit(r: RabbitState, now: number): boolean
	local t = now - r.born
	if r.alertAt == nil then
		local here = RabbitRun.pose(r.plan, t, nil, nil)
		local fromX: number?, fromZ: number? = nil, nil
		local src = source
		if src then
			for _, c in src.carts() do
				local nose = c.pos + c.dir * CART_FRONT
				if (nose.X - here.x) ^ 2 + (nose.Z - here.z) ^ 2 < RABBIT_ALERT * RABBIT_ALERT then
					fromX, fromZ = c.pos.X, c.pos.Z
					break
				end
			end
		end
		if fromX == nil and t > r.plan.idle then
			-- 気まぐれに、ギルドから離れる向きへ
			fromX, fromZ = r.homeX, r.homeZ
		end
		if fromX and fromZ then
			r.alertAt = t
			local ax, az = here.x - fromX, here.z - fromZ
			if ax * ax + az * az < 0.01 then
				ax, az = math.cos(here.yaw), -math.sin(here.yaw)
			end
			r.awayYaw = math.atan2(-az, ax)
		end
	end
	if r.alertAt and t > r.alertAt + RabbitRun.leaveLength() then
		return false
	end
	local p = RabbitRun.pose(r.plan, t, r.alertAt, r.awayYaw)
	r.shown = setShown(r.parts, p.shown, r.shown)
	local cf = CFrame.new(p.x, mapTop, p.z) * CFrame.Angles(0, p.yaw, 0)
	local rig = r.rig
	if rig then
		QuadRig.pose(rig, cf, p)
	else
		r.model:PivotTo(cf * CFrame.new(0, p.y, 0))
	end
	return true
end

-- 道から離れているか
local function offRoad(x: number, z: number, margin: number): boolean
	local src = source
	if src == nil then
		return true
	end
	local p = Vector3.new(x, 0, z)
	for _, r in src.roads() do
		local a, b = r.a * Vector3.new(1, 0, 1), r.b * Vector3.new(1, 0, 1)
		local ab = b - a
		local u = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
		if (a + ab * u - p).Magnitude < margin then
			return false
		end
	end
	return true
end

local function spawnRabbit(now: number): boolean
	local tpl = template("WildRabbit")
	local src = source
	if tpl == nil or folder == nil or src == nil then
		return false
	end
	local g = src.guild()
	if g == nil then
		return false
	end
	local focus = MapCamera.state()
	if ((focus - g) * Vector3.new(1, 0, 1)).Magnitude > RABBIT_NEAR then
		return false
	end
	-- ギルドの模型の縁（いちばん近い障害物の半径）
	local edge = 2
	for _, o in obstacles do
		if (o.x - g.X) ^ 2 + (o.z - g.Z) ^ 2 < 4 then
			edge = math.max(edge, o.r)
		end
	end
	for _ = 1, 24 do
		local a = rand() * math.pi * 2
		local d = edge + RABBIT_RING_MIN + rand() * (RABBIT_RING_MAX - RABBIT_RING_MIN)
		local x, z = g.X + math.cos(a) * d, g.Z + math.sin(a) * d
		if not insideObstacle(x, z, RabbitRun.WANDER + 0.3) and offRoad(x, z, RABBIT_OFF_ROAD) then
			local model = tpl:Clone()
			local r: RabbitState = {
				plan = RabbitRun.plan(x, z, rand() * math.pi * 2, rand),
				model = model,
				rig = QuadRig.new(model),
				parts = partsOf(model),
				shown = -1,
				born = now,
				homeX = g.X,
				homeZ = g.Z,
			}
			model.Parent = folder
			table.insert(active, {
				model = model,
				step = function(now2: number, _dt: number): boolean
					return stepRabbit(r, now2)
				end,
			})
			return true
		end
	end
	return false
end

-- 狐 -----------------------------------------------------------------------

type FoxState = {
	plan: FoxRun.Fox,
	model: Model,
	rig: QuadRig.Rig?,
	parts: { BasePart },
	shown: number,
	born: number,
	alertAt: number?,
	awayYaw: number?,
	homeX: number,
	homeZ: number,
}

local function stepFox(f: FoxState, now: number): boolean
	local t = now - f.born
	if f.alertAt == nil then
		local here = FoxRun.pose(f.plan, t, nil, nil)
		local fromX: number?, fromZ: number? = nil, nil
		local src = source
		if src then
			for _, c in src.carts() do
				local nose = c.pos + c.dir * CART_FRONT
				if (nose.X - here.x) ^ 2 + (nose.Z - here.z) ^ 2 < FOX_ALERT * FOX_ALERT then
					fromX, fromZ = c.pos.X, c.pos.Z
					break
				end
			end
		end
		-- 跳びかかりの途中では気まぐれに去らない（頭を突っ込んだまま消えない）
		if fromX == nil and t > f.plan.idle then
			local busy = false
			for _, a in f.plan.acts do
				if a.kind == "pounce" and t >= a.at and t < a.at + a.dur then
					busy = true
				end
			end
			if not busy then
				-- 道から離れる向きへ
				fromX, fromZ = f.homeX, f.homeZ
			end
		end
		if fromX and fromZ then
			f.alertAt = t
			local ax, az = here.x - fromX, here.z - fromZ
			if ax * ax + az * az < 0.01 then
				ax, az = math.cos(here.yaw), -math.sin(here.yaw)
			end
			f.awayYaw = math.atan2(-az, ax)
		end
	end
	if f.alertAt and t > f.alertAt + FoxRun.leaveLength() then
		return false
	end
	local p = FoxRun.pose(f.plan, t, f.alertAt, f.awayYaw)
	f.shown = setShown(f.parts, p.shown, f.shown)
	local cf = CFrame.new(p.x, mapTop, p.z) * CFrame.Angles(0, p.yaw, 0)
	local rig = f.rig
	if rig then
		QuadRig.pose(rig, cf, p)
	else
		f.model:PivotTo(cf * CFrame.new(0, p.y, 0))
	end
	return true
end

local function spawnFox(now: number): boolean
	local tpl = template("WildFox")
	local src = source
	if tpl == nil or folder == nil or src == nil then
		return false
	end
	local focus = MapCamera.state()
	-- 注目点に近い道の上の点（近い順に試す）
	local spots = {}
	for _, r in src.roads() do
		local ab = (r.b - r.a) * Vector3.new(1, 0, 1)
		local len = ab.Magnitude
		if len > 1 then
			local u = math.clamp((focus - r.a):Dot(ab) / (len * len), 0, 1)
			local pt = r.a + ab * u
			local d = ((pt - focus) * Vector3.new(1, 0, 1)).Magnitude
			if d < ROAD_NEAR then
				table.insert(spots, { pt = pt, dir = ab.Unit, d = d })
			end
		end
	end
	table.sort(spots, function(a, b)
		return a.d < b.d
	end)
	for _, sp in spots do
		for _ = 1, 6 do
			local side = if rand() < 0.5 then 1 else -1
			local off = FOX_SIDE_MIN + rand() * (FOX_SIDE_MAX - FOX_SIDE_MIN)
			local along = (rand() * 2 - 1) * 3
			local x = sp.pt.X + sp.dir.X * along - sp.dir.Z * off * side
			local z = sp.pt.Z + sp.dir.Z * along + sp.dir.X * off * side
			if not insideObstacle(x, z, FoxRun.WANDER + 0.5) and offRoad(x, z, FOX_SIDE_MIN - 0.4) then
				local model = tpl:Clone()
				local f: FoxState = {
					plan = FoxRun.plan(x, z, rand() * math.pi * 2, rand),
					model = model,
					rig = QuadRig.new(model),
					parts = partsOf(model),
					shown = -1,
					born = now,
					-- 気まぐれに去るときは道から離れる向きへ（道の上の点から逃げる）
					homeX = sp.pt.X,
					homeZ = sp.pt.Z,
				}
				model.Parent = folder
				table.insert(active, {
					model = model,
					step = function(now2: number, _dt: number): boolean
						return stepFox(f, now2)
					end,
				})
				return true
			end
		end
	end
	return false
end

-- 渡り鳥（ガンの群れ） --------------------------------------------------------

type GooseState = {
	plan: GooseFlock.Flock,
	born: number,
	birds: { { model: Model, rig: BirdRig.Rig?, parts: { BasePart }, shown: number, lift: number } },
}

local function stepGeese(g: GooseState, now: number, dt: number): boolean
	local t = now - g.born
	if t > g.plan.length then
		return false
	end
	local yaw = math.atan2(-g.plan.dz, g.plan.dx)
	for i, b in g.birds do
		local x, y, z, shown = GooseFlock.at(g.plan, i, t)
		local want = liftAt(x, z, y)
		b.lift = if want > b.lift
			then math.min(want, b.lift + CLIMB_RATE * dt)
			else math.max(want, b.lift - SINK_RATE * dt)
		b.shown = setShown(b.parts, shown, b.shown)
		local shoulder, tip, heave = GooseFlock.wings(g.plan, i, t)
		local cf = CFrame.new(x, mapTop + y + b.lift, z) * CFrame.Angles(0, yaw, 0)
		local rig = b.rig
		if rig then
			BirdRig.pose(rig, cf, shoulder, tip, heave)
		else
			b.model:PivotTo(cf)
		end
	end
	return true
end

local function spawnGeese(now: number): boolean
	local tpl = template("WildGoose")
	if tpl == nil or folder == nil then
		return false
	end
	local focus = MapCamera.state()
	local plan = GooseFlock.plan(focus.X, focus.Z, rand)
	local group = Instance.new("Folder")
	group.Name = "Geese"
	local g: GooseState = { plan = plan, born = now, birds = {} }
	for _ = 1, #plan.geese do
		local model = tpl:Clone()
		model.Parent = group
		table.insert(g.birds, { model = model, rig = BirdRig.new(model), parts = partsOf(model), shown = -1, lift = 0 })
	end
	group.Parent = folder
	table.insert(active, {
		model = group,
		step = function(now2: number, dt: number): boolean
			return stepGeese(g, now2, dt)
		end,
	})
	return true
end

-- 種類ごとの出し方。出せなかったら false
local SPAWN: { [string]: (now: number) -> boolean } = {
	hawk = function(now: number): boolean
		spawnHawk(now)
		return true
	end,
	sparrows = spawnSparrows,
	deer = spawnDeer,
	rabbit = spawnRabbit,
	geese = spawnGeese,
	fox = spawnFox,
}

local function spawn(kind: string, now: number): boolean
	local f = SPAWN[kind]
	return f ~= nil and f(now)
end

-- 出したものの今の位置（群れは中の部品の真ん中）。片付けられたら nil
local function centerOf(model: Instance): Vector3?
	if model.Parent == nil then
		return nil
	end
	if model:IsA("Model") and model.PrimaryPart then
		return model:GetPivot().Position
	end
	local sum, n = Vector3.zero, 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			sum += d.Position
			n += 1
		end
	end
	if n == 0 then
		return if model:IsA("Model") then model:GetPivot().Position else nil
	end
	return sum / n
end

-- 今すぐ出す（管理者の道具：プロモーションの撮影用）。今カメラが見ている所のまわりに出し、出したものの位置を返す関数を返す
-- （去って片付けられたら nil を返す）。置ける所がなければ nil（道・ギルドの近くでないと出せない種類がある）。
-- 自然に出る間隔（nextAt）は変えない
function Wildlife.spawnNow(kind: string): (() -> Vector3?)?
	if folder == nil or SPAWN[kind] == nil then
		return nil
	end
	local before = #active
	SPAWN[kind](os.clock())
	if #active <= before then
		return nil
	end
	local model = active[#active].model
	return function(): Vector3?
		return centerOf(model)
	end
end

-- 次に何を出すか（CHANCE の割合で選ぶ。道がなくて置けなければ鷹）
local function spawnSomething(now: number)
	local r = rand()
	for kind, w in CHANCE do
		r -= w
		if r < 0 then
			if spawn(kind, now) then
				return
			end
			break
		end
	end
	spawn("hawk", now)
end

-- 出ている生き物の模型を1体ずつ（群れは中の1羽ずつ）
local function units(root: Instance, out: { Model })
	if root:IsA("Model") then
		table.insert(out, root)
		return
	end
	for _, c in root:GetChildren() do
		if c:IsA("Model") then
			table.insert(out, c)
		end
	end
end

local function blobFor(model: Model): { part: Part, decals: { Decal } }?
	local b = blobs[model]
	if b then
		return b
	end
	local f = folder
	local skin = Art.skin("shadow")
	if f == nil or skin == nil then
		return nil
	end
	local part = Instance.new("Part")
	part.Name = "Shadow"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 0.05, 1)
	local decals: { Decal } = {}
	for _ = 1, 2 do
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = skin.image
		decal.Color3 = Color3.new(0, 0, 0)
		decal.Transparency = 1
		decal.Parent = part
		table.insert(decals, decal)
	end
	part.Parent = f
	local nb = { part = part, decals = decals }
	blobs[model] = nb
	return nb
end

-- 影を今の生き物の位置・見え方に合わせる。いなくなった物の影は片付ける
local function stepBlobs()
	local seen: { [Model]: boolean } = {}
	local list: { Model } = {}
	for _, a in active do
		units(a.model, list)
	end
	local sun = Lighting:GetSunDirection()
	local sy = math.max(sun.Y, 0.25) -- 低い太陽で影が遠くへ伸びすぎないように
	for _, m in list do
		local first = m:FindFirstChildWhichIsA("BasePart", true)
		if first == nil then
			continue
		end
		local shown = 1 - first.LocalTransparencyModifier
		local b = if shown > 0.01 then blobFor(m) else blobs[m]
		if b == nil then
			continue
		end
		seen[m] = true
		local cf, size = m:GetBoundingBox()
		local h = math.max(0, cf.Position.Y - size.Y / 2 - mapTop)
		local k = math.clamp(h / BLOB_FADE_HEIGHT, 0, 1)
		local ground = Vector3.new(cf.Position.X, mapTop + BLOB_LIFT, cf.Position.Z)
			- Vector3.new(sun.X, 0, sun.Z) / sy * h
		local _, yaw = cf:ToEulerAnglesYXZ()
		local long = math.max(size.X, size.Z)
		local sx = math.max(size.X, long * BLOB_MIN_SIDE) * BLOB_SPREAD * (1 + k * 0.5)
		local sz = math.max(size.Z, long * BLOB_MIN_SIDE) * BLOB_SPREAD * (1 + k * 0.5)
		b.part.Size = Vector3.new(sx, 0.05, sz)
		b.part.CFrame = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
		local tr = 1 - BLOB_ALPHA * shown * (1 - k * (1 - BLOB_FAR_ALPHA))
		for _, d in b.decals do
			d.Transparency = tr
		end
	end
	for m, b in blobs do
		if not seen[m] then
			b.part:Destroy()
			blobs[m] = nil
		end
	end
end

local function step()
	local now = os.clock()
	local dt = math.min(now - (lastStep or now), 0.1)
	lastStep = now
	for i = #active, 1, -1 do
		local a = active[i]
		if not a.step(now, dt) then
			a.model:Destroy()
			table.remove(active, i)
			nextAt = now + GAP_MIN + rand() * (GAP_MAX - GAP_MIN)
		end
	end
	stepBlobs()
	local _, dist = MapCamera.state()
	if #active == 0 and now >= nextAt and dist <= SHOW_DIST then
		nextAt = math.huge -- 去ったときに次を決める
		spawnSomething(now)
	end
end

function Wildlife.mount(mapPart: BasePart?, objects: Instance?, src: Source?)
	if folder then
		return
	end
	if mapPart then
		mapTop = mapPart.Position.Y + mapPart.Size.Y / 2
	end
	source = src
	readObstacles(objects)
	local f = Instance.new("Folder")
	f.Name = "Wildlife"
	f.Parent = Workspace
	folder = f
	nextAt = os.clock() + FIRST_MIN + rand() * (FIRST_MAX - FIRST_MIN)
	RunService.RenderStepped:Connect(step)
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("WildlifeSpawn"):Connect(function()
			local kind = Workspace:GetAttribute("WildlifeSpawn")
			if typeof(kind) == "string" and kind ~= "" then
				Workspace:SetAttribute("WildlifeSpawn", nil)
				spawn(kind, os.clock())
			end
		end)
	end
end

return Wildlife
