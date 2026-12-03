--!strict
-- S-43a 転生の確認（D-224・D-230 ④・D-322 ②）。AdvDetail の Rebirth から開く、取り消せない操作の前の1枚。
--   - 左に大きなバストアップ（今の顔）。
--   - 右の面：何が起きるかの説明2行（英語）、能力5つの棒（今の値 → 引き継ぐ分＝半分、点線は加算分で戻り得る幅、
--     赤い部分は下がる分）、右に「今の値 ▶ 引き継ぐ分–最大」の数字。下に上限レベルと経験値の倍率の前→後の札。
--   - 右下：顔を残す（見た目維持ポーション。押すと入切、個数つき。0個は「+」で購入の導線、購入は M9。ユニークは出さない）と
--     金の Rebirth（費用つき）。押すと RebirthStart を送り、転生の演出（RebirthTransform）へ。
--   - 転生できないとき（探索中・上限レベル未満・ゴールド不足）は Rebirth を押せない色にし、左に理由の札を1つ。
--   - ロケットが0個（D-331 ②）：顔を残すは押せない色（押すと理由の吹き出し）。その上の段に、無料の道（ウィークリーの進み
--     「Weekly 2/4 ▶ ロケット」）と Robux の Buy を並べる（課金だけを見せない）。Robux の購入は M9 なので、今は押せない色。

local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HubState = require("../../hub/HubState")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local RebirthCommon = require("./RebirthCommon")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local STAT_COLOR = {
	str = C.statStr,
	mag = C.statMag,
	agi = C.statAgi,
	dex = C.statDex,
	hp = C.statHp,
}

