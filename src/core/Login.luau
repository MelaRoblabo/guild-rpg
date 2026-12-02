--!strict
-- ログインボーナス（D-155, D-169, D-176, D-332、docs/system/06_formulas.md §20）
-- ログインした日数で進む7日のカレンダー。途切れても戻らない。日の区切りは Calendar（D-168）。
-- 最初の7日（はじめての一巡）だけ。7日目を受け取ったら終わり、それより後は進めない（D-332）。
--   login.day   次に受け取るカレンダーの位置 1〜7
--   login.cycle 1 = 受け取り中、2 以上 = 7日目まで受け取り済み（終わり）。D-332 の前のセーブで 2 以上なら、もう配らない
-- その日の最初のオンラインの advance で受け取れることを知らせ、ログインボーナスの画面の Claim でその場で受け取って1つ進める（7 の次は終わり）。
-- 受け取らなかった日は次の日に繰り越す（1日に進むのは1日分だけ）。受け取り箱は通さない（D-356）。
-- 7日目：ログイン用のユニーク（acquire = "login"）の loginOrder = 1 の1人（D-332）。ユニークはその場で加入し、
--   所属枠がいっぱいなら受け取り箱へ（D-176・D-356）。ユニークがいない・持っている（届いている）ときは fallback。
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

-- 今日の分をまだ受け取っていないか（D-356：受け取るまでは次の日に繰り越す。1日に進むのは1日分だけ）
function Login.claimable(state: any, now: number): boolean
	return not Login.finished(state) and state.login.lastDayIndex < Calendar.dayIndex(now)
end

-- その日の最初のオンラインの advance で呼ぶ。受け取れる日があれば知らせる（LoginBonus。画面を出すきっかけ）。
-- 受け取りはログインボーナスの画面の Claim（Login.claim）で、受け取り箱は通さない（D-356）
function Login.advance(state: any, now: number, master: any, events: { any })
	local L = state.login
	local today = Calendar.dayIndex(now)
	if not Login.claimable(state, now) or (L.notifiedDayIndex or -1) >= today then
		return
	end
	L.notifiedDayIndex = today
	local u = if L.day >= Login.DAYS then Login.uniqueFor(state, master) else nil
	table.insert(events, { type = "LoginBonus", at = now, day = L.day, uniqueId = if u then u.id else nil })
end

-- 今日の分を受け取る（ClaimLogin：D-356）。ゴールド・アイテム・宝箱はその場で入れる。
-- 7日目のユニークは所属枠に空きがあれば加入、なければ受け取り箱へ（D-176）。受け取ったら1日進める（7日目の次は終わり：D-332）
function Login.claim(state: any, now: number, master: any, takeRng: () -> Rng.Rng): (any?, string?)
	if not Login.claimable(state, now) then
		return nil, "NOTHING_TO_CLAIM"
	end
	local L = state.login
	local day = L.day
	local result: any = { day = day }
	if day < Login.DAYS then
		result.rewards = Inbox.grant(state, master.loginBonus.days[day], takeRng, master)
	else
		local u = Login.uniqueFor(state, master)
		if u then
			result.uniqueId = u.id
			local g = Inbox.grantUnique(state, u.id, "login", now, master)
			result.joinedUid = g.joinedUid
			result.inboxUid = g.inboxUid -- 所属枠がいっぱいで受け取り箱へ
		else
			result.rewards = Inbox.grant(state, master.loginBonus.fallback, takeRng, master)
		end
	end
	L.lastDayIndex = Calendar.dayIndex(now)
	if day >= Login.DAYS then
		L.day = 1
		L.cycle = 2 -- 終わり（D-332）
	else
		L.day = day + 1
	end
	return result, nil
end

return Login
