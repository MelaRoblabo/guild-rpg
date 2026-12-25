--!strict
-- S-22 Upgrades（拡張。D-071・D-209・D-218 ④・D-231 ①⑤・D-237 ①・D-325・D-326 ④）。入口はギルドの分かれ道（S-20）と、
-- Hire の満員の理由。問い＝「何を伸ばす？」
--   - 左上＝タイトル（Upgrades）。右上＝ゴールド（帯の右端：D-327）と、閉じる×（D-460。D-326 ⑤ の Back から変えた）。
--   - 左＝暗い木の一覧5行（パーティ枠・候補・在籍・倉庫・トレーニング場。トレーニング場は Training のページから移した：D-488）：
--     アイコン＋短い語＋段階の点（●●○）＋右に状態の札。状態の札：買える＝費用／踏破が要る＝鍵＋「Clear」＋ダンジョンの名前
--     （D-325 ⑤：ローマ数字にしない）／お金が足りない＝費用が警告の色。条件もお金も足りないときは両方（D-237 ①）。
--   - 右＝羊皮紙の要約：今の値と次の段の増え方（▲＋数）。
--   - 右下＝金の Upgrade（ハンマー＋費用。確認なし：D-231 ①）。
--     転生の回数が条件の段は、押せない Upgrade か鍵の札を押すと、転生のやり方の窓（RebirthHelp：D-497）を開く。
--     押せない色でも押せて、押すとボタンの上に理由の吹き出しを2秒（Clear Sunken Temple first など：D-264 ②）。

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ExpandInfo = require("../../guild/ExpandInfo")
local HallStage = require("../../guild/HallStage")
local HubState = require("../../hub/HubState")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local ICON = {
	partySlots = "@party",
	candidateSlots = "@candidates",
	rosterSize = "@roster",
	warehouseSize = "@warehouse",
	trainingLevel = "@train",
}
local SUMMARY_W = 320
local ROW_H, ROW_GAP = 66, 8 -- 一覧の行の高さと間
local LIST_PAD_V = 58 -- 一覧の面の中身の上下の余白の合計（枠 10×2＋上 24＋下 14：Components.panel）
-- 選んだ拡張 → 後ろの模型で寄る場所
local PLACE = {
	partySlots = "partySlots",
	candidateSlots = "hire",
	rosterSize = "rosterSize",
	warehouseSize = "warehouseSize",
	trainingLevel = "training",
}
local DIM = 0.55 -- 背景の絵の上の暗い膜（札を読みやすく）

