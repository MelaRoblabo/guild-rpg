--!strict
-- 3D マップの空気感（D-270）：古い家のテーブルに広げた地図。
--   - 光：窓から差す夕方の低い日差し。Guild UI の茶色に合わせて少しセピア寄り（彩度を少し落とし、暖色を薄く足す）。
--   - 部屋：テーブルのまわりに薄暗い木の部屋（床・壁・天井）を置き、青空を見せない。壁と天井は影を落とさない
--     （窓から日が差しているように、地図には日が当たる）。暖かい靄（Atmosphere）で奥をかすませ、画面の四隅を少し暗くする。
--   - 被写界深度：一眼レフのように、カメラの注目点にピントを合わせ、手前と奥をぼかす（毎フレーム合わせる）。
--   - 埃：注目点のまわりに、光を受けてゆっくり漂う細かい埃。窓からの光の筋。
--   光・色・ブルーム・光の筋・靄・被写界深度の強さ、部屋（Workspace の MapRoom）、埃（Workspace の MapDust）は
--   Studio に置いてあり、そこで直接直す（2026-12-17：実行時に作るのをやめた）。ここでは作らず、上書きもしない。
--   ここで行うのは、毎フレームのピント合わせ（寄るほど浅く）・ろうそくの炎の揺れ・埃を注目点へ動かすこと・
--   画面の四隅を暗くすること・部屋の空気の音だけ。

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MapCamera = require("./MapCamera")
local Sfx = require("../audio/Sfx")

local MapAmbience = {}

-- 被写界深度（ピントは毎フレーム、カメラから注目点までの距離に合わせる）
-- ピントが合う幅（カメラの距離に対する割合）。寄るほど狭くして、ミニチュアを接写したようにぼかす（2026-12-17）
local DOF_RADIUS_FAR = 0.18 -- 引いたとき（距離 DOF_DIST_FAR 以上）
local DOF_RADIUS_NEAR = 0.09 -- 寄ったとき（距離 DOF_DIST_NEAR 以下）
local DOF_DIST_NEAR, DOF_DIST_FAR = 20, 140

-- ろうそくの炎の揺れ（Workspace.MapRoom の中の、属性 Flicker の付いた PointLight。明るさは置いた値が基準）
local FLICKER_SPEED = 2.6 -- 揺れの速さ
local FLICKER_DEPTH = 0.22 -- 明るさの揺れの幅（基準に対する割合）
local FLAME_STRETCH = 0.12 -- 炎の形（縦の長さ）の揺れの幅

-- 周辺減光（画面の端を少し暗く）
local VIGNETTE = 0.55 -- 端の暗さ（0＝なし、1＝真っ黒）
local VIGNETTE_WIDTH = 0.22 -- 暗くなり始める幅（画面に対する割合）

local dof: DepthOfFieldEffect? = nil
local paused = false -- 開封演出（D-321）が光とピントを使う間は、毎フレームの合わせ込みを止める
local dustPart: Part? = nil
local stopAir: (() -> ())? = nil -- 部屋の空気の音（ループ）を止める
type Flame = { light: PointLight, base: number, mesh: SpecialMesh?, scale: Vector3?, seed: number }
local flames: { Flame } = {}

-- 炎を集める（置いた明るさと形を基準に覚える）
local function collectFlames(room: Instance)
	for i, d in room:GetDescendants() do
		if d:IsA("PointLight") and d:GetAttribute("Flicker") then
			local part = d.Parent
			local mesh = if part then part:FindFirstChildOfClass("SpecialMesh") else nil
			table.insert(flames, {
				light = d,
				base = d.Brightness,
				mesh = mesh,
				scale = if mesh then mesh.Scale else nil,
				seed = i * 7.31,
			})
		end
	end
end

