--!strict
-- Post の画面（受け取り箱：D-164・D-356）。ホームの右上の Post ボタン（受け取る物があるときだけ出る）から開く。
--   入るのは、開けずに次の冒険へ出たパーティの宝箱（Adventure：D-302）・ゲームを離れていた間のレイドの宝箱（Raid）・
--   紹介の報酬（Friend）・所属枠がいっぱいで入れなかった7日目のユニーク（Login：D-176）。
--   - 真ん中の面に、届いた物を1件ずつ行で並べる。左に出どころのアイコンと語、右に中身の札（画像と数）。
--   - 右下の金の Claim All で全部受け取り、獲得の演出（ui/RewardBurst）で見せる。回収したら閉じる。
--   - 所属枠がいっぱいのユニークは受け取れないので、その行だけ赤い縁と「Roster full」を出して残す。
--   - 宝箱はレアリティを見せない閉じた箱の絵（D-087）。

local HubState = require("../../hub/HubState")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local RewardBurst = require("../../ui/RewardBurst")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local ChestCommon = require("../chest/ChestCommon")
local master = require("../../Master")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.post

local PANEL_W = 900
local PANEL_H = 470 -- 帯の下に収まる高さ（iPhone 11 で上の帯にかからない）
local ROW_H = 72
local PIC = 48 -- 札の画像
local SOURCE_W = 140 -- 出どころの語の幅
local CLOSED_CHEST = 1 -- 閉じた宝箱の絵（レアリティを見せない：D-087）

