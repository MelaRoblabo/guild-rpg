--!strict
-- メイン画面 S-10（T0 ハブ。D-211〜D-216・D-225）。ほかの画面はこの上に Nav で重ねる。
--   - マップが主役：テーブルの上の 3D の地図（World3D・MapCamera：D-270）。カメラは自由に動かせ、
--     パーティ・ダンジョン・ギルドを選ぶとその物へ寄ってゆっくり旋回する。
--   - 常に出すもの：左のパーティ一覧（リーダーのアイコン：D-271）、右下の宝箱ボタン（唯一の金）、右上のゴールドとその下のフレンド（D-213 ⑯・D-225）。
--   - 部品はすべて Roblox の帯より下に置く（D-219・D-225 ①）。

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Art = require("../ui/Art")
local HubState = require("../hub/HubState")
local PlaytimeFlow = require("../hub/PlaytimeFlow")
local Motion = require("../ui/Motion")
local Portrait = require("../ui/Portrait")
local PartyIcon = require("../ui/PartyIcon")
local HallStage = require("../guild/HallStage")
local MapCamera = require("../hub/MapCamera")
local World3D = require("../hub/World3D")
local EventWorld = require("../hub/EventWorld")
local FeedbackPrompt = require("../hub/FeedbackPrompt")
local FriendButton = require("../hub/FriendButton")
local ShopEntry = require("../shop/ShopEntry")
local Nav = require("../ui/Nav")
local Guide = require("../hub/Guide")
local HubVeil = require("../hub/HubVeil")
local Intro = require("../Intro")
local Hints = require("../tutorial/Hints")
local RewardBurst = require("../ui/RewardBurst")
local TutorialFlow = require("../tutorial/TutorialFlow")
local Login = require("@game/ReplicatedStorage/Core/Login")
local LevelUpCelebration = require("../hub/LevelUpCelebration")
local PickMode = require("../hub/PickMode")
local LoginSequence = require("../hub/LoginSequence")
local RaidWatch = require("../hub/RaidWatch")
local RebirthResume = require("../hub/RebirthResume")
local ReturnToast = require("../hub/ReturnToast")
local Root = require("../ui/Root")
local GoldBand = require("../ui/GoldBand")
local ChestCommon = require("./chest/ChestCommon")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local ExpandInfo = require("../guild/ExpandInfo")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")
local Loc = require("../ui/Loc")

local C = Tokens.color
local I = Components.icon
local new = Create.new
local CHILDREN = Create.Children

local Hub = {}

local layer: Frame
local listFrame: Frame
-- 左の一覧の行：リーダーのアイコン（右上に動く状態の印）と名前（D-271）
local rows: {
	[number]: {
		button: TextButton,
		icon: Frame,
		name: TextLabel,
		pinch: Frame,
		ring: UIStroke,
		haul: TextButton,
		hp: Frame,
		repeatMark: Frame,
		repeatIcon: GuiObject,
		stateBadge: TextLabel?,
	},
} =
	{}
local newFaceBoard: BillboardGui? = nil -- ギルドの上の、全員が冒険中に雇った人の NEW の顔（D-265 ②）
local chestCount: TextLabel
local levelUpBadge: Frame? = nil -- Adventurers のボタンの赤い丸（D-269 ③・D-357）
local guildBadge: Frame? = nil -- Guild のボタンの赤い丸（買える Upgrades があるとき：D-366）
local lastChestTotal: number? = nil -- 前に見た宝箱の数（増えたら馬車から宝箱が飛ぶ：D-268 ①）
local claimingHaul = false -- 帰還の宝箱を受け取ってすぐ開けている間（宝箱ボタンへは飛ばさない：D-351）
local chestButton: Frame
local chestBadge: Frame? = nil -- 宝箱ボタンの赤い丸
local questButton: TextButton -- 誘導の最後の段で光らせる（D-246 ②）
local questBadge: TextLabel -- 受け取れるクエストの数（D-286）
local questBadgeShown = false -- 一度は印を出し直した（ログインの最初の表示では達成の音を鳴らさない）
local postHolder: Frame -- Post ボタン（受け取り箱に物があるときだけ出す：D-356）
local postBadge: TextLabel -- Post ボタンの赤い丸（D-357）
local loginHolder: Frame -- Login ボタン（今日のログインボーナスを受け取っていないときだけ出す：D-356）
local loginBadge: TextLabel -- Login ボタンの赤い丸（D-357）
local playChip: Frame? = nil -- プレイ時間の次の報酬と残り（D-331 ①）
-- チュートリアル中に薄くする入口（D-375）：ボタン → 開く画面の id（id が nil のものはいつも薄くする）
local entryButtons: { { button: GuiObject, id: string? } } = {} -- チュートリアル中、今の章で使わなければ隠す入口（D-496）
local guildButton: GuiObject? = nil -- 下メニューのギルド（チュートリアルの雇う章で光らせる）
local warehouseButton: GuiObject? = nil -- 下メニューの倉庫（転職で装備が移ったら点滅：D-452）
local playText: TextLabel? = nil
local playSeen = { seconds = -1, at = 0 } -- 最後に届いたプレイ時間の秒と、その時刻（届く間を手元で数える）
local hopHaul: (t: number) -> () -- 吹き出しの宝箱を跳ねさせる（下で定義）

---------------------------------------------------------------------------
-- 3D マップ（D-270）

-- マップの横に出す面（パーティの面・ダンジョンの面・行き先の一覧）だけを上から閉じる。
-- 別の物を選んだとき、前の面（古い行き先の一覧など）を下に残さないため。ログインの流れ（カレンダーなど）は閉じない
-- あとの案内を待たせる窓・演出の画面（D-456）：ログインのカレンダー・カットイン・プレイ時間・Post・レリック・報酬・転職と転生の演出
local HINT_WAIT_SCREENS = {
	"LoginCalendar",
	"CutIn",
	"Playtime",
	"Post",
	"RelicGet",
	"RewardGet",
	"JobChangeTransform",
	"JobChangeResult",
	"RebirthTransform",
	"RebirthDone",
}
local MAP_PANELS = { PartyPanel = true, DungeonPanel = true, DungeonPick = true, GreatCamp = true }
local function closeMapPanels()
	while true do
		local id = Nav.topId()
		if id == nil or not MAP_PANELS[id] then
			return
		end
		Nav.close()
	end
end

-- パーティを選ぶ：パーティの面を開く（面がカメラをそのパーティへ寄せて旋回させる：D-270 ⑤）
local function openParty(partyIndex: number)
	HubState.selected = partyIndex
	-- 移動中（行き・帰り）のパーティを選んだら、馬車が走る音を1回（D-393。左の一覧からも地図の馬車からも）
	local view = Session.view
	if view then
		local st = HubState.status(view, partyIndex)
		if st and (st.state == "moving" or st.state == "returning") then
			require("../audio/Sfx").play("map_cart_depart")
		end
	end
	PickMode.stop() -- 行き先を選ぶのをやめる
	-- 前に選んだパーティの面・行き先の一覧（DungeonPick）を下に残さない（古い一覧が残っていた）
	closeMapPanels()
	-- 大型ダンジョンのキャンプで待っているなら、キャンプの面（Go Deeper／Return：D-441 ④）
	local st = view and HubState.status(view, partyIndex)
	if st and st.greatCamp then
		Nav.open("GreatCamp", { partyIndex = partyIndex })
		return
	end
	Nav.open("PartyPanel", { partyIndex = partyIndex })
end

