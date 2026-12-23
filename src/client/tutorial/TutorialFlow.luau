--!strict
-- チュートリアルの進行（D-372〜D-377。叩き案 docs/reports/Tutorial_plot_draft.md §1・§8）。
--   - 章（view.tutorial.chapter）はサーバーが持つ。中断したら章の頭から再開する（D-372）。
--     章の中のどの行まで進んだかは、この端末だけで持つ。
--   - 章ごとに受付嬢の行を出し（ui：NoraTalk）、今押す所を光らせる（hub/Guide の輪と指：D-244 ① を置き換え）。
--   - タップ・操作で済んだ章は TutorialStep で送る。出発・帰還・雇用で進む章はサーバーが出来事で進める。
--   - 今の章で使わない入口は隠す（D-496）。ほかの道から開こうとしたときは1行の理由（"Finish the tutorial first"：D-375・D-264）。Nav の見張り（Nav.guard）で止める。
--   - 洞窟の模型の現れ・崩れ・古い墓地の現れ（D-373・D-375）は 3D マップ（World3D）に頼む。
--   - 文は端末の言語（7言語。ないときは英語：D-377・D-384）。声があれば読み上げる（Tutorial.voice。まだ空）。

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Party = require("@game/ReplicatedStorage/Core/Party")
local HubVeil = require("../hub/HubVeil")
local Interrupts = require("./Interrupts")
local Intro = require("../Intro")
local Lines = require("./Lines")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local NoraTalk = require("./NoraTalk")
local Session = require("../Session")
local World3D = require("../hub/World3D")
local master = require("../Master")

local TutorialFlow = {}

local T = master.tutorial
local CAVE = T.dungeon.id
local LINES: { [string]: any } = {}
for _, row in T.lines do
	LINES[row.id] = row
end

-- 行ごとの出し方（見本で決めた置き場所と、出してよい画面）。
--   dock：吹き出しの置き場所（押す所が下にあるときは上：見本 Tut09Hire）
--   on：出してよい画面（Nav のいちばん上の画面の id。"hub" はメイン画面）。書いていなければどの画面でも出す
local HUB = "hub"
--   dockOn：画面ごとの置き場所（ギルドの広間は受付嬢の絵と札が上にあるので下のカウンターに置く）
local SHOW: { [string]: { dock: string?, dockOn: { [string]: string }?, on: { [string]: boolean }? } } = {
	tut_07 = {
		dockOn = { PartyPanel = "side" }, -- パーティの面は下に Depart があるので、右の中ほどの小さい枠
		on = { [HUB] = true, PartyPanel = true, DungeonPick = true, DungeonPanel = true },
	},
	tut_10 = { on = { [HUB] = true } },
	tut_11 = { on = { [HUB] = true } },
	tut_12 = { dock = "compact", on = { ChestOpening = true, ChestReveal = true } },
	tut_13 = { dock = "compact", on = { ChestEquip = true } }, -- 着せる人を選ぶ窓（緑の差の説明）
	tut_14 = { on = { [HUB] = true } },
	tut_15 = {
		dock = "top",
		dockOn = { GuildHall = "bottom" },
		on = { [HUB] = true, GuildHall = true }, -- Hire の受付では出さない（Hire が光るだけ。枠が Back に重なるため）
	},
	tut_16 = { dock = "compact", on = { HirePostings = true } }, -- 求人票とボタンの間が狭いので小さい枠
	tut_17 = { dock = "compact", on = { HireReroll = true } }, -- 能力を決める画面（左下の空き）
	tut_18 = { dock = "compact", on = { HireReroll = true } },
	tut_19 = { dock = "top", dockOn = { HireDone = "compact" }, on = { [HUB] = true, HireDone = true } },
	tut_20 = {
		dockOn = { PartyMenu = "compact", PartyPanel = "side" }, -- 編成の画面は上に4人の札・左下に控えの列
		on = { [HUB] = true, PartyPanel = true, DungeonPick = true, DungeonPanel = true, PartyMenu = true },
	},
	tut_23 = { on = { [HUB] = true } },
}
local AUTO_SECONDS = { tut_08 = 5, tut_16 = 4 }

