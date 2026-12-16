--!strict
-- 大型ダンジョンの試算（D-441、docs/reports/GreatDungeon_design.md §7）
-- 自動プレイ（1日の流れ）を回し、大型ダンジョンが解放された日と、その数日後のパーティで、層を順に何回も試す。
-- 自動プレイのボットは大型ダンジョンに入らないので、ボットの行動は変えずに「その時点のパーティなら」を測る。
-- 使い方: lune run tools/sim/great.luau -- --profile core --days 40 --seed 1 [--runs 200]
-- 測るもの（大型ごと・時点ごと）：
--   層ごとの「入った回数のうち抜けた割合」（キャンプで見る目安：全回=Safe、30%以上=Fair、それ未満=Hard 以下）
--   出発から数えて走破した割合、1層の再生の秒（中央値）、走破までの宝箱の数
--   --dungeon <id> --scales 1,0.8,0.6：そのダンジョンだけ、敵の基本の強さ（base）を倍率ごとに試す（数値を決めるため。マスターデータは変えない）
-- 結果は out/sim/great_<profile>_s<seed>.md に保存する。

local fs = require("@lune/fs")
local process = require("@lune/process")

local Data = require("../../src/data")
local Expedition = require("../../src/core/Expedition")
local GreatDungeon = require("../../src/core/GreatDungeon")
local MasterData = require("../../src/core/MasterData")
local Party = require("../../src/core/Party")
local Rng = require("../../src/core/Rng")
local Days = require("../autoplay/Days")
local Policy = require("../autoplay/Policy")
local Schedule = require("../autoplay/Schedule")

local opts: any = { profile = "core", days = 40, seed = 1, runs = 200 }
do
	local a = process.args
	for i = 1, #a do
		local k = string.match(a[i], "^%-%-(.+)$")
		if k and a[i + 1] then
			opts[k] = tonumber(a[i + 1]) or a[i + 1]
		end
	end
end

-- 解放の日から何日後に測るか（0 = 解放したその日のパーティ）
local PROBE_AFTER = { 0, 3, 7, 14, 21, 28 }

local master = MasterData.load(Data)
Policy.use(Schedule.profilePolicy[opts.profile] or "greedy")
Policy.configure(Schedule.behavior)

type LayerStat = { entered: number, cleared: number, secs: { number } }
type Probe = {
	dungeonId: string,
	day: number,
	after: number,
	partyIndex: number,
	levels: string,
	layers: { LayerStat },
	fullClears: number,
	chestsOnClear: number,
	clearSecs: number,
	manualsPerRun: number,
	runs: number,
	scale: number?,
}

