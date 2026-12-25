--!strict
-- S-20 Guild：地図の上のギルドが、中の見える模型になって開く。場所そのものを押す。問い＝「今日はギルドで何をする？」
--   - 3D（模型・屋根・灯り・駒・カメラ）は guild/HallStage。ここは画面の札とボタン。
--   - 受付＝Hire、訓練場＝Training、左上の倉庫＝Upgrades（名前＋今の状態の札）。足場も Upgrades。
--     寝室・馬車小屋＝その拡張の行を開く。拡張を買うと、その場所の物が増える。
--   - 模型はゆっくり左右に振れる。なぞると回り、2本指・ホイールで寄れる（なぞった指を離しても押したことにしない）。
--   - 左下＝Nora の台詞の TIPS（1行・12語まで）。待機中の冒険者は駒で立ち、頭の上に顔。押すとその人の詳細。
--   - 右上＝ゴールド（帯の右端：D-327）と × （ギルドを閉じる。× はこのページだけ：D-326 ①）。
--   - 途中の雇用があれば、開いたときに Hire へ進み、そこから続き（求人票・引き直し）へ（D-131・D-232 ①）。

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Training = require("@game/ReplicatedStorage/Core/Training")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ExpandInfo = require("../../guild/ExpandInfo")
local HallInfo = require("../../guild/HallInfo")
local HallStage = require("../../guild/HallStage")
local JobChangeCommon = require("../jobchange/JobChangeCommon")
local Guide = require("../../hub/Guide")
local TutorialFlow = require("../../tutorial/TutorialFlow")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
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

local STEM = 30 -- 札から場所へ下ろす線の長さ
local NORA = 88 -- 台詞の左の Nora の顔
local FACE = 40 -- 駒の頭の上の顔の丸
local FACE_TAP = 96 -- 顔から人形の足もとまで（押せる高さ）
local TITLE_W, CLOSE_W, CORNER_H = 300, 160, 66 -- 札がよける、左上の題と右上の×の幅と高さ
local DRAG = 10 -- これより動いたら、押したのではなく回した（画面の点）
local ORDER = { "partySlots", "rosterSize", "scaffold", "upgrades", "hire", "training" } -- 後ろほど手前（重なったとき先に押せる）
-- 模型が読めないときの場所（基準の単位の画面に対する割合）
local FALLBACK = {
	hire = Vector2.new(0.5, 0.45),
	training = Vector2.new(0.76, 0.5),
	scaffold = Vector2.new(0.8, 0.25),
	rosterSize = Vector2.new(0.4, 0.28),
	upgrades = Vector2.new(0.2, 0.42),
	partySlots = Vector2.new(0.25, 0.65),
}

-- 画面の入口 → 模型の場所（Spots の名前）
local SPOT = { upgrades = "warehouseSize", scaffold = "upgrades" }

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

-- 模型に渡す今の様子：拡張の段と、待機中の冒険者（Lv の高い順）
local function look(view: any): HallStage.Look
	local levels = {}
	for _, r in ExpandInfo.rows(view, master, ExpandInfo.UPGRADE_KINDS) do
		levels[r.kind] = r.bought + 1
	end
	local idle = {}
	for uid, a in view.adventurers do
		if not Party.isAdventurerBusy(view, uid) then
			table.insert(idle, a)
		end
	end
	table.sort(idle, function(x: any, y: any)
		if x.level ~= y.level then
			return x.level > y.level
		end
		return x.uid < y.uid
	end)
	local pawns = {}
	for _, a in idle do
		local job = master.jobs[a.jobId]
		table.insert(pawns, { uid = a.uid, line = if job then job.line else "warrior" })
	end
	return { levels = levels, pawns = pawns }
end

