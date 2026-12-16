--!strict
-- ジョブチェンジの試算（D-449・D-450、docs/reports/JobChange_design.md §9）
-- 自動プレイ（1日の流れ）を回し、職の上限レベル（基本職80・レア職90・上位ジョブ100）に届いたパーティの冒険者を、
-- 1日の終わりに転職させる（レベルはそのまま、上限だけ上がる：D-450）。転職すればボットはまた転生できる。
-- 自動プレイのボットは大型ダンジョンに入らない（指南書が手に入らない）ので、指南書は足りている前提で測る。
-- --change no なら転職しない（指南書が1冊も手に入らないとき。基本職は Lv80 で止まる）。
-- 転職の順番は系統の中で 基本職 → レア職 → 上位ジョブ（そこで止める）。ユニークの決まりは JobChange.check に従う。
-- 使い方: lune run tools/sim/jobchange.luau -- --profile heavy --days 40 --seed 1 [--runs 100] [--change no]
-- 測るもの：1日に使った指南書の数、職の段ごとの人数、平均の Lv と基礎能力値、
--   2日ごとに一番強いパーティの大型ダンジョン（塔・時空の歪み）の走破の割合と、特殊能力を外したときの割合
-- 結果は out/sim/jobchange_<profile>_s<seed>_<change>.md に保存する。

local fs = require("@lune/fs")
local process = require("@lune/process")

local Data = require("../../src/data")
local Expedition = require("../../src/core/Expedition")
local GreatDungeon = require("../../src/core/GreatDungeon")
local Growth = require("../../src/core/Growth")
local JobChange = require("../../src/core/JobChange")
local MasterData = require("../../src/core/MasterData")
local Party = require("../../src/core/Party")
local Rng = require("../../src/core/Rng")
local Days = require("../autoplay/Days")
local Policy = require("../autoplay/Policy")
local Schedule = require("../autoplay/Schedule")

local opts: any = { profile = "heavy", days = 60, seed = 1, runs = 100, upperExp = 1, change = "yes", riftScales = "" }
do
	local a = process.args
	for i = 1, #a do
		local k = string.match(a[i], "^%-%-(.+)$")
		if k and a[i + 1] then
			opts[k] = tonumber(a[i + 1]) or a[i + 1]
		end
	end
end

local master = MasterData.load(Data)
Policy.use(Schedule.profilePolicy[opts.profile] or "greedy")
Policy.configure(Schedule.behavior)
-- --upperExp k：上位ジョブの必要経験値の倍率（expMult）を k 倍にして試す
for _, j in master.raw.Jobs do
	if j.isUpper then
		master.jobs[j.id].expMult *= opts.upperExp
	end
end
local GREATS = { "gdg_fallen_angel_tower", "gdg_rift_of_time" }

-- 系統ごとの転職の順番（基本職 → レア職 → 上位ジョブ）
local PATH: { [string]: { string } } = {}
for _, j in master.raw.Jobs do
	PATH[j.line] = PATH[j.line] or {}
end
for line, list in PATH do
	for _, tier in { "base", "rare", "upper" } do
		for _, j in master.raw.Jobs do
			local t = if j.isUpper then "upper" elseif j.isRare then "rare" else "base"
			if j.line == line and t == tier then
				table.insert(list, j.id)
			end
		end
	end
end

-- 次に転職する職（今の職より後ろで、まだ習得していない最初の職）。なければ nil
local function nextJob(adv: any): string?
	local path = PATH[master.jobs[adv.jobId].line]
	local at = table.find(path, adv.jobId) or 0
	for i = at + 1, #path do
		local id = path[i]
		if not (adv.mastered and adv.mastered[id]) and JobChange.check(adv, id, master) == nil then
			return id
		end
	end
	return nil
end

-- 大型ダンジョンを runs 回、層を順に試した走破の割合（noAbility なら特殊能力を外す）
-- noAbility：true なら特殊能力を全部外す。文字列ならその種類（cover など）だけ外す
local function clearRate(snaps: { any }, dungeon: any, noAbility: any, seed: number): number
	local list = snaps
	if noAbility then
		list = {}
		for _, s in snaps do
			local c = table.clone(s)
			if noAbility == true or (c.ability and c.ability.kind == noAbility) then
				c.ability = nil
			end
			table.insert(list, c)
		end
	end
	local rng = Rng.new(seed)
	local clears = 0
	for _ = 1, opts.runs do
		local hp, battleIndex = nil, 0
		local reviveUsed = false
		local ok = true
		for i = 1, GreatDungeon.layerCount(dungeon) do
			local log = Expedition.simulate({
				seed = rng:nextU32(),
				departAt = 0,
				dungeonId = dungeon.id,
				members = list,
				layer = {
					index = i,
					startHp = hp,
					battleIndex = battleIndex,
					withTravel = i == 1,
					reviveUsed = reviveUsed,
				},
			}, master)
			if log.result ~= "clear" then
				ok = false
				break
			end
			hp, battleIndex = log.hpEnd, log.battleIndexEnd
			reviveUsed = reviveUsed or log.reviveUsedEnd == true
		end
		if ok then
			clears += 1
		end
	end
	return clears / opts.runs
