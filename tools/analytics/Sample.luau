--!strict
-- 見本の答え（MA-3）。Analytics Query API の答えと同じ形（資料の例）で、報告の形を確かめるために作る。
-- 数は手で置いた見本で、本物の数字ではない（報告の先頭に「見本」と出す）。テストもこれを使う。

local Sample = {}

-- day：見本の何日目か（1から）
local function point(v: number, day: number?): any
	return { time = string.format("2027-01-%02dT00:00:00Z", day or 1), value = v }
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
	for day, v in values do
		table.insert(pts, point(v, day))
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
	local onbName = R.onboardingFunnelName
	local onbUsers = o.onboarding or { 1000, 800, 750, 740, 720, 700, 670, 650, 610, 470 }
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
	for i, n in o.purchaseFunnel or { 500, 90, 24 } do
		table.insert(funnel, series({ FunnelName = "Purchase", FunnelStep = tostring(i) }, { n }))
	end
	local secs = o.seconds or { ["120-300"] = 300, ["300-600"] = 360, ["600-900"] = 100 }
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
		series({
			CustomEventName = "StoreClosed",
			CustomField1 = "rebirth_keep",
			CustomField2 = "prd_locket_first",
			CustomField3 = "bought",
		}, { 16 }),
		series({
			CustomEventName = "StoreClosed",
			CustomField1 = "shop",
			CustomField2 = "pass_vip",
			CustomField3 = "bought",
		}, { 8 }),
		series({
			CustomEventName = "StoreClosed",
			CustomField1 = "shop",
			CustomField2 = "pass_vip",
			CustomField3 = "cancelled",
		}, { 40 }),
	}
	local customUsers = {
		series({ CustomEventName = "TutorialSkipped", CustomField1 = "2", CustomField2 = "" }, { o.skipped or 150 }),
		series({ CustomEventName = "PlaytimeClaimed", CustomField1 = "5", CustomField2 = "" }, { 200 }),
		series({ CustomEventName = "PlaytimeClaimed", CustomField1 = "15", CustomField2 = "" }, { 90 }),
		series({ CustomEventName = "LevelCapReached", CustomField1 = "3-7", CustomField2 = "0" }, { 30 }),
		series({ CustomEventName = "StoreViewed", CustomField1 = "shop", CustomField2 = "page" }, { 420 }),
		series({ CustomEventName = "StoreViewed", CustomField1 = "rebirth_keep", CustomField2 = "window" }, { 80 }),
		series({ CustomEventName = "StorePrompted", CustomField1 = "shop", CustomField2 = "pass_vip" }, { 48 }),
		series(
			{ CustomEventName = "StorePrompted", CustomField1 = "rebirth_keep", CustomField2 = "prd_locket_first" },
			{ 42 }
		),
		series({
			CustomEventName = "Purchased",
			CustomField1 = "prd_locket_first",
			CustomField2 = "1-2",
			CustomField3 = "0-1",
		}, { 16 }),
		series(
			{ CustomEventName = "Purchased", CustomField1 = "pass_vip", CustomField2 = "2-3", CustomField3 = "1-2" },
			{ 8 }
		),
		series({ CustomEventName = "InvitePrompted" }, { 60 }),
	}
	for band, n in secs do
		table.insert(
			customUsers,
			series({ CustomEventName = "TutorialEnded", CustomField1 = band, CustomField2 = "done" }, { n })
		)
	end
	local nodes = {}
	for node, n in
		o.firstDay or { TutorialDone = 600, TutorialSkipped = 150, OwnDispatch = 560, Cleared = 380, Retreated = 180 }
	do
		table.insert(nodes, series({ JourneyName = "FirstDay", FromNode = node }, { n }))
	end
	-- 問い合わせと同じ「まとまり:次元=値」に分ける（Queries と同じ形）
	local out: { [string]: any } = {}
	local function split(group: string, dim: string, list: { any })
		for _, s in list do
			local kept, value = {}, ""
			for _, b in s.breakdowns do
				if b.dimension == dim then
					value = b.value
				else
					table.insert(kept, b)
				end
			end
			local id = `{group}:{dim}={value}`
			out[id] = out[id] or answer({})
			table.insert(out[id].response.values, { breakdowns = kept, dataPoints = s.dataPoints })
		end
	end
	for i, n in o.entry or { 1000, 900 } do
		table.insert(funnel, series({ FunnelName = "Entry", FunnelStep = tostring(i) }, { n }))
	end
	split("funnelUsers", "FunnelName", funnel)
	-- 最後までやった人と Skip した人
	local function byHow(group: string, counts: { [string]: { number } })
		local list = {}
		for how, ns in counts do
			for i, n in ns do
				table.insert(list, series({ CustomField1 = how, FunnelStep = tostring(i) }, { n }))
			end
		end
		split(group, "CustomField1", list)
	end
	byHow("afterTutorial", o.after or { done = { 610, 470, 440, 420, 380 }, skip = { 150, 90, 70, 50, 30 } })
	byHow("stay", o.stay or { done = { 610, 500, 300 }, skip = { 150, 45, 20 } })
	split("customUsers", "CustomEventName", customUsers)
	split("customCount", "CustomEventName", custom)
	split("itemFlow", "CurrencyType", {
		series({ CurrencyType = "itm_potion_appearance_keep", FlowType = "Source", TransactionType = "IAP" }, { 48 }),
		series(
			{ CurrencyType = "itm_potion_appearance_keep", FlowType = "Source", TransactionType = "Gameplay" },
			{ 200 }
		),
		series(
			{ CurrencyType = "itm_potion_appearance_keep", FlowType = "Sink", TransactionType = "Gameplay" },
			{ 150 }
		),
	})
	-- ほかのゲームとの比べ（Benchmarks API の形）
	for metric, v in
		o.bench or {
			ForwardD1Retention = { ["50"] = 0.12, ["90"] = 0.24 },
			RFYPlayThroughRate = { ["50"] = 0.04, ["90"] = 0.09 },
			RFYDuration0To60 = { ["10"] = 0.1, ["50"] = 0.25 },
		}
	do
		local values = {}
		for p, x in v do
			table.insert(values, {
				breakdownValue = { { dimension = "Percentile", value = p } },
				dataPoints = { point(x) },
			})
		end
		out[`bench:Metric={metric}`] = { result = { values = values }, availableTypes = {} }
	end
	for id, a in
		{
			dau = answer({ series({}, dau) }),
			dauByNew = answer({
				series({ IsNewUser = "New" }, { 140, 150, 150, 160, 150, 140, 110 }),
				series({ IsNewUser = "Returning" }, { 160, 170, 160, 170, 190, 210, 250 }),
			}),
			newByDay = answer({ series({}, o.newByDay or { 140, 150, 150, 160, 150, 140, 110 }) }),
			d1 = answer({ series({}, { o.d1 or 0.28, 0.27, 0.3 }) }),
			d7 = answer({ series({}, { o.d7 or 0.08 }) }),
			sessionMinutes = answer({ series({}, { 14.5 }) }),
			playtimePerDau = answer({ series({}, { 26 }) }),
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
			d30 = answer({ series({}, { o.d30 or 0.02 }) }),
			peakCcu = answer({ series({}, { 9, 10, 9, 10, 11, 12, 12 }) }),
			plays = answer({
				series({ AcquisitionSource = "HomeRecommendation" }, { 700 }),
				series({ AcquisitionSource = "Search" }, { 120 }),
			}),
			RFYPlayThroughRate = answer({ series({}, { o.playThrough or 0.05 }) }),
			RFYDuration0To60 = answer({ series({}, { o.bounce or 0.2 }) }),
			RFYD2To7PlayDays = answer({ series({}, { 1.4 }) }),
			RFYD2To7CoplayDays = answer({ series({}, { 0.1 }) }),
			firstSessions = answer({
				series({ SessionTimeBucket = "0-1" }, { 150 }),
				series({ SessionTimeBucket = "1-5" }, { o.firstSessionShort or 150 }),
				series({ SessionTimeBucket = "5-10" }, { 200 }),
				series({ SessionTimeBucket = "10+" }, { 500 }),
			}),
			newEntries = answer({
				series({ CustomField1 = "0-5", CustomField2 = "compass", CustomField3 = "compass" }, { 50 }),
				series({ CustomField1 = "10-20", CustomField2 = "book", CustomField3 = "book" }, { 100 }),
				series({ CustomField1 = "20-30", CustomField2 = "map", CustomField3 = "book" }, { 50 }),
				series({ CustomField1 = "60+", CustomField2 = "map", CustomField3 = "book" }, { 800 }),
			}),
			newSessions = answer({
				series({ CustomField1 = "1-5" }, { 500 }),
				series({ CustomField1 = "10-30" }, { 400 }),
				series({ CustomField1 = "30-60" }, { 100 }),
			}),
			revenue = answer({ series({}, { 90, 100, 80, 110, 120, 100, 100 }) }),
			payerCvr = answer({ series({}, { o.payerCvr or 0.007 }) }),
			arppu = answer({ series({}, { 43 }) }),
			arpdau = answer({ series({}, { o.arpdau or 0.3 }) }),
			itemRevenue = answer({
				series({ ProductKey = "pass_vip" }, { 500 }),
				series({ ProductKey = "prd_locket_first" }, { 100 }),
			}),
			crashRate = answer({
				series({ Platform = "Phone" }, { o.crash or 0.008 }),
				series({ Platform = "Computer" }, { 0.002 }),
			}),
			fps = answer({ series({ Platform = "Phone" }, { 42 }), series({ Platform = "Computer" }, { 59 }) }),
			-- 取れなかった問い合わせの見本（報告の §8 に出る）
			broken = { done = true, error = { code = 2001, message = "sample error" } },
		}
	do
		out[id] = a
	end
	return out
end

return Sample
