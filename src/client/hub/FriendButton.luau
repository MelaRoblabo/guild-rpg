--!strict
-- 右上の列の Friends ボタン（D-430。フレンドの宝箱）
--   フレンドがいない     ：丸いボタン（Friends）。押すと Roblox の招待の窓（SocialService:PromptGameInvite）
--   フレンドがいる        ：丸から左へ伸びた札。フレンドの顔の小さなアイコン（5人まで）と、次の宝箱までのバー（宝箱の絵が端に）。
--                           バーは毎フレーム進めて見せる
--   受け取れる            ：札が金の受け取りボタン（宝箱＋Claim）になり、丸の右上に赤い印（D-357）。押すと宝箱が Chests へ飛ぶ（D-269）
--   今日の上限（D-157）  ：札に「Again tomorrow」
-- 同じサーバーのフレンドの数と UserId はサーバーが数えてプレイヤーの属性 FriendsHere・FriendsHereIds に入れる（D-430）。
-- 時計の正はサーバーの friend.progress（状態の要約）。届いた値から、フレンドがいる間だけ手元で足して見せる。

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local RewardBurst = require("../ui/RewardBurst")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local HubState = require("./HubState")
local Session = require("../Session")
local Track = require("../Track")
local master = require("../Master")

local C = Tokens.color
local new = Create.new

local FriendButton = {}

local ATTRIBUTE = "FriendsHere"
local ATTRIBUTE_IDS = "FriendsHereIds"
-- 画面の px（Canvas は UIScale で縮むので、placeTopRow と同じく scale で割って基準の単位にする）。ゲームの数値ではない
local PILL_W = 150 -- 札の幅（丸の真ん中まで）
local GAP = 3 -- 列の隣との余白（丸の右）
local MAX_FLY = 6 -- 飛ばす宝箱の数の上限（多いときは数え上がりで見せる）

type Mode = "invite" | "timer" | "ready" | "done"

local holder: Frame
local circle: TextButton
local word: TextLabel
local pill: TextButton
local faces: Frame
local facesKey = "" -- 並べている顔の UserId（変わったときだけ作り直す）
local barWell: Frame
local barFill: Frame
local barChest: TextLabel
local subLabel: TextLabel
local claimRow: Frame
local claimWord: TextLabel
local dot: Frame
local metrics = { btn = 44, labelH = 16, scale = 1 }
local mode: Mode = "invite"
local est = 0 -- 手元で見せている秒
local seenProgress: number? = nil -- 最後に届いたサーバーの値
local lastClock = os.clock()
local busy = false

local function friendsHere(): number
	local n = Players.LocalPlayer:GetAttribute(ATTRIBUTE)
	return if type(n) == "number" then n else 0
end

-- 同じサーバーにいるフレンドの UserId（並べるのは friendRewardMaxFriends 人まで：宝箱に数える人数と同じ）
local function friendIds(): { number }
	local raw = Players.LocalPlayer:GetAttribute(ATTRIBUTE_IDS)
	local out = {}
	if type(raw) == "string" then
		for s in string.gmatch(raw, "%d+") do
			if #out >= master.K.friendRewardMaxFriends then
				break
			end
			table.insert(out, tonumber(s) :: number)
		end
	end
	return out
end

-- 顔のアイコン（Roblox のアバターのヘッドショット）を並べ直す
local function rebuildFaces(ids: { number })
	for _, c in faces:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local size = faces.Size.Y.Offset
	for i, id in ids do
		new("ImageLabel", {
			Name = "Face" .. i,
			Image = `rbxthumb://type=AvatarHeadShot&id={id}&w=48&h=48`,
			BackgroundColor3 = C.ch28,
			Size = UDim2.fromOffset(size, size),
			LayoutOrder = i,
			ZIndex = 22,
			[Create.Children] = {
				new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Components.stroke(C.bronzeHi, 1),
			},
			Parent = faces,
		})
	end
end