-- 帰還の獲得の吹き出しを押した（D-287・D-302）：獲得の画面 → Open で、パーティが持ち帰った宝箱を山へ移して開ける。
-- × で閉じたら何も受け取らない（吹き出しは残る）。持ち帰った宝箱は右下の Chests には入っていない
local function openHaul(partyIndex: number)
	local view = Session.view
	local party = nil
	for _, p in (view and view.parties) or {} do
		if p.index == partyIndex then
			party = p
		end
	end
	local h = party and party.haul
	if h == nil then
		return
	end
	local chests, piles, counts = 0, {}, {}
	for pileKey, n in h.chests or {} do
		if n > 0 then
			chests += n
			counts[pileKey] = n
			table.insert(piles, pileKey)
		end
	end
	table.sort(piles)
	-- D-351：獲得の画面（RewardGet）は挟まず、すぐ受け取って開封の画面へ。持ち帰ったゴールド・道具も同じ一覧に並べる
	local goldBefore = view and view.gold or 0
	local warehouseBefore = view and Inventory.warehouseUsage(view) or 0
	-- 受け取った宝箱はそのまま開けるので、宝箱ボタンへ飛ばす演出（D-268 ①）は出さない
	claimingHaul = true
	local ok, r = pcall(Session.sendAndWait, { type = "ClaimHaul", partyIndex = partyIndex })
	if not (ok and r and r.ok) then
		claimingHaul = false
		return
	end
	-- 持ち帰った宝箱だけを開ける。初回は演出をフルで（D-267 ④）
	local first = Guide.is("chests") or Guide.is("openAll")
	Guide.done("openAll")
	local okOpen, opened = pcall(function()
		return if chests > 0 then ChestCommon.open(piles, false, counts) else nil
	end)
	claimingHaul = false
	if not okOpen then
		warn("[Hub] 帰還の宝箱を開けられない: " .. tostring(opened))
	end
	local batch = if okOpen then opened else nil
	batch = batch or ChestCommon.emptyBatch()
	batch.first = first
	batch.title = PartyIcon.name(Session.view, partyIndex)
	batch.goldBefore = goldBefore
	batch.warehouseBefore = warehouseBefore
	batch.haulGold = h.gold or 0
	batch.haulItems = h.items or {}
	Nav.open("ChestOpening", { batch = batch })
end

-- ギルドを開く（D-432）：地図の上のギルドの街へカメラが飛び込んでから、ギルドの画面（S-20）へ切り替える。
-- 開けないとき（チュートリアルの見張り）は飛ばない。「点滅を減らす」・面を開いている間はすぐ開く
local guildDiving = false
local function openGuild()
	if guildDiving then
		return
	end
	local guard = Nav.guard
	if guard and not guard("GuildHall") then
		return
	end
	-- ギルドの模型があれば、画面を開くのと一緒に模型が浮き上がる（カメラも guild/HallStage が動かす）
	if HallStage.available() and Nav.depth() == 0 and not MapCamera.isSuspended() then
		Nav.open("GuildHall")
		return
	end
	local wait = if Motion.reduced() or Nav.depth() > 0 or MapCamera.isSuspended() then nil else World3D.diveGuild()
	if wait == nil then
		World3D.focusGuild()
		Nav.open("GuildHall")
		return
	end
	guildDiving = true
	task.delay(wait, function()
		guildDiving = false
		Nav.open("GuildHall") -- ギルド（S-20＝分かれ道：D-122・D-326）
		World3D.focusGuild() -- 画面の裏で、いつもの寄り方に戻しておく（閉じたときに近すぎないように）
	end)
end

