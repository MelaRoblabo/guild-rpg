--!strict
-- S-43c 比較・引き直し（D-224・D-226 ②・D-322 ⑤）。雇用の S-21d と同じ形（5行＋Total）。
--   - 今回の値に、前回の位置の縦線。右の列は加算分だけ（「+12」：D-322 ⑤）。前回との差（▲▼）と前回の表は出さない。
--   - 右下：Choose（水色）と Reroll（金）を同じ大きさで並べる。Reroll は無料の残り → スロットチケット → 0 なら「+」。
--   - Cancel（面の下の中央）：今回を捨てて前回に戻す（D-086）。戻したあとの引き直しは止める（雇用と同じ。HireRevert の Q）。
--   - 無料の引き直しを使い切ったら、Choose の左（肖像の下）にコミュニティ参加の入口（1行＋茶の Join と、お礼のチケットの数。脈打つ）。
--     参加したらお礼のチケットが入り、そのまま引き直しに使える（D-462。転生ごとに1回と数え、上限の回数まで）。

local Components = require("../../ui/Components")
local Nav = require("../../ui/Nav")
local RebirthCommon = require("./RebirthCommon")
local Screen = require("../Screen")
local Session = require("../../Session")
local Offer = require("../../shop/Offer")
local Loc = require("../../ui/Loc")
local Art = require("../../ui/Art")
local CommunityJoin = require("../../engage/CommunityJoin")
local Motion = require("../../ui/Motion")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local I = Components.icon

