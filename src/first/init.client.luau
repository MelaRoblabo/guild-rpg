--!strict
-- 読み込み画面の入口（D-431・D-482）。ReplicatedFirst に置き、ゲームに入った直後から出す。
--   羅針盤（Compass）…… 画面の部品（枠・線・文字）だけの 2D。待つ物がないのですぐ出る。本当の読み込みを見せる
--   写本（Book）　　 …… 3D。羅針盤の裏で作って描いておき、読み込みが全部終わって絵が落ち着いたら、
--                        羅針盤の窓の向こうで始まる。落ち着かない端末・作れなかったときは出さず、羅針盤から地図へ入る
--   見比べるときは、ReplicatedFirst の属性 LoadingStyle に "compass"（写本を出さない）を入れて Play する。
--   進み具合と終わりの合図をクライアントの入口（Main）から LocalPlayer の属性で受け取り
--   （LoadProgress・LoadReady・LoadLessMotion）、地図が見え始めたら LoadReveal、片付けたら LoadDone を返す。
--   LoadStyle は、最後に地図へ渡す画面（book／compass）。カメラの入り方が変わる。

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")

local LoadingPlan = require("@self/LoadingPlan")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
-- 画面は横向き専用（D-353）
playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
-- 使わない Roblox 標準の機能（リセット・アバター切り替えなど）を切る（D-509）
require("@self/CoreUi").close()

local function makeGui(order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.AutoLocalize = false -- ゲーム名と NOW LOADING・TAP TO START は訳さない（D-438）
	gui.Name = "LoadingScreen"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None -- 端末の欠け（切り欠き・角）の外まで描く
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

player:SetAttribute("LoadStyle", "compass")
local compass = require("@self/Compass")
if ReplicatedFirst:GetAttribute("LoadingStyle") == "compass" then
	compass(makeGui(10000))
	return
end

local book: any = nil
local failed = false
compass(makeGui(10000), {
	ask = function(waited: number)
		return LoadingPlan.nextScreen(
			waited,
			if book then book.drawn else 0,
			if book then book.smooth else 0,
			failed or (book ~= nil and book.failed)
		)
	end,
	open = function()
		player:SetAttribute("LoadStyle", "book")
		book.start()
	end,
	drop = function()
		failed = true
		if book then
			book.drop()
		end
	end,
})
-- 羅針盤が画面に出てから、裏で写本を作る（2,500 個ほどのパーツを組む間、画面を待たせない）
RunService.Heartbeat:Wait()
RunService.Heartbeat:Wait()
local gui = makeGui(9999)
local ok, result = pcall(function()
	return require("@self/Book")(gui)
end)
if not ok then
	warn("[Loading] 写本を出せない: " .. tostring(result))
	gui:Destroy()
	failed = true
elseif failed then
	result.drop() -- 作っている間に、写本なしで進むと決まった
else
	book = result
end
