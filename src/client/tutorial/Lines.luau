--!strict
-- 受付嬢の文と声を端末の言語で引く（D-377。6言語、ないときは英語）。会話（TutorialFlow）とあとの案内（Hints）で使う。
-- ほかの画面の部品を require しない（どこからでも呼べるように）。

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")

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

return Lines