-- 今の章で使わない入口（押すと1行の理由）。ここにない画面（パーティの面・宝箱・設定など）はいつでも開ける
local ENTRY_CHAPTER: { [string]: number? } = {
	GuildHall = 5, -- 雇う章だけ
	HireDesk = 5,
	Quests = 9, -- 締めの章だけ
}
local ALWAYS_LOCKED: { [string]: boolean } = {
	AdvList = true,
	Warehouse = true,
	Post = true,
	Playtime = true,
	LoginCalendar = true,
	Shop = true,
	Expand = true,
	GuildTraining = true,
	Merchant = true,
	Smith = true,
}

-- この端末だけの進み
local lineChapter = -1 -- index を数えている章
local index = 1 -- 章の中の何行目か
local sentChapter = 0 -- TutorialStep で送った章（要約が届くまでの間も先へ進む）
local equipShown = false -- 4章：Equip が光った（確定の装備が明かされた）
local questsOpened = false -- 9章：Quests を開いた
local postingsDone = false -- 5章：求人票の行（tut_16）を出し終えた
local rerollStep = 1 -- 5章：能力を決める画面の何行目か（tut_17 → tut_18）
local caveState = "hidden" -- 3D の洞窟："hidden" / "shown" / "gone"
local collapsing = false
local skipping = false
local flowShown = false -- この流れが会話の枠を出しているか（チュートリアルの後はあとの案内が枠を使う：D-455）

-- この流れが出した行だけ隠す（あとの案内が出している枠は消さない）
local function hideFlow()
	if flowShown then
		flowShown = false
		NoraTalk.hide()
	end
end
local lastPointer: Vector2? = nil

function TutorialFlow.text(id: string): string
	return Lines.text(id)
end

local voiceOf = Lines.voice

local function tutorial(): any?
	local v = Session.view
	return v and v.tutorial
end

local function chapterNow(): number
	local t = tutorial()
	if t == nil then
		return T.doneChapter
	end
	return math.max(t.chapter, sentChapter)
end

local function topId(): string
	return Nav.topId() or HUB
end

local function sendStep(chapter: number)
	if chapter <= sentChapter then
		return
	end
	sentChapter = chapter
	task.spawn(function()
		Session.sendAndWait({ type = "TutorialStep", chapter = chapter })
	end)
end

local refresh: () -> ()

-- 今の章で出す行の id と、光らせる段の鍵（Guide.is の鍵）
local function current(view: any): (string?, { [string]: boolean }?)
	local t = view.tutorial
	local c = chapterNow()
	if c ~= lineChapter then
		lineChapter = c
		index = 1
		equipShown = false
		questsOpened = false
		postingsDone = false
		rerollStep = 1
	end
	if c == 0 then
		-- 着任：プレイヤーの役目（マスター）・Nora との関係・マスターの仕事・ギルドの今（D-372 ①）
		return ({ "tut_01", "tut_02", "tut_03", "tut_04", "tut_05" })[index], nil
	elseif c == 1 or c == 6 then
		if c == 1 and index == 1 then
			return "tut_06", nil
		end
		return if c == 1 then "tut_07" else "tut_20", { wagon = true, go = true }
	elseif c == 2 then
		return if index == 1 then "tut_08" else nil, nil
	elseif c == 3 then
		if index <= 2 then
			return ({ "tut_09", "tut_10" })[index], nil
		end
		return "tut_11", { chests = true, openAll = true }
	elseif c == 4 then
		if not equipShown then
			return nil, { equip = true }
		end
		return if topId() == "ChestEquip" then "tut_13" else "tut_12", { equip = true }
	elseif c == 5 then
		if t.hired then
			return "tut_19", { addParty = true }
		end
		local top = topId()
		if top == "HirePostings" then
			return if postingsDone then nil else "tut_16", nil
		elseif top == "HireInterview" then
			return nil, nil -- 能力の棒が決まっていく間は黙る
		elseif top == "HireReroll" then
			return if rerollStep == 1 then "tut_17" else "tut_18", nil
		end
		if index == 1 then
			return "tut_14", nil
		end
		return "tut_15", { guild = true, hire = true }
	elseif c == 8 then
		if index == 1 then
			return "tut_21", nil
		end
		return if collapsing then nil else "tut_22", nil
	elseif c == 9 then
		if not questsOpened then
			return "tut_23", { quests = true }
		end
		return if topId() == "Quests" then nil else "tut_24", nil
	end
	return nil, nil
