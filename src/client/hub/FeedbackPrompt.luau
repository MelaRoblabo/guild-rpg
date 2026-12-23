--!strict
-- プレイヤーの声を聞く窓（右上の Feedback：D-511）。Roblox 公式の窓（SocialService:PromptFeedbackSubmissionAsync）を出す。
--   - 評価とひとことを書いてもらい、届いた声は Creator Hub の Audience > Feedback で読む（ゲームの側には届かない）。
--   - 送れるのは1人1日1回。送れない人（もう送った・年齢など）には Roblox の窓が理由を出す。
--   - Studio のプレイテストでは働かない（公開したゲームを Roblox のアプリで開いて確かめる）。

local SocialService = game:GetService("SocialService")

local Motion = require("../ui/Motion")
local Words = require("../ui/Words")

local FeedbackPrompt = {}

local open = false -- 窓が閉じるまで戻ってこないので、続けて押しても2つ出さない

function FeedbackPrompt.open(anchor: GuiObject)
	if open then
		return
	end
	open = true
	task.spawn(function()
		local ok, err = pcall(function()
			SocialService:PromptFeedbackSubmissionAsync()
		end)
		open = false
		if not ok then
			warn(`[FeedbackPrompt] Feedback の窓を出せなかった：{err}`)
			Motion.reason(anchor, Words.reason.feedbackOff)
		end
	end)
end

return FeedbackPrompt