local function build(params: any?, api: Nav.Api): Nav.Built
	local band = Root.bandBottom()
	local frame = Screen.scene("Expand")
	if not HallStage.isOpen() then
		Screen.backdrop(frame, "guild_hall", DIM) -- 模型がないときだけ絵を敷く
	end
	Screen.title(frame, "@expand", Words.upgrades)
	-- 閉じるのは右上の ×（D-460）
	Screen.closeTopRight(frame, function()
		api.close()
	end)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local select = (params and (params :: any).kind) or "partySlots"
	local placed: string? = nil -- 後ろの模型で寄っている拡張
	local busy = false
	local render: () -> ()
	-- 転生のやり方の窓（D-497）
	local function rebirthHelp(r: ExpandInfo.Row)
		api.open("RebirthHelp", { left = r.needLeft or 0 })
	end

	render = function()
		body:ClearAllChildren()
		if placed ~= select then
			placed = select
			HallStage.focus(PLACE[select] or "warehouseSize", true)
		end
		local view = Session.view
		if view == nil then
			return
		end
		local rows = ExpandInfo.rows(view, master, ExpandInfo.UPGRADE_KINDS)
		-- 行が全部入る高さ。右下のボタンは右の要約の下だけなので、一覧は画面の下端の余白まで伸ばせる。
		-- 行の高さは押せる大きさの最小（66）なので、入らない低い窓のときだけ縮める
		local gaps = ROW_GAP * (#rows - 1)
		local listH = math.min(ROW_H * #rows + gaps + LIST_PAD_V, Root.frame.height - 24 - (band + 98))
		local rowH = math.min(ROW_H, (listH - LIST_PAD_V - gaps) // #rows)
		local left, list = Components.panel({
			size = UDim2.new(1, -(40 + 24 + SUMMARY_W + 40), 0, listH),
			position = UDim2.fromOffset(40, band + 98),
			dark = true,
		})
		left.Name = "Expansions"
		left.Parent = body
		new("UIListLayout", { Padding = UDim.new(0, ROW_GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
		local cur = nil
		for i, r in rows do
			local sel = r.kind == select
			if sel then
				cur = r
			end
			-- 行：カードの部品（D-395）。選んだ行は一段明るい木と金の縁。並べる列（Row）は部品の中に分ける
			local outer = Components.skin("card", {
				name = "Row_" .. r.kind,
				size = UDim2.new(1, 0, 0, rowH),
				button = true,
				material = if sel then "tab" else "card",
				grain = 0.55,
			}) :: TextButton
			outer.LayoutOrder = i
			if sel then
				Components.corner(9).Parent = outer
				Components.stroke(C.selAmber, 3).Parent = outer
			end
			outer.Parent = list
			local b: Frame = new("Frame", {
				Name = "Row",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = {
					Components.padding(0, 10, 0, 12),
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = outer,
			})
			outer.Activated:Connect(function()
				select = r.kind
				render()
			end)
			local function txt(order: number, t: string, size: number, color: Color3)
				local l = Components.text({ text = t, size = size, color = color, font = Tokens.font.number })
				l.LayoutOrder = order
				l.Parent = b
			end
			txt(1, ICON[r.kind] or "?", 28, C.bronzeHi)
			txt(2, ExpandInfo.WORD[r.kind] or r.kind, 21, C.inkLight)
			local dots = string.rep("●", r.bought) .. string.rep("○", r.total - r.bought)
			txt(3, dots, 21, C.bronzeHi)
			-- 状態の札（条件もお金も足りないときは両方：D-237 ①）
			if r.step then
				if r.need then
					-- 解放の条件（D-414）：初回踏破はダンジョンの名前、累計はあと何回
					local d = if r.needClear then master.dungeons[r.needClear] else nil
					local words = if r.needClear
						then { "Clear", if d then Loc.src(d.nameEn) else r.needClear }
						elseif r.need.kind == "rebirths" then {
							"Rebirth",
							Loc.key("UI.Expand.nMore", "{1} more", { tostring(r.needLeft or 0) }),
						}
						else { "Clear", Loc.key("UI.Expand.nMore", "{1} more", { tostring(r.needLeft or 0) }) }
					local rebirths = r.need.kind == "rebirths"
					if rebirths then
						table.insert(words, "?") -- 押すとやり方が出る印
					end
					local p = WarehouseCommon.pill("@locked", words, 21)
					p.LayoutOrder = 5
					p.Parent = b
					if rebirths then
						p.Active = true
						p.InputEnded:Connect(function(input: InputObject)
							local t = input.UserInputType
							if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
								select = r.kind
								render()
								rebirthHelp(r)
							end
						end)
					end
				end
				local cost = WarehouseCommon.pill(
					Components.icon.coin,
					HubState.formatNumber(r.step.gold),
					21,
					if r.shortGold then C.warnDark else nil
				)
				cost.LayoutOrder = 6
				cost.Parent = b
				if r.shortGold then
					for _, c in cost:GetDescendants() do
						if c:IsA("TextLabel") then
							c.TextColor3 = C.warnDark
						end
					end
				end
			else
				local p = WarehouseCommon.pill("", "✓", 21, C.okGreen)
				p.LayoutOrder = 4
				p.Parent = b
			end
		end
		-- 右：要約（今の値と次の段の増え方）
		local right, sum = Components.panel({
			size = UDim2.fromOffset(SUMMARY_W, Screen.fitAboveActions(band + 98, 388)),
			position = UDim2.new(1, -40, 0, band + 98),
			anchor = Vector2.new(1, 0),
		})
		right.Name = "Summary"
		right.Parent = body
		new("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = sum,
		})
		if cur then
			-- アイコンと語を1行に、その下に何が良くなるかの説明（D-499）
			local head: Frame = new("Frame", {
				Name = "Head",
				LayoutOrder = 1,
				Size = UDim2.fromOffset(0, 40),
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
			local big = Components.text({
				text = ICON[cur.kind] or "?",
				size = 36,
				color = C.inkDark,
				font = Tokens.font.number,
			})
			big.LayoutOrder = 1
			big.Parent = head
			local w = Components.text({
				text = ExpandInfo.WORD[cur.kind] or cur.kind,
				size = 23,
				color = C.inkDark,
				font = Tokens.font.display,
			})
			w.LayoutOrder = 2
			w.Parent = head
			local desc = Components.text({
				text = ExpandInfo.DESC[cur.kind] or "",
				size = Tokens.text.caption,
				color = C.inkDark,
				font = Tokens.font.bodyStrong,
			})
			desc.Name = "Desc"
			desc.LayoutOrder = 2
			desc.AutomaticSize = Enum.AutomaticSize.Y
			desc.Size = UDim2.fromScale(1, 0)
			desc.TextWrapped = true
			desc.Parent = sum
			local function valueLine(order: number, now: number, nextV: number?, prefix: string)
				local line: Frame = new("Frame", {
					Name = "Value" .. order,
					LayoutOrder = order,
					Size = UDim2.fromOffset(0, 56),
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
				WarehouseCommon.pill(prefix, tostring(now), 25).Parent = line
				if nextV then
					local up = Components.text({
						text = "▲" .. (nextV - now),
						size = 25,
						color = C.up,
						font = Tokens.font.number,
					})
					up.Parent = line
				end
			end
			if cur.kind == "trainingLevel" then
				local fac = master.K.trainingFacility
				local nowF = fac[cur.current]
				local nextF = if cur.step then fac[cur.step.value] else nil
				valueLine(3, nowF.levelCap, if nextF then nextF.levelCap else nil, "Lv")
				valueLine(4, nowF.expPerSession, if nextF then nextF.expPerSession else nil, "XP")
			else
				valueLine(3, cur.current, if cur.step then cur.step.value else nil, "")
			end
		end
		-- 右下：買う（ハンマー＋費用）
		local actions = Screen.actionRow(body)
		local needRebirth = cur ~= nil and cur.need ~= nil and cur.need.kind == "rebirths"
		local buy = Components.button({
			kind = if cur and cur.canBuy then "gold" else "disabled",
			width = 320,
			icon = "@expand",
			label = Words.upgrade,
			cost = if cur and cur.step then HubState.formatNumber(cur.step.gold) else nil,
			name = "Buy",
			glyph = "A",
			-- 灰色でも押せて、何をすれば押せるかを1行・2秒（踏破・お金：D-264 ②）
			reason = if cur and not cur.canBuy and not needRebirth then ExpandInfo.blockReason(cur, master) else nil,
			blocked = if cur and not cur.canBuy
				then { reason = Track.reasonOf(ExpandInfo.blockReason(cur, master)), target = "expansion" }
				else nil, -- 計測（D-390）
			onClick = function()
				if busy or not (cur and cur.canBuy) then
					return
				end
				busy = true
				local r = Session.sendAndWait({ type = "BuyExpansion", expansionId = cur.id })
				busy = false
				if r and r.ok then
					Sfx.play("gold_spend") -- D-393
					Sfx.play("expand_buy")
				end
				render()
			end,
		})
		buy.LayoutOrder = 2
		local buyFace = buy:FindFirstChild("Face") :: TextButton?
		if buyFace and needRebirth then
			-- 転生が要る段：理由の1行ではやり方が分からなかったので、窓で説明する（D-497）。押せない色のボタンには onClick がつながらない
			buyFace.Active = true
			buyFace.Activated:Connect(function()
				if cur then
					Track.blocked(Track.reasonOf(ExpandInfo.blockReason(cur, master)), "expansion")
					rebirthHelp(cur)
				end
			end)
		end
		buy.Parent = actions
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
		end,
	}
end

Nav.register("Expand", build)

return {}
