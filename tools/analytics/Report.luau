--!strict
-- 毎週の報告（Notion に貼る Markdown）を作る（MA-3、D-388。設計 §4 の Check と Plan の欄）
-- 仮説の欄は AI（予定の仕事）が手引きの P 番号で書く。最後に、次の週と比べるための要約（数だけの JSON）を付ける
-- （クラウドの予定の仕事は前の週のファイルを持たないので、Notion の前の報告からこの JSON を読んで比べる）。

local Rules = require("./Rules")

local Report = {}

-- 割合（0〜1）で持つ指標。% で出す
local RATE = {
	d1 = true,
	d7 = true,
	onboardingStepChurnMax = true,
	firstOwnDispatchChurn = true,
	skipRate = true,
	firstRunRetreatRate = true,
	retreatRateMax = true,
	dailyQuestRate = true,
	hireCancelRate = true,
	rebirthCompletion = true,
	walletGrowth = true,
}

-- 主な数字（報告の先頭に、前の週との差と並べる）
Report.MAIN = {
	{ "dau", "1日の人数（平均）" },
	{ "newUsers", "新しい人（延べ）" },
	{ "d1", "D1 継続" },
	{ "d7", "D7 継続" },
	{ "sessionMinutes", "1回の遊んだ分" },
	{ "playtimePerDau", "1人1日の遊んだ分" },
	{ "skipRate", "Skip 率" },
	{ "firstOwnDispatchChurn", "締め→初めて自分で送り出す の離脱" },
	{ "firstRunRetreatRate", "最初の自分の冒険の撤退" },
	{ "dailyQuestRate", "デイリーの達成率" },
	{ "hireCancelRate", "雇用をやめた率" },
	{ "economySinkPerSource", "ゴールドの出÷入" },
	{ "walletGrowth", "残高の伸び（週）" },
}

function Report.format(key: string, v: any): string
	if v == nil then
		return "—"
	end
	if type(v) == "number" then
		if RATE[key] then
			return string.format("%.1f%%", v * 100)
		elseif math.abs(v) >= 100 or v == math.floor(v) then
			return string.format("%d", math.floor(v + 0.5))
		end
		return string.format("%.2f", v)
	end
	if type(v) == "table" then
		if #v > 0 then
			local parts = {}
			for _, x in v do
				table.insert(parts, tostring(math.floor(x + 0.5)))
			end
			return table.concat(parts, " / ")
		end
		local keys = {}
		for k in v do
			table.insert(keys, k)
		end
		table.sort(keys, function(a, b)
			if v[a] ~= v[b] then
				return v[a] > v[b]
			end
			return a < b
		end)
		local parts = {}
		for i, k in keys do
			if i > 8 then
				table.insert(parts, "…")
				break
			end
			table.insert(parts, `{k} {math.floor(v[k] + 0.5)}`)
		end
		return if #parts > 0 then table.concat(parts, "、") else "—"
	end
	return tostring(v)
end

-- 前の週との差（割合）。どちらかがないか前が 0 なら nil
function Report.change(now: any, before: any): number?
	if type(now) ~= "number" or type(before) ~= "number" or before == 0 then
		return nil
	end
	return now / before - 1
end

-- 次の週と比べるための要約（数だけ）
function Report.summary(indicators: { [string]: any }): { [string]: number }
	local out = {}
	for k, v in indicators do
		if type(v) == "number" then
			out[k] = math.floor(v * 10000 + 0.5) / 10000
		end
	end
	return out
end

local function cell(s: string): string
	return (string.gsub(s, "|", "／"))
end

local function joined(list: { string }): string
	return table.concat(list, "、")
end

export type Meta = { startTime: string, endTime: string, problems: { string }? }

