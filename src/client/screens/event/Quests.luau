--!strict
-- クエスト（D-153・D-164・D-179・D-191・D-215 ⑦・D-233・D-286）。メイン画面の右上の Quests から開く。
--   - 羊皮紙の面（真ん中・幅1080）。上の札はクエストのアイコン＋語。左＝デイリー、右＝ウィークリー。× は面の右上の角。
--   - 列の見出し：Daily／Weekly の語＋区切りまでの残り時間（D-233 ②）。
--   - 行（並びは 受け取れる → 進行中 → 鍵 → 受け取った）：
--       進行中＝左に何をするかの短い英語（D-233 ①）とその下に進みの棒「1 / 2」（③）。右に報酬の絵を全部（ゴールド・チケットなど。
--         暗い枠の大きな絵の下に数）。
--       受け取れる＝金の縁。棒の所に金の Claim（報酬の絵は右に残す）。
--       受け取った＝細い行にして薄く沈める（✓ と名前だけ。済んだことを ✓ と満タンの棒の2回で見せない）。
--       鍵（転生：D-250 ⑦）＝薄くし、名前の頭に鍵、下に「Unlocks at max Lv」。報酬の絵は見せる。
--   - 列の下＝全部済んだときのボーナス（縁の付いた札。全部済むと金の縁）：左に Bonus と行の数だけのチェックの枠（D-269 ②）、右に中身の絵。
--     受け取れるときはチェックの枠の所が金の Claim。
--   - Claim はその場で受け取り（受け取り箱を通さない：D-286）、獲得の演出（ui/RewardBurst：Playtime・Post と同じ）で見せる。
--     ゴールドは所持金へ飛び、着いたら数え上がる。窓は開いたままで、受け取った行は下へ沈む。
--   - 行が多くて入りきらないときは列の中をスクロールする。

local Calendar = require("@game/ReplicatedStorage/Core/Calendar")
local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Rebirth = require("@game/ReplicatedStorage/Core/Rebirth")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Nav = require("../../ui/Nav")
local QuestView = require("../../quest/QuestView")
local RewardBurst = require("../../ui/RewardBurst")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local deps = { nextDayStart = Calendar.nextDayStart, nextWeekStart = Calendar.nextWeekStart }

-- 並べ方（画面の大きさ。ゲームの数値ではない）
local PANEL_W = 1080
local COL_PAD = 14 -- 列の内側の余白
local HEAD_H = 54
local ROW_H = 96 -- 進行中・受け取れる行
local DONE_H = 52 -- 受け取った行
local CLAIM_H = 124 -- 受け取れる行（名前の下に Claim。押せるボタンは高さ 66 より小さくならない）
local BONUS_H = 134
local TILE_PIC = 58 -- 報酬の絵の枠
local CLOSED_CHEST = 1 -- 宝箱の絵（レアリティを見せない：D-087）
local CLAIM_ROW = C.ch75:Lerp(C.rewardGlow, 0.12) -- 受け取れる行の色（金へ少し寄せる）

type Reward = { image: string?, glyph: string, n: number, gold: boolean, itemId: string? }

-- 報酬の表（rewards の形）を絵の並びにする。ゴールドは踏破した一番深いダンジョンで額にする（06章 §22）
local function rewardList(rewards: any, base: any): { Reward }
	local out: { Reward } = {}
	if rewards == nil then
		return out
	end
	if rewards.goldMult then
		table.insert(out, {
			image = Art.reward("gold"),
			glyph = Components.icon.coin,
			n = Formulas.rewardGold(base, rewards.goldMult, master.K),
			gold = true,
		})
	end
	local chests = 0
	for _, c in rewards.chests or {} do
		chests += c.count
	end
	if chests > 0 then
		table.insert(out, { image = Art.chest(CLOSED_CHEST, false), glyph = "@chest", n = chests, gold = false })
	end
	local ids = {}
	for id in rewards.items or {} do
		table.insert(ids, id)
	end
	-- チケット以外の道具（手鏡・ロケット）は先頭に置いて目当てにする（D-434 ③）。ロケットを手鏡より前に
	table.sort(ids, function(x, y)
		local tx = (master.items[x] and master.items[x].kind) == "ticket"
		local ty = (master.items[y] and master.items[y].kind) == "ticket"
		if tx ~= ty then
			return ty
		end
		return x > y
	end)
	local lead = 0
	for _, id in ids do
		local def = master.items[id]
		local isTicket = def and def.kind == "ticket"
		if not isTicket then
			lead += 1
		end
		table.insert(out, if isTicket then #out + 1 else lead, {
			image = Art.item(id),
			glyph = if def and def.kind == "ticket" then Components.icon.ticket else "◈",
			n = rewards.items[id],
			gold = false,
			itemId = id,
		})
	end
	return out
