--!strict
-- 割り込みの窓口（D-378）。ポップアップ・マップイベントの印などを出してよいかを1か所で決める。
-- チュートリアル中は止める（印は出してよい）。新しい割り込みを作るときも、ここを通す。
--   kind：
--     "mapEvent"   マップイベントの模型・印・矢印・吹き出し（D-152・D-214）
--     "calendar"   ログインボーナスのカレンダー（D-289）。チュートリアルの後
--     "popup"      プレイ時間報酬・Post などの自動で開くポップアップ（印は出してよい）
--     "hint"       あとの案内（D-379）。チュートリアルの後だけ
--     "levelUp"    帰還の Level Up! の札（D-337）。受付嬢が話している間（タップ・自動の行、文を出している途中、
--                  洞窟が崩れる演出の間）は待たせ、話し終えてから出す（D-378）
-- 状態の要約（Session.view）の tutorial だけを読む。ほかの画面の部品を require しない（どこからでも呼べるように）。

local Session = require("../Session")

local Interrupts = {}

-- 受付嬢が話しているか（TutorialFlow が差し込む。Session 以外を require しないため）
local talking: () -> boolean = function()
	return false
end
function Interrupts.setTalking(f: () -> boolean)
	talking = f
end

-- チュートリアル中か（tutorial がない古い要約は済んだ扱い）
function Interrupts.tutorialActive(): boolean
	local v = Session.view
	local t = v and v.tutorial
	return t ~= nil and not t.done
end

function Interrupts.allowed(kind: string): boolean
	if kind == "mapEvent" or kind == "calendar" or kind == "popup" or kind == "hint" then
		return not Interrupts.tutorialActive()
	elseif kind == "levelUp" then
		return not talking()
	end
	return true
end

return Interrupts
