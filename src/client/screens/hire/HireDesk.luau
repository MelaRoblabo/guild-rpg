--!strict
-- S-21 Hire（D-326 ②。ガチャのページの形）。ギルドの分かれ道（S-20）から開く。問い＝「雇う？」
--   - 今週の訪問者（D-158・D-170）の専用の絵を画面いっぱいに出し、絵の左に用意した表示枠に情報を出す：
--     This Week's Visitor・名前・職業・ギフト（押すと効き目：D-315）・「▲ 3% each (usually 0.5%)」（候補1人ごとの出やすさ。
--     % の例外：D-326 ⑥）・残り日数・Odds（確率の表）。持っていれば「Already in your guild」。
--     専用の横長の絵ができるまでは、ユニークのバストアップを大きく出す（仮）。
--   - 画面下は共通の帯：Members（在籍の数。常に出す：D-326 ⑥）・Pick 1 of N（候補の数）・Free rerolls（面接の無料の引き直し）、
--     右に金の Hire（ベル＋雇用費）。閉じるのは右上の ×（D-461。D-326 ⑤ の Back から変えた）。ゴールドは帯の右端（D-327）。
--   - Hire は押せない色でも押せて、理由を1行（Not enough gold／Hero limit reached. Upgrade it in Guild first：D-264 ②）。
--   - Hire の左上の角＝新しいパーティ枠（空のパーティ）があるときだけ光る印（D-232 ①）。
--   途中の雇用があれば、開いたときにその続き（求人票・引き直し）へ進む（D-131）。

local Game = require("@game/ReplicatedStorage/Core/Game")
local Party = require("@game/ReplicatedStorage/Core/Party")
local HallStage = require("../../guild/HallStage")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HireCommon = require("./HireCommon")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local STRIP_H = 140 -- 画面下の共通の帯の高さ（右下のボタンの列 85 が縁にかからない高さ）