-- 場所の札（名前＋今の状態）。下へ線が下りて場所を指す
local function placeTag(o: any): TextButton
	local outer = Components.skin("card", {
		name = o.name,
		size = UDim2.fromOffset(0, 0),
		button = true,
		material = "wood",
		grain = 0.8,
	}) :: TextButton
	outer.AnchorPoint = Vector2.new(0.5, 1)
	outer.ZIndex = 8
	if o.glow then
		Components.corner(9).Parent = outer
		Components.stroke(C.rewardGlow, 4).Parent = outer
	end
	local col: Frame = new("Frame", {
		Name = "Text",
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		ZIndex = 9,
		[CHILDREN] = {
			Components.padding(12, 24, 12, 24),
			new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = outer,
	})
	local title = Components.text({ text = o.title, size = 30, color = C.inkLight, font = Tokens.font.display })
	title.LayoutOrder = 1
	title.ZIndex = 10
	title.Parent = col
	for i, c in o.chips do
		local sub = Components.text({
			text = c.text,
			size = 21,
			color = if c.warn then C.lvOrange else C.bronzeHi,
			font = Tokens.font.bodyStrong,
		})
		sub.LayoutOrder = 1 + i
		sub.ZIndex = 10
		sub.Parent = col
	end
	-- 下地の絵は札いっぱいに広がるので、自動の大きさにせず、中の文字の大きさに合わせる
	local function fit()
		local size = col.AbsoluteSize / math.max(Root.frame.scale, 0.01)
		outer.Size = UDim2.fromOffset(math.ceil(size.X), math.ceil(size.Y))
	end
	col:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	if o.isNew then
		new("TextLabel", {
			Name = "New",
			Text = "NEW",
			TextSize = 21,
			FontFace = Tokens.font.number,
			TextColor3 = C.inkWhite,
			BackgroundColor3 = C.notice, -- メイン画面の Guild の赤い丸と同じ赤（D-357・D-366）
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -6, 0, 2),
			Size = UDim2.fromOffset(64, 32),
			ZIndex = 12,
			[CHILDREN] = { Components.corner(16), Components.stroke(C.ch16, 2) },
			Parent = outer,
		})
	end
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
	local frame: Frame = new("Frame", {
		Name = "GuildHall",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local showBelow = Screen.hideBelow(frame)
	local title = Screen.title(frame, "@guild", Words.guild)
	-- 題の横の ?：ギルドの機能の説明の窓（D-499）
	local help = StatHelp.button(nil, "GuildHelp")
	help.LayoutOrder = 3
	help.Parent = title
	Screen.closeTopRight(frame, api.close)

	local staged = view ~= nil and HallStage.available()
	if not staged then
		Screen.backdrop(frame, "guild_hall", 0.35)
	end

	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = frame,
	})
	local ready = false
	local follow: { () -> () } = {} -- 毎フレーム、模型の今の位置に合わせる
	local pops: { [string]: number } = {} -- 札が上から下りてくる始まりの時刻
	local dragged = false -- 今の指は回している（離しても押したことにしない）
	local function tap(fn: () -> ()): () -> ()
		return function()
			if not dragged then
				fn()
			end
		end
	end
	local dirty = false -- ほかの画面を重ねている間に変わった

	local function spotOf(id: string): (Vector2, Vector2?, Vector2?)
		local at, lo, hi = HallStage.spot(SPOT[id] or id)
		if at then
			return at, lo, hi
		end
		local f = FALLBACK[id]
		return Vector2.new(f.X * Root.frame.width, f.Y * Root.frame.height), nil, nil
	end

	local function render()
		body:ClearAllChildren()
		table.clear(follow)
		local v = Session.view
		if v == nil then
			return
		end
		local now = Session.now()
		local f = facts(v, now)
		local st = HallInfo.status(f)
		local locked = TutorialFlow.blockReason("GuildTraining") ~= nil

		local function openRow(kind: string)
			api.open("Expand", { kind = kind })
		end
		local places: { [string]: any } = {
			hire = {
				name = "Hire",
				title = Words.hire,
				chips = st.hire,
				glow = f.emptyParty,
				onClick = function()
					api.open("HireDesk")
				end,
			},
			-- チュートリアル中、今の章で使わない入口は隠す（D-496）
			training = if TutorialFlow.blockReason("GuildTraining") == nil
				then {
					name = "Training",
					title = Words.training,
					chips = st.training,
					onClick = function()
						api.open("GuildTraining")
					end,
				}
				else nil,
		}
		if TutorialFlow.blockReason("Expand") == nil then
			places.upgrades = {
				name = "Upgrades",
				title = Words.upgrades,
				chips = st.upgrades,
				isNew = st.upgradesNew,
				onClick = function()
					api.open("Expand")
				end,
			}
			places.scaffold = { name = "Place_scaffold", onClick = places.upgrades.onClick }
			for _, kind in { "rosterSize", "partySlots" } do
				places[kind] = {
					name = "Place_" .. kind,
					onClick = function()
						openRow(kind)
					end,
				}
			end
		end

		for z, id in ORDER do
			local p = places[id]
			if p == nil then
				continue
			end
			-- 場所そのもの（模型の上の見えない押す面）
			local area: TextButton = new("TextButton", {
				Name = "Area_" .. id,
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				Selectable = p.title == nil, -- ゲームパッドは札のほうを選ぶ
				ZIndex = z,
				Parent = body,
			})
			area.Activated:Connect(tap(p.onClick))
			local tag: TextButton? = nil
			local stem: Frame? = nil
			if p.title then
				local t = placeTag(p)
				t.Activated:Connect(tap(p.onClick))
				t.Parent = body
				tag = t
				stem = new("Frame", {
					Name = "Stem",
					AnchorPoint = Vector2.new(0.5, 1),
					Size = UDim2.fromOffset(3, STEM),
					BackgroundColor3 = C.bronzeHi,
					BorderSizePixel = 0,
					ZIndex = 7,
					[CHILDREN] = {
						new("Frame", {
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 1),
							Size = UDim2.fromOffset(14, 14),
							BackgroundColor3 = C.rewardGlow,
							ZIndex = 7,
							[CHILDREN] = { Components.corner(7), Components.stroke(C.ch16, 2) },
						}),
					},
					Parent = body,
				})
				if id == "hire" then
					Guide.mark(t, Guide.is("hire"), 18) -- チュートリアルの雇う章（D-372 ②）
				end
			end
			table.insert(follow, function()
				local at, lo, hi = spotOf(id)
				if lo and hi then
					area.Position = UDim2.fromOffset(lo.X, lo.Y)
					area.Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y)
				end
				area.Visible = lo ~= nil
				if tag and stem then
					-- 画面の端と上の帯（題・ゴールド・×）からはみ出さない
					local size = tag.AbsoluteSize / math.max(Root.frame.scale, 0.01)
					local x = math.clamp(at.X, size.X / 2 + 24, Root.frame.width - size.X / 2 - 24)
					-- 題（左上）と×（右上）の下へよける。近づくほど下げて、急に飛ばない
					local near = math.max(TITLE_W - (x - size.X / 2), (x + size.X / 2) - (Root.frame.width - CLOSE_W))
					local top = band + 20 + CORNER_H * math.clamp(near / 60, 0, 1)
					local bottom = math.max(at.Y - STEM, top + size.Y)
					local k = math.clamp((os.clock() - (pops[p.name] or 0)) / 0.35, 0, 1)
					tag.Position = UDim2.fromOffset(x, bottom - 46 * (1 - k) ^ 3)
					-- 寄って場所が画面の外へ出たら、札も出さない
					local inside = at.X > 0 and at.X < Root.frame.width and at.Y > 0 and at.Y < Root.frame.height
					tag.Visible = k > 0 and inside
					stem.Visible = tag.Visible
					stem.Position = UDim2.fromOffset(at.X, math.max(at.Y, bottom + 8))
					stem.Size = UDim2.fromOffset(3, math.max(8, at.Y - bottom))
				end
			end)
		end

		-- 待機中の冒険者の顔（駒の頭の上）。顔か人形を押すと、その人の詳細
		for _, p in look(v).pawns do
			local a = v.adventurers[p.uid]
			if HallStage.pawnPoint(p.uid) == nil then
				continue
			end
			local img = Portrait.image(a.appearanceId)
			if img == nil then
				continue
			end
			local line = JobChangeCommon.LINE_COLORS[p.line]
			local face: TextButton = new("TextButton", {
				Name = "Face",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(FACE + 12, FACE_TAP),
				ZIndex = 7,
				[CHILDREN] = {
					new("Frame", {
						Name = "Disc",
						AnchorPoint = Vector2.new(0.5, 0),
						Position = UDim2.fromScale(0.5, 0),
						Size = UDim2.fromOffset(FACE, FACE),
						BackgroundColor3 = (if line then line.tint else C.bronzeHi):Lerp(C.ch05, 0.45),
						ZIndex = 7,
						[CHILDREN] = {
							Components.corner(FACE / 2),
							Components.stroke(C.bronzeHi, 2),
							new("ImageLabel", {
								Image = img,
								Size = UDim2.fromScale(1, 1),
								BackgroundTransparency = 1,
								ScaleType = Enum.ScaleType.Crop,
								ZIndex = 7,
								[CHILDREN] = { Components.corner(FACE / 2) },
							}),
						},
					}),
				},
				Parent = body,
			})
			face.Activated:Connect(tap(function()
				HallStage.focusPawn(p.uid)
				api.open("AdvDetail", { uid = p.uid })
			end))
			table.insert(follow, function()
				local at = HallStage.pawnPoint(p.uid)
				face.Visible = at ~= nil
				if at then
					face.Position = UDim2.fromOffset(at.X, at.Y - FACE)
				end
			end)
		end

		-- Nora の台詞の TIPS（左下）。チュートリアル中は会話の枠が下に出るので出さない
		if not locked then
			local bubble = Components.speechBubble(HallInfo.tip(f, now), 620)
			bubble.Name = "Tip"
			bubble.AnchorPoint = Vector2.new(0, 1)
			bubble.Position = UDim2.new(0, 40 + NORA - 12, 1, -28)
			bubble.ZIndex = 9
			bubble.Parent = body
			-- 話している Nora の顔（設定の声の行と同じ部品と切り抜き）
			local face, fill = Components.skin("well", {
				name = "NoraFace",
				anchor = Vector2.new(0, 1),
				position = UDim2.new(0, 40, 1, -20),
				size = UDim2.fromOffset(NORA, NORA),
				material = "well",
			})
			face.ZIndex = 10
			fill.ClipsDescendants = true
			Components.corner(9).Parent = face
			Components.stroke(C.bronzeHi, 3).Parent = face
			face.Parent = body
			local art: Frame = new("Frame", {
				Name = "Art",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, -6),
				Size = UDim2.fromOffset(NORA * 2.2, NORA * 2.6),
				ZIndex = 11,
				Parent = fill,
			})
			Art.put(art, Art.npc("npc_receptionist"))
		end
		for _, fn in follow do
			fn()
		end
	end

	local function appear()
		ready = true
		render()
		body.Visible = true
		if Motion.reduced() then
			return
		end
		local i = 0
		for _, c in body:GetChildren() do
			if c:IsA("GuiObject") and (c.Name == "Hire" or c.Name == "Training" or c.Name == "Upgrades") then
				pops[c.Name] = os.clock() + i * 0.07
				i += 1
			end
		end
	end
	if staged and view then
		-- 模型が開く間に、札と一緒に出す顔の画像を準備する。読むだけでは間に合わないので、ごく小さく、ほぼ透明に描く
		local hall, faces = look(view), { Art.npc("npc_receptionist") or "" }
		for _, p in hall.pawns do
			table.insert(faces, Portrait.image(view.adventurers[p.uid].appearanceId) or "")
		end
		local warm = new("Frame", {
			Name = "FaceWarm",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(2, 2),
			Parent = body.Parent,
		})
		for _, id in faces do
			new("ImageLabel", {
				Image = id,
				ImageTransparency = 0.98,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Parent = warm,
			})
		end
		game:GetService("Debris"):AddItem(warm, 6)
		HallStage.open(hall, appear)
	else
		appear()
	end

	local function refresh()
		if not ready then
			return
		end
		-- 上に別の画面がある間は待ち、戻ってきたときに増えた物が組み上がるのを見せる
		if Nav.topId() ~= "GuildHall" then
			dirty = true
			return
		end
		dirty = false
		if staged and Session.view then
			HallStage.update(look(Session.view))
		end
		render()
	end
	local conn = Session.changed:connect(refresh)
	local navConn = Nav.changed:connect(function()
		if dirty then
			refresh()
		end
	end)
	-- なぞって回す・2本指かホイールで寄る。札や場所の上から始めても効くように、画面の入力をそのまま見る
	local fingers: { [InputObject]: Vector2 } = {}
	local travel = 0
	local function free(): boolean
		return staged and ready and Nav.topId() == "GuildHall"
	end
	local function isPress(input: InputObject): boolean
		local k = input.UserInputType
		return k == Enum.UserInputType.MouseButton1 or k == Enum.UserInputType.Touch
	end
	local function xy(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	local inputs = {
		UserInputService.InputBegan:Connect(function(input)
			if next(fingers) == nil then
				dragged, travel = false, 0
			end
			if free() and isPress(input) then
				fingers[input] = xy(input)
			end
		end),
		UserInputService.InputChanged:Connect(function(input)
			if not free() then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				HallStage.zoom(if input.Position.Z > 0 then 0.88 else 1 / 0.88, xy(input))
				return
			end
			local key: InputObject? = input
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				key = nil
				for f in fingers do
					if f.UserInputType == Enum.UserInputType.MouseButton1 then
						key = f
					end
				end
			end
			local was = key and fingers[key]
			if key == nil or was == nil then
				return
			end
			local to = xy(input)
			local other: Vector2? = nil
			for f, at in fingers do
				if f ~= key then
					other = at
				end
			end
			fingers[key] = to
			if other then
				dragged = true
				local gap0, gap1 = (was - other).Magnitude, (to - other).Magnitude
				if gap0 > 1 and gap1 > 1 then
					HallStage.zoom(gap0 / gap1, (to + other) / 2)
				end
				return
			end
			travel += (to - was).Magnitude
			if travel > DRAG then
				dragged = true
			end
			local cam = workspace.CurrentCamera
			if dragged and cam then
				local w = math.max(1, cam.ViewportSize.X)
				HallStage.turn((to.X - was.X) / w, (to.Y - was.Y) / w)
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			fingers[input] = nil
		end),
		UserInputService.WindowFocusReleased:Connect(function()
			table.clear(fingers)
		end),
	}
	local step = RunService.RenderStepped:Connect(function(dt: number)
		if ready and Nav.topId() == "GuildHall" then
			if staged then
				HallStage.unfocus()
				HallStage.orbit(dt)
			end
			for _, fn in follow do
				fn()
			end
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			conn.disconnect()
			navConn.disconnect()
			step:Disconnect()
			for _, c in inputs do
				c:Disconnect()
			end
			showBelow()
			if staged then
				HallStage.close()
			end
		end,
	}
end

Nav.register("GuildHall", build)

return {}
