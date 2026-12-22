--!strict
-- 自動プレイ1回の記録（節目の時刻・日ごとの状態・供給と消費）を、比較の画面（tools/balance/lab.py）のために集める。
-- ゲームのルールも目標も持たない。ダンジョン・職・拡張・上限レベルが増えても、マスターデータから名前を引くのでそのまま出る。
-- 節目の時刻：onl＝遊んだ時間の累計（秒。留守の間は進まない）、day＝最初のログインからの日数

local Record = {}

local DAY = 86400
local LEVEL_STEP = 10 -- レベルの節目の刻み

export type Collector = {
	master: any,
	first: number?,
	onl: number, -- 終わったログインの分
	login: number?,
	marks: { any },
	seen: { [string]: boolean },
	days: { any },
	topLevel: number,
}

function Record.new(master: any): Collector
	return { master = master, first = nil, onl = 0, login = nil, marks = {}, seen = {}, days = {}, topLevel = 0 }
end

local function onlineAt(c: Collector, at: number): number
	return c.onl + (if c.login then math.max(0, at - c.login) else 0)
end

-- kind：dungeon・great・rebirth・expansion・level・rarity・unique・job・growth
local function mark(c: Collector, key: string, kind: string, name: string, at: number)
	if c.seen[key] or c.first == nil then
		return
	end
	c.seen[key] = true
	table.insert(c.marks, { key = key, kind = kind, name = name, onl = onlineAt(c, at), day = (at - c.first) / DAY })
end

local function dungeonKind(master: any, id: string): string
	return if master.dungeons[id].layerFloors then "great" else "dungeon"
end

function Record.trace(c: Collector): (any, boolean) -> ()
	local master = c.master
	return function(ev: any, _online: boolean)
		local t = ev.type
		if t == "Login" then
			c.first = c.first or ev.at
			c.login = ev.at
		elseif t == "Logout" then
			c.onl = onlineAt(c, ev.at)
			c.login = nil
		elseif t == "DungeonUnlocked" then
			local d = master.dungeons[ev.dungeonId]
			mark(c, `unlock:{d.id}`, "unlock", `{d.name} 解放`, ev.at)
		elseif t == "FirstClear" then
			local d = master.dungeons[ev.dungeonId]
			mark(c, `clear:{d.id}`, dungeonKind(master, d.id), `{d.name} 初回踏破`, ev.at)
		elseif t == "Reborn" then
			mark(
				c,
				`rebirth:{ev.rebirthCount}`,
				"rebirth",
				`{ev.rebirthCount}回目の転生（先頭の1人）`,
				ev.at
			)
		elseif t == "Expanded" then
			local e = master.expansions[ev.expansionId]
			mark(c, `exp:{e.id}:{ev.value}`, "expansion", `{e.name} {ev.value}`, ev.at)
		elseif t == "LevelUp" then
			if ev.level > c.topLevel then
				for lv = (c.topLevel // LEVEL_STEP + 1) * LEVEL_STEP, ev.level, LEVEL_STEP do
					mark(c, `level:{lv}`, "level", `Lv{lv}（先頭の1人）`, ev.at)
				end
				c.topLevel = ev.level
			end
		elseif t == "UniqueJoined" then
			mark(c, `unique:{ev.uniqueId}`, "unique", `{master.uniques[ev.uniqueId].name} 加入`, ev.at)
		elseif t == "JobChanged" then
			local j = master.jobs[ev.to]
			mark(c, "job:first", "job", "初めての転職", ev.at)
			if j.isUpper then
				mark(c, "job:upper", "job", "初めての上位ジョブ", ev.at)
			end
		elseif t == "ChestsOpened" then
			for _, list in { ev.normal or {}, ev.special or {} } do
				for _, res in list do
					local rarity = if res.rank then master.raw.Rarities[res.rank] else nil
					if rarity then
						mark(
							c,
							`chest:{res.rank}`,
							"rarity",
							`{rarity.name or rarity.id}の宝箱（初めて）`,
							ev.at
						)
					end
				end
			end
		elseif t == "MaxGrowth" then
			mark(c, "growth:max", "growth", "最大の育成（指南書なしの天井）", ev.at)
		elseif t == "FullGrowth" then
			mark(c, "growth:full", "growth", "完全な育成（全員が上位ジョブ最大）", ev.at)
		end
	end
end

-- 1日の終わりの状態。flowDay は Flow.takeDay、stock は Flow.snapshot
function Record.day(c: Collector, state: any, day: number, flowDay: any, stock: any)
	local n, lvSum, rbSum, lvMax = 0, 0, 0, 0
	for _, p in state.parties do
		for _, uid in p.slots do
			local a = state.adventurers[uid]
			if a then
				n += 1
				lvSum += a.level
				rbSum += a.rebirthCount
				lvMax = math.max(lvMax, a.level)
			end
		end
	end
	table.insert(c.days, {
		day = day,
		onl = c.onl,
		stock = stock,
		flow = flowDay,
		level = if n > 0 then lvSum / n else 0,
		levelMax = lvMax,
		rebirth = if n > 0 then rbSum / n else 0,
		parties = state.expansions.partySlots,
	})
end

function Record.finish(c: Collector): any
	return { marks = c.marks, days = c.days, dungeonCount = #c.master.dungeonList }
end

return Record