local function count(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

-- 0.03 → "3"、0.005 → "0.5"
local function pct(p: number): string
	local s = string.format("%.2f", p * 100)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	return s
end

local function chipRow(parent: GuiObject, order: number): Frame
	return new("Frame", {
		Name = "Row" .. order,
		LayoutOrder = order,
		Size = UDim2.fromOffset(0, 52),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 6,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
end

-- 語つきの札（意味が1つに決まらない数字には語：D-264）。label は薄い色、value は白
local function labeled(parent: GuiObject, order: number, icon: string, label: string?, value: string, warn: boolean?)
	local chip =
		Components.chip(icon, if label then { label, value } else value, if warn then C.warnDark else C.bronzeHi)
	chip.LayoutOrder = order
	chip.ZIndex = 9
	chip.Parent = parent
	if warn then
		for _, d in chip:GetDescendants() do
			if d:IsA("TextLabel") then
				d.TextColor3 = C.warnDark
			end
		end
	end
	return chip
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	-- 途中の雇用があれば続きへ（D-131）
	if view and view.hireSession then
		task.defer(function()
			if view.hireSession.pickedIndex then
				api.replace("HireReroll")
			else
				api.replace("HirePostings")
			end
		end)
	end
	local band = Root.bandBottom()
	local frame = HireCommon.scene("HireDesk")
	-- 背景は後ろの模型（その場所へ寄る）。模型がないときだけ、絵の上に暗い膜を重ねて敷く
	if HallStage.isOpen() then
		HallStage.focus("hire")
	else
		Screen.backdrop(frame, "guild_hall", 0.55)
	end
	-- 閉じるのは右上の ×（ギルドのほかの画面とそろえる：D-461）
	Screen.closeTopRight(frame, function()
		api.close()
	end)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local oddsOpen = false

	local render: () -> ()
	render = function()
		body:ClearAllChildren()
		local v = Session.view
		if v == nil then
			return
		end
		local now = Session.now()
		local K = master.K
		local visitor = Game.query.weeklyVisitor(v, now, master)
		local u = if visitor and visitor.uniqueId then master.uniques[visitor.uniqueId] else nil

		-- ピックアップの絵（画面いっぱい。専用の絵ができるまではバストアップを右に大きく：仮）
		local art: Frame = new("Frame", {
			Name = "PickupArt",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -40, 1, -STRIP_H + 20),
			Size = UDim2.fromOffset(620, 640),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = body,
		})
		if u then
			Portrait.fill(art, u.appearanceId)
		end
		-- 絵の左の表示枠：文字が読めるように左を暗くする（絵の側で暗くしておく前提の仮）
		new("Frame", {
			Name = "InfoShade",
			Size = UDim2.new(0, 720, 1, 0),
			BackgroundColor3 = C.ch05,
			BackgroundTransparency = 0,
			ZIndex = 3,
			[CHILDREN] = {
				new("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.15),
						NumberSequenceKeypoint.new(0.7, 0.4),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			},
			Parent = body,
		})
		Screen.title(body, Components.icon.bell, Words.hire)

		local info: Frame = new("Frame", {
			Name = "Info",
			Position = UDim2.fromOffset(40, band + 100),
			Size = UDim2.fromOffset(640, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 6,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = body,
		})
		if u and visitor then
			local ribbon = Components.chip("@special", Words.thisWeek, C.rewardGlow)
			ribbon.LayoutOrder = 1
			ribbon.ZIndex = 7
			ribbon.Parent = info
			local name = Components.text({ text = u.name, size = 50, color = C.inkWhite, font = Tokens.font.display })
			name.LayoutOrder = 2
			name.ZIndex = 7
			name.Parent = info
			-- 職業とギフト（ギフトは押すと効き目：D-315）
			local row = chipRow(info, 3)
			local job = master.jobs[u.jobId]
			local jobChip = Components.chip(
				if HireCommon.attackStat(u.jobId) == "mag" then "@job_magic" else "@job_physical",
				if job then Loc.jobName(job) else u.jobId,
				C.bronzeHi
			)
			jobChip.LayoutOrder = 1
			jobChip.ZIndex = 8
			jobChip.Parent = row
			for i, g in u.giftIds or {} do
				local gift = master.gifts[g]
				local tap: TextButton = new("TextButton", {
					Name = "Gift_" .. g,
					LayoutOrder = 1 + i,
					Text = "",
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(0, 46),
					AutomaticSize = Enum.AutomaticSize.X,
					ZIndex = 8,
					Parent = row,
				})
				local gc = Components.chip("✚", if gift then gift.nameEn else g, C.okGreen)
				gc.ZIndex = 9
				gc.Parent = tap
				tap.Activated:Connect(function()
					if gift and gift.descEn then
						Motion.reason(tap, gift.descEn)
					end
				end)
			end
			-- 出やすさと残り日数
			local row2 = chipRow(info, 4)
			if visitor.owned then
				labeled(row2, 1, Components.icon.check, nil, Words.inYourGuild)
			else
				labeled(
					row2,
					1,
					"@up",
					nil,
					Loc.fmt(Words.chanceEach, pct(visitor.chance))
						.. " "
						.. Loc.fmt(Words.usually, pct(K.specialVisitorChance))
				)
			end
			local days = math.max(1, math.ceil((visitor.nextWeekAt - now) / 86400))
			labeled(row2, 2, "@time", nil, if days <= 1 then Words.oneDayLeft else Loc.fmt(Words.daysLeft, days))
			-- Odds（確率の表）
			local odds = Components.button({
				kind = "brown",
				width = 150,
				height = 66,
				icon = "@unknown",
				label = Words.odds,
				name = "Odds",
				glyph = "Y",
				onClick = function()
					oddsOpen = not oddsOpen
					render()
				end,
			})
			odds.LayoutOrder = 5
			odds.Parent = info
			if oddsOpen then
				local panel, content = Components.panel({
					size = UDim2.fromOffset(520, 200),
					position = UDim2.fromOffset(700, band + 120),
				})
				panel.Name = "OddsTable"
				panel.ZIndex = 20
				panel.Parent = body
				new(
					"UIListLayout",
					{ Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content }
				)
				local lines = {
					{ Loc.name(u.name), if visitor.owned then "0%" else pct(visitor.chance) .. "%" },
					{ "Other special visitors", pct(K.specialVisitorChance) .. "%" },
				}
				-- 語と割合は別の札にする（1つの文字につなぐと自動翻訳が語を崩す：D-437）
				for i, l in lines do
					local line: Frame = new("Frame", {
						Name = "Line" .. i,
						LayoutOrder = i,
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						Parent = content,
						[CHILDREN] = {
							new("UIListLayout", {
								FillDirection = Enum.FillDirection.Horizontal,
								Padding = UDim.new(0, 12),
								SortOrder = Enum.SortOrder.LayoutOrder,
								VerticalAlignment = Enum.VerticalAlignment.Center,
							}),
						},
					})
					for j, part in { l[1], l[2] } do
						local t = Components.text({
							text = part,
							size = 23,
							color = C.inkDark,
							font = Tokens.font.bodyStrong,
						})
						t.LayoutOrder = j
						t.Parent = line
					end
				end
				local note = Components.text({
					text = "Per posting. Others are regular adventurers.",
					size = 21,
					color = C.ch28,
					font = Tokens.font.bodyStrong,
				})
				note.LayoutOrder = 9
				note.Parent = content
			end
		end

		-- 画面下の共通の帯（いまの情報）
		-- 帯の地：暗い木の窓の部品（D-395）
		local stripBg = Components.skin("frame", {
			name = "Strip",
			anchor = Vector2.new(0, 1),
			position = UDim2.new(0, -16, 1, 16), -- 左右と下の縁は画面の外へ出す（画面の端で縁が切れて見えないよう）
			size = UDim2.new(1, 32, 0, STRIP_H + 16),
			material = "wood",
			grain = 0.45,
		})
		stripBg.ZIndex = 8
		stripBg.Parent = body
		local members = count(v.adventurers)
		local roster = v.expansions.rosterSize
		local full = members >= roster
		local strip: Frame = new("Frame", {
			Name = "StripInfo",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 40, 1, -(24 + (85 - 60) / 2)), -- 右下のボタンの列と上下の真ん中をそろえる
			Size = UDim2.fromOffset(0, 60),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 9,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 12),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = body,
		})
		labeled(strip, 1, "@roster", Words.adventurers, members .. " / " .. roster, full)
		labeled(strip, 2, "@candidates", Words.pickOneOf, tostring(v.expansions.candidateSlots))
		labeled(strip, 3, Components.icon.reroll, Words.freeRerolls, tostring(K.hireFreeRerolls))

		-- 右下：Hire（金）
		local actions = HireCommon.actionRow(body)
		local cost = K.hireCost
		local canPay = v.gold >= cost
		local call = Components.button({
			kind = if full or not canPay then "disabled" else "gold",
			width = 300,
			icon = Components.icon.bell,
			label = Words.hire,
			name = "Call",
			cost = HubState.formatNumber(cost),
			glyph = "A",
			reason = if full then Words.reason.heroLimit elseif not canPay then Words.reason.notEnoughGold else nil,
			blocked = { reason = if full then "condition" else "gold", target = "hire" }, -- 計測（D-390）
			onClick = function()
				local r = Session.sendAndWait({ type = "HireStart" })
				if r and r.ok then
					Sfx.play("gold_spend") -- 雇用費を払った
					api.replace("HirePostings")
				end
			end,
		})
		call.LayoutOrder = 2
		call.Parent = actions
		-- 押せるときはベルを鳴らす（受付嬢を呼ぶ）。押せない色は Components の none のまま
		local callFace = call:FindFirstChild("Face")
		if callFace and not (full or not canPay) then
			callFace:SetAttribute("Sfx", "hire_greet")
		end
		Guide.mark(call, Guide.is("hire") and not full and canPay, 18, true) -- チュートリアルの雇う章（D-372 ②）
		-- 新しいパーティ枠（空のパーティ）があるときだけ、Hire の左上の角に光る印（D-232 ①）
		local emptyParty = false
		for _, p in v.parties or {} do
			if Party.isEmpty(p) then
				emptyParty = true
			end
		end
		if emptyParty and not full then
			local mark: TextLabel = new("TextLabel", {
				Name = "HireMark",
				Text = "",
				TextSize = 21,
				FontFace = Tokens.font.number,
				TextColor3 = C.inkDark,
				BackgroundColor3 = C.rewardGlow,
				Position = UDim2.fromOffset(-12, -12),
				Size = UDim2.fromOffset(64, 32),
				ZIndex = 5,
				[CHILDREN] = { Components.corner(16), Components.stroke(C.bronze, 2) },
				Parent = call,
			})
			Components.setParts(mark, { Components.icon.party, "✚" })
		end
	end
	render()
	local conn = Session.changed:connect(render)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
		end,
	}
end

Nav.register("HireDesk", build)

return {}
