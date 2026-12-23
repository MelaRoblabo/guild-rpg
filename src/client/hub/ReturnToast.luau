--!strict
-- 帰還のトースト（11章 §5・D-116・D-128・D-214・D-236 ④・D-281）。メイン画面の帯のすぐ下、左の一覧の右に暗い木のカプセル（右上のボタンに重ねない）。
--   - オンライン中の帰還では出さない（左の一覧の宝箱の吹き出しに替えた：D-287）。
--   - ログインでは、まとめ（S-01）を閉じたあと、留守の間に帰ったパーティごとに1つずつ出す（playLogin：D-281）。
--     触るか時間がたつと次のパーティへ。全部出し終えたらカットインへ（hub/LoginSequence）。
--   - 中身：「Returned」の語＋パーティのリーダーの顔の丸（まとめは重ねる。番号ではなく顔：D-288）＋宝箱の数（0 からカウントアップ：D-269 ⑤）＋
--     XP の札（日替わり＝太陽と倍率：06章 §16。留守番の探索は経験値なし：D-280。休息ボーナスは廃止：D-280）。
--     右の端の Go Again＝同じ所へもう一度（待機のパーティだけ。1パーティ1回、レアダンジョンからの帰還は送らない）。
--   - 置き場所は左の一覧の右の面と同じ x（Tokens.spacing.sidePanelX。一覧に重ねない）。宝箱の数は宝箱の絵＋「+N」。
--   - レベルが上がった人がいれば「Lv▲ 人数」の札を足し、その人をパーティの面で一度光らせる（D-246 ④）。
--   - トーストを触るとそのパーティを選ぶ（D-116）。画面を重ねている間（開封・面接・転生など）と、設定でオフのときは出さない。

