--!strict
-- レリックを手に入れた画面（D-444）。大型ダンジョンの最後の層を初めて走破して帰ってきたときに1回だけ出す。
--   - 羊皮紙の面（中央）に題「Relic Obtained!」。武器の絵を大きく、名前と固有の効果の1行。
--   - 武器の攻撃力（ATK）をカウントアップ（数字は増える瞬間だけ：D-218。共通の動き：D-269 ⑤）。
--   - 下に金の OK。× は右上（D-222）。品は倉庫に入っていて保護されている（D-444）。
--   params：{ uid }（倉庫の品の uid）

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local PIC = 180 -- 武器の絵の大きさ（画面の大きさ。ゲームの数値ではない）

local function build(params: any?, api: Nav.Api): Nav.Built
	local uid = (params or {}).uid
	local view = Session.view
	local item = if view and uid then view.equipment[uid] else nil
	local frame: Frame = new("Frame", {
		Name = "RelicGet",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	if item == nil then
		task.defer(function()
			if Nav.topId() == "RelicGet" then
				api.close()
			end
		end)
		return { frame = frame }
	end
	local relic = master.relics[item.relicId]
	local panel, content = Components.panel({
		size = UDim2.fromOffset(620, 470),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = { "@special", Words.great.relicObtained },
	})
	panel.Name = "Panel"
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel

	-- 武器の絵（暗い台の上。光の輪で特別さを見せる）
	local stage: Frame = new("Frame", {
		Name = "Stage",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(PIC + 40, PIC + 20),
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.reward, 3) },
		Parent = content,
	})
	local pic: Frame = new("Frame", {
		Name = "Pic",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PIC, PIC),
		BackgroundTransparency = 1,
		Parent = stage,
	})
	if not Art.put(pic, Art.equip(item)) then
		local glyph = Components.text({ text = "⚔", size = 96, color = C.reward, font = Tokens.font.number })
		glyph.AutomaticSize = Enum.AutomaticSize.None
		glyph.Size = UDim2.fromScale(1, 1)
		glyph.Parent = pic
	end
	-- 名前と固有の効果
	local name = Components.text({
		text = Loc.gearName(item),
		size = Tokens.text.title,
		color = C.inkDark,
		font = Tokens.font.display,
	})
	name.Name = "Name"
	name.AnchorPoint = Vector2.new(0.5, 0)
	name.Position = UDim2.new(0.5, 0, 0, PIC + 36)
	name.Parent = content
	local info: Frame = new("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, PIC + 80),
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local atk =
		Components.text({ text = "ATK 0", size = Tokens.text.body, color = C.inkDark, font = Tokens.font.number })
	atk.Name = "Atk"
	atk.LayoutOrder = 1
	atk.Parent = info
	if relic and relic.descEn then
		local desc = Components.text({
			text = Loc.relicDesc(relic),
			size = Tokens.text.body,
			color = C.specialPurple,
			font = Tokens.font.bodyStrong,
		})
		desc.Name = "Desc"
		desc.LayoutOrder = 2
		desc.Parent = info
	end
	local power = math.floor(Formulas.bulkSellValue(item, master) or 0)
	task.defer(function()
		Sfx.play("reward_get")
		if atk.Parent then
			Motion.countUp(atk, 0, power, { prefix = "ATK ", float = false })
		end
		Motion.stamp(stage, Words.great.relic, C.reward, 150)
	end)

	local ok = Components.button({
		kind = "gold",
		width = 300,
		icon = "✔",
		label = Words.ok,
		name = "Primary",
		glyph = "A",
		onClick = api.close,
	})
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.Position = UDim2.new(0.5, 0, 1, -14)
	ok.Parent = content
	return { frame = frame }
end

Nav.register("RelicGet", build)

return {}
