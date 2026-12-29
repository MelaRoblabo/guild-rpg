--!strict
-- 画面の重ね方（D-134・D-222）。NavStack（純粋）の上に、見た目と入力をつなぐ。
--   - 画面は register(id, build) で登録し、open / replace / close / home で動かす。
--   - 重ねた画面の後ろには暗幕（約75%：D-222 ⑪）。画面ごとに暗幕の濃さを変えられる（D-225 ③）。
--   - ゲームパッドの B・キーボードの Esc で一段閉じる（D-139・D-222）。

local ContextActionService = game:GetService("ContextActionService")

local Create = require("./Create")
local NavStack = require("./NavStack")
local Root = require("./Root")
local Signal = require("./Signal")
local Tokens = require("./Tokens")

local Nav = {}

-- 画面を開いた・閉じたとき（いちばん上の画面が変わったとき）。所持金の札の出し入れ（ui/GoldBand）が聞く
Nav.changed = Signal.new() :: Signal.Signal<string?>

export type Api = {
	close: () -> (),
	replace: (id: string, params: any?) -> (),
	open: (id: string, params: any?) -> (),
	home: () -> (),
}
-- passThrough：画面の外（暗幕）を押しても下へ通す（3D マップのカメラを動かせるように：D-270）
-- locked：B・Esc で閉じない（転生の途中：D-323。画面の中のボタンからは閉じられる）
-- noGold：右上の所持金の札（ui/GoldBand）を隠す（3D・演出の画面だけ：D-365）
export type Built = {
	frame: GuiObject,
	scrim: number?,
	destroy: (() -> ())?,
	passThrough: boolean?,
	locked: boolean?,
	noGold: boolean?,
	-- Robux で品を買えたら、この画面を作り直す（開いたときの品の数で「買う」ボタンを出している画面。
	-- 作り直さないと、買えた品を使えず「買う」ボタンのままになる）
	refreshOnPurchase: boolean?,
}
export type Builder = (params: any?, api: Api) -> Built

local builders: { [string]: Builder } = {}
local stack = NavStack.new()
local layers: { { holder: Frame, built: Built } } = {}

local api: Api

local function destroyLayer(layer: { holder: Frame, built: Built })
	if layer.built.destroy then
		layer.built.destroy()
	end
	layer.holder:Destroy()
end

-- 画面いっぱいの暗幕・背景を、端末の欠け（切り欠き・角）の外まで広げる。
-- GUI は欠けを避けた範囲（Root の ScreenInsets）に置くので、暗幕も背景もその範囲で切れて見えた（iPhone 11 の左右）。
-- 押せる物と中身の位置は変えず、背景の色だけを外へ伸ばした下地（Bleed）に移す。背景の絵は絵ごと伸ばす
local BLEED = 240 -- 外へ伸ばす量（基準の単位。欠けの幅より十分大きい見た目の値）

local function isFull(g: GuiObject): boolean
	return g.Size == UDim2.fromScale(1, 1) and g.Position == UDim2.new() and g.AnchorPoint == Vector2.zero
end

-- 親から層（holder）までが、すべて画面いっぱいの枠か（自分は含めない）
local function parentFull(g: GuiObject, holder: GuiObject): boolean
	local x: Instance? = g.Parent
	while x and x ~= holder do
		if not x:IsA("GuiObject") or not isFull(x) or x:IsA("CanvasGroup") or (x :: GuiObject).ClipsDescendants then
			return false
		end
		x = x.Parent
	end
	return x == holder
end

-- 画面の端に接している辺（左・右・上・下）。上の帯の下から始まる机の面なども、接している辺だけ伸ばす
type Sides = { l: boolean, r: boolean, t: boolean, b: boolean }
local function sidesOf(g: GuiObject): Sides?
	local p, s, a = g.Position, g.Size, g.AnchorPoint
	-- 基準点（AnchorPoint）を引いた左上の位置と、右下の位置（親に対する割合と基準の単位）
	local function near(x: number, y: number): boolean
		return math.abs(x - y) < 0.001
	end
	local lS, lO = p.X.Scale - a.X * s.X.Scale, p.X.Offset - a.X * s.X.Offset
	local tS, tO = p.Y.Scale - a.Y * s.Y.Scale, p.Y.Offset - a.Y * s.Y.Offset
	local sides = {
		l = near(lS, 0) and near(lO, 0),
		r = near(lS + s.X.Scale, 1) and near(lO + s.X.Offset, 0),
		t = near(tS, 0) and near(tO, 0),
		b = near(tS + s.Y.Scale, 1) and near(tO + s.Y.Offset, 0),
	}
	-- 横いっぱい、または縦いっぱいの枠だけ（角の小さな札などは伸ばさない）
	if not ((sides.l and sides.r) or (sides.t and sides.b)) then
		return nil
	end
	return sides
end

