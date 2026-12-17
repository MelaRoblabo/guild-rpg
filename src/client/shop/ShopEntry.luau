--!strict
-- メイン画面のショップの入口（D-459）。ほかのボタンと同じ木と真鍮のカードの部品（縁は金）に、
-- 金貨と宝石の袋の絵（Images.shop.entry）と「Shop」。目立たせるのは絵と動きで：光がときどき横切り、絵がゆっくり脈打つ
-- （動きを減らす設定では止める）。2026-12-17 にユーザーの判断で紅紫の地をやめ、世界観になじませた。
-- 勧めすぎない（D-458：窓は1日1回まで）ため、入口は光るだけで、赤い丸・数字で急かさない。

local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local ShopEntry = {}

local SIZE = 92

function ShopEntry.build(onClick: () -> ()): TextButton
	-- ほかのボタンと同じ木と真鍮の質感（カードの部品・押せる茶：D-395）。縁だけ金にして、ほかの茶のボタンと分ける
	local b = Components.skin("card", {
		name = "ShopEntry",
		size = UDim2.fromOffset(SIZE, SIZE),
		button = true,
		material = "tab",
		grain = 0.55,
	}) :: TextButton
	Components.corner(12).Parent = b
	Components.stroke(C.ctaGoldRim, 2).Parent = b
	b:SetAttribute("Sfx", "ui_tap")
	local pic: Frame = new("Frame", {
		Name = "Art",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -10),
		Size = UDim2.fromOffset(SIZE - 8, SIZE - 8),
		BackgroundTransparency = 1,
		ZIndex = 22,
		Parent = b,
	})
	Art.put(pic, Art.shop("entry"), { zIndex = 23 })
	local word = Components.text({
		text = Words.shop.open,
		size = 21,
		color = C.inkWhite,
		font = Tokens.font.display,
		stroke = true,
	})
	word.AnchorPoint = Vector2.new(0.5, 1)
	word.Position = UDim2.new(0.5, 0, 1, -2)
	word.ZIndex = 24
	word.Parent = b
	b.Activated:Connect(onClick)

	if not Motion.reduced() then
		-- ゆっくり脈打つ（絵だけ）
		local scale = new("UIScale", { Scale = 1, Parent = pic }) :: UIScale
		TweenService:Create(
			scale,
			TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.08 }
		):Play()
		-- 光が横切る（4秒ごと）
		local clip: Frame = new("Frame", {
			Name = "Shine",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 25,
			[CHILDREN] = { Components.corner(12) },
			Parent = b,
		})
		local bar: Frame = new("Frame", {
			Size = UDim2.new(0, 26, 1.6, 0),
			Position = UDim2.fromScale(-0.5, -0.3),
			Rotation = 20,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			ZIndex = 25,
			[CHILDREN] = {
				new("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			},
			Parent = clip,
		})
		task.spawn(function()
			while bar.Parent do
				bar.Position = UDim2.fromScale(-0.5, -0.3)
				TweenService
					:Create(bar, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(1.3, -0.3) })
					:Play()
				task.wait(4)
			end
		end)
	end
	return b
end

return ShopEntry