local function mount3D()
	World3D.mount({
		onDungeon = function(id: string)
			closeMapPanels() -- 前の面（パーティの面・行き先の一覧）を下に残さない
			Nav.open("DungeonPanel", { dungeonId = id }) -- 面がカメラをそのダンジョンへ寄せる
		end,
		onGuild = openGuild,
		onParty = openParty,
		-- レイドボス（D-275）・レアダンジョンの水晶の祠（D-304）：出発できる間は出発の面
		onRaid = function(slot: number)
			local cur = Game.query.mapEvent(Session.now(), master, Session.view).current
			if
				Session.view
				and (cur.kind == "raid" or cur.kind == "rareDungeon")
				and cur.eventSlot == slot
				and cur.open
			then
				PickMode.stop()
				-- レアダンジョン・レイドボスは通常のダンジョンと同じ面（D-307・D-309）
				if cur.kind == "rareDungeon" then
					Nav.open("DungeonPanel", { rareSlot = slot })
				else
					Nav.open("DungeonPanel", { raidSlot = slot })
				end
			end
		end,
		-- 旅の商人（D-274）：向かうパーティを待っているなら通常のダンジョンと同じ面（Go → パーティ：D-398）、
		-- 向かっている・着いているなら商人の面
		onMerchant = function(slot: number)
			local view = Session.view
			if view == nil then
				return
			end
			for _, p in Game.query.merchantPresence(view, Session.now(), master) do
				if p.eventSlot == slot then
					PickMode.stop()
					World3D.focusEvent("merchant", slot) -- ほかの物と同じく、触った商人へ寄る
					if p.phase == "open" then
						Nav.open("DungeonPanel", { merchantSlot = slot })
					else
						EventWorld.markOpened("merchant", slot)
						Nav.open("Merchant", { slot = slot })
					end
					return
				end
			end
		end,
		-- 伝説の鍛冶屋（D-484）：商人と同じ。向かうパーティを待っているなら出発の面、向かっている・着いているなら鍛冶屋の面
		onSmith = function(slot: number)
			local view = Session.view
			if view == nil then
				return
			end
			for _, p in Game.query.smithPresence(view, Session.now(), master) do
				if p.eventSlot == slot then
					PickMode.stop()
					World3D.focusEvent("smith", slot)
					if p.phase == "open" then
						Nav.open("DungeonPanel", { smithSlot = slot })
					else
						EventWorld.markOpened("smith", slot)
						Nav.open("Smith", { slot = slot })
					end
					return
				end
			end
		end,
	})
	-- マップの出来事へカメラを寄せる（D-427・D-432）：マップイベント（レアダンジョン・商人・レイドボス）が新しく出た、
	-- 新しいダンジョンを解放した、パーティが商人のところに着いた。
	-- 面を開いている間・開封演出などでカメラを止めている間・読み込み画面の窓が開く前は待ち、マップに戻ったときに寄せる。
	-- マップイベントは最後に出た1つだけ。解放は全部を順に（1つ見せたら FOCUS_GAP 秒あけて次）。去った物には寄せない
	local FOCUS_GAP = 2.2 -- 寄せてから次を寄せるまで（見せ場を見終える間。見た目の調整用）
	local REVEAL_DELAY = 0.7 -- 寄りはじめてから、解放したダンジョンが光って現れるまで（カメラが着く頃）
	local VEIL_GAP = 1.2 -- まとめを回収してから、寄せる・レリックを見せるまで（物が飛び終える間）
	local ARRIVE_OPEN_DELAY = 0.9 -- 着いた商人・鍛冶屋へ寄ってから店を開くまで（カメラが着く頃）
	local function openVisit(kind: string, slot: number)
		EventWorld.markOpened(kind, slot)
		Nav.open(if kind == "smith" then "Smith" else "Merchant", { slot = slot })
	end
	type FocusItem = { key: string, alive: () -> boolean, run: () -> () }
	local focusQueue: { FocusItem } = {}
	local focusBusyUntil = 0
	local focusNext: () -> ()
	focusNext = function()
		if #focusQueue == 0 or Nav.depth() > 0 or MapCamera.isSuspended() or not Intro.isDone() or HubVeil.on() then
			return
		end
		local now = os.clock()
		if now < focusBusyUntil then
			task.delay(focusBusyUntil - now, focusNext)
			return
		end
		local item = table.remove(focusQueue, 1) :: FocusItem
		if not item.alive() then
			focusNext()
			return
		end
		focusBusyUntil = now + FOCUS_GAP
		item.run()
		if #focusQueue > 0 then
			task.delay(FOCUS_GAP, focusNext)
		end
	end
	local function queueFocus(item: FocusItem, replaceKey: string?)
		if replaceKey then
			for i = #focusQueue, 1, -1 do
				if string.sub(focusQueue[i].key, 1, #replaceKey) == replaceKey then
					table.remove(focusQueue, i)
				end
			end
		end
		table.insert(focusQueue, item)
		focusNext()
	end
	EventWorld.onAppear = function(kind: string, slot: number)
		queueFocus({
			key = "event:" .. kind .. ":" .. slot,
			alive = function()
				return EventWorld.present(kind, slot)
			end,
			run = function()
				World3D.focusEvent(kind, slot)
			end,
		}, "event:")
	end
	-- パーティが商人・鍛冶屋に着いた：寄ったあと、店を自動で開く（D-503。見逃すと、着いたまま気づかなかった）
	EventWorld.onArrive = function(kind: string, slot: number)
		queueFocus({
			key = "arrive:" .. kind .. ":" .. slot,
			alive = function()
				return EventWorld.present(kind, slot)
			end,
			run = function()
				World3D.focusEvent(kind, slot)
				task.delay(if Motion.reduced() then 0 else ARRIVE_OPEN_DELAY, function()
					-- 寄っている間にほかの面を開いた・行き先を選んでいるときは割り込まない（頭上の札とパーティの面から開ける）
					if Nav.depth() == 0 and PickMode.partyIndex == nil and EventWorld.present(kind, slot) then
						openVisit(kind, slot)
					end
				end)
			end,
		})
	end
	World3D.onDungeonUnlocked = function(id: string)
		-- ゴールドで先に解放したとき（D-279）：面がもうそのダンジョンへ寄っているので、その場で見せる
		if Nav.topId() == "DungeonPanel" then
			World3D.revealDungeon(id)
			return
		end
		queueFocus({
			key = "unlock:" .. id,
			alive = function()
				return World3D.revealPending(id)
			end,
			run = function()
				World3D.focusDungeon(id)
				task.delay(if Motion.reduced() then 0 else REVEAL_DELAY, World3D.revealDungeon, id)
			end,
		})
	end
	Nav.changed:connect(function()
		task.defer(focusNext)
	end)
	Intro.whenDone(focusNext)
	HubVeil.lifted:connect(function()
		task.delay(VEIL_GAP, focusNext)
	end)

	-- 大型ダンジョンのパーティが層を抜けてキャンプに着いた（D-441 ④）：地図を見ている（面がない）か、
	-- そのパーティの面を見ているなら、キャンプの面を開く。ほかの面を見ている間は開かない（一覧・馬車の焚き火の印から開ける）
	-- レリックを手に入れた（D-444）：面がなく、読み込みの流れが終わってから1つずつ見せる（留守の間の分も）
	local relicQueue: { string } = {}
	local function showRelic()
		if #relicQueue == 0 or Nav.depth() > 0 or not Intro.isDone() or HubVeil.on() then
			return
		end
		Nav.open("RelicGet", { uid = table.remove(relicQueue, 1) })
	end
	Nav.changed:connect(function()
		task.defer(showRelic)
	end)
	Intro.whenDone(showRelic)
	HubVeil.lifted:connect(function()
		task.delay(VEIL_GAP, showRelic)
	end)
	Session.events:connect(function(reason: string, events: { any })
		for _, ev in events do
			if ev.type == "RelicObtained" and ev.uid then
				table.insert(relicQueue, ev.uid)
				task.defer(showRelic)
			end
		end
		if reason == "load" then
			return
		end
		for _, ev in events do
			if ev.type == "GreatCamp" then
				-- 出来事は要約が変わる前に届く。要約が変わってから開く（開いた面がキャンプを見つけられるように）
				task.defer(function()
					local top = Nav.topId()
					if top == nil or (top == "PartyPanel" and HubState.selected == ev.partyIndex) then
						HubState.selected = ev.partyIndex
						closeMapPanels()
						Nav.open("GreatCamp", { partyIndex = ev.partyIndex })
					end
				end)
			end
		end
	end)

	-- キーボードでカメラを動かすのは、マップを見ているときだけ（面がない・パーティやダンジョンの面だけ）
	MapCamera.keysAllowed = function(): boolean
		return Nav.depth() == 0 or Nav.topPassThrough()
	end
	-- ゲームパッドの左スティック・照準・A は、面を開いていないときだけ（面を開いているときは面の操作：D-273 ⑥）
	MapCamera.mapOnTop = function(): boolean
		return Nav.depth() == 0
	end
	-- 雇った人のカードが飛び込む先（画面の上のギルドの位置：D-265 ②）
	HubState.guildPoint = function(): Vector2?
		return World3D.screenPoint(World3D.guild())
	end
	local pg = (game:GetService("Players").LocalPlayer :: Player):WaitForChild("PlayerGui")
	local boards = pg -- 板は PlayerGui の直下
	-- ギルドの上の NEW の顔（全員が冒険中に雇った人：D-265 ②）
	local guild = World3D.guild()
	if guild then
		local b: BillboardGui = new("BillboardGui", {
			Name = "NewcomerBoard",
			Adornee = guild,
			AlwaysOnTop = true,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- 子を親の上に描く（既定の Global では札の下地が文字を隠す）
			Enabled = false,
			Size = UDim2.fromOffset(80, 92),
			StudsOffsetWorldSpace = Vector3.new(0, guild.Size.Y / 2 + 12, 0),
			Parent = boards,
		})
		local face: Frame = new("Frame", {
			Name = "NewFace",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(64, 64),
			BackgroundColor3 = C.ch13,
			[CHILDREN] = { Components.corner(32), Components.stroke(C.okGreen, 3) },
			Parent = b,
		})
		new("TextLabel", {
			Name = "New",
			Text = "NEW",
			TextSize = 21,
			FontFace = Tokens.font.number,
			TextColor3 = C.inkDark,
			BackgroundColor3 = C.okGreen,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(60, 28), -- 文字 21 が入る大きさ
			ZIndex = 3,
			[CHILDREN] = { Components.corner(14) },
			Parent = face,
		})
		newFaceBoard = b
	end
end

---------------------------------------------------------------------------
-- 左のパーティ一覧（D-212：状態とピンチだけ）

local function buildList(parent: Frame)
	local band = Root.bandBottom()
	-- 外の枠（暗い木の窓の部品）と、行を並べる中の列に分ける（並べる枠には下地を敷けないため：D-395）
	local outer: Frame = new("Frame", {
		Name = "PartyList",
		Position = UDim2.fromOffset(16, band + 12),
		Size = UDim2.fromOffset(Tokens.spacing.partyListW, 0), -- D-354
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = parent,
	})
	-- 窓の縁の内側（inset）が行の外側にそろうよう、余白（8）との差だけ外へ広げる
	local inset = ((Art.skin("frame") or {}) :: any).inset or 8
	local grow = math.max(0, inset - 8)
	local skin = Components.skin("frame", {
		name = "Skin",
		position = UDim2.fromOffset(-grow, -grow),
		size = UDim2.new(1, grow * 2, 1, grow * 2),
		material = "wood",
		grain = 0.45,
	})
	skin.ZIndex = 0
	skin.Parent = outer
	listFrame = new("Frame", {
		Name = "Rows",
		Size = UDim2.fromOffset(Tokens.spacing.partyListW, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 1,
		[CHILDREN] = {
			Components.padding(8, 8, 8, 8),
			new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		},
		Parent = outer,
	})
	-- 外の枠の高さを中の列に合わせる（大きさが割合の下地があると AutomaticSize が伸び続けるため。UIScale の縮尺で戻す）
	local function fit()
		local sx = outer.Size.X.Offset
		if sx <= 0 or outer.AbsoluteSize.X <= 0 then
			return
		end
		local k = outer.AbsoluteSize.X / sx
		local h = math.ceil(listFrame.AbsoluteSize.Y / k)
		if outer.Size.Y.Offset ~= h then
			outer.Size = UDim2.fromOffset(sx, h)
		end
	end
	listFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	outer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
end

local REPEAT_SPIN = 60 -- 自動再派遣の印の矢印が回る速さ（度／秒。見た目の値）

local function rowFor(partyIndex: number)
	local r = rows[partyIndex]
	if r then
		return r
	end
	local ring = Components.stroke(C.selAmber, 3, 1)
	-- 行は押せるカードの部品（細い真鍮の縁と一段明るい木：D-395）。選んだ印の輪は部品の上に重ねる
	local button = Components.skin("card", {
		name = "Party" .. partyIndex,
		button = true,
		size = UDim2.fromOffset(Tokens.spacing.partyListW - 16, 66),
		material = "card",
		grain = 0.55,
	}) :: TextButton
	button.LayoutOrder = partyIndex
	-- 下の行ほど上に重ねる（左上の状態の吹き出しが上の行にはみ出しても、上の行の下に隠れないよう）
	button.ZIndex = 21 + partyIndex
	Components.corner(8).Parent = button
	ring.Parent = button
	button.Parent = listFrame
	-- リーダーのアイコン（番号の代わり：D-271 ③）。右上に動く状態の印（D-271 ④）。帰るまでの時間は出さない（D-271 ⑤）
	local icon = PartyIcon.make(50)
	icon.Position = UDim2.fromOffset(8, 8)
	icon.ZIndex = 22
	Components.zAll(icon, 23) -- 下地の部品は一段下（D-395）
	-- 状態の吹き出しは、この一覧だけ左上に置いて名前にかからないようにし、いちばん上に重ねる
	local stateBadge = icon:FindFirstChild("State") :: TextLabel?
	if stateBadge then
		local bh = stateBadge.Size.Y.Offset
		stateBadge.Position = UDim2.fromOffset(bh * 0.15, bh * 0.15)
		stateBadge.ZIndex = 40
		for _, d in stateBadge:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = 41
			end
		end
	end
	icon.Parent = button
	local name = Components.text({
		text = "",
		size = 21,
		color = C.inkLight,
		font = Tokens.font.display,
		xAlign = Enum.TextXAlignment.Left,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Position = UDim2.fromOffset(68, 10)
	name.Size = UDim2.fromOffset(Tokens.spacing.partyListW - 16 - 68 - 12, 26) -- 名前は全部出す（D-354）
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 22
	name.Parent = button
	local pinch: Frame = new("TextLabel", {
		Name = "Pinch",
		Text = "♥",
		TextSize = 21,
		FontFace = Tokens.font.number,
		TextColor3 = C.warnDark,
		BackgroundColor3 = C.ch10,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromOffset(62, 62), -- リーダーのアイコンの右下（右は HP の棒：D-307）
		Size = UDim2.fromOffset(26, 26),
		ZIndex = 24,
		Visible = false,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.warnDark, 2) },
		Parent = button,
	})
	button.Activated:Connect(function()
		-- 触るとカメラがそのパーティへ寄って旋回し、パーティの面を開く（D-270 ⑤）
		openParty(partyIndex)
	end)
	-- 帰還の獲得の吹き出し（D-287）：ギルドで待つパーティに持ち帰った物があれば、行の右に宝箱の吹き出し
	local haul: TextButton = new("TextButton", {
		Name = "Haul",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 14, 0.5, 0),
		Size = UDim2.fromOffset(66, 58),
		BackgroundColor3 = C.ch75,
		Visible = false,
		ZIndex = 24,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.selAmber, 3) },
		Parent = button,
	})
	-- 吹き出しの尾（行の方を指す）
	new("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(16, 16),
		Rotation = 45,
		BackgroundColor3 = C.ch75,
		BorderSizePixel = 0,
		ZIndex = 23,
		Parent = haul,
	})
	local chestPic: Frame = new("Frame", {
		Name = "Pic",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundTransparency = 1,
		ZIndex = 25,
		Parent = haul,
	})
	if not Art.put(chestPic, Art.chest(1, false)) then
		local g = Components.text({ text = "@chest", size = 34, color = C.inkDark, font = Tokens.font.number })
		g.AutomaticSize = Enum.AutomaticSize.None
		g.Size = UDim2.fromScale(1, 1)
		g.ZIndex = 25
		g.Parent = chestPic
	end
	Components.zAll(chestPic, 25) -- 下地の部品は一段下（D-395）
	haul.Activated:Connect(function()
		openHaul(partyIndex)
	end)
	-- パーティの HP の棒（D-307：名前の下。メンバーの HP の合計 ÷ 最大 HP の合計。戦闘中にどのパーティが大変かを見る）
	local hpTrack: Frame = new("Frame", {
		Name = "Hp",
		Position = UDim2.fromOffset(68, 42),
		Size = UDim2.fromOffset(Tokens.spacing.partyListW - 16 - 68 - 10, 12),
		BackgroundColor3 = C.barTrack,
		ZIndex = 22,
		[CHILDREN] = { Components.corner(6) },
		Parent = button,
	})
	local hpFill: Frame = new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundColor3 = C.statHp,
		ZIndex = 23,
		[CHILDREN] = { Components.corner(4) },
		Parent = hpTrack,
	})
	-- 自動再派遣の印（D-433）：顔の左上の状態の吹き出し（Zzz・歩く人など）と入れ替えて、ゆっくり回る緑の矢印。
	-- 語は付けない（物そのものの状態の印）。名前にかからないよう、吹き出しと同じ所・同じ形
	local bh = if stateBadge then stateBadge.Size.Y.Offset else 23
	local repeatMark: Frame = new("Frame", {
		Name = "AutoRepeat",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = if stateBadge then stateBadge.Position else UDim2.fromOffset(bh * 0.15, bh * 0.15),
		Size = if stateBadge then stateBadge.Size else UDim2.fromOffset(bh * 1.5, bh),
		BackgroundColor3 = C.ch10,
		Visible = false,
		ZIndex = 40,
		[CHILDREN] = { Components.corner(bh / 2), Components.stroke(C.okGreen, 2) },
		Parent = icon,
	})
	local repeatIcon = Components.text({ text = "@auto_redispatch", size = math.floor(bh * 0.7), color = C.okGreen })
	repeatIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	repeatIcon.Position = UDim2.fromScale(0.5, 0.5)
	repeatIcon.ZIndex = 41
	repeatIcon.Parent = repeatMark
	r = {
		button = button,
		icon = icon,
		name = name,
		pinch = pinch,
		ring = ring,
		haul = haul,
		hp = hpFill,
		repeatMark = repeatMark,
		repeatIcon = repeatIcon,
		stateBadge = stateBadge,
	}
	rows[partyIndex] = r
	return r
