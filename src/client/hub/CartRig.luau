--!strict
-- 馬車の模型を部品ごとに動かす（D-358）。動きの数は CartGait、ここは部品を置くだけ。
--   見本 ReplicatedStorage.MapModels.PartyCart（属性 Rigged）は、Studio で馬車のメッシュを部品に分けたもの：
--     Wagon（車。主の部品で、PivotOffset で基準点を地面に置く）・WheelsFront・WheelsRear（車輪）・Body（胴）・Neck（首）・Head（頭）・Tail（尾）・
--     LegFL・LegFR・LegHL・LegHR（脚。F＝前・H＝後ろ、L＝左・R＝右）。基準点は地面の真ん中、馬は +X（大理石の台座は D-359 で外した）。
--   関節の位置は Studio でメッシュの頂点から測り、部品の属性に入れてある（基準点からの位置）：
--     脚の Joint（付け根）・Hoof（蹄）、Neck・Head・Tail の Joint。
--   骨（Motor6D）は使わず、毎フレーム基準点からの位置を計算して BulkMoveTo でまとめて置く（物理を使わないので軽い）。

local Workspace = game:GetService("Workspace")

local CartGait = require("../world/CartGait")

local CartRig = {}

local LEGS = { "LegFL", "LegFR", "LegHL", "LegHR" }
local HOOF_FIX = 0.08 -- 脚の長さの違いで蹄が浮く・沈むのを直す上限（スタッド）

type Leg = { part: BasePart, name: string, joint: Vector3, len: number, slant: number }
type Wheel = { part: BasePart, center: Vector3, radius: number }
export type Rig = {
	rest: { [BasePart]: CFrame }, -- 基準点から見た止まっている形
	parts: { BasePart },
	body: BasePart,
	neck: BasePart?,
	head: BasePart?,
	tail: BasePart?,
	bodyCenter: Vector3,
	neckJoint: Vector3,
	headJoint: Vector3,
	tailJoint: Vector3,
	legs: { Leg },
	wheels: { Wheel },
	ground: number, -- 蹄の着く高さ（基準点から）
	list: { BasePart }, -- BulkMoveTo に渡す順
	cframes: { CFrame },
}

local function vec(p: Instance, name: string): Vector3?
	local v = p:GetAttribute(name)
	return if typeof(v) == "Vector3" then v else nil
end

-- 見本を複製した模型から、動かすための形を読む。部品に分けていない見本なら nil（そのまま PivotTo で動かす）
function CartRig.new(model: Model): Rig?
	if model:GetAttribute("Rigged") ~= true then
		return nil
	end
	local body = model:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		return nil
	end
	local pivot = model:GetPivot()
	local rest: { [BasePart]: CFrame } = {}
	local parts: { BasePart } = {}
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") then
			rest[c] = pivot:ToObjectSpace(c.CFrame)
			table.insert(parts, c)
		end
	end
	local function part(name: string): BasePart?
		local p = model:FindFirstChild(name)
		return if p and p:IsA("BasePart") then p else nil
	end
	local legs: { Leg } = {}
	local ground = math.huge
	for _, name in LEGS do
		local p = part(name)
		local joint = p and vec(p, "Joint")
		local hoof = p and vec(p, "Hoof")
		if p and joint and hoof then
			local d = hoof - joint
			table.insert(legs, {
				part = p,
				name = name,
				joint = joint,
				len = d.Magnitude,
				slant = math.deg(math.atan2(d.X, -d.Y)), -- 止まっている形の傾き（前へ出ているほど正）
			})
			ground = math.min(ground, hoof.Y)
		end
	end
	local wheels: { Wheel } = {}
	for _, name in { "WheelsFront", "WheelsRear" } do
		local p = part(name)
		if p then
			table.insert(wheels, { part = p, center = rest[p].Position, radius = p.Size.Y / 2 })
		end
	end
	local neck, head, tail = part("Neck"), part("Head"), part("Tail")
	return {
		rest = rest,
		parts = parts,
		body = body,
		neck = neck,
		head = head,
		tail = tail,
		bodyCenter = rest[body].Position,
		neckJoint = (neck and vec(neck, "Joint")) or Vector3.zero,
		headJoint = (head and vec(head, "Joint")) or Vector3.zero,
		tailJoint = (tail and vec(tail, "Joint")) or Vector3.zero,
		legs = legs,
		wheels = wheels,
		ground = if ground == math.huge then 0 else ground,
		list = {},
		cframes = {},
	}
end

-- 点 joint を中心に回し、offset だけずらす
local function about(joint: Vector3, rot: CFrame, offset: Vector3?): CFrame
	return CFrame.new(joint + (offset or Vector3.zero)) * rot * CFrame.new(-joint)
end

-- 模型を cf（基準点の位置と向き）に置き、進んだ距離 dist・時刻 t・待機の度合い idle（0〜1）の姿にする
function CartRig.pose(rig: Rig, cf: CFrame, dist: number, t: number, idle: number)
	local list, cframes, rest = rig.list, rig.cframes, rig.rest
	table.clear(list)
	table.clear(cframes)
	local function put(p: BasePart, local_: CFrame)
		table.insert(list, p)
		table.insert(cframes, cf * local_ * rest[p])
	end
	local done: { [BasePart]: boolean } = {}
	-- 胴
	local bob, pitch = CartGait.body(dist, idle)
	local bodyM = about(rig.bodyCenter, CFrame.Angles(0, 0, pitch), Vector3.new(0, bob, 0))
	put(rig.body, bodyM)
	done[rig.body] = true
	-- 首と頭（頭は首について動く）
	local neckA, headA = CartGait.neckHead(dist, t, idle)
	local neckM = bodyM * about(rig.neckJoint, CFrame.Angles(0, 0, neckA))
	if rig.neck then
		put(rig.neck, neckM)
		done[rig.neck] = true
	end
	if rig.head then
		put(rig.head, neckM * about(rig.headJoint, CFrame.Angles(0, 0, headA)))
		done[rig.head] = true
	end
	-- 尾
	if rig.tail then
		local side, lift = CartGait.tail(dist, t, idle)
		put(rig.tail, bodyM * about(rig.tailJoint, CFrame.Angles(side, 0, lift)))
		done[rig.tail] = true
	end
	-- 脚：付け根で回す。蹄の高さを地面に合わせる（脚の長さがそれぞれ違うため）
	for _, l in rig.legs do
		local ang, lift = CartGait.legPose(l.name, dist, l.len, idle)
		local hoofY = l.joint.Y - l.len * math.cos(math.rad(ang))
		local fix = math.clamp(rig.ground - hoofY, -HOOF_FIX, HOOF_FIX)
		if l.name == "LegHL" then
			fix *= 1 - idle -- 休めている脚はつま先だけ着く（少し浮いていてよい）
		end
		put(l.part, about(l.joint, CFrame.Angles(0, 0, math.rad(ang - l.slant)), Vector3.new(0, lift + fix, 0)))
		done[l.part] = true
	end
	-- 車輪
	for _, w in rig.wheels do
		put(w.part, about(w.center, CFrame.Angles(0, 0, CartGait.wheel(dist, w.radius))))
		done[w.part] = true
	end
	-- 残り（車）はそのまま
	for _, p in rig.parts do
		if not done[p] then
			put(p, CFrame.identity)
		end
	end
	Workspace:BulkMoveTo(list, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return CartRig
