--!strict
-- 自動プレイの「1日の流れ」（docs/system/09_cli_sim_autoplay.md §3、D-161。M7b-6）
-- 使い方: lune run tools/autoplay -- --days 15 --profile heavy --seed 1 [--friends 0] [--policy greedy]
-- 1日のオンラインの時間（Schedule.profiles）を何回かのログインに分け、ログアウトの間は留守番として時間を進める
-- （core の Game.advance に ctx.online = false）。ログインしたら自動再派遣を外し、帰還のたびに方針（Policy）で出し直す。
-- ログアウトのときに各パーティへ自動再派遣を付ける。最大の育成に届いたらそこで止める。
-- opts.continueAfterMaxGrowth なら止めずに opts.days まで回す（D-405 ②：やることがなくなる日を測る）。そのときも、
-- 戻り値の ledger・time・stats・dayRows・finishedDays は最大の育成に届いた時点のもの（今までの指標をそのまま測る）で、
-- 最後まで回した分は戻り値の full に入れる。届いた時刻に trace へ { type = "MaxGrowth" } を流す。
-- 測るもの：最大の育成までの暦日数、1時間あたりの価値（オンライン／留守番）、報酬の入手先の配分（D-160）、
--           ゴールドの残高の推移（D-163）、日ごとの要約（CSV）。

local fs = require("@lune/fs")

local Formulas = require("../../src/core/Formulas")
local Game = require("../../src/core/Game")
local Growth = require("../../src/core/Growth")
local MapEvent = require("../../src/core/MapEvent")
local Party = require("../../src/core/Party")
local Rebirth = require("../../src/core/Rebirth")
local Rng = require("../../src/core/Rng")
local Flow = require("./Flow")
local Ledger = require("./Ledger")
local Policy = require("./Policy")
local Schedule = require("./Schedule")

local Days = {}

local T0 = 1767225600 -- 2026-01-01 00:00 UTC（ツールの起点。ゲームの数値ではない）
local DAY = 86400

-- 最大の育成（D-199 → D-451）：パーティ枠を最後まで拡張し、パーティに入っている全員が今の職の上限レベルに届き、
--   転生ではもう上限が伸びない状態（指南書なしで届く天井。基本職なら転生6回の Lv80）
-- 完全な育成（D-451）：パーティ枠を最後まで拡張し、パーティに入っている全員が上位ジョブ（または固有職）で Lv100（levelCapMax）
local MAX_GROWTH_TEXT =
	"パーティ枠を最後まで拡張し、パーティに入っている全員が今の職の上限レベルに届き、転生ではもう伸びない状態（D-199・D-451）"

