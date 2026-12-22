--!strict
-- S-60 ショップ（D-458・D-459、10章）。メイン画面の入口（袋の絵のボタン）とゴールドの帯から開く。
--   D-459：ショップは買いたくなるよう、ほかの画面より楽しい見た目にする。
--     - 品はアイコンでなく絵（Images.items・Images.shop）。背景は旅の商人の屋台の絵（Images.scenes.shop）。
--     - 色はほかの画面で使っていない紅紫（Tokens.color.shop*）と金。初回限定は光の筋が回り、光が横切る。絵はふわふわ浮く。
--     - 値段のボタンをカードに付けて、選ぶ → 買うの2回を1回にする（D-218 止まる回数を減らす）。
--   - 品は D-458 の表（src/data/Products.luau）。初回限定はまだ買っていないものだけ上の段に並べ、通常の値段を消し線で添える。
--   - 抽選に使う品（手鏡・チケット）は Odds で確率の表を出す（D-458 ⑤）。PolicyService で買えない人には並べない。
--   - ゲームパスは右の列。持っていれば Owned、VIP は今日の分を受け取れるとき Claim。
--   - 絵を触ると、何に使うかの1行の吹き出し。買う確認は Roblox の購入画面がする。

local TweenService = game:GetService("TweenService")

local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Loc = require("../../ui/Loc")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Odds = require("@game/ReplicatedStorage/Core/Odds")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Store = require("../../shop/Store")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local LEFT = 40
local RIGHT = 40
local PASS_W = 290
local GAP = 16
local ROW_H = 250
local LOOK_WORD = { bea = "★", nor = "●", ugl = "◆", dem = "♣" } -- 美形・普通・ブサイク・亜人（倉庫・転生と同じ記号）

local function robux(n: number): string
	return "R$ " .. tostring(n)
end

local function pct(x: number): string
	if x >= 0.1 then
		return string.format("%d%%", math.floor(x * 100 + 0.5))
	end
	return string.format("%.1f%%", x * 100)
end

-- 品の絵
local function artOf(e: any): string?
	if e.kind == "pass" then
		return Art.shop(e.id)
	end
	return Art.item(e.itemId)
end

-- 絵を触ったときの1行（何に使うか）
local function lineOf(e: any): string
	if e.kind == "pass" then
		return Loc.src(if e.id == "pass_vip" then Words.shop.vipLine else Words.shop.speedLine)
	end
	local item = master.items[e.itemId]
	return if item then item.descEn else ""
end

-- 地の色（上・下）。初回限定は紅紫、通常の品は深い葡萄色、速度は夜空の青、VIP は金茶（D-459）
local function faceColors(e: any): (Color3, Color3)
	if e.firstTime then
		return C.shopRuby, C.shopRubyLow
	elseif e.id == "pass_vip" then
		return C.shopRoyal, C.shopRoyalLow
	elseif e.id == "pass_speed2x" then
		return C.shopSky, C.shopSkyLow
	end
	return C.shopPlum, C.shopPlumLow
end

-- ふわふわ浮く（動きを減らす設定なら動かさない）
local function float(g: GuiObject, delay: number)
	if Motion.reduced() then
		return
	end
	local base = g.Position
	task.delay(delay, function()
		if g.Parent == nil then
			return
		end
		TweenService:Create(
			g,
			TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Position = base - UDim2.fromOffset(0, 7) }
		):Play()
	end)
end