-- 札と丸の置き方（placeTopRow から：丸の大きさが決まるたび）。丸は右に寄せ、札は丸の真ん中から左へ伸ばす
local function place()
	local btn, scale = metrics.btn, metrics.scale
	local gap = GAP / scale
	local open = mode ~= "invite"
	local pillW = PILL_W / scale
	circle.AnchorPoint = Vector2.new(1, 0)
	circle.Position = UDim2.new(1, -gap, 0, 0)
	word.Position = UDim2.new(1, -gap - btn / 2, 0, btn + 1 / scale)
	holder.Size = UDim2.fromOffset((if open then pillW + btn / 2 else btn) + gap * 2, btn + metrics.labelH)
	pill.Visible = open
	pill.Position = UDim2.new(1, -gap - btn / 2, 0, btn * 0.08)
	pill.Size = UDim2.fromOffset(pillW, btn * 0.84)
	local pad = btn / 2 + 8 / scale -- 丸に隠れない所から
	local left = 12 / scale
	local inner = pillW - pad - left
	local face = 18 / scale
	faces.Position = UDim2.fromOffset(left, 3 / scale)
	faces.Size = UDim2.fromOffset(inner, face)
	local layoutPad = faces:FindFirstChildOfClass("UIListLayout")
	if layoutPad then
		layoutPad.Padding = UDim.new(0, 3 / scale)
	end
	for _, c in faces:GetChildren() do
		if c:IsA("ImageLabel") then
			c.Size = UDim2.fromOffset(face, face)
		end
	end
	local barH = 9 / scale
	local chest = 18 / scale
	subLabel.Position = UDim2.fromOffset(left, btn * 0.84 - 15 / scale - 3 / scale)
	subLabel.Size = UDim2.fromOffset(inner, 15 / scale)
	subLabel.TextSize = 13 / scale
	barWell.Position = UDim2.fromOffset(left, btn * 0.84 - barH - 7 / scale)
	barWell.Size = UDim2.fromOffset(inner - chest - 2 / scale, barH)
	barChest.Size = UDim2.fromOffset(chest, chest)
	barChest.TextSize = chest
	barChest.Position = UDim2.fromOffset(left + inner - chest, btn * 0.84 - chest - 2 / scale)
	claimRow.Position = UDim2.fromOffset(left, 0)
	claimRow.Size = UDim2.new(0, inner, 1, 0)
	claimWord.TextSize = 19 / scale
	local icon = claimRow:FindFirstChild("ClaimChest") :: TextLabel?
	if icon then
		icon.Size = UDim2.fromOffset(26 / scale, 26 / scale)
	end
	local bs = 14 / scale
	dot.Size = UDim2.fromOffset(bs, bs)
	dot.Position = UDim2.fromOffset(btn * 0.86, btn * 0.14)
end

local function setMode(m: Mode)
	if m == mode then
		return
	end
	local was = mode
	mode = m
	faces.Visible = m == "timer" or m == "done"
	barWell.Visible = m == "timer"
	barChest.Visible = m == "timer"
	subLabel.Visible = m == "done"
	claimRow.Visible = m == "ready"
	Components.setMaterial(pill, if m == "ready" then "on" else "tag")
	if m == "ready" and not dot.Visible then
		Motion.bump(dot)
	end
	dot.Visible = m == "ready"
	place()
	if was ~= m then
		Motion.bump(if m == "invite" then circle else pill, 0.1) -- 形が変わったことを見せる（D-269 の脈打つ）
	end
end

-- 招待の窓（Roblox 公式：SocialService:PromptGameInvite）。送れない場所なら理由の吹き出し
local function invite()
	task.spawn(function()
		local player = Players.LocalPlayer
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and can then
			pcall(function()
				SocialService:PromptGameInvite(player)
			end)
			Track.invitePrompted() -- 計測
		else
			Motion.reason(circle, Words.friendInviteOff)
		end
	end)
end

-- 受け取る：コマンドを送り、宝箱を Chests ボタンへ飛ばす。宝箱の数は着くまで前の数のまま（D-356）
local function claim()
	if busy then
		return
	end
	busy = true
	HubState.hold("chests")
	local ok, r = pcall(Session.sendAndWait, { type = "ClaimFriendReward" })
	busy = false
	local n = 0
	if ok and r and r.ok then
		for _, e in r.events or {} do
			if e.type == "FriendReward" then
				for _, c in e.chests or {} do
					n += c.count
				end
			end
		end
	end
	if n <= 0 then
		HubState.release("chests")
		if ok and r and r.error == "NO_FRIEND" then
			Motion.reason(circle, Words.friendGone)
		end
		return
	end
	est, seenProgress = 0, 0
	require("../audio/Sfx").play("reward_get")
	local target = RewardBurst.hubTarget("ChestButton")()
	if target == nil then
		HubState.release("chests")
		return
	end
	local canvasAt = Motion.center(pill)
	local flies = math.min(n, MAX_FLY)
	for k = 1, flies do
		Motion.fly({
			from = canvasAt,
			to = target,
			icon = "@chest",
			size = 56,
			endSize = 36,
			delay = (k - 1) * 0.12,
			onArrive = if k == flies
				then function()
					HubState.release("chests") -- 数え上がって弾む（Hub の refreshStatic）
				end
				else nil,
		})
	end
end

local function onPress()
	if mode == "invite" then
		invite()
	elseif mode == "ready" then
		claim()
	elseif mode == "done" then
		Motion.reason(pill, Words.friendDailyDone)
	else
		Motion.reason(pill, Words.friendNotReady)
	end
