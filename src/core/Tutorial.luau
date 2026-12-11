--!strict
-- チュートリアルの進み（D-372〜D-376）。状態を持たない関数の集合。
-- state.tutorial = { chapter, attempt, hired, cleared, done, skipped }
--   chapter：済んだ章（0 着任〜9 締め。doneChapter で全部済み）。戻らない
--   attempt：洞窟へ出発した回数（回ごとの強さ：D-374）
--   hired：チュートリアル中に雇った（スキップで Aldo が加わるか：D-376 ③）
--   cleared：洞窟を踏破した（締めの章へ進める）
--   done：済んだ（スキップを含む）。洞窟は出ない・古い墓地を出す（D-375）
--   hintsSeen：出し終えたあとの案内（D-379）。[案内の行ID] = true。ないときは1つも出していない

local Inventory = require("./Inventory")
local Requirement = require("./Requirement")
local Rebirth = require("./Rebirth")

local Tutorial = {}

export type State = {
	chapter: number,
	attempt: number,
	hired: boolean,
	cleared: boolean,
	done: boolean,
	skipped: boolean,
	hintsSeen: { [string]: boolean }?,
}

-- 新しく始めるプレイヤーの状態
function Tutorial.newState(): State
	return { chapter = 0, attempt = 0, hired = false, cleared = false, done = false, skipped = false }
end

-- チュートリアルなしで作る状態（既存のセーブ・ツール・テスト）。済んだ扱い
function Tutorial.doneState(): State
	return { chapter = 0, attempt = 0, hired = false, cleared = false, done = true, skipped = false }
end

-- チュートリアル中か（tutorial がない古い形の状態は済んだ扱い）
function Tutorial.active(state: any): boolean
	local t = state.tutorial
	return t ~= nil and not t.done
end

function Tutorial.caveId(master: any): string
	return master.tutorial.dungeon.id
end

function Tutorial.isCave(dungeonId: string?, master: any): boolean
	return dungeonId ~= nil and dungeonId == master.tutorial.dungeon.id
end

-- 次に出発する回の番号と強さの行（3回目以降は最後の行：D-374 ①）
function Tutorial.nextAttempt(state: any, master: any): (number, any)
	local n = (if state.tutorial then state.tutorial.attempt else 0) + 1
	local rows = master.tutorial.attempts
	return n, rows[math.min(n, #rows)]
end

-- 出発できない理由（できるなら nil）。D-375 ①：チュートリアル中は洞窟だけ、済んだら洞窟へは出られない。
-- その回の人数が足りなければ NEED_MORE_MEMBERS（2回目は4人：理由の語は tut_ui_need_four）
function Tutorial.dispatchError(state: any, memberCount: number, dungeonId: string, master: any): string?
	local cave = Tutorial.isCave(dungeonId, master)
	if not Tutorial.active(state) then
		return if cave then "DUNGEON_LOCKED" else nil
	end
	if not cave then
		return "TUTORIAL_ACTIVE"
	end
	local _, row = Tutorial.nextAttempt(state, master)
	if memberCount < row.partySize then
		return "NEED_MORE_MEMBERS"
	end
	return nil
end

-- 済んだ章を進める（戻らない）
function Tutorial.reach(state: any, chapter: number)
	local t = state.tutorial
	if t and not t.done and chapter > t.chapter then
		t.chapter = chapter
	end
end

-- 洞窟へ出発した（章の進みは出来事で決める：D-372 ⑤。1回目は 2 待つ、2回目以降は 7 待つ）
function Tutorial.onDispatch(state: any, attempt: number)
	local t = state.tutorial
	if t == nil then
		return
	end
	t.attempt = math.max(t.attempt, attempt)
	Tutorial.reach(state, if attempt <= 1 then 2 else 7)
end

-- 洞窟から帰った。負けたら 3 撤退、踏破したら 8 踏破
function Tutorial.onReturn(state: any, result: string)
	local t = state.tutorial
	if t == nil or t.done then
		return
	end
	if result == "clear" then
		t.cleared = true
		Tutorial.reach(state, 8)
	else
		Tutorial.reach(state, 3)
	end
end

-- チュートリアル中に雇った（今週の訪問者で面接を飛ばしても同じ：D-372 ⑤）
function Tutorial.onHire(state: any)
	local t = state.tutorial
	if t and not t.done then
		t.hired = true
		Tutorial.reach(state, 5)
	end
end

-- 画面からの章の進み（タップ・操作で済んだ章）。doneChapter は洞窟を踏破したあとだけ（締め）
function Tutorial.step(state: any, chapter: number, master: any): string?
	local t = state.tutorial
	if t == nil or t.done then
		return "TUTORIAL_DONE"
	end
	local doneChapter = master.tutorial.doneChapter
	if chapter >= doneChapter then
		if not t.cleared then
			return "NOT_CLEARED"
		end
		t.chapter = doneChapter
		t.done = true
		return nil
	end
	Tutorial.reach(state, chapter)
	return nil
end

-- あとの案内（D-379・D-383） -------------------------------------------------
-- 案内の行を引く（なければ nil）
local function hintRow(id: string, master: any): any?
	for _, h in master.tutorial.hints do
		if h.id == id then
			return h
		end
	end
	return nil
end

-- 案内を出し終えた記録（1回だけ：D-379）。チュートリアル中は出さないので断る。同じ案内をもう一度送っても成功
function Tutorial.markHint(state: any, id: string, master: any): string?
	if hintRow(id, master) == nil then
		return "HINT_NOT_FOUND"
	end
	local t = state.tutorial
	if t == nil or not t.done then
		return "TUTORIAL_ACTIVE"
	end
	t.hintsSeen = t.hintsSeen or {}
	t.hintsSeen[id] = true
	return nil
end

function Tutorial.hintSeen(state: any, id: string): boolean
	local t = state.tutorial
	return t ~= nil and t.hintsSeen ~= nil and t.hintsSeen[id] == true
end

-- 状態だけで決まるきっかけ（D-383）。ほか（mapEventAppeared・riskyForecast）は画面が見る
--   partySlotAvailable：2つ目のパーティ枠を買えるようになった（条件のダンジョンを踏破し、所持金が値段に届いた）
--   rebirthReady：転生できる冒険者がいる（Lv の上限に届いた。D-383 で levelCapReached はこれにまとめた）
--   warehouseNearlyFull：倉庫の使用が hintWarehouseRatio 以上
function Tutorial.stateTriggers(state: any, master: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if state.expansions.partySlots == 1 then
		for _, e in master.expansions do
			if e.kind == "partySlots" then
				local step = e.steps[1]
				local cleared = Requirement.met(state, step.requires) -- D-414
				if cleared and state.gold >= step.gold then
					out.partySlotAvailable = true
				end
			end
		end
	end
	for _, adv in state.adventurers do
		if Rebirth.canRebirth(adv, master) == nil then
			out.rebirthReady = true
			break
		end
	end
	local size = state.expansions.warehouseSize
	if size > 0 and Inventory.warehouseUsage(state) >= size * master.tutorial.hintWarehouseRatio then
		out.warehouseNearlyFull = true
	end
	return out
end

return Tutorial
