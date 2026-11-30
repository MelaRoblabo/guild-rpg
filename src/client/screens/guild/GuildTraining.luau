--!strict
-- S-23 Training（D-326 ③。新しいページ）。ギルドの分かれ道（S-20）から開く。問い＝「誰をゴールドで育てる？」
--   - 左＝ギルドの冒険者の一覧（アイコン・名前・職業・Lv・上限までの棒・右に1回の費用／上限なら Max／冒険中なら Away）。
--   - 右上＝練習場（トレーニング場の段の点・Max Lv・XP each・茶の Upgrade。トレーニング場の拡張はここで買う）。
--     踏破やお金が足りなければ押せない色で、押すと理由を1行（D-264 ②）。
--   - 右下＝選んだ人（名前・職業・Lv・「▲ up to N」か「Max」・次の Lv までの棒）。
--   - 右下のメイン＝金の Train（費用つき）。押し続けると約0.5秒で連続に入り、ゴールド・上限・指を離すまで続く（D-232 ⑦）。
--     押せない理由：On an adventure. Train after return／Max Lv N. Upgrade Training Grounds／Max Lv N. Rebirth to go higher／
--     Not enough gold。その左に茶の Back（D-326 ⑤）。ゴールドは帯の右端（D-327）。
--   冒険者の詳細（S-41）の Train は近道として残る（同じ語の理由）。

local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Training = require("@game/ReplicatedStorage/Core/Training")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ExpandInfo = require("../../guild/ExpandInfo")
local GoldBand = require("../../ui/GoldBand")
local HireCommon = require("../hire/HireCommon")
local HubState = require("../../hub/HubState")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 長押しの時間（冒険者の詳細と同じ仮の値。D-232 ⑦：値は M8-FX でマスターデータへ移す）
local DIM = 0.55 -- 背景の絵の上の暗い膜（札を読みやすく）
local HOLD_START = 0.5
local HOLD_STEP = 0.15

-- 押せない理由（nil＝押せる）
local function blockReason(view: any, adv: any): string?
	if Party.isAdventurerBusy(view, adv.uid) then
		return Words.reason.trainAway
	end
	local cap = Training.levelCap(adv, view, master)
	if adv.level >= cap then
		if adv.levelCap <= Training.facility(view, master).levelCap then
			return string.format(Words.reason.trainCap, cap)
		end
		return string.format(Words.reason.trainMax, cap)
	end
	if view.gold < Training.sessionCost(adv.level, master.K) then
		return Words.reason.notEnoughGold
	end
	return nil
end

