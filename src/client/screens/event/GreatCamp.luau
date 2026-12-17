--!strict
-- 大型ダンジョンのキャンプ（D-441 ④・D-442・D-443）。層を抜けてキャンプで待つパーティに出す羊皮紙の面。
--   1画面に問い1つ（D-218）：「もっと深く潜る？」
--   - 上：ダンジョンの名前と今の層（Layer 2 / 4）
--   - 左：メンバーの顔と HP の棒（キャンプでは回復しない：D-441 ⑤）
--   - 右上：背負い袋（ゴールド・宝箱の数。宝箱の格は開けるまで隠す：D-087）と、全滅で袋を失う1行（D-442）
--   - 右下：次の層の見込み（Safe／Fair／Hard／Hopeless：D-352）と、次の層の宝箱の一番上の格
--   - 下：自動で撤退するまでの時計（D-443）、左に茶の Return、右に金の Go Deeper
--   キャンプが終わったら（Go Deeper・Return・自動撤退）面は閉じる。

local Game = require("@game/ReplicatedStorage/Core/Game")
local GreatDungeon = require("@game/ReplicatedStorage/Core/GreatDungeon")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local ForecastTag = require("../../party/ForecastTag")
local HubState = require("../../hub/HubState")
local Hints = require("../../tutorial/Hints")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")
local Fmt = require("../../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- HP の棒。色はパーティの一覧・パーティの面と同じ（青。3割を切ったら赤：D-307）
local function hpBar(ratio: number, width: number): Frame
	local col = if ratio < 0.3 then C.dangerRed else C.statHp
	local bar: Frame = new("Frame", {
		Name = "Hp",
		Size = UDim2.fromOffset(width, 14),
		BackgroundColor3 = C.barTrack,
		[CHILDREN] = { Components.corner(7) },
	})
	new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1),
		BackgroundColor3 = col,
		[CHILDREN] = { Components.corner(7) },
		Parent = bar,
	})
	return bar
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local partyIndex = (params :: any).partyIndex :: number
	Hints.trigger("greatCampChoice") -- 初めてのキャンプの選択で、全滅すると持ち帰れないことを1行（D-455）
	local band = Root.bandBottom()
	local panelH = math.min(504, Root.frame.height - (band + 90) - 40)
	local frame: Frame = new("Frame", {
		Name = "GreatCamp",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local busy = false
	local alive = true
	-- キャンプが終わったら閉じる。作っている途中（Nav に積まれる前）に閉じると別の面を閉じてしまうので、
	-- 次の回に回し、この面が一番上のときだけ閉じる。1回だけ
	local closed = false
	local function closeOnce()
		if closed then
			return
		end
		closed = true
		alive = false
		task.defer(function()
			if Nav.topId() == "GreatCamp" then
				api.close()
			end
		end)
	end
	local render: () -> ()

	local function expedition(): any?
		local view = Session.view
		if view == nil then
			return nil
		end
		local e = Game.query.expeditionOf(view, partyIndex)
		if e == nil or e.great == nil or e.great.phase ~= "camp" then
			return nil
		end
		return e
	end

	local function send(kind: string)
		if busy then
			return
		end
		busy = true
		local ok, r = pcall(Session.sendAndWait, { type = kind, partyIndex = partyIndex })
		busy = false
		if ok and r and r.ok then
			Sfx.play(if kind == "GreatDeeper" then "map_cart_depart" else "map_cart_return")
			closeOnce()
		else
			render()
		end
	end

	-- 自動で撤退するまでの時計（1秒ごとに作り直す）
	local function makeTimer(foot: Instance, left: number)
		local old = foot:FindFirstChild("Timer")
		if old then
			old:Destroy()
		end
		local timer = WarehouseCommon.pill("@time", Fmt.src(Words.great.autoReturnIn) .. " " .. clock(left), 25)
		timer.Name = "Timer"
		timer.AnchorPoint = Vector2.new(0.5, 0.5)
		timer.Position = UDim2.fromScale(0.5, 0.5)
		timer.Parent = foot
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		local e = expedition()
		if view == nil or e == nil then
			closeOnce()
			return
		end
		local g = e.great
		local now = Session.now()
		local d = master.dungeons[e.dungeonId]
		local panel, content = Components.panel({
			size = UDim2.new(1, -80, 0, panelH),
			position = UDim2.fromOffset(40, band + 90),
			title = { "@party", Words.great.camp },
		})
		panel.Name = "Panel"
		panel.Parent = body
		local close = Components.closeButton(api.close) -- 閉じるだけ（キャンプは続く）
		close.AnchorPoint = Vector2.new(0.5, 0.5)
		close.Position = UDim2.new(1, -12, 0, 12)
		close.ZIndex = 20
		close.Parent = panel

		-- 上：ダンジョンの名前と今の層
		local head = Components.text({
			text = Loc.src(d.nameEn) .. "  ·  " .. Loc.fmt(Words.great.layer, g.layer, g.layers),
			size = Tokens.text.title,
			color = C.inkDark,
			font = Tokens.font.display,
		})
		head.Name = "Head"
		head.Position = UDim2.fromOffset(0, 0)
		head.Parent = content

		-- 左：メンバーの顔と HP
		local members: Frame = new("Frame", {
			Name = "Members",
			Position = UDim2.fromOffset(0, 48),
			Size = UDim2.new(0.5, -12, 1, -48 - 92),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = content,
		})
		local snaps = Party.snapshots(view, partyIndex, master)
		for i, uid in e.memberUids do
			local adv = view.adventurers[uid]
			local maxHp = if snaps[i] then snaps[i].maxHp else 1
			local hp = (g.hp and g.hp[i]) or maxHp
			local row: Frame = new("Frame", {
				Name = "Member" .. i,
				LayoutOrder = i,
				Size = UDim2.new(1, 0, 0, 64),
				BackgroundTransparency = 1,
				Parent = members,
			})
			local face: Frame = new("Frame", {
				Name = "Face",
				Size = UDim2.fromOffset(64, 64),
				BackgroundColor3 = C.ch28,
				ClipsDescendants = true,
				[CHILDREN] = { Components.corner(10) },
				Parent = row,
			})
			Portrait.fill(face, adv and adv.appearanceId, hp <= 0)
			local name = Components.text({
				text = Loc.name(adv and adv.name),
				size = Tokens.text.body,
				color = if hp <= 0 then C.inkMid else C.inkDark,
			})
			name.Position = UDim2.fromOffset(76, 2)
			name.Parent = row
			local bar = hpBar(hp / math.max(maxHp, 1), 220)
			bar.Position = UDim2.fromOffset(76, 40)
			bar.Parent = row
			local num = Components.text({
				text = string.format("%d / %d", math.max(0, hp), maxHp),
				size = Tokens.text.caption,
				color = C.inkMid,
				font = Tokens.font.number,
			})
			num.Position = UDim2.fromOffset(306, 32)
			num.Parent = row
		end

		-- 右上：背負い袋（D-442）
		local right: Frame = new("Frame", {
			Name = "Right",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 48),
			Size = UDim2.new(0.5, -12, 1, -48 - 92),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = content,
		})
		local bag = g.bag or {}
		local bagTitle = Components.text({ text = Words.great.bag, size = Tokens.text.body, color = C.inkDark })
		bagTitle.LayoutOrder = 1
		bagTitle.Parent = right
		local bagRow: Frame = new("Frame", {
			Name = "Bag",
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 10),
					VerticalAlignment = Enum.VerticalAlignment.Center,
				}),
			},
			Parent = right,
		})
		local goldPill = WarehouseCommon.pill(Components.icon.coin, HubState.formatNumber(bag.gold or 0), 25)
		goldPill.Parent = bagRow
		local chestPill = WarehouseCommon.pill("@chest", "×" .. tostring(bag.chestCount or 0), 25)
		chestPill.Parent = bagRow
		local warn = Components.text({
			text = Words.great.wipeWarning,
			size = Tokens.text.caption,
			color = C.warn,
		})
		warn.LayoutOrder = 3
		warn.Parent = right

		-- 右下：次の層の見込み（D-352）と宝箱の一番上の格
		local nextIndex = g.layer + 1
		local nextTitle = Components.text({
			text = if nextIndex >= g.layers then Words.great.finalLayer else Words.great.nextLayer,
			size = Tokens.text.body,
			color = C.inkDark,
		})
		nextTitle.LayoutOrder = 4
		nextTitle.Parent = right
		local nextRow: Frame = new("Frame", {
			Name = "Next",
			LayoutOrder = 5,
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 10),
					VerticalAlignment = Enum.VerticalAlignment.Center,
				}),
			},
			Parent = right,
		})
		local tag = ForecastTag.make(ForecastTag.grade(view, partyIndex, e.dungeonId), Tokens.text.body)
		if tag then
			tag.Parent = nextRow
		end
		local top = GreatDungeon.topRankOfLayer(d, nextIndex)
		if top and master.rarities[top] then
			local rare = WarehouseCommon.pill(
				"@chest",
				Loc.fmt(Words.great.chestsUpTo, Loc.src(master.rarities[top].nameEn)),
				25
			)
			rare.Parent = nextRow
		end

		-- 下：自動で撤退するまでの時計・Return・Go Deeper
		local foot: Frame = new("Frame", {
			Name = "Footer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 82),
			BackgroundTransparency = 1,
			Parent = content,
		})
		local back = Components.button({
			kind = "brown",
			width = 220,
			icon = "◀",
			label = Words.great.goBack,
			name = "Return",
			glyph = "X",
			onClick = function()
				send("GreatReturn")
			end,
		})
		back.AnchorPoint = Vector2.new(0, 0.5)
		back.Position = UDim2.fromScale(0, 0.5)
		back.Parent = foot
		makeTimer(foot, (g.campUntil or now) - now)
		local deeper = Components.button({
			kind = "gold",
			width = 300,
			icon = "▶",
			label = Words.great.goDeeper,
			name = "GoDeeper",
			glyph = "A",
			onClick = function()
				send("GreatDeeper")
			end,
		})
		deeper.AnchorPoint = Vector2.new(1, 0.5)
		deeper.Position = UDim2.fromScale(1, 0.5)
		deeper.Parent = foot
	end

	render()
	-- 1秒ごとに時計を進める。キャンプが終わったら閉じる
	task.spawn(function()
		while alive do
			task.wait(1)
			if alive and not busy then
				local e = expedition()
				if e == nil then
					closeOnce()
					return
				end
				local foot = body:FindFirstChild("Footer", true)
				if foot then
					makeTimer(foot, (e.great.campUntil or Session.now()) - Session.now())
				end
			end
		end
	end)
	local conn = Session.changed:connect(function()
		if alive and not busy then
			render()
		end
	end)
	return {
		frame = frame,
		destroy = function()
			alive = false
			conn.disconnect()
		end,
	}
end

Nav.register("GreatCamp", build)

return {}
