--!strict
-- S-51 自動売却の設定（D-167・D-468・SetAutoSell）。宝箱の一覧の Auto Sell から重ねる羊皮紙の面。
--   - 線のスライドバー1本だけ（D-468）：装備スコアが線以下の品を、開けたときに売る。左端 = 0（売らない）、
--     右端 = 平均の15%上（autoSellMaxRatio）。目盛りは桁で等間隔。バーの上に今の線（Sell up to 1/N、0 は Off）。
--   - 線は「パーティの人が付けている装備の平均に対する割合」で保存するので、装備が育てば線も上がる。
--   - 触ったらすぐ効く（保存ボタンなし）。閉じるのは右上の ×。
--   - 「保護・装備中・商人で買った品・特産品・レリックは売らない」「売却用アイテムは常に売る」は変えられないので出さない（Q19）。

local AutoSell = require("@game/ReplicatedStorage/Core/AutoSell")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Nav = require("../../ui/Nav")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local WarehouseCommon = require("./WarehouseCommon")
local master = require("../../Master")

local C = Tokens.color
local I = WarehouseCommon.icon
local new = Create.new
local CHILDREN = Create.Children

local function build(_params: any?, api: Nav.Api): Nav.Built
	local frame: Frame = new("Frame", {
		Name = "AutoSell",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local busy = false
	local panel, content = Components.panel({
		size = UDim2.fromOffset(640, 260),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = I.recycle,
	})
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 20
	close.Parent = panel

	local rows: Frame = new("Frame", {
		Name = "Rows",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = content,
	})

	local render: () -> ()
	local function set(ratio: number)
		if busy then
			return
		end
		busy = true
		Session.sendAndWait({ type = "SetAutoSell", ratio = ratio })
		busy = false
		render()
	end

	render = function()
		rows:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local ratio = (view.settings.autoSell and view.settings.autoSell.ratio) or 0
		local r1: Frame = new("Frame", {
			Name = "Row1",
			Size = UDim2.new(1, 0, 0, 140),
			BackgroundColor3 = C.ch75,
			[CHILDREN] = { Components.corner(6), Components.padding(0, 16, 0, 16) },
			Parent = rows,
		})
		local lo, hi = AutoSell.sliderRange(view, master)
		local slider = WarehouseCommon.lineSlider({
			name = "Line",
			width = 576,
			ratio = ratio,
			lo = lo,
			hi = hi,
			lineOf = function(r: number): number
				return AutoSell.line(view, r, master)
			end,
			onPick = set,
		})
		slider.AnchorPoint = Vector2.new(0.5, 0.5)
		slider.Position = UDim2.fromScale(0.5, 0.5)
		slider.Parent = r1
	end

	render()
	local conn = Session.changed:connect(function()
		if not busy then
			render()
		end
	end)
	return {
		frame = frame,
		destroy = function()
			conn.disconnect()
		end,
	}
end

Nav.register("AutoSell", build)

return {}
