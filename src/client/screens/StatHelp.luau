--!strict
-- 能力の説明の窓。雇用の面接・トレーニング・転生の能力の面の ? （ui/StatHelp）から重ねる羊皮紙の面。
--   - 5行：能力のアイコン（色）・語（STR など）・何に効くかの1行（06章 §3〜§6 の言い換え。文言は Words.statHelp）。
--   - 会心の上限と倍率の数字はマスターデータ（Constants.critCap・critMult）から入れる。
--   - 閉じるのは右上の ×（暗幕を押しても閉じる）。

local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Nav = require("../ui/Nav")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")
local Loc = require("../ui/Loc")

local C = Tokens.color
local new = Create.new

local STATS = { "str", "mag", "agi", "dex", "hp" }
local LABEL = { str = "STR", mag = "MAG", agi = "AGI", dex = "DEX", hp = "HP" }
-- 行は暗いカードなので、暗い地の能力の色（Guild UI stat-*-dark）
local STAT_COLOR: { [string]: Color3 } = {
	str = C.statStrDark,
	mag = C.statMagDark,
	agi = C.statAgiDark,
	dex = C.statDexDark,
	hp = C.statHpDark,
}
local ROW_H = 64

local function lineOf(key: string): string
	local W = Words.statHelp
	if key == "dex" then
		local K = master.K
		local mult = string.format("%g", K.critMult)
		return Loc.fmt(W.dex, math.floor(K.critCap * 100 + 0.5), mult)
	elseif key == "agi" then
		return Loc.fmt(W.agi, math.floor(master.K.extraActionCap * 100 + 0.5)) -- 連続行動（D-425）
	end
	return (W :: any)[key]
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local frame: Frame = new("Frame", {
		Name = "StatHelp",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(720, 0),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = Words.statHelp.title,
	})
	-- 高さは行の数から（行 64 × 5 ＋ 間 8 × 4 ＋ 面の余白）
	panel.Size = UDim2.fromOffset(720, ROW_H * #STATS + 8 * (#STATS - 1) + Tokens.spacing.panelPadPlaque + 24 + 20)
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 20
	close.Parent = panel

	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })
	for i, key in STATS do
		-- 行はカードの部品（D-395）
		local row = Components.skin("card", {
			name = "Row_" .. key,
			size = UDim2.new(1, 0, 0, ROW_H),
			material = "card",
			grain = 0.55,
		})
		row.LayoutOrder = i
		row.Parent = content
		local icon = Components.text({ text = "@stat_" .. key, size = 30, color = STAT_COLOR[key] or C.inkLight })
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 16, 0.5, 0)
		icon.ZIndex = 4
		icon.Parent = row
		local word = Components.text({
			text = LABEL[key],
			size = Tokens.text.label,
			color = C.inkLight,
			font = Tokens.font.number,
			xAlign = Enum.TextXAlignment.Left,
		})
		word.AnchorPoint = Vector2.new(0, 0.5)
		word.Position = UDim2.new(0, 60, 0.5, 0)
		word.ZIndex = 4
		word.Parent = row
		local line = Components.text({
			text = lineOf(key),
			size = Tokens.text.caption,
			color = C.inkLight,
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		line.AutomaticSize = Enum.AutomaticSize.None
		line.AnchorPoint = Vector2.new(0, 0.5)
		line.Position = UDim2.new(0, 130, 0.5, 0)
		line.Size = UDim2.new(1, -146, 1, -8)
		line.TextWrapped = true
		line.ZIndex = 4
		line.Parent = row
	end
	return { frame = frame }
end

Nav.register("StatHelp", build)

return {}