-- 画面の四辺を少し暗くする（UI より下に置く）
local function makeVignette()
	local pg = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local old = pg:FindFirstChild("MapVignette")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.AutoLocalize = false -- Roblox の自動翻訳は使わない（D-438）
	gui.Name = "MapVignette"
	gui.IgnoreGuiInset = true
	-- 端末の欠け（切り欠き・角）の外まで描く。欠けを避けた範囲に描くと、欠けの所だけ暗くならず端が明るく見えた（iPhone 11）
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -10
	local edges = {
		{ size = UDim2.fromScale(1, VIGNETTE_WIDTH), pos = UDim2.fromScale(0, 0), rot = 90 },
		{ size = UDim2.fromScale(1, VIGNETTE_WIDTH), pos = UDim2.fromScale(0, 1 - VIGNETTE_WIDTH), rot = -90 },
		{ size = UDim2.fromScale(VIGNETTE_WIDTH, 1), pos = UDim2.fromScale(0, 0), rot = 0 },
		{ size = UDim2.fromScale(VIGNETTE_WIDTH, 1), pos = UDim2.fromScale(1 - VIGNETTE_WIDTH, 0), rot = 180 },
	}
	for i, e in edges do
		local f = Instance.new("Frame")
		f.Name = "Edge" .. i
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(20, 13, 8)
		f.Size = e.size
		f.Position = e.pos
		local g = Instance.new("UIGradient")
		g.Rotation = e.rot
		-- 外側ほど暗く、内側は透明（なめらかに消える）
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - VIGNETTE),
			NumberSequenceKeypoint.new(0.45, 1 - VIGNETTE * 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		f.Parent = gui
	end
	gui.Parent = pg
end

-- 部屋の空気の音（ループ）。地図を出している間ずっと鳴らす
local function startAir()
	if stopAir == nil then
		stopAir = Sfx.loop("map_ambience")
	end
end

-- ピントを地図の注目点でなく、決めた位置に合わせる（ギルドの模型を開いている間）。nil で元に戻す
local pinned: { at: Vector3, radius: number }? = nil
function MapAmbience.pinFocus(at: Vector3?, radius: number?)
	pinned = if at then { at = at, radius = radius or 10 } else nil
end

function MapAmbience.pause(on: boolean)
	paused = on
	-- 開封演出・転生の舞台の間は部屋の空気の音を止め、地図に戻ったら鳴らし直す（Sfx.hush で消えても戻る）
	if on then
		local stop = stopAir
		stopAir = nil
		if stop then
			stop()
		end
	else
		startAir()
	end
end

function MapAmbience.mount(mapPart: BasePart?)
	-- Studio に置いた物を使う。なければ知らせる（作り直さない）
	local d = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if d == nil then
		warn("[MapAmbience] Lighting に DepthOfFieldEffect がない（Studio で置く）")
	end
	dof = d
	local room = Workspace:WaitForChild("MapRoom", 5)
	if room == nil then
		warn("[MapAmbience] Workspace に MapRoom（部屋）がない（Studio で置く）")
	else
		collectFlames(room)
	end
	local found = Workspace:WaitForChild("MapDust", 5) :: Part?
	if found == nil then
		warn("[MapAmbience] Workspace に MapDust（埃）がない（Studio で置く）")
	end
	dustPart = found
	makeVignette()
	local topY = if mapPart then mapPart.Position.Y + mapPart.Size.Y / 2 else 5
	local dustHalf = if found then found.Size.Y / 2 else 0
	startAir()

	RunService.RenderStepped:Connect(function()
		if paused then
			return
		end
		local cam = Workspace.CurrentCamera
		local focus, dist = MapCamera.state()
		local e = dof
		if e and cam then
			-- 注目点にピント（カメラからの実際の距離）
			e.FocusDistance = (cam.CFrame.Position - focus).Magnitude
			local k = math.clamp((dist - DOF_DIST_NEAR) / (DOF_DIST_FAR - DOF_DIST_NEAR), 0, 1)
			e.InFocusRadius = dist * (DOF_RADIUS_NEAR + (DOF_RADIUS_FAR - DOF_RADIUS_NEAR) * k)
			local pin = pinned
			if pin then
				e.FocusDistance = (cam.CFrame.Position - pin.at).Magnitude
				e.InFocusRadius = pin.radius
			end
		end
		-- 炎の揺れ（ゆっくりした揺らぎに、ときどき小さなちらつき）
		local t = os.clock() * FLICKER_SPEED
		for _, f in flames do
			local n = math.noise(t, f.seed) + 0.35 * math.noise(t * 3.7, f.seed + 11)
			f.light.Brightness = f.base * (1 + FLICKER_DEPTH * n)
			local m, sc = f.mesh, f.scale
			if m and sc then
				m.Scale = Vector3.new(sc.X, sc.Y * (1 + FLAME_STRETCH * n), sc.Z)
			end
		end
		local dp = dustPart
		if dp then
			-- 埃は注目点のまわりに置く（どこを見ても少し漂っている）
			dp.Position = Vector3.new(focus.X, topY + dustHalf, focus.Z)
		end
	end)
end

return MapAmbience
