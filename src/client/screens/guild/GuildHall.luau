--!strict
-- S-20 Guild＝分かれ道（D-326 ①）。下メニューのギルド・マップのギルドから開く。問い＝「今日はギルドで何をする？」
--   - 左＝受付嬢のバストアップと台詞の TIPS（1行・12語まで）。いまの状態で1つ選ぶ：
--     新しいパーティ枠（空のパーティ）→ 満員 → 買える拡張 → 回り持ち（今週の訪問者・練習場の上限・拡張の解き方）。
--   - 右＝Hire・Training・Upgrades を縦に同じ大きさで並べる（どれも金にしない。重みは同じ）。
--     札＝アイコン・語・説明1行・いまの状態の札・▶。Hire＝在籍の数と訪問者の残り日数（新しいパーティ枠があれば札が光る）、
--     Training＝Max Lv、Upgrades＝買える数（あれば NEW）。
--   - 右上＝ゴールド（帯の右端：D-327）と × （ギルドを閉じる。× はこのページだけ：D-326 ①）。
--   - 途中の雇用があれば、開いたときに Hire へ進み、そこから続き（求人票・引き直し）へ（D-131・D-232 ①）。

local Game = require("@game/ReplicatedStorage/Core/Game")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Training = require("@game/ReplicatedStorage/Core/Training")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ExpandInfo = require("../../guild/ExpandInfo")
local HallInfo = require("../../guild/HallInfo")
local Guide = require("../../hub/Guide")
local TutorialFlow = require("../../tutorial/TutorialFlow")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local StatHelp = require("../../ui/StatHelp")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 受付嬢と台詞の高さ（帯の下端から。台詞は受付嬢の胸、カウンターのすぐ上）
local LADY_Y = 30
local TIP_Y = 440

