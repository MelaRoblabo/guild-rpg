--!strict
-- S-31b+e 結果（開封結果の表とまとめを1枚に：D-223 ①・D-268 ④⑤・D-339）。
--   - 題の札に何を開けたか（パーティの持ち帰りは「<名前>'s Party」、山はダンジョン名・特別な宝箱の語、All は All Chests）。
--   - 左の列：開けた宝箱の絵と「×N opened」、レアリティごとの内訳（開けた後なので見せてよい。D-087 は開けるまで）。
--   - 右の列：行き先ごとの列（押せない四角い板）。上から 強くなる品のカード（品→顔へ Equip：D-268 ④）・
--     ゴールド（金貨の山、+N Gold、内訳）・自動売却（売った品の小さな絵、N items sold）・倉庫（入った品の小さな絵、
--     +N to Warehouse、強くなる品に ▲、Sell で売られる品にコインの印）・道具（残した指南書など）。
--   - 動き（D-269）：宝箱から品が出て、列を上から順に埋める。ゴールドは数え上がって右上の所持金へ、売った品は SOLD のハンコ、
--     倉庫の品は倉庫の絵へ。画面を触ると飛ばす。
--   - 右下：Sell（茶。今の装備より弱いものを売る：D-167・D-207）と、続けて開ける金（同じ山の残り。All なら全部の山）。
--     続けて開けられる宝箱がなければ Open は出さない（D-339 ⑤）。
--   - Equip できる品・Sell できる品・続けて開けられる宝箱のどれもなければ、約3秒で閉じる（触ればすぐ閉じる：D-339 ⑥）。
--   - × で閉じたらマップへ戻る。宝箱が残っているときだけ宝箱の一覧へ戻る（D-268 ⑤）。

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ChestCommon = require("./ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local Game = require("@game/ReplicatedStorage/Core/Game")
local GoldBand = require("../../ui/GoldBand")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local ResultSummary = require("../../chest/ResultSummary")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Guide = require("../../hub/Guide")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local T = Tokens.text
local I = ChestCommon.icon
local new = Create.new
local CHILDREN = Create.Children
local W = Words.chestResult

local CARDS = 2 -- 1枚に並べるカードの数（D-223 ①の見本）
local SLOT_WORD = { weapon = "Weapon", armor = "Armor", sub = "Accessory" } -- 枠の語（D-268 ④）
local VALUE_WORD = { weapon = "ATK", armor = "DEF", sub = "DEF" } -- 差の数字に添える語（D-264 ②）
local HERO_W = 420 -- T4 の主役の列
local THUMB = 48 -- 列の小さな絵
local THUMBS = 7 -- 1列に並べる小さな絵の数（それより多ければ +N。見出しの語の幅を残す）
local LANE_H = 60
local CARD_H = 172

-- 画面の動きの秒（ゲームの数値ではない）
local TIME = { hero = 0.35, lane = 0.4, thumb = 0.05, close = 3 }

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function label(text: string, size: number, color: Color3, font: Font?): TextLabel
	return Components.text({ text = text, size = size, color = color, font = font })
end

-- 何を開けたか（D-339 ①）
local function titleOf(batch: ChestCommon.Batch): string
	if batch.title then
		return batch.title
	end
	if batch.all then
		return W.allChests
	end
	local key = batch.piles[1] or ""
	local info = ChestCommon.pileInfo(key)
	if not info.special then
		return info.name
	end
	local kind = string.match(key, "^special:(%a+)") or ""
	if kind == "rare" then
		return string.format(W.rareChests, info.name)
	end
	return string.format(W.kindChests, ChestCommon.sourceWord[kind] or "")
end

-- 小さな絵（レアリティの枠）。grey＝売った品
local function thumb(image: string?, rarity: number?, grey: boolean?): Frame
	local f: Frame = new("Frame", {
		Name = "Thumb",
		Size = UDim2.fromOffset(THUMB, THUMB),
		BackgroundColor3 = C.ch13,
		[CHILDREN] = {
			Components.corner(8),
			Components.stroke(if rarity then ChestCommon.rarityColor(rarity) else C.ch16, 2),
		},
	})
	if image then
		local img = Art.put(f, image, { inset = 3 })
		if img and grey then
			img.ImageTransparency = 0.45
			img.ImageColor3 = Color3.fromRGB(200, 190, 170)
		end
	end
	return f
end

-- 絵の右上の小さな印（▲・コイン）
local function badge(parent: GuiObject, text: string, fill: Color3, ink: Color3)
	local b: Frame = new("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = fill,
		ZIndex = 5,
		[CHILDREN] = { Components.corner(12), Components.stroke(C.ch13, 2) },
		Parent = parent,
	})
	local t = label(text, T.caption, ink, Tokens.font.number)
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Size = UDim2.fromScale(1, 1)
	t.TextSize = 16
	t.ZIndex = 6
	t.Parent = b
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local batch: ChestCommon.Batch = (params :: any).batch
	local sum = batch.summary or ResultSummary.new()
	-- 初回の誘導の Equip の段：結果に Equip が出るならそれを光らせ、出ないならここで済んだ扱い（D-244 ①・D-246 ①）
	local guideEquip = false
	if Guide.is("equip") then
		local v = Session.view
		for i, u in batch.plan do
			local adv = v and v.adventurers[u.advUid]
			local item = v and v.equipment[u.itemUid]
			if i <= CARDS and adv and item and item.equippedBy ~= adv.uid and not ChestCommon.isBusy(v, adv.uid) then
				guideEquip = true
				break
			end
		end
		if not guideEquip then
			Guide.done("equip")
		end
	end
	local band = Root.bandBottom()
	local top = band + 34
	local frame = Screen.scene("ChestResults")
	local closed = false
	local function closeScreen()
		if closed then
			return
		end
		closed = true
		-- 閉じたらマップへ。宝箱が残っているときだけ一覧へ（D-268 ⑤）
		local v = Session.view
		if v and #ChestCommon.allPiles(v) > 0 then
			api.close()
		else
			api.home()
		end
	end
	Screen.closeTopRight(frame, closeScreen)
	local unband = GoldBand.attach(frame) -- 所持金（ゴールドの行き先：D-327）
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local busy = false
	local justEquipped: { [string]: boolean } = {} -- Equip した直後のカード（差をカウントアップで見せる）
	local firstRender = true
	local introDone = false
	local finals: { () -> () } = {} -- 飛ばしたときに一気に終わらせる
	local countdown: Frame? = nil

	local render: () -> ()

	-- できることがなければ、約3秒で閉じる（D-339 ⑥）
	local function evaluateClose(equipable: number, sellable: number, canOpen: boolean)
		if countdown then
			countdown:Destroy()
			countdown = nil
		end
		if not ResultSummary.autoClose({ equipable = equipable, sellable = sellable, canOpen = canOpen }) then
			return
		end
		local track: Frame = new("Frame", {
			Name = "Closing",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -40, 1, -40),
			Size = UDim2.fromOffset(320, 8),
			BackgroundColor3 = C.barTrack,
			ZIndex = 20,
			[CHILDREN] = { Components.corner(4) },
			Parent = body,
		})
		local fill: Frame = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.bronzeHi,
			ZIndex = 21,
			[CHILDREN] = { Components.corner(4) },
			Parent = track,
		})
		countdown = track
		tween(fill, TIME.close, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear).Completed:Once(function()
			if countdown == track then
				closeScreen()
			end
		end)
	end

	render = function()
		body:ClearAllChildren()
		table.clear(finals)
		local animate = firstRender and not Motion.reduced()
		firstRender = false
		local view = Session.view
		if view == nil then
			return
		end
		local function at(t: number, f: () -> ())
			if not animate then
				f()
				return
			end
			table.insert(finals, f)
			task.delay(t, function()
				local i = table.find(finals, f)
				if i then
					table.remove(finals, i)
					f()
				end
			end)
		end

		-------------------------------------------------------------------
		-- 左：開けた宝箱
		local hero, heroContent = Components.panel({
			size = UDim2.new(0, HERO_W, 1, -top - 24),
			position = UDim2.fromOffset(40, top),
			title = titleOf(batch),
			dark = true,
		})
		hero.Name = "Opened"
		hero.Parent = body
		local chestPic: Frame = new("Frame", {
			Name = "Chest",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 8),
			Size = UDim2.fromOffset(210, 210),
			BackgroundTransparency = 1,
			Parent = heroContent,
		})
		Art.put(chestPic, Art.chest(ResultSummary.topRank(sum), true))
		local opened = label(string.format(W.opened, batch.opened), T.display, C.numHi, Tokens.font.display)
		opened.AnchorPoint = Vector2.new(0.5, 0)
		opened.Position = UDim2.new(0.5, 0, 0, 226)
		opened.Parent = heroContent
		-- レアリティごとの内訳
		local ranks: Frame = new("Frame", {
			Name = "Ranks",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 286),
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIGridLayout", {
					CellSize = UDim2.fromOffset(108, 56),
					CellPadding = UDim2.fromOffset(8, 8),
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = heroContent,
		})
		for k, r in ResultSummary.rankList(sum) do
			local cell: Frame = new("Frame", {
				LayoutOrder = k,
				BackgroundColor3 = C.ch16,
				[CHILDREN] = {
					Components.corner(10),
					Components.stroke(ChestCommon.rarityColor(r.rank), 2),
					Components.padding(0, 10, 0, 4),
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = ranks,
			})
			local p: Frame = new("Frame", {
				LayoutOrder = 1,
				Size = UDim2.fromOffset(48, 48),
				BackgroundTransparency = 1,
				Parent = cell,
			})
			Art.put(p, Art.chest(r.rank, true))
			local n = label("×" .. HubState.formatNumber(r.n), T.label, C.inkLight, Tokens.font.number)
			n.LayoutOrder = 2
			n.Parent = cell
		end
		if animate then
			local s = new("UIScale", { Scale = 0.6, Parent = chestPic })
			tween(s, TIME.hero, { Scale = 1 }, Enum.EasingStyle.Back)
			local fx = Art.fx("sparkle")
			if fx then
				local g: ImageLabel = new("ImageLabel", {
					Image = fx,
					ImageColor3 = C.rewardGlow,
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(80, 80),
					ZIndex = 5,
					Parent = chestPic,
				})
				tween(g, 0.6, { Size = UDim2.fromOffset(320, 320), ImageTransparency = 1 }).Completed:Once(function()
					g:Destroy()
				end)
			end
		end

		-------------------------------------------------------------------
		-- 右：行き先ごとの列
		local rightX = 40 + HERO_W + 24
		local panel, content = Components.panel({
			size = UDim2.new(1, -rightX - 40, 0, 720 - 24 - 85 - 12 - top),
			position = UDim2.fromOffset(rightX, top),
		})
		panel.Name = "Lanes"
		panel.Parent = body
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })

		local preview = Game.query.bulkSellPreview(view, batch.itemUids, master)
		local selling: { [string]: boolean } = {}
		for _, uid in preview.equipmentUids do
			selling[uid] = true
		end
		local upgradeOf: { [string]: boolean } = {}
		for _, u in batch.plan do
			upgradeOf[u.itemUid] = true
		end

		-- 1. 強くなる品のカード
		local equipable = 0
		local shown = 0
		local cardsRow: Frame? = nil
		if #batch.plan > 0 then
			local rowFrame: Frame = new("Frame", {
				Name = "Upgrades",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, CARD_H),
				BackgroundTransparency = 1,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = content,
			})
			cardsRow = rowFrame
			for i, u in batch.plan do
				if i > CARDS then
					break
				end
				local adv = view.adventurers[u.advUid]
				local item = view.equipment[u.itemUid]
				if adv and item then
					shown += 1
					local base = master.equipmentBases[item.baseId]
					local slot = (base and base.slot) or u.slot
					local card: Frame = new("Frame", {
						Name = "Card" .. i,
						LayoutOrder = i,
						Size = UDim2.new(0.5, -5, 1, 0),
						BackgroundColor3 = C.ch75,
						[CHILDREN] = { Components.corner(8), Components.stroke(C.ch50, 2) },
						Parent = rowFrame,
					})
					local pic: Frame = new("Frame", {
						Name = "Picture",
						Position = UDim2.fromOffset(10, 10),
						Size = UDim2.fromOffset(88, 88),
						BackgroundColor3 = ChestCommon.equipBg(item, C.ch13), -- エンチャントのランク（D-316）
						[CHILDREN] = {
							Components.corner(12),
							Components.stroke(ChestCommon.rarityColor(item.rarity), 3),
						},
						Parent = card,
					})
					Art.put(pic, Art.equip(item), { inset = 6 })
					local nm = label(ChestCommon.itemName(item), T.label, C.inkDark, Tokens.font.display)
					nm.AutomaticSize = Enum.AutomaticSize.None
					nm.Position = UDim2.fromOffset(108, 10)
					nm.Size = UDim2.new(1, -118, 0, 28)
					nm.TextXAlignment = Enum.TextXAlignment.Left
					nm.TextTruncate = Enum.TextTruncate.AtEnd
					nm.Parent = card
					local rr = master.raw.Rarities[item.rarity]
					local tag = label(
						ChestCommon.rarityShape(item.rarity)
							.. " "
							.. (if rr then rr.nameEn else "")
							.. "  ·  "
							.. (SLOT_WORD[slot] or ""),
						T.caption,
						C.inkMid,
						Tokens.font.bodyStrong
					)
					tag.Position = UDim2.fromOffset(108, 40)
					tag.TextXAlignment = Enum.TextXAlignment.Left
					tag.Parent = card
					-- 差は1つだけ：DEF 21 → 31 と ▲10（D-339 ③）
					local word = VALUE_WORD[slot] or ""
					local diff = u.value - u.current
					local delta = label("", T.body, C.inkDark, Tokens.font.number)
					delta.Name = "Delta"
					delta.Position = UDim2.fromOffset(108, 68)
					delta.TextXAlignment = Enum.TextXAlignment.Left
					delta.Parent = card
					local function setDelta(v: number)
						delta.Text = string.format("%s %d → %d", word, u.current, v)
					end
					setDelta(u.value)
					local up = label(
						(if diff >= 0 then "▲" else "▼") .. tostring(math.abs(diff)), -- ▲ は記号のまま（Guild UI：数字に付く ▲▼）
						T.body,
						if diff > 0 then C.up else C.warn,
						Tokens.font.number
					)
					up.AnchorPoint = Vector2.new(1, 0)
					up.Position = UDim2.new(1, -12, 0, 68)
					up.Parent = card
					-- 誰に：小さな顔と Equip（済んだら ✓）
					local face: Frame = new("Frame", {
						Name = "Face",
						AnchorPoint = Vector2.new(0, 1),
						Position = UDim2.new(0, 10, 1, -8),
						Size = UDim2.fromOffset(56, 56),
						BackgroundColor3 = C.ch13,
						[CHILDREN] = { Components.corner(10) },
						Parent = card,
					})
					Portrait.fill(face, adv.appearanceId)
					local equipped = item.equippedBy == adv.uid
					if equipped then
						local who = label(adv.name, T.label, C.inkDark, Tokens.font.display)
						who.AnchorPoint = Vector2.new(0, 0.5)
						who.Position = UDim2.new(0, 76, 1, -36)
						who.Parent = card
						local mark: Frame = new("Frame", {
							Name = "Equipped",
							AnchorPoint = Vector2.new(1, 1),
							Position = UDim2.new(1, -10, 1, -10),
							Size = UDim2.fromOffset(52, 52),
							BackgroundColor3 = C.okGreen,
							[CHILDREN] = { Components.corner(26), Components.stroke(C.ch13, 3) },
							Parent = card,
						})
						local ok = label("✓", T.title, C.inkDark, Tokens.font.number)
						ok.AutomaticSize = Enum.AutomaticSize.None
						ok.Size = UDim2.fromScale(1, 1)
						ok.Parent = mark
						if justEquipped[item.uid] then
							justEquipped[item.uid] = nil
							-- 付けた直後：差の数字が今の値から新しい値へカウントアップする
							Motion.countUp(delta, u.current, u.value, {
								float = false,
								format = function(n: number): string
									return string.format("%s %d → %d", word, u.current, n)
								end,
							})
							if diff ~= 0 then
								Motion.floatText(
									face,
									(if diff > 0 then "+" else "") .. diff,
									if diff > 0 then C.up else C.warn
								)
							end
							Motion.bump(face, 0.2)
						end
					else
						local canEquip = not ChestCommon.isBusy(view, adv.uid)
						if canEquip then
							equipable += 1
						end
						local equip = Components.button({
							kind = if canEquip then "gold" else "disabled",
							width = 220,
							height = 66,
							icon = "@slot_" .. slot, -- 付ける枠のアイコン（Equip＝枠：D-256）
							label = Words.equip,
							name = "Equip",
							reason = Words.reason.equipOut,
							onClick = function()
								if busy then
									return
								end
								busy = true
								local r = Session.sendAndWait({
									type = "Equip",
									adventurerUid = adv.uid,
									equipmentUid = item.uid,
								})
								busy = false
								Guide.done("equip")
								if not (r and r.ok) then
									render()
									return
								end
								-- 品の絵が顔へ飛んで吸い込まれる（D-268 ④）
								local vis: Frame = new("Frame", {
									BackgroundColor3 = C.ch13,
									[CHILDREN] = {
										Components.corner(12),
										Components.stroke(ChestCommon.rarityColor(item.rarity), 3),
									},
								})
								Art.put(vis, Art.equip(item), { inset = 6 })
								justEquipped[item.uid] = true
								Motion.fly({
									from = pic,
									to = Motion.center(face),
									visual = vis,
									size = 88,
									endSize = 36,
									onArrive = render,
								})
							end,
						})
						equip.AnchorPoint = Vector2.new(1, 1)
						equip.Position = UDim2.new(1, -10, 1, -6)
						equip.Parent = card
						if guideEquip and canEquip and Guide.is("equip") and shown == 1 then
							Guide.mark(equip, true, 18, true)
						end
					end
				end
			end
			if animate then
				local s = new("UIScale", { Scale = 0.85, Parent = rowFrame })
				tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end

		-- 行き先の列（押せない四角い板：絵・語と数・内訳・小さな絵の並び）
		local laneCount = 0
		local function lane(
			name: string,
			picImage: string?,
			picIcon: string?,
			thumbs: number? -- 右に並べる小さな絵の数（文の幅をその手前までにする。0 か nil なら幅いっぱい）
		): (Frame, TextLabel, TextLabel, Frame, Frame)
			laneCount += 1
			local f: Frame = new("Frame", {
				Name = name,
				LayoutOrder = 10 + laneCount,
				Size = UDim2.new(1, 0, 0, LANE_H),
				BackgroundColor3 = C.ch75,
				[CHILDREN] = { Components.corner(8) },
				Parent = content,
			})
			local pic: Frame = new("Frame", {
				Name = "Pic",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 8, 0.5, 0),
				Size = UDim2.fromOffset(52, 52),
				BackgroundColor3 = C.ch16,
				[CHILDREN] = { Components.corner(10) },
				Parent = f,
			})
			if picImage then
				Art.put(pic, picImage, { inset = 4 })
			elseif picIcon then
				local ic = label(picIcon, T.title, C.bronzeHi, Tokens.font.number)
				ic.AutomaticSize = Enum.AutomaticSize.None
				ic.Size = UDim2.fromScale(1, 1)
				ic.Parent = pic
			end
			-- 見出しと内訳は、右の小さな絵の並びの手前まで（重ねない）
			local n = math.min(thumbs or 0, THUMBS)
			local stripW = if n <= 0 then 0 else n * (THUMB + 4) + (if (thumbs or 0) > THUMBS then 60 else 16)
			local head = label("", T.body, C.inkDark, Tokens.font.display)
			head.AutomaticSize = Enum.AutomaticSize.None
			head.Position = UDim2.fromOffset(72, 4)
			head.Size = UDim2.new(1, -72 - stripW, 0, 28)
			head.TextXAlignment = Enum.TextXAlignment.Left
			head.TextTruncate = Enum.TextTruncate.AtEnd
			head.Parent = f
			local sub = label("", T.caption, C.inkMid, Tokens.font.body)
			sub.AutomaticSize = Enum.AutomaticSize.None
			sub.Position = UDim2.fromOffset(72, 32)
			sub.Size = UDim2.new(1, -72 - stripW, 0, 24)
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.TextTruncate = Enum.TextTruncate.AtEnd
			sub.Parent = f
			local strip: Frame = new("Frame", {
				Name = "Strip",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(0, THUMB),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = f,
			})
			if animate then
				f.Visible = false
			end
			return f, head, sub, strip, pic
		end
		-- 列を順に出す（左の宝箱から小さな絵が飛んでくる）
		local laneIndex = 0
		local function reveal(f: Frame, strip: Frame, after: (() -> ())?)
			laneIndex += 1
			local t0 = TIME.hero + (laneIndex - 1) * TIME.lane + (if cardsRow then 0.3 else 0)
			at(t0, function()
				f.Visible = true
				if animate and not introDone then
					local s = new("UIScale", { Scale = 0.92, Parent = f })
					tween(s, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
					local k = 0
					for _, c in strip:GetChildren() do
						if c:IsA("Frame") then
							k += 1
							local sc = new("UIScale", { Scale = 0, Parent = c })
							task.delay(k * TIME.thumb, function()
								tween(sc, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
							end)
						end
					end
				end
				if after then
					after()
				end
			end)
		end
		local function more(strip: Frame, n: number, order: number)
			if n <= 0 then
				return
			end
			local m = label("+" .. HubState.formatNumber(n), T.label, C.inkMid, Tokens.font.number)
			m.LayoutOrder = order
			m.Parent = strip
		end

		-- 2. ゴールド
		local total = ResultSummary.gold(sum)
		if total > 0 then
			local f, head, sub, strip, pic = lane("Gold", Art.reward("gold"), I.gold, 0)
			head.Text = string.format(W.gold, HubState.formatNumber(total))
			head.TextColor3 = C.inkDark
			local parts = {}
			if sum.goldFound > 0 then
				table.insert(parts, string.format(W.found, HubState.formatNumber(sum.goldFound)))
			end
			if sum.goldMaterials > 0 then
				table.insert(parts, string.format(W.materials, HubState.formatNumber(sum.goldMaterials)))
			end
			if sum.goldAuto > 0 then
				table.insert(parts, string.format(W.autoSoldGold, HubState.formatNumber(sum.goldAuto)))
			end
			if sum.goldSell > 0 then
				table.insert(parts, string.format(W.soldNow, HubState.formatNumber(sum.goldSell)))
			end
			sub.Text = table.concat(parts, "  ·  ")
			reveal(f, strip, function()
				if animate and not introDone then
					Motion.countUp(head, 0, total, {
						float = false,
						format = function(n: number): string
							return string.format(W.gold, HubState.formatNumber(n))
						end,
					})
					-- 金貨が右上の所持金へ飛ぶ
					local band0 = frame:FindFirstChild("GoldBand")
					if band0 and band0:IsA("GuiObject") then
						local vis: ImageLabel = new("ImageLabel", {
							Image = Art.reward("gold") or "",
							BackgroundTransparency = 1,
							ScaleType = Enum.ScaleType.Fit,
						})
						Motion.fly({ from = pic, to = band0, visual = vis, size = 52, endSize = 30, arc = 80 })
					end
				end
			end)
		end

		-- 3. 自動売却
		if #sum.sold > 0 then
			local f, head, sub, strip = lane("AutoSold", nil, I.recycle, #sum.sold)
			head.Text = string.format(if #sum.sold == 1 then W.oneSold else W.sold, #sum.sold)
			sub.Text = if sum.goldAuto > 0
				then string.format(W.soldFor, HubState.formatNumber(sum.goldAuto))
				else W.soldNote
			local soldThumbs: { Frame } = {}
			for k, e in sum.sold do
				if k > THUMBS then
					break
				end
				local th = thumb(Art.equip(e), e.rarity, true)
				th.LayoutOrder = k
				th.Parent = strip
				table.insert(soldThumbs, th)
			end
			more(strip, #sum.sold - THUMBS, THUMBS + 1)
			reveal(f, strip, function()
				if animate and not introDone then
					-- 売った品の絵の1つずつに押す（並べる枠 strip に入れると、並びの1つとして横にずれる）
					for k, th in soldThumbs do
						task.delay(0.3 + (k - 1) * 0.12, function()
							if th.Parent then
								Motion.stamp(th, W.soldStamp, C.warn, THUMB + 12)
							end
						end)
					end
				end
			end)
		end

		-- 4. 倉庫（強くなる品に ▲、Sell で売られる品にコイン）
		local kept = {}
		for _, uid in batch.itemUids do
			if view.equipment[uid] then
				table.insert(kept, uid)
			end
		end
		if #kept > 0 or batch.stoppedBy == "WAREHOUSE_FULL" then
			local f, head, sub, strip, pic = lane("Warehouse", nil, I.warehouse, #kept)
			head.Text = string.format(W.toWarehouse, #kept)
			local used, cap = ChestCommon.warehouse(view)
			if batch.stoppedBy == "WAREHOUSE_FULL" then
				sub.Text = W.warehouseFull
				sub.TextColor3 = C.warn
				Components.stroke(C.warn, 2).Parent = f
			else
				sub.Text = string.format(W.warehouseUse, used, cap)
			end
			-- 強くなる品を先に、Sell で売られる品を後に
			table.sort(kept, function(a, b)
				local ua, ub = upgradeOf[a] == true, upgradeOf[b] == true
				if ua ~= ub then
					return ua
				end
				local sa, sb = selling[a] == true, selling[b] == true
				if sa ~= sb then
					return not sa
				end
				return a < b
			end)
			for k, uid in kept do
				if k > THUMBS then
					break
				end
				local item = view.equipment[uid]
				local th = thumb(Art.equip(item), item.rarity, false)
				th.LayoutOrder = k
				th.Parent = strip
				if upgradeOf[uid] then
					badge(th, Components.icon.up, C.okGreen, C.inkDark)
				elseif selling[uid] then
					badge(th, Components.icon.coin, C.ch16, C.coinGold)
				end
			end
			more(strip, #kept - THUMBS, THUMBS + 1)
			reveal(f, strip, function()
				if animate and not introDone then
					Motion.bump(pic, 0.2)
				end
			end)
		end

		-- 5. 道具（残した指南書など）
		local ids = {}
		for id, n in sum.kept do
			if n > 0 then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		if #ids > 0 then
			local f, head, sub, strip = lane("Items", nil, I.ticket, #ids)
			local n = 0
			for _, id in ids do
				n += sum.kept[id]
			end
			head.Text = string.format(W.items, n)
			local names = {}
			for _, id in ids do
				local it = master.items[id]
				table.insert(names, (if it then (it.nameEn or it.name) else id) .. " ×" .. sum.kept[id])
			end
			sub.Text = table.concat(names, "  ·  ")
			for k, id in ids do
				if k > THUMBS then
					break
				end
				local th = thumb(Art.item(id), nil, false)
				th.LayoutOrder = k
				th.Parent = strip
			end
			reveal(f, strip)
		end

		-------------------------------------------------------------------
		-- 右下：Sell（茶）と続けて開ける（金）。続けて開けられなければ Open は出さない（D-339 ⑤）
		local actions = Screen.actionRow(body)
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
					local r = Session.sendAndWait({ type = "BulkSell", equipmentUids = preview.equipmentUids })
					busy = false
					if r and r.ok then
						sum.goldSell += preview.gold
					end
					render()
				end,
			})
			sell.LayoutOrder = 1
			sell.Parent = actions
		end
		local piles: { string }
		local openLabel: string? = nil
		local icon: string
		if batch.all then
			piles = ChestCommon.allPiles(view)
			icon = I.all
			openLabel = Words.openAll
		else
			local key = batch.piles[1]
			local left = ChestCommon.pileCount(view, key)
			piles = if left > 0 then { key } else {}
			icon = ChestCommon.pileInfo(key).icon
			openLabel = Words.open .. (if left > 0 then " ×" .. math.min(left, master.K.chestBatchOpen) else "")
		end
		local canOpen = #piles > 0 and not ChestCommon.warehouseBlocked(view)
		if canOpen then
			local again = Components.button({
				kind = "gold",
				width = 320,
				icon = icon,
				label = openLabel,
				name = "Again",
				glyph = "A",
				onClick = function()
					if busy then
						return
					end
					busy = true
					local nextBatch = ChestCommon.open(piles, batch.all)
					busy = false
					if nextBatch then
						api.replace("ChestOpening", { batch = nextBatch })
					else
						render()
					end
				end,
			})
			again.LayoutOrder = 2
			again.Parent = actions
		end

		-- 動きが終わってから、できることがなければ閉じる
		local function afterIntro()
			introDone = true
			evaluateClose(equipable, preview.count, canOpen)
		end
		if animate then
			introDone = false
			at(TIME.hero + laneCount * TIME.lane + 0.6, afterIntro)
		else
			afterIntro()
		end
	end

	-- 触ると動きを飛ばす。自動で閉じる途中なら、すぐ閉じる
	local tapConn = UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		if not introDone then
			introDone = true
			local list = table.clone(finals)
			table.clear(finals)
			for _, f in list do
				f()
			end
		elseif countdown then
			task.defer(closeScreen)
		end
	end)

	render()
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			tapConn:Disconnect()
			unband()
		end,
	}
end

Nav.register("ChestResults", build)

return {}