end

-- 特殊能力の強さの段（今の値 → 弱めた案）。一番強いパーティを、能力だけ入れ替えて測る
local VARIANTS = {
	{
		name = "元",
		cover = { kind = "cover", damageMult = 0.5 },
		assassinate = { kind = "assassinate", chance = 0.08 },
		openingStrike = { kind = "openingStrike", mult = 2, bossMult = 2.5 },
		revive = { kind = "revive", hpRate = 0.3 },
	},
	{
		name = "弱1",
		cover = { kind = "cover", damageMult = 0.7 },
		assassinate = { kind = "assassinate", chance = 0.05 },
		openingStrike = { kind = "openingStrike", mult = 1.6, bossMult = 1.8 },
		revive = { kind = "revive", hpRate = 0.2 },
	},
	{
		name = "弱2（今のデータ）",
		cover = { kind = "cover", damageMult = 0.85 },
		assassinate = { kind = "assassinate", chance = 0.03 },
		openingStrike = { kind = "openingStrike", mult = 1.3, bossMult = 1.4 },
		revive = { kind = "revive", hpRate = 0.1 },
	},
	{
		name = "弱3",
		cover = { kind = "cover", damageMult = 0.95 },
		assassinate = { kind = "assassinate", chance = 0.015 },
		openingStrike = { kind = "openingStrike", mult = 1.15, bossMult = 1.2 },
		revive = { kind = "revive", hpRate = 0.05 },
	},
}
local function variantRate(snaps: { any }, dungeon: any, v: any, seed: number): number
	local list = {}
	for _, sn in snaps do
		local c = table.clone(sn)
		if c.ability then
			c.ability = v[c.ability.kind]
		end
		table.insert(list, c)
	end
	return clearRate(list, dungeon, false, seed)
end

local function tierOf(jobId: string): string
	local j = master.jobs[jobId]
	return if j.isUpper then "upper" elseif j.isRare then "rare" else "base"
end
local probes = {}
local dayRows = {}
local firstChange: number? = nil

-- --riftScales 1.2,1.5：時空の歪みの敵の基本の強さ（base）を倍率ごとに試す（マスターデータは変えない）
local riftScales: { number } = {}
for v in string.gmatch(tostring(opts.riftScales), "[^,]+") do
	table.insert(riftScales, assert(tonumber(v)))
end

local function probe(state: any, day: number)
	local row = { day = day, great = {}, scaled = {} }
	for _, id in GREATS do
		local dungeon = master.dungeons[id]
		local best, bestNo, bestJobs, bestSnaps = -1, 0, "", nil
		for pi = 1, #state.parties do
			if not Party.isEmpty(state.parties[pi]) then
				local snaps = Party.snapshots(state, pi, master)
				local r = clearRate(snaps, dungeon, false, opts.seed * 7919 + pi)
				if r > best then
					local jobs = {}
					for _, sn in snaps do
						local a = state.adventurers[sn.uid]
						table.insert(jobs, `{(string.gsub(sn.jobId, "^job_", ""))}{a and a.level or ""}`)
					end
					best, bestJobs = r, table.concat(jobs, "/")
					bestNo = clearRate(snaps, dungeon, true, opts.seed * 7919 + pi)
					bestSnaps = snaps
				end
			end
		end
		row.great[id] = { rate = best, noAbility = bestNo, jobs = bestJobs }
		-- 特殊能力の強さの段ごとの割合（上位ジョブがいるときだけ）
		local hasAbility = false
		for _, sn in bestSnaps or {} do
			hasAbility = hasAbility or sn.ability ~= nil
		end
		if bestSnaps and hasAbility then
			local parts = {}
			for _, v in VARIANTS do
				table.insert(
					parts,
					`{v.name} {math.floor(variantRate(bestSnaps, dungeon, v, opts.seed * 7919) * 100 + 0.5)}%`
				)
			end
			row.great[id].ablate = table.concat(parts, "・")
		end
	end
	-- 時空の歪みを倍率ごとに：一番強いパーティ（能力あり・なし）と、能力が全部そろったパーティ（4系統の上位ジョブ）
	local rift = master.dungeons.gdg_rift_of_time
	local base = rift.base
	for _, k in riftScales do
		rift.base = {
			hp = math.floor(base.hp * k),
			atk = math.floor(base.atk * k),
			pdef = math.floor(base.pdef * k),
			mdef = math.floor(base.mdef * k),
		}
		local best, bestNo = 0, 0
		for pi = 1, #state.parties do
			if not Party.isEmpty(state.parties[pi]) then
				local snaps = Party.snapshots(state, pi, master)
				local r = clearRate(snaps, rift, false, opts.seed * 7919 + pi)
				if r >= best then
					best = r
					bestNo = clearRate(snaps, rift, true, opts.seed * 7919 + pi)
				end
			end
		end
		table.insert(
			row.scaled,
			string.format(
				"×%s %d%%（%d%%）",
				tostring(k),
				math.floor(best * 100 + 0.5),
				math.floor(bestNo * 100 + 0.5)
			)
		)
		rift.base = base
	end
	table.insert(probes, row)
