--!strict
-- マスターデータの検証と読み込み（docs/system/04_master_data.md §2）
-- 1つでも error があれば load は失敗する（起動しない）。

local ListPrefs = require("./ListPrefs")
local Preferences = require("./Preferences")
local Types = require("./Types")

type Issue = Types.ValidationIssue

local MasterData = {}

local EPS = 1e-9

-- 検証の補助 -------------------------------------------------------------

local Checker = {}
Checker.__index = Checker

type Checker = typeof(setmetatable({} :: { issues: { Issue } }, Checker))

local function newChecker(): Checker
	return setmetatable({ issues = {} }, Checker)
end

function Checker.error(self: Checker, path: string, message: string)
	table.insert(self.issues, { level = "error", path = path, message = message })
end

function Checker.warn(self: Checker, path: string, message: string)
	table.insert(self.issues, { level = "warning", path = path, message = message })
end

function Checker.number(self: Checker, path: string, v: any, min: number?, max: number?): boolean
	if type(v) ~= "number" or v ~= v then
		self:error(path, "数値が必要")
		return false
	end
	if min ~= nil and v < min then
		self:error(path, `{min} 以上が必要（値: {v}）`)
		return false
	end
	if max ~= nil and v > max then
		self:error(path, `{max} 以下が必要（値: {v}）`)
		return false
	end
	return true
end

function Checker.integer(self: Checker, path: string, v: any, min: number?, max: number?): boolean
	if not self:number(path, v, min, max) then
		return false
	end
	if math.floor(v) ~= v then
		self:error(path, `整数が必要（値: {v}）`)
		return false
	end
	return true
end

function Checker.probability(self: Checker, path: string, v: any): boolean
	return self:number(path, v, 0, 1)
end

-- 空でない文字列
function Checker.string(self: Checker, path: string, v: any): boolean
	if type(v) ~= "string" or v == "" then
		self:error(path, "空でない文字列が必要")
		return false
	end
	return true
end

function Checker.array(self: Checker, path: string, v: any, length: number?): boolean
	if type(v) ~= "table" then
		self:error(path, "配列が必要")
		return false
	end
	local n = #v
	for k in v do
		if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then
			self:error(
				path,
				"配列（1始まりの連番キー）が必要。確率・重みの表に辞書は使わない"
			)
			return false
		end
	end
	if length ~= nil and n ~= length then
		self:error(path, `要素数 {length} が必要（値: {n}）`)
		return false
	end
	return true
end

-- 重み表：各要素の weightKey が 0 以上、合計 > 0。sumToOne なら合計 1
function Checker.weights(self: Checker, path: string, v: any, weightKey: string?, sumToOne: boolean?): boolean
	if not self:array(path, v) then
		return false
	end
	if #v == 0 then
		self:error(path, "空の表")
		return false
	end
	local total = 0
	local ok = true
	for i, e in v do
		local w = if weightKey then (if type(e) == "table" then e[weightKey] else nil) else e
		if not self:number(`{path}[{i}]{if weightKey then "." .. weightKey else ""}`, w, 0) then
			ok = false
		else
			total += w
		end
	end
	if not ok then
		return false
	end
	if total <= 0 then
		self:error(path, "重みの合計が 0")
		return false
	end
	if sumToOne and math.abs(total - 1) > EPS then
		self:error(path, `確率の合計が 1 ではない（合計: {total}）`)
		return false
	end
	return true
end

