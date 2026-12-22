--!strict
-- S-15 行き先・ダンジョンの面（D-048・D-113・D-130・D-163・D-209・D-225 ③・D-231 ⑤⑦・D-232 ⑨・D-272・D-279・D-282）。
--   マップのダンジョンを触って開く。パーティの面と同じ位置・形（一覧の右 x276・幅460・羊皮紙・× は面の角）。
--   上にそのダンジョンの中の背景の絵を大きく出す（D-282。主役はこの絵）。中身は3通り：
--   ① パーティから（S-12 の金 → マップで選ぶ：hub/PickMode）：中の絵＋攻略ヒント＋罠の避けやすさの棒＋移動時間。
--      右下の金＝Go。
--   ② マップから：中の絵＋攻略ヒント。ボタンは ▶ Go だけ（D-282。冒険者の一覧（D-113）と ＋Form は消した）。
--      Go を押すと待機中のパーティの一覧を出し、選ぶとそのダンジョンへ出発（D-272）。待機中がいなければ灰色で理由。
--   ③ 未解放：中の絵を暗く沈めて鍵と「前のダンジョンの踏破で解放」の印。右下に金の Unlock と金額（D-279）。
--      前のダンジョンが解放済みで、ゴールドが足りるときだけ押せる。押せないときも押せて、理由の吹き出し2秒（D-264）。
--      解放できたらハンコ（D-269）を押して、同じ面を ② の形で作り直す（そのまま Go できる）。
--   攻略ヒント（D-250 ③）：Foes＝多い種族（英語の短い語を多い順、一番多いものは濃い縁）、Traps＝罠Lv の2行だけ。
--   派遣費は出さない（D-163）。
--   レアダンジョン（D-307）：地図の水晶の祠を触ると、② と同じ形で開く（params.rareSlot）。題は Rare Dungeon、絵は専用の背景、
--     攻略ヒントは強さの基準のダンジョン（D-187）。絵の左上に締め切りまでの時計。Go → 待機中のパーティ（出発済みは除く）→ DispatchEvent。
--     締め切ったら閉じる。
--   レイドボス（D-309）：地図のレイドボスを触ると、同じ形で開く（params.raidSlot）。題は Raid Boss、絵はレイドの絵。
--     攻略ヒントの代わりに、Boss＝ボスの HP の残りの棒、Joined＝出発したパーティのリーダーの顔。Go → 待機中のパーティ → DispatchEvent。
--   旅の商人（D-398）：地図の商人を触ると、同じ形で開く（params.merchantSlot）。題は Merchant、絵は商人の絵。
--     攻略ヒントの代わりに、片道の時間（One way）と品のレアリティの形。Go → 待機中のパーティ → DispatchEvent。
--     送れるのは1パーティだけ（D-274）。送ったら（向かっている・着いている）閉じ、地図の商人を触ると商人の面（Merchant）。
--   日替わり（D-307）：今日の特性が付いているダンジョンは、絵の右下に太陽と効果（Chests ×1.5 など）を出す。レアダンジョンには出さない（D-187）。

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local ExclusiveGift = require("@game/ReplicatedStorage/Core/ExclusiveGift")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Game = require("@game/ReplicatedStorage/Core/Game")
local GreatDungeon = require("@game/ReplicatedStorage/Core/GreatDungeon")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Art = require("../ui/Art")
local ChestCommon = require("./chest/ChestCommon")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local ForecastTag = require("../party/ForecastTag")
local Hints = require("../tutorial/Hints")
local Hint = require("../party/Hint")
local HubState = require("../hub/HubState")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local PartyIcon = require("../ui/PartyIcon")
local PartyStatus = require("../hub/PartyStatus")
local PickMode = require("../hub/PickMode")
local World3D = require("../hub/World3D")
local Root = require("../ui/Root")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")
local WarehouseCommon = require("./warehouse/WarehouseCommon")
local master = require("../Master")
local Loc = require("../ui/Loc")
local Fmt = require("../ui/Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local PANEL_X = Tokens.spacing.sidePanelX -- 一覧の右（D-354）
local PANEL_W = 460 -- パーティの面と同じ幅（D-354 の後、Auto Repeat が入るよう 460 にそろえた）
local ART_H = 190 -- 中の背景の絵の高さ（D-282）
local HINT_H = 2 * 46 + 8 + 16 -- 行の間 8・上下の余白 8（スマホでくっついて見えないよう）
local ACTIONS_H = 82
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI" } -- 13〜16は深層（D-407）

local deps = {
	weights = AutoEquip.weights,
	snapshot = Game.query.snapshot,
	busy = Party.isAdventurerBusy,
	partySnapshots = Game.query.partySnapshots,
	trapEvadeRate = Formulas.trapEvadeRate,
	travelSeconds = Formulas.travelSeconds,
	partyTravelMult = function(snaps, m)
		return ExclusiveGift.partyEffects(snaps, m).travelMult
	end,
}

local function roman(d: any): string
	if d.layerFloors then
		return "" -- 大型ダンジョン（D-441）に番号はない（tier は普通のダンジョンの番号と重なる）
	end
	return ROMAN[d.tier] or tostring(d.tier)
end

-- 面の題の名前（大型ダンジョンは番号なし）
local function titleOf(d: any): string
	if d.layerFloors then
		return Fmt.src(d.nameEn)
	end
	return roman(d) .. "  " .. Fmt.src(d.nameEn)
end

local function row(parent: GuiObject, order: number, height: number): Frame
	return new("Frame", {
		Name = "Row" .. order,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = C.ch75,
		[CHILDREN] = {
			Components.corner(6),
			Components.padding(0, 12, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
end

-- 棒の溝は溝の部品（D-395）。中身の名前は Value（部品の面 Fill と分ける）
local function bar(parent: GuiObject, order: number, ratio: number, width: number, height: number): GuiObject
	local track = Components.skin("well", {
		name = "Bar",
		size = UDim2.fromOffset(width, height),
		material = "well",
	})
	track.LayoutOrder = order
	new("Frame", {
		Name = "Value",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(math.clamp(ratio, 0, 1), -4, 1, -4),
		BackgroundColor3 = C.barFill,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(6) },
		Parent = track,
	})
	track.Parent = parent
	return track
end

local function label(parent: GuiObject, order: number, text: string, size: number, color: Color3?): TextLabel
	local t = Components.text({ text = text, size = size, color = color or C.inkDark, font = Tokens.font.number })
	t.LayoutOrder = order
	t.Parent = parent
	return t
end

-- 中の背景の絵（D-282）。locked は暗く沈める（色相は茶のまま：D-222）
local function artFrame(parent: GuiObject, d: any, locked: boolean, image: string?): Frame
	local f: Frame = new("Frame", {
		Name = "Art",
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, ART_H),
		BackgroundColor3 = C.ch13,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(8) },
		Parent = parent,
	})
	local img = Art.put(f, image or Art.background(d.id), { scaleType = Enum.ScaleType.Crop, zIndex = f.ZIndex + 1 })
	if img then
		img.Name = "Bg"
		if locked then
			img.ImageColor3 = C.ch45
		end
	else
		-- 絵がまだないダンジョンは、ローマ数字を大きく（仮）
		local t = Components.text({ text = roman(d), size = Tokens.text.display, color = C.ch45 })
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Parent = f
	end
	if locked then
		new("Frame", {
			Name = "Shade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.scrim,
			BackgroundTransparency = 0.45,
			ZIndex = f.ZIndex + 2,
			Parent = f,
		})
	end
	-- 縁（絵の上に重ねる）：溝の部品の縁だけ。面は敷かず、内側の影が絵の縁にかかる（D-395）
	local rim = Components.skin("well", { name = "Rim" })
	rim.ZIndex = f.ZIndex + 3
	rim.Parent = f
	return f
end

-- 絵の上に重ねる札（左上の時計・右下の日替わり）。絵の中の物より上に出す
local function onArt(art: Frame, g: GuiObject)
	g.ZIndex = art.ZIndex + 5
	Components.zAll(g, art.ZIndex + 6) -- 下地の部品は一段下（D-395）
	g.Parent = art
end

-- 絵の左上の報酬の札（D-331 ③④）：見出し（First clear／May drop）の下に、アイテム名×数を1行ずつ
local function rewardTag(title: string, items: { [string]: number }, lines: { string }?): Frame
	local tag: Frame = new("Frame", {
		Name = "RewardTag",
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = C.ch10,
		BackgroundTransparency = 0.1,
		[CHILDREN] = {
			Components.corner(10),
			Components.stroke(C.ch16, 2),
			Components.padding(6, 14, 8, 14),
			new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
		},
	})
	local head = Components.text({ text = title, size = 21, color = C.bronzeHi, font = Tokens.font.number })
	head.LayoutOrder = 1
	head.Parent = tag
	local ids = {}
	for id, n in items do
		if n > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	for i, id in ids do
		local def = master.items[id]
		local name = if def then def.nameEn or def.name else id
		local line = Components.text({
			text = "",
			size = 21,
			color = C.inkLight,
			font = Tokens.font.number,
		})
		-- 名前だけを表で引く（数とつなぐと表に当たらず、英語のまま崩れて出た）
		Loc.set(line, Loc.src(name) .. " ×" .. items[id])
		line.LayoutOrder = 1 + i
		line.Parent = tag
	end
	-- 品の表にない行（大型ダンジョンのレリックの名前：D-444）
	for i, text in lines or {} do
		local line = Components.text({ text = text, size = 21, color = C.reward, font = Tokens.font.number })
		line.LayoutOrder = 100 + i
		line.Parent = tag
	end
	return tag
end

-- 日替わりの特性の効果の語（D-307）。値は「×1.5」「+20%」「−30%」の形
local function traitText(trait: any): string?
	local fmt = Words.dailyTrait[trait.effect]
	if fmt == nil then
		return nil
	end
	local v = trait.value
	local shown = if trait.effect == "travelMult"
		then (1 - v) * 100
		elseif trait.effect == "atkPctPhysical" or trait.effect == "atkPctMagic" then v * 100
		else v
	return Loc.fmt(fmt, string.format("%g", math.floor(shown * 100 + 0.5) / 100))
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local rareSlot = (params :: any).rareSlot :: number?
	local raidSlot = (params :: any).raidSlot :: number?
	local merchantSlot = (params :: any).merchantSlot :: number?
	local smithSlot = (params :: any).smithSlot :: number? -- 伝説の鍛冶屋（D-484）
	local visitSlot = merchantSlot or smithSlot -- パーティが訪ねる相手（戦わない・踏破の目安がない）
	local eventSlot = rareSlot or raidSlot or visitSlot -- マップイベントの面（D-307・D-309・D-398）
	local eventKind: string? = if rareSlot
		then "rareDungeon"
		elseif raidSlot then "raid"
		elseif merchantSlot then "merchant"
		elseif smithSlot then "smith"
		else nil
	local dungeonId = ((params :: any).dungeonId or "") :: string
	if eventSlot then
		-- レアダンジョン（D-307）：攻略ヒントは強さの基準のダンジョン（D-187）。レイドも同じダンジョンを表示用に持つ
		local v = Session.view
		dungeonId = if v then Game.query.rareDungeon(v, eventSlot, master).dungeonId else ""
	end
	-- レイドのボスの HP は seed から作るのでサーバーに聞く（D-152）。出発したパーティのダメージは要約の raid にある
	local raidQuery: any = nil
	-- 商人の品もサーバーで作る（seed は要約で隠している）。開いたときに一度だけ聞く
	local merchantQuery: any = nil
	local d = master.dungeons[dungeonId]
	-- レアダンジョンの片道は水晶の祠の場所の距離で出し、キャンプしない（D-399）。見込みの移動時間もそれで出す
	local roadDungeon = d
	if rareSlot and d and Session.view then
		roadDungeon = table.clone(d)
		roadDungeon.distance = Game.query.rareDungeon(Session.view, rareSlot, master).distance
		roadDungeon.campSeconds = nil
	end
	local band = Root.bandBottom()
	local frame: Frame = new("Frame", {
		Name = "DungeonPanel",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	-- 作り直しで消えない演出の置き場（解放のハンコ）。絵と同じ位置
	local inset = Tokens.spacing.frame + 14
	local fx: Frame = new("Frame", {
		Name = "Fx",
		Position = UDim2.fromOffset(PANEL_X + inset, band + 44 + Tokens.spacing.frame + Tokens.spacing.panelPadPlaque),
		Size = UDim2.fromOffset(PANEL_W - inset * 2, ART_H),
		BackgroundTransparency = 1,
		ZIndex = 30,
		Parent = frame,
	})
	local busy = false
	local choosing = false -- Go の後に出す待機のパーティの一覧（D-272）
	local render: () -> ()
	-- ダンジョンを選んだときは、カメラがそのダンジョンへ寄って旋回する（メニューから開いたときも：D-270 ⑤）
	if eventKind and eventSlot then
		World3D.focusEvent(eventKind, eventSlot)
	else
		World3D.focusDungeon(dungeonId)
		World3D.setSelectedDungeon(dungeonId) -- 大型ダンジョンは選んでいる間大きく（D-441）
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil or d == nil then
			return
		end
		-- 見捨てられた洞窟はチュートリアル中は開いている扱い（解放の記録には入れない：D-373・D-375）
		local cave = dungeonId == master.tutorial.dungeon.id and view.tutorial ~= nil and not view.tutorial.done
		local unlocked = eventSlot ~= nil
			or cave
			or (view.unlockedDungeons and view.unlockedDungeons[dungeonId] == true)
		local fromParty = PickMode.partyIndex
		if eventSlot or (fromParty and HubState.status(view, fromParty).state ~= "waiting") then
			fromParty = nil
		end
		-- レアダンジョンに出発済みのパーティ（1パーティ1回まで：D-152）
		local joined: { [number]: boolean } = {}
		if rareSlot then
			for _, i in Game.query.rareDungeon(view, rareSlot, master).joined do
				joined[i] = true
			end
		end
		-- レイド：出発したパーティとボスの HP（要約の raid がその時間帯のものならそれ、なければ問い合わせ）
		local raidInfo: any = nil
		if raidSlot then
			local live = view.raid
			raidInfo = if live and live.eventSlot == raidSlot then live else raidQuery
			for _, i in (raidInfo and raidInfo.parties) or {} do
				joined[i] = true
			end
		end
		local mode = if not unlocked then "locked" elseif fromParty then "party" else "map"
		-- 大型ダンジョンにほかのパーティが入っている（1つに1パーティまで：D-441 ⑦）
		local occupied = d.layerFloors ~= nil and eventSlot == nil and GreatDungeon.runIn(view, dungeonId) ~= nil

		local panelH = Tokens.spacing.panelPadPlaque
			+ ART_H
			+ 10
			+ HINT_H
			+ 10
			+ ACTIONS_H
			+ 14
			+ 2 * Tokens.spacing.frame
		if mode == "party" then
			panelH += 44 + 10 -- 罠の避けやすさと移動時間の行
		end
		local panel, content = Components.panel({
			size = UDim2.fromOffset(PANEL_W, panelH),
			position = UDim2.fromOffset(PANEL_X, band + 44),
			title = if rareSlot
				then Words.rareDungeon
				elseif raidSlot then Words.raidBoss
				elseif merchantSlot then Words.merchant
				elseif smithSlot then Words.smith.title
				elseif mode == "locked" and d.layerFloors then { d.nameEn, "@locked" }
				elseif mode == "locked" then { roman(d), d.nameEn, "@locked" }
				else titleOf(d),
		})
		panel.Name = "Panel"
		panel.Parent = body
		local close = Components.closeButton(api.close)
		close.AnchorPoint = Vector2.new(0.5, 0.5)
		close.Position = UDim2.new(1, -12, 0, 12)
		close.ZIndex = 20
		close.Parent = panel
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })

		-- 中の背景の絵（D-282）
		local art = artFrame(content, d, mode == "locked", if eventKind then Art.eventBackground(eventKind) else nil)
		if eventSlot then
			-- 左上：締め切りまでの時計（下の時計の処理で書き換える）
			local timer = Components.chip("@time", "", C.bronzeHi)
			timer.Name = "Timer"
			timer.Position = UDim2.fromOffset(8, 8)
			onArt(art, timer)
		else
			-- 右下：日替わりの特性（太陽・金：D-162）
			for _, dt in Game.query.dailyTraits(Session.now(), master).today do
				local trait = if dt.dungeonId == dungeonId then master.dailyTraits[dt.traitId] else nil
				local text = if trait then traitText(trait) else nil
				if text then
					local chip = Components.chip("@daily", text, C.coinGold)
					chip.Name = "Daily"
					chip.AnchorPoint = Vector2.new(1, 1)
					chip.Position = UDim2.new(1, -8, 1, -8)
					local st = chip:FindFirstChildOfClass("UIStroke")
					if st then
						st.Color = C.coinGold
						st.Thickness = 3
					end
					onArt(art, chip)
				end
			end
		end

		-- 左下：このパーティを送ったときの目安（D-352）。パーティから開いたときだけ。最初に目に入る絵の上に大きく
		if mode == "party" and fromParty then
			local grade = ForecastTag.grade(view, fromParty, dungeonId)
			local tag = ForecastTag.make(grade, 25)
			if grade == "hard" or grade == "hopeless" then
				Hints.trigger("riskyForecast") -- 初めて危ない目安の所を選んだ（D-379）
			end
			if tag then
				tag.AnchorPoint = Vector2.new(0, 1)
				tag.Position = UDim2.new(0, 8, 1, -8)
				onArt(art, tag)
			end
		end

		-- 左上：手鏡・ロケットの入手先（D-331 ③④）。まだ踏破していないダンジョンは初回踏破の報酬、
		-- レアダンジョンは今日まだ手鏡が出うるならそのしるし（締め切りの時計の下）
		local view0 = Session.view
		if view0 and rareSlot then
			local rd = Game.query.rareDrop(view0, Session.now(), master)
			if rd.left > 0 then
				local tag = rewardTag(Words.rareMirror, rd.items) -- 今日まだ出うる手鏡・ロケット（D-413）
				tag.Position = UDim2.fromOffset(8, 8 + Tokens.size.chipH + 6)
				onArt(art, tag)
			end
		elseif view0 and not eventSlot then
			local fc = Game.query.firstClearReward(view0, dungeonId, master)
			-- 大型ダンジョンは初回走破でレリックも（D-444）
			local relic = if fc then master.relicsByDungeon[dungeonId] else nil
			if fc and (fc.items or relic) then
				local tag = rewardTag(
					Words.firstClear,
					fc.items or {},
					if relic then { Fmt.src(Words.great.relic) .. ": " .. Loc.relicName(relic) } else nil
				)
				tag.Position = UDim2.fromOffset(8, 8)
				onArt(art, tag)
			end
		end
		-- 右上：大型ダンジョンの層の数（D-441）
		if d.layerFloors and not eventSlot then
			local layers = GreatDungeon.layerCount(d)
			local chip = Components.chip("@special", Loc.fmt(Words.great.layers, layers), C.bronzeHi)
			chip.Name = "Layers"
			chip.AnchorPoint = Vector2.new(1, 0)
			chip.Position = UDim2.new(1, -8, 0, 8)
			onArt(art, chip)
		end

		-- 攻略ヒント（D-048。初めての人に読める2行だけ：D-250 ③）
		local hint: Frame = new("Frame", {
			Name = "Hint",
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, HINT_H),
			BackgroundColor3 = C.ch50,
			[CHILDREN] = {
				Components.corner(8),
				Components.padding(8, 8, 8, 8),
				new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
			},
			Parent = content,
		})
		local function heading(r: Frame, word: string)
			local t = Components.text({ text = word, size = 21, color = C.inkDark, font = Tokens.font.display })
			t.Name = "Heading"
			t.LayoutOrder = 0
			t.AutomaticSize = Enum.AutomaticSize.None
			t.Size = UDim2.fromOffset(78, 30)
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.Parent = r
		end
		if raidSlot then
			-- レイド（D-309）：ボスの HP の残りと、出発したパーティ
			local rb = row(hint, 1, 46)
			heading(rb, Words.boss)
			local hp = if raidInfo then math.max(1, raidInfo.hp or 1) else 1
			local remain = if raidInfo then math.max(0, hp - (raidInfo.damage or 0)) else hp
			local track = bar(rb, 1, remain / hp, 200, 26) -- 見出し 78＋棒＋「Rank 20」が面の幅に入る幅
			local fill = track:FindFirstChild("Value") :: Frame? -- 棒の中身（D-395）
			if fill then
				fill.BackgroundColor3 = C.dangerRed
			end
			-- 段位（D-412）：このボスの段位
			local rank = (raidInfo and raidInfo.rank) or view.raidRank or 1
			label(rb, 3, Loc.fmt(Words.raidRank, rank), 23)
			local rj = row(hint, 2, 46)
			heading(rj, Words.joined)
			local n = 0
			for i in joined do
				n += 1
				local face = PartyIcon.make(34)
				face.LayoutOrder = i
				face.Parent = rj
				PartyIcon.set(face, view, i)
			end
			if n == 0 then
				label(rj, 1, "—", 23, C.ch45)
			end
		end
		if visitSlot then
			-- 旅の商人（D-398）：片道の時間と品のレアリティの形。鍛冶屋（D-484）は打てる回数と手持ちの強化石（差を見せる：D-218）
			local cur = Game.query.mapEvent(Session.now(), master, view).current
			local rt = row(hint, 1, 46)
			label(rt, 1, "@time", 25)
			local secs = if cur and cur.placeId
				then math.floor(Game.query.merchantTravelSeconds(cur.placeId, master) + 0.5)
				else 0
			label(rt, 2, string.format("%s %d:%02d", Fmt.src(Words.oneWay), secs // 60, secs % 60), 23)
			local rg = row(hint, 2, 46)
			label(rg, 1, if smithSlot then "@anvil" else "@merchant", 25)
			if smithSlot then
				local S = master.K.smith
				label(rg, 2, "×" .. S.forgesPerVisit, 23)
				local have = (view.items and view.items[S.stoneItemId]) or 0
				local pic = Art.icon(Art.item(S.stoneItemId), 34, 3)
				if pic then
					pic.Parent = rg
				else
					label(rg, 3, "@forge_stone", 25)
				end
				label(rg, 4, "×" .. have, 23, if have > 0 then nil else C.warn)
			end
			for i, it in (merchantQuery and merchantQuery.items) or {} do
				label(rg, 1 + i, ChestCommon.rarityShape(it.rarity), 25, ChestCommon.rarityColor(it.rarity))
			end
		end
		local r2 = row(hint, 1, 46)
		r2.Visible = raidSlot == nil and visitSlot == nil
		heading(r2, Words.foes)
		for i, rc in Hint.races(d, master) do
			local t = WarehouseCommon.pill("", rc.word, 21)
			t.BackgroundColor3 = C.ch75
			local first = i == 1
			Components.stroke(if first then C.inkDark else C.ch45, if first then 3 else 2).Parent = t
			for _, c in t:GetDescendants() do
				if c:IsA("TextLabel") then
					c.TextColor3 = C.inkDark
				end
			end
			t.LayoutOrder = i
			t.Parent = r2
		end
		local r3 = row(hint, 2, 46)
		r3.Visible = raidSlot == nil and visitSlot == nil
		heading(r3, Words.traps)
		label(r3, 1, "⚠", 25)
		local trap = WarehouseCommon.pill("", tostring(d.trapLevel), 23)
		trap.LayoutOrder = 2
		trap.Parent = r3

		local actions: Frame = new("Frame", {
			Name = "Actions",
			LayoutOrder = 9,
			Size = UDim2.new(1, 0, 0, ACTIONS_H),
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Right,
					VerticalAlignment = Enum.VerticalAlignment.Bottom,
					Padding = UDim.new(0, 12), -- サブはメインのすぐ左（D-219 ③）
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = content,
		})

		if mode == "party" then
			-- ① パーティから：罠の避けやすさ、移動時間、Go
			local p = fromParty :: number
			local evade, travel = Hint.forParty(view, p, roadDungeon, master, deps)
			local est = row(content, 3, 44)
			est.BackgroundTransparency = 1
			-- 罠のよけやすさ：語と % と棒（D-269 ①④。記号の ⚠ だけでは分からなかった）
			label(est, 1, "Dodge", 23)
			bar(est, 2, evade, 116, 26)
			local dp =
				WarehouseCommon.pill("", string.format("%d%%", math.floor(math.clamp(evade, 0, 1) * 100 + 0.5)), 23)
			dp.LayoutOrder = 3
			dp.Parent = est
			label(est, 4, "@time", 25)
			local secs = math.floor(travel + 0.5)
			local tp = WarehouseCommon.pill("", string.format("%d:%02d", secs // 60, secs % 60), 23)
			tp.LayoutOrder = 5
			tp.Parent = est
			local go = Components.button({
				kind = if occupied then "disabled" else "gold",
				width = 240,
				icon = "▶",
				label = Words.go,
				name = "Go",
				glyph = "A",
				reason = if occupied then Words.great.occupied else nil,
				onClick = function()
					if busy or occupied then
						return
					end
					busy = true
					local r = Session.sendAndWait({ type = "Dispatch", partyIndex = p, dungeonId = dungeonId })
					busy = false
					if r and r.ok then
						PickMode.stop()
						HubState.selected = p
						api.close()
						task.delay(0.3, function()
							World3D.focusParty(p) -- 出た馬車へカメラを寄せる
						end)
					elseif r and r.error == "ADVENTURER_IN_REBIRTH" then
						Motion.alert(Words.reason.inRebirth) -- 黙って何も起きないのを防ぐ
					elseif r and r.error == "GREAT_OCCUPIED" then
						Motion.alert(Words.great.occupied) -- 1つの大型ダンジョンに1パーティまで（D-441 ⑦）
						render()
					else
						render()
					end
				end,
			})
			go.Parent = actions
		elseif mode == "map" then
			-- ② マップから：ボタンは Go だけ（D-282）。押すと待機のパーティの一覧を出す（D-272）
			local waiting = {}
			local states = {}
			for _, party in view.parties or {} do
				states[party.index] = HubState.status(view, party.index).state
				if states[party.index] == "waiting" and not joined[party.index] then
					local members = 0
					for _, uid in party.slots do
						if view.adventurers[uid] then
							members += 1
						end
					end
					table.insert(waiting, { index = party.index, members = members })
				end
			end
			local anyWaiting = #waiting > 0 and not occupied
			-- 待機中でも、みな出発済みなら「1パーティ1回まで」と言う（「全パーティが冒険中」と出て分からなかった）
			local onceEach = PartyStatus.goBlock(states, joined) == "onceEach"
			local go = Components.button({
				kind = if anyWaiting then "gold" else "disabled",
				width = 240,
				icon = "▶",
				label = Words.go,
				name = "Go",
				glyph = "A",
				reason = if occupied
					then Words.great.occupied
					elseif onceEach then Words.reason.onceEach
					else Words.reason.allOut, -- 待機中のパーティがいない（D-272 ②）
				blocked = { reason = if onceEach then "condition" else "busy", target = "dispatch" }, -- 計測（D-390）
				onClick = function()
					if anyWaiting then
						choosing = true
						render()
					end
				end,
			})
			go.Parent = actions
			-- 待機中のパーティの一覧（リーダーのアイコンと名前：D-272 ①・D-271 ③）
			if choosing and anyWaiting then
				local scrim: TextButton = new("TextButton", {
					Name = "PartyChooser",
					Text = "",
					AutoButtonColor = false,
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = C.scrim,
					BackgroundTransparency = 0.45,
					ZIndex = 40,
					Parent = body,
				})
				scrim.Activated:Connect(function()
					choosing = false
					render()
				end)
				local sheet, sc = Components.panel({
					size = UDim2.fromOffset(420, 120 + #waiting * 84),
					position = UDim2.fromScale(0.5, 0.5),
					anchor = Vector2.new(0.5, 0.5),
					title = Words.go,
				})
				sheet.ZIndex = 41
				sheet.Parent = scrim
				new("UIListLayout", {
					Padding = UDim.new(0, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
					Parent = sc,
				})
				for k, w in waiting do
					-- 押せる行：一段明るい木のカード（D-395）。中身は部品の面・縁より上（ZIndex 3 以上）
					local rowB = Components.skin("card", {
						name = "Party" .. w.index,
						size = UDim2.new(1, 0, 0, 74),
						button = true,
						material = "card",
						grain = 0.55,
					}) :: TextButton
					rowB.LayoutOrder = k
					rowB.ZIndex = 42
					rowB.Parent = sc
					local icon = PartyIcon.make(56)
					icon.Position = UDim2.fromOffset(10, 9)
					icon.ZIndex = 3
					icon.Parent = rowB
					PartyIcon.set(icon, view, w.index, "waiting")
					local nm = Components.text({
						text = PartyIcon.name(view, w.index),
						size = 25,
						color = C.inkLight,
						font = Tokens.font.display,
						xAlign = Enum.TextXAlignment.Left,
					})
					nm.ZIndex = 3
					-- 送り出しの目安（D-352）：右端の一番目立つ所。レイドは踏破の形がないので出さない
					local tag = if raidSlot or visitSlot
						then nil
						else ForecastTag.make(ForecastTag.grade(view, w.index, dungeonId, rareSlot ~= nil), 21)
					if tag then
						-- 名前（上）と人数（下・小さく）
						nm.AnchorPoint = Vector2.new(0, 0)
						nm.Position = UDim2.fromOffset(80, 8)
						-- 長い名前は右の札に重ならないよう … で切る
						nm.AutomaticSize = Enum.AutomaticSize.None
						nm.Size = UDim2.new(1, -(80 + 160), 0, 32) -- 160＝一番長い札（Hopeless）と右の余白
						nm.TextTruncate = Enum.TextTruncate.AtEnd
						nm.Parent = rowB
						local cnt =
							Components.text({ text = "", size = 19, color = C.bronzeHi, font = Tokens.font.bodyStrong })
						Components.setParts(cnt, { "@roster", tostring(w.members) })
						cnt.Name = "Members"
						cnt.AnchorPoint = Vector2.new(0, 1)
						cnt.Position = UDim2.new(0, 80, 1, -8)
						cnt.ZIndex = 3
						cnt.Parent = rowB
						tag.AnchorPoint = Vector2.new(1, 0.5)
						tag.Position = UDim2.new(1, -12, 0.5, 0)
						Components.zAll(tag, 44) -- 下地の部品は一段下（D-395）
						tag.ZIndex = 43
						tag.Parent = rowB
					else
						nm.AnchorPoint = Vector2.new(0, 0.5)
						nm.Position = UDim2.new(0, 80, 0.5, 0)
						nm.Parent = rowB
						local cnt = WarehouseCommon.pill("@roster", tostring(w.members), 21)
						cnt.AnchorPoint = Vector2.new(1, 0.5)
						cnt.Position = UDim2.new(1, -12, 0.5, 0)
						cnt.ZIndex = 3
						cnt.Parent = rowB
					end
					rowB.Activated:Connect(function()
						if busy then
							return
						end
						busy = true
						local r = Session.sendAndWait(
							if eventSlot
								then { type = "DispatchEvent", partyIndex = w.index, eventSlot = eventSlot }
								else { type = "Dispatch", partyIndex = w.index, dungeonId = dungeonId }
						)
						busy = false
						choosing = false
						if r and r.error == "GREAT_OCCUPIED" then
							Motion.alert(Words.great.occupied) -- 1つの大型ダンジョンに1パーティまで（D-441 ⑦）
						end
						if r and r.ok then
							HubState.selected = w.index
							api.close()
							task.delay(0.3, function()
								World3D.focusParty(w.index) -- 出た馬車へカメラを寄せる
							end)
						else
							render()
						end
					end)
				end
			end
		else
			-- ③ 未解放：絵の上に「鍵 → 前のダンジョン（踏破の印）」。踏破の無料の解放は残す（D-279）
			local prevId = d.unlockAfterClear
			local prev = if prevId then master.dungeons[prevId] else nil
			local cond: Frame = new("Frame", {
				Name = "Condition",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, 0, 0, 66),
				BackgroundTransparency = 1,
				ZIndex = art.ZIndex + 4,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 16),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = art,
			})
			local function raise(g: GuiObject)
				g.ZIndex = art.ZIndex + 5
				Components.zAll(g, art.ZIndex + 6) -- 下地の部品は一段下（D-395）
			end
			raise(label(cond, 1, "@locked", 48, C.inkLight))
			if prev then
				raise(label(cond, 2, "→", 30, C.inkLight))
				local circle = WarehouseCommon.pill("✓", roman(prev), 23)
				circle.LayoutOrder = 3
				circle.Parent = cond
				raise(circle)
			end
			-- 金の Unlock と金額（D-279）。前のダンジョンが解放済みで、ゴールドが足りるときだけ押せる
			local price = (d :: any).unlockGold :: number?
			if price then
				local prevOpen = prevId == nil or (view.unlockedDungeons and view.unlockedDungeons[prevId] == true)
				local enough = (view.gold or 0) >= price
				local can = prevOpen and enough
				local unlockBtn = Components.button({
					kind = if can then "gold" else "disabled",
					width = 300,
					icon = "@locked",
					label = Words.unlock,
					cost = HubState.formatNumber(price),
					name = "Unlock",
					glyph = "A",
					reason = if not prevOpen then Words.reason.prevLocked else Words.reason.notEnoughGold,
					blocked = { reason = if not prevOpen then "condition" else "gold", target = "unlock" }, -- 計測（D-390）
					onClick = function()
						if busy then
							return
						end
						busy = true
						local r = Session.sendAndWait({ type = "UnlockDungeon", dungeonId = dungeonId })
						busy = false
						if r and r.ok then
							render() -- 解放済みの形（② の Go）で作り直す
							-- 解放のハンコ（D-269）。絵の上に押して、少し見せたら消す
							local stamp = Motion.stamp(fx, Words.unlocked, C.okGreen, 170)
							task.delay(Motion.T.bubble, function()
								stamp:Destroy()
							end)
							return
						end
						local why = if r and r.error == "NOT_ENOUGH_GOLD"
							then Words.reason.notEnoughGold
							elseif r and r.error == "DUNGEON_PREV_LOCKED" then Words.reason.prevLocked
							else nil
						-- DUNGEON_ALREADY_UNLOCKED などは作り直せば解放済みの形になる
						render()
						if why then
							local b = body:FindFirstChild("Unlock", true)
							local face = if b then b:FindFirstChild("Face") else nil
							if face and face:IsA("GuiObject") then
								Motion.reason(face, why)
							end
						end
					end,
				})
				unlockBtn.Parent = actions
			end
		end
	end

	-- 面の中身が変わるもの（解放・ゴールド・待機のパーティ・選んだパーティのメンバー）が変わったときだけ作り直す。
	-- 毎回作り直すと中の絵の読み込みがちらつくため
	local function keyOf(view: any): string
		local parts = {
			tostring(view.unlockedDungeons and view.unlockedDungeons[dungeonId]),
			if rareSlot then table.concat(Game.query.rareDungeon(view, rareSlot, master).joined, ",") else "",
			if raidSlot
					and view.raid
					and view.raid.eventSlot == raidSlot
				then table.concat(view.raid.parties or {}, ",") .. ":" .. tostring(view.raid.damage)
				else tostring(raidQuery ~= nil),
			tostring(merchantQuery ~= nil),
			tostring(view.unlockedDungeons and d and d.unlockAfterClear and view.unlockedDungeons[d.unlockAfterClear]),
			tostring(view.gold),
			tostring(PickMode.partyIndex),
		}
		for _, party in view.parties or {} do
			table.insert(parts, HubState.status(view, party.index).state .. ":" .. table.concat(party.slots, ","))
		end
		return table.concat(parts, "|")
	end
	local lastKey = ""
	render()
	if Session.view then
		lastKey = keyOf(Session.view)
	end
	local conn = Session.changed:connect(function(view: any)
		if busy or view == nil then
			return
		end
		local key = keyOf(view)
		if key ~= lastKey then
			lastKey = key
			render()
		end
	end)
	-- レアダンジョン：左上の時計を書き換え、締め切ったら閉じる（D-307）
	local alive = true
	if raidSlot then
		task.spawn(function()
			raidQuery = Session.query({ kind = "raid", eventSlot = raidSlot })
			if alive and not busy then
				render()
				if Session.view then
					lastKey = keyOf(Session.view)
				end
			end
		end)
	end
	if merchantSlot then
		task.spawn(function()
			merchantQuery = Session.query({ kind = "merchant", eventSlot = merchantSlot }) or {}
			if alive and not busy then
				render()
				if Session.view then
					lastKey = keyOf(Session.view)
				end
			end
		end)
	end
	-- 商人・鍛冶屋がまだパーティを待っているか（送ったら向かっている・着いているに変わる：D-274）
	local function visitWaiting(view: any): boolean
		local presence = if smithSlot then Game.query.smithPresence else Game.query.merchantPresence
		for _, p in presence(view, Session.now(), master) do
			if p.eventSlot == visitSlot and p.phase == "open" then
				return true
			end
		end
		return false
	end
	if eventSlot then
		task.spawn(function()
			while alive do
				local view = Session.view
				local cur = if view then Game.query.mapEvent(Session.now(), master, view).current else nil
				if
					cur == nil
					or not cur.open
					or cur.kind ~= eventKind
					or cur.eventSlot ~= eventSlot
					or (visitSlot and not visitWaiting(view))
				then
					api.close()
					return
				end
				local timer = body:FindFirstChild("Timer", true)
				if timer then
					local labels = {}
					for _, c in (timer:FindFirstChild("Row") or timer):GetChildren() do -- 札の中の列（D-395）
						if c:IsA("TextLabel") then
							table.insert(labels, c)
						end
					end
					local left = math.max(0, math.ceil(cur.closesIn or 0))
					local lbl = labels[2]
					if lbl then
						lbl.Text = string.format("%s %d:%02d", Loc.src(Words.leavesIn), left // 60, left % 60)
						lbl.TextColor3 = if left <= master.K.mapEventEndingSeconds then C.warn else C.inkLight
					end
				end
				task.wait(0.25)
			end
		end)
	end
	return {
		frame = frame,
		scrim = 0.5, -- 後ろの暗幕は 50%（D-225 ③）
		passThrough = true, -- 開いたままでも 3D マップのカメラを動かせる（D-270）
		destroy = function()
			alive = false
			conn.disconnect()
			World3D.clearSelectedDungeon(dungeonId)
		end,
	}
end

Nav.register("DungeonPanel", build)

return {}
