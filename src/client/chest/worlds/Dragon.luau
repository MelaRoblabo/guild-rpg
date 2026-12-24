--!strict
-- 黒い竜：頭と首の模型と、翼の模型。骨で首・頭・あご・翼を動かし、目とひとみ（別の絵）を重ねる。頭は -Z の向き。
--   ゲームの中で作った模型には骨が付いてこないので、同じ名前の骨をここで足す（形は assets/fx/mesh の fx_dragon・fx_dragon_wings と同じ）。

local Art = require("../../ui/Art")
local Kit = require("./Kit")

local V = Vector3.new

type Joint = { name: string, parent: string?, cf: CFrame }
-- 骨の位置と向き（大きさ 1 のとき）
local HEAD: { Joint } = {
	{ name = "Neck1", cf = CFrame.new(0, -10.184, 0.93382, 1, 0, 0, 0, 0.99228, -0.12403, 0, 0.12403, 0.99228) },
	{
		name = "Neck2",
		parent = "Neck1",
		cf = CFrame.new(0, 3.882, 0, 1, 0, 0, 0, 0.98732, -0.15876, 0, 0.15876, 0.98732),
	},
	{
		name = "Neck3",
		parent = "Neck2",
		cf = CFrame.new(0, 4.0125, 0, 1, 0, 0, 0, 0.97778, 0.20963, 0, -0.20963, 0.97778),
	},
	{
		name = "Neck4",
		parent = "Neck3",
		cf = CFrame.new(0, 3.5403, 0, 1, 0, 0, 0, 0.74539, 0.66663, 0, -0.66663, 0.74539),
	},
	{
		name = "Head",
		parent = "Neck4",
		cf = CFrame.new(0, 5.6758, 0, 1, 0, 0, 0, 0.43974, 0.89812, 0, -0.89812, 0.43974),
	},
	{
		name = "Jaw",
		parent = "Head",
		cf = CFrame.new(0, 2.052, -1.3823, 1, 0, 0, 0, 0.84624, 0.5328, 0, -0.5328, 0.84624),
	},
}
-- 翼は左（L）だけ書き、右は左右を返して作る
local WING: { Joint } = {
	{
		name = "Arm",
		parent = "Root",
		cf = CFrame.new(-0.6, 2, 0, 0.53994, -0.67828, -0.4984, 0.4984, 0.7348, -0.46006, 0.67828, 0, 0.7348),
	},
	{
		name = "Fore",
		parent = "Arm",
		cf = CFrame.new(
			0,
			5.3075,
			0,
			0.9933,
			-0.069605,
			-0.092265,
			0.063206,
			0.9955,
			-0.070556,
			0.096761,
			0.064251,
			0.99323
		),
	},
	{
		name = "F1",
		parent = "Fore",
		cf = CFrame.new(
			0,
			6.4444,
			0,
			0.80321,
			-0.36811,
			-0.46835,
			0.010398,
			0.79476,
			-0.60683,
			0.59561,
			0.48254,
			0.64219
		),
	},
	{
		name = "F2",
		parent = "Fore",
		cf = CFrame.new(
			0,
			6.4444,
			0,
			0.55718,
			-0.59987,
			-0.5742,
			-0.56422,
			0.23386,
			-0.79181,
			0.60927,
			0.76515,
			-0.20816
		),
	},
	{
		name = "F3",
		parent = "Fore",
		cf = CFrame.new(
			0,
			6.4444,
			0,
			0.50503,
			-0.59455,
			-0.62566,
			-0.86051,
			-0.29067,
			-0.41838,
			0.066887,
			0.74968,
			-0.65841
		),
	},
	{
		name = "F4",
		parent = "Fore",
		cf = CFrame.new(
			0,
			6.4444,
			0,
			0.45415,
			-0.48567,
			-0.74691,
			-0.76687,
			-0.63983,
			-0.050239,
			-0.4535,
			0.5956,
			-0.66302
		),
	},
}
local ROOT = CFrame.new(0, -2.9833, -0.41209)
local HEAD_SIZE, HEAD_MID = V(10.615, 18.853, 16.452), V(0, -0.088, 0.029)
local WING_SIZE, WING_MID = V(43.052, 19.173, 2.868), V(0, 0.983, 0.412)
-- 翼は幅が大きく、上げたときに Roblox が 2048 に縮めた。骨の位置は縮める前の値で要るので、その分を戻す
local WING_BONE = 43.052 * 100 / 2048
local WING_AT = V(0, 1, 7) -- 首の模型から見た翼の付け根
local EYE = V(1.69, 5.3, -4.55) -- 目の位置（首の模型の原点から。左右は X を返す）
local EYE_OUT = V(0.66, -0.04, -0.75) -- 目の表面の向き（模型の目より、少し前へ向ける）
local EYE_TILT = 14 -- 目頭を下げる角度（度）
local EYE_WIDE = 0.86 -- 目の幅（模型の目に重なる大きさ）
local MOUTH = V(0, 3.4, -6.4) -- 口の中（同上）

