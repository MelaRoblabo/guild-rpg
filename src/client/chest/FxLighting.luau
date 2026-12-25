--!strict
-- 開封演出の光（D-321）：部屋の光を落とす・明かすときの光の広がり・ピントを、演出の間だけ切り替えて元に戻す。
--   - 地図の空気感（MapAmbience）の光・色・ブルーム・被写界深度を begin で覚え、finish で戻す。
--   - 場面（scene）は名前で切り替える：normal（地図のまま）・dim（少し暗く）・dark（暗転）・black（真っ暗）・reveal（明かし）。
--   - flash は明かした瞬間のブルームの山。「点滅を減らす」（D-145）なら弱く短く。1秒に3回を超えないよう間を空ける。
--   ここの値は見た目の調整用（ゲームの数値ではない）。

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local MapAmbience = require("../hub/MapAmbience")
local Motion = require("../ui/Motion")

local FxLighting = {}

type Saved = { [Instance]: { [string]: any } }
local saved: Saved? = nil
local restoring: Saved? = nil -- finish で地図の値へ戻している途中の、戻り先の値
local lastFlash = 0
local FLASH_GAP = 0.34 -- 画面全体の明滅は1秒3回まで（D-145）

local function find(name: string): Instance?
	return Lighting:FindFirstChild(name)
end

-- 場面ごとの値（MapAmbience が作った効果の名前に合わせる）
local SCENES: { [string]: { [string]: { [string]: any } } } = {
	dim = {
		Lighting = { ExposureCompensation = -0.6 },
		MapGrade = { Brightness = -0.05, Saturation = -0.15, Contrast = 0.1 },
	},
	dark = {
		Lighting = { ExposureCompensation = -1.6 },
		MapGrade = { Brightness = -0.12, Saturation = -0.3, Contrast = 0.2 },
		MapRays = { Intensity = 0 },
	},
	black = {
		Lighting = { ExposureCompensation = -3 },
		MapGrade = { Brightness = -0.3, Saturation = -0.6, Contrast = 0.3 },
		MapRays = { Intensity = 0 },
	},
	reveal = {
		Lighting = { ExposureCompensation = 0.2 },
		MapGrade = { Brightness = 0.04, Saturation = 0.15, Contrast = 0.15 },
		MapBloom = { Intensity = 1.1, Size = 36, Threshold = 1.0 },
	},
}

local function remember(inst: Instance?, keys: { string }, into: Saved)
	if inst == nil or into[inst] then
		return
	end
	local t = {}
	for _, k in keys do
		t[k] = (inst :: any)[k]
	end
	into[inst] = t
end

function FxLighting.begin()
	if saved then
		return
	end
	MapAmbience.pause(true)
	-- 地図の値へ戻している途中なら、その戻り先（地図の値）をそのまま使う。途中の値を覚えると、
	-- 演出を続けて見るたびに地図の色が少しずつずれる
	if restoring then
		saved = restoring
		restoring = nil
		return
	end
	local s: Saved = {}
	remember(Lighting, { "ExposureCompensation" }, s)
	remember(find("MapGrade"), { "Brightness", "Saturation", "Contrast", "TintColor" }, s)
	remember(find("MapBloom"), { "Intensity", "Size", "Threshold" }, s)
	remember(find("MapRays"), { "Intensity" }, s)
	remember(find("DepthOfField"), { "FocusDistance", "InFocusRadius", "NearIntensity", "FarIntensity" }, s)
	saved = s
end

local function tweenTo(inst: Instance, props: { [string]: any }, seconds: number)
	if seconds <= 0 then
		for k, v in props do
			(inst :: any)[k] = v
		end
		return
	end
	TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- 場面へ seconds かけて移る。normal は地図の値（begin で覚えた値）
function FxLighting.scene(name: string, seconds: number)
	local s = saved
	if s == nil then
		return
	end
	if name == "normal" then
		for inst, props in s do
			if inst.Parent or inst == Lighting then
				tweenTo(inst, props, seconds)
			end
		end
		return
	end
	local sc = SCENES[name]
	if sc == nil then
		return
	end
	for instName, props in sc do
		local inst = if instName == "Lighting" then Lighting else find(instName)
		if inst then
			tweenTo(inst, props, seconds)
		end
	end
end

-- 明かした瞬間の光の山（ブルームを一瞬強く）。strength 0〜1
function FxLighting.flash(strength: number)
	local bloom = find("MapBloom") :: BloomEffect?
	if bloom == nil or os.clock() - lastFlash < FLASH_GAP then
		return
	end
	lastFlash = os.clock()
	local k = if Motion.reduced() then strength * 0.35 else strength
	local base = { Intensity = bloom.Intensity, Size = bloom.Size }
	bloom.Intensity = base.Intensity + 2.5 * k
	bloom.Size = math.min(56, base.Size + 20 * k)
	tweenTo(bloom, base, if Motion.reduced() then 0.2 else 0.45)
end

-- 地図の色をその色へ寄せる（ジョブチェンジの紋章の門で空と地図を職の色に染める：D-454）。nil で地図の色に戻す。
--   amount は寄せる割合（0〜1）
function FxLighting.tint(color: Color3?, seconds: number, amount: number?)
	local s = saved
	local grade = find("MapGrade")
	if s == nil or grade == nil then
		return
	end
	local base: Color3 = (s[grade] and s[grade].TintColor) or Color3.new(1, 1, 1)
	tweenTo(grade, { TintColor = if color then base:Lerp(color, amount or 0.4) else base }, seconds)
end

-- 3D に置いた絵（SurfaceGui）を、場面の暗さに関係なく base の明るさで見せるための Brightness。
-- LightInfluence 0 でも露出（ExposureCompensation）では暗くなるので、露出を下げた分（1段で半分）だけ戻す
function FxLighting.guiBrightness(base: number): number
	return base * 2 ^ math.max(0, -Lighting.ExposureCompensation)
end

-- ピントをその距離へ（被写界深度）
function FxLighting.focus(distance: number, radius: number)
	local d = find("DepthOfField") :: DepthOfFieldEffect?
	if d then
		d.FocusDistance = distance
		d.InFocusRadius = radius
	end
end

function FxLighting.finish(seconds: number)
	if saved == nil then
		return
	end
	FxLighting.scene("normal", seconds)
	local s = saved
	saved = nil
	restoring = s
	task.delay(seconds, function()
		if restoring == s then
			restoring = nil
		end
		if saved == nil then
			MapAmbience.pause(false)
		end
	end)
end

return FxLighting