end

Days.run({
	profile = opts.profile,
	days = opts.days,
	seed = opts.seed,
	quiet = true,
	continueAfterMaxGrowth = true,
	onDayEnd = function(state, day, _t)
		local used, members, statSum, levelSum, rebirthSum = 0, 0, 0, 0, 0
		local tiers = { base = 0, rare = 0, upper = 0 }
		for i = 1, #state.parties do
			for _, uid in state.parties[i].slots do
				local adv = state.adventurers[uid]
				if adv then
					Growth.markMastery(adv, master)
					if opts.change == "yes" and adv.level >= Growth.jobLevelCap(adv, master) then
						local to = nextJob(adv)
						if to then
							-- 転職（ChangeJob と同じ：レベルはそのまま、上限だけ変わる。探索中でも測るために直接変える）
							for _, slot in JobChange.unequippableSlots(state, adv, to, master) do
								state.equipment[adv.equipment[slot]].equippedBy = nil
								adv.equipment[slot] = nil
							end
							adv.jobId = to
							Growth.syncLevelCap(adv, master)
							Growth.markMastery(adv, master)
							used += 1
							firstChange = firstChange or day
						end
					end
					members += 1
					levelSum += adv.level
					rebirthSum += adv.rebirthCount
					tiers[tierOf(adv.jobId)] += 1
					for _, v in adv.baseStats do
						statSum += v
					end
				end
			end
		end
		local n = math.max(1, members)
		table.insert(dayRows, {
			day = day,
			used = used,
			tiers = tiers,
			level = levelSum / n,
			rebirth = rebirthSum / n,
			stat = statSum / n,
		})
		if day >= 4 and day % 2 == 0 then
			probe(state, day)
		end
	end,
}, master)

-- 表にする
local lines = {
	`# ジョブチェンジの試算（{opts.profile}・{opts.days}日・seed {opts.seed}・大型は{opts.runs}回・転職 {opts.change}）`,
	"",
	if opts.change == "yes"
		then "指南書は足りている前提。職の上限レベルに届いたパーティの冒険者を、1日の終わりに系統の中で 基本職 → レア職 → 上位ジョブ と転職させた（レベルはそのまま：D-450）。"
		else "転職しない（指南書が手に入らないとき）。",
	"",
	`- 初めて転職した日：{firstChange or "—"}日目`,
	"",
	"## 日ごと（パーティの冒険者）",
	"",
	"| 日 | 指南書を使った数 | 基本職 / レア職 / 上位 | 平均 Lv | 平均の転生回数 | 基礎能力値の合計（1人の平均） |",
	"| --- | --- | --- | --- | --- | --- |",
}
for _, r in dayRows do
	table.insert(
		lines,
		string.format(
			"| %d | %d | %d / %d / %d | %.1f | %.1f | %d |",
			r.day,
			r.used,
			r.tiers.base,
			r.tiers.rare,
			r.tiers.upper,
			r.level,
			r.rebirth,
			math.floor(r.stat)
		)
	)
end
table.insert(lines, "")
table.insert(
	lines,
	"## 大型ダンジョンの走破の割合（一番強いパーティ。かっこは特殊能力を外したとき。職の後ろは Lv）"
)
table.insert(lines, "")
table.insert(lines, "| 日 | 堕天使の塔 | 職 | 時空の歪み | 職 |")
table.insert(lines, "| --- | --- | --- | --- | --- |")
local function pct(x: number): string
	return string.format("%d%%", math.floor(x * 100 + 0.5))
end
for _, p in probes do
	local a, b = p.great.gdg_fallen_angel_tower, p.great.gdg_rift_of_time
	for _, g in { a, b } do
		if g.ablate then
			g.jobs ..= `（能力の段：{g.ablate}）`
		end
	end
	table.insert(
		lines,
		`| {p.day} | {pct(a.rate)}（{pct(a.noAbility)}） | {a.jobs} | {pct(b.rate)}（{pct(b.noAbility)}） | {b.jobs}{if #p.scaled
				> 0
			then "（歪みの強さ：" .. table.concat(p.scaled, "・") .. "）"
			else ""} |`
	)
end
local text = table.concat(lines, "\n")
print(text)
fs.writeDir("out/sim")
fs.writeFile(`out/sim/jobchange_{opts.profile}_s{opts.seed}_{opts.change}.md`, text)
