--!strict
-- ログインボーナス（D-155, D-169, D-176, D-332、docs/system/06_formulas.md §20）
-- ログインした日数で進む7日のカレンダー。途切れても戻らない。日の区切りは Calendar（D-168）。
-- 最初の7日（はじめての一巡）だけ。7日目を受け取ったら終わり、それより後は進めない（D-332）。
--   login.day   次に受け取るカレンダーの位置 1〜7
--   login.cycle 1 = 受け取り中、2 以上 = 7日目まで受け取り済み（終わり）。D-332 の前のセーブで 2 以上なら、もう配らない
-- その日の最初のオンラインの advance で、day の報酬を受け取り箱へ入れてから1つ進める（7 の次は終わり）。
-- 7日目：ログイン用のユニーク（acquire = "login"）の loginOrder = 1 の1人（D-332）。ユニークは受け取り箱経由で、
--   所属枠がいっぱいなら受け取り箱に残る（D-176）。ユニークがいない・持っている（届いている）ときは fallback。
-- 状態を持たない（関数の集合）。

local Calendar = require("./Calendar")
local Inbox = require("./Inbox")
local Rng = require("./Rng")

local Login = {}

Login.DAYS = 7 -- 7日（D-155）

function Login.newState(): any
	return { lastDayIndex = -1, day = 1, cycle = 1 }
end

-- 7日目まで受け取り終えたか（D-332）
function Login.finished(state: any): boolean
	return state.login.cycle > 1
end

-- 7日目に配るユニーク（いなければ nil → fallback）。終わった後も nil
function Login.uniqueFor(state: any, master: any): any?
	if Login.finished(state) then
		return nil
	end
	local u = master.loginUniques[1]
	if u == nil or Inbox.hasUnique(state, u.id) then
		return nil
	end
	return u
end

-- その日の最初のオンラインの advance で呼ぶ。進めたら受け取り箱の件を返す
function Login.advance(state: any, now: number, master: any, takeRng: () -> Rng.Rng, events: { any }): any?
	local L = state.login
	local today = Calendar.dayIndex(now)
	if Login.finished(state) or L.lastDayIndex >= today then
		return nil
	end
	local day = L.day
	local entry
	local uniqueId: string? = nil
	if day < Login.DAYS then
		entry = Inbox.push(state, "login", now, master.loginBonus.days[day], takeRng, master)
	else
		local u = Login.uniqueFor(state, master)
		if u then
			uniqueId = u.id
			entry = Inbox.push(state, "login", now, nil, takeRng, master, u.id)
		else
			entry = Inbox.push(state, "login", now, master.loginBonus.fallback, takeRng, master)
		end
	end
	L.lastDayIndex = today
	if day >= Login.DAYS then
		L.day = 1
		L.cycle = 2 -- 終わり（D-332）
	else
		L.day = day + 1
	end
	table.insert(events, { type = "LoginBonus", at = now, day = day, uniqueId = uniqueId, inboxUid = entry.uid })
	return entry
end

return Login
