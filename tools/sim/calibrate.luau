--!strict
-- ダンジョンの数値を自動調整して src/data/Dungeons.luau を生成する（D-069）
-- 使い方: lune run tools/sim/calibrate [-- --runs 600] [--deep-only]
--   --deep-only：深層（deepOf：D-407）だけを作り直す。ほかの行は今の src/data/Dungeons.luau をそのまま使う
--
-- 各ダンジョンについて、テンプレートの想定段階のパーティ（バランス編成）で
--   1. 罠レベル  ：罠回避率が trapEvade になる値
--   2. 強さ      ：踏破率が targetClear になるよう、ratios 全体の倍率を二分探索
--   3. 距離      ：地図の上の距離から決める（mapStuds ÷ STUDS_PER_DISTANCE。馬車はどこへも同じ速さ：D-343）
--   4. 経験値    ：次の段階に進む手前のレベルで、5回の探索で1レベル上がる値（転生の経験値ボーナス込み）
--   5. ゴールド  ：tier に応じた等比（経済は M5 で調整）
--   6. 強さの倍率：テンプレートの strengthMult を base に掛ける（D-403。経験値を決めた後）
-- 深層（テンプレートの deepOf：D-407）はシミュレーションしない。深層でない一番後ろの行の大きさ × deepMult で作る
--   （経験値・罠レベル・基準俊敏は同じ。DungeonTemplates の deepOf の説明）。
-- 宝箱の表（chestRarityWeights）と報酬のゴールドの基準額（rewardGoldBase、D-198）は
-- テンプレートの値をそのまま写す。
-- を決める。

local fs = require("@lune/fs")
local process = require("@lune/process")

local Data = require("../../src/data")
local Expedition = require("../../src/core/Expedition")
local Formulas = require("../../src/core/Formulas")
local MasterData = require("../../src/core/MasterData")
local Rng = require("../../src/core/Rng")
local Stages = require("./Stages")
local Templates = require("./DungeonTemplates")

local RUNS = 600
local DEEP_ONLY = false
for i, a in process.args do
	if a == "--runs" then
		RUNS = tonumber(process.args[i + 1]) or RUNS
	elseif a == "--deep-only" then
		DEEP_ONLY = true
	end
end
local current = {} -- 今の Dungeons.luau の行（--deep-only のとき使う）
for _, d in Data.Dungeons do
	current[d.id] = d
end

local DEFAULT_CLEAR = 0.60
local DEFAULT_TRAP_EVADE = 0.65
local RUNS_PER_LEVEL = 5
-- 地図の距離（スタッド）÷ これ ＝ distance。片道秒 ＝ distance × travelSecondsPerDistance なので、馬車の速さは
-- STUDS_PER_DISTANCE ÷ travelSecondsPerDistance（1.6 スタッド／秒）。商人・マップイベントの場所（MapEvents）と同じ（D-343）
local STUDS_PER_DISTANCE = 16
local GOLD_BASE, GOLD_GROWTH = 15, 1.45

