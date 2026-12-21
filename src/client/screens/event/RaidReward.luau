--!strict
-- レイドを討伐したときのウィンドウ（D-356）。オンライン中に討伐すると、ホームで自動で開く（hub/RaidWatch）。
--   - 題 Raid Boss・レイドの絵に「Clear!」のハンコ・受け取れる宝箱（閉じた絵と ×N）・金の Claim。
--   - Claim：宝箱を受け取り（ClaimRaidReward）、そのまま開封の画面（ChestOpening）で開けて受け取る。
--   - 受け取らずに閉じた（× や Esc）ら受け取り箱へ（DismissRaidReward）。Post ボタンが出る。
--   - 開いている間に後からパーティが着いて宝箱が増えたら、×N を数え上げる。
--   - ゲームを離れている間に討伐した分は、はじめから受け取り箱へ入る（core の Raid.arrive）。

local ChestCommon = require("../chest/ChestCommon")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.raidEnd

local PANEL_W = 560
local PANEL_H = 330
local ART_H = 170
local PIC = 56
local PILE = "special:raid"
local CLOSED_CHEST = 1 -- 閉じた宝箱の絵

local function pendingCount(): number
	local v = Session.view
	local p = v and v.raidPending
	if p and p.chests then -- 届いたときに決めた箱の数（D-479）
		local n = 0
		for _, c in p.chests do
			n += c.count
		end
		return n
	end
	return if p then p.count or 0 else 0
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	local frame: Frame = new("Frame", {
		Name = "RaidReward",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, PANEL_H),
		position = UDim2.new(0.5, 0, 0.5, Root.bandBottom() / 2),
		anchor = Vector2.new(0.5, 0.5),
		title = { "@raid", W.title },
		dark = true,
	})
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel

	-- レイドの絵と討伐のハンコ
	local art: ImageLabel = new("ImageLabel", {
		Name = "Art",
		Image = Art.eventBackground("raid") or "",
		BackgroundColor3 = C.ch13,
		Size = UDim2.new(1, 0, 0, ART_H),
		ScaleType = Enum.ScaleType.Crop,
		ClipsDescendants = false,
		[CHILDREN] = { Components.corner(8) },
		Parent = content,
	})
	-- 倒した段位（D-412）
	local pending = Session.view and Session.view.raidPending
	if pending and pending.rank then
		local tag = Components.text({
			text = Loc.fmt(Words.raidRank, pending.rank),
			size = Tokens.text.body,
			color = C.inkLight,
			font = Tokens.font.number,
		})
		tag.Name = "Rank"
		tag.Position = UDim2.fromOffset(12, 8)
		tag.ZIndex = 3
		tag.Parent = art
	end
	task.delay(0.15, function()
		if art.Parent then
			local s = Motion.stamp(art, W.defeated, C.notice, 150)
			s.Position = UDim2.new(1, -96, 0.5, 0)
		end
	end)

	-- 受け取れる宝箱
	local shown = pendingCount()
	local pill: Frame = new("Frame", {
		Name = "Chests",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(0, PIC + 10),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner((PIC + 10) / 2) },
		Parent = content,
	})
	-- 外の枠に丸札の下地（D-395）、中の列に絵と数を並べる（並べる枠には下地を敷けないため）
	local pillRow: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, PIC + 10),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 2,
		[CHILDREN] = {
			Components.padding(0, 20, 0, 8),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = pill,
	})
	Components.backdrop(pill, "pill", { material = "tag" })
	new("ImageLabel", {
		Name = "Pic",
		LayoutOrder = 1,
		Image = Art.chest(CLOSED_CHEST, false) or "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PIC, PIC),
		ScaleType = Enum.ScaleType.Fit,
		Parent = pillRow,
	})
	local count = Components.text({
		text = "×" .. HubState.formatNumber(shown),
		size = T.title,
		color = C.numHi,
		font = Tokens.font.number,
	})
	count.LayoutOrder = 2
	count.Parent = pillRow

	local claimed = false
	local busy = false
	local function claim()
		if busy then
			return
		end
		busy = true
		local n = pendingCount()
		local r = Session.sendAndWait({ type = "ClaimRaidReward" })
		if not (r and r.ok) then
			busy = false
			api.close()
			return
		end
		claimed = true
		-- 受け取った宝箱だけを、そのまま開封の画面で開ける（帰還の宝箱と同じ流れ：D-351）
		local first = Guide.is("chests") or Guide.is("openAll")
		Guide.done("openAll")
		local okOpen, batch = pcall(ChestCommon.open, { PILE }, false, { [PILE] = math.max(n, 1) })
		if okOpen and batch then
			batch.first = first
			batch.title = W.title
			api.replace("ChestOpening", { batch = batch })
		else
			if not okOpen then
				warn("[RaidReward] レイドの宝箱を開けられない: " .. tostring(batch))
			end
			api.close()
		end
	end
	local btn = Components.button({
		kind = "gold",
		width = 240,
		icon = "✓",
		label = W.claim,
		name = "Claim",
		glyph = "A",
		onClick = claim,
	})
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = UDim2.fromScale(1, 1)
	btn.Parent = content

	-- 後から着いたパーティの分を数え上げる
	local conn = Session.changed:connect(function()
		local n = pendingCount()
		if not claimed and n > shown then
			Motion.countUp(count, shown, n, { prefix = "×", format = HubState.formatNumber })
			Motion.bump(pill)
			shown = n
		end
	end)

	return {
		frame = frame,
		destroy = function()
			conn.disconnect()
			-- 受け取らずに閉じた：受け取り箱へ（D-356）
			if not claimed and pendingCount() > 0 then
				Session.send({ type = "DismissRaidReward" })
			end
		end,
	}
end

Nav.register("RaidReward", build)

return {}