end

---------------------------------------------------------------------------
-- 縁の部品

-- 上の帯の丸いボタン（D-308）：Roblox の上の帯のボタンと同じ高さ・大きさの丸にアイコンだけ、その下に小さな語。
-- 戻り値は（並びに入れる枠, 押せる丸）。丸と語の大きさは上の帯に合わせて placeTopRow で決める
local function topButton(icon: string, word: string, uiKey: string?): (Frame, TextButton)
	local iconImage = if uiKey then Art.ui(uiKey) else nil
	local holder: Frame = new("Frame", {
		Name = word,
		BackgroundTransparency = 1,
		ZIndex = 20,
	})
	-- 丸いボタンの部品（二重の真鍮の輪と茶の面：D-395）。輪の太さは placeTopRow で大きさに合わせる
	local circle = Components.skin("round", {
		name = "Circle",
		button = true,
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromScale(0.5, 0),
		material = "tab",
	}) :: TextButton
	circle.ZIndex = 20
	local circleFill = circle:FindFirstChild("Fill")
	local fillCorner = circleFill and circleFill:FindFirstChildOfClass("UICorner")
	if fillCorner then
		fillCorner.CornerRadius = UDim.new(0.5, 0) -- 大きさが変わっても丸のまま
	end
	circle.Parent = holder
	local img = Art.icon(iconImage, 30, 1, C.inkLight, 21)
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(0.56, 0.56)
		img.Parent = circle
	else
		local t = Components.text({ text = icon, size = 24, color = C.inkLight, font = Tokens.font.number })
		t.Name = "Icon"
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.ZIndex = 21
		t.Parent = circle
	end
	local label = Components.text({ text = word, size = 14, color = C.inkLight, font = Tokens.font.bodyStrong })
	label.Name = "Word"
	label.AutomaticSize = Enum.AutomaticSize.None
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.ZIndex = 21
	label.TextStrokeTransparency = 0.4 -- 地図の上でも読めるように薄い縁
	label.TextStrokeColor3 = C.ch10
	label.Parent = holder
	return holder, circle
end

-- 縁のボタン：アイコン＋語（D-245。アイコンだけでは分からないので、大きさを変えて語を入れる）
-- 左下のボタンの右上の角に重ねる印の位置。印はボタンの中の Folder（Marks）に入れる。
-- 語の札に付けると語の札の自動の幅が印まで広がり、語が右へ寄って見えた。Folder の中ならボタンの幅の測り方（fitWidth）にも入らない
local CORNER_ON_BUTTON = UDim2.new(1, -6, 0, 6)
local function marksOf(b: GuiObject): Instance
	local f = b:FindFirstChild("Marks")
	if f == nil then
		f = new("Folder", { Name = "Marks", Parent = b })
	end
	return f :: Instance
end