export type Pose = {
	neck: number?, -- 首を前へ倒す角度（度。骨ごと）
	head: number?, -- 頭を下げる角度
	turn: number?, -- 首を横へ振る角度
	jaw: number?, -- あごを開く角度（元の絵で少し開いているので、負で閉じる）
	fold: number?, -- 翼：0＝広げきる、1＝たたむ
	flap: number?, -- 翼を前後にあおる角度（左右の付け根がずれないよう、翼全体で動かす）
	wing: Vector3?, -- 翼の付け根の位置（大きさ 1 のとき）
}
export type Dragon = {
	pose: (at: CFrame, p: Pose) -> (),
	eyes: (open: number, slit: number, size: number, power: number?, front: number?) -> (), -- まぶた・ひとみの太さ・front（真正面から見せる時に前へ向ける量）は 0〜1
	eyeAt: (side: number) -> Vector3,
	mouth: () -> CFrame, -- 口の中。-Z が吐く向き
	show: (on: boolean) -> (),
}

local Dragon = {}

local function mirrored(cf: CFrame): CFrame
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

local function addBone(parent: Instance, name: string, cf: CFrame, scale: number): Bone
	local b = Instance.new("Bone")
	b.Name = name
	b.CFrame = cf.Rotation + cf.Position * scale
	b.Parent = parent
	return b
end