end

-- 受け取った中身（Inbox.grant の形：gold・chests・items）を獲得の演出の物にする
local function burstItems(r: any): { RewardBurst.Item }
	local items: { RewardBurst.Item } = {}
	if r == nil then
		return items
	end
	if (r.gold or 0) > 0 then
		table.insert(items, {
			image = Art.reward("gold"),
			icon = Components.icon.coin,
			n = r.gold,
			prefix = "+",
			coin = true,
			to = RewardBurst.hubTarget("Gold"),
			onArrive = function()
				HubState.release("gold")
			end,
		})
	end
	local chests = 0
	for _, c in r.chests or {} do
		chests += c.count
	end
	if chests > 0 then
		table.insert(items, {
			image = Art.chest(CLOSED_CHEST, false),
			icon = "@chest",
			n = chests,
			prefix = "×",
			to = RewardBurst.hubTarget("ChestButton"),
			onArrive = function()
				HubState.release("chests")
			end,
		})
	end
	local ids = {}
	for id in r.items or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		table.insert(items, { image = Art.item(id), icon = "◈", n = r.items[id], prefix = "×" })
	end
	return items
end

-- 受け取るコマンドを送り、獲得の演出を出す（D-286）。所持金・宝箱の数は物が着くまで前の数のまま（D-356）
local busy = false
local function claim(cmd: any)
	if busy then
		return
	end
	busy = true
	HubState.hold("gold")
	HubState.hold("chests")
	local ok, r = pcall(Session.sendAndWait, cmd)
	busy = false
	local items: { RewardBurst.Item } = {}
	if ok and r and r.ok then
		for _, e in r.events or {} do
			if e.type == "QuestClaimed" or e.type == "QuestBonusClaimed" then
				for _, it in burstItems(e.rewards) do
					table.insert(items, it)
				end
			end
		end
	end
	if #items == 0 then
		HubState.release("gold")
		HubState.release("chests")
		return
	end
	Sfx.play(if cmd.type == "ClaimQuestBonus" then "quest_bonus" else "quest_claim") -- D-393
	RewardBurst.play({
		items = items,
		onDone = function()
			-- 行き先が見つからず飛ばなかったときも、数は必ず戻す
			HubState.release("gold")
			HubState.release("chests")
		end,
	})
end

local function text(s: string, size: number, color: Color3, font: Font?): TextLabel
	return Components.text({ text = s, size = size, color = color, font = font or Tokens.font.bodyStrong })
end