local function median(t: { number }): number
	if #t == 0 then
		return 0
	end
	local c = table.clone(t)
	table.sort(c)
	return c[math.ceil(#c / 2)]
end

-- 1つのパーティで、大型ダンジョンを runs 回、層を順に試す（抜けたら次の層へ：Go Deeper を押し続ける）
local function measure(snaps: { any }, dungeon: any, runs: number, seed: number): any
	local count = GreatDungeon.layerCount(dungeon)
	local layers: { LayerStat } = {}
	for i = 1, count do
		layers[i] = { entered = 0, cleared = 0, secs = {} }
	end
	local rng = Rng.new(seed)
	local fullClears, chestsOnClear = 0, 0
	local clearSecs, manuals = {}, 0
	local minRank = master.raw.LootTables.chest.potionMinRank
	local chance = if dungeon.jobPotionTargets then dungeon.jobPotionChance else 0
	for _ = 1, runs do
		local hp, battleIndex = nil, 0
		local reviveUsed = false
		local chests = 0
		local secs, travel = 0, 0
		local cleared = true
		for i = 1, count do
			local log = Expedition.simulate({
				seed = rng:nextU32(),
				departAt = 0,
				dungeonId = dungeon.id,
				members = snaps,
				layer = {
					index = i,
					startHp = hp,
					battleIndex = battleIndex,
					withTravel = i == 1,
					reviveUsed = reviveUsed,
				},
			}, master)
			local st = layers[i]
			st.entered += 1
			table.insert(st.secs, log.replaySeconds)
			secs += log.replaySeconds
			if i == 1 then
				travel = log.travelSeconds
			end
			if log.result ~= "clear" then
				cleared = false
				break
			end
			st.cleared += 1
			chests += #log.rewards.chests
			for _, c in log.rewards.chests do
				if c.rank >= minRank then
					manuals += chance -- 宝箱の指南書の期待値（D-446。大墳墓）
				end
			end
			hp, battleIndex = log.hpEnd, log.battleIndexEnd
			reviveUsed = reviveUsed or log.reviveUsedEnd == true
		end
		if cleared then
			fullClears += 1
			chestsOnClear += chests
			table.insert(clearSecs, travel * 2 + secs)
			if dungeon.clearJobManuals then
				manuals += dungeon.clearJobManuals.chance -- 2回目からの走破の期待値（D-448。世界樹。確実枠は入れない）
			end
		end
	end
	return {
		layers = layers,
		fullClears = fullClears,
		chestsOnClear = chestsOnClear,
		clearSecs = median(clearSecs),
		manualsPerRun = manuals / runs,
	}
end

-- 一番深くまで行けるパーティ（走破の割合 → 抜けた層の数の合計）で測る
local function probeOne(state: any, dungeonId: string, day: number, after: number): Probe?
	local dungeon = master.dungeons[dungeonId]
	local best: any = nil
	for pi = 1, #state.parties do
		if not Party.isEmpty(state.parties[pi]) then
			local snaps = Party.snapshots(state, pi, master)
			local r = measure(snaps, dungeon, opts.runs, opts.seed * 7919 + pi)
			local depth = 0
			for _, st in r.layers do
				depth += st.cleared
			end
			local key = r.fullClears * 1e6 + depth
			if best == nil or key > best.key then
				local lv = {}
				for _, sn in snaps do
					local adv = state.adventurers[sn.uid]
					table.insert(lv, `{adv.level}r{adv.rebirthCount}`)
				end
				best = { key = key, r = r, pi = pi, levels = table.concat(lv, "/") }
			end
		end
	end
	if best == nil then
		return nil
	end
	return {
		dungeonId = dungeonId,
		day = day,
		after = after,
		partyIndex = best.pi,
		levels = best.levels,
		layers = best.r.layers,
		fullClears = best.r.fullClears,
		chestsOnClear = best.r.chestsOnClear,
		clearSecs = best.r.clearSecs,
		manualsPerRun = best.r.manualsPerRun,
		runs = opts.runs,
	}
end

local unlockDay: { [string]: number } = {}
local probes: { Probe } = {}

local scales: { number } = {}
if opts.dungeon and opts.scales then
	for v in string.gmatch(tostring(opts.scales), "[^,]+") do
		local k = tonumber(v)
		assert(k, `倍率が数でない: {v}`)
		table.insert(scales, k)
	end
end

-- 測って probes に足す（--scales があればそのダンジョンは倍率ごとに）
local function probe(state: any, dungeonId: string, day: number, after: number)
	if opts.dungeon and dungeonId ~= opts.dungeon then
		return -- --dungeon のときはそのダンジョンだけ測る
	end
	local list = if dungeonId == opts.dungeon and #scales > 0 then scales else { 1 }
	local dungeon = master.dungeons[dungeonId]
	local base = dungeon.base
	for _, k in list do
		dungeon.base = {
			hp = math.floor(base.hp * k),
			atk = math.floor(base.atk * k),
			pdef = math.floor(base.pdef * k),
			mdef = math.floor(base.mdef * k),
		}
		local p = probeOne(state, dungeonId, day, after)
		dungeon.base = base
		if p then
			p.scale = k
			table.insert(probes, p)
		end
	end
end
local T0 = 1767225600 - Schedule.tzOffsetHours * 3600

local function dayOf(t: number): number
	return math.floor((t - T0) / 86400) + 1
end

local run = Days.run({
	profile = opts.profile,
	days = opts.days,
	seed = opts.seed,
	quiet = true,
	continueAfterMaxGrowth = true,
	onUnlock = function(state, dungeonId, at)
		if GreatDungeon.isGreat(dungeonId, master) then
			local d = dayOf(at)
			unlockDay[dungeonId] = d
			probe(state, dungeonId, d, 0)
		end
	end,
	onDayEnd = function(state, day, _t)
		for id, d in unlockDay do
			for _, after in PROBE_AFTER do
				if after > 0 and day == d + after then
					probe(state, id, day, after)
				end
			end
		end
	end,
}, master)
local _ = run

-- 表にする
local function pct(n: number, d: number): string
	if d == 0 then
		return "—"
	end
	return string.format("%d%%", math.floor(n / d * 100 + 0.5))
end

local lines = {
	`# 大型ダンジョンの試算（{opts.profile}・{opts.days}日・seed {opts.seed}・{opts.runs}回）`,
	"",
	"層の欄は「その層に入った回数のうち抜けた割合（入った回数）／1層の再生の秒の中央値」。",
	"キャンプの目安：100% = Safe、30%以上 = Fair、それ未満 = Hard 以下（D-352）。",
	"走破の秒＝往復＋全層の再生（キャンプで待つ時間は入れない）の中央値。指南書／回＝1回出したときの期待値（D-446。抜けた層の宝箱を数える＝落ちる層の手前のキャンプで帰った場合）。",
	"指南書／時＝走破の秒で出し続けたとき（オンラインで毎回すぐ Go Deeper を押す。1つの大型に1パーティ）。",
	"",
}
for _, g in master.greatDungeonList do
	table.insert(lines, `## {g.name}（{g.id}）`)
	if unlockDay[g.id] == nil then
		table.insert(lines, "")
		table.insert(lines, `{opts.days}日のうちに解放されなかった。`)
		table.insert(lines, "")
		continue
	end
	table.insert(lines, "")
	table.insert(lines, `解放：{unlockDay[g.id]}日目`)
	table.insert(lines, "")
	local count = GreatDungeon.layerCount(g)
	local head = { "| 時点 | パーティ（Lv・r=転生） |" }
	local sep = { "| --- | --- |" }
	for i = 1, count do
		table.insert(head, ` 層{i} |`)
		table.insert(sep, " --- |")
	end
	table.insert(head, " 走破 | 走破の宝箱 | 走破の秒 | 指南書／回 | 指南書／時 |")
	table.insert(sep, " --- | --- | --- | --- | --- |")
	table.insert(lines, table.concat(head))
	table.insert(lines, table.concat(sep))
	for _, p in probes do
		if p.dungeonId == g.id then
			local row = {
				`| {p.day}日目（+{p.after}）{if p.scale and p.scale ~= 1 then ` ×{p.scale}` else ""} | P{p.partyIndex}（{p.levels}） |`,
			}
			for i = 1, count do
				local st = p.layers[i]
				if st.entered == 0 then
					table.insert(row, " — |")
				else
					table.insert(row, ` {pct(st.cleared, st.entered)}（{st.entered}）／{median(st.secs)}秒 |`)
				end
			end
			local avgChests = if p.fullClears > 0 then string.format("%.1f", p.chestsOnClear / p.fullClears) else "—"
			local perHour = if p.clearSecs > 0
				then string.format("%.1f", p.manualsPerRun * 3600 / p.clearSecs)
				else "—"
			table.insert(
				row,
				` {pct(p.fullClears, p.runs)} | {avgChests} | {if p.clearSecs > 0 then p.clearSecs else "—"} | {string.format(
					"%.3f",
					p.manualsPerRun
				)} | {perHour} |`
			)
			table.insert(lines, table.concat(row))
		end
	end
	table.insert(lines, "")
end

local text = table.concat(lines, "\n")
print(text)
fs.writeDir("out/sim")
fs.writeFile(`out/sim/great_{opts.profile}_s{opts.seed}.md`, text)