local function bar(parent: GuiObject, order: number, ratio: number, w: number, h: number, color: Color3): Frame
	local track: Frame = new("Frame", {
		Name = "Bar",
		LayoutOrder = order,
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = C.barTrack,
		ZIndex = 7,
		[CHILDREN] = { Components.corner(h // 2) },
		Parent = parent,
	})
	new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(math.clamp(ratio, 0, 1), -4, 1, -4),
		BackgroundColor3 = color,
		ZIndex = 8,
		[CHILDREN] = { Components.corner(math.max(1, h // 2 - 2)) },
		Parent = track,
	})
	return track
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local band = Root.bandBottom()
	local frame = Screen.scene("GuildTraining")
	Screen.backdrop(frame, "guild_hall", DIM)
	Screen.title(frame, "@train", Words.training)
	local detachGold = GoldBand.attach(frame) -- D-327
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local selected: string? = params and (params :: any).uid or nil
	local busy, holding, held = false, false, false
	local render: () -> ()
	local function send(cmd: any): any?
		busy = true
		local r = Session.sendAndWait(cmd)
		busy = false
		return r
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		-- 並び：トレーニングできる人（Lv の高い順）→ 上限 → 冒険中
		local list = {}
		for uid, a in view.adventurers do
			local reason = blockReason(view, a)
			local rank = if reason == nil or reason == Words.reason.notEnoughGold
				then 0
				elseif Party.isAdventurerBusy(view, uid) then 2
				else 1
			table.insert(list, { a = a, rank = rank })
		end
		table.sort(list, function(x, y)
			if x.rank ~= y.rank then
				return x.rank < y.rank
			end
			if x.a.level ~= y.a.level then
				return x.a.level > y.a.level
			end
			return x.a.uid < y.a.uid
		end)
		if selected == nil or view.adventurers[selected] == nil then
			selected = if list[1] then list[1].a.uid else nil
		end

		-- 左：一覧
		local left, content = Components.panel({
			size = UDim2.fromOffset(760, 402),
			position = UDim2.fromOffset(40, band + 98),
			dark = true,
		})
		left.Name = "Adventurers"
		left.Parent = body
		local scroll: ScrollingFrame = new("ScrollingFrame", {
			Name = "List",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 8,
			ScrollBarImageColor3 = C.ch28,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
				Components.padding(2, 14, 2, 2),
			},
			Parent = content,
		})
		for i, e in list do
			local a = e.a
			local busyNow = Party.isAdventurerBusy(view, a.uid)
			local cap = Training.levelCap(a, view, master)
			local isSel = a.uid == selected
			local row: TextButton = new("TextButton", {
				Name = "Row_" .. a.uid,
				LayoutOrder = i,
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, 58),
				BackgroundColor3 = if isSel then C.ch28 else C.ch17,
				BackgroundTransparency = if busyNow then 0.4 else 0,
				[CHILDREN] = {
					Components.corner(8),
					Components.stroke(if isSel then C.selAmber else C.ch17, 3),
					Components.padding(0, 10, 0, 10),
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 12),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = scroll,
			})
			row.Activated:Connect(function()
				selected = a.uid
				render()
			end)
			local job = master.jobs[a.jobId]
			local icon = Components.text({
				text = if HireCommon.attackStat(a.jobId) == "mag" then "@job_magic" else "@job_physical",
				size = 26,
				color = C.bronzeHi,
				font = Tokens.font.number,
			})
			icon.LayoutOrder = 1
			icon.Parent = row
			local name = Components.text({
				text = a.name .. "  ·  " .. (if job then job.nameEn else a.jobId),
				size = 21,
				color = C.inkLight,
				font = Tokens.font.bodyStrong,
				xAlign = Enum.TextXAlignment.Left,
			})
			name.AutomaticSize = Enum.AutomaticSize.None
			name.Size = UDim2.fromOffset(250, 30)
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.LayoutOrder = 2
			name.Parent = row
			local lv = Components.chip("Lv", tostring(a.level), C.lvOrange)
			lv.LayoutOrder = 3
			lv.Parent = row
			bar(row, 4, a.level / math.max(1, cap), 120, 16, if a.level >= cap then C.okGreen else C.barFill)
			local chip = if busyNow
				then Components.chip("@cart_moving", Words.away, C.ch28)
				elseif a.level >= cap then Components.chip(Components.icon.check, Words.max, C.okGreen)
				else Components.chip(
					Components.icon.coin,
					HubState.formatNumber(Training.sessionCost(a.level, master.K))
				)
			chip.LayoutOrder = 5
			chip.Parent = row
		end

		-- 右上：練習場（トレーニング場）
		local facRow = ExpandInfo.rows(view, master, { "trainingLevel" })[1]
		local fac = Training.facility(view, master)
		local facPanel, facContent = Components.panel({
			size = UDim2.fromOffset(416, 220),
			position = UDim2.new(1, -40, 0, band + 98),
			anchor = Vector2.new(1, 0),
		})
		facPanel.Name = "TrainingGrounds"
		facPanel.Parent = body
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = facContent })
		local head = Components.text({
			text = Words.trainingGrounds .. "  " .. string.rep("●", facRow.bought) .. string.rep(
				"○",
				facRow.total - facRow.bought
			),
			size = 22,
			color = C.inkDark,
			font = Tokens.font.display,
		})
		head.LayoutOrder = 1
		head.Parent = facContent
		local facLine: Frame = new("Frame", {
			Name = "Values",
			LayoutOrder = 2,
			Size = UDim2.fromOffset(0, 46),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
				}),
			},
			Parent = facContent,
		})
		Components.chip("@up", { Words.maxLv, tostring(fac.levelCap) }, C.okGreen).Parent = facLine
		Components.chip("@train", { tostring(fac.expPerSession), Words.xpEach }, C.bronzeHi).Parent = facLine
		local up = Components.button({
			kind = if facRow.canBuy then "brown" else "disabled",
			width = 230,
			height = 56,
			icon = "🔨",
			label = Words.upgrade,
			cost = if facRow.step then HubState.formatNumber(facRow.step.gold) else nil,
			name = "UpgradeTraining",
			glyph = "X",
			reason = if facRow.canBuy then nil else ExpandInfo.blockReason(facRow, master),
			onClick = function()
				if busy or not facRow.canBuy then
					return
				end
				send({ type = "BuyExpansion", expansionId = facRow.id })
				render()
			end,
		})
		up.LayoutOrder = 3
		up.Parent = facContent

		-- 右下：選んだ人
		local adv = if selected then view.adventurers[selected] else nil
		local sumPanel, sum = Components.panel({
			size = UDim2.fromOffset(416, 170),
			position = UDim2.new(1, -40, 0, band + 330),
			anchor = Vector2.new(1, 0),
		})
		sumPanel.Name = "Selected"
		sumPanel.Parent = body
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sum })
		local reason: string? = nil
		if adv then
			local job = master.jobs[adv.jobId]
			local t = Components.text({
				text = adv.name .. "  " .. (if job then job.nameEn else adv.jobId),
				size = 25,
				color = C.inkDark,
				font = Tokens.font.display,
			})
			t.LayoutOrder = 1
			t.Parent = sum
			local cap = Training.levelCap(adv, view, master)
			local line: Frame = new("Frame", {
				Name = "Level",
				LayoutOrder = 2,
				Size = UDim2.fromOffset(0, 46),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
					}),
				},
				Parent = sum,
			})
			Components.chip("Lv", tostring(adv.level), C.lvOrange).Parent = line
			local note = Components.text({
				text = if adv.level < cap then "▲ " .. string.format(Words.upTo, cap) else Words.max,
				size = 23,
				color = if adv.level < cap then C.up else C.okGreen,
				font = Tokens.font.number,
			})
			note.Parent = line
			-- 次の Lv までの棒（語を左に添える：D-264）
			local nextRow: Frame = new("Frame", {
				Name = "NextLv",
				LayoutOrder = 3,
				Size = UDim2.fromOffset(0, 28),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = sum,
			})
			local nl =
				Components.text({ text = Words.nextLv, size = 21, color = C.ch28, font = Tokens.font.bodyStrong })
			nl.LayoutOrder = 1
			nl.Parent = nextRow
			local need = Formulas.expToNext(adv.level, master.K, adv.rebirthCount)
			bar(nextRow, 2, if adv.level >= cap then 1 else adv.exp / math.max(1, need), 260, 22, C.barFill)
			reason = blockReason(view, adv)
		end

		-- 右下：Back と Train
		local actions = Screen.actionRow(body)
		local cost = if adv then Training.sessionCost(adv.level, master.K) else 0
		local can = adv ~= nil and reason == nil
		local main = Components.button({
			kind = if can then "gold" else "disabled",
			width = 320,
			icon = "@train",
			label = Words.train,
			cost = HubState.formatNumber(cost),
			name = "Train",
			glyph = "A",
			reason = reason,
			onClick = function()
				if held then
					held = false -- 長押しのあとの指離れは1回に数えない
					return
				end
				if not busy and can and adv then
					send({ type = "Train", adventurerUid = adv.uid, sessions = 1 })
					render()
				end
			end,
		})
		main.LayoutOrder = 2
		main.Parent = actions
		Screen.backButton(actions, api.close)
		local hint = Components.text({ text = Words.holdToRepeat, size = 21, color = C.ch28 })
		hint.AnchorPoint = Vector2.new(1, 1)
		hint.Position = UDim2.new(1, -40, 1, -110)
		hint.Parent = body
		-- 長押し：約0.5秒で連続に入り、1回ずつ送る（ゴールド・上限・指を離すまで。Lv では止めない）
		local face = main:FindFirstChild("Face") :: TextButton?
		if face and can and adv then
			local uid = adv.uid
			face.InputBegan:Connect(function(input)
				local t = input.UserInputType
				if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
					return
				end
				holding = true
				task.delay(HOLD_START, function()
					if not holding then
						return
					end
					held = true
					while holding do
						local r = send({ type = "Train", adventurerUid = uid, sessions = 1 })
						if not (r and r.ok) then
							holding = false
							break
						end
						task.wait(HOLD_STEP)
					end
					render()
				end)
			end)
			face.InputEnded:Connect(function(input)
				local t = input.UserInputType
				if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
					holding = false
				end
			end)
		end
	end

	render()
	local conn = Session.changed:connect(function()
		if not busy and not holding then
			render()
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
			detachGold()
			holding = false
		end,
	}
end

Nav.register("GuildTraining", build)

return {}
