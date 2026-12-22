--!strict
-- 成績表の1回分（MB）：自動プレイ（1日の流れ）を1つの型・seed で回し、指標を JSON で書く
-- tools/balance（init.luau）が別のプロセスとして並べて起動する。直接使うときは：
--   lune run tools/balance/worker -- --profile core --seed 1 --days 45 --metrics daysToMaxGrowth,shareGold --out out/balance/x.json
--   --metrics all なら計算できる指標を全部出す（目標の表が変わっても回し直さなくてよい）
--   [--friends N] [--record 出力.json] [--great yes] [--set パス=値 ...]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Data = require("../../src/data")
local MasterData = require("../../src/core/MasterData")
local Days = require("../autoplay/Days")
local Experience = require("./Experience")
local Progress = require("./Progress")
local Settings = require("./Settings")
local Policy = require("../autoplay/Policy")
local Schedule = require("../autoplay/Schedule")
local Metrics = require("./Metrics")
local Overrides = require("./Overrides")
local Record = require("./Record")
local Flow = require("../autoplay/Flow")

local opts: any = { profile = "core", seed = 1, days = 30, policy = "greedy", metrics = {}, sets = {} }
do
	local a = process.args
	local i = 1
	while i <= #a do
		local k, v = a[i], a[i + 1]
		if k == "--" then
			i += 1
			continue
		elseif k == "--profile" then
			opts.profile = v
		elseif k == "--seed" then
			opts.seed = tonumber(v)
		elseif k == "--days" then
			opts.days = tonumber(v)
		elseif k == "--friends" then
			opts.friends = tonumber(v)
		elseif k == "--metrics" then
			opts.metrics = string.split(v, ",")
		elseif k == "--set" then
			table.insert(opts.sets, Overrides.parse(v))
		elseif k == "--out" then
			opts.out = v
		elseif k == "--record" then
			opts.record = v -- 節目・日ごとの供給と消費も書く（tools/balance/lab.py）
		elseif k == "--great" then
			opts.great = v == "yes" -- 大型ダンジョンと転職もする
		elseif k == "--timeline-out" then
			opts.timelineOut = v
		else
			error(`未知の引数: {k}`)
		end
		i += 2
	end
end
assert(opts.out, "--out が必要")

Overrides.apply(Data, opts.sets)
local master = MasterData.load(Data)
Policy.use(Schedule.profilePolicy[opts.profile] or opts.policy)
Policy.configure(Schedule.behavior)
Policy.configure({ great = opts.great == true })
if opts.metrics[1] == "all" then
	opts.metrics = {}
	for name in Metrics.autoplay do
		table.insert(opts.metrics, name)
	end
	table.sort(opts.metrics)
end

local started = os.clock()
-- 体験の指標（MX）と進み方の指標（MR-1）：出来事を記録する。
-- 最大の育成の後も止めずに回し（D-405 ②）、体験の指標は今までどおり最大の育成までで測る
-- （届いた時刻にログアウトしたことにして、その後の出来事は体験の記録に入れない）
local exp = Experience.new()
local expTrace = Experience.collector(exp)
local prog = Progress.new()
local progTrace = Progress.collector(prog)
local expDone = false
local rec = Record.new(master)
local recTrace = Record.trace(rec)
if opts.record then
	local flow = Flow.new(master)
	opts.flow = flow
	opts.onDayEnd = function(state: any, day: number, _t: number)
		Record.day(rec, state, day, Flow.takeDay(flow), Flow.snapshot(flow, state))
	end
end
opts.trace = function(ev: any, online: boolean)
	progTrace(ev, online)
	recTrace(ev, online)
	if expDone then
		return
	end
	if ev.type == "MaxGrowth" then
		expDone = true
		expTrace({ type = "Logout", at = ev.at }, true)
		return
	end
	expTrace(ev, online)
end
opts.continueAfterMaxGrowth = true
local r = Days.run(opts, master)
local endAt = r.reachedAt or (r.firstLogin + r.finishedDays * 86400)
r.experience = Experience.finish(exp, endAt, r.onlinePerDay)
r.progress = Progress.finish(prog, r, master, Settings)
local metrics = Metrics.computeAutoplay(r, opts.metrics)
if opts.timelineOut then
	fs.writeFile(opts.timelineOut, serde.encode("json", Experience.timeline(exp), true))
end
if opts.record then
	fs.writeFile(opts.record, serde.encode("json", Record.finish(rec), false))
end
fs.writeFile(
	opts.out,
	serde.encode("json", {
		profile = opts.profile,
		seed = opts.seed,
		friends = r.friends,
		days = opts.days,
		elapsed = os.clock() - started,
		metrics = metrics,
	}, true)
)