local function build(params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local r = view and view.rebirthSession
	local frame = Screen.scene("RebirthCompare")
	if not r then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local adv = view.adventurers[r.adventurerUid]
	local showingPrevious = params ~= nil and (params :: any).previous == true and r.previousBonus ~= nil
	local bonus = if showingPrevious then r.previousBonus else r.currentBonus
	local prev = if showingPrevious then nil else r.previousBonus
	RebirthCommon.portrait(
		frame,
		{ kind = if adv.uniqueId then "unique" else "general", appearanceId = RebirthCommon.face(r, adv) }
	)
	local panel = RebirthCommon.statPanel(frame, adv, r, bonus, prev, adv.rebirthCount + 1)
	-- 右上の × は出さない（転生は完了まで抜けられない：D-323）

	if prev then
		local cancel = Components.button({
			kind = "brown",
			width = 220,
			height = 66,
			icon = I.undo,
			label = "Cancel",
			name = "Cancel",
			glyph = "Y",
			onClick = function()
				api.replace("RebirthCompare", { previous = true })
			end,
		})
		cancel.AnchorPoint = Vector2.new(0.5, 1)
		cancel.Position = UDim2.fromScale(0.5, 1)
		cancel.Parent = panel.footer
	end

	local actions = Screen.actionRow(frame)
	local busy = false
	local choose = Components.button({
		kind = "blue",
		width = 300,
		icon = I.check,
		label = "Choose",
		name = "Choose",
		glyph = "A",
		onClick = function()
			if busy then
				return
			end
			busy = true
			local res = Session.sendAndWait({
				type = "RebirthChoose",
				which = if showingPrevious then "previous" else "current",
			})
			busy = false
			if res and res.ok then
				local ev = (res.events or {})[1] or {}
				-- 3拍目の棒に使う尺度（確定するとセッションは消える）
				api.replace("RebirthDone", {
					uid = adv.uid,
					gift = ev.giftAdded,
					scale = { inherited = r.inherited, bonusMax = r.bonusMax, bonus = bonus },
				})
			end
		end,
	})
	choose.LayoutOrder = 1
	choose.Parent = actions

	local tickets = (view.items and view.items.itm_slot_ticket) or 0
	local kind: Components.ButtonKind = "gold"
	local costText: string? = nil
	local costIcon = "" -- 費用の札のアイコン（チケットのときだけ）
	if showingPrevious then
		kind = "disabled"
	elseif r.freeRerollsLeft > 0 then
		costText = Loc.key("UI.Common.freeRerolls", "Free ×{1}", { tostring(r.freeRerollsLeft) })
	elseif tickets > 0 then
		costText, costIcon = tostring(tickets), I.ticket
	else
		-- チケットが0：値段を添え、押すと Robux の購入画面（D-458 ③⑥）
		costText, costIcon = Offer.cost("itm_slot_ticket") or I.plus, I.ticket
		Offer.window("itm_slot_ticket", "rebirth_bonus")
	end
	local reroll = Components.button({
		kind = kind,
		width = 300,
		icon = I.reroll,
		label = "Reroll",
		cost = costText,
		costIcon = costIcon,
		name = "Reroll",
		glyph = "X",
		onClick = function()
			if busy then
				return
			end
			if r.freeRerollsLeft <= 0 and tickets <= 0 then
				-- チケットを買う（Roblox の購入画面を重ね、閉じるとこの画面に戻る：D-226 ④）
				Offer.buy("itm_slot_ticket", "rebirth_bonus", actions)
				return
			end
			busy = true
			local res = Session.sendAndWait({ type = "RebirthReroll" })
			busy = false
			if res and res.ok then
				api.replace("RebirthCharge")
			end
		end,
	})
	reroll.LayoutOrder = 2
	reroll.Parent = actions

	-- コミュニティ参加の入口（D-462）：無料の引き直しを使い切ったときだけ
	local engage = view.engage
	if not showingPrevious and r.freeRerollsLeft <= 0 and type(engage) == "table" and engage.communityOffer then
		-- 返事を待たない（ここで待つと、この画面が置かれるのが遅れ、その間に下の冒険者の詳細が見えてしまう）
		task.spawn(Session.send, { type = "MarkCommunity" })
		local reward = master.engage.communityReward
		local n = 0
		for _, c in reward do
			n += c
		end
		-- 置き場所：右下の Choose・Reroll と同じ段の左（肖像の下）。左に1行（2行まで）、右に Join
		local box = Instance.new("Frame")
		box.Name = "Community"
		box.AnchorPoint = Vector2.new(0, 1)
		box.Position = UDim2.new(0, 40, 1, -24)
		box.Size = UDim2.fromOffset(0, 85)
		box.AutomaticSize = Enum.AutomaticSize.X
		box.BackgroundTransparency = 1
		box.ZIndex = 20
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.Padding = UDim.new(0, 14)
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = box
		local line = Components.text({
			text = Words.engage.communityLine,
			size = Tokens.text.caption,
			color = Tokens.color.inkWhite,
			font = Tokens.font.bodyStrong,
			autoSize = false,
		})
		line.LayoutOrder = 1
		line.TextWrapped = true
		line.Size = UDim2.fromOffset(250, 60)
		line.TextXAlignment = Enum.TextXAlignment.Right
		local stroke = Instance.new("UIStroke")
		stroke.Color = Tokens.color.textStroke
		stroke.Thickness = 2
		stroke.Parent = line
		line.Parent = box
		local join: GuiObject
		join = Components.button({
			kind = "brown",
			width = 270,
			height = 66,
			icon = "@guild",
			label = Words.engage.join,
			cost = "+" .. tostring(n),
			costIcon = Art.item("itm_slot_ticket") or I.ticket,
			name = "Join",
			onClick = function()
				if busy then
					return
				end
				busy = true
				local got = CommunityJoin.run(join)
				busy = false
				if got then
					api.replace("RebirthCompare", params) -- チケットが入った：Reroll の札と入口を描き直す
				end
			end,
		})
		join.LayoutOrder = 2
		join.Parent = box
		Motion.pulse(join)
		box.Parent = frame
	end
	return { frame = frame, scrim = 1, locked = true, refreshOnPurchase = true }
end

Nav.register("RebirthCompare", build)

return {}