local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local HubState = require("./HubState")
local HubVeil = require("./HubVeil")
local LevelUpMarks = require("./LevelUpMarks")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local RewardBurst = require("../ui/RewardBurst")
local PartyIcon = require("../ui/PartyIcon")
local Root = require("../ui/Root")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local master = require("../Master")
local Loc = require("../ui/Loc")
local Fmt = require("../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 見せる時間とまとめる間（D-238 ③）
local SHOW_SECONDS = master.K.returnToastSeconds

local ReturnToast = {}

local flyToChests: (n: number) -> ()
local current: Frame? = nil
local token = 0

-- 経験値の倍率（日替わりの expMult）。留守番の探索は経験値を得ないので 1（D-280）
local function xpMult(e: any): number
	local m = 1
	if e.offline then
		return m
	end
	local trait = if e.dailyTraitId then master.dailyTraits[e.dailyTraitId] else nil
	if trait and trait.effect == "expMult" then
		m *= trait.value
	end
	return m
end

-- onEnd：トーストが消えたとき（時間・触る・Go）に1回だけ呼ぶ（ログインの流れで次へ進む：D-281）
local function show(group: { any }, levelUps: number, onEnd: (() -> ())?)
	if current then
		current:Destroy()
		current = nil
	end
	token += 1
	local my = token
	local parties, seen, chests, mult = {}, {}, 0, 1
	for _, e in group do
		if not seen[e.partyIndex] then
			seen[e.partyIndex] = true
			table.insert(parties, e.partyIndex) -- 同じパーティが何度も帰っても番号は1つ（ログインの留守番）
		end
		chests += e.chests or 0
		mult = math.max(mult, xpMult(e))
	end
	local daily = mult > 1
	table.sort(parties)
	local band = Root.bandBottom()
	local toast: Frame = new("Frame", {
		Name = "ReturnToast",
		-- 左の一覧の右の面と同じ所から（一覧に重ねない）。右上のボタン（Quests・Settings：D-245 で語が付き広がった）にも重ねない
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(Tokens.spacing.sidePanelX, band + 12),
		Size = UDim2.fromOffset(640, 80),
		BackgroundColor3 = C.ch10,
		ZIndex = 50,
		[CHILDREN] = { Components.corner(40), Components.stroke(C.bronze, 3) },
		Parent = Root.canvas,
	})
	-- 暗い木のカプセルの部品（丸札の縁と木目：D-395）
	Components.backdrop(toast, "pill", { material = "wood", grain = 0.45 })
	current = toast
	require("../audio/Sfx").play("fx_toast") -- 馬車の鈴（D-393）
	local ended = false
	local function close()
		if toast.Parent then
			toast:Destroy()
		end
		if current == toast then
			current = nil
		end
		if not ended then
			ended = true
			if onEnd then
				onEnd()
			end
		end
	end
	toast.Destroying:Connect(function()
		-- 次のトーストに差し替えられたときも、流れを止めない
		if not ended then
			ended = true
			if onEnd then
				task.defer(onEnd)
			end
		end
	end)
	local tap: TextButton = new("TextButton", {
		Name = "Select",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 7),
		Size = UDim2.new(1, -180, 1, -14),
		ZIndex = 51,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = toast,
	})
	local function label(order: number, text: string, size: number, color: Color3): TextLabel
		local t = Components.text({ text = text, size = size, color = color, font = Tokens.font.number })
		t.LayoutOrder = order
		t.ZIndex = 52
		t.Parent = tap
		return t
	end
	-- 帰ったパーティ：帰る向きの印＋リーダーの顔の丸（まとめは少し重ねて並べる。番号ではなく顔：D-288）
	local who: Frame = new("Frame", {
		Name = "Parties",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(0, 52),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 52,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, -10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = tap,
	})
	-- 何の知らせかを語で（記号の ◀ は戻るボタンに見えた：D-264）
	local title = Components.text({ text = Words.returned, size = 24, color = C.inkLight, font = Tokens.font.display })
	title.LayoutOrder = -1
	title.ZIndex = 52
	title.Parent = who
	new(
		"Frame",
		{ Name = "Gap", LayoutOrder = 0, Size = UDim2.fromOffset(24, 1), BackgroundTransparency = 1, Parent = who }
	)
	for k, p in parties do
		local icon = PartyIcon.make(48)
		icon.LayoutOrder = k
		icon.ZIndex = 52 + k
		icon.Parent = who
		PartyIcon.set(icon, Session.view, p)
	end
	-- 宝箱の数：宝箱の絵＋「+N」。0 からカウントアップ（D-269 ⑤）
	local chestIcon = Components.text({ text = "@chest", size = 30, color = C.numHi })
	chestIcon.LayoutOrder = 2
	chestIcon.ZIndex = 52
	chestIcon.Parent = tap
	local chestLabel = label(3, "+0", 30, C.numHi)
	task.defer(function()
		if chestLabel.Parent then
			Motion.countUp(chestLabel, 0, chests, { prefix = "+", float = false })
		end
	end)
	if daily then
		-- 日替わり＝太陽
		label(4, Loc.key("UI.ReturnToast.dailyXp", "☀ XP ×{1}", { tostring(mult) }), 23, C.inkLight)
	end
	if levelUps > 0 then
		label(5, "Lv▲ " .. levelUps, 23, C.upDark) -- レベルが上がった人数（D-246 ④）
	end
	-- 大型ダンジョンで全滅して背負い袋を失った（D-442）
	for _, e in group do
		if e.great and e.great.lost then
			label(6, Fmt.src(Words.great.lost), 23, C.warnDark)
			break
		end
	end
	tap.Activated:Connect(function()
		HubState.selected = parties[1]
		HubState.following = true
		close()
	end)
	-- 右の端：同じ所へもう一度（待機のパーティだけ）
	local go: TextButton = new("TextButton", {
		Name = "Go",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -7, 0.5, 0),
		Size = UDim2.fromOffset(150, 66),
		BackgroundColor3 = C.secondary,
		ZIndex = 52,
		[CHILDREN] = { Components.corner(33), Components.stroke(C.secondaryRim, 3) },
		Parent = toast,
	})
	-- 大型ダンジョンからの帰還（D-441）は送り直さない（ダンジョンの面から出し直す）。全部そうなら出さない
	local repeatable = false
	for _, e in group do
		if e.great == nil then
			repeatable = true
		end
	end
	go.Visible = repeatable
	-- 押せる茶の丸札の部品（D-395）。語は子の文字に置く（下地の部品より上に出すため）
	Components.backdrop(go, "pill", { material = "tab", height = 66 })
	new("TextLabel", {
		Name = "Label",
		Text = "▶ " .. Fmt.src(Words.goAgain), -- 同じ所へもう一度（↺ は Roblox の書体で出ない）。語を添える（D-245）
		TextSize = 21,
		FontFace = Tokens.font.display,
		TextColor3 = C.inkLight,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = go,
	})
	go.Activated:Connect(function()
		local view = Session.view
		if view then
			local sent = {}
			for _, e in group do
				-- 1パーティ1回（留守番で何度も帰った分を重ねて送らない）。レアダンジョンは期間ものなので送らない
				if
					sent[e.partyIndex] == nil
					and e.eventSlot == nil
					and e.great == nil
					and master.dungeons[e.dungeonId] ~= nil
					and HubState.status(view, e.partyIndex).state == "waiting"
				then
					sent[e.partyIndex] = true
					Session.send({ type = "Dispatch", partyIndex = e.partyIndex, dungeonId = e.dungeonId })
				end
			end
		end
		close()
	end)
	task.delay(SHOW_SECONDS, function()
		if token == my and toast.Parent then
			close()
		end
	end)
	-- 画面を重ねたら引っ込める（開封・面接などの上に残さない）
	local navConn: { disconnect: () -> () }
	navConn = Nav.changed:connect(function()
		if Nav.depth() > 0 and token == my then
			close()
		end
		if toast.Parent == nil then
			navConn.disconnect()
		end
	end)
