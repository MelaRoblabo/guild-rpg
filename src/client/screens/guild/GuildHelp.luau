--!strict
-- ギルドの機能の説明の窓（D-499）。ギルドの分かれ道（S-20）の題の横の ? から重ねる羊皮紙の面。
--   3行：Hire・Training・Upgrades のアイコン・語・何をする所か（文言は Words.guildHelp）。閉じるのは右上の ×。

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Nav = require("../../ui/Nav")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")

local C = Tokens.color
local new = Create.new

local WIDTH, ROW_H, GAP = 820, 104, 10
local ROWS = {
	{ key = "hire", icon = Components.icon.bell, word = Words.hire },
	{ key = "training", icon = "@train", word = Words.training },
	{ key = "upgrades", icon = "@expand", word = Words.upgrades },
}

local function build(_params: any?, api: Nav.Api): Nav.Built
	local frame: Frame = new("Frame", {
		Name = "GuildHelp",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(WIDTH, (ROW_H + GAP) * #ROWS - GAP + Tokens.spacing.panelPadPlaque + 24 + 20),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = Words.guildHelp.title,
	})
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 20
	close.Parent = panel
	new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })
	for i, r in ROWS do
		local row = Components.skin("card", {
			name = "Row_" .. r.key,
			size = UDim2.new(1, 0, 0, ROW_H),
			material = "card",
			grain = 0.55,
		})
		row.LayoutOrder = i
		row.Parent = content
		local icon = Components.text({ text = r.icon, size = 44, color = C.bronzeHi })
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 18, 0.5, 0)
		icon.ZIndex = 4
		icon.Parent = row
		local function text(t: string, size: number, color: Color3, font: Font, y: number, h: number)
			local l = Components.text({
				text = t,
				size = size,
				color = color,
				font = font,
				xAlign = Enum.TextXAlignment.Left,
			})
			l.AutomaticSize = Enum.AutomaticSize.None
			l.Position = UDim2.fromOffset(84, y)
			l.Size = UDim2.new(1, -100, 0, h)
			l.TextWrapped = true
			l.TextYAlignment = Enum.TextYAlignment.Top -- 1行の説明も見出しのすぐ下から
			l.ZIndex = 4
			l.Parent = row
		end
		text(r.word, Tokens.text.label, C.numHi, Tokens.font.display, 8, 32)
		text((Words.guildHelp :: any)[r.key], Tokens.text.caption, C.inkLight, Tokens.font.bodyStrong, 42, 54)
	end
	return { frame = frame }
end

Nav.register("GuildHelp", build)

return {}
