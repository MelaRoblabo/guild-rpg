--!strict
-- 受付嬢の文をタイプライター風に1文字ずつ出す（D-382）。会話の枠（NoraTalk）とあとの案内（Hints）で同じ動きにする。
--   Typewriter.start(label, text, onDone)：label.Text は呼ぶ側が先に入れておく。出し終えたら onDone を1回だけ呼ぶ。
--   返す手：finish()＝すぐ全部出して onDone、cancel()＝止めるだけ（onDone は呼ばない）。

local RunService = game:GetService("RunService")

local Typewriter = {}

local PER_SECOND = 32 -- 1秒に出す文字数
local PAUSE = 0.18 -- 句点・感嘆符・疑問符のあとの間（秒）
local PAUSE_AFTER = { ["。"] = true, ["！"] = true, ["？"] = true, ["."] = true, ["!"] = true, ["?"] = true }

export type Handle = { finish: () -> (), cancel: () -> () }

function Typewriter.start(label: TextLabel, text: string, onDone: (() -> ())?): Handle
	local alive = true
	local chars = {}
	for _, c in utf8.codes(text) do
		table.insert(chars, utf8.char(c))
	end
	label.MaxVisibleGraphemes = 0
	local function finish()
		if not alive then
			return
		end
		alive = false
		label.MaxVisibleGraphemes = -1
		if onDone then
			onDone()
		end
	end
	task.spawn(function()
		local shown = 0
		local budget = 0
		while alive and shown < #chars do
			budget += RunService.Heartbeat:Wait() * PER_SECOND
			while budget >= 1 and shown < #chars do
				budget -= 1
				shown += 1
				if PAUSE_AFTER[chars[shown]] and shown < #chars then
					budget -= PAUSE * PER_SECOND
				end
			end
			if alive then
				label.MaxVisibleGraphemes = shown
			end
		end
		finish()
	end)
	return {
		finish = finish,
		cancel = function()
			alive = false
		end,
	}
end

return Typewriter