end

local guideKeys: { [string]: boolean }? = nil

local function onTapNext(id: string)
	if id == "tut_05" then
		sendStep(1)
	elseif id == "tut_08" then
		index = 2
	elseif id == "tut_16" then
		postingsDone = true
	elseif id == "tut_17" then
		rerollStep = 2
	elseif id == "tut_21" then
		index = 2
		collapsing = true
		World3D.collapseCave(function()
			caveState = "gone"
			collapsing = false
			refresh()
		end)
		refresh()
		return
	elseif id == "tut_22" then
		sendStep(9)
	elseif id == "tut_24" then
		sendStep(T.doneChapter)
	else
		index += 1
	end
	refresh()
end

-- 3D マップの洞窟と古い墓地（D-373・D-375）
local function syncWorld(t: any?)
	local active = t ~= nil and not t.done
	local c = chapterNow()
	if active and c >= 9 then
		caveState = "gone" -- 締めの章から再開したとき（洞窟はもう崩れた）
	elseif active and c >= 1 and caveState == "hidden" and (c < 8 or index == 1) then
		caveState = "shown"
		World3D.showCave(c == 1) -- せり上げは最初の仕事の章だけ（再開のときはそのまま出す）
	elseif not active and caveState == "shown" and not collapsing then
		-- 済んだ（スキップを含む）：洞窟が崩れて消え、古い墓地が現れる（D-375）
		collapsing = true
		World3D.collapseCave(function()
			caveState = "gone"
			collapsing = false
			refresh()
		end)
	end
	-- 古い墓地はチュートリアル中は隠す。崩れの演出の間は World3D が出す時機を決める
	if not collapsing then
		World3D.setTutorialHidden(active and caveState ~= "gone")
	end
end

refresh = function()
	local view = Session.view
	local t = view and view.tutorial
	syncWorld(t)
	-- 受付嬢の会話は、読み込み画面の窓が開き終わってから（D-431）
	if view == nil or t == nil or t.done or skipping or not Intro.isDone() or HubVeil.on() then
		guideKeys = nil
		hideFlow()
		return
	end
	local id, keys = current(view)
	guideKeys = keys
	local row = id and LINES[id]
	if row == nil or id == nil then
		hideFlow()
		return
	end
	local show = SHOW[id]
	if show and show.on and not show.on[topId()] then
		hideFlow()
		return
	end
	local lineId = id
	local dock = if show then (show.dockOn and show.dockOn[topId()]) or show.dock else nil
	flowShown = true
	NoraTalk.setSkip(chapterNow() == 0) -- Skip は着任のセリフの間だけ（ほかの UI と並んで迷わせないため：D-382）
	NoraTalk.show({
		text = TutorialFlow.text(lineId),
		face = row.face,
		advance = row.advance,
		dock = dock,
		art = topId() ~= "GuildHall", -- ギルドの広間には受付嬢の大きな絵があるので、小さな絵は出さない
		voice = voiceOf(lineId),
		autoSeconds = AUTO_SECONDS[lineId],
		onNext = function()
			onTapNext(lineId)
		end,
	}, lineId .. ":" .. chapterNow() .. ":" .. tostring(dock))
end

-- 光らせる段か（hub/Guide から呼ぶ）。チュートリアル中でなければいつも false
function TutorialFlow.guideIs(key: string): boolean
	if not Interrupts.tutorialActive() then
		return false
	end
	local keys = guideKeys
	return keys ~= nil and keys[key] == true
