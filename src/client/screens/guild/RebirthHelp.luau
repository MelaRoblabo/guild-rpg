--!strict
-- 転生のやり方の窓（D-497）。Upgrades で、転生の回数が条件の段の Upgrade（押せない色）か鍵の札を押すと重ねる羊皮紙の面。
--   - 上：あと何回か（params.left）。3行：上限レベルまで育てる → その人のページで Rebirth → 何が起きるか（顔が変わることも言う）。
--   - 下：転生にいちばん近い人（Rebirth.closest）の顔・名前・Lv と、その人のページを開く金の View Hero。
--     近い人がいなければ（全員これ以上転生できない）出さない。
--   - 閉じるのは右上の ×（暗幕を押しても閉じる）。文言は Words.rebirthHelp。

local Rebirth = require("@game/ReplicatedStorage/Core/Rebirth")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Loc = require("../../ui/Loc")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new

local WIDTH = 720
local STEP_H, HERO_H, GAP, LEFT_H = 64, 96, 8, 32

local function label(text: string, size: number, color: Color3, parent: GuiObject): TextLabel
	local t = Components.text({
		text = "",
		size = size,
		color = color,
		font = Tokens.font.bodyStrong,
		xAlign = Enum.TextXAlignment.Left,
	})
	t.AutomaticSize = Enum.AutomaticSize.None
	t.ZIndex = 4
	t.Parent = parent
	Loc.set(t, text)
	return t
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local left = (params and (params :: any).left) or 0
	local view = Session.view
	local uid = if view then Rebirth.closest(view, master) else nil
	local steps = { "level", "tap", "result" }
	local frame: Frame = new("Frame", {
		Name = "RebirthHelp",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(WIDTH, 0),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = Words.rebirthHelp.title,
	})
	local rowsH = LEFT_H + GAP + (STEP_H + GAP) * #steps + (if uid then HERO_H + GAP else 0) - GAP
	panel.Size = UDim2.fromOffset(WIDTH, rowsH + Tokens.spacing.panelPadPlaque + 24 + 20)
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -18, 0, 18)
	close.ZIndex = 20
	close.Parent = panel
	new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })

	-- あと何回（押せない理由の1行と同じ語）
	local need = label(Loc.fmt(Words.reason.expandNeedRebirths, left), Tokens.text.label, C.inkDark, content)
	need.TextXAlignment = Enum.TextXAlignment.Center
	need.Size = UDim2.new(1, 0, 0, LEFT_H)
	need.LayoutOrder = 0

	for i, key in steps do
		local row = Components.skin("card", {
			name = "Step_" .. key,
			size = UDim2.new(1, 0, 0, STEP_H),
			material = "card",
			grain = 0.55,
		})
		row.LayoutOrder = i
		row.Parent = content
		local n = label(tostring(i), 30, C.numHi, row)
		n.TextXAlignment = Enum.TextXAlignment.Center
		n.Size = UDim2.new(0, 56, 1, 0)
		local line = label(Loc.words("rebirthHelp." .. key), Tokens.text.caption, C.inkLight, row)
		line.Position = UDim2.fromOffset(60, 4)
		line.Size = UDim2.new(1, -76, 1, -8)
		line.TextWrapped = true
	end

	if view and uid then
		local adv = view.adventurers[uid]
		local row = Components.skin("card", {
			name = "Closest",
			size = UDim2.new(1, 0, 0, HERO_H),
			material = "tab",
			grain = 0.55,
		})
		row.LayoutOrder = #steps + 1
		row.Parent = content
		local well, fill = Components.skin("well", {
			name = "Face",
			position = UDim2.fromOffset(12, 12),
			size = UDim2.fromOffset(72, 72),
			material = "well",
		})
		well.ZIndex = 4
		well.Parent = row
		Portrait.fill(fill, adv.appearanceId)
		local ready = adv.level >= adv.levelCap
		local name = label(Loc.name(adv.name), Tokens.text.label, C.inkLight, row)
		name.Position = UDim2.fromOffset(98, 14)
		name.Size = UDim2.new(1, -98 - 256, 0, 32)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local state = label(
			if ready then Loc.words("rebirthHelp.ready") else Loc.lv(adv.level .. " / " .. adv.levelCap),
			Tokens.text.caption,
			if ready then C.numHi else C.inkLight,
			row
		)
		state.Position = UDim2.fromOffset(98, 48)
		state.Size = UDim2.new(1, -98 - 256, 0, 30)
		state.TextTruncate = Enum.TextTruncate.AtEnd
		local open = Components.button({
			kind = "gold",
			width = 230,
			height = 66,
			icon = "@roster",
			label = Words.rebirthHelp.view,
			name = "ViewHero",
			glyph = "A",
			onClick = function()
				api.replace("AdvDetail", { uid = uid }) -- 閉じると Upgrades に戻る
			end,
		})
		open.AnchorPoint = Vector2.new(1, 0.5)
		open.Position = UDim2.new(1, -14, 0.5, -2)
		open.ZIndex = 5
		open.Parent = row
	end
	return { frame = frame }
end

Nav.register("RebirthHelp", build)

return {}