-- scale 1 で首の高さ 19。模型がまだなければ nil
function Dragon.new(parent: Instance, scale: number, winged: boolean): Dragon?
	Kit.prepareMesh("dragon")
	local body = Kit.piece(parent, "dragon", Enum.PartType.Ball, { Name = "Dragon", Size = HEAD_SIZE * scale })
	if not body:IsA("MeshPart") then
		body:Destroy() -- 読み込めなかった。玉を出すより出さない
		return nil
	end
	local bones: { [string]: Bone } = {}
	local rest: { [string]: CFrame } = {}
	for _, j in HEAD do
		bones[j.name] = addBone(if j.parent then bones[j.parent] else body, j.name, j.cf, scale)
		rest[j.name] = (if j.parent then rest[j.parent] else CFrame.new()) * j.cf
	end
	local wings: BasePart? = nil
	local sides: { { [string]: Bone } } = {}
	if winged then
		Kit.prepareMesh("dragon_wings")
		local w = Kit.piece(parent, "dragon_wings", Enum.PartType.Ball, {
			Name = "DragonWings",
			Size = WING_SIZE * scale,
		})
		if w:IsA("MeshPart") then
			wings = w
			local root = addBone(w, "Root", ROOT, scale * WING_BONE)
			for s, tag in { "L", "R" } do
				local set: { [string]: Bone } = {}
				for _, j in WING do
					local cf = if s == 1 then j.cf else mirrored(j.cf)
					local from = if j.parent == "Root" then root else set[j.parent :: string]
					set[j.name] = addBone(from, j.name .. tag, cf, scale * WING_BONE)
				end
				sides[s] = set
			end
		else
			w:Destroy()
		end
	end

	-- 目：光彩とひとみを1枚の板に重ねる。まぶたは絵を縦につぶして見せる
	local eyes = {}
	for _, side in { -1, 1 } do
		-- まぶた：模型に描かれた目を隠す暗い板。目を閉じるとこれだけが残る
		local cover, lidImage = Kit.panel(
			parent,
			Art.fx("dragon_eye") or "",
			CFrame.new(),
			Vector2.one,
			Rect.new(0, 0, 256, 256),
			Color3.fromRGB(96, 78, 66),
			side > 0
		)
		local skin = lidImage.Parent :: SurfaceGui
		skin.LightInfluence = 1
		skin.Brightness = 1
		local board, iris = Kit.panel(
			parent,
			Art.fx("dragon_eye") or "",
			CFrame.new(),
			Vector2.one,
			Rect.new(0, 0, 256, 256),
			Color3.new(1, 1, 1),
			side > 0
		)
		iris.AnchorPoint = Vector2.new(0.5, 0.5)
		iris.Position = UDim2.fromScale(0.5, 0.5)
		local gui = iris.Parent :: SurfaceGui
		local pupil = Instance.new("ImageLabel")
		pupil.AutoLocalize = false
		pupil.BackgroundTransparency = 1
		pupil.Image = Art.fx("dragon_eye") or ""
		pupil.ImageRectSize = Vector2.new(256, 256)
		pupil.ImageRectOffset = Vector2.new(256, 0)
		pupil.AnchorPoint = Vector2.new(0.5, 0.5)
		pupil.Position = UDim2.fromScale(0.5, 0.52)
		pupil.ZIndex = 2
		pupil.Parent = gui
		table.insert(
			eyes,
			{ side = side, cover = cover, skin = skin, board = board, gui = gui, iris = iris, pupil = pupil }
		)
	end

	local headNow = CFrame.new() -- 頭の骨の今の動き（模型の原点から見た、元の位置との差）
	local base = CFrame.new()
	local lid, size, ahead = 0, 1, 0

	-- 目は眼窩にはめ、頭といっしょに動かす（カメラへは向けない。眉とまぶたの形で自然に隠れて、鋭く見える）
	local function place()
		local head = base * headNow
		for _, e in eyes do
			local at = head * (V(EYE.X * e.side, EYE.Y, EYE.Z) * scale)
			local out = head:VectorToWorldSpace(V(EYE_OUT.X * e.side * (1 - 0.65 * ahead), EYE_OUT.Y, EYE_OUT.Z)).Unit
			local wide = EYE_WIDE * size * scale
			e.board.CFrame = CFrame.lookAt(at + out * (0.13 + 0.12 * ahead) * scale, at + out * 2, head.UpVector)
				* CFrame.Angles(0, 0, math.rad(EYE_TILT * (1 - 0.5 * ahead) * e.side))
			e.board.Size = V(wide, wide * 0.8, 0.02)
			-- まぶたは模型の目にぴったり重ね、いつも同じ大きさにする
			local face = head:VectorToWorldSpace(V(EYE_OUT.X * e.side, EYE_OUT.Y, EYE_OUT.Z)).Unit
			local seat = at + face * 0.09 * scale
			e.cover.CFrame = CFrame.lookAt(seat, seat + face, head.UpVector)
				* CFrame.Angles(0, 0, math.rad(EYE_TILT * e.side))
			e.cover.Size = V(1.3 * scale, 1.25 * scale, 0.02)
		end
	end

	return {
		pose = function(at, p)
			base = at
			body.CFrame = at * CFrame.new(HEAD_MID * scale)
			local neck, turn = p.neck or 0, p.turn or 0
			local list = {
				Neck1 = CFrame.new(),
				Neck2 = CFrame.Angles(math.rad(-neck * 0.5), math.rad(turn * 0.4), 0),
				Neck3 = CFrame.Angles(math.rad(-neck), math.rad(turn * 0.6), 0),
				Neck4 = CFrame.Angles(math.rad(-neck), 0, math.rad(-turn * 0.5)),
				Head = CFrame.Angles(math.rad(-(p.head or 0)), 0, math.rad(-turn * 0.6)),
				Jaw = CFrame.Angles(math.rad(-(p.jaw or 0)), 0, 0),
			}
			local now = CFrame.new()
			for _, j in HEAD do
				bones[j.name].Transform = list[j.name]
				if j.name ~= "Jaw" then
					now = now * j.cf * list[j.name]
				end
			end
			-- 大きさは後でかけるので、位置だけ scale 倍する。模型の真ん中からの骨を、原点からに直す
			local mid = CFrame.new(HEAD_MID)
			local delta = mid * now * rest.Head:Inverse() * mid:Inverse()
			headNow = delta.Rotation + delta.Position * scale
			if wings then
				wings.CFrame = at
					* CFrame.new((p.wing or WING_AT) * scale)
					* CFrame.Angles(math.rad(p.flap or 0), 0, 0)
					* CFrame.new(WING_MID * scale)
				local fold = p.fold or 0
				for s, set in sides do
					local m = if s == 1 then 1 else -1
					set.Arm.Transform = CFrame.Angles(0, 0, math.rad(m * 26 * fold))
					set.Fore.Transform = CFrame.Angles(0, 0, math.rad(-m * 40 * fold))
					for i, name in { "F1", "F2", "F3", "F4" } do
						set[name].Transform = CFrame.Angles(0, math.rad(m * (5 - i) * 9 * fold), 0)
					end
				end
			end
			place()
		end,
		eyes = function(open, slit, wide, power, front)
			lid, size, ahead = math.clamp(open, 0, 1), wide, front or 0
			for _, e in eyes do
				e.gui.Enabled = lid > 0.02
				e.gui.Brightness = power or 2.6
				e.iris.Size = UDim2.fromScale(1, lid)
				e.pupil.Size = UDim2.fromScale(math.max(0.02, slit), 0.66 * lid)
			end
			place()
		end,
		eyeAt = function(side)
			return base * headNow * (V(EYE.X * side, EYE.Y, EYE.Z) * scale)
		end,
		mouth = function()
			return base * headNow * CFrame.new(MOUTH * scale)
		end,
		show = function(on)
			body.LocalTransparencyModifier = if on then 0 else 1
			if wings then
				wings.LocalTransparencyModifier = if on then 0 else 1
			end
			for _, e in eyes do
				e.gui.Enabled = on and lid > 0.02
				e.skin.Enabled = on
			end
		end,
	}
end

return Dragon
