--!strict
-- 割り込みの窓口（D-378）。ポップアップ・マップイベントの印などを出してよいかを1か所で決める。
-- チュートリアル中は止める（印は出してよい）。新しい割り込みを作るときも、ここを通す。
--   kind：
--     "mapEvent"   マップイベントの模型・印・矢印・吹き出し（D-152・D-214）
--     "calendar"   ログインボーナスのカレンダー（D-289）。チュートリアルの後
--     "popup"      プレイ時間報酬・Post などの自動で開くポップアップ（印は出してよい）
--     "hint"       あとの案内（D-379）。チュートリアルの後だけ
-- 状態の要約（Session.view）の tutorial だけを読む。ほかの画面の部品を require しない（どこからでも呼べるように）。

local Session = require("../Session")

local Interrupts = {}

-- チュートリアル中か（tutorial がない古い要約は済んだ扱い）
function Interrupts.tutorialActive(): boolean
	local v = Session.view
	local t = v and v.tutorial
	return t ~= nil and not t.done
end

function Interrupts.allowed(kind: string): boolean
	if kind == "mapEvent" or kind == "calendar" or kind == "popup" or kind == "hint" then
		return not Interrupts.tutorialActive()
	end
	return true
end

return Interrupts