local function cloneDeep(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = cloneDeep(x)
	end
	return out
end

-- テンプレートから仮のダンジョン行を作る
local rows = {}
for i, t in Templates do
	rows[i] = {
		id = t.id,
		name = t.name,
		nameEn = t.nameEn, -- D-231 ⑥
		tier = i,
		floors = t.floors,
		distance = 1,
		refAgi = 10,
		terrainTags = t.terrainTags,
		base = { hp = 10, atk = 1, pdef = 0, mdef = 0 },
		monsters = t.monsters,
		bosses = t.bosses,
		trapLevel = 1,
		trapDamageRate = t.trapDamageRate,
		campSeconds = t.campSeconds, -- D-344
		chestRarityWeights = t.chestRarityWeights,
		rewardGoldBase = t.rewardGoldBase, -- D-198
		battleReward = { exp = 100, gold = math.floor(GOLD_BASE * GOLD_GROWTH ^ (i - 1) + 0.5) },
		sellableItems = t.sellableItems,
		jobPotionTargets = t.jobPotionTargets,
		unlockAfterClear = if i > 1 then Templates[i - 1].id else nil,
		unlockGold = t.unlockGold, -- D-279
		deepOf = t.deepOf, -- D-407
	}
end

local data = cloneDeep(Data)
data.Dungeons = rows
local master = MasterData.load(data)
local K = master.K

local function snapsFor(stageIndex: number): { any }
	local out = {}
	for _, d in Stages.party(master, stageIndex, "balanced") do
		table.insert(out, Formulas.memberSnapshot(d, master))
	end
	return out
end

local function runMany(dungeonId: string, snaps: { any }, n: number)
	local clears, expPerMember, times = 0, 0, {}
	for r = 1, n do
		local log = Expedition.simulate({
			seed = Rng.derive(777, r),
			departAt = 0,
			dungeonId = dungeonId,
			members = snaps,
		}, master)
		if log.result == "clear" then
			clears += 1
		end
		local e = 0
		for _, v in log.rewards.exp do
			e += v
		end
		expPerMember += e / #snaps
		table.insert(times, log.totalSeconds)
	end
	table.sort(times)
	return clears / n, expPerMember / n, times[math.ceil(n / 2)]
end

local function avgAtk(snaps: { any }): number
	local s = 0
	for _, x in snaps do
		s += x.atk
	end
	return s / #snaps
end

local lines = {}
local EXP_PER_SEC_GROWTH = 1.08 -- D-097
-- ダンジョンの経験値の基準にする倍率（M6 時点の周回1の倍率で固定）
local EXP_REF_MULT = 1.31
local prevExpPerSec: number? = nil
local lastGrowth: any = nil -- 深層でない一番後ろの行（深層の大きさの元：D-407）
local lastGrowthTemplate: any = nil
for i, t in Templates do
	local row = master.dungeons[t.id]
	if t.deepOf then
		-- 深層（D-407）：最後のダンジョンの大きさ × deepMult。経験値・罠レベル・基準俊敏は同じ。距離は元のダンジョンの地図の場所
		local g = assert(lastGrowth, "深層の前に成長のダンジョンが要る")
		local scale = g.base.hp / lastGrowthTemplate.ratios.hp
		row.base = {
			hp = math.max(1, math.floor(t.ratios.hp * scale * t.deepMult + 0.5)),
			atk = math.max(1, math.floor(t.ratios.atk * scale * t.deepMult * 10 + 0.5) / 10),
			pdef = math.floor(t.ratios.pdef * scale * t.deepMult + 0.5),
			mdef = math.floor(t.ratios.mdef * scale * t.deepMult + 0.5),
		}
		row.trapLevel = g.trapLevel
		row.refAgi = g.refAgi
		row.battleReward.exp = g.battleReward.exp
		row.distance = math.floor(t.mapStuds / STUDS_PER_DISTANCE * 100 + 0.5) / 100
		print(
			string.format(
				"%-6s %-12s 深層 ×%.2f HP%7d 攻%6d 物防%6d 魔防%6d 罠Lv%4d 距離%5.1f 経験値%7d",
				tostring(i),
				t.name,
				t.deepMult,
				row.base.hp,
				row.base.atk,
				row.base.pdef,
				row.base.mdef,
				row.trapLevel,
				row.distance,
				row.battleReward.exp
			)
		)
		table.insert(lines, row)
		continue
	end
	if DEEP_ONLY then
		-- 今の値をそのまま使う（シミュレーションしない）
		local cur = assert(current[t.id], `今の Dungeons.luau にない: {t.id}`)
		row.base = table.clone(cur.base)
		row.trapLevel = cur.trapLevel
		row.refAgi = cur.refAgi
		row.distance = cur.distance
		row.battleReward = table.clone(cur.battleReward)
		lastGrowth, lastGrowthTemplate = row, t
		table.insert(lines, row)
		continue
	end
	local snaps = snapsFor(t.stage)
	local stage = Stages.list[t.stage]

	-- 1. 罠レベル（D-017）
	local dexSum, agiSum = 0, 0
	for _, s in snaps do
		dexSum += s.dex * s.trapDexMult
		agiSum += s.agi
	end
	local e = t.trapEvade or DEFAULT_TRAP_EVADE
	row.trapLevel = math.max(1, math.floor(dexSum * (1 - e) / (e * K.trapK) + 0.5))
	row.refAgi = math.max(1, math.floor(agiSum / #snaps + 0.5))

	-- 2. 強さ：踏破率が目標になる倍率を対数二分探索
	local target = t.targetClear or DEFAULT_CLEAR
	local ref = avgAtk(snaps)
	local function apply(scale: number)
		row.base = {
			hp = math.max(1, math.floor(t.ratios.hp * ref * scale + 0.5)),
			-- 攻撃力は小数1桁（D-345）。値が小さい（10〜30）ので整数だと1刻みで踏破率が10%以上跳ねる。
			-- 戦闘ごとの値は monsterStats が倍率を掛けてから切り捨てる
			atk = math.max(1, math.floor(t.ratios.atk * ref * scale * 10 + 0.5) / 10),
			pdef = math.floor(t.ratios.pdef * ref * scale + 0.5),
			mdef = math.floor(t.ratios.mdef * ref * scale + 0.5),
		}
	end
	local lo, hi = math.log(0.05), math.log(20)
	for _ = 1, 22 do
		local mid = (lo + hi) / 2
		apply(math.exp(mid))
		local clear = runMany(t.id, snaps, RUNS)
		if clear > target then
			lo = mid
		else
			hi = mid
		end
	end
	apply(math.exp((lo + hi) / 2))

	-- 3. 距離（地図の距離から。馬車はどこへも同じ速さ：D-343）
	local clear, expPer = runMany(t.id, snaps, RUNS)
	row.distance = math.floor(t.mapStuds / STUDS_PER_DISTANCE * 100 + 0.5) / 100

	-- 4. 経験値：次の段階に進むレベル（転生をまたぐ場合はレベル上限）の手前で、
	--    RUNS_PER_LEVEL 回の探索で1レベル上がる量（転生の経験値ボーナスを考慮）
	local nextStage = Stages.list[t.stage + 1]
	local cap = math.min(K.levelCapInitial + K.levelCapPerRebirth * stage.k, K.levelCapMax)
	local targetLevel = if nextStage and nextStage.k == stage.k then nextStage.level - 1 else cap - 1
	local bonus = 1 + K.rebirthExpBonusPerCount * stage.k
	-- 周回の倍率（expCycleMult）とは切り離す。倍率を調整するたびにダンジョンの経験値が動かないように（M6）
	local wantPerRun = math.floor(K.expBase * targetLevel ^ K.expExponent * EXP_REF_MULT) / RUNS_PER_LEVEL / bonus
	row.battleReward.exp = math.max(1, math.floor(100 * wantPerRun / math.max(expPer, 0.001) + 0.5))

	local _, _, median2 = runMany(t.id, snaps, RUNS)
	-- 5. 深いダンジョンほど1秒あたりの経験値が多い（D-097：浅い所を回り続けないように）
	--    前のダンジョンの EXP_PER_SEC_GROWTH 倍を下回るなら経験値を引き上げる
	local perSec = expPer * row.battleReward.exp / 100 / math.max(median2, 1)
	if prevExpPerSec and perSec < prevExpPerSec * EXP_PER_SEC_GROWTH then
		local want = prevExpPerSec * EXP_PER_SEC_GROWTH * median2
		row.battleReward.exp = math.max(1, math.ceil(100 * want / math.max(expPer, 0.001)))
		perSec = expPer * row.battleReward.exp / 100 / math.max(median2, 1)
	end
	prevExpPerSec = perSec
	-- 6. 強さの倍率（D-403）：経験値を決めたあとに base へ掛ける（経験値は想定パーティの強さのまま）
	local sm = t.strengthMult
	if sm and sm ~= 1 then
		row.base = {
			hp = math.max(1, math.floor(row.base.hp * sm + 0.5)),
			atk = math.max(1, math.floor(row.base.atk * sm * 10 + 0.5) / 10),
			pdef = math.floor(row.base.pdef * sm + 0.5),
			mdef = math.floor(row.base.mdef * sm + 0.5),
		}
	end
	lastGrowth, lastGrowthTemplate = row, t
	print(
		string.format(
			"%-6s %-12s 段階%2d 踏破%5.1f%% 所要%4d秒 HP%7d 攻%6d 物防%6d 魔防%6d 罠Lv%4d 距離%5.1f 経験値%7d",
			tostring(i),
			t.name,
			t.stage,
			clear * 100,
			median2,
			row.base.hp,
			row.base.atk,
			row.base.pdef,
			row.base.mdef,
			row.trapLevel,
			row.distance,
			row.battleReward.exp
		)
	)
	table.insert(lines, row)
end

-- 生成 ------------------------------------------------------------------
local function numList(xs: { number }): string
	local q = {}
	for _, x in xs do
		table.insert(q, tostring(x))
	end
	return "{ " .. table.concat(q, ", ") .. " }"
end

local function list(xs: { string }): string
	local q = {}
	for _, x in xs do
		table.insert(q, `"{x}"`)
	end
	return "{ " .. table.concat(q, ", ") .. " }"
end

local function weighted(xs: { any }): string
	local q = {}
	for _, x in xs do
		table.insert(q, `\{ id = "{x.id}", weight = {x.weight} \}`)
	end
	return "{ " .. table.concat(q, ", ") .. " }"
end

local out = {
	"--!strict",
	"-- ダンジョン（ゲーム仕様書05章、D-068, D-069）",
	"-- ※このファイルは tools/sim/calibrate.luau が tools/sim/DungeonTemplates.luau から生成する。手で編集しない。",
	"-- tier: 難易度の段階（装備のアイテムレベルにもなる） / refAgi: 移動時間の基準俊敏（D-069）",
	"-- base: 1体目のモンスターの HP・攻撃力・物理防御・魔法防御（D-003）",
	"",
	"return {",
}
for _, r in lines do
	table.insert(out, "\t{")
	table.insert(out, `\t\tid = "{r.id}",`)
	table.insert(out, `\t\tname = "{r.name}",`)
	table.insert(out, `\t\tnameEn = "{r.nameEn}",`)
	table.insert(out, `\t\ttier = {r.tier},`)
	table.insert(out, `\t\tfloors = {r.floors},`)
	table.insert(out, `\t\tdistance = {r.distance},`)
	table.insert(out, `\t\trefAgi = {r.refAgi},`)
	table.insert(out, `\t\tterrainTags = {list(r.terrainTags)},`)
	table.insert(
		out,
		`\t\tbase = \{ hp = {r.base.hp}, atk = {r.base.atk}, pdef = {r.base.pdef}, mdef = {r.base.mdef} \},`
	)
	table.insert(out, `\t\tmonsters = {weighted(r.monsters)},`)
	table.insert(out, `\t\tbosses = {weighted(r.bosses)},`)
	table.insert(out, `\t\ttrapLevel = {r.trapLevel},`)
	if r.trapDamageRate then
		table.insert(out, `\t\ttrapDamageRate = {r.trapDamageRate},`)
	end
	if r.campSeconds then
		table.insert(out, `\t\tcampSeconds = {r.campSeconds}, -- 片道ごとのキャンプの秒（D-344）`)
	end
	table.insert(out, `\t\tchestRarityWeights = {numList(r.chestRarityWeights)},`)
	table.insert(out, `\t\tbattleReward = \{ exp = {r.battleReward.exp}, gold = {r.battleReward.gold} \},`)
	table.insert(out, `\t\trewardGoldBase = {r.rewardGoldBase},`)
	table.insert(out, `\t\tsellableItems = {weighted(r.sellableItems)},`)
	table.insert(out, `\t\tjobPotionTargets = {list(r.jobPotionTargets)},`)
	if r.unlockAfterClear then
		table.insert(out, `\t\tunlockAfterClear = "{r.unlockAfterClear}",`)
		if r.unlockGold then
			table.insert(
				out,
				`\t\tunlockGold = {r.unlockGold}, -- 踏破の前にゴールドで解放する金額（仮。D-279）`
			)
		end
	end
	if r.deepOf then
		table.insert(
			out,
			`\t\tdeepOf = "{r.deepOf}", -- 深層の元のダンジョン（D-407。背景・地図の場所）`
		)
	end
	table.insert(out, "\t},")
end
table.insert(out, "}")
fs.writeFile("src/data/Dungeons.luau", table.concat(out, "\n") .. "\n")
print("\n生成: src/data/Dungeons.luau")