-- id の重複がなく、接頭辞が正しい
function Checker.uniqueIds(self: Checker, path: string, rows: any, prefix: string?): { [string]: boolean }
	local seen: { [string]: boolean } = {}
	if not self:array(path, rows) then
		return seen
	end
	for i, row in rows do
		local id = if type(row) == "table" then row.id else nil
		if type(id) ~= "string" or id == "" then
			self:error(`{path}[{i}].id`, "文字列の id が必要")
		elseif seen[id] then
			self:error(`{path}[{i}].id`, `id が重複: {id}`)
		else
			if prefix and string.sub(id, 1, #prefix) ~= prefix then
				self:error(`{path}[{i}].id`, `id は "{prefix}" で始める（値: {id}）`)
			end
			seen[id] = true
		end
	end
	return seen
end

function Checker.ref(self: Checker, path: string, id: any, known: { [string]: boolean })
	if type(id) ~= "string" or not known[id] then
		self:error(path, `存在しない id を参照: {tostring(id)}`)
	end
end

function Checker.range(self: Checker, path: string, v: any): boolean
	if type(v) ~= "table" then
		self:error(path, "{ min, max } が必要")
		return false
	end
	local ok = self:number(path .. ".min", v.min) and self:number(path .. ".max", v.max)
	if ok and v.min > v.max then
		self:error(path, `min > max（{v.min} > {v.max}）`)
		return false
	end
	return ok
end

-- 各データの検証 ----------------------------------------------------------

-- 紹介の進み具合の条件の種類（D-192, D-195。Friend.referralProgressReached が判定する）
local REFERRAL_PROGRESS_KINDS = { rebirthsTotal = true }

local function validateConstants(c: Checker, k: any, nRarity: number)
	local p = "Constants"
	if type(k) ~= "table" then
		c:error(p, "テーブルが必要")
		return
	end

	-- 戦闘
	if c:array(p .. ".hitWeights", k.hitWeights, 4) then
		c:weights(p .. ".hitWeights", k.hitWeights, nil, true)
	end
	c:number(p .. ".critCoef", k.critCoef, 0)
	c:probability(p .. ".critCap", k.critCap)
	c:number(p .. ".critMult", k.critMult, 1)
	c:number(p .. ".extraActionCoef", k.extraActionCoef, 0) -- 連続行動（D-425）
	c:probability(p .. ".extraActionCap", k.extraActionCap)
	c:integer(p .. ".maxTurns", k.maxTurns, 1)
	c:number(p .. ".monsterScalePerBattle", k.monsterScalePerBattle, 0)

	-- イベント
	c:weights(p .. ".eventWeights", k.eventWeights, "weight", true)
	-- D-415：段ごとの宝箱の重み。差は「なし」で埋めるので、「宝箱＋なし」を超えられない
	if k.chestEventWeightByTier ~= nil then
		if type(k.chestEventWeightByTier) ~= "table" then
			c:error(p .. ".chestEventWeightByTier", "段ごとの数の並びが必要（D-415）")
		else
			local room = 0
			for _, e in (if type(k.eventWeights) == "table" then k.eventWeights else {}) do
				if type(e) == "table" and (e.id == "chest" or e.id == "none") and type(e.weight) == "number" then
					room += e.weight
				end
			end
			for tier, w in k.chestEventWeightByTier do
				local path = `{p}.chestEventWeightByTier[{tier}]`
				c:probability(path, w)
				if type(w) == "number" and w > room + 1e-9 then
					c:error(path, `eventWeights の「宝箱＋なし」（{room}）を超えている（D-415）`)
				end
			end
		end
	end
	c:probability(p .. ".fountainHealRate", k.fountainHealRate)
	c:integer(p .. ".chestBatchOpen", k.chestBatchOpen, 1) -- D-089
	c:integer(p .. ".chestFxMaxReveal", k.chestFxMaxReveal, 1) -- レア演出の最大の数（D-340）
	-- 段の線（D-505）：品の倍率。0 より大きく、上の段ほど大きい
	if c:array(p .. ".chestFxLevelRatios", k.chestFxLevelRatios) then
		local prev = 0
		for i, m in k.chestFxLevelRatios do
			if c:number(`{p}.chestFxLevelRatios[{i}]`, m, 0) then
				if m <= prev then
					c:error(
						`{p}.chestFxLevelRatios[{i}]`,
						"前の線より大きいことが必要（上の段ほど大きく強くなる）"
					)
				end
				prev = m
			end
		end
	end
	-- 前の段の決め方の項目（D-317・D-363 → D-364 → D-402 → D-505）。残っていたら止める
	for _, old in
		{
			"chestFxLevelRates",
			"chestFxBigMinMargin",
			"chestFxLevelMargins",
			"chestFxLevelDigits",
			"chestFxScorePerTier",
			"chestFxEnchantScore",
			"chestFxSignatureScore",
			"chestOdds",
		}
	do
		if k[old] ~= nil then
			c:error(p .. "." .. old, "廃止（D-505：段は品の戦力の倍率 chestFxLevelRatios で決める）")
		end
	end
	-- 廃止した演出ラインの基準（D-317）。残っていたら止める
	for _, old in { "chestEffectRate", "rareDungeonEffectRate" } do
		if k[old] ~= nil then
			c:error(p .. "." .. old, "廃止（D-317：開封演出は ChestFx の門と段で決める）")
		end
	end
	c:number(p .. ".trapK", k.trapK, 0)
	c:probability(p .. ".trapDamageRate", k.trapDamageRate)

	-- 支援・幸運
	c:probability(p .. ".healThreshold", k.healThreshold)
	c:number(p .. ".healCoef", k.healCoef, 0)
	c:probability(p .. ".luckyChancePerHolder", k.luckyChancePerHolder)
	c:probability(p .. ".luckyChanceCap", k.luckyChanceCap)
	-- 天井（D-409 ②）
	c:integer(p .. ".lootPityChests", k.lootPityChests, 1)
	c:integer(p .. ".lootPityRerolls", k.lootPityRerolls, 1)
	c:number(p .. ".raidRankHpMult", k.raidRankHpMult, 1) -- D-412
	c:integer(p .. ".raidRankItemLevelEvery", k.raidRankItemLevelEvery, 1) -- D-412
	c:probability(p .. ".signatureChance", k.signatureChance) -- D-411
	c:number(p .. ".chestFxSignatureMult", k.chestFxSignatureMult, 1) -- D-411

	-- 移動・再生
	c:number(p .. ".travelSecondsPerDistance", k.travelSecondsPerDistance, 0)
	c:number(p .. ".travelSpeedMin", k.travelSpeedMin, 0)
	c:number(p .. ".travelSpeedMax", k.travelSpeedMax, 0)
	c:number(p .. ".replaySecondsPerTurn", k.replaySecondsPerTurn, 0)
	c:number(p .. ".replaySecondsPerEvent", k.replaySecondsPerEvent, 0)

	c:number(p .. ".personalBonusCap", k.personalBonusCap, 0)

	-- 成長
	c:integer(p .. ".growthVariance", k.growthVariance, 0)
	c:number(p .. ".expBase", k.expBase, 1)
	c:number(p .. ".expExponent", k.expExponent, 0)
	if c:array(p .. ".expCycleMult", k.expCycleMult) then
		for i, v in k.expCycleMult do
			c:number(`{p}.expCycleMult[{i}]`, v, 0.0001)
		end
		if
			type(k.levelCapInitial) == "number"
			and type(k.levelCapPerRebirth) == "number"
			and type(k.levelCapMax) == "number"
			and k.levelCapPerRebirth > 0
		then
			local cycles = math.ceil((k.levelCapMax - k.levelCapInitial) / k.levelCapPerRebirth) + 1
			if #k.expCycleMult < cycles then
				c:error(p .. ".expCycleMult", `転生の周回数（{cycles}）分の倍率が必要`)
			end
		end
	end
	c:integer(p .. ".levelCapInitial", k.levelCapInitial, 1)
	c:integer(p .. ".levelCapPerRebirth", k.levelCapPerRebirth, 0)
	c:integer(p .. ".levelCapMax", k.levelCapMax, 1)
	-- D-450：職ごとの上限レベル（基本職 ≤ レア職 ≤ 上位ジョブ ≤ levelCapMax）
	if type(k.jobLevelCap) ~= "table" then
		c:error(p .. ".jobLevelCap", "表が必要")
	else
		local prev = 1
		for _, tier in { "base", "rare", "upper" } do
			local v = k.jobLevelCap[tier]
			if c:integer(`{p}.jobLevelCap.{tier}`, v, 1) then
				if v < prev or (type(k.levelCapMax) == "number" and v > k.levelCapMax) then
					c:error(`{p}.jobLevelCap.{tier}`, "base ≤ rare ≤ upper ≤ levelCapMax が必要")
				end
				prev = v
			end
		end
	end
	if
		type(k.levelCapInitial) == "number"
		and type(k.levelCapMax) == "number"
		and k.levelCapInitial > k.levelCapMax
	then
		c:error(p .. ".levelCapInitial", "levelCapMax 以下が必要")
	end
	c:number(p .. ".rebirthExpBonusPerCount", k.rebirthExpBonusPerCount, 0)

	-- 転生
	c:integer(p .. ".giftMax", k.giftMax, 1)
	if c:array(p .. ".rebirthGiftAddAt", k.rebirthGiftAddAt) then
		local prev = 0
		for i, v in k.rebirthGiftAddAt do
			if c:integer(`{p}.rebirthGiftAddAt[{i}]`, v, 1) and v <= prev then
				c:error(`{p}.rebirthGiftAddAt[{i}]`, "昇順が必要")
			end
			prev = if type(v) == "number" then v else prev
		end
		if type(k.giftMax) == "number" and 1 + #k.rebirthGiftAddAt > k.giftMax then
			c:error(p .. ".rebirthGiftAddAt", "初期1つ＋追加回数が giftMax を超える")
		end
	end
	c:probability(p .. ".rebirthBonusMaxRate", k.rebirthBonusMaxRate)
	c:number(p .. ".rebirthBonusSkewBase", k.rebirthBonusSkewBase, 0)
	c:number(p .. ".rebirthBonusSkewPerRebirth", k.rebirthBonusSkewPerRebirth, 0)
	c:integer(p .. ".rebirthFreeRerolls", k.rebirthFreeRerolls, 0)
	c:integer(p .. ".firstRebirthFreeRerolls", k.firstRebirthFreeRerolls, 0) -- D-458
	-- 転生費用（D-080）：転生できる回数ぶん必要
	if
		type(k.levelCapMax) == "number"
		and type(k.levelCapInitial) == "number"
		and type(k.levelCapPerRebirth) == "number"
	then
		local n = (k.levelCapMax - k.levelCapInitial) // k.levelCapPerRebirth
		if c:array(p .. ".rebirthCost", k.rebirthCost, n) then
			for i, v in k.rebirthCost do
				c:integer(`{p}.rebirthCost[{i}]`, v, 0)
			end
		end
	end
	c:number(p .. ".expBonusCap", k.expBonusCap, 0)

	-- トレーニング（D-076, D-077）
	c:number(p .. ".trainGoldCoef", k.trainGoldCoef, 0)
	c:number(p .. ".trainGoldExponent", k.trainGoldExponent, 0)
	if c:array(p .. ".trainingFacility", k.trainingFacility) then
		local prev = 0
		for i, f in k.trainingFacility do
			local q = `{p}.trainingFacility[{i}]`
			if c:integer(q .. ".levelCap", f.levelCap, 1) and f.levelCap <= prev then
				c:error(q .. ".levelCap", "昇順が必要")
			end
			prev = if type(f.levelCap) == "number" then f.levelCap else prev
			c:integer(q .. ".expPerSession", f.expPerSession, 1)
		end
	end

	-- 雇用
	c:integer(p .. ".hireCost", k.hireCost, 0)
	c:integer(p .. ".hireTotalGreat", k.hireTotalGreat, 1) -- D-283
	c:integer(p .. ".hireTotalAmazing", k.hireTotalAmazing, k.hireTotalGreat or 1)
	for _, s in Types.STAT_KEYS do
		local r = if type(k.hireStatRange) == "table" then k.hireStatRange[s] else nil
		c:range(`{p}.hireStatRange.{s}`, r) -- D-081：ギルドレベルでは変わらない
	end
	c:integer(p .. ".hireFreeRerolls", k.hireFreeRerolls, 0)
	c:probability(p .. ".specialVisitorChance", k.specialVisitorChance)
	c:probability(p .. ".weeklyVisitorChance", k.weeklyVisitorChance) -- D-158, D-170

	-- フレンドの宝箱・紹介（D-157, D-430）
	c:integer(p .. ".friendRewardIntervalSeconds", k.friendRewardIntervalSeconds, 1)
	c:integer(p .. ".friendRewardMaxFriends", k.friendRewardMaxFriends, 1)
	c:integer(p .. ".friendRewardChestsPerFriend", k.friendRewardChestsPerFriend, 1)
	c:integer(p .. ".friendRewardDailyCap", k.friendRewardDailyCap, 1)
	c:integer(p .. ".referralWeeklyCap", k.referralWeeklyCap, 1)
	-- 招待された人の進み具合の条件（D-192）
	local rpc = k.referralProgressCondition
	if type(rpc) ~= "table" then
		c:error(p .. ".referralProgressCondition", "テーブルが必要")
	else
		if not REFERRAL_PROGRESS_KINDS[rpc.kind] then
			c:error(p .. ".referralProgressCondition.kind", `知らない条件: {tostring(rpc.kind)}`)
		end
		c:integer(p .. ".referralProgressCondition.count", rpc.count, 1)
	end
	-- ゲーム外の通知（D-196）
	c:integer(p .. ".notifyLoginHistoryCount", k.notifyLoginHistoryCount, 1)

	-- 見た目
	c:weights(p .. ".appearanceGenderWeights", k.appearanceGenderWeights, "weight", true)
	c:weights(p .. ".appearanceLooksWeights", k.appearanceLooksWeights, "weight", true)
	if k.tutorialHireLooks ~= nil then
		local ok = false
		for _, w in k.appearanceLooksWeights or {} do
			if w.id == k.tutorialHireLooks then
				ok = true
			end
		end
		if not ok then
			c:error(
				p .. ".tutorialHireLooks",
				`appearanceLooksWeights にないタイプ: {tostring(k.tutorialHireLooks)}`
			)
		end
	end

	-- 宝箱の中身・売却
	if c:weights(p .. ".gradeWeights", k.gradeWeights, "weight", true) then
		for i, e in k.gradeWeights do
			c:integer(`{p}.gradeWeights[{i}].grade`, e.grade, 0, 3)
		end
	end
	-- エンチャントの数（D-410：レアリティの数だけ）とランク（D-313）
	if type(k.enchantCountWeights) ~= "table" or #k.enchantCountWeights ~= nRarity then
		c:error(p .. ".enchantCountWeights", `レアリティの数（{nRarity}）だけ並べる`)
	else
		for r, list in k.enchantCountWeights do
			if c:weights(`{p}.enchantCountWeights[{r}]`, list, "weight", true) then
				for i, e in list do
					c:integer(`{p}.enchantCountWeights[{r}][{i}].count`, e.count, 0, 3)
				end
			end
		end
	end
	if c:weights(p .. ".enchantTierWeights", k.enchantTierWeights, "weight", true) then
		for i, e in k.enchantTierWeights do
			c:integer(`{p}.enchantTierWeights[{i}].tier`, e.tier, 1, 3)
		end
	end
	-- 自動売却・Bulk Sell の線の割合（D-468）：右端は正、初期値は 0〜右端
	if type(k.power) ~= "table" then
		c:error(p .. ".power", "表が必要（D-500）")
	else
		for _, key in { "hp", "def", "heal", "lifesteal", "doubleHit", "critMult", "tag", "thorns", "undying" } do
			c:number(p .. ".power." .. key, k.power[key], 0)
		end
	end
	if c:number(p .. ".autoSellMaxRatio", k.autoSellMaxRatio, 0) and k.autoSellMaxRatio <= 0 then
		c:error(p .. ".autoSellMaxRatio", "正の数が必要")
	end
	c:number(p .. ".autoSellMinRatio", k.autoSellMinRatio, 0, k.autoSellMaxRatio)
	c:number(p .. ".autoSellDefaultRatio", k.autoSellDefaultRatio, 0, k.autoSellMaxRatio)
	c:weights(p .. ".potionKindWeights", k.potionKindWeights, "weight", true)
	c:weights(p .. ".itemEventWeights", k.itemEventWeights, "weight", true)
	for _, key in { "sellRarityMult", "equipRarityMult" } do
		if c:array(`{p}.{key}`, k[key], nRarity) then -- レアリティの数だけ（D-085）
			for i, v in k[key] do
				c:number(`{p}.{key}[{i}]`, v, 0)
			end
		end
	end
	c:number(p .. ".sellGradeCoef", k.sellGradeCoef, 0)
	c:number(p .. ".equipGradeCoef", k.equipGradeCoef, 0)
	c:number(p .. ".equipTierMult", k.equipTierMult, 1)

	-- 留守番（D-161。休息ボーナスは D-280 で廃止）
	c:number(p .. ".offlineTimeMult", k.offlineTimeMult, 1)
	c:integer(p .. ".offlineMaxSeconds", k.offlineMaxSeconds, 1)
	c:number(p .. ".cutInSeconds", k.cutInSeconds, 0) -- D-238 ③
	c:number(p .. ".returnToastSeconds", k.returnToastSeconds, 0)
	c:number(p .. ".returnToastGroupSeconds", k.returnToastGroupSeconds, 0)
	c:number(p .. ".mapEventEndingSeconds", k.mapEventEndingSeconds, 0)
	c:probability(p .. ".pinchHpRatio", k.pinchHpRatio) -- D-229（見るための印。結果は変えない）
	c:probability(p .. ".statGoodRatio", k.statGoodRatio) -- D-220・D-224
	c:probability(p .. ".rebirthGreatRatio", k.rebirthGreatRatio) -- D-224
	c:probability(p .. ".rebirthTotalGreatRatio", k.rebirthTotalGreatRatio) -- D-404
	c:probability(p .. ".rebirthTotalAmazingRatio", k.rebirthTotalAmazingRatio)
	if
		type(k.rebirthTotalGreatRatio) == "number"
		and type(k.rebirthTotalAmazingRatio) == "number"
		and k.rebirthTotalAmazingRatio < k.rebirthTotalGreatRatio
	then
		c:error(p .. ".rebirthTotalAmazingRatio", "rebirthTotalGreatRatio 以上にする")
	end

	-- 日替わりの特性（D-156）
	if c:array(p .. ".dailyTraitBands", k.dailyTraitBands) then
		for i, b in k.dailyTraitBands do
			local q = `{p}.dailyTraitBands[{i}]`
			if c:range(q, b) then
				c:integer(q .. ".min", b.min, 1)
				c:integer(q .. ".max", b.max, 1)
			end
		end
	end
	c:integer(p .. ".calendarSeed", k.calendarSeed)

	-- 特別な宝箱・クエスト・プレイ時間（D-153, D-154, D-171）
	-- マップイベント・レアダンジョン・レイド・旅の商人（D-152, D-179）
	c:integer(p .. ".mapEventIntervalSeconds", k.mapEventIntervalSeconds, 1)
	c:integer(p .. ".mapEventNoticeSeconds", k.mapEventNoticeSeconds, 0)
	c:integer(p .. ".mapEventWindowSeconds", k.mapEventWindowSeconds, 1)
	c:weights(p .. ".mapEventKindWeights", k.mapEventKindWeights, "weight")
	c:number(p .. ".rareDungeonChestMult", k.rareDungeonChestMult, 1)
	-- 送り出しの目安（D-352）
	if type(k.forecast) ~= "table" then
		c:error(p .. ".forecast", "表がない")
	else
		c:integer(p .. ".forecast.runs", k.forecast.runs, 1)
		c:integer(p .. ".forecast.seedStep", k.forecast.seedStep, 1)
		c:probability(p .. ".forecast.fairMin", k.forecast.fairMin)
		c:probability(p .. ".forecast.firstWinMin", k.forecast.firstWinMin)
	end
	c:number(p .. ".raidHpMult", k.raidHpMult, 0)
	if c:range(p .. ".raidHpSpread", k.raidHpSpread) then
		c:number(p .. ".raidHpSpread.min", k.raidHpSpread.min, 0)
	end
	c:number(p .. ".raidDamagePerAtk", k.raidDamagePerAtk, 0)
	c:integer(p .. ".raidTravelSeconds", k.raidTravelSeconds, 0)
	c:integer(p .. ".raidBattleTurns", k.raidBattleTurns, 1) -- D-423
	c:number(p .. ".raidBossHitRate", k.raidBossHitRate, 0)
	if
		type(k.mapEventWindowSeconds) == "number"
		and type(k.mapEventIntervalSeconds) == "number"
		and type(k.mapEventNoticeSeconds) == "number"
		and type(k.raidTravelSeconds) == "number"
	then
		if k.mapEventWindowSeconds + k.mapEventNoticeSeconds > k.mapEventIntervalSeconds then
			c:error(p .. ".mapEventWindowSeconds", "出ている3分間と予告が次の時間帯に重なる")
		end
		-- レイドのダメージが次の時間帯までに入り終わるように（レイドの状態は今の時間帯の分だけ持つ：03章）
		local battle = if type(k.raidBattleTurns) == "number" and type(k.replaySecondsPerTurn) == "number"
			then k.raidBattleTurns * k.replaySecondsPerTurn
			else 0 -- ボスとの戦闘を流し終わってからダメージが入る（D-423）
		if k.mapEventWindowSeconds + k.raidTravelSeconds + battle > k.mapEventIntervalSeconds then
			c:error(
				p .. ".raidTravelSeconds",
				"最後に出発したパーティの到着が次の時間帯に重なる"
			)
		end
	end
	if c:range(p .. ".merchantItemCount", k.merchantItemCount) then
		c:integer(p .. ".merchantItemCount.min", k.merchantItemCount.min, 1)
		c:integer(p .. ".merchantItemCount.max", k.merchantItemCount.max, 1)
	end
	c:integer(p .. ".merchantDungeonCount", k.merchantDungeonCount, 1) -- D-202
	c:number(p .. ".merchantRarityBias", k.merchantRarityBias, 1) -- D-204（1 以上：下位を重くしない）
	if type(k.merchantUpgrade) ~= "table" then
		c:error(p .. ".merchantUpgrade", "表が必要（min・max・tries）")
	else
		c:number(p .. ".merchantUpgrade.min", k.merchantUpgrade.min, 0)
		c:number(p .. ".merchantUpgrade.max", k.merchantUpgrade.max, k.merchantUpgrade.min)
		c:integer(p .. ".merchantUpgrade.tries", k.merchantUpgrade.tries, 1)
	end
	c:number(p .. ".merchantPriceMult", k.merchantPriceMult, 0)
	c:number(p .. ".merchantGradeCoef", k.merchantGradeCoef, 0)
	if c:array(p .. ".merchantModifierCoef", k.merchantModifierCoef) then
		for i = 1, 3 do
			c:number(`{p}.merchantModifierCoef[{i}]`, k.merchantModifierCoef[i], 0) -- ランクごと（D-313 ③）
		end
	end
	c:integer(p .. ".merchantStayMaxSeconds", k.merchantStayMaxSeconds, 1) -- D-274
	c:integer(p .. ".greatCampMaxSeconds", k.greatCampMaxSeconds, 1) -- D-443

	c:integer(p .. ".questDailyCount", k.questDailyCount, 1)
	c:integer(p .. ".questWeeklyCount", k.questWeeklyCount, 1)
	c:integer(p .. ".playtimeDailyCapSeconds", k.playtimeDailyCapSeconds, 1)
end

local STAT_SET = { str = true, mag = true, agi = true, dex = true, hp = true }
local SLOTS = { weapon = true, armor = true, sub = true }
local ATTACK_TYPES = { physical = true, magic = true }
local JOB_LINES = { warrior = true, scout = true, mage = true, support = true }
-- 専用ギフトのパーティ全体の効果の種類（D-174。決定の例の範囲：移動が少し速い・宝箱が少し増える）
local PARTY_EFFECT_KINDS = { travelMult = true, chestMult = true }

local function idSet(rows: any): { [string]: boolean }
	local s = {}
	if type(rows) == "table" then
		for _, r in rows do
			if type(r) == "table" and type(r.id) == "string" then
				s[r.id] = true
			end
		end
	end
	return s
end

-- 専用ギフト（exclusive = true）の id の集合（D-165）
local function exclusiveGiftSet(d: any): { [string]: boolean }
	local s = {}
	if type(d.Gifts) == "table" then
		for _, g in d.Gifts do
			if type(g) == "table" and type(g.id) == "string" and g.exclusive == true then
				s[g.id] = true
			end
		end
	end
	return s
end

local function oneOf(c: Checker, path: string, v: any, set: { [string]: boolean })
	if type(v) ~= "string" or not set[v] then
		c:error(path, `許可されていない値: {tostring(v)}`)
	end
end

local function weightedRefs(c: Checker, path: string, list: any, known: { [string]: boolean })
	if c:weights(path, list, "weight") then
		for i, e in list do
			c:ref(`{path}[{i}].id`, e.id, known)
		end
	end
end

local function rarityCount(d: any): number
	return if type(d.Rarities) == "table" then #d.Rarities else 0
end

local function validateContent(c: Checker, d: any)
	-- レアリティ
	c:uniqueIds("Rarities", d.Rarities, "rar_")
	if c:array("Rarities", d.Rarities) then
		for i, r in d.Rarities do
			if r.rank ~= i then
				c:error(`Rarities[{i}].rank`, "rank は 1 からの連番")
			end
		end
	end

	-- 職業
	c:uniqueIds("Jobs", d.Jobs, "job_")
	if type(d.Jobs) == "table" then
		for i, j in d.Jobs do
			local p = `Jobs[{i}]`
			oneOf(c, p .. ".line", j.line, JOB_LINES)
			oneOf(c, p .. ".attackType", j.attackType, ATTACK_TYPES)
			oneOf(c, p .. ".outfitClass", j.outfitClass, { phy = true, mag = true })
			for _, s in Types.STAT_KEYS do
				c:integer(`{p}.growth.{s}`, if type(j.growth) == "table" then j.growth[s] else nil, 0)
			end
			c:number(p .. ".expMult", j.expMult, 0.1, 10) -- 必要経験値の職業の倍率（D-406）
			c:array(p .. ".equipKinds", j.equipKinds)
			-- 上位ジョブ（D-449）：習得が要る職と特殊能力
			if j.isUpper then
				local req = nil
				for _, o in d.Jobs do
					if o.id == j.requiresMastery then
						req = o
					end
				end
				if req == nil then
					c:error(p .. ".requiresMastery", `職がない：{j.requiresMastery}`)
				elseif req.line ~= j.line then
					c:error(p .. ".requiresMastery", "同じ系統の職にする（D-449）")
				end
				if j.hireWeight ~= 0 then
					c:error(p .. ".hireWeight", "上位ジョブは雇用では出ない（0）")
				end
				local a = j.ability
				if type(a) ~= "table" then
					c:error(p .. ".ability", "上位ジョブには特殊能力が要る（D-449）")
				elseif a.kind == "cover" then
					c:number(p .. ".ability.damageMult", a.damageMult, 0, 1)
				elseif a.kind == "assassinate" then
					c:probability(p .. ".ability.chance", a.chance)
				elseif a.kind == "openingStrike" then
					c:number(p .. ".ability.mult", a.mult, 1, 10)
					c:number(p .. ".ability.bossMult", a.bossMult, 1, 10)
				elseif a.kind == "revive" then
					c:number(p .. ".ability.hpRate", a.hpRate, 0.01, 1)
				else
					c:error(p .. ".ability.kind", `知らない特殊能力：{tostring(a.kind)}`)
				end
			elseif j.requiresMastery ~= nil or j.ability ~= nil then
				c:error(p, "requiresMastery・ability は上位ジョブ（isUpper）だけ（D-449）")
			end
			-- 雇ったときの装備（D-266）：武器・防具・補助の3つ。その枠の品で、この職業が付けられるもの
			if type(j.hireEquipment) ~= "table" then
				c:error(p .. ".hireEquipment", "テーブルが必要")
			else
				for _, slot in { "weapon", "armor", "sub" } do
					local baseId = j.hireEquipment[slot]
					local base = nil
					for _, b in (if type(d.EquipmentBases) == "table" then d.EquipmentBases else {}) do
						if b.id == baseId then
							base = b
						end
					end
					if base == nil then
						c:error(`{p}.hireEquipment.{slot}`, `装備の土台がない：{baseId}`)
					elseif base.slot ~= slot then
						c:error(`{p}.hireEquipment.{slot}`, `枠が違う：{base.slot}`)
					elseif type(j.equipKinds) == "table" and table.find(j.equipKinds, base.kind) == nil then
						c:error(`{p}.hireEquipment.{slot}`, `この職業が付けられない種類：{base.kind}`)
					end
				end
			end
		end
	end

	-- ギフト
	local giftKinds = {
		statPct = true,
		lucky = true,
		travelMult = true,
		trapDexMult = true,
		expPct = true,
		-- D-314
		chestUpgrade = true,
		fountainMult = true,
		trapDamageMult = true,
		lowHpAtkPct = true,
		battleHealPct = true,
		materialSellPct = true,
		merchantDiscount = true,
		trainingExpPct = true,
		rebirthSkewMult = true,
	}
	c:uniqueIds("Gifts", d.Gifts, "gift_")
	if type(d.Gifts) == "table" then
		local general = 0
		for i, g in d.Gifts do
			local p = `Gifts[{i}]`
			-- 専用ギフト（D-165）：一般の抽選に出さないので weight は要らない
			if g.exclusive ~= nil and type(g.exclusive) ~= "boolean" then
				c:error(p .. ".exclusive", "真偽値が必要")
			end
			local exclusive = g.exclusive == true
			if exclusive then
				if g.weight ~= nil then
					c:number(p .. ".weight", g.weight, 0)
				end
			else
				general += 1
				c:number(p .. ".weight", g.weight, 0)
			end
			-- パーティ全体の効果は専用ギフトだけ（D-174）
			local pe = g.partyEffect
			if pe ~= nil then
				if not exclusive then
					c:error(
						p .. ".partyEffect",
						"partyEffect は専用ギフト（exclusive = true）だけが持てる（D-174）"
					)
				elseif type(pe) ~= "table" then
					c:error(p .. ".partyEffect", "テーブルが必要")
				else
					oneOf(c, p .. ".partyEffect.kind", pe.kind, PARTY_EFFECT_KINDS)
					if pe.kind == "travelMult" then
						if c:number(p .. ".partyEffect.value", pe.value, 0, 1) and pe.value <= 0 then
							c:error(p .. ".partyEffect.value", "0 より大きい値が必要")
						end
					elseif pe.kind == "chestMult" then
						c:number(p .. ".partyEffect.value", pe.value, 1)
					end
				end
			end
			local e = g.effect
			-- 専用ギフトはパーティ全体の効果だけでもよい（effect を省ける）
			local effectOptional = exclusive and pe ~= nil
			if type(e) ~= "table" then
				if not (e == nil and effectOptional) then
					c:error(p .. ".effect", "effect が必要")
				end
			else
				oneOf(c, p .. ".effect.kind", e.kind, giftKinds)
				if e.kind == "statPct" then
					oneOf(c, p .. ".effect.stat", e.stat, STAT_SET)
				end
				if e.kind == "chestUpgrade" then
					c:probability(p .. ".effect.chancePerHolder", e.chancePerHolder)
					c:probability(p .. ".effect.cap", e.cap)
				elseif e.kind == "lowHpAtkPct" then
					c:probability(p .. ".effect.threshold", e.threshold)
					c:number(p .. ".effect.value", e.value, 0)
				elseif e.kind ~= "lucky" then
					c:number(p .. ".effect.value", e.value, 0)
				end
			end
			if not exclusive then
				c:string(p .. ".descEn", g.descEn) -- 画面に出す効果の1行（D-315）
			end
		end
		if general == 0 then
			c:error("Gifts", "一般の抽選に出るギフト（exclusive でないもの）が1つ以上必要")
		end
	end

	-- エンチャント（修飾語。D-313）：系統ごとに段（tier 1〜3）の行。値は段ごとに1つ
	c:uniqueIds("Modifiers", d.Modifiers, "mod_")
	if type(d.Modifiers) == "table" then
		local modKinds = {
			statPct = true,
			defPct = true,
			atkVsTagPct = true,
			healPct = true,
			lifesteal = true,
			doubleHit = true,
			critMultAdd = true,
			aggroMult = true,
			thorns = true,
			undying = true,
		}
		local tiers: { [number]: number } = {}
		for i, m in d.Modifiers do
			local p = `Modifiers[{i}]`
			c:string(p .. ".family", m.family)
			if c:integer(p .. ".tier", m.tier, 1, 3) then
				tiers[m.tier] = (tiers[m.tier] or 0) + 1
			end
			c:string(p .. ".nameEn", m.nameEn)
			c:string(p .. ".descEn", m.descEn) -- 画面に出す効果の1行（D-315）
			if type(m.effect) ~= "table" then
				c:error(p .. ".effect", "effect が必要")
			else
				local e = m.effect
				oneOf(c, p .. ".effect.kind", e.kind, modKinds)
				if e.kind == "statPct" then
					oneOf(c, p .. ".effect.stat", e.stat, STAT_SET)
				elseif e.kind == "defPct" then
					oneOf(c, p .. ".effect.def", e.def, { pdef = true, mdef = true })
				elseif e.kind == "atkVsTagPct" then
					c:string(p .. ".effect.tag", e.tag)
				end
				if e.kind ~= "undying" then
					c:number(p .. ".effect.value", e.value, 0)
				end
			end
		end
		for t = 1, 3 do
			if (tiers[t] or 0) == 0 then
				c:error("Modifiers", `ランク {t} のエンチャントが1つもない（D-313）`)
			end
		end
	end

	-- 基本アイテム
	local equipIds = c:uniqueIds("EquipmentBases", d.EquipmentBases, "eq_")
	local _ = equipIds
	if type(d.EquipmentBases) == "table" then
		for i, e in d.EquipmentBases do
			local p = `EquipmentBases[{i}]`
			oneOf(c, p .. ".slot", e.slot, SLOTS)
			c:integer(p .. ".minRarity", e.minRarity, 1, rarityCount(d))
			c:integer(p .. ".sellPrice", e.sellPrice, 0)
			for _, key in { "atk", "pdef", "mdef" } do
				if e[key] ~= nil then
					c:number(`{p}.{key}`, e[key], 0)
				end
			end
			if e.expPct ~= nil then
				c:number(p .. ".expPct", e.expPct, 0) -- D-082
			end
			if e.fitLines ~= nil then -- D-501
				for _, line in e.fitLines do
					oneOf(c, `{p}.fitLines`, line, JOB_LINES)
				end
			end
			if e.stats ~= nil then
				for k, v in e.stats do
					oneOf(c, `{p}.stats`, k, STAT_SET)
					c:number(`{p}.stats.{k}`, v)
				end
			end
			if e.statsPct ~= nil then -- D-345：指輪の能力の割合
				for k, v in e.statsPct do
					oneOf(c, `{p}.statsPct`, k, STAT_SET)
					c:number(`{p}.statsPct.{k}`, v, 0, 1)
				end
			end
		end
	end

	-- アイテム
	local jobIds = idSet(d.Jobs)
	local itemIds = c:uniqueIds("Items", d.Items, "itm_")
	if type(d.Items) == "table" then
		for i, it in d.Items do
			local p = `Items[{i}]`
			oneOf(c, p .. ".kind", it.kind, {
				ticket = true,
				potion_appearance_change = true,
				potion_appearance_keep = true,
				potion_job = true,
				training_ticket = true, -- D-458
				forge_stone = true, -- D-486
				sellable = true,
			})
			if it.kind == "potion_job" then
				c:ref(p .. ".jobId", it.jobId, jobIds)
			end
			c:integer(p .. ".sellPrice", it.sellPrice, 0)
			-- 倉庫の Items に出る品（売却用以外）は、説明の文と使う場所が要る
			if it.kind ~= "sellable" then
				for _, key in { "descEn", "useEn" } do
					if type(it[key]) ~= "string" or it[key] == "" then
						c:error(`{p}.{key}`, "文字列が必要")
					end
				end
			end
		end
	end

	-- モンスター
	local monsterIds = c:uniqueIds("Monsters", d.Monsters, "mon_")
	if type(d.Constants) == "table" then
		c:ref("Constants.raidBossMonsterId", d.Constants.raidBossMonsterId, monsterIds) -- レイドボス（D-423）
	end
	if type(d.Monsters) == "table" then
		for i, m in d.Monsters do
			oneOf(c, `Monsters[{i}].attackType`, m.attackType, ATTACK_TYPES)
			if type(m.raceTag) ~= "string" then
				c:error(`Monsters[{i}].raceTag`, "文字列が必要")
			end
		end
	end

	-- ダンジョン
	local dungeonIds = c:uniqueIds("Dungeons", d.Dungeons, "dng_")
	if type(d.Dungeons) == "table" then
		for i, g in d.Dungeons do
			local p = `Dungeons[{i}]`
			if c:integer(p .. ".floors", g.floors, 1) and g.floors % 2 == 0 then
				c:error(p .. ".floors", "フロア数は奇数（最終フロアはボス戦：D-001）")
			end
			c:number(p .. ".distance", g.distance, 0)
			c:array(p .. ".terrainTags", g.terrainTags)
			for _, key in { "hp", "atk", "pdef", "mdef" } do
				c:number(
					`{p}.base.{key}`,
					if type(g.base) == "table" then g.base[key] else nil,
					if key == "hp" then 1 else 0
				)
			end
			weightedRefs(c, p .. ".monsters", g.monsters, monsterIds)
			weightedRefs(c, p .. ".bosses", g.bosses, monsterIds)
			c:integer(p .. ".trapLevel", g.trapLevel, 1)
			if g.trapDamageRate ~= nil then
				c:probability(p .. ".trapDamageRate", g.trapDamageRate)
			end
			c:number(p .. ".refAgi", g.refAgi, 1)
			if g.campSeconds ~= nil then
				c:integer(p .. ".campSeconds", g.campSeconds, 0) -- 片道ごとのキャンプの秒（D-344）
			end
			c:integer(p .. ".tier", g.tier, 1)
			-- 廃止した演出ライン（D-317）。残っていたら止める
			for _, old in { "chestEffectMinRarity", "rareChestEffectMinRarity" } do
				if g[old] ~= nil then
					c:error(p .. "." .. old, "廃止（D-317：開封演出は ChestFx の門と段で決める）")
				end
			end
			-- 宝箱のレアリティの出現率（D-085）。長さはレアリティの数以下（足りない上位は0）、合計は正
			if c:array(p .. ".chestRarityWeights", g.chestRarityWeights) then
				if #g.chestRarityWeights > rarityCount(d) then
					c:error(p .. ".chestRarityWeights", `レアリティの数（{rarityCount(d)}）以下が必要`)
				end
				local sum = 0
				for r, w in g.chestRarityWeights do
					if c:number(`{p}.chestRarityWeights[{r}]`, w, 0) then
						sum += w
					end
				end
				if sum <= 0 then
					c:error(p .. ".chestRarityWeights", "合計が0より大きいことが必要")
				end
			end
			-- 報酬のゴールドの基準額（D-190, D-198）：ダンジョンごとに1つ（ひな形から calibrate が写す）
			c:integer(p .. ".rewardGoldBase", g.rewardGoldBase, 0)
			if g.dispatchFee ~= nil then
				c:error(p .. ".dispatchFee", "派遣費は廃止（D-163）")
			end
			c:integer(p .. ".battleReward.exp", if type(g.battleReward) == "table" then g.battleReward.exp else nil, 0)
			c:integer(
				p .. ".battleReward.gold",
				if type(g.battleReward) == "table" then g.battleReward.gold else nil,
				0
			)
			weightedRefs(c, p .. ".sellableItems", g.sellableItems, itemIds)
			if g.jobPotionTargets ~= nil then
				c:error(
					p .. ".jobPotionTargets",
					"職業の指南書は大型ダンジョンの宝箱だけから出る（D-446）"
				)
			end
			if g.modifierPool ~= nil then
				c:error(
					p .. ".modifierPool",
					"エンチャントはどのダンジョンでも同じ表から出る（D-313）。modifierPool は使わない"
				)
			end
			if g.unlockAfterClear ~= nil then
				c:ref(p .. ".unlockAfterClear", g.unlockAfterClear, dungeonIds)
				if g.deepOf == nil then
					c:integer(p .. ".unlockGold", g.unlockGold, 1) -- D-279：ゴールドで先に解放する金額
				elseif g.unlockGold ~= nil then
					c:error(p .. ".unlockGold", "深層はゴールドで先に解放できない（D-407）")
				end
			end
			-- 7・8段目（エンシェント・ディバイン）は深層の表だけ（D-407）
			if g.deepOf == nil and type(g.chestRarityWeights) == "table" then
				for r = 7, #g.chestRarityWeights do
					if (g.chestRarityWeights[r] or 0) > 0 then
						c:error(
							`{p}.chestRarityWeights[{r}]`,
							"7・8段目は深層（13番目以降）だけ（D-407）"
						)
					end
				end
			end
			-- 深層（D-407）：元のダンジョンは深層でないダンジョン
			if g.deepOf ~= nil then
				c:ref(p .. ".deepOf", g.deepOf, dungeonIds)
				for _, other in d.Dungeons do
					if other.id == g.deepOf and other.deepOf ~= nil then
						c:error(p .. ".deepOf", "深層の元は深層でないダンジョン")
					end
				end
			end
		end
	end
end

local function validateLootAndStarter(c: Checker, d: any)
	local L = if type(d.LootTables) == "table" then d.LootTables.chest else nil
	if type(L) ~= "table" then
		c:error("LootTables.chest", "テーブルが必要")
	else
		-- 箱の格（D-409 ①）：レアリティの数だけ並べる
		local n = rarityCount(d)
		if type(L.dropCountByRank) ~= "table" or #L.dropCountByRank ~= n then
			c:error("LootTables.chest.dropCountByRank", `レアリティの数（{n}）だけ並べる`)
		else
			for r, v in L.dropCountByRank do
				c:integer(`LootTables.chest.dropCountByRank[{r}]`, v, 1)
			end
		end
		if type(L.rarityUpChanceByRank) ~= "table" or #L.rarityUpChanceByRank ~= n then
			c:error("LootTables.chest.rarityUpChanceByRank", `レアリティの数（{n}）だけ並べる`)
		else
			for r, v in L.rarityUpChanceByRank do
				c:probability(`LootTables.chest.rarityUpChanceByRank[{r}]`, v)
			end
		end
		c:weights("LootTables.chest.extraWeights", L.extraWeights, "weight", true)
		c:number("LootTables.chest.goldMult", L.goldMult, 0)
		c:integer("LootTables.chest.potionMinRank", L.potionMinRank, 1, rarityCount(d))
	end
	-- 初めて開ける宝箱の確定の装備（D-246 ①）
	local F = if type(d.LootTables) == "table" then d.LootTables.firstChest else nil
	if type(F) ~= "table" then
		c:error("LootTables.firstChest", "テーブルが必要")
	else
		if F.slot ~= "weapon" and F.slot ~= "armor" then
			c:error("LootTables.firstChest.slot", "weapon か armor（比べる値のある枠）")
		end
		c:integer("LootTables.firstChest.rarity", F.rarity, 1, rarityCount(d))
		c:integer("LootTables.firstChest.grade", F.grade, 0, 3)
	end

	local S = d.StarterSet
	if type(S) ~= "table" then
		c:error("StarterSet", "テーブルが必要")
		return
	end
	c:integer("StarterSet.gold", S.gold, 0)
	for _, key in { "partySlots", "candidateSlots", "rosterSize", "warehouseSize", "trainingLevel" } do
		c:integer(`StarterSet.expansions.{key}`, if type(S.expansions) == "table" then S.expansions[key] else nil, 1)
	end
	-- 設定の初期値（D-117・D-237 ③）
	local PF = S.preferences
	if type(PF) ~= "table" then
		c:error("StarterSet.preferences", "テーブルが必要")
	else
		for _, key in Preferences.VOLUMES do
			c:integer(`StarterSet.preferences.{key}`, PF[key], 0, d.Constants and d.Constants.volumeSteps or 0)
		end
		for _, key in Preferences.SWITCHES do
			if type(PF[key]) ~= "boolean" then
				c:error(`StarterSet.preferences.{key}`, "真偽値が必要")
			end
		end
	end
	-- 一覧の並べ方の初期値（D-117・D-231 ⑮）
	local LP = S.listPrefs
	if type(LP) ~= "table" then
		c:error("StarterSet.listPrefs", "テーブルが必要")
	else
		if table.find(ListPrefs.ADV_SORTS, LP.advSort) == nil then
			c:error("StarterSet.listPrefs.advSort", "並べ替えの種類が不正")
		end
		if table.find(ListPrefs.WH_SORTS, LP.whSort) == nil then
			c:error("StarterSet.listPrefs.whSort", "並べ替えの種類が不正")
		end
		for _, key in { "advDesc", "whDesc" } do
			if type(LP[key]) ~= "boolean" then
				c:error(`StarterSet.listPrefs.{key}`, "真偽値が必要")
			end
		end
	end
	local jobIds, giftIds, equipIds = idSet(d.Jobs), idSet(d.Gifts), idSet(d.EquipmentBases)
	if c:array("StarterSet.adventurers", S.adventurers) then
		for i, a in S.adventurers do
			local p = `StarterSet.adventurers[{i}]`
			c:ref(p .. ".jobId", a.jobId, jobIds)
			if a.level ~= nil then
				-- 最初のレベル（D-406）。レベル上限の初期値まで
				local cap = if type(d.Constants) == "table" then d.Constants.levelCapInitial else nil
				c:integer(p .. ".level", a.level, 1, cap)
			end
			for _, s in Types.STAT_KEYS do
				c:integer(`{p}.baseStats.{s}`, if type(a.baseStats) == "table" then a.baseStats[s] else nil, 0)
			end
			for k, g in a.giftIds or {} do
				c:ref(`{p}.giftIds[{k}]`, g, giftIds)
				if exclusiveGiftSet(d)[g] then
					c:error(`{p}.giftIds[{k}]`, `専用ギフトは一般の冒険者に付けない: {g}`)
				end
			end
			for slot, e in a.equipment or {} do
				c:ref(`{p}.equipment.{slot}`, e, equipIds)
			end
		end
	end
end

-- チュートリアル（D-372〜D-380）。洞窟は普通のダンジョンとは別に検証する（D-373：一覧に入れない）
local TUTORIAL_FACES = { normal = true, smile = true, surprise = true, worried = true } -- D-380・D-385（心配）
local TUTORIAL_ADVANCE = { tap = true, action = true, auto = true } -- D-372 ③
local TUTORIAL_HINT_TRIGGERS = { -- D-379
	partySlotAvailable = true,
	rebirthReady = true, -- Lv の上限に届いたとき（D-383：levelCapReached はこれにまとめた）
	riskyForecast = true,
	warehouseNearlyFull = true,
	-- D-455：途中から出てくる物（mapEventAppeared は raidAppeared・rareDungeonAppeared に分けて廃止）
	greatDungeonUnlocked = true,
	greatCampChoice = true,
	jobLevelCapReached = true,
	jobManualObtained = true,
	upperJobAvailable = true,
	raidAppeared = true,
	rareDungeonAppeared = true,
	locketObtained = true,
	-- D-484：伝説の鍛冶屋
	smithAppeared = true,
	smithOpened = true,
}

local function validateTutorial(c: Checker, d: any)
	local T = d.Tutorial
	if type(T) ~= "table" then
		c:error("Tutorial", "テーブルが必要")
		return
	end
	local g = T.dungeon
	if type(g) ~= "table" then
		c:error("Tutorial.dungeon", "テーブルが必要")
		return
	end
	local p = "Tutorial.dungeon"
	local normalIds = idSet(d.Dungeons)
	if c:string(p .. ".id", g.id) then
		if string.sub(g.id, 1, 4) ~= "dng_" then
			c:error(p .. ".id", "dng_ で始める")
		end
		if normalIds[g.id] then
			c:error(p .. ".id", "洞窟はダンジョンの一覧（Dungeons）に入れない（D-373）")
		end
	end
	if c:integer(p .. ".floors", g.floors, 1) and g.floors % 2 == 0 then
		c:error(p .. ".floors", "フロア数は奇数（D-001）")
	end
	c:integer(p .. ".travelSeconds", g.travelSeconds, 1) -- 片道の固定（D-373 ③）
	c:number(p .. ".refAgi", g.refAgi, 1)
	c:array(p .. ".terrainTags", g.terrainTags)
	for _, key in { "hp", "atk", "pdef", "mdef" } do
		c:number(`{p}.base.{key}`, if type(g.base) == "table" then g.base[key] else nil, if key == "hp" then 1 else 0)
	end
	local monsterIds, itemIds = idSet(d.Monsters), idSet(d.Items)
	weightedRefs(c, p .. ".monsters", g.monsters, monsterIds)
	weightedRefs(c, p .. ".bosses", g.bosses, monsterIds)
	weightedRefs(c, p .. ".sellableItems", g.sellableItems, itemIds)
	c:integer(p .. ".trapLevel", g.trapLevel, 1)
	c:integer(p .. ".tier", g.tier, 1)
	c:integer(p .. ".rewardGoldBase", g.rewardGoldBase, 0)
	c:integer(p .. ".battleReward.exp", if type(g.battleReward) == "table" then g.battleReward.exp else nil, 0)
	c:integer(p .. ".battleReward.gold", if type(g.battleReward) == "table" then g.battleReward.gold else nil, 0)
	if c:array(p .. ".chestRarityWeights", g.chestRarityWeights) then
		local sum = 0
		for r, w in g.chestRarityWeights do
			if c:number(`{p}.chestRarityWeights[{r}]`, w, 0) then
				sum += w
			end
		end
		if sum <= 0 or #g.chestRarityWeights > rarityCount(d) then
			c:error(p .. ".chestRarityWeights", "合計が正で、長さはレアリティの数以下")
		end
	end
	-- 決まったイベント（D-373 ②）：偶数のフロアだけ。種類は共通のイベントの表にあるもの
	local eventKinds = {}
	for _, e in (if type(d.Constants) == "table" then d.Constants.eventWeights else nil) or {} do
		if type(e) == "table" and type(e.id) == "string" then
			eventKinds[e.id] = true
		end
	end
	if type(g.floorEvents) ~= "table" then
		c:error(p .. ".floorEvents", "テーブルが必要")
	else
		for floor, kind in g.floorEvents do
			if type(floor) ~= "number" or floor % 2 ~= 0 or floor < 1 or floor > (g.floors or 0) then
				c:error(`{p}.floorEvents[{floor}]`, "イベントのフロア（偶数）だけ")
			end
			if not eventKinds[kind] then
				c:error(`{p}.floorEvents[{floor}]`, `未知のイベント: {kind}`)
			end
		end
	end
	c:ref(p .. ".chestPile", g.chestPile, normalIds) -- 宝箱は普通のダンジョンの山に入れる（D-373 ④）
	-- 回ごとの強さ（D-374）
	if c:array("Tutorial.attempts", T.attempts) then
		if #T.attempts == 0 then
			c:error("Tutorial.attempts", "1行以上")
		end
		for i, a in T.attempts do
			c:number(`Tutorial.attempts[{i}].bossMult`, a.bossMult, 0.01)
			c:integer(`Tutorial.attempts[{i}].partySize`, a.partySize, 1, 4)
		end
	end
	c:integer("Tutorial.doneChapter", T.doneChapter, 1)
	-- スキップで戻ってくる4人目（D-376）
	local R = T.skipReinforcement
	if type(R) ~= "table" then
		c:error("Tutorial.skipReinforcement", "テーブルが必要")
	else
		c:ref("Tutorial.skipReinforcement.jobId", R.jobId, idSet(d.Jobs))
		for _, s in Types.STAT_KEYS do
			c:integer(
				`Tutorial.skipReinforcement.baseStats.{s}`,
				if type(R.baseStats) == "table" then R.baseStats[s] else nil,
				0
			)
		end
		for k, gid in R.giftIds or {} do
			c:ref(`Tutorial.skipReinforcement.giftIds[{k}]`, gid, idSet(d.Gifts))
		end
		for slot, e in R.equipment or {} do
			c:ref(`Tutorial.skipReinforcement.equipment.{slot}`, e, idSet(d.EquipmentBases))
		end
	end
	-- 文（D-377）：全部の行と画面の語に、すべての言語の文。英語は maxEnglishWords 語まで（D-264）
	local langs = if type(T.languages) == "table" then T.languages else {}
	if not table.find(langs, "en") then
		c:error("Tutorial.languages", "en が必要（ほかの言語の代わりに出す）")
	end
	local maxWords = T.maxEnglishWords
	c:integer("Tutorial.maxEnglishWords", maxWords, 1)
	local text = if type(T.text) == "table" then T.text else {}
	local function checkText(id: string)
		local row = text[id]
		if type(row) ~= "table" then
			c:error(`Tutorial.text.{id}`, "文がない")
			return
		end
		for _, lang in langs do
			if type(row[lang]) ~= "string" or row[lang] == "" then
				c:error(`Tutorial.text.{id}.{lang}`, "文がない")
			end
		end
		if type(row.en) == "string" and type(maxWords) == "number" then
			local n = 0
			for _ in string.gmatch(row.en, "%S+") do
				n += 1
			end
			if n > maxWords then
				c:error(`Tutorial.text.{id}.en`, `英語は {maxWords} 語まで（D-264）: {n} 語`)
			end
		end
	end
	local seen = {}
	if c:array("Tutorial.lines", T.lines) then
		for i, l in T.lines do
			local lp = `Tutorial.lines[{i}]`
			if c:string(lp .. ".id", l.id) then
				if seen[l.id] then
					c:error(lp .. ".id", `重複: {l.id}`)
				end
				seen[l.id] = true
				checkText(l.id)
			end
			c:integer(lp .. ".chapter", l.chapter, 0, (T.doneChapter or 1) - 1)
			if not TUTORIAL_FACES[l.face] then
				c:error(lp .. ".face", "normal / smile / surprise / worried")
			end
			if not TUTORIAL_ADVANCE[l.advance] then
				c:error(lp .. ".advance", "tap / action / auto")
			end
		end
	end
	if c:array("Tutorial.hints", T.hints) then
		for i, h in T.hints do
			local hp = `Tutorial.hints[{i}]`
			if c:string(hp .. ".id", h.id) then
				if seen[h.id] then
					c:error(hp .. ".id", `重複: {h.id}`)
				end
				seen[h.id] = true
				checkText(h.id)
			end
			if not TUTORIAL_HINT_TRIGGERS[h.trigger] then
				c:error(hp .. ".trigger", `未知のきっかけ: {h.trigger}`)
			end
			if not TUTORIAL_FACES[h.face] then
				c:error(hp .. ".face", "normal / smile / surprise / worried")
			end
			-- 続けて出す行（D-455：小さい会話の枠で押して次へ）
			if h.talk ~= nil and c:array(hp .. ".talk", h.talk) then
				for j, t in h.talk do
					local tp = `{hp}.talk[{j}]`
					if c:string(tp .. ".id", t.id) then
						if seen[t.id] then
							c:error(tp .. ".id", `重複: {t.id}`)
						end
						seen[t.id] = true
						checkText(t.id)
					end
					if not TUTORIAL_FACES[t.face] then
						c:error(tp .. ".face", "normal / smile / surprise / worried")
					end
				end
			end
		end
	end
	for _, id in T.uiWords or {} do
		checkText(id)
	end
	-- 倉庫の案内を出す使用の割合（D-383）
	if c:number("Tutorial.hintWarehouseRatio", T.hintWarehouseRatio, 0) and T.hintWarehouseRatio > 1 then
		c:error("Tutorial.hintWarehouseRatio", "0〜1")
	end
end

local function validateHiringData(c: Checker, d: any)
	-- 職業の雇用重み
	if type(d.Jobs) == "table" then
		local total = 0
		for i, j in d.Jobs do
			if c:number(`Jobs[{i}].hireWeight`, j.hireWeight, 0) then
				total += j.hireWeight
			end
		end
		if total <= 0 then
			c:error("Jobs", "hireWeight の合計が 0（雇用候補が作れない）")
		end
	end

	-- 見た目（D-042：16カテゴリ × 15種以上。D-368 で普通・ブサイクに足す）
	local appearanceIds = c:uniqueIds("Appearances", d.Appearances, "chr_")
	local counts: { [string]: number } = {}
	if type(d.Appearances) == "table" then
		for i, a in d.Appearances do
			local p = `Appearances[{i}]`
			oneOf(c, p .. ".gender", a.gender, { m = true, f = true })
			oneOf(c, p .. ".looks", a.looks, { bea = true, nor = true, ugl = true, dem = true })
			oneOf(c, p .. ".outfitClass", a.outfitClass, { phy = true, mag = true })
			-- 画像（任意）：Roblox に登録したアセット（15章 §4）
			if
				a.imageId ~= nil and (type(a.imageId) ~= "string" or not string.match(a.imageId, "^rbxassetid://%d+$"))
			then
				c:error(p .. ".imageId", `rbxassetid://<数字> の形でない（{tostring(a.imageId)}）`)
			end
			if a.looks == "dem" then
				oneOf(
					c,
					p .. ".race",
					a.race,
					{ elf = true, beastkin = true, dwarf = true, halforc = true, halfgoblin = true }
				)
			end
			local key = `{a.gender}_{a.looks}_{a.outfitClass}`
			counts[key] = (counts[key] or 0) + 1
		end
		for _, g in { "m", "f" } do
			for _, l in { "bea", "nor", "ugl", "dem" } do
				for _, o in { "phy", "mag" } do
					local n = counts[`{g}_{l}_{o}`] or 0
					if n < 2 then
						c:error(
							"Appearances",
							`カテゴリ {g}_{l}_{o} が {n} 種（直前と同じ見た目を除外するため2種以上必要）`
						)
					elseif n < 15 then
						c:warn(
							"Appearances",
							`カテゴリ {g}_{l}_{o} が {n} 種（仕様は15種以上：D-042・D-368）`
						)
					end
				end
			end
		end
	end
	-- 外した見た目の置き換え先（D-369）：外した ID は表にない、置き換え先は表にあり同じカテゴリ
	local repl = d.Constants and d.Constants.appearanceReplacements
	if repl ~= nil then
		if type(repl) ~= "table" then
			c:error("Constants.appearanceReplacements", "テーブルが必要")
		else
			local byId: { [string]: any } = {}
			for _, a in (if type(d.Appearances) == "table" then d.Appearances else {}) do
				if type(a) == "table" and type(a.id) == "string" then
					byId[a.id] = a
				end
			end
			for from, to in repl do
				local p = `Constants.appearanceReplacements.{tostring(from)}`
				if byId[from] then
					c:error(p, "外した見た目がまだ Appearances にある")
				end
				local dest = byId[to]
				if dest == nil then
					c:error(p, `置き換え先 {tostring(to)} が Appearances にない`)
				elseif type(from) == "string" then
					local g, l, o = string.match(from, "^chr_(%a)_(%a+)_(%a+)_%d+$")
					if g ~= dest.gender or l ~= dest.looks or o ~= dest.outfitClass then
						c:error(p, `置き換え先 {tostring(to)} のカテゴリが違う`)
					end
				end
			end
		end
	end
	local _ = appearanceIds

	-- 装備の見た目（D-254・D-426）：基本アイテムごとに、段 1〜(最深の段÷まとめる数) × 種類の普通の見た目と、武器・防具・盾は銘入りがそろうこと
	local lk = d.Constants or {}
	c:integer("Constants.equipLookTiersPerBand", lk.equipLookTiersPerBand, 1)
	c:integer("Constants.equipLookAccessoryTiersPerBand", lk.equipLookAccessoryTiersPerBand, 1)
	c:integer("Constants.equipLookNamedMinRarity", lk.equipLookNamedMinRarity, 1)
	c:integer("Constants.equipLookVariants", lk.equipLookVariants, 1)
	if type(d.EquipmentLooks) == "table" and type(d.EquipmentBases) == "table" and type(d.Dungeons) == "table" then
		c:uniqueIds("EquipmentLooks", d.EquipmentLooks, "eq_")
		local baseSet: { [string]: any } = {}
		for _, b in d.EquipmentBases do
			baseSet[b.id] = b
		end
		local maxTier = 1
		for _, dg in d.Dungeons do
			-- 深層（D-407）の品は見た目の表の一番上の段を使う（元のダンジョンの見た目。EquipmentLook.of は下の段に戻る）ので数えない
			if dg.deepOf == nil then
				maxTier = math.max(maxTier, dg.tier or 1)
			end
		end
		local have: { [string]: boolean } = {}
		for i, l in d.EquipmentLooks do
			local p = `EquipmentLooks[{i}]`
			c:ref(p .. ".baseId", l.baseId, baseSet)
			c:integer(p .. ".band", l.band, 1)
			c:integer(p .. ".variant", l.variant, 1) -- 種類（D-426）
			if
				type(l.variant) == "number"
				and type(lk.equipLookVariants) == "number"
				and l.variant > lk.equipLookVariants
			then
				c:error(p .. ".variant", `種類の数（equipLookVariants {lk.equipLookVariants}）を超えている`)
			end
			local key = `{l.baseId}:{l.band}:{l.named == true}:{l.variant}`
			if have[key] then
				c:error(p, `{l.baseId} の段 {l.band} の種類 {l.variant} が重なっている`)
			end
			have[key] = true
		end
		for _, b in d.EquipmentBases do
			local acc = b.kind == "accessory"
			local per = if acc then lk.equipLookAccessoryTiersPerBand else lk.equipLookTiersPerBand
			if type(per) == "number" and per >= 1 then
				for band = 1, math.ceil(maxTier / per) do
					for v = 1, (if type(lk.equipLookVariants) == "number" then lk.equipLookVariants else 1) do
						if not have[`{b.id}:{band}:false:{v}`] then
							c:warn(
								"EquipmentLooks",
								`{b.id} の段 {band} の種類 {v} の普通の見た目がない（種類1か基本アイテムの名前で出す）`
							)
						end
						if not acc and not have[`{b.id}:{band}:true:{v}`] then
							c:warn(
								"EquipmentLooks",
								`{b.id} の段 {band} の種類 {v} の銘入りがない（普通の見た目で出す）`
							)
						end
					end
				end
			end
		end
	end

	-- 画像のアセットID（15章 §4）：形と、指す先が実在すること
	if type(d.Images) == "table" then
		local function asset(p: string, v: any)
			if type(v) ~= "string" or not string.match(v, "^rbxassetid://%d+$") then
				c:error(p, `rbxassetid://<数字> の形でない（{tostring(v)}）`)
			end
		end
		local function keyed(group: string, ids: { [string]: any })
			for key, v in d.Images[group] or {} do
				asset(`Images.{group}.{key}`, v)
				c:ref(`Images.{group}.{key}`, key, ids)
			end
		end
		local function idsOf(list: any): { [string]: boolean }
			local s = {}
			for _, x in list or {} do
				s[x.id] = true
			end
			return s
		end
		keyed("monsters", idsOf(d.Monsters))
		local bgIds = idsOf(d.Dungeons)
		if type(d.Tutorial) == "table" and type(d.Tutorial.dungeon) == "table" then
			bgIds[d.Tutorial.dungeon.id] = true -- 見捨てられた洞窟（D-373）も背景を持つ
		end
		if type(d.GreatDungeons) == "table" then
			for id in idsOf(d.GreatDungeons) do
				bgIds[id] = true -- 大型ダンジョン（D-441）も自分の背景を持てる（ないときは解放元の背景）
			end
		end
		keyed("backgrounds", bgIds)
		keyed("items", idsOf(d.Items))
		keyed("equipment", idsOf(d.EquipmentLooks))
		if d.Images and d.Images.gifts ~= nil then
			c:error("Images.gifts", "ギフトのメダルの絵は使わない（D-316：文字だけで出す）")
		end
		local uniqueLooks: { [string]: boolean } = {}
		for _, u in d.Uniques or {} do
			uniqueLooks[u.appearanceId] = true
		end
		keyed("uniques", uniqueLooks)
		for _, group in { "npcs", "ui", "eventBackgrounds", "scenes", "stamps", "rewards", "events", "shop" } do
			for key, v in d.Images[group] or {} do
				asset(`Images.{group}.{key}`, v)
			end
		end
		-- 開封演出のエフェクトの絵（D-321）。鍵は決まった名前だけ（assets/fx の絵と、ジョブチェンジの演出の jc_*）
		local FX_KEYS = {
			flare = true,
			ring = true,
			rays = true,
			rune = true,
			feather = true,
			speed = true,
			smoke = true,
			beam = true,
			crack = true,
			sparkle = true,
			orb = true,
			impact = true,
			lightning = true,
			streak = true,
			wisp = true,
			lightband = true,
			cumulus = true,
			petal = true,
			clouds = true,
			cloudsea = true,
			ocean_temple = true,
			ocean_spray = true,
			ocean_bubbles = true,
			chest_color = true,
			chest_normal = true,
			chest_rough = true,
			ocean_sheet = true,
			caustic = true,
			clock_line = true,
			clock_color = true,
			clock_normal = true,
			clock_rough = true,
			pillar_night = true,
			rainbow_ring = true,
			rainbow_pillar = true,
			forge_color = true,
			forge_normal = true,
			forge_rough = true,
			forge_glow = true,
			lava = true,
			spark_ring = true,
			galaxy = true,
			dragon_color = true,
			dragon_normal = true,
			dragon_rough = true,
			dragon_wing = true,
			dragon_eye = true,
			hoard_color = true,
			hoard_normal = true,
			coin_spin_4x4 = true,
			fire_burst_4x4 = true,
			warp_space = true,
			warp_rift = true,
			warp_flow = true,
			warp_smoke_4x4 = true,
			warp_gate_color = true,
			warp_gate_normal = true,
			warp_book_color = true,
			warp_book_normal = true,
			cardback = true,
			cardframe = true,
			-- ジョブチェンジの演出「紋章の門」（D-454）の絵（roblox-vfx スキルの絵を上げたもの）
			jc_gate_sigil = true,
			jc_floor_sigil = true,
			jc_dash_ring = true,
			jc_charge_in_4x4 = true,
			jc_impact_4x4 = true,
			jc_shatter_4x4 = true,
			jc_shock_spiked_4x4 = true,
			jc_shockwave_4x4 = true,
			jc_energy_beam = true,
			jc_flare = true,
			jc_sparks_8x8 = true,
		}
		for key, v in d.Images.fx or {} do
			asset(`Images.fx.{key}`, v)
			if not FX_KEYS[key] then
				c:error(`Images.fx.{key}`, "知らない鍵（assets/fx の絵と jc_* の鍵だけ）")
			end
		end
		for key, row in d.Images.meshes or {} do
			asset(`Images.meshes.{key}.mesh`, row.mesh)
			if row.texture ~= nil then
				asset(`Images.meshes.{key}.texture`, row.texture)
			elseif type(row.look) ~= "string" then
				c:error(`Images.meshes.{key}`, "texture か look のどちらかが必要")
			end
		end
		if d.Images.map then
			for i, v in d.Images.map.tiles or {} do
				asset(`Images.map.tiles[{i}]`, v)
			end
			if d.Images.map.guild ~= nil then
				asset("Images.map.guild", d.Images.map.guild)
			end
		end
		if d.Images.uiSheet ~= nil then
			asset("Images.uiSheet", d.Images.uiSheet)
		end
		if d.Images.monsterPx ~= nil then
			c:number("Images.monsterPx", d.Images.monsterPx, 1, 4096)
		end
		-- 面の質感の部品（D-395）：9スライスの切り方が絵の中に収まっていること
		for key, s in d.Images.skin or {} do
			local p = `Images.skin.{key}`
			asset(p .. ".image", s.image)
			local size = s.size
			if type(size) ~= "table" or #size ~= 2 then
				c:error(p .. ".size", "{幅, 高さ} でない")
				continue
			end
			c:number(p .. ".size[1]", size[1], 1, 1024)
			c:number(p .. ".size[2]", size[2], 1, 1024)
			if s.slice ~= nil then
				local sl = s.slice
				if type(sl) ~= "table" or #sl ~= 4 then
					c:error(p .. ".slice", "{左, 上, 右, 下} でない")
				elseif
					not (
						0 < sl[1]
						and sl[1] < sl[3]
						and sl[3] < size[1]
						and 0 < sl[2]
						and sl[2] < sl[4]
						and sl[4] < size[2]
					)
				then
					c:error(
						p .. ".slice",
						"切り方が絵の中に収まっていない（0 < 左 < 右 < 幅、0 < 上 < 下 < 高さ）"
					)
				end
				c:number(p .. ".scale", s.scale, 0.01, 4)
			end
			for _, f in { "inset", "radius", "pad" } do
				if s[f] ~= nil then
					c:number(p .. "." .. f, s[f], 0, 200)
				end
			end
			if s.designH ~= nil then
				c:number(p .. ".designH", s.designH, 1, 512)
			end
			if s.tile ~= nil then
				c:number(p .. ".tile", s.tile, 1, 2048)
			end
		end
		for i, ch in d.Images.chests or {} do
			asset(`Images.chests[{i}].closed`, ch.closed)
			asset(`Images.chests[{i}].open`, ch.open)
		end
		if d.Images.chests and type(d.Rarities) == "table" and #d.Images.chests > #d.Rarities then
			c:error("Images.chests", "レアリティの数より多い")
		end
	end

	-- 名前（D-054）
	for _, key in { "m", "f", "dem" } do
		local list = if type(d.Names) == "table" then d.Names[key] else nil
		if c:array(`Names.{key}`, list) and #list == 0 then
			c:error(`Names.{key}`, "空のリスト")
		end
	end

	-- ユニーク（D-055）
	local jobIds, giftIds = idSet(d.Jobs), idSet(d.Gifts)
	c:uniqueIds("Uniques", d.Uniques, "uni_")
	local loginOrders: { [number]: boolean } = {}
	local exclusiveIds = exclusiveGiftSet(d)
	local exclusiveOwner: { [string]: string } = {}
	if type(d.Uniques) == "table" then
		for i, u in d.Uniques do
			local p = `Uniques[{i}]`
			c:ref(p .. ".jobId", u.jobId, jobIds)
			oneOf(c, p .. ".gender", u.gender, { m = true, f = true })
			for _, s in Types.STAT_KEYS do
				c:integer(`{p}.baseStats.{s}`, if type(u.baseStats) == "table" then u.baseStats[s] else nil, 0)
			end
			for k, g in u.giftIds or {} do
				c:ref(`{p}.giftIds[{k}]`, g, giftIds)
				if exclusiveIds[g] then
					c:error(`{p}.giftIds[{k}]`, `専用ギフトは exclusiveGiftId に書く: {g}`)
				end
			end
			-- 専用ギフト（D-165）：持ち主のユニークは1人だけ。ギフトの枠（giftMax）に数える
			if u.exclusiveGiftId ~= nil then
				c:ref(p .. ".exclusiveGiftId", u.exclusiveGiftId, giftIds)
				if giftIds[u.exclusiveGiftId] and not exclusiveIds[u.exclusiveGiftId] then
					c:error(p .. ".exclusiveGiftId", `exclusive = true のギフトが必要: {u.exclusiveGiftId}`)
				elseif exclusiveOwner[u.exclusiveGiftId] then
					c:error(
						p .. ".exclusiveGiftId",
						`専用ギフトを2人のユニークが参照: {u.exclusiveGiftId}（{exclusiveOwner[u.exclusiveGiftId]} と {tostring(
							u.id
						)}）`
					)
				else
					exclusiveOwner[u.exclusiveGiftId] = tostring(u.id)
				end
				local giftMax = if type(d.Constants) == "table" then d.Constants.giftMax else nil
				if type(giftMax) == "number" and #(u.giftIds or {}) + 1 > giftMax then
					c:error(
						p .. ".exclusiveGiftId",
						`giftIds と専用ギフトの合計が giftMax（{giftMax}）を超える`
					)
				end
			end
			oneOf(c, p .. ".jobChange", u.jobChange, { line = true, none = true })
			-- 入手経路は visitor・firstClear:<dungeonId>・login の3つだけ（D-155, D-169）。
			-- none は使い道を決めるまでどこからも入手しないユニーク（雇用・初回踏破・ログインのどれにも出ない）
			if type(u.acquire) ~= "string" then
				c:error(p .. ".acquire", "文字列が必要")
			elseif string.sub(u.acquire, 1, 11) == "firstClear:" then
				c:ref(p .. ".acquire", string.sub(u.acquire, 12), idSet(d.Dungeons))
			elseif u.acquire == "login" then
				-- ログインボーナス7日目のユニーク（D-155）。配る順 loginOrder は重ならない
				if c:integer(p .. ".loginOrder", u.loginOrder, 1) then
					if loginOrders[u.loginOrder] then
						c:error(p .. ".loginOrder", `loginOrder が重複: {u.loginOrder}`)
					end
					if next(loginOrders) ~= nil then
						-- ログインボーナスは最初の7日だけなので、配るのは loginOrder の一番小さい1人だけ（D-332）
						c:warn(
							p .. ".loginOrder",
							"ログイン用のユニークは1人だけ配る（D-332）。2人目から後は配られない"
						)
					end
					loginOrders[u.loginOrder] = true
				end
			elseif u.acquire ~= "visitor" and u.acquire ~= "none" then
				c:error(p .. ".acquire", `許可されていない値: {u.acquire}`)
			end
		end
	end
	for id in exclusiveIds do
		if not exclusiveOwner[id] then
			c:warn("Gifts", `持ち主のユニークがいない専用ギフト: {id}`)
		end
	end
end

-- 旅の商人の数量限定の品（D-325）
local function validateMerchantSupplies(c: Checker, d: any)
	local k = d.Constants
	if type(k) ~= "table" then
		return
	end
	if c:array("Constants.merchantSupplies", k.merchantSupplies) then
		local itemIds = idSet(d.Items)
		for i, row in k.merchantSupplies do
			local q = `Constants.merchantSupplies[{i}]`
			c:ref(q .. ".itemId", row.itemId, itemIds)
			c:integer(q .. ".count", row.count, 1)
			if c:integer(q .. ".stock", row.stock, 1) and type(row.count) == "number" and row.stock < row.count then
				c:error(q .. ".stock", "在庫が1回の数より少ない（D-328）")
			end
			c:probability(q .. ".chance", row.chance)
			c:number(q .. ".goldMult", row.goldMult, 0)
			if row.needsSmith and i < #k.merchantSupplies then
				c:error(
					q .. ".needsSmith",
					"解放したときに前の行の並びがずれないよう、最後の行に置く（D-486）"
				)
			end
		end
	end
end

-- 伝説の鍛冶屋（D-484〜D-486）
local function validateSmith(c: Checker, d: any)
	local k = d.Constants
	if type(k) ~= "table" then
		return
	end
	local p = "Constants.smith"
	if type(k.smithOpen) ~= "boolean" then
		c:error("Constants.smithOpen", "true か false が必要")
	end
	local s = k.smith
	if type(s) ~= "table" then
		c:error(p, "テーブルが必要")
		return
	end
	local kindIds: { [string]: boolean } = {}
	for _, r in (type(d.MapEvents) == "table" and d.MapEvents.kinds) or {} do
		if r.kind == "smith" then
			kindIds[r.id] = true
		end
	end
	c:ref(p .. ".kindId", s.kindId, kindIds)
	for i, e in k.mapEventKindWeights or {} do
		if type(e) == "table" and e.id == s.kindId then
			c:error(`Constants.mapEventKindWeights[{i}].id`, "鍛冶屋は slotChance で出す（D-484）")
		end
	end
	c:ref(p .. ".stoneItemId", s.stoneItemId, idSet(d.Items))
	c:probability(p .. ".slotChance", s.slotChance)
	c:integer(p .. ".firstVisitEverySlots", s.firstVisitEverySlots, 1)
	c:integer(p .. ".starterStones", s.starterStones, 0)
	c:integer(p .. ".stonesPerForge", s.stonesPerForge, 1)
	c:integer(p .. ".forgesPerVisit", s.forgesPerVisit, 1)
	c:integer(p .. ".raidJoinStones", s.raidJoinStones, 0)
	c:integer(p .. ".raidDefeatStones", s.raidDefeatStones, 0)
	if not c:integer(p .. ".maxGrade", s.maxGrade, 1) then
		return
	end
	if c:array(p .. ".baseGold", s.baseGold) then
		if type(d.Rarities) == "table" and #s.baseGold ~= rarityCount(d) then
			c:error(p .. ".baseGold", `レアリティの数（{rarityCount(d)}）だけ並べる`)
		end
		for i, v in s.baseGold do
			c:integer(`{p}.baseGold[{i}]`, v, 0)
		end
	end
	if c:array(p .. ".gradeMult", s.gradeMult) then
		if #s.gradeMult ~= s.maxGrade then
			c:error(p .. ".gradeMult", `maxGrade（{s.maxGrade}）の数だけ並べる`)
		end
		for i, v in s.gradeMult do
			c:number(`{p}.gradeMult[{i}]`, v, 0)
		end
	end
	if c:array(p .. ".odds", s.odds) then
		if #s.odds ~= s.maxGrade then
			c:error(p .. ".odds", `maxGrade（{s.maxGrade}）の数だけ並べる`)
		end
		for i, o in s.odds do
			local q = `{p}.odds[{i}]`
			c:probability(q .. ".success", o.success)
			c:probability(q .. ".great", o.great)
			c:probability(q .. ".down", o.down)
			if
				type(o.success) == "number"
				and type(o.great) == "number"
				and type(o.down) == "number"
				and o.success + o.great + o.down > 1 + 1e-9
			then
				c:error(q, "確率の合計が 1 を超える")
			end
		end
	end
end

local function validateExpansions(c: Checker, d: any)
	c:uniqueIds("Expansions", d.Expansions, "exp_")
	if type(d.Expansions) ~= "table" then
		return
	end
	for i, e in d.Expansions do
		local p = `Expansions[{i}]`
		oneOf(c, p .. ".kind", e.kind, {
			partySlots = true,
			candidateSlots = true,
			rosterSize = true,
			warehouseSize = true,
			trainingLevel = true,
		})
		local maxValue = if e.kind == "unlockRank"
			then (if type(d.Rarities) == "table" then rarityCount(d) else 0)
			elseif
				e.kind == "trainingLevel"
				and type(d.Constants) == "table"
				and type(d.Constants.trainingFacility) == "table"
			then #d.Constants.trainingFacility
			else nil
		if c:array(p .. ".steps", e.steps) then
			local prev = -math.huge
			for k, s in e.steps do
				local q = `{p}.steps[{k}]`
				if c:integer(q .. ".value", s.value, 1) and s.value <= prev then
					c:error(q .. ".value", "昇順が必要")
				end
				prev = if type(s.value) == "number" then s.value else prev
				if maxValue and type(s.value) == "number" and s.value > maxValue then
					c:error(q .. ".value", `{maxValue} 以下が必要`)
				end
				c:integer(q .. ".gold", s.gold, 0)
				-- 解放の条件（D-414）：初回踏破・踏破の回数の累計・転生の回数の累計（ギルドLvは D-325 で廃止）
				if s.guildLevel ~= nil then
					c:error(q .. ".guildLevel", "ギルドLvは廃止（D-325）。requires を使う")
				end
				if s.requiresClear ~= nil then
					c:error(q .. ".requiresClear", "requires に替えた（D-414）")
				end
				local r = s.requires
				if type(r) ~= "table" then
					c:error(q .. ".requires", "解放の条件が必要（D-414）")
				elseif r.kind == "cleared" then
					c:ref(q .. ".requires.dungeonId", r.dungeonId, idSet(d.Dungeons))
				elseif r.kind == "clears" or r.kind == "rebirths" then
					c:integer(q .. ".requires.count", r.count, 1)
				else
					c:error(q .. ".requires.kind", "cleared / clears / rebirths のどれか（D-414）")
				end
			end
		end
	end
end

-- id → 行 の索引を作る
-- 日替わりの特性（D-156、04章 §7）
local DAILY_TRAIT_EFFECTS = {
	chestMult = true,
	expMult = true,
	atkPctPhysical = true,
	atkPctMagic = true,
	travelMult = true,
}

local function validateDailyTraits(c: Checker, d: any)
	local rows = d.DailyTraits
	if not c:array("DailyTraits", rows) then
		return
	end
	if #rows == 0 then
		c:error("DailyTraits", "1行以上が必要")
	end
	c:uniqueIds("DailyTraits", rows, "dt_")
	for i, r in rows do
		local p = `DailyTraits[{i}]`
		oneOf(c, p .. ".effect", r.effect, DAILY_TRAIT_EFFECTS)
		if r.effect == "chestMult" or r.effect == "expMult" then
			c:number(p .. ".value", r.value, 1) -- 良い効果だけ（D-156）
		elseif r.effect == "travelMult" then
			c:number(p .. ".value", r.value, 0, 1)
		else
			c:number(p .. ".value", r.value, 0)
		end
	end
	-- どの帯にも当たるダンジョンがあること（06章 §16）
	local K = d.Constants
	if type(K) == "table" and type(K.dailyTraitBands) == "table" and type(d.Dungeons) == "table" then
		for i, b in K.dailyTraitBands do
			local found = false
			for _, dg in d.Dungeons do
				if type(b) == "table" and type(dg.tier) == "number" and dg.tier >= b.min and dg.tier <= b.max then
					found = true
				end
			end
			if not found then
				c:error(`Constants.dailyTraitBands[{i}]`, "その帯の難度のダンジョンがない")
			end
		end
	end
end

-- 特別な宝箱（D-166, D-171、04章 §11）
local RARE_PILE = "special:rare"

-- 特産品（D-411）：ダンジョン・基本アイテムを参照し、固有の効果は5種類
local SIGNATURE_KINDS = {
	atkVsTagPct = true,
	chestRankUp = true,
	travelCut = true,
	raidDamagePct = true,
	bossDamageCut = true,
}
local function validateSignatures(c: Checker, d: any)
	local rows = d.Signatures
	if not c:array("Signatures", rows) then
		return
	end
	c:uniqueIds("Signatures", rows, "sig_")
	local dungeonIds, baseIds, tags = {}, {}, {}
	for _, g in (if type(d.Dungeons) == "table" then d.Dungeons else {}) do
		dungeonIds[g.id] = true
	end
	for _, b in (if type(d.EquipmentBases) == "table" then d.EquipmentBases else {}) do
		baseIds[b.id] = true
	end
	for _, m in (if type(d.Monsters) == "table" then d.Monsters else {}) do
		if type(m.raceTag) == "string" then
			tags[m.raceTag] = true
		end
	end
	for i, r in rows do
		local p = `Signatures[{i}]`
		c:string(p .. ".name", r.name)
		c:string(p .. ".descEn", r.descEn)
		c:ref(p .. ".dungeonId", r.dungeonId, dungeonIds)
		c:ref(p .. ".baseId", r.baseId, baseIds)
		local e = r.effect
		if type(e) ~= "table" or not SIGNATURE_KINDS[e.kind] then
			c:error(
				p .. ".effect.kind",
				"atkVsTagPct / chestRankUp / travelCut / raidDamagePct / bossDamageCut のどれか（D-411）"
			)
		else
			if e.kind == "atkVsTagPct" then
				c:ref(p .. ".effect.tag", e.tag, tags)
				c:number(p .. ".effect.value", e.value, 0)
			elseif e.kind == "chestRankUp" or e.kind == "travelCut" or e.kind == "bossDamageCut" then
				c:number(p .. ".effect.value", e.value, 0, 0.9)
			else
				c:number(p .. ".effect.value", e.value, 0)
			end
		end
	end
end

-- 大型ダンジョン（D-441）とレリック（D-444）
local RELIC_KINDS = { healPct = true, lifesteal = true, doubleHit = true, defPct = true }
local function validateGreatDungeons(c: Checker, d: any)
	local rows = d.GreatDungeons
	if not c:array("GreatDungeons", rows) then
		return
	end
	c:uniqueIds("GreatDungeons", rows, "gdg_")
	local monsterIds = idSet(d.Monsters)
	local normalIds = idSet(d.Dungeons)
	local jobIdsGreat = idSet(d.Jobs)
	local nRarity = if type(d.Rarities) == "table" then #d.Rarities else 0
	for i, g in rows do
		local p = `GreatDungeons[{i}]`
		c:string(p .. ".name", g.name)
		c:string(p .. ".nameEn", g.nameEn)
		c:integer(p .. ".tier", g.tier, 1)
		c:integer(p .. ".layerFloors", g.layerFloors, 1)
		c:integer(p .. ".floors", g.floors, 1)
		if type(g.floors) == "number" and type(g.layerFloors) == "number" and g.floors % g.layerFloors ~= 0 then
			c:error(p .. ".floors", "layerFloors で割り切れる数（D-441 ③）")
		end
		if type(g.layerFloors) == "number" and g.layerFloors % 2 == 0 then
			c:error(p .. ".layerFloors", "奇数（戦闘で始まり中ボスで終わる：D-441 ③）")
		end
		for _, key in { "monsters", "midBosses", "bosses" } do
			if c:array(p .. "." .. key, g[key]) then
				for j, m in g[key] do
					c:ref(`{p}.{key}[{j}].id`, m.id, monsterIds)
				end
			end
		end
		c:ref(p .. ".unlockAfterClear", g.unlockAfterClear, normalIds)
		if g.unlockClears ~= nil then
			c:integer(p .. ".unlockClears", g.unlockClears, 1, 2) -- D-456：2＝初回踏破のあと、もう一度踏破したとき
		end
		-- 職業の指南書は大型ダンジョンだけから出る（D-446・D-448）。宝箱のまれなおまけ（jobPotionTargets・jobPotionChance）と、
		-- 走破したときの1冊（clearJobManuals）。どちらも書かなくてよい
		if g.jobPotionTargets ~= nil then
			weightedRefs(c, p .. ".jobPotionTargets", g.jobPotionTargets, jobIdsGreat)
			c:probability(p .. ".jobPotionChance", g.jobPotionChance)
		elseif g.jobPotionChance ~= nil then
			c:error(p .. ".jobPotionChance", "jobPotionTargets がないと使わない（D-448）")
		end
		local cm = g.clearJobManuals
		if cm ~= nil then
			if type(cm) ~= "table" then
				c:error(p .. ".clearJobManuals", "{ jobs, chance, pityMisses } の表（D-448）")
			else
				if c:array(p .. ".clearJobManuals.jobs", cm.jobs) then
					for k, j in cm.jobs do
						c:ref(`{p}.clearJobManuals.jobs[{k}]`, j, jobIdsGreat)
					end
				end
				c:probability(p .. ".clearJobManuals.chance", cm.chance)
				c:integer(p .. ".clearJobManuals.pityMisses", cm.pityMisses, 0)
			end
		end
		if c:array(p .. ".layerChestRarityWeights", g.layerChestRarityWeights) then
			local layers = math.ceil((g.floors or 0) / math.max(g.layerFloors or 1, 1))
			if #g.layerChestRarityWeights ~= layers then
				c:error(p .. ".layerChestRarityWeights", `層の数（{layers}）と同じ数の並び（D-441）`)
			end
			for j, w in g.layerChestRarityWeights do
				if type(w) ~= "table" or #w > nRarity then
					c:error(`{p}.layerChestRarityWeights[{j}]`, "レアリティの数までの重みの並び")
				end
			end
		end
	end
	local rel = d.Relics
	if not c:array("Relics", rel) then
		return
	end
	c:uniqueIds("Relics", rel, "rel_")
	local greatIds = idSet(rows)
	local baseIds = idSet(d.EquipmentBases)
	for i, r in rel do
		local p = `Relics[{i}]`
		c:string(p .. ".name", r.name)
		c:string(p .. ".nameEn", r.nameEn)
		c:string(p .. ".descEn", r.descEn)
		if r.descRev ~= nil then
			c:integer(p .. ".descRev", r.descRev, 1)
		end
		c:ref(p .. ".dungeonId", r.dungeonId, greatIds)
		c:ref(p .. ".baseId", r.baseId, baseIds)
		c:integer(p .. ".rarity", r.rarity, 1, nRarity)
		c:integer(p .. ".grade", r.grade, 0)
		c:integer(p .. ".itemLevel", r.itemLevel, 1)
		c:number(p .. ".atkMult", r.atkMult, 0)
		if c:array(p .. ".effects", r.effects) then
			for j, e in r.effects do
				if type(e) ~= "table" or not RELIC_KINDS[e.kind] then
					c:error(`{p}.effects[{j}].kind`, "healPct / lifesteal / doubleHit / defPct のどれか（D-444）")
				else
					c:number(`{p}.effects[{j}].value`, e.value, 0)
				end
			end
		end
	end
end

local function validateSpecialChests(c: Checker, d: any)
	local rows = d.SpecialChests
	if not c:array("SpecialChests", rows) then
		return
	end
	c:uniqueIds("SpecialChests", rows, "spc_")
	local piles: { [string]: boolean } = {}
	local nRarity = rarityCount(d)
	for i, r in rows do
		local p = `SpecialChests[{i}]`
		if type(r.pileKey) ~= "string" or string.sub(r.pileKey, 1, 8) ~= "special:" then
			c:error(p .. ".pileKey", "special: で始まる宝箱の山の鍵が必要")
		elseif piles[r.pileKey] then
			c:error(p .. ".pileKey", `pileKey が重複: {r.pileKey}`)
		else
			piles[r.pileKey] = true
		end
		if r.pileKey == RARE_PILE then
			-- レアダンジョンは相当するダンジョンの表を使う（行に表を持たない：D-171）
			if r.rarityWeights ~= nil then
				c:error(
					p .. ".rarityWeights",
					"レアダンジョンの行は表を持たない（相当するダンジョンの表を使う）"
				)
			end
		else
			if c:array(p .. ".rarityWeights", r.rarityWeights) then
				if #r.rarityWeights > nRarity then
					c:error(p .. ".rarityWeights", `レアリティの数（{nRarity}）以下が必要`)
				end
				local sum = 0
				for k, w in r.rarityWeights do
					if c:number(`{p}.rarityWeights[{k}]`, w, 0) then
						sum += w
					end
				end
				if sum <= 0 then
					c:error(p .. ".rarityWeights", "合計が0より大きいことが必要")
				end
			end
			-- 段位の表（D-412。レイドだけ）：fromRank は2以上で増える順、表はレアリティの数以下
			if r.rankTables ~= nil and c:array(p .. ".rankTables", r.rankTables) then
				local prev = 1
				for j, tbl in r.rankTables do
					local q = `{p}.rankTables[{j}]`
					if c:integer(q .. ".fromRank", tbl.fromRank, 2) then
						if tbl.fromRank <= prev then
							c:error(q .. ".fromRank", "増える順が必要")
						end
						prev = tbl.fromRank
					end
					if c:array(q .. ".rarityWeights", tbl.rarityWeights) then
						if #tbl.rarityWeights > nRarity then
							c:error(q .. ".rarityWeights", `レアリティの数（{nRarity}）以下が必要`)
						end
						local sum = 0
						for k, w in tbl.rarityWeights do
							if c:number(`{q}.rarityWeights[{k}]`, w, 0) then
								sum += w
							end
						end
						if sum <= 0 then
							c:error(q .. ".rarityWeights", "合計が0より大きいことが必要")
						end
					end
				end
			end
		end
		-- 演出の線は持たない（D-317）。残っていたら止める
		for _, old in { "effectMinRarity", "effectRateMin", "effectRateMax" } do
			if r[old] ~= nil then
				c:error(p .. "." .. old, "廃止（D-317：開封演出は ChestFx の門と段で決める）")
			end
		end
	end
end

-- 報酬の形（クエスト・ログインボーナス・プレイ時間で共通。受け取り箱に入る：D-164）
--   { goldMult?, items? = { [itemId] = 数 }, chests? = { { pileKey, count, rank?, rarityWeights? } } }
-- ゴールドは固定額を置かず、係数 goldMult を基準のダンジョンの rewardGoldBase に掛ける（D-190, D-198、06章 §22）
-- 宝箱の山は表を持つ特別な宝箱（D-171）。rank を省けばその表で抽選する。rarityWeights があればその行だけその表で抽選する（D-356）
local function validateRewards(c: Checker, path: string, r: any, d: any)
	if type(r) ~= "table" then
		c:error(path, "報酬のテーブルが必要")
		return
	end
	for k in r do
		if k ~= "goldMult" and k ~= "items" and k ~= "chests" then
			c:error(path, `知らない報酬の種類: {tostring(k)}`)
		end
	end
	if r.goldMult ~= nil then
		c:number(path .. ".goldMult", r.goldMult, 0)
	end
	if r.items ~= nil then
		if type(r.items) ~= "table" then
			c:error(path .. ".items", "テーブルが必要")
		else
			local known = idSet(d.Items)
			for itemId, n in r.items do
				c:ref(path .. ".items", itemId, known)
				for _, it in d.Items or {} do
					if it.id == itemId and it.kind == "sellable" then
						c:error(path .. ".items", `売却用アイテムは報酬にしない: {itemId}`)
					end
				end
				c:integer(`{path}.items.{itemId}`, n, 1)
			end
		end
	end
	if r.chests ~= nil and c:array(path .. ".chests", r.chests) then
		local piles: { [string]: boolean } = {}
		for _, row in d.SpecialChests or {} do
			if row.pileKey ~= RARE_PILE and row.rarityWeights ~= nil then
				piles[row.pileKey] = true
			end
		end
		for i, ch in r.chests do
			local q = `{path}.chests[{i}]`
			if type(ch) ~= "table" then
				c:error(q, "テーブルが必要")
			else
				if type(ch.pileKey) ~= "string" or not piles[ch.pileKey] then
					c:error(
						q .. ".pileKey",
						`表を持つ特別な宝箱の山が必要（値: {tostring(ch.pileKey)}）`
					)
				end
				c:integer(q .. ".count", ch.count, 1)
				if ch.rank ~= nil then
					c:integer(q .. ".rank", ch.rank, 1, rarityCount(d))
				end
				if ch.rarityWeights ~= nil then
					if ch.rank ~= nil then
						c:error(q, "rank と rarityWeights は片方だけ")
					end
					if c:array(q .. ".rarityWeights", ch.rarityWeights) then
						if #ch.rarityWeights > rarityCount(d) then
							c:error(q .. ".rarityWeights", `レアリティの数（{rarityCount(d)}）以下が必要`)
						end
						local sum = 0
						for k, w in ch.rarityWeights do
							if c:number(`{q}.rarityWeights[{k}]`, w, 0) then
								sum += w
							end
						end
						if sum <= 0 then
							c:error(q .. ".rarityWeights", "合計が0より大きいことが必要")
						end
					end
				end
			end
		end
	end
end

local QUEST_KINDS = {
	expeditions = true,
	chestsOpened = true,
	hires = true,
	trainings = true,
	clears = true,
	rebirths = true,
	dailyBonusDays = true, -- D-434 ②
}
local QUEST_REQUIRES = { partyOpening = true, trainable = true, rebirthable = true } -- D-434 ①

-- クエスト・ログインボーナス・プレイ時間（D-153, D-154, D-155）
local function validateRewardSources(c: Checker, d: any)
	local K = if type(d.Constants) == "table" then d.Constants else {}
	-- 報酬のゴールドの基準（D-190）はダンジョンごとの rewardGoldBase に移した（D-198。検査はダンジョンの検証で行う）
	if K.rewardGoldBase ~= nil then
		c:error("Constants.rewardGoldBase", "Dungeons の rewardGoldBase に移した（D-198）")
	end
	local rows = d.Quests
	if c:array("Quests", rows) then
		c:uniqueIds("Quests", rows, "qst_")
		local counts = { daily = 0, weekly = 0 }
		local fixedCounts = { daily = 0, weekly = 0 }
		for i, q in rows do
			local p = `Quests[{i}]`
			oneOf(c, p .. ".period", q.period, { daily = true, weekly = true })
			oneOf(c, p .. ".kind", q.kind, QUEST_KINDS)
			if q.kind == "rebirths" and q.period ~= "weekly" then
				c:error(p .. ".kind", "転生のお題はウィークリーだけ（D-153）")
			end
			if q.kind == "dailyBonusDays" and q.period ~= "weekly" then
				c:error(p .. ".kind", "日数のお題はウィークリーだけ（D-434）")
			end
			-- 量は amount（固定）か amountPerParty のどちらか1つ（D-434）
			if (q.amount == nil) == (q.amountPerParty == nil) then
				c:error(p, "amount と amountPerParty のどちらか1つを置く（D-434）")
			elseif q.amount ~= nil then
				c:integer(p .. ".amount", q.amount, 1)
			else
				c:integer(p .. ".amountPerParty", q.amountPerParty, 1)
			end
			if q.requires ~= nil then
				oneOf(c, p .. ".requires", q.requires, QUEST_REQUIRES)
			end
			if q.fixed ~= nil and type(q.fixed) ~= "boolean" then
				c:error(p .. ".fixed", "true / false")
			end
			validateRewards(c, p .. ".rewards", q.rewards, d)
			if counts[q.period] then
				counts[q.period] += 1
				if q.fixed then
					fixedCounts[q.period] += 1
				end
			end
		end
		if type(K.questDailyCount) == "number" and counts.daily < K.questDailyCount then
			c:error("Quests", `デイリーの候補が questDailyCount（{K.questDailyCount}）より少ない`)
		end
		if type(K.questWeeklyCount) == "number" and counts.weekly < K.questWeeklyCount then
			c:error(
				"Quests",
				`ウィークリーの候補が questWeeklyCount（{K.questWeeklyCount}）より少ない`
			)
		end
		if type(K.questDailyCount) == "number" and fixedCounts.daily > K.questDailyCount then
			c:error("Quests", "毎回入れるデイリー（fixed）が questDailyCount より多い（D-434）")
		end
		if type(K.questWeeklyCount) == "number" and fixedCounts.weekly > K.questWeeklyCount then
			c:error(
				"Quests",
				"毎回入れるウィークリー（fixed）が questWeeklyCount より多い（D-434）"
			)
		end
	end
	validateRewards(c, "Constants.questDailyBonus", K.questDailyBonus, d)
	validateRewards(c, "Constants.questWeeklyBonus", K.questWeeklyBonus, d)
	validateRewards(c, "Constants.firstClearRewards", K.firstClearRewards, d) -- 初回踏破の報酬（D-329）
	-- レアダンジョンのレアドロップ（D-329 → D-413）
	if K.rareDungeonMirror ~= nil then
		c:error("Constants.rareDungeonMirror", "廃止（D-413：rareDungeonDrops に。手鏡・ロケットの行）")
	end
	if c:array("Constants.rareDungeonDrops", K.rareDungeonDrops) then
		for i, rm in K.rareDungeonDrops do
			local p = `Constants.rareDungeonDrops[{i}]`
			c:ref(p .. ".itemId", rm.itemId, idSet(d.Items))
			c:probability(p .. ".chance", rm.chance)
			c:integer(p .. ".dailyCap", rm.dailyCap, 0)
		end
	end

	-- 紹介の報酬（D-157, D-180）：招待された側・招待した側
	if type(K.referralRewards) ~= "table" then
		c:error("Constants.referralRewards", "テーブルが必要")
	else
		for _, role in { "invitee", "inviter" } do
			validateRewards(c, `Constants.referralRewards.{role}`, K.referralRewards[role], d)
		end
	end

	-- ログインボーナス：1〜6日目と fallback（7日目はユニーク）
	local L = d.LoginBonus
	if type(L) ~= "table" then
		c:error("LoginBonus", "テーブルが必要")
	else
		if c:array("LoginBonus.days", L.days, 6) then
			for i, r in L.days do
				validateRewards(c, `LoginBonus.days[{i}]`, r, d)
			end
		end
		validateRewards(c, "LoginBonus.fallback", L.fallback, d)
	end

	-- プレイ時間：段階は昇順、1日の上限まで
	local P = d.PlaytimeRewards
	if c:array("PlaytimeRewards", P) then
		if #P == 0 then
			c:error("PlaytimeRewards", "1行以上が必要")
		end
		local prev = 0
		for i, row in P do
			local p = `PlaytimeRewards[{i}]`
			if c:integer(p .. ".minutes", row.minutes, 1) then
				if row.minutes <= prev then
					c:error(p .. ".minutes", "昇順が必要")
				end
				if type(K.playtimeDailyCapSeconds) == "number" and row.minutes * 60 > K.playtimeDailyCapSeconds then
					c:error(p .. ".minutes", "playtimeDailyCapSeconds を超える段階は届かない")
				end
				prev = row.minutes
			end
			validateRewards(c, p .. ".rewards", row.rewards, d)
		end
	end
end

-- マップイベント（D-152、04章 §12）：種類と出る場所。割合（mapEventKindWeights）は種類を指す
local MAP_EVENT_KINDS = { rareDungeon = true, raid = true, merchant = true, smith = true }

local function validateMapEvents(c: Checker, d: any)
	local M = d.MapEvents
	if type(M) ~= "table" then
		c:error("MapEvents", "テーブルが必要")
		return
	end
	local ids = c:uniqueIds("MapEvents.kinds", M.kinds, "mev_")
	if type(M.kinds) == "table" then
		local seenKind: { [string]: boolean } = {}
		for i, r in M.kinds do
			local p = `MapEvents.kinds[{i}].kind`
			oneOf(c, p, r.kind, MAP_EVENT_KINDS)
			if r.unlockAfterDungeon ~= nil then
				local q = `MapEvents.kinds[{i}].unlockAfterDungeon`
				local found = false
				for _, dg in d.Dungeons or {} do
					if dg.id == r.unlockAfterDungeon then
						found = true
					end
				end
				if not found then
					c:error(q, `知らないダンジョン: {tostring(r.unlockAfterDungeon)}`)
				end
			end
			if type(r.kind) == "string" then
				if seenKind[r.kind] then
					c:error(p, `kind が重複: {r.kind}`)
				end
				seenKind[r.kind] = true
			end
		end
	end
	local placeIds = c:uniqueIds("MapEvents.places", M.places, "mev_")
	if type(M.places) == "table" and #M.places == 0 then
		c:error("MapEvents.places", "1行以上が必要")
	end
	if type(M.places) == "table" then
		for i, r in M.places do
			c:number(`MapEvents.places[{i}].distance`, if type(r) == "table" then r.distance else nil, 0.1) -- D-274
		end
	end
	for id in placeIds do
		if ids[id] then
			c:error("MapEvents.places", `種類と同じ id: {id}`)
		end
	end
	local K = d.Constants
	if type(K) == "table" and type(K.mapEventKindWeights) == "table" then
		for i, e in K.mapEventKindWeights do
			c:ref(`Constants.mapEventKindWeights[{i}].id`, if type(e) == "table" then e.id else nil, ids)
		end
	end
end

-- バランスの目標の表（MB。D-291〜D-296・D-405、src/data/BalanceTargets.luau）。ゲームの動きには使わない
local BALANCE_SOURCES = { autoplay = true, sim = true }
local BALANCE_JUDGES = { near = true, atLeast = true, atMost = true, share = true, baseline = true, observe = true }
-- player は人に近い型（D-405 ③）。体験スコアの型（light・core・heavy）は別に確かめる
local BALANCE_PROFILES = { light = true, core = true, heavy = true, player = true }
local EXPERIENCE_PROFILES = { light = true, core = true, heavy = true }
local BALANCE_COLUMNS =
	{ adventure = true, quest = true, login = true, playtime = true, friend = true, mapevent = true }

local function validateBalanceTargets(c: Checker, d: any)
	local bt = d.BalanceTargets
	if type(bt) ~= "table" then
		c:error("BalanceTargets", "テーブルが必要")
		return
	end
	c:integer("BalanceTargets.seeds", bt.seeds, 1)
	local rows = bt.targets
	if not c:array("BalanceTargets.targets", rows) then
		return
	end
	c:uniqueIds("BalanceTargets.targets", rows, "bal_")
	local dungeons = idSet(d.Dungeons)
	for i, r in rows do
		local p = `BalanceTargets.targets[{i}]`
		if type(r.decision) ~= "string" or not string.find(r.decision, "^D%-%d+") then
			c:error(p .. ".decision", "根拠の決定ID（D-xxx）が必要")
		end
		if type(r.name) ~= "string" or r.name == "" then
			c:error(p .. ".name", "名前が必要")
		end
		if type(r.metric) ~= "string" or r.metric == "" then
			c:error(p .. ".metric", "指標の名前が必要")
		end
		oneOf(c, p .. ".source", r.source, BALANCE_SOURCES)
		oneOf(c, p .. ".judge", r.judge, BALANCE_JUDGES)
		if r.source == "autoplay" then
			if c:array(p .. ".profiles", r.profiles) then
				for k, prof in r.profiles do
					oneOf(c, `{p}.profiles[{k}]`, prof, BALANCE_PROFILES)
				end
			end
			if r.friends ~= nil then
				c:integer(p .. ".friends", r.friends, 0)
			end
		elseif r.profiles ~= nil or r.friends ~= nil then
			c:error(p, "profiles・friends は source = autoplay のときだけ")
		end
		if r.byDungeon ~= nil and type(r.byDungeon) == "table" then
			for id, v in r.byDungeon do
				c:ref(`{p}.byDungeon`, id, dungeons)
				c:number(`{p}.byDungeon.{id}`, v, 0)
			end
		end
		if r.byProfile ~= nil and type(r.byProfile) == "table" then
			for prof, v in r.byProfile do
				oneOf(c, `{p}.byProfile`, prof, BALANCE_PROFILES)
				c:number(`{p}.byProfile.{prof}`, v, 0)
			end
		end
		if r.judge == "near" or r.judge == "atLeast" or r.judge == "atMost" then
			if r.value == nil and r.byProfile == nil and r.byDungeon == nil then
				c:error(p, "value・byProfile・byDungeon のどれかが必要")
			elseif r.value ~= nil then
				c:number(p .. ".value", r.value, 0)
			end
			if r.judge == "near" then
				if r.tol == nil and r.tolAbs == nil then
					c:error(p, "near には tol（割合）か tolAbs（絶対値）が必要")
				end
				if r.tol ~= nil then
					c:number(p .. ".tol", r.tol, 0, 1)
				end
				if r.tolAbs ~= nil then
					c:number(p .. ".tolAbs", r.tolAbs, 0)
				end
			end
		elseif r.judge == "share" then
			if type(r.columns) ~= "table" then
				c:error(p .. ".columns", "入手先ごとの目標（%）が必要")
			else
				local sum = 0
				for col, v in r.columns do
					oneOf(c, `{p}.columns`, col, BALANCE_COLUMNS)
					if c:number(`{p}.columns.{col}`, v, 0, 100) then
						sum += v
					end
				end
				if sum > 100 then
					c:error(p .. ".columns", `合計が100を超える: {sum}`)
				end
			end
			c:number(p .. ".tolPt", r.tolPt, 0, 100)
		end
	end
end

-- 体験スコアの表（MX。D-301、src/data/ExperienceScores.luau）。ゲームの動きには使わない
local function validateExperienceScores(c: Checker, d: any)
	local es = d.ExperienceScores
	if type(es) ~= "table" then
		c:error("ExperienceScores", "テーブルが必要")
		return
	end
	if c:array("ExperienceScores.profiles", es.profiles) then
		for i, prof in es.profiles do
			oneOf(c, `ExperienceScores.profiles[{i}]`, prof, EXPERIENCE_PROFILES)
		end
	end
	if not c:array("ExperienceScores.categories", es.categories) then
		return
	end
	local ids: { [string]: boolean } = {}
	for i, cat in es.categories do
		local p = `ExperienceScores.categories[{i}]`
		if type(cat.id) ~= "string" or ids[cat.id] then
			c:error(p .. ".id", "重複しない id が必要")
		else
			ids[cat.id] = true
		end
		if type(cat.name) ~= "string" or cat.name == "" then
			c:error(p .. ".name", "名前が必要")
		end
		c:number(p .. ".weight", cat.weight, 0)
		if c:array(p .. ".items", cat.items) then
			for k, item in cat.items do
				local q = `{p}.items[{k}]`
				if type(item.metric) ~= "string" or item.metric == "" then
					c:error(q .. ".metric", "指標の名前が必要")
				end
				if c:number(q .. ".good", item.good) and c:number(q .. ".bad", item.bad) and item.good == item.bad then
					c:error(q, "good と bad が同じ")
				end
			end
		end
	end
end

local function byId(rows: any): { [string]: any }
	local m = {}
	if type(rows) == "table" then
		for _, r in rows do
			m[r.id] = r
		end
	end
	return m
end

-- 公開 API ----------------------------------------------------------------

-- data（src/data の束）を検証し、問題の一覧を返す
-- 英語名（D-231 ⑥・D-233 ①）：画面に出す固有名は英語。日本語の name は文書・デバッグ用に残す。
-- 冒険者の名前（Names・StarterSet・Uniques の name）は保存される文字なので、英語そのものを name に持つ
local NAME_EN_TABLES = {
	"Dungeons",
	"EquipmentBases",
	"EquipmentLooks",
	"Expansions",
	"Gifts",
	"Items",
	"Jobs",
	"Modifiers",
	"Rarities",
	"Monsters",
	"Signatures",
	"Quests",
}
local function validateEnglishNames(c: Checker, d: any)
	for _, key in NAME_EN_TABLES do
		local rows = d[key]
		if type(rows) == "table" then
			for i, row in rows do
				local v = type(row) == "table" and row.nameEn
				if type(v) ~= "string" or v == "" or string.find(v, "[^%w%s%p]") ~= nil then
					c:error(
						`{key}[{i}].nameEn`,
						"英語名（ASCII の空でない文字列）が必要（D-231 ⑥）"
					)
				end
			end
		end
	end
	local function ascii(path: string, v: any)
		if type(v) ~= "string" or v == "" or string.find(v, "[^%w%s%p]") ~= nil then
			c:error(path, "冒険者の名前は英語（ASCII の空でない文字列）（D-231 ⑥）")
		end
	end
	if type(d.Names) == "table" then
		for g, list in d.Names do
			if type(list) == "table" then
				for i, v in list do
					ascii(`Names.{g}[{i}]`, v)
				end
			end
		end
	end
	for _, key in { "Uniques" } do
		if type(d[key]) == "table" then
			for i, row in d[key] do
				ascii(`{key}[{i}].name`, type(row) == "table" and row.name)
			end
		end
	end
	if type(d.StarterSet) == "table" and type(d.StarterSet.adventurers) == "table" then
		for i, row in d.StarterSet.adventurers do
			ascii(`StarterSet.adventurers[{i}].name`, type(row) == "table" and row.name)
		end
	end
end

-- 開封演出の台本の信頼度の表（D-321）。正直さ（D-141）に関わる値は、表の段階で止める
local CUT_IN_FRAMES = { none = true, bronze = true, silver = true, gold = true }
local function validateChestFxScripts(c: Checker, d: any)
	local t = d.ChestFxScripts
	if type(t) ~= "table" then
		c:error("ChestFxScripts", "表が必要（D-321）")
		return
	end
	local K = d.Constants
	local nLevels = if type(K) == "table" and type(K.chestFxLevelRatios) == "table"
		then #K.chestFxLevelRatios + 1
		else 5
	local BIG, MAX = 4, nLevels -- 段の番号は ChestFx（1 一覧・2 小・3 中・4 大・5 最大：D-363）
	if c:array("ChestFxScripts.levels", t.levels, nLevels) then
		for lv, row in t.levels do
			local p = `ChestFxScripts.levels[{lv}]`
			c:probability(p .. ".omen", row.omen)
			c:probability(p .. ".lock", row.lock)
			c:probability(p .. ".holdChange", row.holdChange)
			c:probability(p .. ".sleeper", row.sleeper or 0) -- 確変（D-470）
			c:integer(p .. ".climb", row.climb, 0)
			c:number(p .. ".seconds", row.seconds, 0)
			if type(row.chanceButton) ~= "boolean" then
				c:error(p .. ".chanceButton", "true か false が必要")
			end
			if lv ~= MAX and type(row.lock) == "number" and row.lock > 0 then
				c:error(p .. ".lock", "確定演出は最大の段だけ（D-141）")
			end
			if c:weights(p .. ".seals", row.seals, "weight") then
				for i, e in row.seals do
					if c:integer(`{p}.seals[{i}].v`, e.v, 1, 4) and e.v == 4 and lv < BIG and e.weight > 0 then
						c:error(`{p}.seals[{i}].v`, "封印4つは大以上の段だけ（D-141）")
					end
				end
			end
			if c:weights(p .. ".falseStarts", row.falseStarts, "weight") then
				for i, e in row.falseStarts do
					c:integer(`{p}.falseStarts[{i}].v`, e.v, 0)
				end
			end
			if c:weights(p .. ".cutIn", row.cutIn, "weight") then
				for i, e in row.cutIn do
					if not CUT_IN_FRAMES[e.v] then
						c:error(`{p}.cutIn[{i}].v`, "none・bronze・silver・gold のどれか")
					end
				end
			end
			if c:weights(p .. ".hold", row.hold, "weight") then
				for i, e in row.hold do
					c:integer(`{p}.hold[{i}].v`, e.v, 0, 4)
				end
			end
		end
	end
	if type(t.batch) ~= "table" then
		c:error("ChestFxScripts.batch", "表が必要")
	else
		for _, key in { "foreshadow", "swarm" } do
			if c:array(`ChestFxScripts.batch.{key}`, t.batch[key], nLevels) then
				for lv, v in t.batch[key] do
					c:probability(`ChestFxScripts.batch.{key}[{lv}]`, v)
				end
			end
		end
	end
end

-- 別の世界の開封演出の初出しの表：id の重複なし、時刻は昇順、当てる品の決まり
local function validateChestFxWorlds(c: Checker, d: any)
	local t = d.ChestFxWorlds
	if type(t) ~= "table" or type(t.worlds) ~= "table" or type(t.first) ~= "table" then
		c:error("ChestFxWorlds", "worlds と first の表が必要")
		return
	end
	local seen, prev = {}, 0
	for i, w in t.worlds do
		local p = `ChestFxWorlds.worlds[{i}]`
		if type(w.id) ~= "string" or w.id == "" or seen[w.id] then
			c:error(p .. ".id", "重複のない鍵が必要")
		else
			seen[w.id] = true
		end
		if c:number(p .. ".minutes", w.minutes, 0) then
			if w.minutes <= prev then
				c:error(p .. ".minutes", "前の演出より後の時刻が必要")
			end
			prev = w.minutes
		end
		c:number(p .. ".wait", w.wait, 0)
	end
	-- バッジ（0 はまだない）。同じ番号を2つの演出で使わない。8種すべての条件に、表の演出がもれなく入っている
	local all = t.allBadge
	if type(all) ~= "table" or type(all.requires) ~= "table" then
		c:error("ChestFxWorlds.allBadge", "番号と requires が必要")
		return
	end
	local rows = table.clone(t.worlds)
	table.insert(rows, all)
	for _, key in { "badgeId", "badgeIdProd" } do
		local used = {}
		for i, w in rows do
			local p = `ChestFxWorlds.{if w == all then "allBadge" else `worlds[{i}]`}.{key}`
			if c:integer(p, w[key], 0) and w[key] > 0 then
				if used[w[key]] then
					c:error(p, "バッジの番号が重複している")
				end
				used[w[key]] = true
			end
		end
	end
	for id in seen do
		if not table.find(all.requires, id) then
			c:error("ChestFxWorlds.allBadge.requires", `{id} がない`)
		end
	end
	c:integer("ChestFxWorlds.first.maxRarity", t.first.maxRarity, 1, rarityCount(d))
	c:integer("ChestFxWorlds.gradeUp", t.gradeUp, 0)
	c:integer("ChestFxWorlds.first.weaponRolls", t.first.weaponRolls, 0)
	c:number("ChestFxWorlds.first.weaponMinGain", t.first.weaponMinGain, 0)
	c:integer("ChestFxWorlds.first.rolls", t.first.rolls, 1)
	c:integer("ChestFxWorlds.first.tierBelow", t.first.tierBelow, 0)
	c:number("ChestFxWorlds.quietMinutes", t.quietMinutes, 0)
	c:number("ChestFxWorlds.gapMinutes", t.gapMinutes, 0)
	c:number("ChestFxWorlds.repeatMinutes", t.repeatMinutes, 0)
	c:number("ChestFxWorlds.warmMinutes", t.warmMinutes, 0)
end

-- 計測の表（D-387・D-390）：Roblox の上限（limits）を超えない・名前の形・項目は3つまで
local ANALYTICS_NAME = "^[%a%d%._%-]+$" -- Journeys の名前と同じ文字（英数字と . - _）。先頭の _ は不可
local function validateAnalytics(c: Checker, d: any)
	local A = d.Analytics
	if type(A) ~= "table" then
		c:error("Analytics", "テーブルが必要")
		return
	end
	local L = A.limits
	if type(L) ~= "table" then
		c:error("Analytics.limits", "テーブルが必要")
		return
	end
	local function name(path: string, v: any)
		if not c:string(path, v) then
			return
		end
		if #v > L.nameLength or not string.match(v, ANALYTICS_NAME) or string.sub(v, 1, 1) == "_" then
			c:error(path, `英数字と . - _ で {L.nameLength} 字まで（先頭の _ は不可）: {v}`)
		end
	end
	-- 帯は昇順
	for key, list in A.bands or {} do
		if c:array(`Analytics.bands.{key}`, list) then
			for i = 2, #list do
				if list[i] <= list[i - 1] then
					c:error(`Analytics.bands.{key}[{i}]`, "昇順が必要")
				end
			end
		end
	end
	-- オンボーディング：章は昇順・1段に1つ（chapter か on）
	local maxChapter = if type(d.Tutorial) == "table" then (d.Tutorial.doneChapter or 10) - 1 else 9
	if c:array("Analytics.onboarding", A.onboarding) then
		local last = -1
		for i, s in A.onboarding do
			local p = `Analytics.onboarding[{i}]`
			name(p .. ".name", s.name)
			if s.chapter ~= nil then
				if c:integer(p .. ".chapter", s.chapter, 1, maxChapter) and s.chapter <= last then
					c:error(p .. ".chapter", "昇順が必要")
				end
				last = s.chapter or last
			elseif s.on ~= "join" and s.on ~= "tutorialDone" and s.on ~= "firstOwnDispatch" then
				c:error(p, "chapter か on（join / tutorialDone / firstOwnDispatch）が必要")
			end
		end
		if #A.onboarding > L.stepsPerFunnel then
			c:error("Analytics.onboarding", `段は {L.stepsPerFunnel} まで`)
		end
	end
	-- 流れのファネル（オンボーディングと合わせて funnels 本まで）
	local nFunnels = 1
	for fname, steps in A.funnels or {} do
		nFunnels += 1
		name(`Analytics.funnels.{fname}`, fname)
		if c:array(`Analytics.funnels.{fname}`, steps) then
			if #steps > L.stepsPerFunnel then
				c:error(`Analytics.funnels.{fname}`, `段は {L.stepsPerFunnel} まで`)
			end
			for i, s in steps do
				name(`Analytics.funnels.{fname}[{i}]`, s)
			end
		end
	end
	-- 残った時間のファネル：1段目は終わった、2段目からは stayMinutes の分
	if c:array("Analytics.stayMinutes", A.stayMinutes) then
		local stay = (A.funnels or {}).Stay or {}
		if #stay ~= #A.stayMinutes + 1 then
			c:error("Analytics.stayMinutes", "分の数は、ファネル Stay の段の数より1つ少なくする")
		end
		for i, m in A.stayMinutes do
			c:number(`Analytics.stayMinutes[{i}]`, m, 1)
			if i > 1 and m <= A.stayMinutes[i - 1] then
				c:error(`Analytics.stayMinutes[{i}]`, "昇順が必要")
			end
		end
	end
	if nFunnels > L.funnels then
		c:error(
			"Analytics.funnels",
			`ファネルはオンボーディングと合わせて {L.funnels} 本まで（今 {nFunnels}）`
		)
	end
	-- Journeys
	for jname, j in A.journeys or {} do
		local p = `Analytics.journeys.{jname}`
		name(p, jname)
		if (j.once == true) == (j.session == true) then
			c:error(p, "once か session のどちらか1つが必要")
		end
		if c:array(p .. ".stages", j.stages) then
			if #j.stages > L.journeyStages then
				c:error(p .. ".stages", `段は {L.journeyStages} まで`)
			end
			local seen: { [string]: boolean } = {}
			for i, nodes in j.stages do
				if c:array(`{p}.stages[{i}]`, nodes) then
					if #nodes > L.journeyNodesPerStage then
						c:error(`{p}.stages[{i}]`, `分かれ道は {L.journeyNodesPerStage} まで`)
					end
					for k, n in nodes do
						name(`{p}.stages[{i}][{k}]`, n)
						if type(n) == "string" and seen[n] then
							c:error(`{p}.stages[{i}][{k}]`, `同じ分かれ道が2つの段にある: {n}`)
						end
						if type(n) == "string" then
							seen[n] = true
						end
					end
				end
			end
		end
	end
	name("Analytics.progressionPath", A.progressionPath)
	-- 経済
	local E = A.economy
	if type(E) ~= "table" then
		c:error("Analytics.economy", "テーブルが必要")
	else
		name("Analytics.economy.currency", E.currency)
		name("Analytics.economy.vipSku", E.vipSku)
		name("Analytics.economy.communitySku", E.communitySku)
		-- 数えるアイテム：表にあること、ゴールドと合わせて上限まで、Robux で売る物・配る物が全部入っていること
		if c:array("Analytics.economy.items", E.items) then
			local tracked: { [string]: boolean } = {}
			for i, id in E.items do
				local found = false
				for _, item in d.Items or {} do
					found = found or item.id == id
				end
				if not found then
					c:error(`Analytics.economy.items[{i}]`, `アイテムがない: {tostring(id)}`)
				end
				tracked[id] = true
			end
			if 1 + #E.items > (L.currencies or 0) then
				c:error(
					"Analytics.economy.items",
					`通貨はゴールドと合わせて {tostring(L.currencies)} 種類まで`
				)
			end
			local function need(path: string, items: any)
				for id in items or {} do
					if not tracked[id] then
						c:error("Analytics.economy.items", `{path} の {id} が入っていない`)
					end
				end
			end
			local P = d.Products or {}
			for _, p in P.products or {} do
				need(`Products {p.id}`, p.items)
			end
			need("Products.ad", P.ad and P.ad.items)
			need("Products.vipDaily", P.vipDaily)
			need("Engage.communityReward", d.Engage and d.Engage.communityReward)
		end
		local types = {
			IAP = true,
			Shop = true,
			Gameplay = true,
			ContextualPurchase = true,
			TimedReward = true,
			Onboarding = true,
		}
		for cmd, t in E.byCommand or {} do
			if not types[t] then
				c:error(`Analytics.economy.byCommand.{cmd}`, `取引の種類が違う: {t}`)
			end
		end
		for _, key in { "advance", "other", "purchase", "vipDaily", "community", "ad" } do
			if not types[E[key]] then
				c:error(`Analytics.economy.{key}`, `取引の種類が違う: {tostring(E[key])}`)
			end
		end
	end
	-- 独自のイベント
	local n = 0
	for ename, e in A.customEvents or {} do
		n += 1
		name(`Analytics.customEvents.{ename}`, ename)
		if c:array(`Analytics.customEvents.{ename}.fields`, e.fields) and #e.fields > L.customFields then
			c:error(`Analytics.customEvents.{ename}.fields`, `項目は {L.customFields} つまで`)
		end
	end
	if n > L.customEvents then
		c:error("Analytics.customEvents", `独自のイベントは {L.customEvents} 個まで（今 {n}）`)
	end
	-- 端末から知らせるイベントの値の候補は、端末から作るイベントの項目だけ
	for ename, vals in A.clientValues or {} do
		local e = (A.customEvents or {})[ename]
		if e == nil or e.from ~= "client" then
			c:error(
				`Analytics.clientValues.{ename}`,
				'端末から作る独自のイベント（from = "client"）にだけ置ける'
			)
		end
		for f in vals do
			if e and not table.find(e.fields or {}, f) then
				c:error(`Analytics.clientValues.{ename}.{f}`, "イベントの項目にない")
			end
		end
	end
	-- RiskyDispatch にする目安の段
	local grades = { safe = true, fair = true, hard = true, hopeless = true }
	for g, v in A.riskyForecasts or {} do
		if not grades[g] then
			c:error(
				`Analytics.riskyForecasts.{tostring(g)}`,
				"目安の段（safe・fair・hard・hopeless）でない"
			)
		end
		name(`Analytics.riskyForecasts.{tostring(g)}`, v)
	end
	-- 送る量
	local S = A.send or {}
	for _, key in { "perMinuteBase", "perMinutePerPlayer", "clientPerMinute", "economyFlushSeconds" } do
		if type(S[key]) ~= "number" or S[key] < 0 then
			c:error(`Analytics.send.{key}`, "0 以上の数が必要")
		end
	end
	-- A/B テストで上書きできる値（D-389。src/core/Overrides）
	if c:array("Analytics.overrides", A.overrides) then
		local configs = {}
		for i, e in A.overrides do
			local p = `Analytics.overrides[{i}]`
			if type(e.config) ~= "string" or not string.match(e.config, "^[%w_]+$") or #e.config > 256 then
				c:error(`{p}.config`, "英数字と _ の文字（256字まで）が必要")
			elseif configs[e.config] then
				c:error(`{p}.config`, `重複: {e.config}`)
			end
			configs[e.config or ""] = true
			c:number(`{p}.min`, e.min)
			c:number(`{p}.max`, e.max)
			if type(e.min) == "number" and type(e.max) == "number" and e.min > e.max then
				c:error(p, "min が max より大きい")
			end
			-- 場所の今の値が数で、範囲の中にある
			local cur: any = d
			if type(e.path) ~= "string" then
				c:error(`{p}.path`, "src/data の中の場所（「.」区切り）が必要")
			else
				for part in string.gmatch(e.path, "[^%.]+") do
					cur = if type(cur) == "table" then cur[tonumber(part) or part] else nil
				end
				if type(cur) ~= "number" then
					c:error(`{p}.path`, `数の値がない: {e.path}`)
				elseif type(e.min) == "number" and type(e.max) == "number" and (cur < e.min or cur > e.max) then
					c:error(`{p}.path`, `今の値 {cur} が範囲の外`)
				elseif e.integer and cur ~= math.floor(cur) then
					c:error(`{p}.path`, `今の値 {cur} が整数でない`)
				end
			end
		end
	end
end

-- BGM の表（D-392、src/data/Music.luau）
local function validateMusic(c: Checker, d: any)
	local M = d.Music
	if type(M) ~= "table" or type(M.tracks) ~= "table" then
		c:error("Music", "tracks のあるテーブルが必要")
		return
	end
	for id, t in M.tracks do
		if type(t.asset) ~= "string" or not string.match(t.asset, "^rbxassetid://%d+$") then
			c:error(`Music.tracks.{id}.asset`, `rbxassetid://<数字> の形でない（{tostring(t.asset)}）`)
		end
	end
	local function track(p: string, id: any)
		if type(id) ~= "string" or M.tracks[id] == nil then
			c:error(p, `tracks にない曲: {tostring(id)}`)
		end
	end
	if c:array("Music.main", M.main) then
		if #M.main == 0 then
			c:error("Music.main", "1曲以上が必要")
		end
		for i, id in M.main do
			track(`Music.main[{i}]`, id)
		end
	end
	track("Music.guild", M.guild)
	track("Music.raid", M.raid)
	track("Music.merchant", M.merchant)
	track("Music.smith", M.smith)
	track("Music.rareDungeon", M.rareDungeon)
	c:array("Music.guildScreens", M.guildScreens)
	c:number("Music.fadeSeconds", M.fadeSeconds, 0)
	c:number("Music.duckFadeSeconds", M.duckFadeSeconds, 0, 5)
	c:number("Music.volume", M.volume, 0, 10)
end

-- 効果音の表（D-393、src/data/Sounds.luau）。asset のない行はまだ選んでいない音（鳴らさない）
-- Robux で売る品（D-458）
local function validateProducts(c: Checker, d: any)
	local P = d.Products
	if type(P) ~= "table" then
		c:error("Products", "表が必要")
		return
	end
	local itemIds = idSet(d.Items)
	local productIds = c:uniqueIds("Products.products", P.products, "prd_")
	c:uniqueIds("Products.passes", P.passes, "pass_")
	local function items(path: string, t: any)
		if type(t) ~= "table" or next(t) == nil then
			c:error(path, "1つ以上の { [アイテムID] = 数 } が必要")
			return
		end
		for id, n in t do
			c:ref(`{path}.{id}`, id, itemIds)
			c:integer(`{path}.{id}`, n, 1)
		end
	end
	for i, row in P.products or {} do
		local p = `Products.products[{i}]`
		c:integer(p .. ".robloxId", row.robloxId, 0)
		c:integer(p .. ".robloxIdProd", row.robloxIdProd, 0)
		c:integer(p .. ".price", row.price, 1)
		items(p .. ".items", row.items)
		if row.firstTime then
			c:ref(p .. ".regularId", row.regularId, productIds)
		end
	end
	-- 広告のお礼：抽選に使う品（products の random の中身）は Roblox の決まりで置けない
	local ad = P.ad
	if type(ad) ~= "table" then
		c:error("Products.ad", "表が必要")
	else
		if type(ad.id) ~= "string" or string.sub(ad.id, 1, 4) ~= "prd_" or productIds[ad.id] then
			c:error("Products.ad.id", "prd_ で始まる、products にない ID が必要")
		end
		c:integer("Products.ad.robloxId", ad.robloxId, 0)
		c:integer("Products.ad.robloxIdProd", ad.robloxIdProd, 0)
		c:integer("Products.ad.price", ad.price, 1)
		items("Products.ad.items", ad.items)
		for _, row in P.products or {} do
			for id in row.items or {} do
				if row.random and type(ad.items) == "table" and ad.items[id] then
					c:error(`Products.ad.items.{id}`, "抽選に使う品は広告のお礼にできない")
				end
			end
		end
	end
	for i, row in P.passes or {} do
		local p = `Products.passes[{i}]`
		c:integer(p .. ".robloxId", row.robloxId, 0)
		c:integer(p .. ".robloxIdProd", row.robloxIdProd, 0)
		c:integer(p .. ".price", row.price, 1)
		if type(row.effects) ~= "table" then
			c:error(p .. ".effects", "表が必要")
		else
			for k in row.effects do
				if k ~= "speed2x" and k ~= "vipDaily" then
					c:error(`{p}.effects.{k}`, "speed2x か vipDaily")
				end
			end
		end
	end
	c:number("Products.travelMult", P.travelMult, 0.01, 1)
	items("Products.vipDaily", P.vipDaily)
	c:integer("Products.receiptMemory", P.receiptMemory, 1)
end

-- お気に入り・コミュニティを勧める（D-462）
local function validateEngage(c: Checker, d: any)
	local E = d.Engage
	if type(E) ~= "table" then
		c:error("Engage", "表が必要")
		return
	end
	c:integer("Engage.favoriteReturns", E.favoriteReturns, 1)
	c:integer("Engage.favoriteAsks", E.favoriteAsks, 1)
	c:integer("Engage.communityGroupId", E.communityGroupId, 1)
	c:integer("Engage.communityAsks", E.communityAsks, 1)
	local itemIds = idSet(d.Items)
	if type(E.communityReward) ~= "table" or next(E.communityReward) == nil then
		c:error("Engage.communityReward", "1つ以上の { [アイテムID] = 数 } が必要")
	else
		for id, n in E.communityReward do
			c:ref(`Engage.communityReward.{id}`, id, itemIds)
			c:integer(`Engage.communityReward.{id}`, n, 1)
		end
	end
end

local function validateSounds(c: Checker, d: any)
	local S = d.Sounds
	if type(S) ~= "table" or type(S.sounds) ~= "table" then
		c:error("Sounds", "sounds のあるテーブルが必要")
		return
	end
	c:number("Sounds.volume", S.volume, 0, 10)
	for key, r in S.sounds do
		local p = `Sounds.sounds.{key}`
		if type(key) ~= "string" or not string.match(key, "^[a-z][a-z0-9_]*$") then
			c:error(p, "鍵は snake_case")
		end
		if type(r) ~= "table" then
			c:error(p, "テーブルが必要")
			continue
		end
		if r.asset ~= nil and (type(r.asset) ~= "string" or not string.match(r.asset, "^rbxassetid://%d+$")) then
			c:error(`{p}.asset`, `rbxassetid://<数字> の形でない（{tostring(r.asset)}）`)
		end
		if r.by ~= nil then
			c:string(`{p}.by`, r.by)
		end
		c:number(`{p}.volume`, r.volume, 0, 10)
		c:number(`{p}.gap`, r.gap, 0, 5)
		c:number(`{p}.jitter`, r.jitter, 0, 0.5)
		if r.length ~= nil then
			c:number(`{p}.length`, r.length, 0.05, 30)
		end
		if r.speed ~= nil then
			c:number(`{p}.speed`, r.speed, 0.25, 4)
		end
		if r.duckMusic ~= nil and type(r.duckMusic) ~= "boolean" then
			c:error(`{p}.duckMusic`, "true か false")
		end
		if r.minDistance ~= nil or r.maxDistance ~= nil then
			c:number(`{p}.minDistance`, r.minDistance, 0, 1000)
			c:number(`{p}.maxDistance`, r.maxDistance, 0, 1000)
			if
				type(r.minDistance) == "number"
				and type(r.maxDistance) == "number"
				and r.minDistance >= r.maxDistance
			then
				c:error(p, "minDistance は maxDistance より小さく")
			end
		end
		if r.same ~= nil then
			local t = if type(r.same) == "string" then S.sounds[r.same] else nil
			if t == nil then
				c:error(`{p}.same`, `表にない鍵: {tostring(r.same)}`)
			elseif t.same ~= nil then
				c:error(`{p}.same`, "same の先に same は置かない（1段だけ）")
			end
			if r.asset ~= nil then
				c:error(p, "asset と same は片方だけ")
			end
		end
	end
end

-- 毎週の報告の判定の表（MA-3、src/data/AnalyticsReport.luau）。ゲームの動きには使わない。
-- 指標の名前が tools/analytics にあるかはテスト（tests/AnalyticsReport.spec.luau）で確かめる
local function validateAnalyticsReport(c: Checker, d: any)
	local R = d.AnalyticsReport
	if type(R) ~= "table" then
		c:error("AnalyticsReport", "テーブルが必要")
		return
	end
	c:string("AnalyticsReport.onboardingFunnelName", R.onboardingFunnelName)
	c:number("AnalyticsReport.tutorialSecondsExpected", R.tutorialSecondsExpected, 1)
	c:number("AnalyticsReport.bigChange", R.bigChange, 0)
	-- 目標と KPI
	for _, key in
		{
			"peakCcu",
			"revenuePerMonth",
			"daysPerMonth",
			"peakPerAverage",
			"lifetimeWindowDays",
			"minNewUsers",
		}
	do
		c:number(`AnalyticsReport.goal.{key}`, R.goal and R.goal[key], 1)
	end
	if c:array("AnalyticsReport.stages", R.stages) and c:array("AnalyticsReport.kpis", R.kpis) then
		local kpiIds: { [string]: boolean } = {}
		for i, k in R.kpis do
			local p = `AnalyticsReport.kpis[{i}]`
			for _, key in { "id", "label", "layer", "metric", "act" } do
				c:string(`{p}.{key}`, k[key])
			end
			if kpiIds[k.id or ""] then
				c:error(`{p}.id`, `重複: {k.id}`)
			end
			kpiIds[k.id or ""] = true
			if k.gate == nil and k.bench == nil then
				c:error(p, "gate か bench が必要")
			end
			if k.gate and #k.gate ~= #R.stages then
				c:error(`{p}.gate`, `段の数（{#R.stages}）とそろえる`)
			end
			for s = 2, #(k.gate or {}) do
				local worse = if k.lower then k.gate[s] > k.gate[s - 1] else k.gate[s] < k.gate[s - 1]
				if worse then
					c:error(`{p}.gate[{s}]`, "前の段より甘い")
				end
			end
		end
	end
	if not c:array("AnalyticsReport.rules", R.rules) then
		return
	end
	local seen = {}
	for i, r in R.rules do
		local p = `AnalyticsReport.rules[{i}]`
		if type(r.id) ~= "string" or not string.match(r.id, "^P%d+$") then
			c:error(`{p}.id`, "P と番号（P1 など）が必要")
		elseif seen[r.id] then
			c:error(`{p}.id`, `重複: {r.id}`)
		end
		seen[r.id or ""] = true
		if r.kind == "auto" then
			c:string(`{p}.metric`, r.metric)
			if r.op ~= ">" and r.op ~= ">=" and r.op ~= "<" and r.op ~= "<=" then
				c:error(`{p}.op`, "「>」「>=」「<」「<=」のどれか")
			end
			c:number(`{p}.value`, r.value)
		elseif r.kind == "observe" then
			c:string(`{p}.why`, r.why)
		else
			c:error(`{p}.kind`, "auto か observe")
		end
		c:array(`{p}.look`, r.look)
		for _, key in { "think", "try", "next", "check" } do
			c:string(`{p}.{key}`, r[key])
		end
	end
end

function MasterData.validate(data: any): { Issue }
	local c = newChecker()
	if type(data) ~= "table" then
		c:error("(root)", "テーブルが必要")
		return c.issues
	end
	validateConstants(c, data.Constants, if type(data.Rarities) == "table" then #data.Rarities else 0)
	validateContent(c, data)
	validateLootAndStarter(c, data)
	validateTutorial(c, data)
	validateHiringData(c, data)
	validateExpansions(c, data)
	validateMerchantSupplies(c, data)
	validateSmith(c, data)
	validateDailyTraits(c, data)
	validateSpecialChests(c, data)
	validateSignatures(c, data)
	validateGreatDungeons(c, data)
	validateChestFxScripts(c, data)
	validateChestFxWorlds(c, data)
	validateRewardSources(c, data)
	validateMapEvents(c, data)
	validateEnglishNames(c, data)
	validateBalanceTargets(c, data)
	validateExperienceScores(c, data)
	validateAnalytics(c, data)
	validateAnalyticsReport(c, data)
	validateMusic(c, data)
	validateSounds(c, data)
	validateProducts(c, data)
	validateEngage(c, data)
	return c.issues
end

function MasterData.formatIssues(issues: { Issue }): string
	local lines = {}
	for _, i in issues do
		table.insert(lines, `[{i.level}] {i.path}: {i.message}`)
	end
	return table.concat(lines, "\n")
end

-- 検証して、error があれば失敗させる（起動しない）
-- ランク（tier 1〜3）ごとのエンチャントの ID の並び（データの順）
local function modifiersByTier(rows: { any }): { [number]: { string } }
	local out: { [number]: { string } } = { {}, {}, {} }
	for _, m in rows do
		table.insert(out[m.tier], m.id)
	end
	return out
end

-- フロアのイベントの抽選表（D-014・D-415）：段が chestEventWeightByTier にあれば宝箱の重みを替え、差を「なし」で埋める。
-- 並びにない段は eventWeights をそのまま使う
local function eventTableFor(K: any, tier: number?): any
	local byTier = K.chestEventWeightByTier
	local w = if byTier ~= nil and tier ~= nil then byTier[tier] else nil
	if w == nil then
		return K.eventWeights
	end
	local base = 0
	for _, e in K.eventWeights do
		if e.id == "chest" then
			base = e.weight
		end
	end
	local t = {}
	for _, e in K.eventWeights do
		local nw = e.weight
		if e.id == "chest" then
			nw = w
		elseif e.id == "none" then
			nw = e.weight + base - w
		end
		table.insert(t, { id = e.id, weight = nw })
	end
	return t
end

-- 動いているエクスペリエンス（宇宙の番号 gameId。Roblox では game.GameId）に合わせたデータを返す（2026-12-21 本番を分けた）。
-- 本番（Products.universes.prod）なら、商品・ゲームパスの robloxId を robloxIdProd に、演出のバッジの badgeId を badgeIdProd に差し替えた写しを返す。
-- それ以外（開発版・Studio で未公開・Lune）は data をそのまま返す。load の前に呼ぶ
function MasterData.forUniverse(data: any, gameId: number): any
	local P = data.Products
	if P == nil or P.universes == nil or gameId ~= P.universes.prod then
		return data
	end
	local function swap(rows: { any }?): { any }
		local out = {}
		for i, row in rows or {} do
			local r = table.clone(row)
			r.robloxId = row.robloxIdProd or 0
			out[i] = r
		end
		return out
	end
	local products = table.clone(P)
	products.products = swap(P.products)
	products.passes = swap(P.passes)
	products.ad = swap({ P.ad })[1]
	local out = table.clone(data)
	out.Products = products
	-- 宝箱の演出のバッジも、体験ごとに別の番号
	local W = data.ChestFxWorlds
	if W then
		local worlds = table.clone(W)
		worlds.worlds = {}
		for i, w in W.worlds do
			local r = table.clone(w)
			r.badgeId = w.badgeIdProd or 0
			worlds.worlds[i] = r
		end
		worlds.allBadge = table.clone(W.allBadge)
		worlds.allBadge.badgeId = W.allBadge.badgeIdProd or 0
		out.ChestFxWorlds = worlds
	end
	return out
end

function MasterData.load(data: any): any
	local issues = MasterData.validate(data)
	local errors = {}
	for _, i in issues do
		if i.level == "error" then
			table.insert(errors, i)
		end
	end
	if #errors > 0 then
		error("マスターデータの検証に失敗しました:\n" .. MasterData.formatIssues(errors), 2)
	end
	-- 宝箱のレアリティの抽選表（D-085）：0の行を除いた { rank, weight } の配列
	-- 見捨てられた洞窟（D-373）：ID の表（dungeons）には入れ、一覧（dungeonList）には入れない
	local cave = data.Tutorial.dungeon
	local dungeonsById = byId(data.Dungeons)
	dungeonsById[cave.id] = cave
	local withCave = table.clone(data.Dungeons)
	table.insert(withCave, cave)
	-- 大型ダンジョン（D-441）も ID の表に入れ、一覧（dungeonList）には入れない
	for _, gd in data.GreatDungeons or {} do
		dungeonsById[gd.id] = gd
		table.insert(withCave, gd)
	end
	local relicsByDungeon = {}
	for _, r in data.Relics or {} do
		relicsByDungeon[r.dungeonId] = r
	end
	for _, dg in withCave do
		local t = {}
		for rank, w in dg.chestRarityWeights do
			if w > 0 then
				table.insert(t, { rank = rank, weight = w })
			end
		end
		dg.chestRarityTable = t
		dg.eventTable = eventTableFor(data.Constants, dg.tier)
	end
	-- 特別な宝箱（D-166）：pileKey → 行。表を持つ行には 0 を除いた { rank, weight } を付ける
	local specialChests = {}
	for _, row in data.SpecialChests do
		if row.rarityWeights then
			local t = {}
			for rank, w in row.rarityWeights do
				if w > 0 then
					table.insert(t, { rank = rank, weight = w })
				end
			end
			row.rarityTable = t
		end
		specialChests[row.pileKey] = row
	end
	-- ログインボーナス7日目のユニーク（D-155）：loginOrder の順
	local loginUniques = {}
	for _, u in data.Uniques do
		if u.acquire == "login" then
			table.insert(loginUniques, u)
		end
	end
	table.sort(loginUniques, function(a, b)
		return a.loginOrder < b.loginOrder
	end)
	-- 一般の抽選に出るギフト（D-165）と、今週の訪問者・特別な訪問者の候補（acquire = "visitor"。データの並び順：D-158）
	local generalGifts = {}
	for _, g in data.Gifts do
		if g.exclusive ~= true then
			table.insert(generalGifts, g)
		end
	end
	local visitorUniques = {}
	for _, u in data.Uniques do
		if u.acquire == "visitor" then
			table.insert(visitorUniques, u)
		end
	end
	-- 特産品をダンジョンで引けるようにする（D-411）
	local signaturesByDungeon: { [string]: { any } } = {}
	for _, s in data.Signatures do
		signaturesByDungeon[s.dungeonId] = signaturesByDungeon[s.dungeonId] or {}
		table.insert(signaturesByDungeon[s.dungeonId], s)
	end
	-- 装備の見た目を基本アイテム×段で引けるようにする（D-254）
	local lookIndex: { [string]: { [number]: { normal: { [number]: any }, named: { [number]: any } } } } = {}
	for _, l in data.EquipmentLooks do
		lookIndex[l.baseId] = lookIndex[l.baseId] or {}
		local slot = lookIndex[l.baseId][l.band] or { normal = {}, named = {} }
		slot[if l.named then "named" else "normal"][l.variant or 1] = l -- 種類ごと（D-426）
		lookIndex[l.baseId][l.band] = slot
	end
	-- core が使う形にまとめる（読み取り専用）
	return table.freeze({
		rarityCount = #data.Rarities,
		raw = data,
		K = data.Constants,
		rarities = data.Rarities,
		jobs = byId(data.Jobs),
		gifts = byId(data.Gifts),
		giftList = generalGifts, -- 一般の抽選（雇用の初期ギフト・転生で増えるギフト）に出るギフト。専用ギフトは除く（D-165）
		modifiers = byId(data.Modifiers),
		modifiersByTier = modifiersByTier(data.Modifiers), -- ランク（tier）ごとのエンチャントの ID（データの順。D-313）
		equipmentBases = byId(data.EquipmentBases),
		equipmentLooks = lookIndex, -- [baseId][band] = { normal = { [種類] = 見た目 }, named = { [種類] = 見た目 } }（D-254・D-426）
		images = data.Images, -- 画像のアセットID（15章 §4）
		items = byId(data.Items),
		monsters = byId(data.Monsters),
		dungeons = dungeonsById, -- ID で引く表。見捨てられた洞窟を含む（D-373）。頭から順に読まない（一覧は dungeonList）
		dungeonList = data.Dungeons, -- 深さの順の一覧。洞窟は入れない（D-373）
		tutorial = data.Tutorial, -- チュートリアル（D-372〜D-380）
		appearances = byId(data.Appearances),
		uniques = byId(data.Uniques),
		signatures = byId(data.Signatures), -- 特産品（D-411）
		greatDungeonList = data.GreatDungeons or {}, -- 大型ダンジョン（D-441）。dungeonList とは別
		relics = byId(data.Relics or {}), -- レリック（D-444）
		relicsByDungeon = relicsByDungeon, -- [大型ダンジョンの ID] = レリック
		signaturesByDungeon = signaturesByDungeon, -- [dungeonId] = 特産品の行の一覧（データの順）
		expansions = byId(data.Expansions),
		products = (function() -- Robux で売る品（D-458）と、広告のお礼の品
			local out = byId(data.Products.products)
			out[data.Products.ad.id] = data.Products.ad
			return out
		end)(),
		passes = byId(data.Products.passes),
		shop = data.Products, -- 商品の表の全体（travelMult・vipDaily・receiptMemory）
		engage = data.Engage, -- お気に入り・コミュニティを勧める（D-462）
		dailyTraits = byId(data.DailyTraits),
		dailyTraitList = data.DailyTraits,
		specialChests = specialChests,
		chestFxScripts = data.ChestFxScripts, -- 開封演出の台本の信頼度の表（D-321）
		chestFxWorlds = data.ChestFxWorlds, -- 別の世界の開封演出の初出しの表
		quests = byId(data.Quests),
		questList = data.Quests,
		loginBonus = data.LoginBonus,
		loginUniques = loginUniques,
		visitorUniques = visitorUniques,
		playtimeRewards = data.PlaytimeRewards,
		mapEventKinds = byId(data.MapEvents.kinds),
		mapEventPlaces = data.MapEvents.places,
		balanceTargets = data.BalanceTargets, -- ツール用（MB）
		experienceScores = data.ExperienceScores, -- ツール用（MX、D-301）
		analytics = data.Analytics, -- 計測の名前と段の表（D-387・D-390）
		analyticsReport = data.AnalyticsReport, -- ツール用（MA-3、D-388・D-390）
		music = data.Music, -- BGM（D-392）
		sounds = data.Sounds, -- 効果音（D-393）
	})
end

-- テスト用に検証の補助を公開する
MasterData._newChecker = newChecker

return MasterData
