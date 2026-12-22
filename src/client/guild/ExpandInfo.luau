--!strict
-- 拡張（S-22 Upgrades、D-071・D-209・D-231 ①⑤・D-237 ①・D-325・D-326）の見せ方。
--   純粋な関数（Lune でテストする）。
--   行ごとに、買った段／全段、次の段、解放の条件（ダンジョンの初回踏破：D-325。ギルドLvは廃止）とお金が足りるか。
--   条件もお金も足りないときは両方を返す（D-237 ①）。買えるものがあれば分かれ道の札に NEW と数（D-326 ①）。
--   押せないときの理由の1行（blockReason：D-264 ②）。

local Words = require("../ui/Words")
local Fmt = require("../ui/Fmt")

export type Row = {
	id: string,
	kind: string,
	bought: number, -- 買った段の数
	total: number, -- 全段の数
	current: number, -- 今の値
	step: any?, -- 次の段（nil＝全部買った）
	needClear: string?, -- 踏破が要るダンジョン（条件が初回踏破のとき）
	need: any?, -- 満たしていない解放の条件（D-414：Expansions の requires）。満たしていれば nil
	needLeft: number?, -- 累計の条件のあと何回（clears・rebirths）
	shortGold: boolean, -- お金が足りない
	canBuy: boolean,
}

local ExpandInfo = {}

-- 解放の条件（D-414。src/core/Requirement と同じ判定。この部品は core を読めないので写す）：今の値と要る値
local function progress(state: any, req: any): (number, number)
	if req == nil then
		return 0, 0
	elseif req.kind == "cleared" then
		return if state.clearedDungeons[req.dungeonId] then 1 else 0, 1
	end
	local totals = state.totals or {}
	if req.kind == "clears" then
		return totals.clears or 0, req.count
	elseif req.kind == "rebirths" then
		return totals.rebirths or 0, req.count
	end
	return 0, 1
end

-- 行の短い語（D-231 ⑤：アイコンだけでは見分けにくいので語を添える）
ExpandInfo.WORD = {
	partySlots = "Party slots",
	candidateSlots = "Candidates",
	rosterSize = "Hero limit",
	warehouseSize = "Storage",
	trainingLevel = "Training",
}

-- 何が良くなるかの説明（D-499。右の要約に出す）
ExpandInfo.DESC = {
	partySlots = "Send more parties on adventures at the same time.",
	candidateSlots = "Meet more candidates each time you hire.",
	rosterSize = "How many heroes can join your guild, in a party or not.",
	warehouseSize = "Keep more gear in storage.",
	trainingLevel = "Train heroes to a higher level and gain more XP each time.",
}

-- Upgrades のページに出す種類。Guild ボタンの赤い丸・分かれ道の NEW と買える数もこれで数える（D-366・D-488）。
-- トレーニング場も入れる（D-488。Training のページでは気付かれなかった）
ExpandInfo.UPGRADE_KINDS = { "partySlots", "candidateSlots", "rosterSize", "warehouseSize", "trainingLevel" }

-- kinds を渡すとその種類だけ（並びはマスターデータの順）
function ExpandInfo.rows(state: any, master: any, kinds: { string }?): { Row }
	local out: { Row } = {}
	local want: { [string]: boolean }? = nil
	if kinds then
		local w = {}
		for _, k in kinds do
			w[k] = true
		end
		want = w
	end
	for _, e in master.raw.Expansions do
		if want and not want[e.kind] then
			continue
		end
		local current = state.expansions[e.kind]
		local bought = 0
		for _, s in e.steps do
			if s.value <= current then
				bought += 1
			end
		end
		local step = e.steps[bought + 1]
		local have, required = progress(state, step and step.requires)
		local need = if step and have < required then step.requires else nil
		local needClear = if need and need.kind == "cleared" then need.dungeonId else nil
		local shortGold = step ~= nil and state.gold < step.gold
		table.insert(out, {
			id = e.id,
			kind = e.kind,
			bought = bought,
			total = #e.steps,
			current = current,
			step = step,
			needClear = needClear,
			need = need,
			needLeft = if need and need.kind ~= "cleared" then required - have else nil,
			shortGold = shortGold,
			canBuy = step ~= nil and need == nil and not shortGold,
		})
	end
	return out
end

-- 押せない理由（1行・12語まで：D-264 ②）。何をすれば押せるかを言う。
--   条件（踏破）を先に。条件を満たしてお金だけ足りなければ Not enough gold。全部買ったら Fully upgraded。買えるなら nil
function ExpandInfo.blockReason(row: Row, master: any): string?
	if row.step == nil then
		return Words.reason.fullyExpanded
	end
	local d = if row.needClear then master.dungeons[row.needClear] else nil
	local dungeonName = if d then d.nameEn else row.needClear
	if dungeonName then
		return Fmt.format(Words.reason.expandNeedClear, Fmt.src(dungeonName))
	elseif row.need and row.need.kind == "clears" then
		return Fmt.format(Words.reason.expandNeedClears, row.needLeft or 0) -- D-414
	elseif row.need and row.need.kind == "rebirths" then
		return Fmt.format(Words.reason.expandNeedRebirths, row.needLeft or 0) -- D-414
	elseif row.shortGold then
		return Words.reason.notEnoughGold
	end
	return nil
end

function ExpandInfo.anyBuyable(state: any, master: any, kinds: { string }?): boolean
	return ExpandInfo.buyableCount(state, master, kinds) > 0
end

-- 買える拡張の数（分かれ道の Upgrades の札「1 ready」：D-326 ①）
function ExpandInfo.buyableCount(state: any, master: any, kinds: { string }?): number
	local n = 0
	for _, r in ExpandInfo.rows(state, master, kinds) do
		if r.canBuy then
			n += 1
		end
	end
	return n
end

return ExpandInfo
