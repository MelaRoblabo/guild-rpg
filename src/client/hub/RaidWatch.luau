--!strict
-- レイドの終わりを見張る（D-356）。
--   - 討伐して受け取り待ちの宝箱（要約の raidPending）があり、ホームに画面を重ねていなければ、討伐のウィンドウ（RaidReward）を開く。
--     他の画面を開いている間は待ち、閉じたあとに開く。
--   - 倒せなかった（RaidFlow.outcome が "failed"）ら、画面の上の方に「Raid Boss escaped」の札と「Fail」のハンコを一時的に出す。
--     押せない（下の画面の操作を止めない）。入ったときに既に終わっていたレイドは出さない。

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local RaidFlow = require("./RaidFlow")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children
local W = Words.raidEnd

-- 画面の動きの秒（ゲームの数値ではない）
local CHECK = 0.5 -- 見張る間
local FAIL_SHOW = 3 -- 失敗の札を出しておく秒
local FADE = 0.4

local RaidWatch = {}

local announced: { [number]: boolean } = {} -- 終わりを知らせた（または入ったときに終わっていた）時間帯
local started = false

local function fadeAway(g: GuiObject)
	local info = TweenInfo.new(FADE)
	TweenService:Create(g, info, { BackgroundTransparency = 1 }):Play()
	for _, x in g:GetDescendants() do
		if x:IsA("TextLabel") then
			TweenService:Create(x, info, { TextTransparency = 1 }):Play()
		elseif x:IsA("ImageLabel") then
			TweenService:Create(x, info, { ImageTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif x:IsA("Frame") then
			TweenService:Create(x, info, { BackgroundTransparency = 1 }):Play()
		elseif x:IsA("UIStroke") then
			TweenService:Create(x, info, { Transparency = 1 }):Play()
		end
	end
	task.delay(FADE, function()
		g:Destroy()
	end)
end

-- 倒せなかったときの一時的な札
function RaidWatch.showFailed()
	local band: Frame = new("Frame", {
		Name = "RaidFailed",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.34),
		Size = UDim2.fromOffset(0, 112),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch16,
		ZIndex = 940,
		Active = false,
		[CHILDREN] = {
			Components.corner(18),
			Components.stroke(C.bronze, 3),
		},
		Parent = Motion.layer(),
	})
	-- 暗い木の窓の部品（D-395）。外の札に下地、中の列に絵・語・ハンコの場所を並べる（並べる枠には下地を敷けないため）
	Components.backdrop(band, "frame", { material = "wood", grain = 0.45 })
	local row: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, 112),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 1,
		[CHILDREN] = {
			Components.padding(0, 28, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 18),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = band,
	})
	new("ImageLabel", {
		Name = "Art",
		LayoutOrder = 1,
		Image = Art.eventBackground("raid") or "",
		BackgroundColor3 = C.ch13,
		Size = UDim2.fromOffset(132, 88),
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 941,
		[CHILDREN] = { Components.corner(10) },
		Parent = row,
	})
	local t = Components.text({
		text = W.escaped,
		size = Tokens.text.title,
		color = C.inkLight,
		font = Tokens.font.display,
	})
	t.LayoutOrder = 2
	t.ZIndex = 941
	t.Parent = row
	-- ハンコの場所（札の右の端）
	local spot: Frame = new("Frame", {
		Name = "StampSpot",
		LayoutOrder = 3,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(110, 88),
		ZIndex = 941,
		Parent = row,
	})
	Motion.bump(band, 0.08)
	task.delay(0.2, function()
		if spot.Parent then
			Motion.stamp(spot, W.failed, C.notice, 130)
		end
	end)
	task.delay(FAIL_SHOW, function()
		if band.Parent then
			fadeAway(band)
		end
	end)
end

local function check(first: boolean)
	local view = Session.view
	if view == nil then
		return
	end
	-- 討伐の宝箱：ホームに画面を重ねていなければウィンドウを開く
	local p = view.raidPending
	if p and (p.count or 0) > 0 and Nav.depth() == 0 then
		Nav.open("RaidReward")
	end
	-- 倒せなかった
	local raid = view.raid
	if raid == nil or announced[raid.eventSlot] then
		return
	end
	local present: { [number]: boolean } = {}
	for _, e in Game.query.raidPresence(view, Session.now(), master) do
		present[e.eventSlot] = true
	end
	local outcome = RaidFlow.outcome(raid, present)
	if outcome == "defeated" or outcome == "failed" then
		announced[raid.eventSlot] = true
		if outcome == "failed" and not first then
			RaidWatch.showFailed()
		end
	end
end

function RaidWatch.mount()
	if started then
		return
	end
	started = true
	local first = true
	local acc = CHECK
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < CHECK then
			return
		end
		acc = 0
		if Session.view == nil then
			return
		end
		check(first)
		first = false
	end)
end

return RaidWatch