-- json：Report.summary を JSON にした文字（serde はツールの入口が持つので、ここでは受け取るだけ）
function Report.build(
	indicators: { [string]: any },
	prev: { [string]: any }?,
	master: any,
	meta: Meta,
	json: string
): string
	local R = master.analyticsReport
	local A = master.analytics
	local L = {}
	local function line(s: string?)
		table.insert(L, s or "")
	end

	line(`# 計測の週報 {meta.startTime} 〜 {meta.endTime}`)
	line()
	line(
		"取り込み：tools/analytics（Analytics Query API）。判定：src/data/AnalyticsReport.luau（手引き §3 の P1〜P15）。"
			.. "仮説は §7 に AI が書き、A/B テスト・直すことは人が決める（D-388）。"
	)
	line()

	-- 1. 主な数字
	line("## 1. 主な数字（前の週との差）")
	line()
	line("| 数字 | 今週 | 前の週 | 差 |")
	line("| --- | --- | --- | --- |")
	for _, m in Report.MAIN do
		local key, label = m[1], m[2]
		local now = indicators[key]
		local before = prev and prev[key]
		local ch = Report.change(now, before)
		local mark = if ch and math.abs(ch) >= R.bigChange then " ⚠" else ""
		local chText = if ch then string.format("%+.0f%%%s", ch * 100, mark) else "—"
		line(`| {label} | {Report.format(key, now)} | {Report.format(key, before)} | {chText} |`)
	end
	line()

	-- 2. オンボーディング
	line("## 2. オンボーディング（段ごとの人数と離脱）")
	line()
	local st = indicators.onboardingSteps
	if type(st) == "table" then
		line("| 段 | 名前 | 人数 | 次の段までの離脱 |")
		line("| --- | --- | --- | --- |")
		for i, s in A.onboarding do
			local n = st[i] or 0
			local nx = st[i + 1]
			local churn = if nx and n > 0 then string.format("%.1f%%", (n - nx) / n * 100) else "—"
			line(`| {i} | {s.name} | {math.floor(n + 0.5)} | {churn} |`)
		end
		line()
		local at = Report.format("", indicators.onboardingStepChurnMaxAt)
		local worst = Report.format("onboardingStepChurnMax", indicators.onboardingStepChurnMax)
		local med = Report.format("", indicators.tutorialSecondsMedian)
		line(
			`いちばん大きい離脱（チュートリアルの中）：{at}（{worst}）。締めに届いた人の秒の中央の帯：{med}`
		)
	else
		line("取れなかった。")
	end
	line()

	-- 3. 最初の1日
	line("## 3. 最初の1日（Journeys FirstDay の分かれ道ごとの人数）")
	line()
	local nodes = indicators.firstDayNodes
	if type(nodes) == "table" then
		line("| 段 | 分かれ道と人数 |")
		line("| --- | --- |")
		for i, stage in A.journeys.FirstDay.stages do
			local parts = {}
			for _, n in stage do
				table.insert(parts, `{n} {math.floor((nodes[n] or 0) + 0.5)}`)
			end
			line(`| {i} | {joined(parts)} |`)
		end
	else
		line("取れなかった。")
	end
	line()

	-- 4. ダンジョン・ゴールド
	line("## 4. ダンジョンとゴールド")
	line()
	line(
		`- 撤退率のいちばん高いダンジョン：{Report.format("", indicators.retreatRateMaxAt)}（{Report.format(
			"retreatRateMax",
			indicators.retreatRateMax
		)}）`
	)
	local rates = indicators.retreatRateByDungeon
	if type(rates) == "table" then
		local parts = {}
		local keys = {}
		for d in rates do
			table.insert(keys, d)
		end
		table.sort(keys, function(a, b)
			return rates[a] > rates[b]
		end)
		for _, d in keys do
			local n = (indicators.dungeonRuns or {})[d] or 0
			table.insert(parts, string.format("%s %.0f%%（%d 回）", d, rates[d] * 100, math.floor(n + 0.5)))
		end
		line(`- ダンジョンごとの撤退率：{joined(parts)}`)
	end
	line(`- 撤退（Retreated）の多いダンジョン：{Report.format("", indicators.retreatsByDungeon)}`)
	line(`- 押せない理由（Blocked）の多い所：{Report.format("", indicators.blockedByTarget)}`)
	line(
		`- ゴールドの入りと出（取引の種類ごと）：{Report.format("", indicators.economyByTransaction)}`
	)
	local sinkPer = Report.format("economySinkPerSource", indicators.economySinkPerSource)
	local growth = Report.format("walletGrowth", indicators.walletGrowth)
	line(`- 出÷入：{sinkPer}、残高の伸び：{growth}`)
	line()

	-- 5. 手引きの判定
	local res = Rules.evaluate(indicators, R)
	line("## 5. 手引きに当てはまったもの")
	line()
	if #res.matched == 0 then
		line("なし。")
	else
		line(
			"| # | 見えた数字 | 目安 | 考えること | 最初に試すこと | 次の手 | 確かめる数字 |"
		)
		line("| --- | --- | --- | --- | --- | --- | --- |")
		for _, m in res.matched do
			local r = m.rule
			local seen = `{r.metric} {Report.format(r.metric, m.value)}`
			local guide = `{r.op} {Report.format(r.metric, r.value)}`
			line(`| {r.id} | {seen} | {guide} | {cell(r.think)} | {cell(r.try)} | {cell(r.next)} | {cell(r.check)} |`)
		end
	end
	line()
	if #res.clear > 0 then
		local parts = {}
		for _, m in res.clear do
			table.insert(parts, `{m.rule.id}（{Report.format(m.rule.metric, m.value)}）`)
		end
		line(`当てはまらなかった：{joined(parts)}`)
	end
	if #res.missing > 0 then
		local parts = {}
		for _, m in res.missing do
			table.insert(parts, m.rule.id)
		end
		line(`数字が取れず判定できなかった：{joined(parts)}`)
	end
	line()

	-- 6. 人が見るもの
	line("## 6. 人が見るもの（手引きにしきい値の数がない・分析で取れない）")
	line()
	line("| # | 数字 | わけ | 最初に試すこと |")
	line("| --- | --- | --- | --- |")
	for _, o in res.observe do
		local r = o.rule
		local parts = {}
		for _, key in r.look do
			table.insert(parts, `{key} {Report.format(key, indicators[key])}`)
		end
		line(`| {r.id} | {cell(table.concat(parts, "；"))} | {cell(r.why)} | {cell(r.try)} |`)
	end
	line()

	-- 7. 仮説
	line("## 7. 仮説（3つまで。AI が書き、人が選ぶ）")
	line()
	line(
		"| # | 手引きの番号 | 仮説 | 直す値と直しやすさ | 動くはずの数字 | A/B テストにするか |"
	)
	line("| --- | --- | --- | --- | --- | --- |")
	for i = 1, 3 do
		line(`| {i} |  |  |  |  |  |`)
	end
	line()

	-- 8. 取れなかったもの
	local problems = meta.problems or {}
	if #problems > 0 then
		line("## 8. 取れなかった問い合わせ")
		line()
		for _, p in problems do
			line(`- {p}`)
		end
		line()
	end

	line("## 次の週と比べるための要約")
	line()
	line("```json")
	line(json)
	line("```")
	return table.concat(L, "\n") .. "\n"
end

return Report