-- 前→後の札（アイコン・前・▶・後）
local function fromTo(icon: string, from: string, to: string): Frame
	local chip: Frame = new("Frame", {
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		[CHILDREN] = {
			Components.corner(24),
			Components.padding(0, 16, 0, 16),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
	for i, t in { { icon, C.bronzeHi }, { from, C.inkLight }, { "▶", C.ch45 }, { to, C.numHi } } do
		local l = Components.text({ text = t[1], size = 23, color = t[2], font = Tokens.font.number })
		l.LayoutOrder = i
		l.Parent = chip
	end
	return chip
end

-- 能力1つの下がり方（D-322 ②）。棒の長さ＝今の値（尺度 scale は5行で共通）。引き継ぐ分（茶）、下がる分（赤）、加算分で戻り得る幅
local function dropRow(
	key: string,
	label: string,
	now: number,
	inherited: number,
	bonusMax: number,
	scale: number
): Frame
	local row: Frame = new("Frame", {
		Name = "Drop_" .. key,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = C.ch75,
		[CHILDREN] = { Components.corner(6) },
	})
	local icon = Components.text({
		text = "@stat_" .. key,
		size = 28,
		color = STAT_COLOR[key] or C.inkMid,
		font = Tokens.font.number,
	})
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Parent = row
	local name = Components.text({
		text = label,
		size = Tokens.text.body,
		color = C.inkDark,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.new(0, 48, 0.5, 0)
	name.Size = UDim2.fromOffset(60, 30)
	name.Parent = row
	local track: Frame = new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 112, 0.5, 0),
		Size = UDim2.new(1, -(112 + 200), 0, Tokens.size.barH),
		BackgroundColor3 = C.barTrack,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar) },
		Parent = row,
	})
	local inhFrac = math.clamp(inherited / scale, 0, 1)
	local maxFrac = math.clamp((inherited + bonusMax) / scale, 0, 1)
	local nowFrac = math.clamp(now / scale, 0, 1)
	-- 下がる分（今の値まで。赤く抜く）
	new("Frame", {
		Name = "Lost",
		Position = UDim2.new(inhFrac, 0, 0, 2),
		Size = UDim2.new(nowFrac - inhFrac, -2, 1, -4),
		BackgroundColor3 = C.warn,
		BackgroundTransparency = 0.35,
		[CHILDREN] = { Components.corner(6) },
		Parent = track,
	})
	-- 引き継ぐ分
	new("Frame", {
		Name = "Inherited",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(inhFrac, -2, 1, -4),
		BackgroundColor3 = C.ch45,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(6) },
		Parent = track,
	})
	-- 加算分で戻り得る幅（縁だけ）
	new("Frame", {
		Name = "BonusRange",
		Position = UDim2.new(inhFrac, 0, 0, 2),
		Size = UDim2.new(maxFrac - inhFrac, 0, 1, -4),
		BackgroundColor3 = C.rewardGlow,
		BackgroundTransparency = 0.5,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(6), Components.stroke(C.rewardGlow, 2, 0.1) },
		Parent = track,
	})
	-- 数字：今 ▶ 引き継ぐ分–最大
	local nums: Frame = new("Frame", {
		Name = "Numbers",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(186, 34),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = row,
	})
	for i, t in
		{
			{ tostring(now), C.inkDark },
			{ "▶", C.ch45 },
			{ tostring(inherited) .. "–" .. tostring(inherited + bonusMax), C.warn },
		}
	do
		local l = Components.text({ text = t[1], size = 21, color = t[2], font = Tokens.font.number })
		l.LayoutOrder = i
		l.Parent = nums
	end
	return row
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local uid = params and (params :: any).uid
	local adv = view and uid and view.adventurers[uid]
	local frame = Screen.scene("RebirthRitual")
	Screen.closeTopRight(frame, api.close)
	if not adv then
		return { frame = frame, scrim = 1, noGold = true }
	end
	local K = master.K
	RebirthCommon.portrait(
		frame,
		{ kind = if adv.uniqueId then "unique" else "general", appearanceId = adv.appearanceId }
	)
	local data = RebirthCommon.preview(adv)

	-- 右の面
	local band = Root.bandBottom()
	local panel, content = Components.panel({
		size = UDim2.fromOffset(700, 448),
		position = UDim2.new(1, -40, 0, band + 44),
		anchor = Vector2.new(1, 0),
		title = adv.name,
	})
	panel.Name = "Stats"
	panel.Parent = frame
	new("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = content,
	})
	local job = master.jobs[adv.jobId]
	local tags = Components.chip(if job and job.attackType == "magic" then "@job_magic" else "@job_physical", {
		if job then job.nameEn else adv.jobId,
		RebirthCommon.icon.rebirth,
		tostring(adv.rebirthCount),
	}, C.inkLight)
	tags.Name = "Tags"
	tags.AnchorPoint = Vector2.new(1, 0.5)
	tags.Position = UDim2.new(1, -96, 0, 0) -- 右上の × を避ける
	tags.ZIndex = 8
	tags.Parent = panel
	-- 説明（D-322 ②：何が起きるかを文字で）
	for i, line in RebirthCommon.info do
		local l = Components.text({
			text = line,
			size = 21,
			color = C.inkDark,
			font = Tokens.font.bodyStrong,
			xAlign = Enum.TextXAlignment.Left,
		})
		l.Name = "Info" .. i
		l.AutomaticSize = Enum.AutomaticSize.None
		l.Size = UDim2.new(1, -8, 0, 26)
		l.LayoutOrder = i
		l.Parent = content
	end
	local scale = 1
	for _, st in RebirthCommon.STATS do
		scale = math.max(scale, adv.baseStats[st.key])
	end
	for i, st in RebirthCommon.STATS do
		local r = dropRow(st.key, st.label, adv.baseStats[st.key], data.inherited[st.key], data.bonusMax[st.key], scale)
		r.LayoutOrder = 10 + i
		r.Parent = content
	end
	local chips: Frame = new("Frame", {
		Name = "Footer",
		LayoutOrder = 30,
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local nextCap = math.min(adv.levelCap + K.levelCapPerRebirth, K.levelCapMax)
	local lv = fromTo("Lv", tostring(adv.level), "1")
	lv.LayoutOrder = 1
	lv.Parent = chips
	local cap = fromTo("Max Lv", tostring(adv.levelCap), tostring(nextCap))
	cap.LayoutOrder = 2
	cap.Parent = chips
	local mult = function(n: number): string
		return string.format("×%.1f", 1 + K.rebirthExpBonusPerCount * n)
	end
	local xp = fromTo("XP", mult(adv.rebirthCount), mult(adv.rebirthCount + 1))
	xp.LayoutOrder = 3
	xp.Parent = chips

	local actions = Screen.actionRow(frame)
	local reason = RebirthCommon.blockReason(view, adv)
	if reason then
		-- 理由の札を1つ（表示だけ。直す画面へは飛ばない：v3 の決め事）
		local icon, text, color = "⚠", "", C.warnDark
		if reason == "BUSY" then
			icon, text = "▶", ""
		elseif reason == "LEVEL_NOT_AT_CAP" then
			icon, text = "Lv", tostring(adv.level) .. " ▶ " .. tostring(adv.levelCap)
		elseif reason == "NOT_ENOUGH_GOLD" then
			icon, text = "G", HubState.formatNumber(view.gold)
		elseif reason == "MAX_REBIRTH" then
			icon, text = "Lv", tostring(adv.levelCap)
		end
		local warn = Components.chip(icon, text, color)
		Components.stroke(C.warnDark, 2).Parent = warn
		warn.Name = "Blocked"
		warn.LayoutOrder = 0
		warn.Parent = actions
	end

	-- 顔を残す（D-322 ②）：押すと入切。ユニークは顔が固定なので出さない
	local keepOn = false
	if not adv.uniqueId then
		local potions = (view.items and view.items.itm_potion_appearance_keep) or 0
		local keepBtn: Frame
		keepBtn = Components.button({
			kind = if potions > 0 then "brown" else "disabled",
			width = 280,
			icon = RebirthCommon.icon.keep,
			label = Words.keepFace,
			cost = if potions > 0 then tostring(potions) else nil,
			costIcon = "",
			name = "KeepFace",
			glyph = "X",
			reason = if potions > 0 then nil else Words.reason.noLocket, -- D-331 ②
			onClick = function()
				if potions <= 0 then
					return
				end
				keepOn = not keepOn
				Components.setButtonKind(keepBtn, if keepOn then "blue" else "brown")
				keepBtn:SetAttribute("On", keepOn)
			end,
		})
		keepBtn:SetAttribute("On", false)
		keepBtn.LayoutOrder = 1
		keepBtn.Parent = actions
		if potions <= 0 then
			-- ロケットの入手先（D-331 ②）：ウィークリーの進み ▶ ロケット と、Robux の Buy
			local weekly = Game.query.quests(view, master).weekly
			local done = 0
			for _, e in weekly.entries do
				if e.done then
					done += 1
				end
			end
			local ways: Frame = new("Frame", {
				Name = "LocketWays",
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -40, 1, -24 - 85 - 12),
				Size = UDim2.fromOffset(0, 66),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				ZIndex = 20,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 12),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = frame,
			})
			local free = Components.chip("✔", {
				string.format("%s %d/%d", Words.weekly, done, #weekly.entries),
				"▶",
				RebirthCommon.icon.keep,
			}, C.bronzeHi)
			free.Name = "WeeklyLocket"
			free.LayoutOrder = 1
			free.Parent = ways
			local robux = Components.button({
				kind = "disabled",
				width = 170,
				height = 58,
				icon = "R$",
				label = Words.buy,
				name = "BuyLocket",
				reason = Words.reason.robuxSoon, -- 購入処理は M9
			})
			robux.LayoutOrder = 2
			robux.Parent = ways
		end
	end

	local busy = false
	local rebirth = Components.button({
		kind = if reason then "disabled" else "gold",
		width = 360,
		icon = RebirthCommon.icon.rebirth,
		label = "Rebirth",
		cost = HubState.formatNumber(RebirthCommon.cost(adv)),
		name = "Rebirth",
		glyph = "A",
		onClick = function()
			if busy or reason then
				return
			end
			busy = true
			local r = Session.sendAndWait({ type = "RebirthStart", adventurerUid = adv.uid, keepAppearance = keepOn })
			busy = false
			if r and r.ok then
				api.replace("RebirthTransform", { from = adv.appearanceId })
			end
		end,
	})
	rebirth.LayoutOrder = 2
	rebirth.Parent = actions
	return { frame = frame, scrim = 1, noGold = true } -- 演出（D-365）
end

Nav.register("RebirthRitual", build)

return {}
