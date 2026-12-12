--!strict
-- マップの賑やかし（D-429）：鳥の模型を部品ごとに動かす。動きの数は BirdFlight、ここは部品を置くだけ（CartRig と同じ作り）。
--   見本 ReplicatedStorage.MapModels.WildHawk（属性 Rigged）は、Meshy の鷹を Studio で部品に分けたもの：
--     Body（胴・頭・尾）・WingLI・WingRI（翼の内側）・WingLO・WingRO（翼の先。L＝左・R＝右）。
--     基準点は胴の真ん中で、頭は +X・上は +Y（左の翼は -Z の側）。
--   翼の部品の属性 Joint（基準点からの位置）が回す点：内側は付け根（肩）、先は手首。
--   骨は使わず、毎フレーム BulkMoveTo でまとめて置く。

local Workspace = game:GetService("Workspace")

local BirdRig = {}

export type Rig = {
	rest: { [BasePart]: CFrame },
	body: BasePart,
	wings: { { inner: BasePart, outer: BasePart?, shoulder: Vector3, wrist: Vector3, side: number } },
	parts: { BasePart },
	list: { BasePart },
	cframes: { CFrame },
}

local function vec(p: Instance, name: string): Vector3
	local v = p:GetAttribute(name)
	return if typeof(v) == "Vector3" then v else Vector3.zero
end

-- 見本を複製した模型から、動かすための形を読む。部品に分けていなければ nil
function BirdRig.new(model: Model): Rig?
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
	local wings = {}
	for _, s in { { "L", 1 }, { "R", -1 } } do
		local inner = part("Wing" .. s[1] .. "I")
		local outer = part("Wing" .. s[1] .. "O")
		if inner then
			table.insert(wings, {
				inner = inner,
				outer = outer,
				shoulder = vec(inner, "Joint"),
				wrist = if outer then vec(outer, "Joint") else Vector3.zero,
				side = s[2] :: number, -- 左は X 軸の正の回転で上がる、右は負
			})
		end
	end
	return { rest = rest, body = body, wings = wings, parts = parts, list = {}, cframes = {} }
end

local function about(joint: Vector3, rot: CFrame): CFrame
	return CFrame.new(joint) * rot * CFrame.new(-joint)
end

-- 模型を cf（基準点の位置と向き。頭が +X）に置き、翼を付け根 shoulder・先 tip（上げるほど正）、体を heave だけ浮かせる
function BirdRig.pose(rig: Rig, cf: CFrame, shoulder: number, tip: number, heave: number)
	local list, cframes, rest = rig.list, rig.cframes, rig.rest
	table.clear(list)
	table.clear(cframes)
	local bodyM = CFrame.new(0, heave, 0)
	table.insert(list, rig.body)
	table.insert(cframes, cf * bodyM * rest[rig.body])
	for _, w in rig.wings do
		local innerM = bodyM * about(w.shoulder, CFrame.Angles(shoulder * w.side, 0, 0))
		table.insert(list, w.inner)
		table.insert(cframes, cf * innerM * rest[w.inner])
		local outer = w.outer
		if outer then
			table.insert(list, outer)
			table.insert(cframes, cf * innerM * about(w.wrist, CFrame.Angles(tip * w.side, 0, 0)) * rest[outer])
		end
	end
	Workspace:BulkMoveTo(list, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return BirdRig
