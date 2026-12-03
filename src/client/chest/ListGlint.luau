--!strict
-- 開封演出の一覧の段（D-363）。開封の画面（S-31a ChestOpening）の獲得物の一覧で、宝箱のマスが光って開く（3D の舞台へは行かない）。
--   溜め（RISE）：マスの縁が金になり少し明るくなる。マスが左右に揺れながら大きくなる
--   開く：onOpen（呼ぶ側が開いた宝箱の絵に替える）。マスが弾み、光の筋と粒が飛び（Motion.burst）、マスが一瞬白く光り、画面全体が揺れる
--   余韻（HOLD）：縁・色・大きさを戻す
--   終わるまで待つ（約1.3秒）。「点滅を減らす」（D-145）なら揺れ・白い光を出さず、大きさの変化も小さくする。

local TweenService = game:GetService("TweenService")

local Motion = require("../ui/Motion")
local Create = require("../ui/Create")
local Tokens = require("../ui/Tokens")

local C = Tokens.color

-- 画面の動きの秒・大きさ（ゲームの数値ではない。D-269 ⑤：1つ 0.3〜0.6 秒）
local RISE = 0.35 -- 溜め：揺れながら大きくなり、開くまで
local HOLD = 0.95 -- 開いてから次へ進むまで（光の筋と粒・余韻）
local EDGE = 0.25 -- 縁が金になる・戻る秒
local GROW = 1.45 -- 溜めで大きくなる倍率
local POP = 1.8 -- 開いた瞬間の大きさ（そこから戻る）
local SHAKE = 2.5 -- 開いた瞬間の画面全体の揺れ（Motion.shake の強さ）
local LIT = C.ch16:Lerp(C.rewardGlow, 0.25) -- 光っている間のマスの色

local ListGlint = {}

local function tween(o: Instance, t: number, props: { [string]: any })
	TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- cell：宝箱のマス。onOpen：開いた瞬間に呼ぶ（絵を替える）。shakeTarget：揺らす画面
function ListGlint.play(cell: GuiObject, onOpen: () -> (), shakeTarget: GuiObject)
	local reduced = Motion.reduced()
	local stroke = cell:FindFirstChildOfClass("UIStroke")
	local strokeColor = if stroke then stroke.Color else nil
	local strokeWidth = if stroke then stroke.Thickness else nil
	local bg = cell.BackgroundColor3
	local z = cell.ZIndex
	cell.ZIndex = z + 5 -- 大きくなったとき隣のマスの上に出す
	local scale: UIScale = Create.new("UIScale", { Name = "GlintScale", Parent = cell })
	if stroke then
		tween(stroke, EDGE, { Color = C.rewardGlow, Thickness = 4 })
	end
	tween(cell, EDGE, { BackgroundColor3 = LIT })
	tween(scale, RISE, { Scale = if reduced then 1.15 else GROW })
	if not reduced then
		-- 左右に揺れながら大きくなる
		task.spawn(function()
			local t0 = os.clock()
			while cell.Parent and os.clock() - t0 < RISE do
				local k = (os.clock() - t0) / RISE
				cell.Rotation = math.sin(k * math.pi * 5) * 8 * k
				task.wait()
			end
			cell.Rotation = 0
		end)
	end
	task.wait(RISE)
	if cell.Parent == nil then
		return
	end
	onOpen()
	scale.Scale = if reduced then 1.15 else POP
	tween(scale, 0.35, { Scale = 1.1 })
	Motion.burst(cell, C.rewardGlow, cell.AbsoluteSize.X * 1.6)
	if not reduced then
		cell.BackgroundColor3 = C.inkLight -- 一瞬白く光る
		tween(cell, 0.2, { BackgroundColor3 = LIT })
	end
	Motion.shake(shakeTarget, SHAKE) -- 画面全体（「点滅を減らす」なら Motion が半分にする）
	task.wait(HOLD - EDGE)
	if cell.Parent == nil then
		return
	end
	if stroke and strokeColor and strokeWidth then
		tween(stroke, EDGE, { Color = strokeColor, Thickness = strokeWidth })
	end
	tween(cell, EDGE, { BackgroundColor3 = bg })
	tween(scale, EDGE, { Scale = 1 })
	task.wait(EDGE)
	if cell.Parent then
		scale:Destroy()
		cell.ZIndex = z
	end
end

return ListGlint
