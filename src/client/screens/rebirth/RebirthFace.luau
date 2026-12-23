--!strict
-- 新しい顔とギフト（D-322 ④）。同じキャラの顔なので、1つの枠の中に左から「転生前の顔 → 新しい顔」と並べる。
--   - 左（Before）は常に転生前の顔。顔を引き直しても、前に引いた顔は出さない（戻せない）。
--   - 真ん中に矢印（どちらからどちらに変わったか）。右（New）は今の顔で、少し大きく金の縁。
--   - ギフトが増える回（D-024）は、枠の下に New Gift の帯（名前と効果の1行）。
--   - 右下：New Face（見た目変更ポーション。個数つき、0個は「+」で購入の導線、購入は M9。ユニークは出さない）と
--     金の Nice（この顔に決めて能力へ）。New Face は演出（RebirthTransform）からもう一度。
--   - 右上の × は出さず、B・Esc でも閉じない（転生は完了まで抜けられない：D-323）。

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local RebirthCommon = require("./RebirthCommon")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local FreeSources = require("../../shop/FreeSources")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Offer = require("../../shop/Offer")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Fmt = require("../../ui/Fmt")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 顔1つ（見出し・肖像）。dim は転生前の顔（くすませる）
local function faceCard(name: string, caption: string, appearanceId: string, w: number, h: number, dim: boolean): Frame
	local col: Frame = new("Frame", {
		Name = name,
		Size = UDim2.fromOffset(w, h + 40),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
	local cap = Components.text({
		text = caption,
		size = 23,
		color = if dim then C.inkMid else C.inkDark,
		font = Tokens.font.display,
	})
	cap.LayoutOrder = 1
	cap.Parent = col
	-- 肖像はくぼんだ溝の中（D-395。AdvList のカードと同じ）
	local pic, picFill = Components.skin("well", {
		name = "Portrait",
		size = UDim2.fromOffset(w, h),
		material = "well",
	})
	pic.LayoutOrder = 2
	pic.Parent = col
	if not dim then
		-- 新しい顔の金の縁（溝の縁の上に重ねる）
		new("Frame", {
			Name = "NewRim",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 4,
			[CHILDREN] = { Components.corner(10), Components.stroke(C.ctaGoldRim, 6) },
			Parent = pic,
		})
	end
	if not Portrait.fill(picFill, appearanceId, dim) then
		local pl = Components.text({ text = appearanceId, size = 21, color = C.inkLight, font = Tokens.font.number })
		pl.AnchorPoint = Vector2.new(0.5, 0.5)
		pl.Position = UDim2.fromScale(0.5, 0.5)
		pl.ZIndex = 3
		pl.Parent = pic
	end
	return col
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local r = view and view.rebirthSession
	local frame = Screen.scene("RebirthFace")
	if not r or not r.appearance or r.stage ~= "appearance" then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local adv = view.adventurers[r.adventurerUid]
	local a = r.appearance
	local band = Root.bandBottom()
	local busy = false

	-- 1つの枠：転生前の顔 → 新しい顔
	local job = master.jobs[adv.jobId]
	local panel, content = Components.panel({
		size = UDim2.fromOffset(1000, Screen.fitAboveActions(band + 16, 486)),
		position = UDim2.new(0.5, 0, 0, band + 16),
		anchor = Vector2.new(0.5, 0),
		title = adv.name,
	})
	panel.Name = "Faces"
	panel.Parent = frame
	local tags = Components.chip(if job and job.attackType == "magic" then "@job_magic" else "@job_physical", {
		if job then Loc.jobName(job) else adv.jobId,
		RebirthCommon.icon.rebirth,
		tostring(adv.rebirthCount + 1),
	}, C.inkLight)
	tags.AnchorPoint = Vector2.new(1, 0.5)
	tags.Position = UDim2.new(1, -96, 0, 0)
	tags.ZIndex = 8
	tags.Parent = panel
	new("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})
	local faces: Frame = new("Frame", {
		Name = "Row",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 370),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 28),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local before = faceCard("Before", "Before", a.originalId, 250, 270, true)
	before.LayoutOrder = 1
	before.Parent = faces
	local arrow = Components.text({ text = "▶", size = 40, color = C.ctaGoldLow, font = Tokens.font.display })
	arrow.Name = "Arrow"
	arrow.LayoutOrder = 2
	arrow.Parent = faces
	local after = faceCard("New", "New", a.currentId, 300, 320, false)
	after.LayoutOrder = 3
	after.Parent = faces

	-- ギフトが増える回（D-024）：枠の下の帯
	if r.giftId then
		local gift = master.gifts[r.giftId]
		-- 金の丸札の部品（D-395）。外の枠に下地、中の列に語を並べる（並べる枠には下地を敷けないため）
		local stripOuter: Frame = new("Frame", {
			Name = "NewGift",
			LayoutOrder = 2,
			Size = UDim2.fromOffset(0, 48),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.rewardGlow,
			[CHILDREN] = {
				Components.corner(24),
				Components.stroke(C.ctaGoldRim, 3),
			},
			Parent = content,
		})
		local strip: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromOffset(0, 48),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 2,
			[CHILDREN] = {
				Components.padding(0, 20, 0, 20),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 14),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = stripOuter,
		})
		Components.backdrop(stripOuter, "pill", { material = "on" })
		for i, t in
			{
				{ "◆ " .. Fmt.src(Words.giftNew), C.inkMid, Tokens.font.bodyStrong },
				{ if gift then gift.nameEn else r.giftId, C.inkDark, Tokens.font.display },
				{ if gift and gift.descEn then gift.descEn else "", C.inkDark, Tokens.font.number },
			}
		do
			local l = Components.text({ text = t[1], size = 23, color = t[2], font = t[3] })
			l.LayoutOrder = i
			l.Parent = strip
		end
	end

	-- 右下：New Face と Nice
	local actions = Screen.actionRow(frame)
	if not adv.uniqueId then
		local potions = (view.items and view.items.itm_potion_appearance_change) or 0
		local reroll = Components.button({
			kind = "blue",
			width = 300,
			icon = RebirthCommon.icon.look,
			label = Words.newFace,
			cost = if potions > 0
				then tostring(potions)
				else (Offer.cost("itm_potion_appearance_change") or Components.icon.plus),
			costIcon = "",
			name = "NewFace",
			glyph = "X",
			onClick = function()
				if busy then
					return
				end
				if potions <= 0 then
					-- 手鏡を買う（Roblox の購入画面を重ね、閉じるとこの画面に戻る：D-226 ④・D-458 ③⑥）
					if not Offer.buy("itm_potion_appearance_change", "rebirth_face", actions) then
						Motion.reason(actions, Words.reason.noMirror) -- 有料の抽選を買えない人
					end
					return
				end
				busy = true
				local was = a.currentId
				local res = Session.sendAndWait({ type = "RebirthAppearanceReroll" })
				busy = false
				if res and res.ok then
					require("../../audio/Sfx").play("look_change") -- 見た目の引き直し（D-393）
					api.replace("RebirthTransform", { from = was })
				end
			end,
		})
		reroll.LayoutOrder = 1
		reroll.Parent = actions
		if potions <= 0 then
			Offer.window("itm_potion_appearance_change", "rebirth_face")
			-- 無料の入手先のうち、まだもらえるクエスト（課金だけを見せない：D-331 ②と同じ札）
			for _, src in FreeSources.of("itm_potion_appearance_change", view, Game.query.quests(view, master), master) do
				if src.left and src.total then
					local free = Components.chip("✔", {
						Loc.fmt((Words.source :: any)[src.kind], src.done, src.total),
						"▶",
						RebirthCommon.icon.look,
					}, C.bronzeHi)
					free.Name = "FreeMirror"
					free.LayoutOrder = 0
					free.Parent = actions
					break
				end
			end
		end
	end
	local nice = Components.button({
		kind = "gold",
		width = 300,
		icon = "★",
		label = "Nice",
		name = "Nice",
		glyph = "A",
		onClick = function()
			if busy then
				return
			end
			busy = true
			local res = Session.sendAndWait({ type = "RebirthAppearanceChoose" })
			busy = false
			if res and res.ok then
				api.replace("RebirthCharge")
			end
		end,
	})
	nice.LayoutOrder = 2
	nice.Parent = actions
	return { frame = frame, scrim = 1, locked = true, refreshOnPurchase = true }
end

Nav.register("RebirthFace", build)

return {}