end

-- 作る：Hub の topButton で作った丸（Friends）の入れ物に札を足す
function FriendButton.attach(h: Frame, c: TextButton)
	holder, circle = h, c
	word = h:FindFirstChild("Word") :: TextLabel
	local p = Components.skin("pill", {
		name = "FriendPill",
		button = true,
		material = "tag",
		size = UDim2.fromOffset(PILL_W, 36),
		height = 36,
		anchor = Vector2.new(1, 0),
	}) :: TextButton
	p.ZIndex = 19
	p.Visible = false
	p.Parent = h
	pill = p
	-- 同じサーバーにいるフレンドの顔（D-430。人数の文字の代わり）
	faces = new("Frame", {
		Name = "Faces",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PILL_W, 18),
		ZIndex = 21,
		[Create.Children] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = p,
	})
	subLabel = Components.text({ text = Words.friendTomorrow, size = 13, color = C.inkLight, font = Tokens.font.body })
	subLabel.Name = "Tomorrow"
	subLabel.AutomaticSize = Enum.AutomaticSize.None
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.ZIndex = 21
	subLabel.Visible = false
	subLabel.Parent = p
	-- 次の宝箱までのバー（暗い溝に真鍮の色。D-222：金はご褒美のボタンだけ）
	barWell = new("Frame", {
		Name = "Bar",
		BackgroundColor3 = C.ch05,
		ZIndex = 21,
		[Create.Children] = { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) },
		Parent = p,
	})
	barFill = new("Frame", {
		Name = "Fill",
		BackgroundColor3 = C.bronzeHi,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 22,
		[Create.Children] = { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) },
		Parent = barWell,
	})
	barChest = Components.text({ text = "@chest", size = 18, color = C.bronzeHi })
	barChest.Name = "BarChest"
	barChest.ZIndex = 22
	barChest.Parent = p
	-- 受け取りボタンの中身（宝箱＋Claim）
	claimRow = new("Frame", {
		Name = "ClaimRow",
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 21,
		[Create.Children] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = p,
	})
	local ci = Components.text({ text = "@chest", size = 26, color = C.inkDark })
	ci.Name = "ClaimChest"
	ci.LayoutOrder = 1
	ci.ZIndex = 22
	ci.Parent = claimRow
	claimWord = Components.text({ text = Words.claim, size = 19, color = C.inkDark, font = Tokens.font.display })
	claimWord.LayoutOrder = 2
	claimWord.ZIndex = 22
	claimWord.Parent = claimRow
	-- ティッカー（D-357：数字のない赤い丸。丸の右上の縁）
	dot = new("Frame", {
		Name = "Notice",
		BackgroundColor3 = C.notice,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		ZIndex = 25,
		[Create.Children] = { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), Components.stroke(C.ch75, 2) },
		Parent = circle,
	})
	circle.Activated:Connect(onPress)
	pill.Activated:Connect(onPress)
	for _, a in { ATTRIBUTE, ATTRIBUTE_IDS } do
		Players.LocalPlayer:GetAttributeChangedSignal(a):Connect(function()
			FriendButton.update(Session.view)
		end)
	end
	place()
end

-- 大きさ（Hub の placeTopRow から。btn・labelH は基準の単位）
function FriendButton.layout(btn: number, labelH: number, scale: number)
	metrics.btn, metrics.labelH, metrics.scale = btn, labelH, scale
	if holder then
		place()
	end
end

-- 毎フレーム近く（Hub の refreshMoving：0.1秒ごと）
function FriendButton.update(view: any)
	if holder == nil or view == nil or view.friend == nil then
		return
	end
	local n = friendsHere()
	local q = Game.query.friend(view, Session.now(), n, master)
	local clock = os.clock()
	local dt = clock - lastClock
	lastClock = clock
	if q.progress ~= seenProgress then
		seenProgress = q.progress
		est = q.progress
	elseif n >= 1 and q.blocker ~= "DAILY_LIMIT" then
		est = math.min(q.interval, est + dt) -- フレンドがいる間だけ進む（サーバーと同じ数え方：D-430）
	end
	local m: Mode = if n < 1
		then "invite"
		elseif q.blocker == "DAILY_LIMIT" then "done"
		elseif q.blocker == nil then "ready"
		else "timer"
	if busy and mode == "ready" then
		m = "ready" -- 送っている間は形を変えない
	end
	setMode(m)
	local ids = friendIds()
	local key = table.concat(ids, ",")
	if key ~= facesKey then
		facesKey = key
		rebuildFaces(ids)
		place()
	end
	barFill.Size = UDim2.fromScale(math.clamp(est / q.interval, 0, 1), 1)
end

return FriendButton
