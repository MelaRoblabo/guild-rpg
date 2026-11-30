--!strict
-- 拡張（S-22 Upgrades・S-23 Training の練習場、D-071・D-209・D-231 ①⑤・D-237 ①・D-325・D-326）の見せ方。
--   純粋な関数（Lune でテストする）。
--   行ごとに、買った段／全段、次の段、解放の条件（ダンジョンの初回踏破：D-325。ギルドLvは廃止）とお金が足りるか。
--   条件もお金も足りないときは両方を返す（D-237 ①）。買えるものがあれば分かれ道の札に NEW と数（D-326 ①）。
--   押せないときの理由の1行（blockReason：D-264 ②）。

local Words = require("../ui/Words")

export type Row = {
	id: string,
	kind: string,
	bought: number, -- 買った段の数
	total: number, -- 全段の数
	current: number, -- 今の値
	step: any?, -- 次の段（nil＝全部買った）
	needClear: string?, -- 踏破が要るダンジョン
	shortGold: boolean, -- お金が足りない
	canBuy: boolean,
}

local ExpandInfo = {}

-- 行の短い語（D-231 ⑤：アイコンだけでは見分けにくいので語を添える）
ExpandInfo.WORD = {
	partySlots = "Party slots",
	candidateSlots = "Candidates",
	rosterSize = "Roster",
	warehouseSize = "Storage",
	trainingLevel = "Training",
}

-- Upgrades のページに出す種類（トレーニング場は Training のページ：D-326 ③④）
ExpandInfo.UPGRADE_KINDS = { "partySlots", "candidateSlots", "rosterSize", "warehouseSize" }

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
		local needClear = if step
				and step.requiresClear
				and not state.clearedDungeons[step.requiresClear]
			then step.requiresClear
			else nil
		local shortGold = step ~= nil and state.gold < step.gold
		table.insert(out, {
			id = e.id,
			kind = e.kind,
			bought = bought,
			total = #e.steps,
			current = current,
			step = step,
			needClear = needClear,
			shortGold = shortGold,
			canBuy = step ~= nil and needClear == nil and not shortGold,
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
		return string.format(Words.reason.expandNeedClear, dungeonName)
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
