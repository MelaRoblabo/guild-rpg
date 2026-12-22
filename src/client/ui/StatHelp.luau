--!strict
-- 能力の説明の入口（小さな ? の丸札）。押すと説明の窓（screens/StatHelp）を重ねる。
-- 置き場所は能力の行のすぐそば（見出しの行の右端など。各画面で置く）。そばに空きがない面は attach で題の札の右に置く。

local Components = require("./Components")
local Create = require("./Create")
local Nav = require("./Nav")
local Tokens = require("./Tokens")

local C = Tokens.color
local new = Create.new

local StatHelp = {}

local HIT = 66 -- 押せる広さ（tap-min）
local DOT = 40 -- 見える丸
local GAP = 10 -- 題の札との間

-- ? の丸札。押せる広さは 66、見える丸は小さく（保護のピンと同じ作り：D-303）。
-- dot：見える丸の直径（低い見出しの行に置くときは小さく）。並びの行より手前に描く
-- screen：開く窓（省略時は能力の説明。ギルドの説明は GuildHelp：D-499）
function StatHelp.button(dot0: number?, screen: string?): TextButton
	local d = dot0 or DOT
	local b: TextButton = new("TextButton", {
		Name = "StatHelp",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(HIT, HIT),
		ZIndex = 20,
	})
	local dot: Frame = new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(d, d),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = b,
	})
	Components.backdrop(dot, "pill", { material = "tab" }) -- 押せる丸札の部品（D-395）
	local glyph = Components.text({
		text = "?",
		size = math.floor(d * 0.65),
		color = C.inkLight,
		font = Tokens.font.display,
	})
	glyph.AutomaticSize = Enum.AutomaticSize.None
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.ZIndex = 22
	glyph.Parent = dot
	Components.zAll(dot, 21)
	glyph.ZIndex = 22
	b.Activated:Connect(function()
		Nav.open(screen or "StatHelp")
	end)
	return b
end

-- 能力の面（Components.panel の外枠）の上の縁、題の札のすぐ右に置く（能力の行の近くに空きがない面だけ：転生の加算・比べる・完了）
function StatHelp.attach(panel: Frame): TextButton
	local b = StatHelp.button()
	b.Parent = panel
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.Position = UDim2.fromOffset(20 - (HIT - DOT) / 2, 0)
	local plaque = panel:FindFirstChild("TitlePlaque") :: GuiObject?
	if plaque then
		-- 題の札は文字の幅で伸びるので、描かれた幅から位置を決める（UIScale の分は面の幅の比で戻す）
		local function place()
			local designW = panel.Size.X.Offset
			if designW <= 0 or panel.AbsoluteSize.X <= 0 then
				return
			end
			local w = plaque.AbsoluteSize.X * designW / panel.AbsoluteSize.X
			b.Position = UDim2.fromOffset(plaque.Position.X.Offset + w + GAP - (HIT - DOT) / 2, 0)
		end
		plaque:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		task.defer(place)
	end
	return b
end

return StatHelp
