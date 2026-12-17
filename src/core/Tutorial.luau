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
local JobChange = require("./JobChange")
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

-- 雇う章で行き止まりにしない（D-435）。雇う前のチュートリアル中は：
--   ① 雇用をやめられない（求人票の Cancel。やめると雇用費が戻らず、所持金が雇用費を割って雇えなくなる）
--   ② それでも雇えない所持金なら（雇う章・まだ雇っていない・雇用の途中でない・所持金が雇用費未満）、雇用費まで補う
function Tutorial.hireCancelLocked(state: any): boolean
	local t = state.tutorial
	return t ~= nil and not t.done and not t.hired
end

-- 補った額を返す（補わなければ 0）。雇う章（5）より前は所持金を使う場面がないので見ない
function Tutorial.rescueHireGold(state: any, master: any): number
	local t = state.tutorial
	if t == nil or t.done or t.hired or t.chapter < 5 or state.hireSession ~= nil then
		return 0
	end
	local cost = master.K.hireCost
	if state.gold >= cost then
		return 0
	end
	local added = cost - state.gold
	state.gold = cost
	return added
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

-- 状態だけで決まるきっかけ（D-383・D-455）。ほか（raidAppeared・rareDungeonAppeared・riskyForecast・greatCampChoice）は画面が見る
--   partySlotAvailable：2つ目のパーティ枠を買えるようになった（条件のダンジョンを踏破し、所持金が値段に届いた）
--   rebirthReady：転生できる冒険者がいる（Lv の上限に届いた。D-383 で levelCapReached はこれにまとめた）
--   warehouseNearlyFull：倉庫の使用が hintWarehouseRatio 以上
-- D-455：
--   greatDungeonUnlocked：大型ダンジョンが1つでも開いている
--   jobLevelCapReached：職業の上限レベルに届いて転生できない人がいる（Rebirth.canRebirth が JOB_LEVEL_CAP）
--   jobManualObtained：職業の指南書（potion_job）を1冊でも持っている
--   upperJobAvailable：上位ジョブに転職できる人がいる（習得済みで、その職の指南書を持っている）
--   locketObtained：顔を残すロケット（potion_appearance_keep）を1つでも持っている
local function hasItemKind(state: any, master: any, kind: string): boolean
	for id, n in state.items or {} do
		local item = master.items[id]
		if n > 0 and item and item.kind == kind then
			return true
		end
	end
	return false
end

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
		local why = Rebirth.canRebirth(adv, master)
		if why == nil then
			out.rebirthReady = true
		elseif why == "JOB_LEVEL_CAP" then
			out.jobLevelCapReached = true
		end
		if not out.upperJobAvailable then
			for jobId, job in master.jobs do
				if
					job.isUpper
					and (state.items[JobChange.potionId(jobId)] or 0) > 0
					and JobChange.check(adv, jobId, master) == nil
				then
					out.upperJobAvailable = true
					break
				end
			end
		end
	end
	for _, d in master.greatDungeonList do
		if state.unlockedDungeons[d.id] then
			out.greatDungeonUnlocked = true
			break
		end
	end
	if hasItemKind(state, master, "potion_job") then
		out.jobManualObtained = true
	end
	if hasItemKind(state, master, "potion_appearance_keep") then
		out.locketObtained = true
	end
	local size = state.expansions.warehouseSize
	if size > 0 and Inventory.warehouseUsage(state) >= size * master.tutorial.hintWarehouseRatio then
		out.warehouseNearlyFull = true
	end
	return out
end

return Tutorial
