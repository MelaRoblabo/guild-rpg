--!strict
-- 読み込み画面（D-431）とクライアントのつなぎ。
--   - Main が読み込みの進み具合と終わりを、LocalPlayer の属性で読み込み画面（ReplicatedFirst の Loading）へ知らせる
--     （LoadProgress：0〜1、LoadReady：true）。
--   - 読み込み画面が窓を開き始めたら（LoadReveal）カメラを高い真上から地図の俯瞰へ降ろし、効果音を鳴らす。
--   - 窓が開き終わったら（LoadDone）、待たせていたもの（ログインのまとめ・受付嬢の会話）を始めてよい。
--   読み込み画面がない・壊れたときも、終わりの合図から FALLBACK 秒で先へ進む（画面に閉じ込めない）。
--   読み込み画面がまだ出ている間は、終わりの演出の途中なので待つ（長くても STUCK 秒まで）。

local Players = game:GetService("Players")

local Intro = {}

local FALLBACK = 5 -- 画面の動きの値（ゲームの数値ではない）
local STUCK = 40

local player = Players.LocalPlayer
local done = false
local revealed = false
local waiters: { () -> () } = {}
local onReveal: (() -> ())? = nil

local function finish()
	if done then
		return
	end
	done = true
	local list = waiters
	waiters = {}
	for _, fn in list do
		task.spawn(fn)
	end
end

local function check()
	if not revealed and player:GetAttribute("LoadReveal") == true then
		revealed = true
		local fn = onReveal
		if fn then
			task.spawn(fn)
		end
	end
	if player:GetAttribute("LoadDone") == true then
		finish()
	end
end

-- 窓が開き終わったか（読み込み画面が消えたか）
function Intro.isDone(): boolean
	return done
end

-- 窓が開き終わったら fn を呼ぶ（もう終わっていればすぐ）
function Intro.whenDone(fn: () -> ())
	if done then
		task.spawn(fn)
	else
		table.insert(waiters, fn)
	end
end

-- 窓が開き始めたときにすること（カメラ・音）を渡して、合図を待ち始める
function Intro.watch(reveal: () -> ())
	onReveal = reveal
	player:GetAttributeChangedSignal("LoadReveal"):Connect(check)
	player:GetAttributeChangedSignal("LoadDone"):Connect(check)
	check()
end

-- 読み込みの進み具合（0〜1）を知らせる
function Intro.progress(p: number)
	local old = player:GetAttribute("LoadProgress")
	if typeof(old) ~= "number" or p > old then
		player:SetAttribute("LoadProgress", math.clamp(p, 0, 1))
	end
end

-- 読み込みが終わったことを知らせる
function Intro.ready()
	player:SetAttribute("LoadProgress", 1)
	player:SetAttribute("LoadReady", true)
	task.spawn(function()
		local waited = task.wait(FALLBACK)
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		while not done and waited < STUCK and playerGui and playerGui:FindFirstChild("LoadingScreen") do
			waited += task.wait(0.2)
		end
		if not done then
			revealed = true
			finish()
		end
	end)
end

return Intro