-- 光の筋をゆっくり回す（初回限定・VIP）
local function rays(parent: GuiObject, size: number, color: Color3)
	local img = Art.fx("rays")
	if img == nil then
		return
	end
	local r: ImageLabel = new("ImageLabel", {
		Name = "Rays",
		Image = img,
		ImageColor3 = color,
		ImageTransparency = 0.35,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(size, size),
		ZIndex = parent.ZIndex + 1,
		Parent = parent,
	})
	if not Motion.reduced() then
		TweenService
			:Create(r, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
			:Play()
	end
end

-- 光がカードを横切る（初回限定）。3秒ごと
local function shine(card: Frame)
	if Motion.reduced() then
		return
	end
	local clip: Frame = new("Frame", {
		Name = "Shine",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = card.ZIndex + 6,
		[CHILDREN] = { Components.corner(14) },
		Parent = card,
	})
	local bar: Frame = new("Frame", {
		Size = UDim2.new(0, 60, 1.6, 0),
		Position = UDim2.fromScale(-0.3, -0.3),
		Rotation = 20,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		ZIndex = clip.ZIndex,
		[CHILDREN] = {
			new("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		},
		Parent = clip,
	})
	task.spawn(function()
		while bar.Parent and clip.Parent do
			bar.Position = UDim2.fromScale(-0.3, -0.3)
			TweenService
				:Create(bar, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(1.2, -0.3) })
				:Play()
			task.wait(3)
		end
	end)
end

-- 札（リボン）：カードの左上
local function ribbon(parent: GuiObject, text: string, color: Color3)
	local r = Components.text({ text = text, size = 21, color = C.inkWhite, font = Tokens.font.display, stroke = true })
	r.AutomaticSize = Enum.AutomaticSize.X
	r.Size = UDim2.fromOffset(0, 32)
	r.BackgroundColor3 = color
	r.BackgroundTransparency = 0
	r.Position = UDim2.fromOffset(-6, 10)
	r.ZIndex = parent.ZIndex + 5
	Components.corner(8).Parent = r
	Components.padding(0, 12, 0, 12).Parent = r
	Components.stroke(C.shopGold, 2).Parent = r
	r.Parent = parent
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local band = Root.bandBottom()
	local frame = Screen.scene("Shop")
	Screen.backdrop(frame, "shop", 0.3)
	Screen.title(frame, "@shop", Words.shop.title)
	Screen.closeTopRight(frame, api.close)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = frame,
	})
	local oddsFor: any = nil
	local render: () -> ()

	-- 品のカード1枚
	local function card(e: any, size: Vector2, order: number, delay: number): Frame
		local top, low = faceColors(e)
		local c: Frame = new("Frame", {
			Name = "Item_" .. e.id,
			Size = UDim2.fromOffset(size.X, size.Y),
			BackgroundColor3 = Color3.new(1, 1, 1),
			LayoutOrder = order,
			ZIndex = 3,
			[CHILDREN] = {
				Components.corner(14),
				new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, low) }),
				Components.stroke(if e.firstTime or e.id == "pass_vip" then C.shopGold else C.shopRim, 3),
			},
		})
		if e.firstTime or e.id == "pass_vip" then
			rays(c, size.X * 0.95, if e.firstTime then C.shopGold else C.shopGoldLight)
		end
		-- 絵（触ると何に使うかの1行）
		-- VIP は下に毎日の品の段があるので、絵を小さくする
		local isVip = e.effects ~= nil and e.effects.vipDaily == true
		local artSize = if isVip then size.Y - 170 else math.min(size.X * 0.56, size.Y - 112)
		local holder: TextButton = new("TextButton", {
			Name = "Art",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- 抽選の品は右上に Odds があるので、絵を少し左へ
			Position = UDim2.new(0.5, if e.random then -28 else 0, 0, 14 + artSize / 2),
			Size = UDim2.fromOffset(artSize, artSize),
			ZIndex = c.ZIndex + 3,
			Parent = c,
		})
		Art.put(holder, artOf(e), { zIndex = holder.ZIndex })
		holder.Activated:Connect(function()
			local t = lineOf(e)
			if t ~= "" then
				Motion.reason(holder, t)
			end
		end)
		float(holder, delay)
		-- 数（×100）か、パスの名前
		local label = if e.count
			then "×" .. e.count
			else Loc.src(if e.id == "pass_vip" then Words.shop.vip else Words.shop.speed2x)
		local q = Components.text({
			text = label,
			size = if e.count then 34 else 28,
			color = C.inkWhite,
			font = Tokens.font.number,
			stroke = true,
		})
		q.AnchorPoint = Vector2.new(0.5, 0)
		q.Position = UDim2.new(0.5, 0, 0, 14 + artSize - 18)
		q.ZIndex = c.ZIndex + 4
		q.Parent = c
		if e.firstTime then
			ribbon(c, Loc.src(Words.shop.starter), C.shopRuby)
			shine(c)
		end
		-- 抽選の品の確率（D-458 ⑤）
		if e.random then
			local o = Components.button({
				kind = "brown",
				width = 64,
				height = 34,
				label = Words.odds,
				name = "Odds",
				onClick = function()
					oddsFor = e
					render()
				end,
			})
			o.AnchorPoint = Vector2.new(1, 0)
			o.Position = UDim2.new(1, -6, 0, 6)
			Components.zAll(o, c.ZIndex + 6)
			o.Parent = c
		end
		-- 下：値段のボタン（初回限定は通常の値段の消し線をその上に）
		local bw = size.X - 24
		local btn
		if e.vipReady then
			btn = Components.button({
				kind = "gold",
				width = bw,
				height = 56,
				label = Words.claim,
				name = "ClaimVip",
				onClick = function()
					local r = Session.sendAndWait({ type = "ClaimVip" })
					if r and r.ok then
						render()
					end
				end,
			})
		elseif e.owned then
			btn = Components.button({
				kind = "disabled",
				width = bw,
				height = 56,
				icon = Components.icon.check,
				label = Words.shop.owned,
				name = "Owned",
				reason = Words.reason.passOwned,
			})
		else
			btn = Components.button({
				kind = if e.ready then "gold" else "disabled",
				width = bw,
				height = 56,
				label = robux(e.price),
				name = "Buy",
				reason = if e.ready then nil else Words.reason.robuxSoon,
				onClick = function()
					Store.prompt(e, "shop")
				end,
			})
		end
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -10)
		Components.zAll(btn, c.ZIndex + 6)
		btn.Parent = c
		if e.regularPrice and not e.owned then
			local was = Components.text({
				text = "<s>" .. robux(e.regularPrice) .. "</s>",
				size = 22,
				color = C.inkWhite,
				font = Tokens.font.number,
				stroke = true,
			})
			was.RichText = true
			was.TextTransparency = 0.2
			was.AnchorPoint = Vector2.new(1, 1)
			was.Position = UDim2.new(1, -14, 1, -76)
			was.ZIndex = c.ZIndex + 6
			was.Parent = c
		end
		-- VIP：毎日の品を絵と数で
		if e.effects and e.effects.vipDaily then
			local ids = {}
			for id in master.shop.vipDaily do
				table.insert(ids, id)
			end
			table.sort(ids)
			local row: Frame = new("Frame", {
				Name = "Daily",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -76),
				Size = UDim2.new(1, -16, 0, 40),
				BackgroundTransparency = 1,
				ZIndex = c.ZIndex + 5,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = c,
			})
			for i, id in ids do
				local cell: Frame = new("Frame", {
					Name = id,
					Size = UDim2.fromOffset(64, 40),
					BackgroundTransparency = 1,
					LayoutOrder = i,
					ZIndex = row.ZIndex,
					Parent = row,
				})
				local pic: Frame = new("Frame", {
					Size = UDim2.fromOffset(36, 36),
					BackgroundTransparency = 1,
					ZIndex = row.ZIndex,
					Parent = cell,
				})
				Art.put(pic, Art.item(id), { zIndex = row.ZIndex + 1 })
				local n = Components.text({
					text = "×" .. master.shop.vipDaily[id],
					size = 21,
					color = C.inkWhite,
					font = Tokens.font.number,
					stroke = true,
				})
				n.Position = UDim2.fromOffset(30, 8)
				n.ZIndex = row.ZIndex + 2
				n.Parent = cell
			end
			local d = Components.text({
				text = Loc.src(Words.shop.daily),
				size = 21,
				color = C.shopGoldLight,
				font = Tokens.font.display,
				stroke = true,
			})
			d.AnchorPoint = Vector2.new(0.5, 1)
			d.Position = UDim2.new(0.5, 0, 1, -114)
			d.ZIndex = c.ZIndex + 5
			d.Parent = c
		end
		return c
	end

	-- 確率の表（D-458 ⑤・D-231 ②：% は有料アイテムの確率の表だけ）
	local function oddsPanel(e: any)
		local scrim: TextButton = new("TextButton", {
			Name = "OddsScrim",
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.scrim,
			BackgroundTransparency = 0.35,
			ZIndex = 40,
			Parent = body,
		})
		scrim.Activated:Connect(function()
			oddsFor = nil
			render()
		end)
		local panel, content = Components.panel({
			size = UDim2.fromOffset(580, 480),
			position = UDim2.fromScale(0.5, 0.58),
			anchor = Vector2.new(0.5, 0.5),
		})
		panel.Name = "Odds"
		Components.zAll(panel, 41)
		panel.Parent = scrim
		new("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 1),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = content,
		})
		local order = 0
		-- 見出し
		local function heading(text: string)
			order += 1
			local t = Components.text({ text = text, size = 25, color = C.inkDark, font = Tokens.font.display })
			t.LayoutOrder = order
			t.ZIndex = 45
			t.Parent = content
		end
		-- 列をそろえた1行（数字と記号だけ。自動翻訳にかからないよう語を混ぜない）
		local function row(cells: { string }, widths: { number })
			order += 1
			local r: Frame = new("Frame", {
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				LayoutOrder = order,
				ZIndex = 45,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = content,
			})
			for k, text in cells do
				local t = Components.text({ text = text, size = 22, color = C.inkDark, font = Tokens.font.number })
				t.AutomaticSize = Enum.AutomaticSize.None
				t.Size = UDim2.fromOffset(widths[k] or 100, 26)
				t.TextXAlignment = if k == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
				t.LayoutOrder = k
				t.ZIndex = 46
				t.Parent = r
			end
		end
		if e.itemId == "itm_potion_appearance_change" then
			heading(Loc.src(Words.shop.oddsMirror))
			for _, w in Odds.mirror(master.K) do
				row({ LOOK_WORD[w.id] or w.id, pct(w.chance) }, { 80, 120 })
			end
		else
			local h = Odds.hire(master.K)
			heading(Loc.src(Words.shop.oddsHire))
			for _, s in h.stats do
				row(
					{ string.upper(s.id), string.format("%d - %d", s.min, s.max), "= " .. pct(s.each) },
					{ 80, 140, 120 }
				)
			end
			row({ "Total " .. master.K.hireTotalGreat .. "+", pct(h.great) }, { 220, 120 })
			row({ "Total " .. master.K.hireTotalAmazing .. "+", pct(h.amazing) }, { 220, 120 })
			heading(Loc.src(Words.shop.oddsRebirth))
			local head = { "" }
			for _, n in Odds.COUNTS do
				table.insert(head, "#" .. n)
			end
			row(head, { 100, 110, 110, 110 })
			for _, r in Odds.rebirth(master.K) do
				local cells = { string.format("%d%%+", math.floor(r.ratio * 100)) }
				for _, x in r.chances do
					table.insert(cells, pct(x))
				end
				row(cells, { 100, 110, 110, 110 })
			end
		end
	end

	render = function()
		body:ClearAllChildren()
		local entries = Store.entries()
		local starters, packs, passes = {}, {}, {}
		for _, e in entries do
			if e.firstTime then
				table.insert(starters, e)
			elseif e.kind == "product" then
				table.insert(packs, e)
			else
				table.insert(passes, e)
			end
		end
		local canvasW = Root.canvas.AbsoluteSize.X / math.max(Root.frame.scale, 0.01)
		local leftW = canvasW - LEFT - RIGHT - PASS_W - GAP
		local y0 = band + 96
		local rows = {}
		if #starters > 0 then
			table.insert(rows, starters)
		end
		table.insert(rows, packs)
		local delay = 0
		for ri, row in rows do
			local holder: Frame = new("Frame", {
				Name = if row == starters then "Starters" else "Packs",
				Position = UDim2.fromOffset(LEFT, y0 + (ri - 1) * (ROW_H + GAP)),
				Size = UDim2.fromOffset(leftW, ROW_H),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						Padding = UDim.new(0, GAP),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = body,
			})
			local n = math.max(#row, 3)
			local w = math.floor((leftW - GAP * (n - 1)) / n)
			for i, e in row do
				card(e, Vector2.new(w, ROW_H), i, delay).Parent = holder
				delay += 0.25
			end
		end
		local passCol: Frame = new("Frame", {
			Name = "Passes",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -RIGHT, 0, y0),
			Size = UDim2.fromOffset(PASS_W, ROW_H * 2 + GAP),
			BackgroundTransparency = 1,
			ZIndex = 3,
			[CHILDREN] = {
				new("UIListLayout", {
					Padding = UDim.new(0, GAP),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = body,
		})
		for i, e in passes do
			card(e, Vector2.new(PASS_W, ROW_H), i, delay).Parent = passCol
			delay += 0.25
		end
		if oddsFor then
			oddsPanel(oddsFor)
		end
	end

	-- 届いた購入・受け取り・パスで並びと値段が変わる
	local conn = Session.changed:connect(function()
		if frame.Parent then
			render()
		end
	end)
	frame.Destroying:Connect(function()
		conn.disconnect()
	end)

	render()
	Track.storeViewed("shop", "page") -- 計測
	return { frame = frame, scrim = 1 }
end

Nav.register("Shop", build)

return {}
