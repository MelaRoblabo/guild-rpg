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
	return { holder = holder, built = built }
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
	table.insert(layers, makeLayer(id, params))
	sfx("ui_open_panel")
	Nav.changed:fire(Nav.topId())
end

function Nav.replace(id: string, params: any?)
	stack:replace(id, params)
	local top = table.remove(layers)
	if top then
		destroyLayer(top)
	end
	table.insert(layers, makeLayer(id, params))
	Nav.changed:fire(Nav.topId())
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
