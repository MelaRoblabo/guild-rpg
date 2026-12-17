--!strict
-- 獲得の演出（D-356。共通の動きの部品：D-269。プレイ時間の Claim から。レイドのウィンドウ・ログインボーナス・Post・
--   ログインのまとめ「Welcome Back!」（S-01：screens/login/LoginSummary）でも使う）。
--   1. 画面がもう一段暗くなり、真ん中で光の筋が回り、光の玉が出る。上から「Rewards!」の帯が弾んで落ちる。
--   2. 物が出どころ（from）から1つずつ飛び出し、真ん中に大きく並ぶ（横1列に入りきらなければ2段・小さく）。着くたびに白い閃き・衝撃波の輪・小さな星。
--      数は 0 からカウントアップ。後ろの光は物の色（宝箱はレアリティの色）。
--   3. 全部並んだら「Tap to collect」で止まる（途中で触ると最後まで飛ばす）。
--   4. 触ると onCollect を呼び（呼ぶ側が画面を閉じる）、物が行き先（to）へ飛んで消える。行き先がなければその場で消える。
--   「点滅を減らす」（D-145）なら閃き・星を出さず、短くする。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HubState = require("../hub/HubState")
local Art = require("./Art")
local Components = require("./Components")
local Create = require("./Create")
local Motion = require("./Motion")
local Root = require("./Root")
local GoldBand = require("./GoldBand")
local Tokens = require("./Tokens")
local Words = require("./Words")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children

local RewardBurst = {}

local playing = 0 -- 出ている獲得の演出の数（あとの案内を待たせる：D-456）

-- 獲得の演出が出ているか
function RewardBurst.active(): boolean
	return playing > 0
end

export type Item = {
	image: string?,
	icon: string?, -- 絵がないときの印（「@キー」か記号）
	n: number,
	prefix: string, -- "+"（ゴールド）か "×"
	coin: boolean?, -- 数の前にコインの記号
	glow: Color3?, -- 後ろの光の色（既定は報酬の光）
	from: GuiObject?, -- 飛び出す元（なければ下から）
	to: (() -> GuiObject?)?, -- 回収したときの行き先（なければその場で消える）
	onArrive: (() -> ())?, -- 行き先に着いたとき（行き先がなければ消えたとき）。メイン画面の数をここで増やす
}

export type Opts = {
	items: { Item },
	title: string?,
	onCollect: (() -> ())?,
	onDone: (() -> ())?,
}

-- 画面の動きの秒・大きさ（ゲームの数値ではない）
local TIME = { scrim = 0.3, banner = 0.45, first = 0.6, each = 0.38, land = 0.4, collect = 0.55 }
local PIC = 150
local SLOT = 220 -- 物の間隔
local ROW_Y = 330 -- 物の中心の高さ（基準の 720 の中）
local SPARKS = 10
local SCRIM = 0.12 -- 暗幕の透明度（下の画面を沈めて、物だけを見せる）
local EDGE = 60 -- 左右の余白
local ROWS2_Y = { 270, 480 } -- 2段にしたときの物の中心の高さ

