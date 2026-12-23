--!strict
-- 読み込み画面の入口（D-431・D-482）。ReplicatedFirst に置き、ゲームに入った直後から出す。
--   画面は2つあり、STYLE で選ぶ：
--     book    …… 写本（Book）：机の古い本が開いて紙の世界が立ち上がり、紙のギルドへ飛び込むと本物の地図になる
--     compass …… 羅針盤（Compass）：金の羅針盤の窓が開いて地図が見える
--   見比べるときは、ReplicatedFirst の属性 LoadingStyle に "book"（ふだんの画面：D-482）か "compass" を入れて Play する（STYLE より優先）。
--   どちらも、進み具合と終わりの合図をクライアントの入口（Main）から LocalPlayer の属性で受け取り
--   （LoadProgress・LoadReady・LoadLessMotion）、地図が見え始めたら LoadReveal、片付けたら LoadDone を返す。

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local STYLE = "book"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
-- 画面は横向き専用（D-353）
playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
-- 使わない Roblox 標準の機能（リセット・アバター切り替えなど）を切る（D-509）
require("@self/CoreUi").close()

local function makeGui(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.AutoLocalize = false -- ゲーム名と NOW LOADING・TAP TO START は訳さない（D-438）
	gui.Name = "LoadingScreen"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None -- 端末の欠け（切り欠き・角）の外まで描く
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

local choice = ReplicatedFirst:GetAttribute("LoadingStyle")
if choice ~= "book" and choice ~= "compass" then
	choice = STYLE
end
player:SetAttribute("LoadStyle", choice)
if choice == "book" then
	local gui = makeGui()
	local ok, err = pcall(function()
		require("@self/Book")(gui)
	end)
	if ok then
		return
	end
	-- 写本が作れなかったら、羅針盤を出す（読み込み画面なしで始めない）
	warn("[Loading] 写本を出せない: " .. tostring(err))
	gui:Destroy()
	player:SetAttribute("LoadStyle", "compass")
end
require("@self/Compass")(makeGui())
