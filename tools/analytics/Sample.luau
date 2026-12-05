--!strict
-- 見本の答え（MA-3）。Analytics Query API の答えと同じ形（資料の例）で、報告の形を確かめるために作る。
-- 数は手で置いた見本で、本物の数字ではない（報告の先頭に「見本」と出す）。テストもこれを使う。

local Sample = {}

local function point(v: number): any
	return { time = "2027-01-01T00:00:00Z", value = v }
end

local function series(dims: { [string]: string }, values: { number }): any
	local b = {}
	local keys = {}
	for k in dims do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		table.insert(b, { dimension = k, value = dims[k] })
	end
	local pts = {}
	for _, v in values do
		table.insert(pts, point(v))
	end
	return { breakdowns = b, dataPoints = pts }
end

local function answer(list: { any }): any
	return { path = "sample", done = true, response = { values = list } }
end

-- opts で一部の数を変えられる（テストで判定の境目を作る）
function Sample.answers(master: any, opts: { [string]: any }?): { [string]: any }
	local o = opts or {}
	local R = master.analyticsReport
	local A = master.analytics
	local onbName = R.onboardingFunnelName
	local onbUsers = o.onboarding or { 1000, 950, 900, 880, 860, 840, 800, 780, 760, 560 }
	local funnel = {}
	for i, n in onbUsers do
		table.insert(funnel, series({ FunnelName = onbName, FunnelStep = tostring(i) }, { n }))
	end
	local hire = o.hire or { 400, 330, 300 }
	for i, n in hire do
		table.insert(funnel, series({ FunnelName = "Hire", FunnelStep = tostring(i) }, { n }))
	end
	for i, n in { 50, 45, 40 } do
		table.insert(funnel, series({ FunnelName = "Rebirth", FunnelStep = tostring(i) }, { n }))
	end
	local doneStep = 0
	for i, s in A.onboarding do
		if s.name == "TutorialDone" then
			doneStep = i
		end
	end
	local secs = o.seconds or { ["120-300"] = 300, ["300-600"] = 360, ["600-900"] = 100 }
	local secSeries = {}
	for band, n in secs do
		table.insert(secSeries, series({ FunnelStep = tostring(doneStep), CustomField1 = band }, { n }))
	end
	local dau = o.dau or { 300, 320, 310, 330, 340, 350, 360 }
	local custom = {
		series({ CustomEventName = "QuestCompleted", CustomField1 = "daily", CustomField2 = "dispatch" }, {
			o.dailyQuests or 2400,
		}),
		series({ CustomEventName = "Retreated", CustomField1 = "dng_graveyard", CustomField2 = "1-4" }, { 120 }),
		series({ CustomEventName = "Retreated", CustomField1 = "dng_tower", CustomField2 = "4-7" }, { 80 }),
		series({ CustomEventName = "Blocked", CustomField1 = "gold", CustomField2 = "unlock" }, { 150 }),
		series({ CustomEventName = "Blocked", CustomField1 = "busy", CustomField2 = "dispatch" }, { 90 }),
		series({ CustomEventName = "WarehouseFull", CustomField1 = "chests", CustomField2 = "" }, { 40 }),
	}
	local customUsers = {
		series({ CustomEventName = "TutorialSkipped", CustomField1 = "2", CustomField2 = "" }, { o.skipped or 150 }),
		series({ CustomEventName = "PlaytimeClaimed", CustomField1 = "5", CustomField2 = "" }, { 200 }),
		series({ CustomEventName = "PlaytimeClaimed", CustomField1 = "15", CustomField2 = "" }, { 90 }),
		series({ CustomEventName = "LevelCapReached", CustomField1 = "3-7", CustomField2 = "0" }, { 30 }),
	}
	local nodes = {}
	for node, n in
		o.firstDay or { TutorialDone = 600, TutorialSkipped = 150, OwnDispatch = 560, Cleared = 380, Retreated = 180 }
	do
		table.insert(nodes, series({ JourneyName = "FirstDay", ToNode = node }, { n }))
	end
	return {
		dau = answer({ series({}, dau) }),
		dauByNew = answer({ series({ IsNewUser = "true" }, { 140, 150, 150, 160, 150, 140, 110 }) }),
		d1 = answer({ series({}, { o.d1 or 0.28, 0.27, 0.3 }) }),
		d7 = answer({ series({}, { o.d7 or 0.08 }) }),
		sessionMinutes = answer({ series({}, { 14.5 }) }),
		playtimePerDau = answer({ series({}, { 26 }) }),
		funnelUsers = answer(funnel),
		onboardingSeconds = answer(secSeries),
		customUsers = answer(customUsers),
		customCount = answer(custom),
		journeyNodes = answer(nodes),
		dungeonResults = answer(o.dungeonResults or {
			series({ CustomField1 = "dng_graveyard", CustomField2 = "clear" }, { 900 }),
			series({ CustomField1 = "dng_graveyard", CustomField2 = "retreat" }, { 120 }),
			series({ CustomField1 = "dng_tower", CustomField2 = "clear" }, { 160 }),
			series({ CustomField1 = "dng_tower", CustomField2 = "retreat" }, { 80 }),
		}),
		economy = answer({
			series({ FlowType = "Source", TransactionType = "Gameplay" }, { 900000 }),
			series({ FlowType = "Source", TransactionType = "TimedReward" }, { 100000 }),
			series({ FlowType = "Sink", TransactionType = "Shop" }, { 700000 }),
		}),
		wallet = answer({ series({}, { 4000, 4300, 4700, 5200, 5600, 6000, 6500 }) }),
		-- 取れなかった問い合わせの見本（報告の §8 に出る）
		broken = { done = true, error = { code = 2001, message = "sample error" } },
	}
end

return Sample
