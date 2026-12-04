--!strict
-- 誘導の輪と指（D-244 ①・D-124・D-162 ③）。今押す所を琥珀の輪が約1秒で脈打つ形で光らせ、指で示す。
--   どこを光らせるかは、チュートリアルの進行（tutorial/TutorialFlow：D-372）が章と行から決める。
--   鍵：wagon（馬車）・go（Go）・chests／openAll（帰還の宝箱・Open All）・equip（Equip）・
--       guild（下メニューのギルド）・hire（ギルドの Hire）・addParty（雇った人の Add to Party）・quests（右上の Quests）。
--   D-244 ① の6段の誘導（settings.guideStep）はチュートリアルに置き換えた。SetGuideStep はもう送らない。
--   光るのは同時に1つだけ。ほかの所は暗くしない。

local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Create = require("../ui/Create")
local Interrupts = require("../tutorial/Interrupts")
local Nav = require("../ui/Nav")
local Signal = require("../ui/Signal")
local Tokens = require("../ui/Tokens")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local Guide = {}

Guide.changed = Signal.new() :: Signal.Signal<boolean>

-- 進行役（TutorialFlow）は World3D を通して Guide を読むので、循環しないよう後から差し込む
local flow: any = nil
function Guide.setFlow(f: any)
	flow = f
end

-- ログインボーナスのカレンダーを出してよいか（D-289・D-378：チュートリアルの後）
function Guide.calendarReady(): boolean
	return Interrupts.allowed("calendar")
end

function Guide.is(key: string): boolean
	return flow ~= nil and flow.guideIs(key)
end

-- その段が済んだ
function Guide.done(key: string)
	if flow then
		flow.guideDone(key)
	end
	Guide.changed:fire(true)
end

function Guide.mount() end

local Root = require("../ui/Root")

-- 誘導の指（D-258 の絵は下を指す。上を指すときは 180 度回す）。絵が読めないときは記号
local function makeFinger(pointDown: boolean?): GuiObject
	local img = Art.ui("pointer")
	if img then
		return new("ImageLabel", {
			Name = "GuideFinger",
			Image = img,
			ImageColor3 = C.rewardGlow, -- 輪の琥珀より明るい黄で目立たせる
			BackgroundTransparency = 1,
			Rotation = if pointDown then 0 else 180,
			Size = UDim2.fromOffset(64, 64),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 61,
		})
	end
	return new("TextLabel", {
		Name = "GuideFinger",
		Text = if pointDown then "👇" else "👆",
		TextSize = 56,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(64, 64),
		ZIndex = 61,
	})
end

local function pulse(stroke: UIStroke)
	local info = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	TweenService:Create(stroke, info, { Thickness = 7, Transparency = 0.15 }):Play()
end

-- target に光る輪と指を付ける／外す。radius は輪の角の丸み（ボタンの角に合わせる）。
-- above：指を上から下へ向けて出す（画面の下端のボタン用）
-- 中を並べる仕組み（UIListLayout など）を持つボタン用：輪と指を動きの層に置き、毎フレーム target に合わせる
-- （target の子にすると並びに入ってボタンが伸びる）
local RunService = game:GetService("RunService")
local floating: { [GuiObject]: { ring: Frame, finger: GuiObject, conn: RBXScriptConnection } } = {}

local function unfloat(target: GuiObject)
	local o = floating[target]
	if o then
		o.conn:Disconnect()
		o.ring:Destroy()
		o.finger:Destroy()
		floating[target] = nil
	end
end

local function markFloating(target: GuiObject, on: boolean, radius: number?, above: boolean?)
	if not on then
		unfloat(target)
		return
	end
	if floating[target] then
		return
	end
	local layer = Root.canvas:FindFirstChild("MotionLayer") or Root.canvas
	local ring: Frame = new("Frame", {
		Name = "GuideGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 60,
		[CHILDREN] = {
			new("UICorner", { CornerRadius = UDim.new(0, (radius or 18) + 7) }),
		},
		Parent = layer,
	})
	local stroke: UIStroke = new("UIStroke", {
		Color = C.selAmber,
		Thickness = 4,
		Transparency = 0.35,
		Parent = ring,
	})
	pulse(stroke)
	local f = makeFinger(above)
	f.AnchorPoint = Vector2.new(0.5, if above then 1 else 0)
	f.Parent = layer
	local conn = RunService.RenderStepped:Connect(function()
		if target.Parent == nil then
			unfloat(target)
			return
		end
		local scale = math.max(Root.frame.scale, 0.01)
		local rel = (target.AbsolutePosition - Root.canvas.AbsolutePosition) / scale
		local size = target.AbsoluteSize / scale
		-- 上に別の画面が重なっている間は出さない（target のある画面がいちばん上のときだけ）
		-- （一覧の ScrollingFrame の中にもあるので、型を問わず親をたどる）
		local holder: Instance? = target.Parent
		while holder and holder ~= Root.canvas and string.sub(holder.Name, 1, 6) ~= "Layer_" do
			holder = holder.Parent
		end
		if holder == Root.canvas then
			holder = nil
		end
		local top = Nav.topId()
		local onTop = if holder then holder.Name == "Layer_" .. tostring(top) else top == nil
		local shown = onTop and target.Visible and target.AbsoluteSize.X > 0
		ring.Visible = shown
		f.Visible = shown
		ring.Position = UDim2.fromOffset(rel.X + size.X / 2, rel.Y + size.Y / 2)
		ring.Size = UDim2.fromOffset(size.X + 14, size.Y + 14)
		local bob = (math.sin(os.clock() * 7) + 1) * 6
		if above then
			f.Position = UDim2.fromOffset(rel.X + size.X * 0.75, rel.Y - 6 + bob)
		else
			f.Position = UDim2.fromOffset(rel.X + size.X * 0.75, rel.Y + size.Y + 6 - bob)
		end
	end)
	floating[target] = { ring = ring, finger = f, conn = conn }
