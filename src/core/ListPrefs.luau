--!strict
-- 一覧の並べ方と倉庫の Bulk Sell の線（D-117・D-119・D-231 ⑮・D-468。05章 SetListPrefs）
--   前回選んだものをサーバーに保存する（設定と一緒に保存：D-117）。保存がなければ初期値
--   （並べ方は StarterSet.listPrefs、Bulk Sell の線の割合は Constants.autoSellDefaultRatio。自動売却の割合とは別に保存：D-468）。
--   ListPrefs.ADV_SORTS / WH_SORTS  並べ替えの種類（冒険者の一覧 S-40・倉庫 S-50）
--   ListPrefs.get   今の並べ方（保存と初期値を合わせたもの）
--   ListPrefs.set   コマンドの値で書き換える（エラーコードか nil）

local ListPrefs = {}

-- 冒険者の一覧（S-40）：Lv・戦力（D-500）・攻撃力・最大HP・雇用順・転生回数
ListPrefs.ADV_SORTS = { "level", "power", "attack", "maxHp", "hired", "rebirths" }
-- 倉庫（S-50）：レアリティ・性能・売却額・新しい順
ListPrefs.WH_SORTS = { "rarity", "power", "sell", "new" }

local KEYS = { "advSort", "advDesc", "whSort", "whDesc", "bulkSellRatio" }

local function has(list: { string }, v: any): boolean
	return table.find(list, v) ~= nil
end

-- Bulk Sell の線の割合として正しいか（0〜autoSellMaxRatio：D-468）
local function validRatio(v: any, master: any): boolean
	return type(v) == "number" and v == v and v >= 0 and v <= master.K.autoSellMaxRatio + 1e-9
end

function ListPrefs.get(state: any, master: any): any
	local d = master.raw.StarterSet.listPrefs
	local s = (state.settings and state.settings.listPrefs) or {}
	return {
		advSort = if has(ListPrefs.ADV_SORTS, s.advSort) then s.advSort else d.advSort,
		advDesc = if type(s.advDesc) == "boolean" then s.advDesc else d.advDesc,
		whSort = if has(ListPrefs.WH_SORTS, s.whSort) then s.whSort else d.whSort,
		whDesc = if type(s.whDesc) == "boolean" then s.whDesc else d.whDesc,
		bulkSellRatio = if validRatio(s.bulkSellRatio, master) then s.bulkSellRatio else master.K.autoSellDefaultRatio,
	}
end

-- 送られた項目だけを変える（省いた項目は今のまま）
function ListPrefs.set(state: any, cmd: any, master: any): string?
	if cmd.advSort ~= nil and not has(ListPrefs.ADV_SORTS, cmd.advSort) then
		return "INVALID_SORT"
	end
	if cmd.whSort ~= nil and not has(ListPrefs.WH_SORTS, cmd.whSort) then
		return "INVALID_SORT"
	end
	if cmd.bulkSellRatio ~= nil and not validRatio(cmd.bulkSellRatio, master) then
		return "INVALID_RATIO"
	end
	local cur = ListPrefs.get(state, master)
	for _, key in KEYS do
		if cmd[key] ~= nil then
			cur[key] = cmd[key]
		end
	end
	cur.bulkSellRatio = math.min(cur.bulkSellRatio, master.K.autoSellMaxRatio)
	state.settings = state.settings or {}
	state.settings.listPrefs = cur
	return nil
end

return ListPrefs
