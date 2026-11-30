--!strict
-- ゴールドを使う画面のゴールドの札（D-327）。メイン画面（Hub の右上の列：D-308）と同じ位置＝Roblox の上の帯の右端に、
-- 常に出す。画面ごとに別の位置に作らない。減ったときは札を金色にして、その下に減った額を浮かべる（D-269 のカウント）。
--   GoldBand.attach(parent)：画面の Frame に札を置き、Session の変化で数字を直す。戻り値は外すときの関数。

local GuiService = game:GetService("GuiService")

local Components = require("./Components")
local HubState = require("../hub/HubState")
local Motion = require("./Motion")
local Root = require("./Root")
local Session = require("../Session")
local Tokens = require("./Tokens")

local C = Tokens.color

local GoldBand = {}

function GoldBand.attach(parent: Frame): () -> ()
	local view = Session.view
	local shown = if view then view.gold or 0 else 0
	local chip = Components.chip(Components.icon.coin, HubState.formatNumber(shown))
	chip.Name = "GoldBand"
	chip.AnchorPoint = Vector2.new(1, 0)
	chip.ZIndex = 30
	chip.Parent = parent
	local label: TextLabel? = nil
	for _, d in chip:GetDescendants() do
		if d:IsA("TextLabel") and d.Text == HubState.formatNumber(shown) then
			label = d
		end
	end
	-- Hub の placeTopRow と同じ置き方（上の帯の高さの中央・右から 16px。画面の px を基準の単位に直す）
	local function place()
		local scale = math.max(Root.frame.scale, 0.01)
		local inset = GuiService.TopbarInset
		local barH = if inset.Height > 0 then inset.Height else 58
		local h = 44 / scale
		chip.Size = UDim2.fromOffset(0, h)
		chip.Position = UDim2.new(1, -16 / scale, 0, (inset.Min.Y + barH / 2) / scale - h / 2)
	end
	place()
	local c1 = Root.changed:connect(place)
	local c2 = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	local c3 = Session.changed:connect(function()
		local v = Session.view
		local gold = if v then v.gold or 0 else 0
		if gold == shown or label == nil then
			return
		end
		local l = label :: TextLabel
		if gold < shown then
			-- 使った直後：金色にして減った額を浮かべる（D-327 ②）
			l.TextColor3 = C.numHi
			Motion.floatText(chip, "−" .. HubState.formatNumber(shown - gold), C.warnDark)
			task.delay(1.5, function()
				if l.Parent then
					l.TextColor3 = C.inkLight
				end
			end)
		end
		Motion.countUp(l, shown, gold, { format = HubState.formatNumber, float = false })
		shown = gold
	end)
	return function()
		c1.disconnect()
		c2:Disconnect()
		c3.disconnect()
		chip:Destroy()
	end
end

return GoldBand
