--!strict
-- 開封演出のカットイン：その品で強くなる冒険者の板が、画面の手前へ飛び込む。
--   3D の空間には置かず、画面の層（GUI）に描く。3D に置くと、手前の宝箱が板を突き抜けたり、
--   演出で落とした画面の明るさ（FxLighting の露出）で顔が真っ暗に沈んだりするため。
--   板：信頼度の色の縁／背中から光が当たっている地（顔の輪郭が地から浮く）／顔／横切る光の帯。後ろに光の筋。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Create = require("../ui/Create")
local Components = require("../ui/Components")
local Motion = require("../ui/Motion")
local Portrait = require("../ui/Portrait")

local new = Create.new

local CutInBoard = {}

local W, H = 430, 540 -- 板の大きさ（基準の単位）
local TILT = -6 -- 止まったときの傾き（度）
local REST = UDim2.new(0.5, -250, 0.5, 14) -- 止まる所（画面の左寄り。宝箱は右に見える）
local WHITE = Color3.new(1, 1, 1)

local function tween(
	o: Instance,
	s: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	TweenService:Create(o, TweenInfo.new(s, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
		:Play()
end

-- 顔の後ろの地：上は色の明るい面、下は暗い面。真ん中に背中からの光（顔のカードでも使う）
function CutInBoard.backlight(parent: GuiObject, color: Color3, z: number)
	local ground: Frame = new("Frame", {
		Name = "Ground",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	})
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(70, 52, 38), 0.35), Color3.fromRGB(48, 34, 26))
	g.Parent = ground
	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = ground
	end
	new("ImageLabel", {
		Name = "Halo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(1, 0.84),
		BackgroundTransparency = 1,
		Image = Art.fx("orb") or "",
		ImageColor3 = color:Lerp(WHITE, 0.55),
		ImageTransparency = 0.15,
		ZIndex = z + 1,
		Parent = parent,
	})
end

-- 顔の絵を先に読み込む（演出の始めに呼ぶ。読み込みが間に合わないと、顔のない板が飛び込む）
function CutInBoard.preload(appearanceId: string)
	local img = Portrait.image(appearanceId)
	if img == nil then
		return
	end
	task.spawn(function()
		local probe = Instance.new("ImageLabel")
		probe.Image = img
		pcall(function()
			ContentProvider:PreloadAsync({ probe })
		end)
		probe:Destroy()
	end)
end

-- 板を飛び込ませる。戻り値を呼ぶと右へ抜けて消える
function CutInBoard.show(holder: Frame, appearanceId: string, color: Color3): () -> ()
	local rays: ImageLabel = new("ImageLabel", {
		Name = "CutInRays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = REST,
		Size = UDim2.fromOffset(500, 500),
		BackgroundTransparency = 1,
		Image = Art.fx("rays") or "",
		ImageColor3 = color,
		ImageTransparency = 1,
		ZIndex = 3,
		Parent = holder,
	})
	local board: Frame = new("Frame", {
		Name = "CutIn",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(-0.3, 0, 0.5, 40),
		Rotation = -16,
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = Color3.fromRGB(48, 34, 26),
		BorderSizePixel = 0,
		ZIndex = 7,
		[Create.Children] = { Components.corner(10) },
		Parent = holder,
	})
	CutInBoard.backlight(board, color, 8)
	Portrait.fill(board, appearanceId)
	local bust = board:FindFirstChild("Bust")
	if bust and bust:IsA("ImageLabel") then
		bust.ZIndex = 10
		bust.ScaleType = Enum.ScaleType.Crop -- 縦長の板いっぱいに（下にすき間を残さない）
	end
	-- 横切る光の帯（板の中だけ。傾いた枠は子を切り抜けないので、面のグラデーションの透明度で動かす）
	local sheen: Frame = new("Frame", {
		Name = "Sheen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 11,
		[Create.Children] = { Components.corner(10) },
		Parent = board,
	})
	local sg = Instance.new("UIGradient")
	sg.Rotation = 25
	sg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, if Motion.reduced() then 0.8 else 0.45),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sg.Offset = Vector2.new(-1, 0)
	sg.Parent = sheen
	-- 縁：外は信頼度の色の金属、内は細い暗い線
	local rim = Components.stroke(WHITE, 9)
	local rg = Instance.new("UIGradient")
	rg.Rotation = 60
	rg.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color:Lerp(WHITE, 0.6)),
		ColorSequenceKeypoint.new(0.45, color),
		ColorSequenceKeypoint.new(0.75, color:Lerp(Color3.new(0, 0, 0), 0.35)),
		ColorSequenceKeypoint.new(1, color:Lerp(WHITE, 0.3)),
	})
	rg.Parent = rim
	rim.Parent = board

	tween(board, 0.26, { Position = REST, Rotation = TILT }, Enum.EasingStyle.Back)
	tween(rays, 0.35, { ImageTransparency = 0.35, Size = UDim2.fromOffset(1150, 1150) })
	tween(rays, 3, { Rotation = 60 }, Enum.EasingStyle.Linear)
	task.delay(0.24, function()
		if board.Parent then
			tween(sg, 0.55, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
			-- 止まっている間もわずかに流れる（張り付いて見えないように）
			tween(board, 1.6, { Position = REST + UDim2.fromOffset(26, 0) }, Enum.EasingStyle.Linear)
		end
	end)
	return function()
		tween(
			board,
			0.2,
			{ Position = UDim2.new(1.35, 0, 0.5, -20), Rotation = 4 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		tween(rays, 0.18, { ImageTransparency = 1 })
		task.delay(0.24, function()
			board:Destroy()
			rays:Destroy()
		end)
	end
end

return CutInBoard
