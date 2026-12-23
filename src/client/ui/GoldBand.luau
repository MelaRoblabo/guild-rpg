--!strict
-- 所持ゴールドの札（D-308・D-327・D-365）。ゲーム全体でこの札は1つだけ。メイン画面も重ねた画面も同じ札を使い回す。
--   - 置き場所：Roblox の上の帯の右端（メイン画面の右上の列と同じ高さ・大きさ）。すべての画面の上に出す。
--     メイン画面の右上の列には、札と同じ幅の空き（GoldBand.slot）を置いて、ほかのボタンを左へ並べる。
--   - 見せる・隠す：いちばん上の画面が noGold（3D・演出の画面）なら隠す。それ以外はいつも出す（Nav の変化で決める）。
--   - 数：増えたときは数え上がって弾む（D-269・D-355）。獲得の演出で飛んでいる間は前の数のまま（HubState.held）、
--     着くまで引いて見せる分もある（HubState.heldBack）。減ったときは金色にして減った額を浮かべる（D-327 ②）。
--   - 触るとショップ（S-60、D-213 ②）。
--   画面ごとにゴールドの札を作らない。数え方・見た目を変えるときはこのファイルだけを直す。

local GuiService = game:GetService("GuiService")

local Components = require("./Components")
local HubState = require("../hub/HubState")
local HubVeil = require("../hub/HubVeil")
local Motion = require("./Motion")
local Nav = require("./Nav")
local Root = require("./Root")
local Session = require("../Session")
local Tokens = require("./Tokens")

local C = Tokens.color

-- 見せ方の値（ゲームの数値ではない）
local BUTTON = 44 -- 上の帯のボタンの画面の大きさ（Roblox の帯のボタンと同じ）
local RIGHT = 16 -- 画面の右の端からの画面の px
local DROP = 8 -- 帯の真ん中から下げる画面の px（D-338）
local Z = 700 -- 重ねた画面（Nav の層）より上、獲得の演出（RewardBurst 800）より下

local GoldBand = {}

local chip: Frame? = nil
-- 札を包む枠。札の中身は基準の単位（高さ Tokens.size.chipH）で作ってあるので、この枠の UIScale で
-- 帯のボタンと同じ画面の大きさ（BUTTON px）に縮め・伸ばす。札そのものの UIScale は弾む動き（Motion.bump）が使う
local holder: Frame? = nil
local fit: UIScale? = nil
local label: TextLabel? = nil
local shown: number? = nil -- 札に出している数（数え上がりの起点）
local slots: { Frame } = {}

-- 上の帯に合わせた大きさと位置（基準の単位）。メイン画面の右上の列も同じ値で置く
export type Metrics = { scale: number, button: number, centerY: number, right: number }
function GoldBand.metrics(): Metrics
	local scale = math.max(Root.frame.scale, 0.01)
	local inset = GuiService.TopbarInset
	local barH = if inset.Height > 0 then inset.Height else 58
	return {
		scale = scale,
		button = BUTTON / scale,
		centerY = (inset.Min.Y + barH / 2 + DROP) / scale,
		right = RIGHT / scale,
	}
end

local function fitSlots()
	local c = chip
	if c == nil then
		return
	end
	local m = GoldBand.metrics()
	local w = c.AbsoluteSize.X / m.scale
	for _, s in slots do
		s.Size = UDim2.fromOffset(w, m.button)
	end
end

-- 札の幅を中身（アイコン＋数）から決め直す。自動の幅（fitWidth）は、隠れている間に数が変わったときや
-- 書体の読み込みが遅れたときに古い幅のまま残り、数が枠からはみ出すことがあった（PC）。
-- 語の TextBounds（確実に今の文字の幅）と並べ方の中身の幅の大きい方で決める
local function fitChip()
	local c, l = chip, label
	if c == nil or l == nil then
		return
	end
	local row = c:FindFirstChild("Row") :: Frame?
	local list = row and row:FindFirstChildOfClass("UIListLayout")
	local pad = row and row:FindFirstChildOfClass("UIPadding")
	if row == nil or list == nil or row.AbsoluteSize.Y <= 0 or row.Size.Y.Offset <= 0 then
		return
	end
	local k = row.AbsoluteSize.Y / row.Size.Y.Offset -- 画面の縮尺
	local padX = if pad then pad.PaddingLeft.Offset + pad.PaddingRight.Offset else 0
	local items, count = 0, 0
	for _, d in row:GetChildren() do
		if d:IsA("GuiObject") and d.Visible then
			count += 1
			if d == l then
				items += math.max(l.TextBounds.X, l.AbsoluteSize.X / k)
			else
				items += d.AbsoluteSize.X / k
			end
		end
	end
	local gaps = math.max(0, count - 1) * list.Padding.Offset
	local w = math.ceil(math.max(items + gaps, list.AbsoluteContentSize.X / k) + padX)
	if c.Size.X.Offset < w then
		c.Size = UDim2.new(0, w, c.Size.Y.Scale, c.Size.Y.Offset)
	end
end