local function tween(
	o: Instance,
	t: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local tw =
		TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function fx(key: string, size: number, color: Color3?, z: number): ImageLabel
	return new("ImageLabel", {
		Name = key,
		Image = Art.fx(key) or "",
		ImageColor3 = color or Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		ZIndex = z,
	})
end

-- 着いた瞬間のはじけ（閃き・輪・星）
local function burst(parent: GuiObject, color: Color3, reduced: boolean)
	local ring = fx("ring", PIC, C.rewardGlow, 3)
	ring.Parent = parent
	tween(ring, 0.6, { Size = UDim2.fromOffset(PIC * 2.4, PIC * 2.4), ImageTransparency = 1 })
	task.delay(0.65, function()
		ring:Destroy()
	end)
	if reduced then
		return
	end
	local flash = fx("impact", PIC * 0.8, Color3.new(1, 1, 1), 6)
	flash.Parent = parent
	tween(flash, 0.35, { Size = UDim2.fromOffset(PIC * 1.8, PIC * 1.8), ImageTransparency = 1 })
	task.delay(0.4, function()
		flash:Destroy()
	end)
	for i = 1, SPARKS do
		local a = math.pi * 2 * (i - 1) / SPARKS + math.random() * 0.4
		local d = PIC * (0.75 + math.random() * 0.35)
		local s = fx("sparkle", 30, if i % 2 == 0 then color else C.rewardGlow, 6)
		s.Parent = parent
		tween(s, 0.65, {
			Position = UDim2.new(0.5, math.cos(a) * d, 0.5, math.sin(a) * d),
			Size = UDim2.fromOffset(10, 10),
			ImageTransparency = 1,
			Rotation = 180,
		})
		task.delay(0.7, function()
			s:Destroy()
		end)
	end
end

-- メイン画面の部品（所持金 "Gold"・宝箱ボタン "ChestButton"）を、回収したときの行き先として探す。
-- 所持金はゲーム全体で1つの札（ui/GoldBand）
function RewardBurst.hubTarget(name: string): () -> GuiObject?
	return function(): GuiObject?
		if name == "Gold" then
			local g = GoldBand.chip()
			return if g and g.Visible then g else nil
		end
		local hub = Root.canvas:FindFirstChild("Hub", true)
		local g = hub and hub:FindFirstChild(name, true)
		return if g and g:IsA("GuiObject") then g else nil
	end
end

function RewardBurst.play(o: Opts)
	local reduced = Motion.reduced()
	local items = o.items
	local n = #items
	-- 並べ方：横1列に入りきらないとき（ログインのまとめでレアリティが多いなど）は2段にし、それでも入らなければ小さくする
	local usable = math.max(Root.frame.width, Tokens.base.width) - EDGE * 2
	local perRow = n
	local rowsY = { ROW_Y }
	if n * SLOT > usable then
		perRow = math.ceil(n / 2)
		rowsY = ROWS2_Y
	end
	local gap = math.min(SLOT, usable / math.max(perRow, 1))
	local P = math.floor(PIC * math.min(1, gap / SLOT))
	local function slotOf(k: number): UDim2
		local r = if k <= perRow then 1 else 2
		local inRow = if r == 1 then math.min(n, perRow) else n - perRow
		local i = if r == 1 then k else k - perRow
		return UDim2.new(0.5, (i - 1 - (inRow - 1) / 2) * gap, 0, rowsY[r])
	end
	local overlay: Frame = new("Frame", {
		Name = "RewardBurst",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 1,
		ZIndex = 800,
		Active = true,
		Parent = Root.canvas,
	})
	-- 下の画面を押せないようにする受け皿（触ると飛ばす・回収）
	local catcher: TextButton = new("TextButton", {
		Name = "Catcher",
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		ZIndex = 800,
		Parent = overlay,
	})
	local center = UDim2.new(0.5, 0, 0, ROW_Y)
	local rays: ImageLabel = new("ImageLabel", {
		Name = "Rays",
		Image = Art.fx("rays") or "",
		ImageColor3 = C.rewardGlow,
		ImageTransparency = 1,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = center,
		Size = UDim2.fromOffset(1300, 1300),
		ZIndex = 801,
		Parent = overlay,
	})
	local orb = fx("orb", 640, C.rewardGlow, 802)
	orb.Position = center
	orb.ImageTransparency = 1
	orb.Parent = overlay
	-- 題の帯
	local top = Root.bandBottom() + 24
	local ribbon: Frame = new("Frame", {
		Name = "Ribbon",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -140),
		Size = UDim2.fromOffset(440, 84),
		BackgroundColor3 = C.ch28,
		ClipsDescendants = true,
		ZIndex = 810,
		[CHILDREN] = {
			Components.corner(6),
			Components.stroke(C.ctaGoldLow, 3),
		},
		Parent = overlay,
	})
	Components.backdrop(ribbon, "plate", { material = "tab" }) -- 題の札の部品（D-395）
	local titleText = Components.text({
		text = o.title or Words.rewardBurst.title,
		size = T.display,
		color = C.numHi,
		font = Tokens.font.display,
		stroke = true,
	})
	titleText.AnchorPoint = Vector2.new(0.5, 0.5)
	titleText.Position = UDim2.fromScale(0.5, 0.5)
	titleText.ZIndex = 811
	titleText.Parent = ribbon
	local shineGrad = new("UIGradient", {
		Rotation = 15,
		Offset = Vector2.new(-1.2, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.5, 0.5),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	new("Frame", {
		Name = "Shine",
		BackgroundColor3 = C.inkWhite,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 812,
		[CHILDREN] = { shineGrad },
		Parent = ribbon,
	})
	-- 「Tap to collect」
	local hint = Components.text({
		text = Words.rewardBurst.collect,
		size = T.body,
		color = C.inkLight,
		font = Tokens.font.bodyStrong,
		stroke = true,
	})
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -40)
	hint.ZIndex = 812
	hint.TextTransparency = 1
	hint.Visible = false
	hint.Parent = overlay

	-- 物の場所（真ん中にそろえる）
	local cells: { Frame } = {}
	local pics: { ImageLabel } = {}
	local nums: { TextLabel } = {}
	local landed: { boolean } = {}
	for k, it in items do
		local cell: Frame = new("Frame", {
			Name = "Item" .. k,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = slotOf(k),
			Size = UDim2.fromOffset(P, P),
			BackgroundTransparency = 1,
			ZIndex = 820,
			Visible = false,
			Parent = overlay,
		})
		local glow = fx("orb", P + 120, it.glow or C.rewardGlow, 821)
		glow.ImageTransparency = 0.25
		glow.Parent = cell
		local pic: ImageLabel = new("ImageLabel", {
			Name = "Pic",
			Image = it.image or "",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(P, P),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 824,
			Parent = cell,
		})
		if it.image == nil and it.icon then
			local mark = Components.text({
				text = it.icon,
				size = math.floor(P * 0.7),
				color = C.inkLight,
				font = Tokens.font.number,
			})
			mark.Name = "Mark"
			mark.AutomaticSize = Enum.AutomaticSize.None
			mark.Size = UDim2.fromScale(1, 1)
			mark.ZIndex = 824
			mark.Parent = pic
		end
		-- 数の札：外の枠に丸札の下地の部品（D-395）、中の列（Row）に数を並べる（並べる枠には下地を敷けない）
		local wellOuter: Frame = new("Frame", {
			Name = "Well",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 18),
			Size = UDim2.fromOffset(0, 56),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 825,
			Parent = cell,
		})
		local well: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromOffset(0, 56),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 1,
			[CHILDREN] = {
				Components.padding(0, 18, 0, 18),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = wellOuter,
		})
		Components.backdrop(wellOuter, "pill", { material = "tag" })
		if it.coin then
			local coin = Components.text({
				text = Components.icon.coin,
				size = T.label,
				color = C.coinGold,
				font = Tokens.font.number,
			})
			coin.LayoutOrder = 1
			coin.ZIndex = 826
			coin.Parent = well
		end
		local num =
			Components.text({ text = it.prefix .. "0", size = T.title, color = C.numHi, font = Tokens.font.display })
		num.LayoutOrder = 2
		num.ZIndex = 826
		num.Parent = well
		cells[k] = cell
		pics[k] = pic
		nums[k] = num
		landed[k] = false
	end

	-------------------------------------------------------------------------
	local alive = true
	playing += 1
	local elapsed = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		rays.Rotation = (elapsed * 12) % 360
	end)
	local function cleanup()
		if not alive then
			return
		end
		alive = false
		playing -= 1
		conn:Disconnect()
		overlay:Destroy()
	end

	local function land(k: number, animate: boolean)
		if landed[k] then
			return
		end
		landed[k] = true
		local it = items[k]
		local cell = cells[k]
		cell.Visible = true
		local slot = slotOf(k)
		if animate then
			-- 出どころから飛び出して、少し大きく着く
			local fromPos = if it.from
				then Motion.center(it.from)
				else Vector2.new(overlay.AbsoluteSize.X / math.max(Root.frame.scale, 0.01) / 2, 760)
			cell.Position = UDim2.fromOffset(fromPos.X, fromPos.Y)
			cell.Size = UDim2.fromOffset(P * 0.4, P * 0.4)
			tween(cell, TIME.land, { Position = slot, Size = UDim2.fromOffset(P, P) }, Enum.EasingStyle.Back)
			task.delay(TIME.land * 0.8, function()
				if not alive then
					return
				end
				burst(cell, it.glow or C.rewardGlow, reduced)
				Motion.countUp(nums[k], 0, it.n, { prefix = it.prefix, float = false, format = HubState.formatNumber })
				Motion.bump(cell, 0.18)
			end)
		else
			cell.Position = slot
			cell.Size = UDim2.fromOffset(P, P)
			nums[k].Text = it.prefix .. HubState.formatNumber(it.n)
		end
		-- 後ろの光がゆっくり息をする
		local glow = cell:FindFirstChild("orb") :: ImageLabel
		if glow then
			TweenService:Create(
				glow,
				TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ ImageTransparency = 0.55, Size = UDim2.fromOffset(P + 150, P + 150) }
			):Play()
		end
	end

	local phase = "intro" -- intro → wait → collect
	local function showHint()
		hint.Visible = true
		tween(hint, 0.3, { TextTransparency = 0 })
		TweenService:Create(
			hint,
			TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ TextTransparency = 0.3 }
		):Play()
	end
	local function finishIntro()
		if phase ~= "intro" then
			return
		end
		phase = "wait"
		overlay.BackgroundTransparency = SCRIM
		rays.ImageTransparency = 0.55
		orb.ImageTransparency = 0.45
		ribbon.Position = UDim2.new(0.5, 0, 0, top)
		for k = 1, n do
			land(k, false)
		end
		showHint()
	end
	local function collect()
		if phase ~= "wait" then
			return
		end
		phase = "collect"
		if o.onCollect then
			o.onCollect()
		end
		tween(overlay, TIME.collect, { BackgroundTransparency = 1 })
		tween(rays, TIME.collect, { ImageTransparency = 1 })
		tween(orb, TIME.collect, { ImageTransparency = 1 })
		tween(ribbon, 0.35, { Position = UDim2.new(0.5, 0, 0, -140) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		hint.Visible = false
		catcher.Active = false
		overlay.Active = false
		for k, it in items do
			task.delay((k - 1) * 0.09, function()
				if not alive then
					return
				end
				local cell = cells[k]
				local well = cell:FindFirstChild("Well") :: Frame?
				if well then
					well.Visible = false
				end
				local glow = cell:FindFirstChild("orb") :: ImageLabel?
				if glow then
					glow.Visible = false
				end
				local target = if it.to then it.to() else nil
				if target and not target.Visible then
					target = nil -- 見えていない行き先（受け取る物がないときの Post など）へは飛ばさない
				end
				if target and target.Parent and it.image == nil then
					-- 絵がない物は印のまま飛ぶ
					local fromPos = Motion.center(pics[k])
					cell.Visible = false
					Motion.fly({
						from = fromPos,
						to = target,
						icon = it.icon,
						size = P,
						endSize = 40,
						arc = 120,
						onArrive = it.onArrive,
					})
				elseif target and target.Parent then
					local visual: ImageLabel = new("ImageLabel", {
						Image = it.image or "",
						BackgroundTransparency = 1,
						ScaleType = Enum.ScaleType.Fit,
						Size = UDim2.fromOffset(P, P),
						ZIndex = 830,
					})
					local fromPos = Motion.center(pics[k])
					cell.Visible = false
					Motion.fly({
						from = fromPos,
						to = target,
						visual = visual,
						size = P,
						endSize = 40,
						arc = 120,
						onArrive = it.onArrive,
					})
				else
					tween(cell, 0.3, { Size = UDim2.fromOffset(P * 0.2, P * 0.2) })
					tween(pics[k], 0.3, { ImageTransparency = 1 })
					if it.onArrive then
						task.delay(0.3, it.onArrive)
					end
				end
			end)
		end
		task.delay(TIME.collect + 0.09 * n + 0.1, function()
			cleanup()
			if o.onDone then
				o.onDone()
			end
		end)
	end
	catcher.Activated:Connect(function()
		if phase == "intro" then
			finishIntro()
		else
			collect()
		end
	end)
	local padConn = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonA then
			if phase == "intro" then
				finishIntro()
			else
				collect()
			end
		end
	end)
	overlay.Destroying:Connect(function()
		padConn:Disconnect()
		conn:Disconnect()
	end)

	-- 開くときの動き
	tween(overlay, TIME.scrim, { BackgroundTransparency = SCRIM })
	tween(rays, 0.5, { ImageTransparency = 0.55 })
	tween(orb, 0.5, { ImageTransparency = 0.45 })
	task.delay(0.15, function()
		if phase == "intro" then
			tween(ribbon, TIME.banner, { Position = UDim2.new(0.5, 0, 0, top) }, Enum.EasingStyle.Back)
		end
	end)
	task.delay(0.5, function()
		if alive then
			tween(shineGrad, 0.9, { Offset = Vector2.new(1.2, 0) }, Enum.EasingStyle.Sine)
		end
	end)
	for k = 1, n do
		task.delay(TIME.first + (k - 1) * TIME.each, function()
			if alive and phase == "intro" then
				land(k, true)
			end
		end)
	end
	task.delay(TIME.first + n * TIME.each + 0.4, function()
		if alive and phase == "intro" then
			phase = "wait"
			showHint()
		end
	end)
end

return RewardBurst