end

-- 光らせた段が済んだ（hub/Guide.done から呼ぶ）
function TutorialFlow.guideDone(key: string)
	if not Interrupts.tutorialActive() then
		return
	end
	local c = chapterNow()
	if c == 3 and key == "openAll" then
		sendStep(4)
	elseif c == 4 and key == "equip" then
		sendStep(5)
	elseif c == 9 and key == "quests" then
		questsOpened = true
	end
	refresh()
end

-- Equip が光った（4章の行を出す合図：確定の装備が明かされた後）
function TutorialFlow.equipMarked()
	if chapterNow() == 4 and not equipShown then
		equipShown = true
		task.defer(refresh)
	end
end

-- 入口を今開けないときの理由（開けるなら nil）。Hub・ギルドの入口を隠すのにも使う：D-496
function TutorialFlow.blockReason(id: string, params: any?): string?
	if not Interrupts.tutorialActive() then
		return nil
	end
	local locked = TutorialFlow.text("tut_ui_locked")
	if ALWAYS_LOCKED[id] then
		return locked
	end
	local need = ENTRY_CHAPTER[id]
	if need ~= nil and chapterNow() ~= need then
		return locked
	end
	if id == "DungeonPanel" then
		local p = params or {}
		if p.dungeonId ~= CAVE then
			return locked
		end
	end
	return nil
end

-- 押した所の上に理由の吹き出し（押した所が分からなければ画面の中央）
local function showReason(text: string)
	local at = lastPointer
	local pg = (Players.LocalPlayer :: Player):FindFirstChildOfClass("PlayerGui")
	if at and pg then
		for _, g in pg:GetGuiObjectsAtPosition(at.X, at.Y) do
			if g:IsA("GuiButton") and g.Visible then
				Motion.reason(g, text)
				return
			end
		end
	end
	Motion.alert(text)
end

-- 2回目の出発の人数が足りないとき（D-375 ③）の理由の語
function TutorialFlow.needFourText(): string
	return TutorialFlow.text("tut_ui_need_four")
end

function TutorialFlow.mount()
	Lines.preload() -- 声を先に読み込む（文と声がずれないように）
	NoraTalk.setWords({
		skip = TutorialFlow.text("tut_ui_skip"),
		confirm = TutorialFlow.text("tut_ui_skip_confirm"),
		back = "Back",
	})
	NoraTalk.onSkip = function()
		skipping = true
		refresh()
		task.spawn(function()
			local r = Session.sendAndWait({ type = "TutorialSkip" })
			skipping = false
			if not (r and r.ok) then
				refresh()
			end
		end)
	end
	-- Level Up! などは受付嬢が話し終えてから（D-378）
	Interrupts.setTalking(function()
		return collapsing or NoraTalk.talking()
	end)
	Nav.guard = function(id: string, params: any?): boolean
		local reason = TutorialFlow.blockReason(id, params)
		if reason then
			showReason(reason)
			return false
		end
		return true
	end
	UserInputService.InputBegan:Connect(function(input: InputObject)
		local k = input.UserInputType
		if k == Enum.UserInputType.MouseButton1 or k == Enum.UserInputType.Touch then
			lastPointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	Session.changed:connect(function()
		refresh()
	end)
	Intro.whenDone(function()
		refresh()
	end)
	HubVeil.lifted:connect(function()
		refresh()
	end)
	Nav.changed:connect(function()
		refresh()
	end)
	-- 雇った人をパーティに入れて4人になったら再挑戦の章へ（D-374 ②）
	Session.changed:connect(function(view: any)
		local t = view and view.tutorial
		if t and not t.done and chapterNow() == 5 and t.hired then
			local p = view.parties and view.parties[1]
			if p and Party.memberCount(p) >= T.attempts[2].partySize then
				sendStep(6)
			end
		end
	end)
	refresh()
end

return TutorialFlow