end

-- ログイン：留守の間に帰ったパーティごとに1つずつ出し、全部終えたら done（D-281）。
--   groups はパーティごとの帰還の出来事（LoginFlow.summarize の returned）。設定でオフなら出さずに done
--   D-473：ログインの帰還のトーストは出さない（再開のたびに長く画面を占めたため）。留守番の帰還は S-01 のまとめと左の一覧で見せる
local LOGIN_TOASTS = false
function ReturnToast.playLogin(groups: { { any } }, done: () -> ())
	local view = Session.view
	if not LOGIN_TOASTS or #groups == 0 or view == nil or not Game.query.preferences(view, master).returnToast then
		done()
		return
	end
	local i = 0
	local function nextOne()
		i += 1
		local g = groups[i]
		if g == nil then
			done()
			return
		end
		-- 何も持ち帰らなかった帰還（少しだけ離れて戻った直後の留守番：D-433）は出さない
		local got = 0
		for _, e in g do
			got += (e.chests or 0) + (e.gold or 0) + (e.itemsSoldGold or 0)
		end
		if got <= 0 then
			nextOne()
			return
		end
		show(g, 0, nextOne)
	end
	nextOne()
end

-- 宝箱のアイコンをギルドから右下の Chests のボタンへ飛ばし、着いたら数え上げる（D-433・D-269 の飛ばす部品）。
-- 画面を重ねている間・ギルドが画面にないときは飛ばさない（数はそのまま増える）
local MAX_FLY = 5 -- 一度に飛ばすアイコンの数の上限（見た目の値）
flyToChests = function(n: number)
	local target = RewardBurst.hubTarget("ChestButton")()
	local from = HubState.guildPoint and HubState.guildPoint()
	if target == nil or from == nil or Nav.depth() > 0 or HubVeil.on() then
		return
	end
	HubState.holdBack("chests", n) -- 持っている数（この帰還の分も入る）から引いて見せ、着いたら数え上がる
	local flies = math.min(n, MAX_FLY)
	for k = 1, flies do
		Motion.fly({
			from = from,
			to = target,
			icon = "@chest",
			size = 48,
			endSize = 34,
			delay = (k - 1) * 0.12,
			onArrive = if k == flies
				then function()
					HubState.release("chests")
				end
				else nil,
		})
	end
end

function ReturnToast.mount()
	-- オンライン中の帰還はトーストを出さず、ギルドで待機になったら左の一覧の宝箱の吹き出しで見せる（D-287）。
	-- レベルが上がった人の印だけはここで付ける（パーティの面で一度光らせる：D-246 ④）
	Session.events:connect(function(reason: string, events: { any })
		if reason == "load" then
			return -- ログインの帰還はまとめの画面のあとでトーストにする（S-01・D-281）
		end
		local toPile = 0
		for _, e in events do
			if e.type == "LevelUp" and e.uid then
				LevelUpMarks.note(e.uid)
			elseif e.type == "ExpeditionReturned" and not e.offline and (e.chests or 0) > 0 then
				-- 自動再派遣のパーティの宝箱は帰るたびに Chests へ入る（D-433）。ギルドから Chests のボタンへ飛ばして見せる
				local view = Session.view
				local party = view and view.parties[e.partyIndex]
				if party and party.autoRepeat then
					toPile += e.chests
				end
			end
		end
		if toPile > 0 then
			flyToChests(toPile)
		end
	end)
end

return ReturnToast