end

-- まだ画面に付いていない target（画面を組み立てている途中）への印は、付いてから決める（浮かせるかを親で決めるため）
local pending: { [GuiObject]: number } = setmetatable({}, { __mode = "k" }) :: any
local pendingSerial = 0

function Guide.mark(target: GuiObject?, on: boolean, radius: number?, above: boolean?)
	if target == nil then
		return
	end
	pendingSerial += 1
	local my = pendingSerial
	pending[target] = my
	if on and not target:IsDescendantOf(Root.canvas) then
		task.spawn(function()
			for _ = 1, 30 do -- 約0.5秒まで待つ
				task.wait()
				if pending[target] ~= my then
					return
				end
				if target:IsDescendantOf(Root.canvas) then
					Guide.mark(target, true, radius, above)
					return
				end
			end
		end)
		return
	end
	-- 動きの層に浮かせるもの：
	--   ・中を並べる仕組みを持つボタン（子にすると並びに入って伸びる）
	--   ・画面（Nav の層）の中のボタン：一覧の枠で指が切れないように。上に別の画面が開いたら隠れるように
	--     （例：着せる人を選ぶ窓の行。開封の画面の Equip の指が窓の上に残らない）
	local inScreen = false
	local a = target.Parent
	while a and a ~= Root.canvas do
		if string.sub(a.Name, 1, 6) == "Layer_" then
			inScreen = true
			break
		end
		a = a.Parent
	end
	if inScreen or target:FindFirstChildWhichIsA("UIGridStyleLayout") then
		if on and flow and flow.guideIs("equip") then
			flow.equipMarked()
		end
		markFloating(target, on, radius, above)
		return
	end
	local glow = target:FindFirstChild("GuideGlow")
	local finger = target:FindFirstChild("GuideFinger")
	if not on then
		if glow then
			glow:Destroy()
		end
		if finger then
			finger:Destroy()
		end
		return
	end
	if glow then
		return
	end
	if flow and flow.guideIs("equip") then
		flow.equipMarked() -- 4章の行は Equip が光ってから出す
	end
	local ring: Frame = new("Frame", {
		Name = "GuideGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 14, 1, 14),
		BackgroundTransparency = 1,
		ZIndex = 0, -- ボタンの後ろ（上に重ねると押せなくなる）。一回り大きいので縁は見える
		[CHILDREN] = {
			new("UICorner", { CornerRadius = UDim.new(0, (radius or 18) + 7) }),
		},
		Parent = target,
	})
	local stroke: UIStroke = new("UIStroke", {
		Color = C.selAmber,
		Thickness = 4,
		Transparency = 0.35,
		Parent = ring,
	})
	pulse(stroke)
	-- 指（初回の誘導の間だけ。D-258 の誘導の指の絵。上に置くときは下を、下に置くときは上を指す）
	local from = if above then UDim2.new(0.75, 0, 0, -6) else UDim2.new(0.75, 0, 1, 6)
	local to = if above then UDim2.new(0.75, 0, 0, 6) else UDim2.new(0.75, 0, 1, -6)
	local f = makeFinger(above)
	f.AnchorPoint = Vector2.new(0.5, if above then 1 else 0)
	f.Position = from
	f.Parent = target
	TweenService:Create(f, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Position = to,
	}):Play()
end

-- 並べる仕組み（UIListLayout）の中のボタン用：輪と指を overlay（並べない面）に置き、target の位置に合わせる。
-- 呼ぶたびに位置を合わせ直す（target の大きさが語で変わるため）。輪は overlay の中で target より奥の ZIndex に置く
local overlays: { [GuiObject]: { ring: Frame, finger: GuiObject } } = {}

function Guide.markOver(target: GuiObject?, on: boolean, radius: number?, overlay: GuiObject, zIndex: number)
	if target == nil then
		return
	end
	local o = overlays[target]
	if not on then
		if o then
			o.ring:Destroy()
			o.finger:Destroy()
			overlays[target] = nil
		end
		return
	end
	if o == nil then
		local ring: Frame = new("Frame", {
			Name = "GuideGlow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
			[CHILDREN] = {
				new("UICorner", { CornerRadius = UDim.new(0, (radius or 18) + 7) }),
			},
			Parent = overlay,
		})
		local stroke: UIStroke = new("UIStroke", {
			Color = C.selAmber,
			Thickness = 4,
			Transparency = 0.35,
			Parent = ring,
		})
		pulse(stroke)
		local f = makeFinger(false)
		f.AnchorPoint = Vector2.new(0.5, 0)
		f.Parent = overlay
		o = { ring = ring, finger = f }
		overlays[target] = o
	end
	assert(o, "輪を作れなかった")
	-- 画面の座標から overlay の中の座標へ（キャンバスは UIScale で縮む）
	local scale = math.max(Root.frame.scale, 0.01)
	local rel = (target.AbsolutePosition - overlay.AbsolutePosition) / scale
	local size = target.AbsoluteSize / scale
	o.ring.Position = UDim2.fromOffset(rel.X + size.X / 2, rel.Y + size.Y / 2)
	o.ring.Size = UDim2.fromOffset(size.X + 14, size.Y + 14)
	-- 指は下から上を指す（揺れは位置を直接動かすので、輪の下の端に置いて小さく上下させる）
	local bob = (math.sin(os.clock() * 7) + 1) * 6
	o.finger.Position = UDim2.fromOffset(rel.X + size.X * 0.75, rel.Y + size.Y + 6 - bob)
end

return Guide