local function bleed(g: GuiObject, sides: Sides)
	if g:GetAttribute("Bled") or g:IsA("ScrollingFrame") or g:IsA("CanvasGroup") or g.ClipsDescendants then
		return
	end
	local all = sides.l and sides.r and sides.t and sides.b
	if g:IsA("ImageLabel") and g.ScaleType == Enum.ScaleType.Crop and all then
		-- 背景の絵：絵ごと外へ伸ばす（中は暗い膜だけ）
		g:SetAttribute("Bled", true)
		g.Position = UDim2.fromOffset(-BLEED, -BLEED)
		g.Size = UDim2.new(1, BLEED * 2, 1, BLEED * 2)
		return
	end
	if g:IsA("ImageLabel") or g:IsA("ImageButton") then
		return
	end
	-- 枠の地は触らず、枠の外の接している辺に同じ色の帯を足す（地の透明度を動かす演出もそのまま効く）
	g:SetAttribute("Bled", true)
	local grad = g:FindFirstChildOfClass("UIGradient")
	local strips: { Frame } = {}
	-- 左右の帯は枠と同じ高さ（上下の帯のぶんは含めない）にして、縦のグラデーションの位置を枠とそろえる。
	-- 上下の帯（と四隅）はグラデーションの端の色の一色で塗る。上下の帯は、接している横の辺のぶんだけ外へ伸ばす
	local padL = if sides.l then BLEED else 0
	local padR = if sides.r then BLEED else 0
	local rects: { { any } } = {}
	if sides.l then
		table.insert(rects, { UDim2.fromOffset(-BLEED, 0), UDim2.new(0, BLEED, 1, 0), 0 })
	end
	if sides.r then
		table.insert(rects, { UDim2.fromScale(1, 0), UDim2.new(0, BLEED, 1, 0), 0 })
	end
	if sides.t then
		table.insert(rects, { UDim2.fromOffset(-padL, -BLEED), UDim2.new(1, padL + padR, 0, BLEED), 1 })
	end
	if sides.b then
		table.insert(rects, { UDim2.new(0, -padL, 1, 0), UDim2.new(1, padL + padR, 0, BLEED), -1 })
	end
	for _, r in rects do
		local f: Frame = Create.new("Frame", {
			Name = "Bleed",
			BorderSizePixel = 0,
			Position = r[1],
			Size = r[2],
			ZIndex = -100,
		})
		if grad then
			local gc = grad:Clone()
			-- 帯がグラデーションの向きの先にあるときは、その端の色・透明度の一色で塗る
			local rot = grad.Rotation % 360
			local vertical = rot == 90 or rot == 270
			local horizontal = rot == 0 or rot == 180
			local edge: number? = nil -- 1＝始まりの端、-1＝終わりの端
			if vertical and r[3] ~= 0 then
				edge = if rot == 90 then r[3] else -r[3]
			elseif horizontal and r[3] == 0 then
				local isLeft = r[1].X.Scale == 0
				edge = if (rot == 0) == isLeft then 1 else -1
			end
			if edge then
				local ks, ts = grad.Color.Keypoints, grad.Transparency.Keypoints
				gc.Color = ColorSequence.new(if edge == 1 then ks[1].Value else ks[#ks].Value)
				gc.Transparency = NumberSequence.new(if edge == 1 then ts[1].Value else ts[#ts].Value)
			end
			gc.Parent = f
		end
		f.Parent = g
		table.insert(strips, f)
	end
	local function sync()
		for _, f in strips do
			f.BackgroundColor3 = g.BackgroundColor3
			f.BackgroundTransparency = g.BackgroundTransparency
			f.Visible = g.Visible
		end
	end
	g:GetPropertyChangedSignal("BackgroundTransparency"):Connect(sync)
	g:GetPropertyChangedSignal("BackgroundColor3"):Connect(sync)
	g:GetPropertyChangedSignal("Visible"):Connect(sync)
	sync()
end

local ALL: Sides = { l = true, r = true, t = true, b = true }

local function bleedAll(holder: Frame)
	bleed(holder, ALL)
	local function check(d: Instance)
		if d:IsA("GuiObject") and d.Name ~= "Bleed" and parentFull(d, holder) then
			local sides = sidesOf(d)
			if sides then
				bleed(d, sides)
			end
		end
	end
	for _, d in holder:GetDescendants() do
		check(d)
	end
	holder.DescendantAdded:Connect(function(d)
		task.defer(check, d) -- 大きさ・位置は親に入れたあとに決まることがある
	end)
end

local function makeLayer(id: string, params: any?): { holder: Frame, built: Built }
	local build = builders[id]
	assert(build, "画面が登録されていない: " .. id)
	local built = build(params, api)
	local scrim = built.scrim or Tokens.transparency.scrim
	local holder: Frame = Create.new("Frame", {
		Name = "Layer_" .. id,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Tokens.color.scrim,
		BackgroundTransparency = scrim,
		ZIndex = 10 + #layers * 10,
		Active = not built.passThrough, -- 下の画面を押せないようにする（3D マップの面は通す）
		Parent = Root.canvas,
	})
	if not built.passThrough then
		-- 下の画面を押せないようにする受け皿（Frame の Active は 3D への入力しか止めず、下の画面のボタンには届いてしまう）。
		-- 画面の中身より下に置くので、画面のボタンはそのまま押せる
		Create.new("TextButton", {
			Name = "Blocker",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Parent = holder,
		})
	end
	built.frame.Parent = holder
	bleedAll(holder)
	return { holder = holder, built = built }
end

-- 画面を組み立てて重ねる。組み立てに失敗したら、段数の数え（stack）も元に戻してからエラーにする。
-- 戻さないと「開いていない画面」が残り、3回失敗したあとはどの画面も開けなくなる（2026-12-29 の本番のエラー）
local function pushLayer(id: string, params: any?)
	local ok, result = xpcall(makeLayer, function(err)
		return `{err}\n{debug.traceback()}`
	end, id, params)
	if not ok then
		stack:pop()
		Nav.changed:fire(Nav.topId())
		error(result, 0)
	end
	table.insert(layers, result :: any)
end

function Nav.register(id: string, build: Builder)
	builders[id] = build
end

-- 画面を開く前の見張り（チュートリアル中に今の章で使わない入口を止める：D-375）。false を返すと開かない。
-- 止めたときの理由の吹き出しは見張りの側で出す
-- 面が開く・閉じる音（D-393）。Sfx は Session を読むので、鳴らすときに読み込む
local function sfx(key: string)
	local Sfx = require("../audio/Sfx") :: any
	Sfx.play(key)
end

-- 開いたときの共通の動き（ui/RichOpen）。部品の側から読み込みが回らないよう、使うときに読み込む
local function enter(id: string)
	local top = layers[#layers]
	if top and top.built.frame.Parent then
		local RichOpen = require("./RichOpen") :: any
		RichOpen.play(id, top.built.frame)
	end
end

Nav.guard = nil :: ((id: string, params: any?) -> boolean)?

function Nav.open(id: string, params: any?)
	local guard = Nav.guard
	if guard and not guard(id, params) then
		return
	end
	local pushedOut = stack:push(id, params)
	if pushedOut then
		destroyLayer(table.remove(layers, 1) :: any)
	end
	pushLayer(id, params)
	enter(id)
	sfx("ui_open_panel")
	Nav.changed:fire(Nav.topId())
end

function Nav.replace(id: string, params: any?)
	local was = Nav.topId()
	stack:replace(id, params)
	local top = table.remove(layers)
	if top then
		destroyLayer(top)
	end
	pushLayer(id, params)
	if was ~= id then -- 同じ画面の作り直しでは動かさない
		enter(id)
	end
	Nav.changed:fire(Nav.topId())
end

-- 品を買えたとき（shop/Offer）：いちばん上の画面が refreshOnPurchase なら、同じ引数で作り直す
function Nav.refreshOnPurchase()
	local top = layers[#layers]
	local entry = stack.entries[#stack.entries]
	if top == nil or entry == nil or not top.built.refreshOnPurchase then
		return
	end
	table.remove(layers)
	destroyLayer(top)
	pushLayer(entry.id, entry.params)
end

function Nav.close()
	if stack:pop() then
		local top = table.remove(layers)
		if top then
			destroyLayer(top)
		end
		sfx("ui_close_panel")
		Nav.changed:fire(Nav.topId())
	end
end

function Nav.home()
	stack:home()
	while #layers > 0 do
		destroyLayer(table.remove(layers) :: any)
	end
	Nav.changed:fire(nil)
end

function Nav.depth(): number
	return stack:depth()
end

-- その画面が重なりのどこかに開いているか（BGM のギルドの曲：D-392）
function Nav.has(id: string): boolean
	for _, e in stack.entries do
		if e.id == id then
			return true
		end
	end
	return false
end

-- いちばん上の画面の id（なければ nil）
function Nav.topId(): string?
	local top = stack:top()
	return if top then top.id else nil
end

-- いちばん上の画面が、下（3D マップ）へ入力を通す面か（パーティ・ダンジョンの面：D-270）
function Nav.topPassThrough(): boolean
	local top = layers[#layers]
	return top ~= nil and top.built.passThrough == true
end

-- いちばん上の画面が、所持金の札を隠す画面か（D-365）
function Nav.topNoGold(): boolean
	local top = layers[#layers]
	return top ~= nil and top.built.noGold == true
end

api = {
	close = Nav.close,
	replace = Nav.replace,
	open = Nav.open,
	home = Nav.home,
}

ContextActionService:BindAction("GuildUIClose", function(_, state)
	if state == Enum.UserInputState.Begin and stack:depth() > 0 then
		local top = layers[#layers]
		if not (top and top.built.locked) then
			Nav.close()
		end
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.ButtonB, Enum.KeyCode.Escape)

return Nav