local function place()
	local c, h, f = chip, holder, fit
	if c == nil or h == nil or f == nil then
		return
	end
	local m = GoldBand.metrics()
	-- 札の高さは基準の chipH のまま、枠の UIScale で画面の BUTTON px にそろえる
	-- （前は札の高さだけを帯に合わせていて、中の列は chipH のままだった。大きな画面では列が札より大きくなり、
	--   札が帯の下へはみ出してずれて見えた）
	c.Size = UDim2.fromOffset(0, Tokens.size.chipH)
	f.Scale = m.button / Tokens.size.chipH
	h.Position = UDim2.new(1, -m.right, 0, m.centerY - m.button / 2)
	task.defer(fitChip)
	fitSlots()
end

-- 今の所持金を札に出す（数の変化と、獲得の演出の「止める・引く」を反映する）
function GoldBand.refresh()
	local l = label
	local view = Session.view
	if l == nil or view == nil then
		return
	end
	local gold = view.gold or 0
	local held = HubState.held.gold
	local back = HubState.heldBack.gold
	if held and back then
		-- 着くまで増えた分を引いた数を見せ、着いたら数え上がる
		shown = math.max(0, gold - back)
		l.Text = HubState.formatNumber(shown :: number)
		return
	end
	if held then
		return -- 獲得の演出で飛んでいる間は前の数のまま（着いたら数え上がる：D-356）
	end
	local from = shown
	shown = gold
	if from == nil then
		l.Text = HubState.formatNumber(gold)
	elseif gold > from then
		Motion.countUp(l, from, gold, { float = false, format = HubState.formatNumber })
		Motion.bump(chip :: Frame, 0.12)
	elseif gold < from then
		-- 使った直後：金色にして減った額を浮かべる（D-327 ②）
		l.TextColor3 = C.numHi
		Motion.floatText(chip :: Frame, "−" .. HubState.formatNumber(from - gold), C.warnDark)
		Motion.countUp(l, from, gold, { float = false, format = HubState.formatNumber })
		task.delay(1.5, function()
			if l.Parent then
				l.TextColor3 = C.inkLight
			end
		end)
	end
end

-- いちばん上の画面に合わせて出す・隠す
local function updateVisible()
	local c = chip
	if c then
		c.Visible = not Nav.topNoGold() and not HubVeil.on()
		if holder then
			(holder :: Frame).Visible = c.Visible
		end
		if c.Visible then
			task.defer(fitChip) -- 隠れている間に数が変わっていても、見せた時に幅を合わせ直す
		end
	end
end

-- 札を作る（メイン画面ができたときに1回だけ呼ぶ。2回目以降は何もしない）
function GoldBand.mount()
	if chip then
		return
	end
	local view = Session.view
	local start = if view then view.gold or 0 else 0
	local c = Components.chip(Components.icon.coin, HubState.formatNumber(start))
	c.Name = "GoldBand" -- 獲得の演出でゴールドが飛ぶ先（ui/RewardBurst.hubTarget("Gold")）
	c.ZIndex = Z
	Components.zAll(c, Z + 1) -- 下地の部品は一段下（D-395）
	for _, d in c:GetDescendants() do
		if d:IsA("TextLabel") and d.Text == HubState.formatNumber(start) then
			label = d
		end
	end
	-- 札の中に全面のボタンを置くと自動の幅が伸びるので、札そのものの入力で開く
	c.Active = true
	c.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and Nav.topId() ~= "Shop" then
			Nav.open("Shop")
		end
	end)
	local h = Instance.new("Frame")
	h.AutoLocalize = false
	h.Name = "GoldBandHolder" -- Screen.hideBelow がこの名前の物を隠さない（変えるときは KEEP も直す）
	h.BackgroundTransparency = 1
	h.AnchorPoint = Vector2.new(1, 0) -- UIScale は AnchorPoint を中心に縮むので、右上を止めたまま大きさが変わる
	h.AutomaticSize = Enum.AutomaticSize.XY
	h.Size = UDim2.fromOffset(0, 0)
	h.ZIndex = Z
	local f = Instance.new("UIScale")
	f.Parent = h
	c.Parent = h
	h.Parent = Root.canvas
	holder = h
	fit = f
	chip = c
	shown = nil
	GoldBand.refresh()
	place()
	updateVisible()
	c:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSlots)
	local l = label
	if l then
		l:GetPropertyChangedSignal("TextBounds"):Connect(fitChip)
	end
	Root.changed:connect(place)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	Session.changed:connect(GoldBand.refresh)
	Nav.changed:connect(updateVisible)
	HubVeil.lifted:connect(updateVisible)
end

-- メイン画面の右上の列に置く空き（札と同じ幅。ほかのボタンを札の左へ並べるため）
function GoldBand.slot(): Frame
	local s = Instance.new("Frame")
	s.Name = "GoldSlot"
	s.BackgroundTransparency = 1
	table.insert(slots, s)
	s.Destroying:Connect(function()
		local i = table.find(slots, s)
		if i then
			table.remove(slots, i)
		end
	end)
	fitSlots()
	return s
end

-- 札そのもの（獲得の演出の飛ぶ先。まだ作っていなければ nil）
function GoldBand.chip(): Frame?
	return chip
end

return GoldBand