-- 報酬の絵1つ：暗い枠の大きな絵の下に数
local function rewardTile(parent: GuiObject, order: number, rw: Reward): Frame
	local tile: Frame = new("Frame", {
		Name = "Reward" .. order,
		LayoutOrder = order,
		Size = UDim2.fromOffset(TILE_PIC + 8, TILE_PIC + 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
	local pic: Frame = new("Frame", {
		Name = "Pic",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(TILE_PIC, TILE_PIC),
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner(10) },
		Parent = tile,
	})
	Components.backdrop(pic, "well", { material = "well" }) -- 絵の下地はくぼんだ溝の部品（D-395）
	if not Art.put(pic, rw.image, { inset = 6 }) then
		local g = text(rw.glyph, 30, C.bronzeHi, Tokens.font.number)
		g.AutomaticSize = Enum.AutomaticSize.None
		g.Size = UDim2.fromScale(1, 1)
		g.Parent = pic
	end
	local n = text(
		(if rw.gold then "" else "×") .. HubState.formatNumber(rw.n), -- ゴールドは額なので × を付けない
		21,
		C.inkDark,
		Tokens.font.number
	)
	n.LayoutOrder = 2
	n.Parent = tile
	return tile
end

-- 右寄せの報酬の並び
local function rewardRow(parent: GuiObject, list: { Reward }, gap: number): Frame
	local row: Frame = new("Frame", {
		Name = "Rewards",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, TILE_PIC + 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
	for i, rw in list do
		rewardTile(row, i, rw)
	end
	return row
end

local function build(_params: any?, api: Nav.Api): Nav.Built
	Guide.done("quests") -- 誘導の最後の段（D-246 ②）
	local band = Root.bandBottom()
	local H = math.max(Root.frame.height, Tokens.base.height)
	local frame: Frame = new("Frame", {
		Name = "Quests",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, H - band - 20 - 24),
		position = UDim2.new(0.5, 0, 0, band + 20),
		anchor = Vector2.new(0.5, 0),
		title = { "@quest", Words.quests }, -- 題に語（アイコンだけでは分からない：D-264 ②）
	})
	panel.Name = "Panel"
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = content,
	})

	local function render()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local q = Game.query.quests(view, master)
		local now = Session.now()
		local base = Chest.baseDungeon(view, master)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 16),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = body,
		})
		-- 転生できる冒険者がいるか（Rebirth の行の鍵：D-250 ⑦）
		local anyRebirthable = false
		for _, a in view.adventurers or {} do
			if Rebirth.canRebirth(a, master) == nil then
				anyRebirthable = true
				break
			end
		end
		for col, period in { "daily", "weekly" } do
			local book = q[period]
			local bonus = if period == "daily" then master.K.questDailyBonus else master.K.questWeeklyBonus
			local done = 0
			for _, e in book.entries do
				if e.done then
					done += 1
				end
			end
			local bonusClaimable = book.bonusDone and not book.bonusClaimed -- D-286
			local b: Frame = new("Frame", {
				Name = if period == "daily" then "Daily" else "Weekly",
				LayoutOrder = col,
				Size = UDim2.new(0.5, -8, 1, 0),
				BackgroundColor3 = C.ch50,
				[CHILDREN] = { Components.corner(10), Components.padding(COL_PAD, COL_PAD, COL_PAD, COL_PAD) },
				Parent = body,
			})
			Components.backdrop(b, "well", { material = "well" }) -- 列の台はくぼんだ溝の部品（D-395）
			-- 見出し：Daily／Weekly と残り時間
			local head: Frame = new("Frame", {
				Name = "Head",
				Size = UDim2.new(1, 0, 0, HEAD_H),
				BackgroundColor3 = C.ch13,
				[CHILDREN] = { Components.corner(10), Components.padding(0, 10, 0, 18) },
				Parent = b,
			})
			Components.backdrop(head, "plate", { material = "tab" }) -- 見出しは題の札の部品（D-395）
			local title = text(if period == "daily" then "Daily" else "Weekly", 26, C.inkLight, Tokens.font.display)
			title.AnchorPoint = Vector2.new(0, 0.5)
			title.Position = UDim2.fromScale(0, 0.5)
			title.Parent = head
			local left = WarehouseCommon.pill("@time", QuestView.left(period, now, deps), 23, nil, "tag") -- D-395
			left.AnchorPoint = Vector2.new(1, 0.5)
			left.Position = UDim2.fromScale(1, 0.5)
			left.Parent = head

			-- 行（列の中でスクロール）
			local scroll: ScrollingFrame = new("ScrollingFrame", {
				Name = "Rows",
				Position = UDim2.fromOffset(0, HEAD_H + 10),
				Size = UDim2.new(1, 0, 1, -(HEAD_H + 10 + BONUS_H + 14)),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 6,
				ScrollBarImageColor3 = C.ch28,
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				CanvasSize = UDim2.new(),
				[CHILDREN] = {
					new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
					Components.padding(2, 2, 2, 2),
				},
				Parent = b,
			})
			-- 並び：受け取れる → 進行中 → 鍵 → 受け取った
			local entries = {}
			for i, e in book.entries do
				local row = master.quests[e.questId]
				local locked = QuestView.locked(row and row.kind, e, anyRebirthable)
				local rank = if e.done and not e.claimed then 0 elseif e.done then 3 elseif locked then 2 else 1
				table.insert(entries, { e = e, row = row, locked = locked, rank = rank, i = i })
			end
			table.sort(entries, function(x, y)
				if x.rank ~= y.rank then
					return x.rank < y.rank
				end
				return x.i < y.i
			end)
			for order, it in entries do
				local e, row, locked = it.e, it.row, it.locked
				local name = if row then row.nameEn else e.questId
				if it.rank == 3 then
					-- 受け取った：細く薄く（✓ と名前だけ）
					local r: Frame = new("Frame", {
						Name = "Row_" .. e.questId,
						LayoutOrder = order,
						Size = UDim2.new(1, 0, 0, DONE_H),
						BackgroundColor3 = C.ch68,
						BackgroundTransparency = 0.35,
						[CHILDREN] = { Components.corner(10), Components.padding(0, 14, 0, 14) },
						Parent = scroll,
					})
					-- 行は羊皮紙のカードの部品（D-395）。受け取った行は面を薄く
					Components.backdrop(r, "card", { material = "parchment", grain = 0.85, fillTransparency = 0.35 })
					local ok = text("✓", 21, C.inkDark, Tokens.font.number)
					ok.AutomaticSize = Enum.AutomaticSize.None
					ok.AnchorPoint = Vector2.new(0, 0.5)
					ok.Position = UDim2.fromScale(0, 0.5)
					ok.Size = UDim2.fromOffset(30, 30)
					ok.BackgroundTransparency = 0
					ok.BackgroundColor3 = C.okGreen
					new("UICorner", { CornerRadius = UDim.new(0, 15), Parent = ok })
					ok.Parent = r
					local w = text(name, 22, C.ch28)
					w.AnchorPoint = Vector2.new(0, 0.5)
					w.Position = UDim2.new(0, 44, 0.5, 0)
					w.Parent = r
					continue
				end
				local claimable = it.rank == 0
				local r: Frame = new("Frame", {
					Name = "Row_" .. e.questId,
					LayoutOrder = order,
					Size = UDim2.new(1, 0, 0, if claimable then CLAIM_H else ROW_H),
					BackgroundColor3 = if claimable then CLAIM_ROW else C.ch75,
					BackgroundTransparency = if locked then 0.45 else 0,
					[CHILDREN] = {
						Components.corner(10),
						Components.padding(10, 12, 10, 18),
						if claimable then Components.stroke(C.selAmber, 3) else nil, -- 受け取れる行は金の縁（D-286）
					},
					Parent = scroll,
				})
				-- 行は羊皮紙のカードの部品（D-395）。鍵の行は面を薄く。受け取れる行の金の縁は、部品が外した角と縁を付け直す
				Components.backdrop(r, "card", {
					material = "parchment",
					grain = 0.85,
					fillTransparency = if locked then 0.45 else nil,
				})
				if claimable and r:FindFirstChildOfClass("UIStroke") == nil then
					Components.corner(10).Parent = r
					Components.stroke(C.selAmber, 3).Parent = r
				end
				local list = rewardList(row and row.rewards, base)
				rewardRow(r, list, 6)
				local leftW = -(#list * (TILE_PIC + 14) + 16) -- 報酬の並びの分を空ける
				local word = text(if locked then "" else name, 22, C.inkDark)
				word.AutomaticSize = Enum.AutomaticSize.None
				word.TextXAlignment = Enum.TextXAlignment.Left
				word.TextTruncate = Enum.TextTruncate.AtEnd
				word.Size = UDim2.new(1, leftW, 0, 28)
				word.Parent = r
				if locked then
					Components.setParts(word, { "@locked", name })
					local hint = text(Words.questLockedHint, 21, C.ch28)
					hint.AnchorPoint = Vector2.new(0, 1)
					hint.Position = UDim2.fromScale(0, 1)
					hint.Parent = r
				elseif claimable then
					local qid, per = e.questId, period
					local btn = Components.button({
						kind = "gold",
						width = 180,
						height = 66,
						label = Words.claim,
						name = "Claim",
						onClick = function()
							claim({ type = "ClaimQuest", period = per, questId = qid })
						end,
					})
					btn.AnchorPoint = Vector2.new(0, 1)
					btn.Position = UDim2.fromScale(0, 1)
					btn.ZIndex = 3
					btn.Parent = r
				else
					local track: Frame = new("Frame", {
						Name = "Bar",
						AnchorPoint = Vector2.new(0, 1),
						Position = UDim2.fromScale(0, 1),
						Size = UDim2.new(1, leftW, 0, 28),
						BackgroundColor3 = C.barTrack,
						[CHILDREN] = { Components.corner(8) },
						Parent = r,
					})
					new("Frame", {
						Name = "Fill",
						Size = UDim2.fromScale(math.clamp(e.progress / math.max(1, e.target), 0, 1), 1),
						BackgroundColor3 = C.barFill,
						[CHILDREN] = { Components.corner(8) },
						Parent = track,
					})
					local num = text(
						HubState.formatNumber(math.min(e.progress, e.target))
							.. " / "
							.. HubState.formatNumber(e.target),
						21,
						C.inkWhite,
						Tokens.font.number
					)
					num.TextStrokeTransparency = 0.4
					num.AnchorPoint = Vector2.new(0.5, 0.5)
					num.Position = UDim2.fromScale(0.5, 0.5)
					num.Parent = track
				end
			end

			-- 全部済んだときのボーナス（縁の付いた札。全部済むと金の縁。済んだ行の数で行とつなげる）
			local all = #book.entries > 0 and done == #book.entries
			local bonusRow: Frame = new("Frame", {
				Name = "Bonus",
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, 0, 0, BONUS_H),
				BackgroundColor3 = C.ch75,
				[CHILDREN] = {
					Components.corner(10),
					Components.padding(12, 12, 12, 18),
					Components.stroke(if all then C.selAmber else C.ch45, if all then 3 else 2),
				},
				Parent = b,
			})
			-- ボーナスの札も羊皮紙のカードの部品（D-395）。全部済んだときの金の縁は、部品が外した角と縁を付け直す
			Components.backdrop(bonusRow, "card", { material = "parchment", grain = 0.85 })
			if all and bonusRow:FindFirstChildOfClass("UIStroke") == nil then
				Components.corner(10).Parent = bonusRow
				Components.stroke(C.selAmber, 3).Parent = bonusRow
			end
			local bonusWord = text(Words.bonus, 23, C.inkDark, Tokens.font.display)
			bonusWord.Parent = bonusRow
			local bonusList = rewardList(bonus, base)
			rewardRow(bonusRow, bonusList, 4)
			if bonusClaimable then
				local per = period
				local btn = Components.button({
					kind = "gold",
					width = 150,
					height = 66,
					label = Words.claim,
					name = "ClaimBonus",
					onClick = function()
						claim({ type = "ClaimQuestBonus", period = per })
					end,
				})
				btn.AnchorPoint = Vector2.new(0, 1)
				btn.Position = UDim2.fromScale(0, 1)
				btn.ZIndex = 3
				btn.Parent = bonusRow
			else
				-- 「全部終えるともらえる」を、行の数だけのチェックの枠が埋まっていく形で見せる（D-269 ②）
				local checks: Frame = new("Frame", {
					Name = "Checks",
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.fromOffset(0, 32),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							Padding = UDim.new(0, 5),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = bonusRow,
				})
				for j = 1, #book.entries do
					local filled = j <= done
					local box: Frame = new("Frame", {
						Name = "Check" .. j,
						LayoutOrder = j,
						Size = UDim2.fromOffset(30, 30),
						BackgroundColor3 = if filled then C.okGreen else C.ch13,
						[CHILDREN] = { Components.corner(7) },
						Parent = checks,
					})
					if filled then
						local ok = text("✓", 21, C.inkDark, Tokens.font.number)
						ok.AutomaticSize = Enum.AutomaticSize.None
						ok.Size = UDim2.fromScale(1, 1)
						ok.Parent = box
					end
				end
			end
		end
	end

	render()
	local conn = Session.changed:connect(render)
	return {
		frame = frame,
		destroy = function()
			conn.disconnect()
		end,
	}
end

Nav.register("Quests", build)

return {}