local function edgeButton(icon: string, word: string, uiKey: string?): TextButton
	-- UIアイコンの絵があれば記号の代わりに使う（白1色を文字の色で塗る：D-149）
	local iconImage = if uiKey then Art.ui(uiKey) else nil
	-- 押せる茶の丸札の部品（D-395）。外のボタンに下地、中の列にアイコンと語を並べる（並べる枠には下地を敷けないため）
	local b: TextButton = new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(0, 66),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
	})
	Components.backdrop(b, "pill", { material = "tab", height = 66 })
	new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, 66),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = b,
		[CHILDREN] = {
			Components.padding(0, 20, 0, 16),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			(function(): GuiObject
				local img = Art.icon(iconImage, 30, 1, C.inkLight, 21)
				if img then
					return img
				end
				local t = Components.text({ text = icon, size = 28, color = C.inkLight, font = Tokens.font.number })
				t.LayoutOrder = 1
				t.ZIndex = 21
				return t
			end)(),
			(function()
				local t = Components.text({ text = word, size = 21, color = C.inkLight, font = Tokens.font.display })
				t.Name = "Word"
				t.LayoutOrder = 2
				t.ZIndex = 21
				return t
			end)(),
		},
	})
	return b
end

local function buildEdges(parent: Frame)
	-- 右上（D-308）：Quests・Friends・Settings と所持ゴールドを、Roblox の上の帯（左の Roblox のボタン・Admin の ⚙）と
	-- 同じ高さの1列に並べる。ボタンはアイコンだけの丸で、下に小さく語。ゴールドは常に出す（D-225 ④）
	local topRight: Frame = new("Frame", {
		Name = "TopRight",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		ZIndex = 20,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Top,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
	-- Post（受け取り箱：D-356）：受け取る物があるときだけ Quests の左に出す。赤い丸を付ける（数は出さない：D-218・D-357）
	local postH, post = topButton("▤", Words.post.title, "inbox")
	postH.Name = "Post"
	postH.LayoutOrder = 0
	postH.Visible = false
	postH.Parent = topRight
	postHolder = postH
	post.Activated:Connect(function()
		Nav.open("Post")
	end)
	postBadge = new("TextLabel", {
		Name = "Notice",
		Text = "",
		BackgroundColor3 = C.notice,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 25,
		[CHILDREN] = { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), Components.stroke(C.ch75, 2) },
		Parent = post,
	})
	-- Login（D-356）：今日のログインボーナスを受け取っていないときだけ Post の左に出す。押すとカレンダーを開き直す（その日は何度でも）
	local loginH, loginBtn = topButton("★", Words.login.button, "login")
	loginH.Name = "Login"
	loginH.LayoutOrder = -1
	loginH.Visible = false
	loginH.Parent = topRight
	loginHolder = loginH
	loginBtn.Activated:Connect(function()
		local v = Session.view
		if v == nil or not Login.claimable(v, Session.now()) then
			return
		end
		local u = if v.login.day >= Login.DAYS then Login.uniqueFor(v, master) else nil
		Nav.open("LoginCalendar", {
			loginBonus = { day = v.login.day, uniqueId = if u then u.id else nil },
			onNext = Nav.close,
		})
	end)
	loginBadge = postBadge:Clone()
	loginBadge.Parent = loginBtn
	local questHolder, quest = topButton("✔", Words.quests, "quest")
	questHolder.LayoutOrder = 2 -- D-430：Friends・Quests の順
	questHolder.Parent = topRight
	questButton = quest
	quest.Activated:Connect(function()
		Nav.open("Quests") -- D-233（M8-6）
	end)
	-- 受け取れるクエストの数の札（D-286）。並びの中に入れず、大きさの決まったアイコンに付けてボタンの左上の角に重ねる
	-- （語の札に付けると、札の自動の幅に札まで入って語がずれた）
	questBadge = new("TextLabel", {
		Name = "Claimable",
		Text = "",
		TextSize = 21,
		FontFace = Tokens.font.number,
		TextColor3 = C.inkWhite,
		BackgroundColor3 = C.notice,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(-14, -14),
		Size = UDim2.fromOffset(32, 32),
		Visible = false,
		ZIndex = 25,
		[CHILDREN] = { Components.corner(16), Components.stroke(C.ch75, 2) },
		Parent = quest:FindFirstChild("Icon") or quest,
	})
	-- Friends（D-430）：フレンドがいると人数とバーの札・受け取りボタンに変わる。いなければ招待の窓
	local friendHolder, friendCircle = topButton("♟", Words.friends, "friend")
	friendHolder.Name = "Friends"
	friendHolder.LayoutOrder = 1
	friendHolder.Parent = topRight
	FriendButton.attach(friendHolder, friendCircle)
	local gearHolder, gear = topButton("⚙", Words.settings, "settings")
	gearHolder.LayoutOrder = 3
	gearHolder.Parent = topRight
	gear.Activated:Connect(function()
		Nav.open("Settings") -- S-61（M8-6）
	end)
	-- Feedback（D-511）：Settings とゴールドの間。プレイヤーの声を聞く Roblox 公式の窓を出す
	local feedbackHolder, feedback = topButton("✎", Words.feedback, "alert")
	feedbackHolder.LayoutOrder = 4
	feedbackHolder.Parent = topRight
	feedback.Activated:Connect(function()
		FeedbackPrompt.open(feedback)
	end)
	-- 所持金（D-308・D-365）：ゲーム全体で1つの札（ui/GoldBand）を、すべての画面の上の帯の右端に出す。
	-- この列には札と同じ幅の空きを置き、ほかのボタンを札の左へ並べる
	GoldBand.mount()
	local gold = GoldBand.slot()
	gold.LayoutOrder = 5
	gold.Parent = topRight
	-- プレイ時間（D-331 ①・D-356）：右上の並びのすぐ下に、時計＋次の段までの残り「11m」。
	-- 届いた段があれば金の「Claim」で脈打つ。触るとプレイ時間の画面。全部受け取ったら出さない
	local pc = Components.chip("@time", "", C.bronzeHi)
	pc.Name = "PlaytimeNext"
	pc.Active = true
	pc.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			Nav.open("Playtime")
		end
	end)
	pc.AnchorPoint = Vector2.new(1, 0)
	pc.ZIndex = 20
	pc.Visible = false
	pc.Parent = parent
	playChip = pc
	-- ショップの入口（D-459）：プレイ時間の札の下。ほかと同じ木と真鍮のボタンに、金貨と宝石の袋の絵。
	-- 光がときどき横切り、ゆっくり脈打つ。ゴールドの帯を触っても開く（前からの入口）
	local shopEntry = ShopEntry.build(function()
		Nav.open("Shop")
	end)
	shopEntry.AnchorPoint = Vector2.new(1, 0)
	shopEntry.ZIndex = 20
	shopEntry.Parent = parent
	table.insert(entryButtons, { button = shopEntry, id = "Shop" })
	-- 上の帯に合わせて大きさと位置を決める（D-308）。丸は Roblox の上の帯のボタンと同じ画面の大きさ（44px）、
	-- 語は 13px。Canvas は UIScale で縮むので、画面の px を基準の単位に直して置く
	local holders = { loginH, postH, questHolder, friendHolder, gearHolder, feedbackHolder }
	-- Login・Post・プレイ時間は出す条件が別にあるので、それぞれの更新で隠す（D-496）
	table.insert(entryButtons, { button = questHolder, id = "Quests" })
	table.insert(entryButtons, { button = friendHolder })
	table.insert(entryButtons, { button = feedbackHolder })
	local function placeTopRow()
		-- 大きさ・高さは所持金の札と同じ値（帯の真ん中より少し下げる：クエストの札が画面の上の端からはみ出さないように）
		local m = GoldBand.metrics()
		local scale = m.scale
		local btn = m.button
		local centerY = m.centerY
		local labelH = 16 / scale
		-- 丸いボタンの部品の面は、輪の絵の内側（inset）に敷く。絵は伸ばして使うので inset も大きさの比で（D-395）
		local round = Art.skin("round") :: any
		local inset = if round then round.inset * btn / (round.size[2] / 2) else 0
		for _, h in holders do
			local circle = h:FindFirstChild("Circle") :: TextButton
			local word = h:FindFirstChild("Word") :: TextLabel
			circle.Size = UDim2.fromOffset(btn, btn)
			local fill = circle:FindFirstChild("Fill") :: Frame?
			if fill and round then
				fill.Position = UDim2.fromOffset(inset, inset)
				fill.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
			end
			word.Size = UDim2.fromOffset(btn + 30 / scale, labelH)
			word.Position = UDim2.new(0.5, 0, 0, btn + 1 / scale)
			word.TextSize = 13 / scale
			h.Size = UDim2.fromOffset(btn + 6 / scale, btn + labelH)
		end
		-- 受け取れるクエストがあるときの印：数字を入れない小さな丸を、ボタンの右上の縁に触れるように置く（D-338）
		if questBadge then
			local badge = questBadge :: TextLabel
			local bs = 14 / scale
			badge.Size = UDim2.fromOffset(bs, bs)
			badge.Position = UDim2.fromOffset(btn * 0.86, btn * 0.14)
			local corner = badge:FindFirstChildOfClass("UICorner")
			if corner then
				corner.CornerRadius = UDim.new(0.5, 0)
			end
		end
		do
			local bs = 14 / scale
			for _, b in { postBadge, loginBadge } do
				b.Size = UDim2.fromOffset(bs, bs)
				b.Position = UDim2.fromOffset(btn * 0.86, btn * 0.14)
			end
		end
		FriendButton.layout(btn, labelH, scale) -- 丸を右へ寄せ、札を左へ伸ばす（D-430）
		topRight.Position = UDim2.new(1, -m.right, 0, centerY - btn / 2)
		pc.Position = UDim2.new(1, -m.right, 0, centerY - btn / 2 + btn + labelH + 10 / scale)
		shopEntry.Position = UDim2.new(1, -m.right, 0, centerY - btn / 2 + btn + labelH + 10 / scale + 62)
	end
	placeTopRow()
	Root.changed:connect(placeTopRow)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placeTopRow)

	-- 右下：宝箱ボタン（唯一の金：D-225 ②）
	local chest = Components.button({
		kind = "gold",
		width = 300,
		icon = "@chest",
		label = Words.chests,
		glyph = "A",
		name = "ChestButton",
		onClick = function()
			Nav.open("ChestList") -- S-30（D-164・D-223）
		end,
	})
	chest.AnchorPoint = Vector2.new(1, 1)
	chest.Position = UDim2.new(1, -40, 1, -24)
	chest.ZIndex = 20
	chest.Parent = parent
	chestButton = chest
	local face = chest:FindFirstChild("Face") :: TextButton
	chestCount = Components.text({ text = "0", size = 40, color = C.inkDark, font = Tokens.font.number })
	chestCount.LayoutOrder = 5
	chestCount.ZIndex = 3
	chestCount.Parent = face
	-- 開けられる宝箱があれば右上の角に赤い丸（ほかの入口と同じ知らせの印。数字は入れない：D-357）
	chestBadge = new("Frame", {
		Name = "Notice",
		BackgroundColor3 = C.notice,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(28, 28),
		Visible = false,
		ZIndex = 30,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.ch75, 2) },
		Parent = chest,
	})

	-- 左下：下メニュー（ギルド・冒険者・倉庫。アイコン＋語：D-245。D-213 ⑩の「アイコンだけ」を置き換え）
	local menu: Frame = new("Frame", {
		Name = "BottomMenu",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -24),
		Size = UDim2.fromOffset(0, 66),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
	local words = { Words.guild, Words.adventurers, Words.warehouse }
	for i, icon in { I.home, I.party, "▤" } do
		local b = edgeButton(icon, words[i], ({ "guild", "roster", "warehouse" })[i])
		b.Name = ({ "Guild", "Adventurers", "Warehouse" })[i]
		b.LayoutOrder = i
		b.Parent = menu
		table.insert(entryButtons, { button = b, id = ({ "GuildHall", "AdvList", "Warehouse" })[i] })
		if i == 1 then
			guildButton = b
			-- ギルド（S-20 は M8-6）。それまでは雇用の受付（S-21a）を直接開く
			b.Activated:Connect(openGuild) -- S-20 分かれ道（D-326）。街へ飛び込んでから開く（D-432）
			-- 買える Upgrades があれば赤い丸（ギルドの中の NEW と同じ条件・同じ赤。数字は入れない：D-357・D-366）
			guildBadge = new("Frame", {
				Name = "Notice",
				BackgroundColor3 = C.notice,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = CORNER_ON_BUTTON,
				Size = UDim2.fromOffset(28, 28),
				Visible = false,
				ZIndex = 22,
				[CHILDREN] = { Components.corner(14), Components.stroke(C.ch75, 2) },
				Parent = marksOf(b),
			})
		end
		if i == 3 then
			warehouseButton = b
			-- 倉庫（S-50、M8-6）
			b.Activated:Connect(function()
				Nav.open("Warehouse")
			end)
		end
		if i == 2 then
			-- 冒険者（S-40、M8-6）
			b.Activated:Connect(function()
				Nav.open("AdvList")
			end)
			-- 一覧のカードに印（もっと良い装備の ▲・転生できる !）が付く人がいれば赤い丸（ほかのボタンの知らせと同じ赤。数字・記号は入れない：D-357・D-366。D-476 で緑の ▲ から変えた）
			local up: Frame = new("Frame", {
				Name = "LevelUp",
				BackgroundColor3 = C.notice,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = CORNER_ON_BUTTON,
				Size = UDim2.fromOffset(28, 28),
				Visible = false,
				ZIndex = 22,
				[CHILDREN] = { Components.corner(14), Components.stroke(C.ch75, 2) },
				Parent = marksOf(b),
			})
			levelUpBadge = up
		end
	end
end

---------------------------------------------------------------------------
-- 更新

local arrivedChests = false -- 獲得の演出の宝箱が着いたところ（ギルドから飛ばさない：D-356）
local function refreshStatic(view: any)
	if view == nil then
		return
	end
	GoldBand.refresh() -- 所持金（数え方は ui/GoldBand にまとめた）
	-- Adventurers の ▲：一覧のカードに印（もっと良い装備の ▲・転生できる !）が付く人がいるときだけ。
	-- Lv が上がっただけで出すと、開いても誰にも印がなく、押し間違えのもとになった
	if levelUpBadge then
		local any = false
		local stock = AutoEquip.stock(view, master)
		for _, adv in view.adventurers or {} do
			if adv.level >= adv.levelCap or next((AutoEquip.choose(view, adv, stock, {}, master))) ~= nil then
				any = true
				break
			end
		end
		levelUpBadge.Visible = any
	end
	-- Guild の赤い丸：買える Upgrades があるとき（D-366）。出た瞬間だけ弾む
	if guildBadge then
		local gb = guildBadge :: Frame
		local on = ExpandInfo.buyableCount(view, master, ExpandInfo.UPGRADE_KINDS) > 0
		if on and not gb.Visible then
			Motion.bump(gb)
		end
		gb.Visible = on
	end
	-- 受け取れるクエスト（達成して受け取っていない行とボーナス：D-286）
	local claimable = 0
	for _, period in { "daily", "weekly" } do
		local book = view.quests and view.quests[period]
		if book then
			for _, e in book.entries or {} do
				if e.done and not e.claimed then
					claimable += 1
				end
			end
			if book.bonusDone and not book.bonusClaimed then
				claimable += 1
			end
		end
	end
	if questBadge then
		if claimable > 0 and not questBadge.Visible then
			Motion.bump(questBadge)
			if questBadgeShown then
				require("../audio/Sfx").play("quest_done") -- 受け取れるクエストができた（D-393）
			end
		end
		questBadge.Visible = claimable > 0
		questBadgeShown = true
		questBadge.Text = "" -- 数字は入れない小さな印（D-338）
	end
	local total = 0
	for _, c in view.chests or {} do
		total += c.count
	end
	-- 宝箱が増えたら（帰還など）、ギルドから宝箱が1つずつ宝箱ボタンへ飛び、数字が弾んで増える（D-268 ①・D-214 ⑨）
	local guildAt = HubState.guildPoint and HubState.guildPoint()
	local chestBack = HubState.heldBack.chests
	if HubState.held.chests and chestBack then
		-- 帰還の宝箱が飛んでいる間：増えた分を引いた数を見せ、着いたら数え上がる（D-433）
		total = math.max(0, total - chestBack)
		chestCount.Text = tostring(total)
	elseif HubState.held.chests then
		-- 獲得の演出で宝箱が飛んでいる間は前の数のまま（D-356）
		total = lastChestTotal or total
	elseif arrivedChests and lastChestTotal ~= nil and total > lastChestTotal then
		-- 獲得の演出の宝箱が着いた：飛ばさずに数え上がって弾む
		Motion.countUp(chestCount, lastChestTotal, total, { float = false })
		Motion.bump(chestButton, 0.12)
	elseif
		lastChestTotal ~= nil
		and total > lastChestTotal
		and Nav.depth() == 0
		and guildAt
		and not claimingHaul
		and not HubVeil.on()
	then
		local from = lastChestTotal
		local n = math.min(total - from, 6)
		for k = 1, n do
			Motion.fly({
				from = guildAt,
				to = chestButton,
				icon = "@chest",
				size = 56,
				endSize = 36,
				delay = (k - 1) * 0.12,
			})
		end
		Motion.countUp(chestCount, from, total, { duration = 0.55 + (n - 1) * 0.12, float = false })
	else
		chestCount.Text = tostring(total)
	end
	lastChestTotal = total
	if chestBadge then
		local cb = chestBadge :: Frame
		if total > 0 and not cb.Visible then
			Motion.bump(cb)
		end
		cb.Visible = total > 0
	end
	-- 宝箱が0個のときは茶、あるときだけ金（D-250 ②。押せるのは同じ）
	local kind = if total > 0 then "gold" else "brown"
	if chestButton:GetAttribute("Kind") ~= kind then
		chestButton:SetAttribute("Kind", kind)
		Components.setButtonKind(chestButton, kind)
	end
	local hasInbox = false
	for _ in view.inbox or {} do
		hasInbox = true
		break
	end
	if TutorialFlow.blockReason("Post") ~= nil then
		hasInbox = false -- チュートリアル中は隠す（D-496）
	end
	-- 受け取る物があれば Post ボタンを出す（D-356。宝箱ボタンの「!」はやめた）。現れたときは2回弾む
	if hasInbox and not postHolder.Visible then
		postHolder.Visible = true
		local circle = postHolder:FindFirstChild("Circle") :: GuiObject?
		if circle then
			Motion.bump(circle, 0.2)
			task.delay(0.35, function()
				Motion.bump(circle, 0.2)
			end)
		end
	elseif not hasInbox then
		postHolder.Visible = false
	end
	-- 今日のログインボーナスを受け取っていなければ Login ボタンを出す（D-356）。初回の誘導の間はカレンダーと同じく待つ（D-289）
	local loginDue = Login.claimable(view, Session.now()) and Guide.calendarReady()
	if loginDue and not loginHolder.Visible then
		loginHolder.Visible = true
		local circle = loginHolder:FindFirstChild("Circle") :: GuiObject?
		if circle then
			Motion.bump(circle, 0.2)
		end
	elseif not loginDue then
		loginHolder.Visible = false
	end
end

-- 初回の誘導（D-244 ①）：馬車（待機の最初のパーティ）→ 帰還のあとの宝箱ボタン
local function refreshGuide(view: any)
	local first = view.parties and view.parties[1]
	local wagonOn = false
	-- 重ねた画面（ログインのまとめなど）があるときは光らせない。
	-- Go の段でパーティの面を閉じたときも、戻る道として馬車を光らせ続ける（Open All の段の宝箱ボタンも同じ）
	if first and (Guide.is("wagon") or Guide.is("go")) and Nav.depth() == 0 then
		wagonOn = HubState.status(view, first.index).state == "waiting"
	end
	-- 全員が冒険中に雇った人がいて、パーティが帰ってきたら、その馬車を一度だけ光らせる（D-265 ②）
	local newcomerParty: number? = nil
	if not wagonOn and Nav.depth() == 0 and #HubState.pendingNewcomers(view) > 0 then
		for _, p in view.parties or {} do
			if HubState.status(view, p.index).state == "waiting" then
				newcomerParty = p.index
				break
			end
		end
	end
	-- 3D の馬車は GUI ではないので、誘導の輪は左の一覧の行に付ける（D-270）
	for i, r in rows do
		Guide.mark(r.button, (wagonOn and first ~= nil and i == first.index) or i == newcomerParty, 8)
	end
	local total = 0
	for _, c in view.chests or {} do
		total += c.count
	end
	-- 帰還の宝箱はパーティの横の吹き出しから開ける（D-302）。吹き出しが出ていればそちらを指す
	local haulRow: number? = nil
	for i, r in rows do
		if r.haul.Visible and haulRow == nil then
			haulRow = i
		end
	end
	local chestStep = (Guide.is("chests") or Guide.is("openAll")) and Nav.depth() == 0
	for i, r in rows do
		Guide.mark(r.haul, chestStep and i == haulRow, 14)
	end
	Guide.mark(chestButton, chestStep and haulRow == nil and total > 0, 18, true)
	-- 最後の段：右上の Quests（並べる仕組みの中なので、輪と指はメイン画面の面に重ねる：D-246 ②）
	Guide.markOver(questButton, Guide.is("quests") and Nav.depth() == 0, 33, layer, 19)
	-- チュートリアルの雇う章：下メニューのギルド（D-372 ②）
	Guide.mark(guildButton, Guide.is("guild") and Nav.depth() == 0, 33, true)
	-- チュートリアル中、今の章で使わない入口は隠す（気が散らないように：D-496）
	local active = view.tutorial ~= nil and not view.tutorial.done
	for _, e in entryButtons do
		e.button.Visible = not (active and (e.id == nil or TutorialFlow.blockReason(e.id) ~= nil))
	end
end

-- 次の報酬の絵（D-331 ①）：アイテム（手鏡 → ロケット → チケット）→ 宝箱 → ゴールド
local function refreshPlaytime(view: any)
	local chip = playChip
	if chip == nil then
		return
	end
	if TutorialFlow.blockReason("Playtime") ~= nil then
		chip.Visible = false -- チュートリアル中は隠す（D-496）
		return
	end
	local q = Game.query.playtime(view, master)
	local claimable = q.claimable > 0
	if not claimable and q.nextMinutes == nil then
		chip.Visible = false
		return
	end
	-- プレイ時間はオンラインの間だけ進む。届いた秒から、次に届くまでを手元で数える
	if q.seconds ~= playSeen.seconds then
		playSeen.seconds = q.seconds
		playSeen.at = os.clock()
	end
	local secs = math.min(q.seconds + (os.clock() - playSeen.at), q.capSeconds)
	local text = if claimable then Words.claim else PlaytimeFlow.short((q.nextMinutes or 0) * 60 - secs)
	local key = (if claimable then "c" else "t") .. text
	if chip:GetAttribute("Key") ~= key then
		chip:SetAttribute("Key", key)
		local word = playText
		if word == nil then
			for _, d in (chip:FindFirstChild("Row") or chip):GetChildren() do
				if
					d:IsA("TextLabel")
					and d.LayoutOrder ~= 1
					and not string.match(d.Name, "^Icon_")
					and d.Text ~= "@time"
				then
					word = d
				end
			end
			playText = word
		end
		if word then
			word.Text = Loc.src(text) -- D-438
			word.TextColor3 = if claimable then C.inkDark else C.inkLight
		end
		chip.BackgroundColor3 = if claimable then C.ctaGoldLow else C.ch10
		Components.setMaterial(chip, if claimable then "on" else "tag") -- 札の下地の部品（D-395）
		-- 受け取れるときは右上の角に赤い丸（ほかの入口の知らせと同じ。前は札を大きく小さく脈打たせていた）。
		-- 丸は札の中の Folder に入れる（札の幅の測り方 fitWidth に入らないよう）
		local marks = chip:FindFirstChild("Marks")
		if marks == nil then
			marks = new("Folder", { Name = "Marks", Parent = chip })
		end
		local dot = (marks :: Instance):FindFirstChild("Notice") :: Frame?
		if dot == nil then
			dot = new("Frame", {
				Name = "Notice",
				BackgroundColor3 = C.notice,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -4, 0, 4),
				Size = UDim2.fromOffset(24, 24),
				Visible = false,
				ZIndex = 30,
				[CHILDREN] = { Components.corner(12), Components.stroke(C.ch75, 2) },
				Parent = marks,
			})
		end
		local d = dot :: Frame
		if claimable and not d.Visible then
			Motion.bump(d)
		end
		d.Visible = claimable
	end
	chip.Visible = true
