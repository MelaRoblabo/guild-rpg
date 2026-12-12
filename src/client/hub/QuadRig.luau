--!strict
-- マップの賑やかし（D-429）：四つ足の生き物（鹿など）の模型を骨で曲げる。動きの数は DeerRun など、ここは置いて曲げるだけ。
--   見本（属性 Skinned）は Meshy の模型に Blender で骨を入れたもの（皮が骨について曲がるので、首や脚の付け根に切れ目が出ない）。
--   部品は Body（MeshPart）1つで、その中に骨：Root → Chest（→ Neck1 → Neck2 → Head、FrontLUp → FrontLLow、FrontRUp → FrontRLow）、
--   Root → Hips（→ HindLUp → HindLLow、HindRUp → HindRLow、Tail）。基準点は足もとの真ん中で、頭は +X・上は +Y。
--   アニメーションは使わず、毎フレーム骨の Transform を書く。回すのはどれも横の軸（模型の Z）まわりで、
--   正の角度で頭が上がる・脚が前へ出る・尾が下がる向き。

local QuadRig = {}

-- 首を下げるとき（neck が負）は根元を大きく、頭は少しだけ回す（鼻先を地面へ向ける）。上げるときは首の2本で分ける
local NECK_DOWN = { Neck1 = 0.78, Neck2 = 0.13, Head = 0.09 }
local NECK_UP = { Neck1 = 0.5, Neck2 = 0.5, Head = 0 }
-- 脚を後ろへ引くと前脚の膝を、前へ出すと後ろ脚の飛節を、この割合だけ折る
local KNEE_FOLD = 0.8

export type Rig = {
	part: BasePart,
	rest: CFrame, -- 基準点から見た Body の置き場所
	center: Vector3, -- 体を前後に傾ける中心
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
	return rig
end

local function turn(rig: Rig, name: string, angle: number)
	local b = rig.bones[name]
	if b then
		b.Transform = if angle == 0 then CFrame.identity else CFrame.fromAxisAngle(rig.axis[name], angle)
	end
end

-- 模型を cf（足もとの位置と向き。頭が +X）に置く。体を y だけ浮かせて pitch だけ傾け（頭が上がるほど正）、
-- 首を neck（上げるほど正）、前脚・後ろ脚を legF・legH（前へ振るほど正）、尾を tail（上げるほど負）だけ回す
function QuadRig.pose(
	rig: Rig,
	cf: CFrame,
	y: number,
	pitch: number,
	neck: number,
	legF: number,
	legH: number,
	tail: number
)
	local c = rig.center
	rig.part.CFrame = cf * CFrame.new(0, y, 0) * CFrame.new(c) * CFrame.Angles(0, 0, pitch) * CFrame.new(-c) * rig.rest
	local split = if neck < 0 then NECK_DOWN else NECK_UP
	turn(rig, "Neck1", neck * split.Neck1)
	turn(rig, "Neck2", neck * split.Neck2)
	turn(rig, "Head", neck * split.Head)
	turn(rig, "FrontLUp", legF)
	turn(rig, "FrontRUp", legF)
	turn(rig, "FrontLLow", math.min(0, legF) * KNEE_FOLD)
	turn(rig, "FrontRLow", math.min(0, legF) * KNEE_FOLD)
	turn(rig, "HindLUp", legH)
	turn(rig, "HindRUp", legH)
	turn(rig, "HindLLow", -math.max(0, legH) * KNEE_FOLD)
	turn(rig, "HindRLow", -math.max(0, legH) * KNEE_FOLD)
	turn(rig, "Tail", tail)
end

return QuadRig
