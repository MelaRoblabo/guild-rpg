--!strict
-- 受付嬢の文と声を端末の言語で引く（D-377・D-384。7言語、ないときは英語）。会話（TutorialFlow）とあとの案内（Hints）で使う。
-- ほかの画面の部品を require しない（どこからでも呼べるように）。

local ContentProvider = game:GetService("ContentProvider")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local master = require("../Master")

local Lines = {}

local T = master.tutorial

function Lines.lang(): string
	local id = LocalizationService.RobloxLocaleId
	if id == nil or id == "" then
		local p = Players.LocalPlayer
		id = if p then p.LocaleId else "en-us"
	end
	local code = string.lower(string.sub(id, 1, 2))
	return if table.find(T.languages, code) then code else "en"
end

function Lines.text(id: string): string
	local row = T.text[id]
	if row == nil then
		return id
	end
	return row[Lines.lang()] or row.en or id
end

-- 声のアセット（まだ録っていない行・言語は nil。ない言語は英語の声：D-377）
function Lines.voice(id: string): string?
	local row = T.voice and T.voice[id]
	if type(row) ~= "table" then
		return nil
	end
	return row[Lines.lang()] or row.en
end

-- 声の Sound はアセットごとに1つ作って使い回す（行が出るたびに読み込むと、文より声が 0.5〜1 秒遅れる）
local sounds: { [string]: Sound } = {}
function Lines.sound(asset: string): Sound
	local s = sounds[asset]
	if s == nil then
		local made = Instance.new("Sound")
		made.Name = "NoraVoice"
		made.SoundId = asset
		made.Volume = 1
		made.Parent = SoundService
		sounds[asset] = made
		s = made
	end
	return s :: Sound
end

-- 今の言語の声を全部先に読み込んでおく（チュートリアルとあとの案内の始めに1回）
local preloaded = false
function Lines.preload()
	if preloaded then
		return
	end
	preloaded = true
	local list = {}
	for id in T.voice or {} do
		local asset = Lines.voice(id)
		if asset then
			table.insert(list, Lines.sound(asset))
		end
	end
	if #list > 0 then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		end)
	end
end

return Lines
