--!strict
-- S-30 宝箱（D-084・D-087・D-089・D-164・D-166・D-223 ②）。
--   - 受け取り箱は Post の画面へ移した（D-356：ホームの右上の Post から開く）。
--   - 宝箱：左に普通の山（ダンジョン）、右に特別な宝箱の山。行ごとに ×N（最大 chestBatchOpen 個）。
--     持っている数が chestBatchOpen を超える山だけ、宝箱のアイコンの下に持っている数の札を重ねる。
--     レアリティは開けるまで見せない（D-087）。右下の金が All（山ごとに最大 chestBatchOpen 個：D-129）。
--   - 倉庫がいっぱいで開けられないときだけ、警告の札と Sell（今の装備より弱いものを売る：D-167・D-207）。
--   - タブの右に Auto Sell（自動売却の設定 S-51 を開く。倉庫から移した：D-303）。
--   - 状態が変わったら中身を作り直す（開封の画面を閉じて戻ったとき、数が新しくなっている）。
--   - 行の左に宝箱のアイコン。開けた中に一覧の段（D-363：門を通ったが上位割合の線に届かない品）があれば、
--     その山の行の縁が金になり、宝箱が揺れながら大きくなって開き、光の筋と粒が飛んで画面全体が揺れてから開封の画面へ
--     （約1.3秒。3D の舞台へは行かない）。

