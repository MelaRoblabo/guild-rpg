--!strict
-- パーティの面（S-10 の中。D-212〜D-216・D-225 ③）。一覧の行か馬車を触って開く。
--   - 羊皮紙の面、題の札＝パーティの番号、× は面の右上の角、後ろの暗幕は 50%（D-225 ③）。
--   - 待機：Go（金。行けるダンジョンの一覧の窓 party/DungeonPick を開く：D-282）と Edit Party（茶。S-12）。探索中：フロアの進みと自動再派遣のスイッチだけ（D-214 ⑥）。
--   - 移動中・帰還中：残り時間。メンバーの HP は探索中だけ（戦闘不能は暗くする：D-214 ⑤）。
--   - ダンジョンの中（フロアにいる間）は、幅の広い探索の面（party/ExploreView：D-336）に切り替える。
--     マップ上（行き・帰り・商人・待機）はこの小さな面で、一枚絵の枠は出さない（D-336 ⑧）。顔は大きく（⑨）。
--     行き先の下に帰るまでの残り（商人は着くまで・Shopping）。

local Game = require("@game/ReplicatedStorage/Core/Game")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local PartyIcon = require("../ui/PartyIcon")
local Portrait = require("../ui/Portrait")
local World3D = require("../hub/World3D")
local EventWorld = require("../hub/EventWorld")
local HubState = require("../hub/HubState")
local LevelUpMarks = require("../hub/LevelUpMarks")
local Nav = require("../ui/Nav")
local Replay = require("../party/Replay")
require("./party/DungeonPick") -- 行き先の一覧の窓を登録する（D-282）
local ExploreView = require("./party/ExploreView")
local WarehouseCommon = require("./warehouse/WarehouseCommon")
local Root = require("../ui/Root")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Guide = require("../hub/Guide")
local Words = require("../ui/Words")
local master = require("../Master")
local Loc = require("../ui/Loc")
local Fmt = require("../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local PANEL_W = 460 -- Auto Repeat の語とスイッチが Edit Party と並んで入る幅（420 では語がスイッチに重なった）
local PANEL_H = 480

local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function memberRow(
	adv: any,
	hp: number?,
	maxHp: number?,
	delta: number?,
	compact: boolean?,
	isLeader: boolean?,
	power: number? -- 戦力（D-500）。HP の棒を出さないとき（待機・行き帰り）だけ名前の下に
): Frame
	-- 行はカードの部品（D-395）。羊皮紙の面の上なので面は羊皮紙のまま（文字は暗いインクのまま読める）。
	-- 外の枠に下地、中の列に顔と2段を並べる（並べる枠には下地を敷けないため）
	local row = Components.skin("card", {
		name = "Member",
		size = UDim2.new(1, 0, 0, if compact then 60 else 64), -- 顔を大きく（D-336 ⑨）
		material = "parchment",
		grain = 0.85,
	}) :: Frame
	local list: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		[CHILDREN] = {
			Components.padding(0, 12, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = row,
	})
	local down = hp ~= nil and hp <= 0
	-- 顔：くぼんだ溝の中に肖像（溝の内側の影が肖像の上にかかる：D-395）。戦闘不能は肖像を薄くする
	local face, faceFill = Components.skin("well", {
		name = "Face",
		size = UDim2.fromOffset(52, 52),
		material = "well",
	})
	face.LayoutOrder = 1
	face.Parent = list
	Portrait.fill(faceFill, adv.appearanceId, down)
	-- リーダーの印（王冠：D-271）
	if isLeader then
		local crown = Components.text({ text = "👑", size = 21, color = C.inkDark, font = Tokens.font.number })
		crown.Name = "Leader"
		crown.AnchorPoint = Vector2.new(0.5, 0.5)
		crown.Position = UDim2.new(1, -2, 0, 2)
		crown.ZIndex = 5
		crown.Parent = face
	end
	-- 顔の右は2段（名前が長いと HP の棒が面からはみ出していた）：上＝名前と Lv、下＝HP のハートと棒（面の幅いっぱい）
	local col: Frame = new("Frame", {
		Name = "Info",
		LayoutOrder = 2,
		Size = UDim2.new(1, -62, 1, -8), -- 顔 52 ＋ 間 10
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = list,
	})
	local top: Frame = new("Frame", {
		Name = "Top",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = col,
	})
	local name = Components.text({ text = adv.name, size = 23, color = C.inkDark, font = Tokens.font.bodyStrong })
	name.LayoutOrder = 1
	name.TextTransparency = if down then 0.5 else 0
	name.Parent = top
	-- レベルが上がった直後の1回だけ、Lv を明るい数字の色と ▲ で光らせる（D-246 ④。数字は増減の瞬間だけ：D-218）
	local lit = LevelUpMarks.lit(adv.uid, os.clock())
	local lv = Components.text({
		text = Loc.lv(adv.level, if lit then "up" else nil),
		size = 21,
		color = if lit then C.up else C.inkMid, -- 羊皮紙の上の ▲ の緑
		font = Tokens.font.number,
	})
	lv.LayoutOrder = 2
	lv.Parent = top
	local hasDelta = delta ~= nil and delta ~= 0
	local hasHp = hp ~= nil and maxHp ~= nil and maxHp > 0
	-- HP も増減もないとき（待機・行きの移動中など）は、下の段に戦力を出す（D-500）
	if power and not hasHp and not hasDelta then
		local pw = Components.text({ text = "", size = 21, color = C.inkMid, font = Tokens.font.number })
		pw.Name = "Power"
		pw.LayoutOrder = 2
		pw.Parent = col
		Components.setParts(pw, { Words.power, HubState.formatNumber(power) })
	end
	local bottom: Frame? = nil
	if hasHp or hasDelta then
		bottom = new("Frame", {
			Name = "Bottom",
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = col,
		})
	end
	if hasHp and bottom then
		-- HP のアイコン（ハート・青：D-149）を棒の左に。棒も HP の青（D-249 ④）。棒は残りの幅いっぱい
		local heart = Components.text({ text = "@stat_hp", size = 21, color = C.statHp, font = Tokens.font.number })
		heart.Name = "HpIcon"
		heart.LayoutOrder = 1
		heart.Parent = bottom
		local track: Frame = new("Frame", {
			Name = "Hp",
			LayoutOrder = 2,
			Size = UDim2.new(1, if hasDelta then -96 else -34, 0, 16), -- ハート約26＋間8、増減の数字の分
			BackgroundColor3 = C.barTrack,
			[CHILDREN] = { Components.corner(6) },
			Parent = bottom,
		})
		new("Frame", {
			Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1),
			BackgroundColor3 = if down then C.warn elseif hp / maxHp < 0.3 then C.dangerRed else C.statHp,
			[CHILDREN] = { Components.corner(6) },
			Parent = track,
		})
	end
	if hasDelta and bottom then
		-- 回復・罠・泉の増減（D-236 ②③）。HP の棒の右
		local d = Components.text({
			text = (if (delta :: number) > 0 then "+" else "−") .. math.abs(delta :: number),
			size = 23,
			color = if (delta :: number) > 0 then C.up else C.warnDark,
			font = Tokens.font.number,
			stroke = (delta :: number) < 0,
		})
		d.LayoutOrder = 3
		d.Parent = bottom
	end
	return row
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local partyIndex = (params :: any).partyIndex :: number
	Guide.done("wagon") -- 初回の誘導：馬車（パーティの面を開いた：D-244 ①）
	local band = Root.bandBottom()
	local frame: Frame = new("Frame", {
		Name = "PartyPanel",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, PANEL_H),
		position = UDim2.fromOffset(Tokens.spacing.sidePanelX, band + 40),
		title = PartyIcon.name(Session.view, partyIndex), -- 「リーダー名's Party」（D-271 ③）
	})
	panel.Parent = frame
	-- 題の札の左にリーダーのアイコン（D-271 ③）
	local titleIcon = PartyIcon.make(48)
	titleIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	titleIcon.Position = UDim2.fromOffset(Tokens.spacing.sidePanelX + 6, band + 40 - 2)
	titleIcon.ZIndex = 12
	Components.zAll(titleIcon, 13) -- 下地の部品は一段下（D-395）
	titleIcon.Parent = frame
	-- パーティを選んだときは、カメラがそのパーティへ寄って旋回する（メニューから開いたときも：D-270 ⑤）
	World3D.focusParty(partyIndex)
	-- リーダーを選ぶ小さな面（メンバーの行を押すと開く：D-271 ①）
	local leaderSheet: Frame? = nil
	local function closeLeaderSheet()
		if leaderSheet then
			leaderSheet:Destroy()
			leaderSheet = nil
		end
	end
	local function openLeaderSheet(adv: any)
		closeLeaderSheet()
		local scrim: TextButton = new("TextButton", {
			Name = "LeaderSheet",
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.scrim,
			BackgroundTransparency = 0.5,
			ZIndex = 40,
			Parent = frame,
		})
		scrim.Activated:Connect(closeLeaderSheet)
		local sheet, sc = Components.panel({
			size = UDim2.fromOffset(380, 190),
			position = UDim2.fromOffset(Tokens.spacing.sidePanelX + PANEL_W / 2, band + 240),
			anchor = Vector2.new(0.5, 0.5),
		})
		sheet.ZIndex = 41
		sheet.Parent = scrim
		local t = Components.text({ text = adv.name, size = 25, color = C.inkDark, font = Tokens.font.display })
		t.Position = UDim2.fromOffset(0, 4)
		t.Parent = sc
		local b = Components.button({
			kind = "gold",
			width = 300,
			height = 66,
			icon = "👑",
			label = Words.makeLeader,
			name = "MakeLeader",
			onClick = function()
				Session.send({ type = "SetPartyLeader", partyIndex = partyIndex, adventurerUid = adv.uid })
				closeLeaderSheet()
			end,
		})
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.Position = UDim2.new(0.5, 0, 1, -4)
		b.Parent = sc
		leaderSheet = scrim
	end
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.fromOffset(Tokens.spacing.sidePanelX + PANEL_W - 12, band + 40 + 12)
	close.Parent = frame

	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local actions: Frame = new("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 85),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})

	-- 商人・鍛冶屋に着いて店を開けるなら、その時間帯の番号（D-503）
	local function visitSlot(view: any): number?
		local e = Game.query.expeditionOf(view, partyIndex)
		if e == nil or not (e.merchant or e.smith) then
			return nil
		end
		local query = if e.smith then Game.query.smithPresence else Game.query.merchantPresence
		for _, p in query(view, Session.now(), master) do
			if p.partyIndex == partyIndex and p.phase == "here" then
				return p.eventSlot
			end
		end
		return nil
	end
	local lastKey = ""
	local replay: Replay.State? = nil -- 今の再生（探索中だけ）
	local function render(view: any)
		if view == nil then
			return
		end
		local s = HubState.status(view, partyIndex)
		local party = nil
		for _, p in view.parties or {} do
			if p.index == partyIndex then
				party = p
			end
		end
		if party == nil then
			return
		end
		-- 状態が変わったときだけ作り直す（毎フレームは作らない）
		local key = s.state
			.. ":"
			.. tostring(s.floorIndex)
			.. ":"
			.. tostring(s.pinch)
			.. ":"
			.. tostring(party.autoRepeat and party.autoRepeat.dungeonId)
			.. ":"
			.. tostring(party.lastDungeonId)
			.. ":"
			.. tostring(Party.leader(view, partyIndex))
			.. ":"
			.. tostring(visitSlot(view))
			.. ":"
			.. tostring(Power.party(view, partyIndex, master)) -- 装備や Lv が変わったら
		-- 題の札とアイコン（リーダーが変わったら）
		PartyIcon.set(titleIcon, view, partyIndex, PartyIcon.stateOf(s))
		local plaque = panel:FindFirstChild("TitlePlaque", true)
		if plaque then
			for _, d in plaque:GetDescendants() do
				if d:IsA("TextLabel") and d.Text ~= "" then
					Loc.set(d, PartyIcon.name(view, partyIndex))
				end
			end
		end
		if s.hp then
			key ..= ":" .. table.concat(s.hp, ",")
		end
		local rp = replay
		if rp then
			key ..= ":" .. rp.phase .. ":" .. table.concat(rp.hp, ",") .. ":" .. tostring(rp.turn) .. ":" .. #rp.deltas
		end
		local exploring = s.state ~= "waiting"
		if key == lastKey then
			return
		end
		lastKey = key
		body:ClearAllChildren()
		actions:ClearAllChildren()
		new("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = body,
		})
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = actions,
		})
		-- 行き先と残り時間（移動中・帰還中・探索中）
		if s.state ~= "waiting" and s.dungeonId then
			local d = master.dungeons[s.dungeonId]
			local line = Components.text({
				text = if s.merchant
					then Words.merchant -- 商人へ（D-274）
					elseif s.smith then Words.smith.title -- 鍛冶屋へ（D-484）
					elseif s.raid then Words.raidBoss -- レイドボスへ（D-275）
					elseif s.rareSlot then Words.rareDungeon -- レアダンジョン（D-307）
					elseif d and s.great then Fmt.src(d.nameEn) .. "  ·  " .. Loc.fmt(
						Words.great.layer,
						s.great.layer,
						s.great.layers
					) -- 大型ダンジョンの今の層（D-441）
					elseif d then d.nameEn
					else s.dungeonId,
				size = 23,
				color = C.inkDark,
				font = Tokens.font.bodyStrong,
			})
			line.LayoutOrder = 0
			line.Parent = body
			-- 帰るまでの残り（商人は着くまで・とどまっている間は Shopping）。数字は 0.25 秒ごとに更新
			local clockLine = Components.text({ text = "", size = 21, color = C.inkMid, font = Tokens.font.number })
			clockLine.Name = "Clock"
			clockLine.LayoutOrder = 1
			clockLine.Parent = body
		end
		local maxHp = {}
		local ok, snaps = pcall(function()
			return require("@game/ReplicatedStorage/Core/Game").query.partySnapshots(view, partyIndex, master)
		end)
		if ok and type(snaps) == "table" then
			for i, sn in snaps do
				maxHp[i] = sn.maxHp
			end
		end
		local order = 1
		local memberIdx = 0
		for _, uid in party.slots do
			if uid ~= "" and view.adventurers[uid] then
				memberIdx += 1
				local hp = if rp and rp.phase ~= "outbound"
					then rp.hp[memberIdx]
					elseif s.state == "exploring" and s.hp then s.hp[memberIdx]
					else nil
				local delta = nil
				if rp and rp.phase == "floor" then
					for _, d in rp.deltas do
						if d.index == memberIdx then
							delta = d.amount
						end
					end
					-- このターンに敵から受けたダメージ（行の棒の横に赤：D-249 ③）
					if rp.hit and rp.hit.index == memberIdx and rp.hit.amount > 0 then
						delta = -rp.hit.amount
					end
					local _, mySlot = Party.find(view, uid)
					for _, a in rp.actions do
						if a.kind == "heal" and a.target == mySlot then
							delta = a.amount
						end
					end
				end
				local adv = view.adventurers[uid]
				local isLeader = Party.leader(view, partyIndex) == uid
				local row = memberRow(
					adv,
					hp,
					maxHp[memberIdx],
					delta,
					exploring,
					isLeader,
					Power.adventurer(view, adv, master)
				)
				-- 行と、押す面を重ねる入れ物（押す面を行の並び（UIListLayout）に入れないため）
				local holder: Frame = new("Frame", {
					Name = "Member_" .. uid,
					Size = row.Size,
					BackgroundTransparency = 1,
					Parent = body,
				})
				order += 1
				holder.LayoutOrder = order
				row.Size = UDim2.fromScale(1, 1)
				row.Parent = holder
				-- 行を押すと「リーダーにする」の面（今のリーダーの行は何もしない：D-271 ①）
				if not isLeader then
					local tap: TextButton = new("TextButton", {
						Name = "Tap",
						Text = "",
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						ZIndex = 6,
						Parent = holder,
					})
					tap.Activated:Connect(function()
						openLeaderSheet(adv)
					end)
				end
			end
		end
		if s.state == "waiting" then
			-- 4人の下の空いた所にパーティ戦力（D-500）
			local total = Power.party(view, partyIndex, master)
			if total > 0 then
				local pw = WarehouseCommon.powerPill(total, 23, Words.partyPower)
				pw.Name = "PartyPower"
				pw.LayoutOrder = 100
				pw.Parent = body
			end
			local menu = Components.button({
				kind = "brown",
				width = 180,
				height = 66,
				icon = "@party",
				label = Words.editParty, -- D-265 ⑥（Menu をやめた）
				name = "Menu",
				glyph = "X",
				onClick = function()
					-- 全員が冒険中に雇った人がいれば、その人を控えの先頭で光らせて開く（D-265 ②の帰還後の誘導）
					local pending = HubState.pendingNewcomers(Session.view)
					for _, u in pending do
						HubState.newcomers[u] = nil -- 誘導は一度だけ
					end
					api.open("PartyMenu", { partyIndex = partyIndex, newcomer = pending[1] }) -- S-12
				end,
			})
			menu.LayoutOrder = 1
			menu.Parent = actions
			Guide.mark(menu, #HubState.pendingNewcomers(view) > 0, 18) -- 帰還後の誘導：Edit Party（D-265 ②）
			-- Go は行けるダンジョンの一覧の窓を開く（D-282。D-244 ② の「一番浅いダンジョンへ」と行き先の札は置き換え）
			-- 転生の途中の人がいれば灰色にし、押すと理由（D-264 ②）
			local inRebirth = HubState.inRebirth(view, partyIndex)
			local canGo = HubState.firstUnlocked(view) ~= nil and not inRebirth -- 解放済みのダンジョンがあるか
			local go = Components.button({
				kind = if canGo then "gold" else "disabled",
				width = 190,
				icon = "▶",
				label = Words.go,
				name = "Go",
				glyph = "A",
				reason = if inRebirth then Words.reason.inRebirth else nil,
				onClick = function()
					if canGo then
						api.open("DungeonPick", { partyIndex = partyIndex }) -- 行き先の一覧（party/DungeonPick）
					end
				end,
			})
			go.LayoutOrder = 2
			go.Parent = actions
			Guide.mark(go, Guide.is("go") and canGo, 18) -- 初回の誘導：Go（一覧の窓でも金の Go を光らせる）
		elseif visitSlot(view) then
			-- 商人・鍛冶屋に着いている：店を開くボタンだけ（D-503）
			local at = visitSlot(view) :: number
			local smith = s.smith == true
			local openBtn = Components.button({
				kind = "gold",
				width = 300,
				icon = if smith then "@anvil" else "@merchant",
				label = if smith then Words.openForge else Words.openShop,
				name = "OpenVisit",
				glyph = "A",
				onClick = function()
					EventWorld.markOpened(if smith then "smith" else "merchant", at)
					Nav.open(if smith then "Smith" else "Merchant", { slot = at })
				end,
			})
			openBtn.LayoutOrder = 1
			openBtn.Parent = actions
		else
			-- 自動再派遣のスイッチ（D-125・D-214 ⑥）。オン／オフが形で分かるスイッチの形と「Auto Repeat」（D-269 ②）。
			-- 大型ダンジョンは自動再派遣にできない（D-441 ⑦）ので出さない
			local on = party.autoRepeat ~= nil
			local toggle = Components.switchButton({
				on = on,
				width = 226,
				height = 48, -- 小さく（D-336 ⑥⑪）
				label = Words.autoRepeat,
				name = "Repeat",
				onClick = function()
					Session.send({
						type = "SetAutoRepeat",
						partyIndex = partyIndex,
						dungeonId = if on then nil else s.dungeonId,
					})
				end,
			})
			toggle.LayoutOrder = 2
			toggle.Parent = actions
			toggle.Visible = s.great == nil
			-- 冒険中は編成できない。灰色の Edit Party を押すと理由を出す（D-265 ②）
			local menu = Components.button({
				kind = "disabled",
				width = 154, -- 面の幅に収める（D-336 ⑪）
				height = 66,
				icon = "@party",
				label = Words.editParty,
				name = "Menu",
				reason = Words.reason.editOut,
			})
			menu.LayoutOrder = 1
			menu.Parent = actions
		end
	end

	-- 再生（0.25 秒ごと）：メンバーの HP と、ダンジョンの中なら探索の面（D-336）
	local infoOf: { [string]: ExploreView.Info } = {}
	local explore: any = nil
	local function setSmallVisible(v: boolean)
		panel.Visible = v
		close.Visible = v
		titleIcon.Visible = v
	end
	local function drawScene(view: any)
		local e = Game.query.expeditionOf(view, partyIndex)
		local st: Replay.State? = nil
		local info: ExploreView.Info? = nil
		if e and e.log then
			info = infoOf[e.uid]
			if info == nil then
				local slots, mh, names = {}, {}, {}
				local snaps = Game.query.partySnapshots(view, partyIndex, master)
				for i, uid in e.memberUids do
					local _, slot = Party.find(view, uid)
					slots[i] = slot or i
					mh[i] = if snaps[i] then snaps[i].maxHp else 1
					local adv = view.adventurers[uid]
					names[i] = if adv then Loc.name(adv.name) else "?"
				end
				info = { slots = slots, maxHp = mh, names = names, uids = table.clone(e.memberUids) }
				infoOf[e.uid] = info
				ExploreView.preload(e)
			end
			st = Replay.at(
				e.log,
				(info :: ExploreView.Info).slots,
				(info :: ExploreView.Info).maxHp,
				Session.now(),
				master.K
			)
		end
		replay = st
		-- 行き先の下の時計
		local clockLine = body:FindFirstChild("Clock") :: TextLabel?
		if clockLine then
			local s = HubState.status(view, partyIndex)
			clockLine.Text = if e
					and (e.merchant or e.smith)
					and Session.now() < (e.arriveAt or 0)
				then Loc.src(Words.arrivesIn) .. " " .. clock(e.arriveAt - Session.now())
				elseif e and e.merchant and st and st.phase ~= "inbound" then Loc.src(Words.atShop)
				elseif e and e.smith and st and st.phase ~= "inbound" then Loc.src(Words.smith.forging)
				elseif s.greatCamp then Loc.src(Words.great.autoReturnIn) .. " " .. HubState.clock(s.campLeft or 0)
				elseif
					s.great and s.remaining == nil
				then "" -- 層の中：帰る時刻はまだ決まっていない（D-441）
				else Loc.key("UI.PartyPanel.backIn", "Back in {1}", { HubState.clock(s.remaining or 0) })
		end
		-- ダンジョンの中（フロア）だけ探索の面（商人はマップ上のまま）
		local inDungeon = e ~= nil and st ~= nil and st.phase == "floor" and not e.merchant and not e.smith
		if inDungeon then
			if explore == nil then
				explore = ExploreView.new(frame, {
					band = band,
					title = PartyIcon.name(view, partyIndex),
					onClose = api.close,
					onRepeat = function()
						local v = Session.view
						local p = v and v.parties and v.parties[partyIndex]
						local on = p ~= nil and p.autoRepeat ~= nil
						Session.send({
							type = "SetAutoRepeat",
							partyIndex = partyIndex,
							dungeonId = if on then nil else (e :: any).dungeonId,
						})
					end,
				})
				setSmallVisible(false)
			end
			local p = view.parties and view.parties[partyIndex]
			explore.update(view, e, st, info, p ~= nil and p.autoRepeat ~= nil)
		elseif explore then
			explore.destroy()
			explore = nil
			setSmallVisible(true)
		end
	end
	local alive = true
	task.spawn(function()
		while alive do
			local view = Session.view
			if view then
				drawScene(view)
				render(view)
			end
			task.wait(0.25)
		end
	end)
	local conn = Session.changed:connect(function(view)
		if alive then -- 閉じたあとに届いた知らせでは描かない
			render(view)
		end
	end)
	render(Session.view)
	return {
		frame = frame,
		scrim = 0.5, -- D-225 ③
		passThrough = true, -- 開いたままでも 3D マップのカメラを動かせる（D-270）
		destroy = function()
			alive = false
			if explore then
				explore.destroy()
				explore = nil
			end
			conn.disconnect()
		end,
	}
end

Nav.register("PartyPanel", build)

return {}
