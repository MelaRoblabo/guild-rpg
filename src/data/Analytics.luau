--!strict
-- 計測の名前と段の表（D-387・D-390。設計 docs/reports/Analytics_design.md §3、手引き docs/reports/Analytics_playbook.md §4）
-- 出来事を記録に変えるのは src/core/Analytics、送るのは src/server/Analytics（MA-2）。
-- Roblox の上限（2026-12-05 時点）：ファネル10本・1本100段、独自のイベント名100個・項目3つ・項目の値は全部で8,000まで、
-- Journeys は段10・1段の分かれ道10・名前50字。上限は MasterData が検査する。
-- 項目の値は ID や数をそのまま入れず、bands の帯か決まった候補に丸める（8,000 を超えないように）。

return {
	-- Roblox の上限（検査に使う。Roblox が変えたらここを直す）
	limits = {
		funnels = 10,
		stepsPerFunnel = 100,
		customEvents = 100,
		customFields = 3,
		journeyStages = 10,
		journeyNodesPerStage = 10,
		nameLength = 50,
	},

	-- 帯（下限の秒・分・日。昇順）。値は「下限-次の下限」の文字にする（最後は「下限+」）
	bands = {
		onboardingSeconds = { 0, 30, 60, 120, 300, 600, 900 }, -- オンボーディングの段：入ってからの秒（D-390。600 以上は P2「想定の2倍」を見るため：MA-3）
		sessionMinutes = { 0, 1, 5, 10, 30, 60 }, -- SessionEnded：遊んだ分
		daysSinceStart = { 0, 1, 2, 3, 7, 14, 30 }, -- 始めてからの日
		floors = { 1, 4, 7, 10 }, -- 撤退した階
		runs = { 1, 2, 5, 10, 20 }, -- 持ち帰りにたまった帰還の回数
		volume = { 0, 1, 4, 7, 10 }, -- 設定の音量（0 は切った）
		roster = { 0, 4, 8, 16, 32 }, -- 冒険者の人数
	},

	-- オンボーディングのファネル（LogOnboardingFunnelStepEvent。D-387 ①）。chapter＝この章に入ったら（Tutorial の章 D-372）
	onboarding = {
		{ name = "Arrived", on = "join" }, -- 着任（章0のまま入った）
		{ name = "CaveAppeared", chapter = 1 },
		{ name = "FirstReturn", chapter = 3 },
		{ name = "FirstChestOpened", chapter = 4 },
		{ name = "FirstEquip", chapter = 5 },
		{ name = "FirstHire", chapter = 6 },
		{ name = "SecondDispatch", chapter = 7 },
		{ name = "CaveCleared", chapter = 8 },
		{ name = "TutorialDone", on = "tutorialDone" }, -- 締め（Skip もここへ）
		{ name = "FirstOwnDispatch", on = "firstOwnDispatch" }, -- チュートリアルのあと、初めて自分で送り出した
	},

	-- 流れのファネル（LogFunnelStepEvent。回ごとの ID。D-387 ②）
	funnels = {
		Hire = { "Started", "Picked", "Hired" },
		Rebirth = { "Started", "AppearanceChosen", "Reborn" },
		Merchant = { "Visited", "Bought" },
		ChestOpen = { "Opened", "Equipped" },
	},

	-- Journeys（LogJourneyEvent。D-387 ③）。段の順に、どれかの分かれ道に届いたら次の段。
	-- once＝1人1回（セーブの analytics.journeys に記録して二度送らない）。session＝遊ぶたびに回の ID（サーバーがその回だけ覚える）
	journeys = {
		FirstDay = {
			once = true,
			stages = {
				{ "TutorialDone", "TutorialSkipped" },
				{ "OwnDispatch", "OpenedChests", "Hired", "Equipped" },
				{ "Cleared", "Retreated" },
				{ "NewDungeon", "Expanded", "QuestClaimed" },
				{ "SecondParty", "AutoRepeatOn" },
				{ "LevelCap" },
				{ "Reborn" },
			},
		},
		Session = {
			session = true,
			stages = {
				{ "Joined" },
				{ "ClaimedLogin", "ClaimedPlaytime", "ClaimedHaul" },
				{ "Dispatched", "OpenedChests", "Hired" },
				{ "EventJoined", "Rebirth" },
			},
		},
	},

	-- 進行のイベント（LogProgressionStart/Complete/FailEvent。D-387 ④）。普通のダンジョンだけ（洞窟・レア・レイドは数えない）
	progressionPath = "Dungeon",

	-- 経済のイベント（LogEconomyEvent。D-387 ⑤）。コマンド・出来事ごとの取引の種類（Enum.AnalyticsEconomyTransactionType の名前）
	economy = {
		currency = "Gold",
		byCommand = {
			Sell = "Gameplay",
			BulkSell = "Gameplay",
			ClaimHaul = "Gameplay",
			ClaimQuest = "Gameplay",
			ClaimQuestBonus = "Gameplay",
			ClaimInbox = "Gameplay",
			ClaimRaidReward = "Gameplay",
			ClaimFriendReward = "Gameplay",
			ClaimLogin = "TimedReward",
			ClaimPlaytime = "TimedReward",
			HireStart = "Shop",
			HireRerollCandidates = "Shop",
			RebirthStart = "Shop",
			Train = "Shop",
			BuyExpansion = "Shop",
			UnlockDungeon = "Shop",
			BuyFromMerchant = "Shop",
			Forge = "Shop",
			TutorialSkip = "Onboarding",
		},
		advance = "Gameplay", -- 時間が進んで入ったゴールド（帰還のゴールド・自動売却）。品の名前は Expedition
		other = "Gameplay",
		-- Robux で買った品（D-458 M9-4）：アイテムごとに入りを1つ。通貨はアイテムの ID、品の名前は商品の ID
		purchase = "IAP",
		-- VIP の毎日の受け取り：アイテムごとに入りを1つ。品の名前は vipSku
		vipDaily = "TimedReward",
		vipSku = "VipDaily",
		-- コミュニティ参加のお礼（D-462）：アイテムごとに入りを1つ。品の名前は communitySku
		community = "Gameplay",
		communitySku = "CommunityJoin",
	},

	-- 独自のイベント（LogCustomEvent。D-387 ⑥・D-390 §4）。fields＝項目の名前（3つまで。値は帯か決まった候補）
	-- from＝どこから作るか（なし＝core が出来事から作る／client＝端末から Track で知らせる／leave＝抜けたとき）
	customEvents = {
		TutorialSkipped = { fields = { "chapter" } },
		RiskyDispatch = { fields = { "forecast", "dungeon" } }, -- 自分で送り出す直前の目安（Game.query.forecast）が riskyForecasts のとき（MA-2：サーバーで判定）
		Retreated = { fields = { "dungeon", "floor" } },
		-- 普通のダンジョンの帰還の結果（D-391）。result＝clear か retreat。1回の処理でまとめ、値に回数を入れる
		-- （留守番・自動再派遣で帰還が続いても1つの記録。撤退率＝retreat の合計 ÷ 全部の合計。手引き P6）
		DungeonResult = { fields = { "dungeon", "result" } },
		HintShown = { fields = { "hint" } },
		WarehouseFull = { fields = { "where" } },
		AutoRepeatStopped = { fields = { "reason" } },
		SettingsChanged = { fields = { "key", "value" } },
		NotifyPrompt = { fields = { "stage" } },
		RaidJoined = { fields = {} },
		RareDungeonEntered = { fields = {} },
		JobChanged = { fields = { "from", "to" } },
		Dismissed = { fields = { "roster" } }, -- 解雇したあとの人数の帯（解雇した人の Lv はもう残っていない）
		SessionEnded = { fields = { "minutes", "progress", "doing" }, from = "leave" },
		QuestCompleted = { fields = { "period", "kind", "order" } },
		PlaytimeClaimed = { fields = { "minutes" } },
		LoginClaimed = { fields = { "day" } },
		HaulClaimed = { fields = { "runs" } }, -- 待つパーティの持ち帰り（D-287）。たまった帰還の回数の帯
		Blocked = { fields = { "reason", "target" }, from = "client" },
		LevelCapReached = { fields = { "days", "rebirths" } },
	},

	-- 端末から知らせる独自のイベントの値の候補（これ以外の値は送らない）
	clientValues = {
		Blocked = {
			reason = { "gold", "warehouse", "condition", "busy" },
			target = { "unlock", "expansion", "hire", "rebirth", "train", "dispatch", "merchant", "smith" },
		},
	},

	-- RiskyDispatch にする目安の段（Forecast の段 → 送る値）
	riskyForecasts = { hard = "Hard", hopeless = "Hopeless" },

	-- サーバーが送る量（D-387。Roblox の上限は1分に 120 + 20 × 同時の人数。超えた分は捨てる）
	send = {
		perMinuteBase = 120,
		perMinutePerPlayer = 20,
		clientPerMinute = 10, -- 1人が端末から知らせてよい回数（1分あたり。超えた分は捨てる）
	},

	-- A/B テストで上書きできる値（D-389。src/core/Overrides、MA-4）。ここに載せた値だけを、範囲の中で人ごとに上書きする。
	-- 1行：{ config = "hire_cost", path = "Constants.hireCost", min = 300, max = 1200, integer = true }
	--   config＝ConfigService のキー（Creator Hub の Configs と同じ名前）。path＝src/data の中の場所。今の値が範囲の中にあること。
	-- 値を足すのはテストを決めたとき（決定ログ）。ゲームの数値を変えるテストは先に成績表で確かめる（D-389）。
	overrides = {},
}