local TweenService = game:GetService("TweenService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local ChestCommon = require("./ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Guide = require("../../hub/Guide")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local I = ChestCommon.icon
local new = Create.new
local CHILDREN = Create.Children

local OPEN_W = 160 -- 山ごとの「Open ×N」の幅（D-245）
local CHEST_ICON = 40 -- 行の宝箱のアイコンの大きさ
local NAME_X = 16 + CHEST_ICON + 4 + 12 -- 名前の左端（アイコンの右）
-- 一覧の段の動きの秒（画面の動きの値。ゲームの数値ではない。D-269 ⑤：1つ 0.3〜0.6 秒）
local GLINT_RISE = 0.35 -- 溜め：宝箱が揺れながら大きくなり、開くまで
local GLINT_HOLD = 0.95 -- 開いてから開封の画面へ移るまで（光の筋と粒・余韻）
local GLINT_EDGE = 0.25 -- 行の金の縁が出る・消える秒
local GLINT_GROW = 1.45 -- 溜めで宝箱が大きくなる倍率
local GLINT_SHAKE = 2.5 -- 開いた瞬間の画面全体の揺れ（Motion.shake の強さ。1 で ±6 px ほど）
local GLINT_ROW = C.ch16:Lerp(C.rewardGlow, 0.15) -- 光っている間の行の色（行の色を金へ少し寄せる）

-- 並びの行の入れ物（スクロールできる）
local function list(parent: Frame): ScrollingFrame
	return new("ScrollingFrame", {
		Name = "List",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.bronze,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		[CHILDREN] = {
			new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
			Components.padding(4, 8, 4, 4),
		},
		Parent = parent,
	})
end

-- 宝箱の山の行
local function pileRow(
	info: ChestCommon.PileInfo,
	count: number,
	order: number,
	enabled: boolean,
	onOpen: () -> ()
): Frame
	local row: Frame = new("Frame", {
		Name = "Pile_" .. info.pileKey,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 76),
		BackgroundColor3 = C.ch16,
		[CHILDREN] = { Components.corner(8) },
	})
	-- 左に宝箱のアイコン（一覧の段で光って開く：D-363）。後ろの光は普段は見えない
	new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 16 + (CHEST_ICON + 4) / 2, 0.5, 0),
		Size = UDim2.fromOffset(CHEST_ICON + 28, CHEST_ICON + 28),
		BackgroundColor3 = C.rewardGlow,
		BackgroundTransparency = 1,
		[CHILDREN] = { Components.corner((CHEST_ICON + 28) / 2) },
		Parent = row,
	})
	local chest = Components.text({ text = I.chest, size = CHEST_ICON, color = C.bronzeHi, font = Tokens.font.number })
	chest.Name = "ChestIcon"
	chest.AnchorPoint = Vector2.new(0, 0.5)
	chest.Position = UDim2.new(0, 16, 0.5, 0)
	chest.ZIndex = 2
	chest.Parent = row
	-- 持っている数の札：ボタンの ×N（1回で開ける数）より多いときだけ、宝箱のアイコンの下に重ねる（持ち物の個数と同じ置き方）。
	-- 名前・ボタンとは重ならない（前に外した積んだ箱の札はボタンと重なっていた）
	if count > master.K.chestBatchOpen then
		local badge: Frame = new("Frame", {
			Name = "Count",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0, 16 + CHEST_ICON / 2, 1, -3),
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch10,
			ZIndex = 6,
			[CHILDREN] = { Components.corner(11), Components.stroke(C.bronze, 1.5), Components.padding(0, 7, 0, 7) },
			Parent = row,
		})
		local num = Components.text({
			text = HubState.formatNumber(count),
			size = 17,
			color = C.numHi,
			font = Tokens.font.number,
		})
		num.AutomaticSize = Enum.AutomaticSize.X
		num.Size = UDim2.fromOffset(0, 22)
		num.ZIndex = 7
		num.Parent = badge
	end
	-- 右に ×N のボタン、名前は残りの幅（数の札と積んだ箱の絵はボタンと重なるのでやめた）（普通の山はダンジョン名。特別な宝箱はアイコンを頭に）
	local n = math.min(count, master.K.chestBatchOpen)
	local open = Components.button({
		kind = if enabled then "brown" else "disabled",
		width = OPEN_W,
		height = 66,
		label = Words.open .. " ×" .. n, -- ボタンは語と数だけ（D-245）
		name = "Open",
		onClick = onOpen,
	})
	open.AnchorPoint = Vector2.new(1, 0.5)
	open.Position = UDim2.new(1, -6, 0.5, 0)
	open.Parent = row
	-- 特別な宝箱はアイコン＋語（「@login」の記号を文字のまま出していたのを直す）
	local word = info.name
	if info.special and word == "" then
		local key = string.match(info.pileKey, "^special:(%w+)") or ""
		word = ChestCommon.sourceWord[key] or ""
	end
	local name = Components.text({
		text = "",
		size = if info.special then 23 else 25,
		color = C.inkLight,
		font = Tokens.font.display,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.new(0, NAME_X, 0.5, 0)
	name.Size = UDim2.new(1, -(NAME_X + 6 + OPEN_W + 12), 0, 40)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	if info.special then
		Components.setParts(name, { info.icon, word })
	else
		name.Text = word
	end
	name.Parent = row
	return row
end

-- 一覧の段（D-363）：行の宝箱が光って開く。終わるまで待つ（見本どおり 約1.3秒）
--   溜め（GLINT_RISE）：行の縁が金になり少し明るくなる。宝箱が左右に揺れながら大きくなり、後ろの光の輪が広がる
--   開く：開いた宝箱の絵に変わって弾み、光の筋と粒が飛び（Motion.burst）、行が一瞬白く光り、画面全体が揺れる
--   余韻（GLINT_HOLD）：光の輪と金の縁が消える
local function tween(o: Instance, t: number, props: { [string]: any }, dir: Enum.EasingDirection?)
	TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props):Play()
end

local function glint(rows: { Frame }, shakeTarget: GuiObject)
	if #rows == 0 then
		return
	end
	local reduced = Motion.reduced()
	for _, row in rows do
		local glow = row:FindFirstChild("Glow") :: Frame?
		local closed = row:FindFirstChild("ChestIcon") :: GuiObject?
		local edge: UIStroke = new("UIStroke", {
			Name = "GlintEdge",
			Color = C.rewardGlow,
			Thickness = 3,
			Transparency = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = row,
		})
		tween(edge, GLINT_EDGE, { Transparency = 0 })
		tween(row, GLINT_EDGE, { BackgroundColor3 = GLINT_ROW })
		if glow then
			glow.BackgroundTransparency = 1
			glow.Size = UDim2.fromOffset(CHEST_ICON, CHEST_ICON)
			tween(glow, GLINT_RISE, {
				BackgroundTransparency = 0.25,
				Size = UDim2.fromOffset(CHEST_ICON * 1.6, CHEST_ICON * 1.6),
			})
		end
		local grow: UIScale? = nil
		if closed then
			grow = new("UIScale", { Name = "GlintScale", Parent = closed })
			if not reduced then
				-- 左右に揺れながら大きくなる
				task.spawn(function()
					local t0 = os.clock()
					while closed.Parent and os.clock() - t0 < GLINT_RISE do
						local k = (os.clock() - t0) / GLINT_RISE
						closed.Rotation = math.sin(k * math.pi * 5) * 8 * k
						task.wait()
					end
					if closed.Parent then
						closed.Rotation = 0
					end
				end)
			end
			tween(grow :: UIScale, GLINT_RISE, { Scale = if reduced then 1.15 else GLINT_GROW })
		end
		task.delay(GLINT_RISE, function()
			if row.Parent == nil then
				return
			end
			if closed then
				local opened = Components.text({
					text = I.chestOpen,
					size = CHEST_ICON,
					color = C.rewardGlow,
					font = Tokens.font.number,
				})
				opened.Name = "ChestIcon"
				opened.AnchorPoint = closed.AnchorPoint
				opened.Position = closed.Position
				opened.ZIndex = closed.ZIndex
				local pop: UIScale =
					new("UIScale", { Name = "GlintScale", Scale = if reduced then 1.15 else 1.8, Parent = opened })
				closed:Destroy()
				opened.Parent = row
				tween(pop, 0.35, { Scale = 1.15 }, Enum.EasingDirection.Out)
				Motion.burst(opened, C.rewardGlow, CHEST_ICON * 1.4)
			end
			if glow then
				glow.BackgroundTransparency = if reduced then 0.4 else 0.05
				tween(glow, 0.6, {
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(CHEST_ICON * 2.6, CHEST_ICON * 2.6),
				})
			end
			if not reduced then
				-- 行が一瞬白く光る
				row.BackgroundColor3 = C.inkLight
				tween(row, 0.2, { BackgroundColor3 = GLINT_ROW })
			end
			-- 余韻のあと、金の縁と明るさを戻す
			task.delay(GLINT_HOLD - GLINT_EDGE, function()
				if row.Parent then
					tween(edge, GLINT_EDGE, { Transparency = 1 })
					tween(row, GLINT_EDGE, { BackgroundColor3 = C.ch16 })
				end
			end)
		end)
	end
	task.delay(GLINT_RISE, function()
		Motion.shake(shakeTarget, GLINT_SHAKE) -- 画面全体（「点滅を減らす」なら Motion が半分にする）
	end)
	task.wait(GLINT_RISE + GLINT_HOLD)
end

-- 開いている一覧（管理者の演出の確認で、一覧の段を再生するのに使う）
local current: { frame: Frame, rows: { [string]: Frame } }? = nil

local function build(_params: any?, api: Nav.Api): Nav.Built
	local tab = "chests" -- 受け取り箱のタブはやめた（D-356）
	Guide.done("chests") -- 初回の誘導：宝箱ボタン（一覧を開いた：D-244 ①）
	local band = Root.bandBottom()
	local frame, showBelow = Screen.mapScene("ChestList") -- 背景はギルドの街を映した 3D マップ
	Screen.closeTopRight(frame, api.close)

	-- 中身（状態が変わるたびに作り直す）
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local busy = false
	local rows: { [string]: Frame } = {} -- 山 → 行（一覧の段で光らせる：D-363）
	current = { frame = frame, rows = rows }

	local render: () -> ()

	local function openPiles(piles: { string }, all: boolean)
		if busy or #piles == 0 then
			return
		end
		-- 初めての開封か（誘導の Open All の段がまだ済んでいない）。初回は設定にかかわらず演出をフルで見せる（D-267 ④）
		local first = Guide.is("chests") or Guide.is("openAll")
		Guide.done("openAll") -- 初回の誘導：開けた（Open All でも山ごとでも）
		busy = true
		local batch = ChestCommon.open(piles, all)
		if batch then
			-- 一覧の段（D-363）：開封の画面の前に、その山の行の宝箱を光らせて開く
			local lit = {}
			for key in ChestCommon.glintPiles(batch) do
				local row = rows[key]
				if row and row.Parent then
					table.insert(lit, row)
				end
			end
			glint(lit, frame) -- 揺れは画面全体
		end
		busy = false
		if batch then
			batch.first = first
			api.open("ChestOpening", { batch = batch })
		else
			render()
		end
	end

	render = function()
		body:ClearAllChildren()
		table.clear(rows)
		local view = Session.view
		if view == nil then
			return
		end
		local total = 0
		for _, c in view.chests or {} do
			total += c.count
		end

		-- 左上の列：題（D-264 ②）→ タブ（宝箱の数／受け取り箱。選んだ方が琥珀：D-223 ②）→ Auto Sell
		local header = Screen.header(body, I.chest, Words.chests)
		local tabs: Frame = new("Frame", {
			Name = "Tabs",
			LayoutOrder = 1,
			Size = UDim2.fromOffset(0, 74),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch10,
			ZIndex = 10,
			[CHILDREN] = {
				Components.corner(37),
				Components.padding(4, 4, 4, 4),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = header,
		})
		local function tabButton(id: string, icon: string, word: string, count: number?, order: number)
			local on = tab == id
			local b: TextButton = new("TextButton", {
				Name = "Tab_" .. id,
				LayoutOrder = order,
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.fromOffset(if count then 250 else 180, 66),
				BackgroundColor3 = if on then C.selAmber else C.ch16,
				ZIndex = 11,
				[CHILDREN] = { Components.corner(33) },
				Parent = tabs,
			})
			-- 中身は別の枠に並べる（「！」を並びの外、角に置くため）
			local inner: Frame = new("Frame", {
				Name = "Inner",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 11,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = b,
			})
			local ink = if on then C.inkDark else C.inkLight
			local ic = Components.text({ text = icon, size = 25, color = ink, font = Tokens.font.number })
			ic.LayoutOrder = 1
			ic.ZIndex = 12
			ic.Parent = inner
			local wd = Components.text({ text = word, size = 21, color = ink, font = Tokens.font.display })
			wd.LayoutOrder = 2
			wd.ZIndex = 12
			wd.Parent = inner
			if count then
				local t = Components.text({
					text = HubState.formatNumber(count),
					size = 25,
					color = ink,
					font = Tokens.font.number,
				})
				t.LayoutOrder = 3
				t.ZIndex = 12
				t.Parent = inner
			end
			b.Activated:Connect(function()
				if tab ~= id then
					tab = id
					render()
				end
			end)
			return b
		end
		tabButton("chests", I.chest, Words.unopened, total, 1) -- 題の Chests と同じ語にしない
		-- 受け取り箱のタブはやめた（D-356：ホームの右上の Post から開く）
		-- 自動売却の設定（S-51）。宝箱を開けるときに働くので、倉庫からここへ移した（D-303）。オンなら緑の点
		local auto = WarehouseCommon.tool("AutoSell", { "@gold", Words.autoSell }, 170, function()
			api.open("AutoSell")
		end)
		auto.LayoutOrder = 2
		auto.Parent = header
		if view.settings and view.settings.autoSell and view.settings.autoSell.enabled then
			new("Frame", {
				Name = "On",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -2, 1, -2),
				Size = UDim2.fromOffset(22, 22),
				BackgroundColor3 = C.okGreen,
				ZIndex = 12,
				[CHILDREN] = { Components.corner(11), Components.stroke(C.ch13, 2) },
				Parent = auto,
			})
		end

		local actions = Screen.actionRow(body)

		if tab == "chests" then
			local blocked = ChestCommon.warehouseBlocked(view)
			-- 特別な宝箱の山が1つもなければ右の枠を出さず、左を全幅にする（D-251 ②）
			local hasSpecial = false
			for _, c in view.chests or {} do
				if c.count > 0 and ChestCommon.pileInfo(c.pileKey).special then
					hasSpecial = true
					break
				end
			end
			-- 左：普通の山（ダンジョン）
			local left, leftContent = Components.panel({
				size = if hasSpecial then UDim2.new(1, -(40 + 24 + 456 + 40), 0, 392) else UDim2.new(1, -80, 0, 392), -- 横に広い端末では左の面が伸びる
				position = UDim2.fromOffset(40, band + 98),
				dark = true,
			})
			left.Name = "DungeonPiles"
			left.Parent = body
			local right, rightContent = Components.panel({
				size = UDim2.fromOffset(456, 392),
				position = UDim2.new(1, -40, 0, band + 98),
				anchor = Vector2.new(1, 0),
				dark = true,
			})
			right.Name = "SpecialPiles"
			right.Visible = hasSpecial
			right.Parent = body
			local leftList = list(leftContent)
			local rightList = list(rightContent)
			local anyDungeon = false
			for i, c in view.chests or {} do
				if c.count > 0 then
					local info = ChestCommon.pileInfo(c.pileKey)
					local row = pileRow(info, c.count, i, not blocked, function()
						openPiles({ c.pileKey }, false)
					end)
					row.Parent = if info.special then rightList else leftList
					rows[c.pileKey] = row
					if not info.special then
						anyDungeon = true
					end
				end
			end
			-- ダンジョンの宝箱がないとき：空の面のままにせず、どうすれば増えるかを1行（D-264）
			if not anyDungeon then
				local hint = Components.text({
					text = Words.chestEmpty,
					size = 23,
					color = C.bronzeHi, -- 暗い面の上なので明るい色
					font = Tokens.font.bodyStrong,
				})
				hint.Name = "Empty"
				hint.AnchorPoint = Vector2.new(0.5, 0.5)
				hint.Position = UDim2.fromScale(0.5, 0.5)
				hint.Parent = leftContent
			end

			-- 倉庫がいっぱい：右上の警告の札と Sell（D-130・D-223 ②）
			if blocked then
				local used, size = ChestCommon.warehouse(view)
				local chip: Frame = new("Frame", {
					Name = "WarehouseFull",
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -120, 0, band + 19),
					Size = UDim2.fromOffset(0, 52),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundColor3 = C.ch10,
					ZIndex = 12,
					[CHILDREN] = {
						Components.corner(26),
						Components.stroke(C.warnDark, 2),
						Components.padding(0, 18, 0, 14),
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							Padding = UDim.new(0, 10),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = body,
				})
				local ic =
					Components.text({ text = I.warehouse, size = 25, color = C.warnDark, font = Tokens.font.number })
				ic.LayoutOrder = 1
				ic.ZIndex = 13
				ic.Parent = chip
				local track: Frame = new("Frame", {
					LayoutOrder = 2,
					Size = UDim2.fromOffset(120, 20),
					BackgroundColor3 = C.barTrack,
					ZIndex = 13,
					[CHILDREN] = { Components.corner(6) },
					Parent = chip,
				})
				new("Frame", {
					Position = UDim2.fromOffset(2, 2),
					Size = UDim2.new(math.clamp(used / math.max(1, size), 0, 1), -4, 1, -4),
					BackgroundColor3 = C.warnDark,
					ZIndex = 14,
					[CHILDREN] = { Components.corner(4) },
					Parent = track,
				})
				local uids = {}
				for uid, e in view.equipment or {} do
					if e.equippedBy == nil then
						table.insert(uids, uid)
					end
				end
				local preview = Game.query.bulkSellPreview(view, uids, master)
				if preview.count > 0 then
					local sell = Components.button({
						kind = "brown",
						width = 240,
						height = 66,
						icon = I.recycle,
						label = "Sell",
						cost = HubState.formatNumber(preview.gold),
						name = "Sell",
						glyph = "X",
						onClick = function()
							if busy then
								return
							end
							busy = true
							Session.sendAndWait({ type = "BulkSell", equipmentUids = preview.equipmentUids })
							busy = false
							render()
						end,
					})
					sell.LayoutOrder = 1
					sell.Parent = actions
				end
			end

			local all = Components.button({
				kind = if blocked or total == 0 then "disabled" else "gold",
				width = 320,
				icon = I.all,
				label = Words.openAll,
				name = "All",
				glyph = "A",
				onClick = function()
					openPiles(ChestCommon.allPiles(Session.view), true)
				end,
			})
			all.LayoutOrder = 2
			all.Parent = actions
			Guide.mark(all, Guide.is("openAll") and not blocked and total > 0, 18, true) -- 初回の誘導：Open All
		end
	end

	render()
	local conn = Session.changed:connect(function()
		if not busy then
			render()
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
			showBelow()
			current = nil
		end,
	}
end

Nav.register("ChestList", build)

local ChestList = {}

-- 管理者の演出の確認（D-306）：開いている一覧の一番上の行で、一覧の段の動きを再生する（開封はしない）。一覧が開いていなければ false
function ChestList.previewGlint(): boolean
	local cur = current
	if cur == nil then
		return false
	end
	local top: Frame? = nil
	for _, row in cur.rows do
		if row.Parent and (top == nil or row.AbsolutePosition.Y < top.AbsolutePosition.Y) then
			top = row
		end
	end
	if top == nil then
		return false
	end
	local row = top :: Frame
	task.spawn(function()
		glint({ row }, cur.frame)
		-- 開いた宝箱の絵を閉じた絵に戻す（本番は開封の画面へ移るので戻さない）
		local icon = row:FindFirstChild("ChestIcon")
		if icon and row.Parent then
			local closed =
				Components.text({ text = I.chest, size = CHEST_ICON, color = C.bronzeHi, font = Tokens.font.number })
			closed.Name = "ChestIcon"
			closed.AnchorPoint = (icon :: GuiObject).AnchorPoint
			closed.Position = (icon :: GuiObject).Position
			closed.ZIndex = (icon :: GuiObject).ZIndex
			icon:Destroy()
			closed.Parent = row
		end
		local edge = row:FindFirstChild("GlintEdge")
		if edge then
			edge:Destroy()
		end
	end)
	return true
end

return ChestList