-- 中身の札（画像と数）。外の枠に丸札の下地（D-395）、中の列に画像と数を並べる（並べる枠には下地を敷けないため）
local function pill(img: string?, text: string, face: boolean?): Frame
	local f: Frame = new("Frame", {
		Name = "Pill",
		Size = UDim2.fromOffset(0, PIC + 8),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner((PIC + 8) / 2) },
	})
	local r: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, PIC + 8),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 2,
		[CHILDREN] = {
			Components.padding(0, 16, 0, 6),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = f,
	})
	local pic: ImageLabel = new("ImageLabel", {
		Name = "Pic",
		LayoutOrder = 1,
		Image = img or "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PIC, PIC),
		ScaleType = if face then Enum.ScaleType.Crop else Enum.ScaleType.Fit,
		Parent = r,
	})
	if face then
		Components.corner(PIC / 2).Parent = pic
	end
	local t = Components.text({ text = text, size = T.label, color = C.numHi, font = Tokens.font.number })
	t.LayoutOrder = 2
	t.Parent = r
	Components.backdrop(f, "pill", { material = "tag" })
	return f
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local entries: { any } = if view then view.inbox or {} else {} -- 端末の状態では要約済み（Protocol：Game.query.inbox）
	local roster = 0
	for _ in (view and view.adventurers or {}) :: { [string]: any } do
		roster += 1
	end
	local rosterSize = if view then view.expansions.rosterSize else 0
	local frame: Frame = new("Frame", {
		Name = "Post",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, PANEL_H),
		position = UDim2.new(0.5, 0, 0.5, Root.bandBottom() / 2), -- 上の帯（Roblox）の分だけ下げる
		anchor = Vector2.new(0.5, 0.5),
		title = { "@inbox", W.title },
		dark = true,
	})
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel

	-- 行を並べる台はくぼんだ溝の部品（D-395。商人の品の台と同じ）。行が面の枠に付かないよう内側に余白を取る
	local well = Components.skin("well", {
		name = "RowsWell",
		size = UDim2.new(1, 0, 1, -(Tokens.size.btnPrimaryH + 28)),
		material = "well",
	})
	well.Parent = content
	local list: ScrollingFrame = new("ScrollingFrame", {
		Name = "Rows",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.bronze,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		[CHILDREN] = {
			new(
				"UIListLayout",
				{ Padding = UDim.new(0, Tokens.spacing.rowGap), SortOrder = Enum.SortOrder.LayoutOrder }
			),
			Components.padding(10, 16, 10, 16), -- 右は帯（スクロールバー）の分も含む
		},
		Parent = well,
	})

	local claimable = 0
	local firstPic: { [string]: GuiObject } = {} -- 種類ごとの最初の札の画像（獲得の演出の飛び出す元）
	for i, entry in entries do
		local blocked = entry.uniqueId ~= nil and roster >= rosterSize
		local onlyUnique = entry.gold == nil and entry.chests == nil and entry.items == nil
		if not (blocked and onlyUnique) then
			claimable += 1
		end
		-- 行はカードの部品（D-395）。外の枠に下地、中の列（Row）に出どころと中身を並べる
		local card = Components.skin("card", {
			name = "Entry_" .. tostring(entry.uid),
			size = UDim2.new(1, 0, 0, ROW_H),
			material = "card",
			grain = 0.55,
		})
		card.LayoutOrder = i
		card.Parent = list
		if blocked then
			-- 受け取れない行の赤い縁（部品の縁の上に重ねる）
			new("Frame", {
				Name = "Blocked",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = { Components.corner(8), Components.stroke(C.warnDark, 2) },
				Parent = card,
			})
		end
		local row: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			[CHILDREN] = {
				Components.padding(0, 14, 0, 14),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 14),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = card,
		})
		-- 出どころ（アイコンの丸と語：D-251 ①）。丸は押せない札の部品（D-395）
		local disc: Frame = new("Frame", {
			Name = "Source",
			LayoutOrder = 0,
			Size = UDim2.fromOffset(56, 56),
			BackgroundColor3 = C.ch13,
			[CHILDREN] = { Components.corner(28), Components.stroke(C.bronze, 2) },
			Parent = row,
		})
		Components.backdrop(disc, "pill", { material = "tag" })
		local icon = Components.text({
			text = ChestCommon.sourceIcon[entry.source] or "@inbox",
			size = 28,
			color = C.bronzeHi,
			font = Tokens.font.number,
		})
		icon.AutomaticSize = Enum.AutomaticSize.None
		icon.Size = UDim2.fromScale(1, 1)
		icon.ZIndex = 2
		icon.Parent = disc
		local word = Components.text({
			text = ChestCommon.sourceWord[entry.source] or W.title,
			size = T.label,
			color = C.inkLight,
			font = Tokens.font.display,
		})
		word.AutomaticSize = Enum.AutomaticSize.None
		word.Size = UDim2.fromOffset(SOURCE_W, 48)
		word.TextXAlignment = Enum.TextXAlignment.Left
		word.LayoutOrder = 1
		word.Parent = row
		local order = 2
		local function put(p: Frame, kind: string)
			p.LayoutOrder = order
			order += 1
			p.Parent = row
			if firstPic[kind] == nil then
				firstPic[kind] = p:FindFirstChild("Pic", true) :: GuiObject -- 画像は札の中の列（Row）にある
			end
		end
		if entry.uniqueId then
			local u = master.uniques[entry.uniqueId]
			put(
				pill(if u then Portrait.image(u.appearanceId) else nil, if u then (u.nameEn or u.name) else "", true),
				"unique"
			)
			if blocked then
				local warn = Components.text({
					text = "",
					size = T.caption,
					color = C.warnDark,
					font = Tokens.font.bodyStrong,
				})
				Components.setParts(warn, { "@warning", W.rosterFull })
				warn.LayoutOrder = 90
				warn.Parent = row
			end
		end
		if entry.gold then
			put(pill(Art.reward("gold"), "+" .. HubState.formatNumber(entry.gold)), "gold")
		end
		for _, c in entry.chests or {} do
			put(pill(Art.chest(CLOSED_CHEST, false), "×" .. HubState.formatNumber(c.count)), "chest")
		end
		local ids = {}
		for itemId in entry.items or {} do
			table.insert(ids, itemId)
		end
		table.sort(ids)
		for _, itemId in ids do
			put(pill(Art.item(itemId), "×" .. HubState.formatNumber(entry.items[itemId])), itemId)
		end
	end

	-- Claim All：全部受け取り、獲得の演出で見せる
	local busy = false
	local function claimAll()
		if busy then
			return
		end
		busy = true
		local hasGold, hasChest = false, false
		for _, e in entries do
			hasGold = hasGold or (e.gold or 0) > 0
			hasChest = hasChest or e.chests ~= nil
		end
		-- メイン画面の所持金・宝箱の数は、物が着くまで前の数のまま（D-356）
		if hasGold then
			HubState.hold("gold")
		end
		if hasChest then
			HubState.hold("chests")
		end
		local r = Session.sendAndWait({ type = "ClaimInbox" })
		if not (r and r.ok) then
			busy = false
			HubState.release("gold")
			HubState.release("chests")
			return
		end
		local items: { RewardBurst.Item } = {}
		local remaining = 0
		for _, e in r.events or {} do
			if e.type == "InboxClaimed" then
				remaining = e.remaining or 0
				if (e.gold or 0) > 0 then
					table.insert(items, {
						image = Art.reward("gold"),
						n = e.gold,
						prefix = "+",
						coin = true,
						from = firstPic.gold,
						to = RewardBurst.hubTarget("Gold"),
						onArrive = function()
							HubState.release("gold")
						end,
					})
				end
				local chests = 0
				for _, c in e.chests or {} do
					chests += c.count
				end
				if chests > 0 then
					table.insert(items, {
						image = Art.chest(CLOSED_CHEST, false),
						n = chests,
						prefix = "×",
						from = firstPic.chest,
						to = RewardBurst.hubTarget("ChestButton"),
						onArrive = function()
							HubState.release("chests")
						end,
					})
				end
				local ids = {}
				for itemId in e.items or {} do
					table.insert(ids, itemId)
				end
				table.sort(ids)
				for _, itemId in ids do
					table.insert(items, {
						image = Art.item(itemId),
						n = e.items[itemId],
						prefix = "×",
						from = firstPic[itemId],
					})
				end
			elseif e.type == "UniqueJoined" then
				local u = master.uniques[e.uniqueId]
				table.insert(items, {
					image = if u then Portrait.image(u.appearanceId) else nil,
					n = 1,
					prefix = "×",
					from = firstPic.unique,
				})
			end
		end
		if #items == 0 then
			busy = false
			HubState.release("gold")
			HubState.release("chests")
			Nav.replace("Post")
			return
		end
		Sfx.play("reward_get") -- 包みを開ける音（D-393）
		RewardBurst.play({
			items = items,
			onCollect = function()
				if Nav.topId() == "Post" then
					if remaining > 0 then
						Nav.replace("Post") -- 枠がいっぱいのユニークだけが残る
					else
						Nav.close()
					end
				end
			end,
			onDone = function()
				HubState.release("gold")
				HubState.release("chests")
			end,
		})
	end
	local btn = Components.button({
		kind = if claimable > 0 then "gold" else "disabled",
		width = 320,
		icon = "✓",
		label = W.claimAll,
		name = "ClaimAll",
		glyph = "A",
		onClick = claimAll,
		reason = if claimable > 0 then nil else W.rosterFullReason,
	})
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = UDim2.fromScale(1, 1)
	btn.Parent = content
	return { frame = frame }
end

Nav.register("Post", build)

return {}