end

local function refreshMoving(view: any)
	if view == nil then
		return
	end
	refreshPlaytime(view)
	FriendButton.update(view) -- フレンドの宝箱のバー（D-430）
	World3D.refresh(view)
	refreshGuide(view)
	-- ギルドの上の NEW の顔（全員が冒険中に雇った人：D-265 ②。雇った直後にも出すので 0.1 秒ごとに見る）
	local b = newFaceBoard
	if b then
		local pending = HubState.pendingNewcomers(view)
		local first = pending[1] and view.adventurers[pending[1]]
		b.Enabled = first ~= nil
		local face = b:FindFirstChild("NewFace") :: Frame
		local faceKey = if first then pending[1] .. "|" .. (first.appearanceId or "") else nil
		if first and face:GetAttribute("Uid") ~= faceKey then
			face:SetAttribute("Uid", faceKey)
			Portrait.fill(face, first.appearanceId)
		end
	end
	for _, party in view.parties or {} do
		local i = party.index
		local s = HubState.status(view, i)
		local r = rowFor(i)
		PartyIcon.set(r.icon, view, i, PartyIcon.stateOf(s))
		Loc.set(r.name, PartyIcon.leaderName(view, i))
		r.pinch.Visible = s.pinch
		-- 自動再派遣の間は、状態の吹き出しの代わりに自動再派遣の印（D-433）
		local repeating = party.autoRepeat ~= nil
		r.repeatMark.Visible = repeating
		if repeating and r.stateBadge then
			r.stateBadge.Visible = false
		end
		-- HP の棒（D-307）。減ったときは少しずつ縮める。色はパーティの面のメンバーの HP と同じ（ピンチなら赤）
		local ratio = math.clamp(s.hpRatio or 1, 0, 1)
		if r.hp:GetAttribute("Ratio") ~= ratio then
			r.hp:SetAttribute("Ratio", ratio)
			TweenService:Create(r.hp, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
				Size = UDim2.new(ratio, -4 * ratio, 1, -4),
			}):Play()
		end
		r.hp.BackgroundColor3 = if s.pinch then C.dangerRed else C.statHp
		r.ring.Transparency = if HubState.selected == i then 0 else 1
		-- 待機（Zzz）になったら帰還の獲得の吹き出し（D-287）。自動再派遣の間は出さず、止まって帰ったときに合算で出す
		local showHaul = s.state == "waiting" and party.haul ~= nil
		if showHaul and not r.haul.Visible then
			Motion.bump(r.haul)
		end
		r.haul.Visible = showHaul
	end
