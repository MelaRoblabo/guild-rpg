--!strict
-- 光るくじら：骨つきの模型を1頭出して、泳がせる・反らせる。頭は -Z の向き。
--   ゲームの中で作った模型には骨が付いてこないので、同じ名前の骨をここで足す（形は assets/fx/mesh/fx_whale.fbx と同じ）。

local Art = require("../../ui/Art")
local FxVfx = require("../FxVfx")
local Kit = require("./Kit")

local V = Vector3.new

export type Whale = {
	part: BasePart,
	pose: (cf: CFrame, t: number, arch: number, flap: number?) -> (), -- t は泳ぎの時刻、arch は反り（+ で頭と尾が下がる）
}

type Joint = { name: string, parent: string?, cf: CFrame }
-- 骨の位置と向き（模型の単位の 1/100）
local JOINTS: { Joint } = {
	{ name = "Body", cf = CFrame.new(0, 0.6, 0, 1, 0, 0, 0, 0, -1, 0, 1, 0) },
	{ name = "Head", parent = "Body", cf = CFrame.new(0, -3.2, 0, -1, 0, 0, 0, -1, 0, 0, 0, 1) },
	{ name = "Tail1", parent = "Body", cf = CFrame.new(0, 1.8, 0) },
	{
		name = "Tail2",
		parent = "Tail1",
		cf = CFrame.new(0, 2.2, -0.3, 1, 0, 0, 0, 0.99589, 0.09054, 0, -0.09054, 0.99589),
	},
	{
		name = "Tail3",
		parent = "Tail2",
		cf = CFrame.new(0, 2.21813, -0.09959, 1, 0, 0, 0, 0.99723, 0.07442, 0, -0.07442, 0.99723),
	},
	{
		name = "FinL",
		parent = "Body",
		cf = CFrame.new(
			-1.6,
			-2.6,
			1.2,
			0.19125,
			-0.93095,
			0.31106,
			0.93095,
			0.07161,
			-0.35806,
			0.31106,
			0.35806,
			0.88036
		),
	},
	{
		name = "FinL2",
		parent = "FinL",
		cf = CFrame.new(
			0,
			2.79285,
			0,
			0.98523,
			0.16899,
			0.02749,
			-0.17077,
			0.9815,
			0.08656,
			-0.01235,
			-0.08998,
			0.99587
		),
	},
	{
		name = "FinR",
		parent = "Body",
		cf = CFrame.new(
			1.6,
			-2.6,
			1.2,
			0.19125,
			0.93095,
			-0.31106,
			-0.93095,
			0.07161,
			-0.35806,
			-0.31106,
			0.35806,
			0.88036
		),
	},
	{
		name = "FinR2",
		parent = "FinR",
		cf = CFrame.new(
			0,
			2.79285,
			0,
			0.98523,
			-0.16899,
			-0.02749,
			0.17077,
			0.9815,
			0.08656,
			0.01235,
			-0.08998,
			0.99587
		),
	},
}

local Whale = {}

-- scale 1 で体長 19。模型がまだなければ nil
function Whale.new(parent: Instance, scale: number): Whale?
	if Art.mesh("whale") == nil then
		return nil
	end
	Kit.prepareMesh("whale")
	local body = Kit.piece(parent, "whale", Enum.PartType.Ball, { Name = "Whale", Size = V(14.8, 5.87, 19.04) * scale })
	if not body:IsA("MeshPart") then
		body:Destroy() -- 読み込めなかった。玉を泳がせるより出さない
		return nil
	end
	local bones: { [string]: Bone } = {}
	for _, j in JOINTS do
		local b = Instance.new("Bone")
		b.Name = j.name
		b.CFrame = j.cf.Rotation + j.cf.Position * scale
		b.Parent = if j.parent then bones[j.parent] else body
		bones[j.name] = b
	end
	local light = Instance.new("PointLight") -- 模様の光が、下の神殿をなでる
	light.Color = Color3.fromRGB(110, 220, 255)
	light.Range = math.min(60, 14 * scale)
	light.Brightness = 1.6
	light.Parent = FxVfx.part(body, { Name = "Belly", Size = Vector3.one, Transparency = 1 })
	return {
		part = body,
		pose = function(cf: CFrame, t: number, arch: number, flap: number?)
			body.CFrame = cf;
			(light.Parent :: BasePart).CFrame = cf * CFrame.new(0, -4 * scale, -2 * scale)
			local function turn(name: string, deg: number)
				bones[name].Transform = CFrame.Angles(math.rad(deg), 0, 0)
			end
			local k = flap or 1
			turn("Head", arch * 0.55 + 3 * k * math.sin(t * 2.2 + 0.6))
			turn("Tail1", arch * 0.8 + 7 * k * math.sin(t * 2.2))
			turn("Tail2", arch * 0.8 + 10 * k * math.sin(t * 2.2 - 0.7))
			turn("Tail3", arch * 0.6 + 14 * k * math.sin(t * 2.2 - 1.4))
			local wing = 12 * k * math.sin(t * 1.5)
			bones.FinL.Transform = CFrame.Angles(0, math.rad(wing), 0)
			bones.FinR.Transform = CFrame.Angles(0, math.rad(-wing), 0)
			bones.FinL2.Transform = CFrame.Angles(0, math.rad(wing * 0.7), 0)
			bones.FinR2.Transform = CFrame.Angles(0, math.rad(-wing * 0.7), 0)
		end,
	}
end

return Whale