local function count(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

-- core から事実を集める（見せ方は guild/HallInfo の純粋な関数）
local function facts(view: any, now: number): HallInfo.Facts
	local emptyParty = false
	for _, p in view.parties or {} do
		if Party.isEmpty(p) then
			emptyParty = true
		end
	end
	local visitor = Game.query.weeklyVisitor(view, now, master)
	local u = if visitor and visitor.uniqueId then master.uniques[visitor.uniqueId] else nil
	return {
		emptyParty = emptyParty,
		members = count(view.adventurers),
		rosterSize = view.expansions.rosterSize,
		seats = view.expansions.partySlots * Party.SIZE,
		buyable = ExpandInfo.buyableCount(view, master, ExpandInfo.UPGRADE_KINDS),
		visitorName = if u and not visitor.owned then u.name else nil,
		visitorDaysLeft = if u then math.max(1, math.ceil((visitor.nextWeekAt - now) / 86400)) else nil,
		trainingCap = Training.facility(view, master).levelCap,
	}
end

local function card(parent: Frame, order: number, o: any): TextButton
	-- 札：羊皮紙のカードの部品（D-395）。新しいパーティ枠があるときは光の縁。並べる列（Row）は部品の中に分ける
	local outer = Components.skin("card", {
		name = o.name,
		size = UDim2.new(1, 0, 0, 132),
		button = true,
		material = "parchment",
		grain = 0.85,
	}) :: TextButton
	outer.LayoutOrder = order
	outer.ZIndex = 6
	if o.glow then
		Components.corner(9).Parent = outer
		Components.stroke(C.rewardGlow, 4).Parent = outer
	end
	outer.Parent = parent
	local b: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = {
			Components.padding(0, 22, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 18),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = outer,
	})
	-- 絵の枠（仮：アイコン。分かれ道の3つの絵はアセット制作リストへ：D-326 ⑦）。くぼんだ溝の部品（D-395）
	local art = Components.skin("well", {
		name = "Art",
		size = UDim2.fromOffset(104, 104),
		material = "well",
	})
	art.LayoutOrder = 1
	art.ZIndex = 7
	art.Parent = b
	local icon = Components.text({ text = o.icon, size = 52, color = C.bronzeHi, font = Tokens.font.number })
	icon.AutomaticSize = Enum.AutomaticSize.None
	icon.Size = UDim2.fromScale(1, 1)
	icon.ZIndex = 8
	icon.Parent = art
	local col: Frame = new("Frame", {
		Name = "Text",
		LayoutOrder = 2,
		Size = UDim2.new(1, -190, 1, -20),
		BackgroundTransparency = 1,
		ZIndex = 7,
		[CHILDREN] = {
			new("UIListLayout", {
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = b,
	})
	local title = Components.text({ text = o.title, size = 30, color = C.inkDark, font = Tokens.font.display })
	title.LayoutOrder = 1
	title.ZIndex = 8
	title.Parent = col
	local desc = Components.text({ text = o.desc, size = 21, color = C.ch28, font = Tokens.font.bodyStrong })
	desc.LayoutOrder = 2
	desc.ZIndex = 8
	desc.Parent = col
	if #o.chips > 0 then
		local chips: Frame = new("Frame", {
			Name = "Status",
			LayoutOrder = 3,
			Size = UDim2.fromOffset(0, 42),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 8,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = col,
		})
		for i, c in o.chips do
			local chip = Components.chip(c.icon, c.text, if c.warn then C.warnDark else C.bronzeHi)
			chip.LayoutOrder = i
			chip.ZIndex = 9
			chip.Parent = chips
			if c.warn then
				for _, d in chip:GetDescendants() do
					if d:IsA("TextLabel") then
						d.TextColor3 = C.warnDark
					end
				end
			end
		end
	end
	local arrow = Components.text({ text = "▶", size = 25, color = C.ch28, font = Tokens.font.number })
	arrow.LayoutOrder = 3
	arrow.ZIndex = 8
	arrow.Parent = b
	if o.isNew then
		new("TextLabel", {
			Name = "New",
			Text = "NEW",
			TextSize = 21,
			FontFace = Tokens.font.number,
			TextColor3 = C.inkWhite,
			BackgroundColor3 = C.notice, -- メイン画面の Guild の赤い丸と同じ赤（D-357・D-366）
			-- 札の中は横並び（UIListLayout）なので、並びの外の絵の枠の左上の角に重ねる
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(8, 8),
			Size = UDim2.fromOffset(64, 32),
			ZIndex = 10,
			[CHILDREN] = { Components.corner(16), Components.stroke(C.ch16, 2) },
			Parent = art,
		})
	end
	outer.Activated:Connect(o.onClick)
	return outer
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	-- 途中の雇用があれば Hire へ進み、そこから続きへ（D-131）
	if view and view.hireSession then
		task.defer(function()
			api.open("HireDesk")
		end)
	end
	local band = Root.bandBottom()
	local frame = Screen.scene("GuildHall")
	local title = Screen.title(frame, "@guild", Words.guild)
	-- 題の横の ?：ギルドの機能の説明の窓（D-499）
	local help = StatHelp.button(nil, "GuildHelp")
	help.LayoutOrder = 3
	help.Parent = title
	Screen.closeTopRight(frame, api.close)

	-- 画面いっぱいの背景：ギルドの受付（カウンター越し）。受付嬢は奥の絵と手前のカウンターの間に立つ
	Screen.backdrop(frame, "guild_hall")
	Screen.backdrop(frame, "guild_hall_front", nil, 3)

	-- 左：受付嬢（押せない飾り。明るさを1段落とす）
	local lady: Frame = new("Frame", {
		Name = "Receptionist",
		Position = UDim2.fromOffset(40, band + LADY_Y),
		Size = UDim2.fromOffset(520, 560),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = frame,
	})
	local ph = Components.text({ text = "Receptionist (placeholder)", size = 21, color = C.ch28 })
	ph.AutomaticSize = Enum.AutomaticSize.None
	ph.Size = UDim2.fromScale(1, 1)
	ph.Parent = lady
	if Art.put(lady, Art.npc("npc_receptionist")) then
		ph.Visible = false
	end

	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = frame,
	})

	local function render()
		body:ClearAllChildren()
		local v = Session.view
		if v == nil then
			return
		end
		local now = Session.now()
		-- 台詞の TIPS（受付嬢の頭の上）
		local f = facts(v, now)
		local bubble = Components.speechBubble(HallInfo.tip(f, now), 500)
		bubble.Name = "Tip"
		bubble.Position = UDim2.fromOffset(40, band + TIP_Y)
		bubble.ZIndex = 7
		bubble.Parent = body
		-- 右：3つの導線を縦に
		local list: Frame = new("Frame", {
			Name = "Paths",
			-- 状態の札に語を足した分（Members 8 / 12・Visitor 5 days left：D-264 ②）、▶ に重ならないよう左へ広げる
			Position = UDim2.fromOffset(560, band + 100),
			Size = UDim2.fromOffset(700, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 6,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 18), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = body,
		})
		local st = HallInfo.status(f)
		local hire = card(list, 1, {
			name = "Hire",
			icon = Components.icon.bell,
			title = Words.hire,
			desc = Words.guildDesc.hire,
			chips = st.hire,
			glow = f.emptyParty,
			onClick = function()
				api.open("HireDesk")
			end,
		})
		Guide.mark(hire, Guide.is("hire"), 18) -- チュートリアルの雇う章（D-372 ②）
		local training = card(list, 2, {
			name = "Training",
			icon = "@train",
			title = Words.training,
			desc = Words.guildDesc.training,
			chips = st.training,
			onClick = function()
				api.open("GuildTraining")
			end,
		})
		local upgrades = card(list, 3, {
			name = "Upgrades",
			icon = "@expand",
			title = Words.upgrades,
			desc = Words.guildDesc.upgrades,
			chips = st.upgrades,
			isNew = st.upgradesNew,
			onClick = function()
				api.open("Expand")
			end,
		})
		-- チュートリアル中、今の章で使わない入口は隠す（D-496）
		training.Visible = TutorialFlow.blockReason("GuildTraining") == nil
		upgrades.Visible = TutorialFlow.blockReason("Expand") == nil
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

Nav.register("GuildHall", build)

return {}