end

-- 帰還の宝箱の吹き出しの中の宝箱を跳ねさせる（目を引くため：D-302）。
-- トンと高く跳ねて傾き、小さくもう1回跳ねて止まる、を HOP_CYCLE 秒ごとにくり返す（画面の動きの値。ゲームの数値ではない）
local HOP_CYCLE = 1.6
local HOP_HIGH, HOP_LOW = 12, 5 -- 跳ねる高さ（px）
hopHaul = function(t: number)
	for _, r in rows do
		local pic = r.haul.Visible and r.haul:FindFirstChild("Pic") :: Frame?
		if pic then
			local k = t % HOP_CYCLE
			local y, rot = 0, 0
			if k < 0.32 then
				local u = k / 0.32
				y = -math.sin(u * math.pi) * HOP_HIGH
				rot = math.sin(u * math.pi * 2) * 8
			elseif k < 0.52 then
				local u = (k - 0.32) / 0.2
				y = -math.sin(u * math.pi) * HOP_LOW
			end
			pic.Position = UDim2.new(0.5, 0, 0.5, y)
			pic.Rotation = rot
		end
		if r.repeatMark.Visible and not Motion.reduced() then
			r.repeatIcon.Rotation = (t * REPEAT_SPIN) % 360
		end
	end
end

