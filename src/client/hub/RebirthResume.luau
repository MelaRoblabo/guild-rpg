--!strict
-- 転生の続き（D-323）。転生は始めたら完了まで抜けられないが、通信が切れた・ゲームを閉じたなどで続きが残ることがある。
-- ログインの流れ（まとめ・帰還のトースト）を出し終えてメインの画面が空いたら、「Continue your rebirth」を知らせて
-- 転生の画面（顔の段なら顔とギフト、能力の段なら比較）へ移す。ログインのたびに1回だけ見る。

local LoginSequence = require("./LoginSequence")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local RebirthCommon = require("../screens/rebirth/RebirthCommon")
local Session = require("../Session")
local Words = require("../ui/Words")

local RebirthResume = {}

local STEADY = 0.6 -- 画面が空いてから移すまでの秒（ログインの流れの画面の切り替わりで空いた一瞬を拾わない）
local GIVE_UP = 120 -- これだけ待っても空かなければやめる（秒）

local started = false

function RebirthResume.mount()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local waited, free = 0, 0
		while waited < GIVE_UP do
			local dt = task.wait(0.2)
			waited += dt
			if Session.view ~= nil and LoginSequence.idle() and Nav.depth() == 0 then
				free += dt
			else
				free = 0
			end
			if free >= STEADY then
				local view = Session.view
				local r = view and view.rebirthSession
				if r == nil then
					return -- 続きはない
				end
				-- カレンダーなどが同じ時に開いたら、閉じるのを待ってからもう一度
				if Nav.depth() == 0 then
					Motion.alert(Words.reason.continueRebirth)
					local id, params = RebirthCommon.entry(view, r.adventurerUid)
					Nav.open(id, params)
					return
				end
				free = 0
			end
		end
	end)
end

return RebirthResume