local function maxPartySlots(master: any): number
	local e = master.expansions.exp_party
	return e.steps[#e.steps].value
end

local function partyMembers(state: any): { any }
	local out = {}
	for _, p in state.parties do
		for _, uid in p.slots do
			if uid ~= Party.EMPTY and state.adventurers[uid] then
				table.insert(out, state.adventurers[uid])
			end
		end
	end
	return out
end

local function maxGrowthReached(state: any, master: any): boolean
	if state.expansions.partySlots < maxPartySlots(master) then
		return false
	end
	local members = partyMembers(state)
	if #members < state.expansions.partySlots * Party.SIZE then
		return false
	end
	for _, a in members do
		local why = Rebirth.canRebirth(a, master)
		if why ~= "MAX_REBIRTH" and why ~= "JOB_LEVEL_CAP" then
			return false
		end
	end
	return true
end

-- 完全な育成（D-451）：全員が Lv100 まで上がる職（上位ジョブ・固有職）で Lv100
local function fullGrowthReached(state: any, master: any): boolean
	if state.expansions.partySlots < maxPartySlots(master) then
		return false
	end
	local members = partyMembers(state)
	if #members < state.expansions.partySlots * Party.SIZE then
		return false
	end
	local capMax = master.K.levelCapMax
	for _, a in members do
		if a.level < capMax or Growth.jobLevelCap(a, master) < capMax then
			return false
		end
	end
	return true
end

local function short(n: number): string
	local s = if n < 0 then "-" else ""
	n = math.abs(n)
	if n >= 10 ^ 8 then
		return s .. string.format("%.2f億", n / 10 ^ 8)
	elseif n >= 10 ^ 4 then
		return s .. string.format("%.1f万", n / 10 ^ 4)
	end
	return s .. tostring(math.floor(n))
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local function count(t: any): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

function Days.run(opts: any, master: any): any
	local K = master.K
	local sessions = Schedule.profiles[opts.profile]
	assert(sessions, `未知の型: {opts.profile}（light / core / heavy）`)
	local friends = opts.friends or Schedule.friendCount
	local dayBase = T0 - Schedule.tzOffsetHours * 3600 -- 1日目の 0時（Schedule の地域の時計）
	local firstLogin = dayBase + math.floor(sessions[1].at * 3600)
	local onlinePerDay = 0
	for _, s in sessions do
		onlinePerDay += s.minutes
	end

	local state = Game.newState(master, opts.seed, firstLogin)
	local rng = Rng.new(opts.seed * 31337)
	local ledger = Ledger.new(master)
	-- 出来事の記録（MX。体験の時刻表とスコア用）：opts.trace(出来事, オンラインか) を呼ぶだけで、行動は変えない
	local trace: ((any, boolean) -> ())? = opts.trace
	local function feed(evs: { any }, isOnline: boolean)
		if trace then
			for _, ev in evs do
				trace(ev, isOnline)
			end
		end
	end
	local function ctx(t: number, online: boolean): any
		return { now = t, master = master, online = online, friendCount = friends }
	end
	-- 供給と消費の記録（opts.flow：tools/autoplay/Flow.luau）。数えるだけで、行動は変えない
	Policy.setFlow(opts.flow)
	local function advance(t: number, online: boolean): { any }
		local before = if opts.flow then Flow.snapshot(opts.flow, state) else nil
		local evs = Game.advance(state, ctx(t, online))
		if before then
			Flow.record(opts.flow, before, state, if online then "return" else "offline")
		end
		return evs
	end
	Policy.setListener(function(st, cmd, r, extra, now)
		Ledger.onCommand(ledger, st, cmd, r, extra)
		if trace and r and r.ok then
			trace({ type = "Command", command = cmd.type, at = now, cmd = cmd, extra = extra }, true)
			feed(r.events or {}, true)
		end
	end)
	local stats = {
		rebirths = 0,
		rebirthRerolls = 0,
		maxRebirth = 0,
		hired = 0,
		trainedLevels = 0,
		timeline = {},
		face = { acc = 0, wanted = 0, lockets = 0, mirrors = 0, short = 0 }, -- 顔の道具を使った数（D-405 ⑥）
	}
	local function expToNext(lv: number, rb: number, jobId: string?): number
		return Formulas.expToNext(lv, K, rb, Formulas.jobExpMult(jobId, master)) -- D-406
	end
	local function note(t: number, what: string)
		table.insert(stats.timeline, { at = t, what = what })
	end

	local time = { online = 0, offline = 0, offlineActive = 0 }
	local milestones: { [string]: number } = {}
	local function mark(key: string, t: number)
		if milestones[key] == nil then
			milestones[key] = t
			note(t, key)
		end
	end
	local function watchEvents(evs: { any })
		for _, ev in evs do
			if ev.type == "DungeonUnlocked" then
				note(ev.at, `解放：{master.dungeons[ev.dungeonId].name}`)
				if opts.onUnlock then
					opts.onUnlock(state, ev.dungeonId, ev.at) -- 観測だけ（行動は変えない。大型ダンジョンの試算：tools/sim/great）
				end
			elseif ev.type == "UniqueJoined" then
				note(ev.at, `ユニーク加入：{master.uniques[ev.uniqueId].name}`)
			end
		end
	end

	local function stepOnline(t: number): { any }
		local snap = Ledger.expSnapshot(state)
		local evs = advance(t, true)
		ledger.value.online.exp += Ledger.expGained(state, snap, expToNext)
		Ledger.onAdvance(ledger, evs)
		watchEvents(evs)
		feed(evs, true)
		return evs
	end

	-- 次に起きる時刻：帰還・マップイベントの始まり（商人、または空いているパーティがいてレアダンジョン・レイド）・フレンドボタン
	local function nextWake(now: number, limit: number): number
		local t = limit
		for _, e in state.expeditions do
			t = math.min(t, e.returnAt)
			-- 商人に着く時刻（着いたら買って帰る：D-274）
			if (e.merchant or e.smith) and e.leaveAt == nil and e.arriveAt > now then
				t = math.min(t, e.arriveAt)
			end
		end
		local interval = K.mapEventIntervalSeconds
		local idle = Policy.hasIdleParty(state)
		local slot = MapEvent.slotOf(now, K) + 1
		while MapEvent.startOf(slot, K) < t do
			local kind = MapEvent.eventAt(slot, master, state).kind
			if
				(kind == "merchant" and idle and Schedule.behavior.merchant)
				or (kind == "smith" and idle)
				or ((kind == "rareDungeon" or kind == "raid") and idle and Schedule.behavior.mapEvents)
			then
				t = MapEvent.startOf(slot, K)
				break
			end
			slot += 1
			if slot * interval > limit then
				break
			end
		end
		if friends > 0 then
			-- フレンドの宝箱（D-430）：フレンドがいる間だけ時計が進むので、たまるまでの残りの秒
			local f = Game.query.friend(state, now, friends, master)
			if f.blocker ~= "DAILY_LIMIT" and f.blocker ~= "NO_FRIEND" then
				t = math.min(t, math.max(now + (f.interval - f.progress), now + 1))
			end
		end
		return math.max(t, now + 1)
	end

	local function checkMilestones(t: number)
		local capMax = K.levelCapMax
		for _, a in state.adventurers do
			if a.rebirthCount >= 1 then
				mark("初めての転生", t)
			end
			if a.levelCap >= capMax then
				mark("初めて最後の転生（上限レベル最大）に到達", t)
				if a.level >= capMax then
					mark("初めて1人が最大の育成（最後の転生で上限レベル）", t)
				end
			end
		end
		if state.expansions.partySlots >= maxPartySlots(master) then
			mark("パーティ枠が最大", t)
		end
		local members = partyMembers(state)
		if #members > 0 then
			local allCap = true
			for _, a in members do
				allCap = allCap and a.levelCap >= capMax
			end
			if allCap and state.expansions.partySlots >= maxPartySlots(master) then
				mark("パーティの全員が最後の転生に到達", t)
			end
		end
		if maxGrowthReached(state, master) then
			mark("最大の育成", t)
		end
		if not milestones["完全な育成"] and fullGrowthReached(state, master) then
			mark("完全な育成", t)
			if trace then
				trace({ type = "FullGrowth", at = t }, true)
			end
		end
	end

	local dayRows = {}
	local logoutAt: number? = nil
	local prevGold = state.gold
	local reachedAt: number? = nil
	local finishedDays = 0
	local continueAfter = opts.continueAfterMaxGrowth == true
	local atMax: any = nil -- 最大の育成に届いた時点の記録（continueAfter のとき）

	for d = 0, opts.days - 1 do
		local dayStart = dayBase + d * DAY
		local dayOnline, dayOffline = 0, 0
		for _, s in sessions do
			local loginAt = dayStart + math.floor(s.at * 3600)
			local endAt = loginAt + s.minutes * 60
			-- 留守番（D-161）：ログアウトからログインまでを core の留守の計算で進める
			if logoutAt then
				-- 留守番の探索は経験値を得ない（D-280）。留守の計算の中で増えた経験値は、ログアウトの前にオンラインで
				-- 出した探索が帰還した分だけなので、すべてオンラインの価値に数える
				local snap = Ledger.expSnapshot(state)
				local evs = advance(loginAt, false)
				ledger.value.online.exp += Ledger.expGained(state, snap, expToNext)
				Ledger.onAdvance(ledger, evs)
				watchEvents(evs)
				feed(evs, false)
				local away = loginAt - logoutAt
				time.offline += away
				time.offlineActive += math.min(away, K.offlineMaxSeconds)
				dayOffline += away
			end
			-- ログイン：その日の最初のオンラインの advance でログインボーナス・クエストの入れ替え（D-155, D-153）
			if trace then
				trace({ type = "Login", at = loginAt, gold = state.gold }, true)
			end
			stepOnline(loginAt)
			Policy.onLogin(state, ctx(loginAt, true))
			Policy.manage(state, ctx(loginAt, true), rng, stats)
			local now = loginAt
			while now < endAt do
				now = math.min(nextWake(now, endAt), endAt)
				local evs = stepOnline(now)
				local returned = false
				for _, ev in evs do
					if
						ev.type == "ExpeditionReturned"
						or ev.type == "RaidReturned"
						or ev.type == "MerchantReturned"
						or ev.type == "SmithReturned"
					then
						returned = true
						break
					end
				end
				local before = state.expansions.partySlots
				if returned then
					Policy.manage(state, ctx(now, true), rng, stats)
				else
					Policy.glance(state, ctx(now, true), rng, stats)
				end
				-- 一度に2つ増えても1つずつ記録する（途中の目安が抜けないように）
				for n = before + 1, state.expansions.partySlots do
					note(now, `パーティ枠 → {n}`)
				end
				checkMilestones(now)
				if milestones["最大の育成"] then
					if not continueAfter then
						break
					end
					if atMax == nil then
						atMax = {
							ledger = deepCopy(ledger),
							time = {
								online = time.online + (now - loginAt),
								offline = time.offline,
								offlineActive = time.offlineActive,
							},
							stats = deepCopy(stats),
							merchantStats = deepCopy(Policy.merchantStats),
						}
						if trace then
							trace({ type = "MaxGrowth", at = now }, true)
						end
					end
				end
			end
			-- ログアウト：自動再派遣を付け、最後に保存した時刻を書く（サーバーの保存の代わり：D-161, D-193）
			local outAt = math.min(now, endAt)
			Policy.onLogout(state, ctx(outAt, true))
			if trace then
				trace({ type = "Logout", at = outAt }, true)
			end
			state.lastSavedAt = outAt
			logoutAt = outAt
			time.online += outAt - loginAt
			dayOnline += outAt - loginAt
			if milestones["最大の育成"] then
				reachedAt = milestones["最大の育成"]
				if not continueAfter then
					break
				end
			end
		end

		if opts.onDayEnd then
			opts.onDayEnd(state, d + 1, dayStart + DAY) -- 観測だけ（行動は変えない）
		end
		-- 日ごとの要約
		local dayLedger = Ledger.takeDay(ledger)
		local function sum(res: string): number
			local n = 0
			for _, v in dayLedger[res] do
				n += v
			end
			return n
		end
		local minReb, maxReb, minLv, maxLv = math.huge, 0, math.huge, 0
		for _, a in partyMembers(state) do
			minReb = math.min(minReb, a.rebirthCount)
			maxReb = math.max(maxReb, a.rebirthCount)
			local sc = a.rebirthCount * 1000 + a.level
			minLv = math.min(minLv, sc)
			maxLv = math.max(maxLv, sc)
		end
		local deepest = "-"
		for _, dg in master.dungeonList do
			if state.clearedDungeons[dg.id] then
				deepest = dg.name
			end
		end
		local qDone = { daily = 0, weekly = 0 }
		for _, period in { "daily", "weekly" } do
			for _, e in state.quests[period].entries do
				if e.done then
					qDone[period] += 1
				end
			end
		end
		local unopened = 0
		for _, v in Game.query.chestsByRank(state, master) do
			unopened += v
		end
		local income = sum("gold") + sum("chestGold")
		local ed = stats.eventDispatches or {}
		table.insert(dayRows, {
			day = d + 1,
			onlineMin = dayOnline / 60,
			offlineH = dayOffline / 3600,
			gold = state.gold,
			income = income,
			goldDirect = sum("gold"),
			spent = income - (state.gold - prevGold),
			cleared = (function()
				local n = 0
				for _ in state.clearedDungeons do
					n += 1
				end
				return n
			end)(), -- 踏破したダンジョンの数（ギルドLvは D-325 で廃止）
			parties = state.expansions.partySlots,
			roster = count(state.adventurers),
			minReb = if minReb == math.huge then 0 else minReb,
			maxReb = maxReb,
			best = string.format("転生%d Lv%d", maxLv // 1000, maxLv % 1000),
			worst = if minLv == math.huge then "-" else string.format("転生%d Lv%d", minLv // 1000, minLv % 1000),
			deepest = deepest,
			chestsGained = sum("chests"),
			chestsOpened = state.stats.chestsOpened or 0,
			unopened = unopened,
			tickets = state.items.itm_slot_ticket or 0,
			ticketsGained = sum("tickets"),
			rare = ed.rareDungeon or 0,
			raid = ed.raid or 0,
			merchant = state.stats.merchantBought or 0,
			friendChests = dayLedger.chests.friend or 0, -- D-430
			questsDaily = qDone.daily,
			questsWeekly = qDone.weekly,
			loginDay = state.login.day,
			playtimeSteps = state.playtime.claimedSteps,
			rebirths = state.stats.rebirths or 0,
			-- 顔の道具（D-405 ⑥）：その日の入手、日の終わりの持ち数、使った数の累計（stats.face）
			mirrorsGained = sum("mirrors"),
			locketsGained = sum("lockets"),
			mirrorsHeld = state.items.itm_potion_appearance_change or 0,
			locketsHeld = state.items.itm_potion_appearance_keep or 0,
			face = table.clone(stats.face),
		})
		prevGold = state.gold
		finishedDays = d + 1
		if reachedAt then
			if not continueAfter then
				break
			end
			if atMax and atMax.finishedDays == nil then
				atMax.finishedDays = finishedDays
				atMax.dayRowCount = #dayRows
			end
		end
	end

	-- 最後まで回した分（D-405）
	local full = {
		ledger = ledger,
		time = time,
		stats = stats,
		dayRows = dayRows,
		finishedDays = finishedDays,
		merchantStats = Policy.merchantStats,
	}
	if atMax then
		-- 今までの指標は最大の育成に届いた時点の値で測る
		ledger = atMax.ledger
		time = atMax.time
		stats = atMax.stats
		finishedDays = atMax.finishedDays
		local rows = {}
		for i = 1, atMax.dayRowCount do
			rows[i] = dayRows[i]
		end
		dayRows = rows
	end

	return {
		master = master,
		state = state,
		ledger = ledger,
		stats = stats,
		dayRows = dayRows,
		time = time,
		milestones = milestones,
		reachedAt = reachedAt,
		firstLogin = firstLogin,
		dayBase = dayBase,
		finishedDays = finishedDays,
		onlinePerDay = onlinePerDay,
		friends = friends,
		merchantStats = if atMax then atMax.merchantStats else Policy.merchantStats,
		full = full,
	}
end

-- レポート -------------------------------------------------------------------

local function pct(x: number): string
	return string.format("%.1f", x)
end

local function dayOf(t: number, base: number): string
	local sec = t - base
	local d = sec // DAY
	local rem = sec % DAY
	return string.format("%d日目 %02d:%02d", d + 1, rem // 3600, (rem % 3600) // 60)
end

function Days.report(r: any, opts: any, elapsed: number): (string, string)
	local L = r.ledger
	local lines = {
		`# 自動プレイ・1日の流れ（型 {opts.profile}、方針 {opts.policy}、seed {opts.seed}、{opts.days}日）`,
		"",
		`- 1日のオンライン：{r.onlinePerDay}分（ログイン{#Schedule.profiles[opts.profile]}回。tools/autoplay/Schedule.luau。仮）`,
		`- 友達の数（ctx.friendCount）：{r.friends}`,
		`- 進めた暦日数：{r.finishedDays}日 ／ 実行時間：{string.format("%.1f", elapsed)}秒`,
		"",
		"## 最大の育成までの暦日数（D-161）",
		"",
		`定義：{MAX_GROWTH_TEXT}`,
		"",
	}
	if r.reachedAt then
		table.insert(
			lines,
			`- 到達：{dayOf(r.reachedAt, r.dayBase)}（{string.format("%.1f", (r.reachedAt - r.firstLogin) / DAY)}日）`
		)
	else
		table.insert(lines, `- {r.finishedDays}日では未到達`)
	end
	local keys = {
		"初めての転生",
		"初めて最後の転生（上限レベル最大）に到達",
		"初めて1人が最大の育成（最後の転生で上限レベル）",
		"パーティ枠が最大",
		"パーティの全員が最後の転生に到達",
		"最大の育成",
		"完全な育成",
	}
	for _, k in keys do
		local t = r.milestones[k]
		table.insert(lines, `- {k}：{if t then dayOf(t, r.dayBase) else "-"}`)
	end

	-- 1時間あたりの価値（D-161：オンラインはオフラインの10倍以上）
	local on, off = L.value.online, L.value.offline
	local hOn = r.time.online / 3600
	local hOff = r.time.offline / 3600
	local hAct = r.time.offlineActive / 3600
	local function per(v: number, h: number): number
		return if h > 0 then v / h else 0
	end
	local function ratio(a: number, b: number): string
		return if b > 0 then string.format("%.1f倍", a / b) else "-"
	end
	table.insert(lines, "")
	table.insert(
		lines,
		"## 1時間あたりの価値：オンライン／留守番（D-292：ゴールドと宝箱が「留守番が動く上限まで」で10倍以上）"
	)
	table.insert(lines, "")
	table.insert(
		lines,
		`オンライン {string.format("%.1f", hOn)}時間、留守 {string.format("%.1f", hOff)}時間（うち留守番が動く上限までの分 {string.format(
			"%.1f",
			hAct
		)}時間）。`
	)
	table.insert(
		lines,
		"オンラインはオンラインで出した探索（ログアウトの時点で出ていた探索を含む）、留守番は留守番の探索の分。経験値は個人の補正を掛けた後。留守番の探索は経験値を得ない（D-280）ので、経験値の比は参考（目標から外した：D-292）。"
	)
	table.insert(lines, "")
	table.insert(
		lines,
		"| 価値 | オンライン/時 | 留守/時（留守の全時間） | 比 | 留守/時（上限まで） | 比 |"
	)
	table.insert(lines, "| --- | --- | --- | --- | --- | --- |")
	-- 宝箱はレイドの宝箱を含めて数える（D-200）。レイドはオンラインでだけ出せる派遣で、宝箱は帰還ではなく受け取り箱に届く
	for _, row in
		{ { "経験値", "exp" }, { "ゴールド（探索）", "gold" }, { "宝箱", "chests", "raidChests" } }
	do
		local onV = on[row[2]] + (if row[3] then on[row[3]] else 0)
		local a, b, c = per(onV, hOn), per(off[row[2]], hOff), per(off[row[2]], hAct)
		table.insert(
			lines,
			string.format(
				"| %s | %s | %s | %s | %s | %s |",
				row[1],
				short(a),
				short(b),
				ratio(a, b),
				short(c),
				ratio(a, c)
			)
		)
	end
	do
		-- 参考：レイドの宝箱を除いた行（D-200 より前の数え方）
		local a = per(on.chests, hOn)
		local b, c = per(off.chests, hOff), per(off.chests, hAct)
		table.insert(
			lines,
			string.format(
				"| 宝箱（参考：レイドの宝箱を除く） | %s | %s | %s | %s | %s |",
				short(a),
				short(b),
				ratio(a, b),
				short(c),
				ratio(a, c)
			)
		)
	end

	-- 旅の商人（D-198：価格の倍率の見直し）
	do
		local ms = Policy.merchantStats
		local income = 0
		for _, res in { "gold", "chestGold" } do
			for _, n in L.totals[res] do
				income += n
			end
		end
		table.insert(lines, "")
		table.insert(lines, "## 旅の商人（D-198：価格の倍率の見直し）")
		table.insert(lines, "")
		table.insert(
			lines,
			string.format(
				"- 見た品 %d（平均価格 %s）、誰かの装備より良い品 %d、そのうち予算内 %d、買った品 %d（使った額 %s、ゴールドの収入（宝箱込み）の %.2f%%）",
				ms.offers,
				short(if ms.offers > 0 then ms.priceSum / ms.offers else 0),
				ms.upgrades,
				ms.affordable,
				ms.bought,
				short(ms.spent),
				if income > 0 then ms.spent / income * 100 else 0
			)
		)
	end

	-- レイド（D-179：1〜3パーティで倒せたり倒せなかったり）
	do
		local rs = Ledger.raidSummary(L)
		table.insert(lines, "")
		table.insert(lines, "## レイド（D-179：HP とダメージの仮の式の確認）")
		table.insert(lines, "")
		if rs.slots == 0 then
			table.insert(lines, "- 出発なし")
		else
			local function q(p: number): string
				local n = #rs.ratios
				return string.format("%.2f", rs.ratios[math.clamp(math.floor(n * p) + 1, 1, n)])
			end
			table.insert(
				lines,
				string.format(
					"- 出発した時間帯 %d、討伐 %d（%.0f%%）、1時間帯あたりの参加パーティ %.2f",
					rs.slots,
					rs.defeated,
					rs.defeated / rs.slots * 100,
					rs.parties / rs.slots
				)
			)
			table.insert(
				lines,
				`- 1パーティのダメージ÷HP：10%点 {q(0.1)}・中央値 {q(0.5)}・90%点 {q(0.9)}`
			)
			table.insert(
				lines,
				string.format(
					"- 討伐に要ったパーティ数（到着順）：1 = %d、2 = %d、3 = %d、4以上 = %d、参加した全員でも届かない = %d",
					rs.needed[1],
					rs.needed[2],
					rs.needed[3],
					rs.needed[4],
					rs.notEnough
				)
			)
		end
	end

	-- 報酬の入手先の配分（D-160）
	table.insert(lines, "")
	table.insert(lines, "## 報酬の入手先の配分（D-160。%）")
	table.insert(lines, "")
	table.insert(
		lines,
		"ゴールド（直接）は入手先が直接くれた分（探索のゴールドと素材の自動売却・受け取り箱・フレンド）。ゴールド（宝箱込み）は宝箱の中身のゴールドと装備の売却を、宝箱の入手先に足したもの。紹介・商人は表にないが分母に入れる。留守番の探索の分は「冒険」に入れる（D-200）。"
	)
	table.insert(lines, "")
	local header = "| 報酬 | 行 |"
	local sep = "| --- | --- |"
	for _, c in Ledger.COLUMNS do
		header ..= ` {c.name} |`
		sep ..= " --- |"
	end
	header ..= " 合計 |"
	sep ..= " --- |"
	table.insert(lines, header)
	table.insert(lines, sep)
	local rows = {
		{ "ゴールド（直接）", { "gold" }, "gold" },
		{ "ゴールド（宝箱込み）", { "gold", "chestGold" }, "gold" },
		{ "宝箱", { "chests" }, "chests" },
		{ "チケット", { "tickets" }, "tickets" },
		{ "指南書", { "manuals" }, "manuals" }, -- D-330：アイテムごと
		{ "手鏡", { "mirrors" }, "mirrors" },
		{ "ロケット", { "lockets" }, "lockets" },
	}
	-- 目標は src/data/BalanceTargets.luau の配分の行（judge = "share"）から取る（MB）
	local shareTargets = {}
	local METRIC_OF = { gold = "shareGold", chests = "shareChests", tickets = "shareTickets", tools = "shareTools" }
	for _, t in (r.master.balanceTargets and r.master.balanceTargets.targets) or {} do
		if t.judge == "share" then
			for res, m in METRIC_OF do
				if t.metric == m then
					shareTargets[res] = t.columns
				end
			end
		end
	end
	for _, row in rows do
		local shares, total = Ledger.shares(L.totals, row[2])
		local a = `| {row[1]} | 実測 |`
		for _, s in shares do
			a ..= ` {pct(s)} |`
		end
		a ..= ` {short(total)} |`
		table.insert(lines, a)
		if row[1] ~= "ゴールド（宝箱込み）" then
			local b = `| | 目標 |`
			local targets = shareTargets[row[3]] or {}
			for _, col in Ledger.COLUMNS do
				local t = targets[col.key]
				b ..= ` {if t == nil then "—" else tostring(t)} |`
			end
			b ..= " |"
			table.insert(lines, b)
		end
	end
	table.insert(lines, "")
	table.insert(lines, "入手先ごとの量（合計）：")
	table.insert(lines, "")
	local h2 = "| 報酬 |"
	local s2 = "| --- |"
	for _, s in Ledger.SOURCES do
		h2 ..= ` {s} |`
		s2 ..= " --- |"
	end
	table.insert(lines, h2)
	table.insert(lines, s2)
	for _, res in Ledger.RESOURCES do
		local a = `| {res} |`
		for _, s in Ledger.SOURCES do
			a ..= ` {short(L.totals[res][s] or 0)} |`
		end
		table.insert(lines, a)
	end

	-- ゴールドの残高の推移（D-163）
	table.insert(lines, "")
	table.insert(lines, "## ゴールドの残高の推移（D-163：後半に積み上がらないか）")
	table.insert(lines, "")
	table.insert(lines, "| 日 | 収入 | 支出 | 残高 | 残高÷その日の収入 |")
	table.insert(lines, "| --- | --- | --- | --- | --- |")
	for _, d in r.dayRows do
		table.insert(
			lines,
			string.format(
				"| %d | %s | %s | %s | %s |",
				d.day,
				short(d.income),
				short(d.spent),
				short(d.gold),
				if d.income > 0 then string.format("%.2f", d.gold / d.income) else "-"
			)
		)
	end

	-- 日ごとの要約
	table.insert(lines, "")
	table.insert(lines, "## 日ごと")
	table.insert(lines, "")
	table.insert(
		lines,
		"| 日 | 踏破数 | パーティ | 所属 | 最も育った | 最も遅れた | 最深の踏破 | 宝箱(入手) | 未開封 | チケット | レア/レイド(累計) | 商人(累計) | クエスト日/週 | 転生(累計) |"
	)
	table.insert(lines, "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for _, d in r.dayRows do
		table.insert(
			lines,
			string.format(
				"| %d | %d | %d | %d | %s | %s | %s | %.0f | %d | %d | %d/%d | %d | %d/%d | %d |",
				d.day,
				d.cleared,
				d.parties,
				d.roster,
				d.best,
				d.worst,
				d.deepest,
				d.chestsGained,
				d.unopened,
				d.tickets,
				d.rare,
				d.raid,
				d.merchant,
				d.questsDaily,
				d.questsWeekly,
				d.rebirths
			)
		)
	end

	table.insert(lines, "")
	table.insert(lines, "## 出来事")
	table.insert(lines, "")
	for _, ev in r.stats.timeline do
		table.insert(lines, `- {dayOf(ev.at, r.dayBase)} {ev.what}`)
	end
	table.insert(lines, "")
	table.insert(
		lines,
		`雇用 {r.stats.hired}人 ／ 転生 {r.stats.rebirths}回 ／ トレーニングで上げたレベル {r.stats.trainedLevels}`
	)

	-- CSV
	local cols = {
		"day",
		"onlineMin",
		"offlineH",
		"gold",
		"income",
		"goldDirect",
		"spent",
		"cleared",
		"parties",
		"roster",
		"minReb",
		"maxReb",
		"deepest",
		"chestsGained",
		"chestsOpened",
		"unopened",
		"tickets",
		"ticketsGained",
		"rare",
		"raid",
		"merchant",
		"friendChests",
		"questsDaily",
		"questsWeekly",
		"loginDay",
		"playtimeSteps",
		"rebirths",
	}
	local csv = { table.concat(cols, ",") }
	for _, d in r.dayRows do
		local vals = {}
		for _, c in cols do
			local v = d[c]
			if type(v) == "number" and math.abs(v) < 0.005 then
				table.insert(vals, "0")
			elseif type(v) == "number" then
				table.insert(
					vals,
					if math.abs(v) >= 100 or v == math.floor(v)
						then string.format("%.0f", v)
						else string.format("%.2f", v)
				)
			else
				table.insert(vals, tostring(v))
			end
		end
		table.insert(csv, table.concat(vals, ","))
	end
	return table.concat(lines, "\n") .. "\n", table.concat(csv, "\n") .. "\n"
end

-- 実行して out/autoplay/ に Markdown と CSV を保存し、要約を表示する
function Days.main(opts: any, master: any, clock: () -> number)
	local started = clock()
	local r = Days.run(opts, master)
	local elapsed = clock() - started
	local md, csv = Days.report(r, opts, elapsed)
	fs.writeDir("out/autoplay")
	local base = `out/autoplay/{os.date("%Y%m%d-%H%M%S")}-{opts.profile}-{opts.policy}-seed{opts.seed}-{opts.days}d`
	fs.writeFile(base .. ".md", md)
	fs.writeFile(base .. ".csv", csv)
	if opts.quiet then
		print(`保存: {base}.md / .csv（{string.format("%.1f", elapsed)}秒）`)
	else
		print(md)
		print(`保存: {base}.md / {base}.csv`)
	end
end

return Days