function Hub.mount()
	layer = new("Frame", {
		Name = "Hub",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = Root.canvas,
	})
	-- 入ったときは部品を隠しておき、ログインのまとめを回収したら（なければ街に着いたら）見せる（hub/HubVeil）
	layer.Visible = not HubVeil.on()
	HubVeil.lifted:connect(function()
		layer.Visible = true
	end)
	mount3D()
	buildList(layer)
	buildEdges(layer)
	ReturnToast.mount() -- 帰還のトースト（11章 §5、M8-6）
	LevelUpCelebration.mount() -- 帰還のレベルアップの演出（D-337）
	LoginSequence.mount() -- ログイン時のまとめ・カットイン・カレンダー（D-132・D-208、M8-6）
	RebirthResume.mount() -- 転生の続きが残っていれば知らせて転生の画面へ（D-323）
	Guide.setFlow(TutorialFlow) -- 誘導の輪と指は、チュートリアルの進行が決める（D-372）
	TutorialFlow.mount() -- 受付嬢の会話（D-372〜D-377）
	-- あとの案内は、ログインのまとめ・カレンダー・報酬などの窓や演出が出ている間は待たせる（D-456）
	Hints.setBusy(function()
		if RewardBurst.active() or not LoginSequence.idle() then
			return true
		end
		-- 大型ダンジョンが開いた見せ場（カメラが寄って現れる）が済むまで待つ
		for _, d in master.greatDungeonList do
			if World3D.revealPending(d.id) then
				return true
			end
		end
		for _, id in HINT_WAIT_SCREENS do
			if Nav.has(id) then
				return true
			end
		end
		return false
	end)
	Hints.mount() -- あとの案内（D-379）
	RaidWatch.mount() -- レイドの終わり：討伐のウィンドウ・失敗の札（D-356）
	Art.preloadChests() -- 開封の演出の箱の絵を先に読み込む（D-267）
	Art.preloadEquipment(if Session.view then Session.view.equipment else nil) -- 持っている装備の絵も先に（D-426）
	Session.changed:connect(function(view)
		Art.preloadEquipment(view.equipment)
		refreshStatic(view)
		refreshMoving(view)
	end)
	HubState.onHold = function()
		refreshStatic(Session.view)
	end
	HubState.onRelease = function(key: string)
		arrivedChests = key == "chests"
		refreshStatic(Session.view)
		arrivedChests = false
	end
	-- 転職で倉庫へ移った装備の数だけ、メイン画面に戻ったときに倉庫のボタンを点滅させる（D-452）
	Nav.changed:connect(function()
		local n = HubState.warehouseBlinks
		local b = warehouseButton
		if n <= 0 or b == nil or Nav.depth() ~= 0 then
			return
		end
		HubState.warehouseBlinks = 0
		local stop = Motion.pulse(b)
		task.delay(n * 2 * Motion.T.pulse, stop) -- 脈1回 = 行って戻る
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		hopHaul(os.clock())
		acc += dt
		if acc >= 0.1 then
			acc = 0
			refreshMoving(Session.view)
		end
	end)
end

-- 画面の登録（パーティの面・ダンジョンの面）
require("./PartyPanel")
require("./DungeonPanel")
require("./hire/HireDesk")
require("./hire/HirePostings")
require("./hire/HireInterview")
require("./hire/HireReroll")
require("./hire/HireDone")
require("./chest/ChestList")
require("./chest/ChestOpening")
require("./chest/ChestReveal")
require("./chest/ChestEquip")
require("./reward/RewardGet")
require("./reward/RelicGet")
require("./reward/Playtime")
require("./reward/Post")
require("./event/RaidReward")
require("./rebirth/RebirthRitual")
require("./rebirth/RebirthTransform")
require("./rebirth/RebirthFace")
require("./rebirth/RebirthCharge")
require("./rebirth/RebirthCompare")
require("./jobchange/JobChangeTransform")
require("./jobchange/JobChangeResult")
require("./rebirth/RebirthDone")
require("./warehouse/Warehouse")
require("./warehouse/AutoSell")
require("./StatHelp")
require("./guild/RebirthHelp")
require("./guild/GuildHelp")
require("./adventurers/AdvList")
require("./adventurers/AdvDetail")
require("./adventurers/EquipSelect")
require("./party/PartyMenu")
require("./guild/Expand")
require("./guild/GuildHall")
require("./guild/GuildTraining")
require("./guild/Settings")
require("./guild/Shop")
require("./event/Quests")
require("./event/Merchant")
require("./event/Smith")
require("./event/GreatCamp")
require("./login/CutIn")
require("./login/LoginCalendar")

return Hub
