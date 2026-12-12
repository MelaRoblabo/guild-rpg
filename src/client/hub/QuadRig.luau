--!strict
-- マップの賑やかし（D-429）：四つ足の生き物（鹿など）の模型を骨で曲げる。動きの数は DeerRun など、ここは置いて曲げるだけ。
--   見本（属性 Skinned）は Meshy の模型に Blender で骨を入れたもの（皮が骨について曲がるので、首や脚の付け根に切れ目が出ない）。
--   部品は Body（MeshPart）1つで、その中に骨：Root → Chest（→ Neck1 →（Neck2 →）Head（→ EarL・EarR）、FrontLUp → FrontLLow、
--   FrontRUp → FrontRLow）、Root → Hips（→ HindLUp → HindLLow、HindRUp → HindRLow、Tail（→ Tail2））。ない骨は回さない（鹿に耳の骨はない、兎に Neck2 はない）。
--   基準点は足もとの真ん中で、頭は +X・上は +Y。
--   アニメーションは使わず、毎フレーム骨の Transform を書く。回すのはどれも横の軸（模型の Z）まわりで、
--   正の角度で頭が上がる・脚が前へ出る・尾が下がる向き。

local QuadRig = {}

-- 首を下げるとき（neck が負）は根元を大きく、頭は少しだけ回す（鼻先を地面へ向ける）。上げるときは首の2本で分ける
local NECK_DOWN = { Neck1 = 0.78, Neck2 = 0.13, Head = 0.09 }
local NECK_UP = { Neck1 = 0.5, Neck2 = 0.5, Head = 0 }
-- 脚を後ろへ引くと前脚の膝を、前へ出すと後ろ脚の飛節を、この割合だけ折る
local KNEE_FOLD = 0.8
-- 後ろ脚で蹴ったときは、足先もこの割合だけ後ろへ伸ばす
local FOOT_KICK = 0.6

-- 姿（DeerRun・RabbitRun の返す形）。角度はどれもラジアン
export type Pose = {
	y: number, -- 体を浮かせる高さ
	pitch: number, -- 体の前後の傾き（頭が上がるほど正）
	rear: number?, -- 傾ける軸：0 で体の真ん中、1 で後ろ足（後ろ脚で立ち上がる）
	neck: number, -- 首（上げるほど正）
	legF: number, -- 前脚・後ろ脚（前へ振るほど正）
	legH: number,
	legFR: number?, -- 右の前脚・後ろ脚（ないときは左と同じ。狐の小走りは対角の脚をそろえる）
	legHR: number?,
	spine: number?, -- 丸めた背を伸ばす（正で伸ばす）
	ears: number?, -- 耳（後ろへ倒すほど負）
	tail: number, -- 尾（上げるほど負）
	tail2: number?, -- 尾の先（狐の尾は2本の骨。ないときは根元の半分だけ続けて曲げる）
}

export type Rig = {
	part: BasePart,
	rest: CFrame, -- 基準点から見た Body の置き場所
	center: Vector3, -- 体を前後に傾ける中心
	hindFoot: Vector3, -- 後ろ脚で立つときの軸（後ろ足の付く所）
	bones: { [string]: Bone },
	axis: { [string]: Vector3 }, -- 骨ごとの、横の軸（骨の向きで見た向き）
}

function QuadRig.new(model: Model): Rig?
	if model:GetAttribute("Skinned") ~= true then
		return nil
	end
	local part = model:FindFirstChild("Body")
	if not (part and part:IsA("BasePart")) then
		return nil
	end
	local pivot = model:GetPivot()
	local rig: Rig = {
		part = part,
		rest = pivot:ToObjectSpace(part.CFrame),
		center = pivot:PointToObjectSpace(part.Position),
		hindFoot = Vector3.zero,
		bones = {},
		axis = {},
	}
	local side = pivot.ZVector
	for _, b in part:GetDescendants() do
		if b:IsA("Bone") then
			rig.bones[b.Name] = b
			rig.axis[b.Name] = b.WorldCFrame:VectorToObjectSpace(side)
		end
	end
	local foot = rig.bones.HindLLow
	if foot then
		local at = pivot:PointToObjectSpace(foot.WorldPosition)
		rig.hindFoot = Vector3.new(at.X, 0, 0)
	end
	return rig
end

local function turn(rig: Rig, name: string, angle: number)
	local b = rig.bones[name]
	if b then
		b.Transform = if angle == 0 then CFrame.identity else CFrame.fromAxisAngle(rig.axis[name], angle)
	end
end

-- 模型を cf（足もとの位置と向き。頭が +X）に置き、p の姿に曲げる
function QuadRig.pose(rig: Rig, cf: CFrame, p: Pose)
	local c = rig.center:Lerp(rig.hindFoot, p.rear or 0)
	rig.part.CFrame = cf
		* CFrame.new(0, p.y, 0)
		* CFrame.new(c)
		* CFrame.Angles(0, 0, p.pitch)
		* CFrame.new(-c)
		* rig.rest
	local neck = p.neck
	local split = if neck < 0 then NECK_DOWN else NECK_UP
	turn(rig, "Neck1", neck * split.Neck1)
	turn(rig, "Neck2", neck * split.Neck2)
	turn(rig, "Head", neck * split.Head)
	local spine = p.spine or 0
	turn(rig, "Chest", spine)
	turn(rig, "Hips", -spine)
	local legF, legH = p.legF, p.legH
	local legFR, legHR = p.legFR or legF, p.legHR or legH
	turn(rig, "FrontLUp", legF)
	turn(rig, "FrontRUp", legFR)
	turn(rig, "FrontLLow", math.min(0, legF) * KNEE_FOLD)
	turn(rig, "FrontRLow", math.min(0, legFR) * KNEE_FOLD)
	turn(rig, "HindLUp", legH)
	turn(rig, "HindRUp", legHR)
	-- 前へ出すと飛節を折り、後ろへ蹴ると足先まで伸ばす
	turn(rig, "HindLLow", if legH > 0 then -legH * KNEE_FOLD else legH * FOOT_KICK)
	turn(rig, "HindRLow", if legHR > 0 then -legHR * KNEE_FOLD else legHR * FOOT_KICK)
	-- 耳の骨は上を向いているので、後ろへ倒すのは正の向き
	turn(rig, "EarL", -(p.ears or 0))
	turn(rig, "EarR", -(p.ears or 0))
	turn(rig, "Tail", p.tail)
	turn(rig, "Tail2", p.tail2 or p.tail * 0.5)
end

return QuadRig
