--!strict
-- ダンジョンの中の探索の面（S-11 の作り直し：D-336。配置は D-394）。パーティの面（PartyPanel）が、フロアにいる間だけこの面に切り替える。
--   - 幅の広い羊皮紙の面（一覧の右から、右下の Chests の手前まで）。上にダンジョンの背景（レアダンジョン・レイドは専用の背景）と敵を大きく。
--   - 背景の上：左上に帰るまでの残り、上の真ん中にフロアの道のり（戦闘は出会った敵の顔・まだなら戦闘の印、イベントは？／通ったら中身の印、最後はボスの顔）、
--     右上に確保した宝箱の数、左に敵（右を向くよう左右反転）とその足もとに名前と HP の棒（数字なし：D-236 ①）、
--     右下にメンバーの顔・名前・HP の棒（先頭＝並びの左の人が敵にいちばん近い）。
--   - 宝箱は上から宝箱の絵が落ちてきて弾み、右上の数へ飛ぶ（共通の絵。レアリティは見せない：D-087）。
--     宝箱を増やす効果（日替わり・専用ギフト・レアダンジョン）で増えた箱も一緒に落ち、数に入るときに「Bonus +N」が浮かび、
--     ログに効果の名前と増えた数の行が出る（D-471）。
--     罠・回復の泉は床に馴染む絵（Images.events）、道具はその絵。
--   - 背景の下にテキストのログ（新しい行が下、古い行は薄く）。
--   - 下の右に小さな Auto Repeat のスイッチだけ（使えない Edit Party は出さない）。
--   - 演出（D-336 ⑦）：攻撃した人の顔が踏み込む／敵は揺れて赤く光り衝撃の絵とダメージの数字（D-249 ③。マイナスは付けない）／会心は大きな黄色と画面の揺れ／
--     敵の攻撃は敵が踏み込み、狙われた人の顔が揺れて赤く光る／回復は緑の数字と光／敵を倒したら光って消える。

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Chest = require("@game/ReplicatedStorage/Core/Chest")
local Art = require("../../ui/Art")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Motion = require("../../ui/Motion")
local Portrait = require("../../ui/Portrait")
local Replay = require("../../party/Replay")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local T = Tokens.text
local new = Create.new
local CHILDREN = Create.Children
local W = Words.explore

local ExploreView = {}

-- ログのダメージの数字だけ色を変える（与えたダメージ＝numHi、受けたダメージ＝warn）。
-- 語の型（Words.explore）の %d を色の付いた太字に置き換えた型を作り、ログは RichText で出す
local function tagged(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}"><b>{text}</b></font>`
end
-- 型は今の言語のもの（{1}{2} 入り：D-437）。英語の型で %d だった番号に色を付ける
local function colorNumber(path: string, color: Color3): string
	local template, numbers = Loc.wordsTemplate("explore." .. path)
	return (
		string.gsub(template, "{(%d+)}", function(d: string)
			return if numbers[tonumber(d) :: number] then tagged("{" .. d .. "}", color) else nil
		end)
	)
end
local LOG_W: any = nil
local function logWords(): any
	if LOG_W then
		return LOG_W
	end
	local w = {} :: any
	for k, v in W do
		if type(v) == "string" then
			w[k] = (Loc.wordsTemplate("explore." .. k))
		end
	end
	w.hits = colorNumber("hits", C.numHi)
	w.again = colorNumber("again", C.numHi)
	do
		-- 会心は数字に加えて「Critical!」の語も同じ色に（行全体の色はほかの行と同じ）
		local crit = colorNumber("crit", C.numHi)
		local critical = Loc.words("explore.critical")
		local a, b = string.find(crit, critical, 1, true)
		if a and b then
			crit = string.sub(crit, 1, a - 1) .. tagged(critical, C.numHi) .. string.sub(crit, b + 1)
		end
		w.crit = crit
	end
	w.monsterHits = colorNumber("monsterHits", C.warnDark) -- 暗い地の上の赤（warn は明るい地用）
	w.trap = colorNumber("trap", C.warnDark)
	LOG_W = w
	return w
end

-- RichText に入れる名前の記号を消す（名前に < > & があってもタグが壊れないように）
local function plainName(s: string): string
	return (string.gsub(s, "[<>&]", ""))
end
-- 宝箱を増やす効果の名前（D-471）：専用ギフトはギフト名、日替わりの特性は Daily Bonus、レアダンジョンは Rare Dungeon
local function bonusName(b: any): string
	if b.kind == "party" then
		local g = if b.giftId then master.gifts[b.giftId] else nil
		return plainName(if g then Loc.src(g.nameEn or g.name) else (b.giftId or ""))
	elseif b.kind == "trait" then
		return Loc.words("explore.dailyBonus")
	end
	return Loc.words("rareDungeon")
end

local function plainNames(names: { string }): { string }
	local out = {}
	for i, n in names do
		out[i] = plainName(n)
	end
	return out
end

local PANEL_W = 920 - 8 - Tokens.spacing.sidePanelX -- 一覧の右（D-354）から、右下の Chests（x 920）の手前まで
local SCENE_H = 300
local LOG_LINES = 4
local CARD_W = 80
local CARD_H = 102
local FACE = 60
local MONSTER = 200
-- フロアの道のりの印の直径（戦闘・イベント・ボス）と、印のあいだの線の長さ
local NODE = { battle = 26, event = 16, boss = 34, gap = 4 }
-- 通ったイベントのフロアの印（罠・回復の泉・道具）
local EVENT_ICON: { [string]: string } = { trap = "@warning", fountain = "@stat_hp", item = "@ticket" }

-- 演出の秒（画面の動きの値。ゲームの数値ではない）
local FX = {
	step = 0.16, -- 1ターンの中の行動の間
	monsterAt = 0.5, -- 敵の攻撃の始まり（1ターン 1 秒の中）
	shake = 0.25,
	fall = 0.55,
	shot = 0.2, -- 魔法の弾が飛ぶ秒
	propWait = 1.5, -- 罠・泉の絵の読み込みを待つ上限
	propIn = 0.35, -- 罠・泉の絵が出てくる秒
	propAct = 0.3, -- 絵が働いてから HP が増減するまで
	floor = 0.9, -- 宝箱が落ちる床の高さ（舞台の高さの割合）。どの背景も床は 0.8〜1.0（奥の壁の根もとは 0.66 あたり）
}

-- 演出の色（エフェクトの絵は白1色。ImageColor3 で塗る）
local FXC = {
	magic = Tokens.color.statMagDark,
	heal = Tokens.color.okGreen,
	leech = Color3.fromRGB(255, 110, 130),
	enemyMagic = Color3.fromRGB(190, 90, 255),
}

export type Info = { names: { string }, slots: { number }, maxHp: { number }, uids: { string } }

local function tween(
	o: Instance,
	t: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local tw =
		TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function label(text: string, size: number, color: Color3, font: Font?, stroke: boolean?): TextLabel
	return Components.text({ text = text, size = size, color = color, font = font, stroke = stroke })
end

-- 背景の上の丸札（時計・宝箱の数）。外の枠に丸札の下地、中の列（Row）に中身を並べる（D-395。並べる枠には下地を敷けない）。
-- 戻り値：札（位置・弾む動き）と、中身を入れる列
local function chipFrame(
	name: string,
	pos: UDim2,
	anchor: Vector2,
	h: number,
	padRight: number,
	padLeft: number,
	gap: number
): (Frame, Frame)
	local outer: Frame = new("Frame", {
		Name = name,
		AnchorPoint = anchor,
		Position = pos,
		Size = UDim2.fromOffset(0, h),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
	})
	local row: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, h),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 21,
		[CHILDREN] = {
			Components.padding(0, padRight, 0, padLeft),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = outer,
	})
	Components.backdrop(outer, "pill", { material = "tag" })
	return outer, row
end

-- 揺らす：元の位置を覚えておき、小刻みに動かしてから戻す
local function shake(g: GuiObject, amp: number, dur: number)
	if Motion.reduced() then
		amp *= 0.4
	end
	local base = g:GetAttribute("BasePos") :: UDim2?
	if base == nil then
		base = g.Position
		g:SetAttribute("BasePos", base)
	end
	local b = base :: UDim2
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t >= dur or g.Parent == nil then
			conn:Disconnect()
			g.Position = b
			return
		end
		local k = amp * (1 - t / dur)
		g.Position = b + UDim2.fromOffset(math.random(-100, 100) / 100 * k, math.random(-100, 100) / 100 * k)
	end)
end

-- 踏み込む：dx・dy だけ出て戻る
local function lunge(g: GuiObject, dx: number, dy: number)
	local base = g:GetAttribute("BasePos") :: UDim2?
	if base == nil then
		base = g.Position
		g:SetAttribute("BasePos", base)
	end
	local b = base :: UDim2
	local out = tween(g, 0.1, { Position = b + UDim2.fromOffset(dx, dy) })
	out.Completed:Once(function()
		tween(g, 0.18, { Position = b }, Enum.EasingStyle.Back)
	end)
end

-- 数字（ダメージは「12」のようにマイナスを付けない。回復は「+12」）が上へ浮かんで消える
local function pop(parent: GuiObject, text: string, color: Color3, size: number, yScale: number?)
	local t = label(text, size, color, Tokens.font.display, true)
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.new(0.5, math.random(-14, 14), yScale or 0, 10) -- 敵は体の真ん中あたりから（上の縁で切れないよう）
	t.ZIndex = 40
	t.Parent = parent
	local s = new("UIScale", { Scale = 1.6, Parent = t })
	tween(s, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	local tw = tween(t, 0.9, { Position = t.Position - UDim2.fromOffset(0, 44), TextTransparency = 1 })
	local st = t:FindFirstChildOfClass("UIStroke")
	if st then
		tween(st, 0.9, { Transparency = 1 })
	end
	tw.Completed:Once(function()
		t:Destroy()
	end)
end

-- エフェクトの絵がはじけて消える
local function burst(parent: GuiObject, key: string, color: Color3, from: number, to: number, dur: number)
	local img = Art.fx(key)
	if img == nil then
		return
	end
	local g: ImageLabel = new("ImageLabel", {
		Name = "Fx",
		Image = img,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(from, from),
		Rotation = math.random(0, 359),
		ZIndex = 35,
		Parent = parent,
	})
	local tw = tween(g, dur, { Size = UDim2.fromOffset(to, to), ImageTransparency = 1 })
	tw.Completed:Once(function()
		g:Destroy()
	end)
end

-- 赤く光る（敵は絵の色、メンバーは上に重ねた赤い面）
local function redFlash(img: ImageLabel)
	img.ImageColor3 = Color3.fromRGB(255, 90, 90)
	tween(img, 0.3, { ImageColor3 = Color3.new(1, 1, 1) })
end

-- エフェクトの絵を1枚置く（消すのは呼び出し側の動き）
local function fxImage(parent: GuiObject, key: string, color: Color3, size: Vector2, z: number): ImageLabel?
	local img = Art.fx(key)
	if img == nil then
		return nil
	end
	return new("ImageLabel", {
		Name = "Fx",
		Image = img,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		ZIndex = z,
		Parent = parent,
	})
end

local function fadeOut(g: GuiObject?, dur: number, props: { [string]: any }?)
	if g == nil then
		return
	end
	local p = props or {}
	p.ImageTransparency = 1
	tween(g, dur, p).Completed:Once(function()
		g:Destroy()
	end)
end

-- 斬撃：横一文字の光（streak）が rot の向きに一瞬で伸びて細く消える
local function slash(parent: GuiObject, color: Color3, rot: number, len: number)
	local g = fxImage(parent, "streak", color, Vector2.new(len * 0.2, len * 0.6), 37)
	if g == nil then
		return
	end
	g.Rotation = rot
	g.Position = UDim2.fromScale(0.5, 0.45)
	tween(g, 0.08, { Size = UDim2.fromOffset(len, len * 0.6) }).Completed:Once(function()
		fadeOut(g, 0.2, { Size = UDim2.fromOffset(len * 1.15, len * 0.15) })
	end)
end

-- 輪が広がって消える（衝撃波）
local function ring(parent: GuiObject, color: Color3, from: number, to: number, dur: number, z: number?)
	local g = fxImage(parent, "ring", color, Vector2.new(from, from), z or 36)
	fadeOut(g, dur, { Size = UDim2.fromOffset(to, to) })
end

-- 光の粒（羽・光）が下から浮かんで消える
local function rise(parent: GuiObject, key: string, color: Color3, n: number)
	for k = 1, n do
		task.delay((k - 1) * 0.07, function()
			if parent.Parent == nil then
				return
			end
			local s = math.random(18, 30)
			local g = fxImage(parent, key, color, Vector2.new(s, s), 38)
			if g == nil then
				return
			end
			local x = math.random(15, 85) / 100
			g.Position = UDim2.fromScale(x, 0.95)
			g.Rotation = math.random(-30, 30)
			fadeOut(g, 0.8, { Position = UDim2.fromScale(x + math.random(-10, 10) / 100, 0.05) })
		end)
	end
end

-- 探索で出る敵の絵・背景・エフェクトを先に読み込む（敵が出る前に倒してしまい、絵が間に合わないのを防ぐ）。
-- 遠征を初めて見たとき（行きの道の間）に1回呼ぶ
local preloaded: { [string]: boolean } = {}
function ExploreView.preload(e: any)
	if e == nil or e.log == nil or preloaded[e.uid] then
		return
	end
	preloaded[e.uid] = true
	local list, seen = {}, {}
	local function add(id: string?)
		if id and id ~= "" and not seen[id] then
			seen[id] = true
			table.insert(list, id)
		end
	end
	for _, f in e.log.floors do
		add(Art.monster(f.monsterId))
	end
	add(Art.background(e.dungeonId))
	add(Art.event("trap"))
	add(Art.event("fountain"))
	add(Art.item("itm_slot_ticket"))
	for _, key in
		{
			"impact",
			"streak",
			"orb",
			"sparkle",
			"ring",
			"rune",
			"rays",
			"crack",
			"speed",
			"beam",
			"feather",
			"flare",
			"smoke",
		}
	do
		add(Art.fx(key))
	end
	Art.preload(list)
end

function ExploreView.new(parent: Frame, args: { band: number, title: string, onClose: () -> (), onRepeat: () -> () })
	local self: any = {}
	local panel, content = Components.panel({
		size = UDim2.fromOffset(PANEL_W, 720 - 24 - (args.band + 24)),
		position = UDim2.fromOffset(Tokens.spacing.sidePanelX, args.band + 24),
		title = args.title,
	})
	panel.Name = "ExplorePanel"
	panel.Parent = parent
	local close = Components.closeButton(args.onClose)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.fromOffset(Tokens.spacing.sidePanelX + PANEL_W - 12, args.band + 24 + 12)
	close.Parent = parent

	-- 背景の枠
	local scene: Frame = new("Frame", {
		Name = "Scene",
		Size = UDim2.new(1, 0, 0, SCENE_H),
		BackgroundColor3 = C.ch05,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(8) },
		Parent = content,
	})
	-- 背景の縁は溝の部品の縁だけを重ねる（面は敷かない。内側の影が絵の縁にかかる：D-395）。札・数字より下
	local sceneRim = Components.skin("well", { name = "Rim" })
	sceneRim.ZIndex = 19
	sceneRim.Parent = scene
	-- 揺らすための舞台（背景から下の物を全部載せる）
	local stage: Frame = new("Frame", {
		Name = "Stage",
		AnchorPoint = Vector2.new(0.5, 0.5), -- 会心で寄るとき、真ん中を中心に大きくする
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = scene,
	})
	local bg: ImageLabel = new("ImageLabel", {
		Name = "Bg",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 24, 1, 24), -- 揺れても端が見えないよう少し大きく
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 1,
		Parent = stage,
	})
	-- 下を暗くしてメンバーの札を読めるように
	new("Frame", {
		Name = "Shade",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.55),
		BackgroundColor3 = C.ch05,
		ZIndex = 2,
		[CHILDREN] = {
			new("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
		},
		Parent = stage,
	})
	-- 敵（左。絵は中の Img。揺れ・踏み込みは Img を動かす）。足もとに名前と HP の棒を置くので少し上げる
	local monHolder: Frame = new("Frame", {
		Name = "Monster",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -48),
		Size = UDim2.fromOffset(MONSTER, MONSTER),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Visible = false,
		Parent = stage,
	})
	local monImg: ImageLabel = new("ImageLabel", {
		Name = "Img",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 6,
		Parent = monHolder,
	})
	Art.flipMonster(monImg, true) -- 絵は左を向いているので、右のメンバーへ向ける
	-- 敵の名前と HP の棒（敵の足もと。顔に重ならない）
	local monInfo: Frame = new("Frame", {
		Name = "MonsterInfo",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -10),
		Size = UDim2.fromOffset(MONSTER, 50),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Visible = false,
		Parent = scene,
	})
	local nameRow: Frame = new("Frame", {
		Name = "NameRow",
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		ZIndex = 21,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = monInfo,
	})
	local monName = label("", T.label, C.inkLight, Tokens.font.display, true)
	monName.LayoutOrder = 1
	monName.ZIndex = 21
	monName.Parent = nameRow
	-- 最後のフロアの敵には「Boss」の札
	local bossTag: Frame = new("Frame", {
		Name = "BossTag",
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.warnDark,
		LayoutOrder = 2,
		ZIndex = 21,
		Visible = false,
		[CHILDREN] = { Components.corner(11), Components.padding(0, 10, 0, 10) },
		Parent = nameRow,
	})
	local bossWord = label(Words.boss, T.caption, C.inkWhite, Tokens.font.bodyStrong)
	bossWord.Size = UDim2.fromScale(0, 1)
	bossWord.AutomaticSize = Enum.AutomaticSize.X
	bossWord.ZIndex = 22
	bossWord.Parent = bossTag
	local monTrack: Frame = new("Frame", {
		Name = "Hp",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 30, 1, -4),
		Size = UDim2.new(1, -30, 0, 14),
		BackgroundColor3 = C.ch05,
		ZIndex = 21,
		[CHILDREN] = { Components.corner(6), Components.stroke(C.ch16, 2) },
		Parent = monInfo,
	})
	local hpWord = label("HP", T.caption, C.inkLight, Tokens.font.number, true)
	hpWord.AnchorPoint = Vector2.new(1, 0.5)
	hpWord.Position = UDim2.new(0, -6, 0.5, 0)
	hpWord.ZIndex = 22
	hpWord.Parent = monTrack
	local monFill: Frame = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.warn,
		ZIndex = 22,
		[CHILDREN] = { Components.corner(6) },
		Parent = monTrack,
	})
	-- イベントの絵（罠・泉・道具）
	local prop: ImageLabel = new("ImageLabel", {
		Name = "Prop",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.22, 0, 1, -24),
		Size = UDim2.fromOffset(190, 190),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Visible = false,
		Parent = stage,
	})
	-- 左上の帰るまでの残り（Back in）は外した：深いダンジョンでフロアの道のりが長くなり重なるため（帰るまでの残りはパーティの一覧で見られる）
	-- 右上：確保した宝箱
	local chestChip, chestRow = chipFrame("Chests", UDim2.new(1, -10, 0, 10), Vector2.new(1, 0), 44, 14, 6, 6)
	chestChip.Parent = scene
	local chestPic: ImageLabel = new("ImageLabel", {
		Name = "Pic",
		Image = Art.chest(1, false) or "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(36, 36),
		ScaleType = Enum.ScaleType.Fit,
		LayoutOrder = 1,
		ZIndex = 21,
		Parent = chestRow,
	})
	local chestN = label("0", T.label, C.numHi, Tokens.font.number)
	chestN.LayoutOrder = 2
	chestN.ZIndex = 21
	chestN.Parent = chestRow
	-- 上の真ん中：フロアの道のり（時計・宝箱の札と高さをそろえる）
	local marks: Frame = new("Frame", {
		Name = "Floors",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 30),
		Size = UDim2.fromOffset(0, NODE.boss),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 0),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = scene,
	})
	-- 右下：メンバーの札（並びの左＝先頭が、左の敵にいちばん近い）
	local party: Frame = new("Frame", {
		Name = "Party",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -10),
		Size = UDim2.fromOffset(0, CARD_H),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 10,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = stage,
	})

	-- テキストのログ
	-- 外の枠に溝の下地（D-395）、中の列に行を並べる（並べる枠には下地を敷けないため）
	local logOuter = Components.skin("well", {
		name = "Log",
		position = UDim2.fromOffset(0, SCENE_H + 10),
		size = UDim2.new(1, 0, 1, -(SCENE_H + 10) - 64),
		material = "well",
	})
	logOuter.Parent = content
	local logBox: Frame = new("Frame", {
		Name = "Lines",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 3,
		[CHILDREN] = {
			Components.padding(8, 16, 8, 16),
			new("UIListLayout", {
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = logOuter,
	})
	local logOrder = 0
	local function addLog(text: string, color: Color3?)
		logOrder += 1
		-- 表から組み立て済みの文。部品を作るときの Source 引き（Create → Loc.src）に通さず、あとから入れる
		local l = label("", T.caption, color or C.inkLight, Tokens.font.body)
		l.AutomaticSize = Enum.AutomaticSize.None
		l.Size = UDim2.new(1, 0, 0, 24)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.RichText = true -- ダメージの数字だけ色を変える（LOG_W）
		Loc.set(l, text) -- 表から引いた文（D-437）。AutoLocalize も切る
		l.LayoutOrder = logOrder
		l.TextTransparency = 1
		l.Parent = logBox
		tween(l, 0.2, { TextTransparency = 0 })
		local lines = {}
		for _, c in logBox:GetChildren() do
			if c:IsA("TextLabel") then
				table.insert(lines, c)
			end
		end
		table.sort(lines, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		for i, c in lines do
			if i > LOG_LINES then
				c:Destroy()
			elseif i > 1 then
				c.TextTransparency = math.min(0.65, (i - 1) * 0.22) -- 古い行は薄く
			end
		end
	end

	-- 小さな Auto Repeat のスイッチ（D-336 ⑥）
	local repeatHolder: Frame = new("Frame", {
		Name = "RepeatHolder",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(200, 56),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local repeatOn: boolean? = nil
	local function setRepeat(on: boolean)
		if repeatOn == on then
			return
		end
		repeatOn = on
		repeatHolder:ClearAllChildren()
		local sw = Components.switchButton({
			on = on,
			width = 200,
			height = 48,
			label = Words.autoRepeat,
			name = "Repeat",
			onClick = args.onRepeat,
		})
		sw.AnchorPoint = Vector2.new(1, 1)
		sw.Position = UDim2.fromScale(1, 1)
		sw.Parent = repeatHolder
	end

	-- メンバーの札を作る
	local cards: { { root: Frame, body: Frame, face: Frame, red: Frame, fill: Frame, name: TextLabel, magic: boolean } } =
		{}
	local function buildCards(view: any, info: Info)
		party:ClearAllChildren()
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = party,
		})
		table.clear(cards)
		for i, uid in info.uids do
			local adv = view.adventurers[uid]
			local root: Frame = new("Frame", {
				Name = "Member" .. i,
				LayoutOrder = i,
				Size = UDim2.fromOffset(CARD_W, CARD_H),
				BackgroundTransparency = 1,
				ZIndex = 10,
				Parent = party,
			})
			local body: Frame = new("Frame", {
				Name = "Body",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 10,
				Parent = root,
			})
			local face: Frame = new("Frame", {
				Name = "Face",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromOffset(FACE, FACE),
				BackgroundColor3 = C.ch50,
				ZIndex = 11,
				[CHILDREN] = { Components.corner(FACE / 2), Components.stroke(C.bronze, 3) },
				Parent = body,
			})
			if adv then
				Portrait.fill(face, adv.appearanceId)
			end
			local red: Frame = new("Frame", {
				Name = "Red",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = C.dangerRed,
				BackgroundTransparency = 1,
				ZIndex = 14,
				[CHILDREN] = { Components.corner(FACE / 2) },
				Parent = face,
			})
			local nm = Loc.off(label(info.names[i] or "", T.caption, C.inkLight, Tokens.font.bodyStrong, true))
			nm.AutomaticSize = Enum.AutomaticSize.None
			nm.Size = UDim2.new(1, 0, 0, 22)
			nm.Position = UDim2.fromOffset(0, FACE + 3)
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.ZIndex = 12
			nm.Parent = body
			local track: Frame = new("Frame", {
				Name = "Hp",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, FACE + 28),
				Size = UDim2.new(1, -8, 0, 12),
				BackgroundColor3 = C.barTrack,
				ZIndex = 12,
				[CHILDREN] = { Components.corner(6), Components.stroke(C.ch05, 2) },
				Parent = body,
			})
			local fill: Frame = new("Frame", {
				Name = "Fill",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = C.statHp,
				ZIndex = 13,
				[CHILDREN] = { Components.corner(6) },
				Parent = track,
			})
			local job = if adv then master.jobs[adv.jobId] else nil
			table.insert(cards, {
				root = root,
				body = body,
				face = face,
				red = red,
				fill = fill,
				name = nm,
				magic = job ~= nil and job.attackType == "magic",
			})
		end
	end

	local function setHp(i: number, hp: number, maxHp: number, animate: boolean)
		local c = cards[i]
		if c == nil then
			return
		end
		local r = math.clamp(hp / math.max(1, maxHp), 0, 1)
		local size = UDim2.fromScale(r, 1)
		if animate then
			tween(c.fill, 0.3, { Size = size })
		else
			c.fill.Size = size
		end
		c.fill.BackgroundColor3 = if r < 0.3 then C.dangerRed else C.statHp
		local down = hp <= 0
		local bust = c.face:FindFirstChild("Bust") :: ImageLabel?
		if bust then
			bust.ImageTransparency = if down then 0.6 else 0
		end
		c.name.TextTransparency = if down then 0.5 else 0
	end

	-- 宝箱が上から落ちてきて弾み、右上の数へ飛ぶ
	local shownChests = 0
	local function dropChest(delay: number, onLanded: () -> ())
		task.delay(delay, function()
			if scene.Parent == nil then
				return
			end
			local x = 0.22 + math.random(-6, 6) / 100 -- 左の空いた床（敵の立つ所。右はメンバーの札）
			-- 床の影：落ちてくるにつれて濃く大きく（床に着いたと分かるように）
			local shadow: Frame = new("Frame", {
				Name = "ChestShadow",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(x, 0, FX.floor, -4),
				Size = UDim2.fromOffset(30, 8),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BackgroundTransparency = 1,
				ZIndex = 24,
				[CHILDREN] = { Components.corner(40) },
				Parent = stage,
			})
			tween(shadow, FX.fall * 0.6, { Size = UDim2.fromOffset(88, 20), BackgroundTransparency = 0.45 })
			local g: ImageLabel = new("ImageLabel", {
				Name = "FallingChest",
				Image = Art.chest(1, false) or "",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(x, 0, 0, -10),
				Size = UDim2.fromOffset(96, 96),
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 25,
				Parent = stage,
			})
			local fall = tween(
				g,
				FX.fall,
				{ Position = UDim2.fromScale(x, FX.floor) },
				Enum.EasingStyle.Bounce,
				Enum.EasingDirection.Out
			)
			-- 床に当たった瞬間（Bounce の最初の着地は全体の約 36%）に土ぼこり
			task.delay(FX.fall * 0.36, function()
				if g.Parent == nil then
					return
				end
				Sfx.play("explore_chest_land")
				for k = -1, 1, 2 do
					local d = fxImage(stage, "smoke", C.inkLight, Vector2.new(40, 30), 23)
					if d then
						d.Position = UDim2.new(x, k * 20, FX.floor, -10)
						d.ImageTransparency = 0.35
						fadeOut(
							d,
							0.5,
							{ Position = UDim2.new(x, k * 60, FX.floor, -22), Size = UDim2.fromOffset(90, 60) }
						)
					end
				end
			end)
			fall.Completed:Once(function()
				burst(g, "sparkle", C.rewardGlow, 40, 160, 0.4)
				task.delay(0.35, function()
					tween(shadow, 0.2, { BackgroundTransparency = 1 }).Completed:Once(function()
						shadow:Destroy()
					end)
					if g.Parent == nil then
						return
					end
					Motion.fly({
						from = g,
						to = chestPic,
						visual = g,
						size = 96,
						endSize = 36,
						arc = 60,
						onArrive = onLanded,
					})
				end)
			end)
		end)
	end

	-- 状態の覚え（変わったときだけ演出する）
	local curUid: string? = nil
	local lastFloor: number? = nil
	local lastTurnKey = ""
	local lastHp: { number } = {}
	local defeated = false
	-- フロアの道のり：奇数のフロアは戦闘（出会った敵の顔。まだなら戦闘の印）、偶数はイベント（まだなら？、通ったら罠・泉・道具の印）、最後はボス（顔）。
	-- 通ったフロアは銅色、今のフロアは金色で少し大きく、これからのフロアは暗く（D-001：戦闘とイベントが交互、最後はボス）
	local function floorMarks(total: number, cur: number, log: any)
		for _, c in marks:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local floors = if log and log.floors then log.floors else {}
		for f = 1, total do
			local boss = f == total
			local battle = boss or f % 2 == 1
			local state = if f < cur then "past" elseif f == cur then "now" else "next"
			if f > 1 then
				new("Frame", {
					Name = "Line" .. f,
					LayoutOrder = f * 2 - 1,
					Size = UDim2.fromOffset(NODE.gap, 3),
					BackgroundColor3 = if f <= cur then C.bronze else C.ch16,
					BorderSizePixel = 0,
					ZIndex = 20,
					Parent = marks,
				})
			end
			local size = if boss then NODE.boss elseif battle then NODE.battle else NODE.event
			local node: Frame = new("Frame", {
				Name = "F" .. f,
				LayoutOrder = f * 2,
				Size = UDim2.fromOffset(size, size),
				BackgroundColor3 = if state == "past" then C.bronze elseif state == "now" then C.numHi else C.ch10,
				ZIndex = 21,
				[CHILDREN] = {
					Components.corner(size / 2),
					Components.stroke(if state == "now" then C.inkWhite else C.ch05, 2),
				},
				Parent = marks,
			})
			if state == "now" then
				new("UIScale", { Scale = 1.2, Parent = node })
			end
			local entry = floors[f]
			-- ボスはいつも、ほかの戦闘は出会った（通った・今の）敵の顔
			local face = if entry and battle and (boss or state ~= "next") then Art.monster(entry.monsterId) else nil
			if face then
				local img: ImageLabel = new("ImageLabel", {
					Name = "Face",
					Image = face,
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(1, -2, 1, -2),
					ScaleType = Enum.ScaleType.Crop,
					ZIndex = 22,
					[CHILDREN] = { Components.corner(size / 2) },
					Parent = node,
				})
				Art.monsterFace(img)
				node.BackgroundColor3 = C.ch10 -- 顔の地は暗く（通った・今は縁の色で分ける）
				local st = node:FindFirstChildOfClass("UIStroke")
				if st then
					st.Color = if state == "now" then C.numHi elseif state == "past" then C.bronze else C.ch05
				end
			else
				local key = if battle
					then "@battle"
					elseif state ~= "next" and entry and EVENT_ICON[entry.event] then EVENT_ICON[entry.event]
					else "@unknown"
				local icon = label(key, math.floor(size * 0.7), if state == "now" then C.ch05 else C.inkLight)
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
				icon.Size = UDim2.fromScale(0.72, 0.72)
				icon.TextTransparency = if state == "next" then 0.45 else 0
				icon.ZIndex = 22
				icon.Parent = node
			end
			if boss then
				local w = label(Words.boss, T.caption, C.inkLight, Tokens.font.bodyStrong, true)
				w.AnchorPoint = Vector2.new(0.5, 0)
				w.Position = UDim2.new(0.5, 0, 1, 2)
				w.ZIndex = 22
				w.Parent = node
			end
		end
	end

	-- 舞台の中での g の真ん中（舞台は画面の UIScale で縮むので、実寸を舞台の高さで割り戻す）
	local function centerIn(g: GuiObject): UDim2
		local k = scene.AbsoluteSize.Y / SCENE_H
		if k <= 0 then
			k = 1
		end
		local p = (g.AbsolutePosition + g.AbsoluteSize / 2 - scene.AbsolutePosition) / k
		return UDim2.fromOffset(p.X, p.Y)
	end

	-- 弾が from から to へ飛び、光の尾を引く。当たったら onHit
	local function projectile(from: GuiObject, to: GuiObject, color: Color3, size: number, onHit: () -> ())
		local g = fxImage(scene, "orb", color, Vector2.new(size, size), 36)
		if g == nil then
			onHit()
			return
		end
		g.Position = centerIn(from)
		local trail = RunService.Heartbeat:Connect(function()
			if g.Parent == nil then
				return
			end
			local t = fxImage(scene, "sparkle", color, Vector2.new(size * 0.8, size * 0.8), 35)
			if t then
				t.Position = g.Position
				t.Rotation = math.random(0, 359)
				fadeOut(t, 0.25, { Size = UDim2.fromOffset(4, 4) })
			end
		end)
		tween(g, FX.shot, { Position = centerIn(to) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Once(
			function()
				trail:Disconnect()
				g:Destroy()
				onHit()
			end
		)
	end

	-- 舞台全体が一瞬白く光る（会心）
	local function flash(color: Color3, alpha: number)
		if Motion.reduced() then
			return
		end
		local f: Frame = new("Frame", {
			Name = "Flash",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BackgroundTransparency = alpha,
			ZIndex = 30,
			Parent = scene,
		})
		tween(f, 0.25, { BackgroundTransparency = 1 }).Completed:Once(function()
			f:Destroy()
		end)
	end

	-- 舞台が一瞬寄る（会心）
	local stageScale: UIScale = new("UIScale", { Name = "Punch", Scale = 1, Parent = stage })
	local function punch(amount: number)
		if Motion.reduced() then
			return
		end
		stageScale.Scale = 1 + amount
		tween(stageScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end

	-- 敵に当たった：揺れ・赤・衝撃・数字（会心はさらに大きく）
	local function hitMonster(a: any, magic: boolean)
		local crit = a.crit == true
		Sfx.play(if crit then "explore_crit" elseif magic then "explore_magic" else "explore_slash")
		shake(monImg, if crit then 16 else 7, FX.shake)
		redFlash(monImg)
		if crit then
			-- 会心：白い閃光・寄る・敵の後ろに光の筋・ひび・集中線
			flash(C.inkWhite, 0.35)
			punch(0.06)
			shake(stage, 8, 0.3)
			local rays = fxImage(stage, "rays", C.numHi, Vector2.new(MONSTER * 0.8, MONSTER * 0.8), 4)
			if rays then
				rays.Position = UDim2.new(1, -16 - MONSTER / 2, 1, -20 - MONSTER / 2)
				tween(rays, 0.5, { Rotation = 40 }, Enum.EasingStyle.Linear)
				fadeOut(rays, 0.5, { Size = UDim2.fromOffset(MONSTER * 1.6, MONSTER * 1.6) })
			end
			fadeOut(fxImage(monHolder, "crack", C.numHi, Vector2.new(MONSTER * 0.7, MONSTER * 0.7), 36), 0.45)
			fadeOut(fxImage(scene, "speed", C.inkWhite, Vector2.new(PANEL_W * 1.6, PANEL_W * 1.6), 29), 0.3)
		end
		if magic then
			-- 魔法：魔法陣と輪
			local rune = fxImage(monHolder, "rune", FXC.magic, Vector2.new(60, 60), 34)
			if rune then
				tween(rune, 0.4, { Rotation = 90 }, Enum.EasingStyle.Linear)
				fadeOut(rune, 0.4, { Size = UDim2.fromOffset(if crit then 300 else 220, if crit then 300 else 220) })
			end
			ring(monHolder, if crit then C.numHi else FXC.magic, 40, if crit then 320 else 230, 0.35)
		end
		burst(
			monHolder,
			"impact",
			if crit then C.numHi elseif magic then FXC.magic else C.inkWhite,
			60,
			if crit then 300 else 200,
			0.35
		)
		pop(monHolder, tostring(a.amount), if crit then C.numHi else C.inkWhite, if crit then 44 else 32, 0.45)
		if crit then
			pop(monHolder, W.critical, C.numHi, T.title, 0.3)
		end
	end

	-- 吸収：敵から赤い光が戻り、緑の数字
	local function playLeech(c: any, amount: number)
		projectile(monImg, c.face, FXC.leech, 26, function()
			Sfx.play("explore_heal")
			burst(c.face, "sparkle", FXC.heal, 30, 120, 0.4)
			pop(c.root, "+" .. amount, FXC.heal, 24)
		end)
	end

	-- 回復：回復する人に輪、相手に光の柱と浮かぶ羽
	local function playHeal(healer: any?, target: any, amount: number)
		local function land()
			Sfx.play("explore_heal")
			local col = fxImage(target.root, "beam", FXC.heal, Vector2.new(40, 180), 37)
			if col then
				col.AnchorPoint = Vector2.new(0.5, 1)
				col.Position = UDim2.new(0.5, 0, 0, 80)
				col.ImageTransparency = 0.2
				fadeOut(col, 0.6, { Size = UDim2.fromOffset(110, 200) })
			end
			ring(target.face, FXC.heal, 40, 140, 0.5, 38)
			rise(target.root, "feather", FXC.heal, 5)
			burst(target.face, "sparkle", FXC.heal, 40, 160, 0.5)
			pop(target.root, "+" .. amount, FXC.heal, 30)
		end
		if healer then
			ring(healer.face, FXC.heal, 30, 110, 0.35, 38)
		end
		if healer and healer ~= target then
			projectile(healer.face, target.face, FXC.heal, 22, land)
		else
			land()
		end
	end

	-- 敵の攻撃：踏み込み、物理は爪の3本の筋、魔法は紫の弾。反撃・不屈も見せる
	local function playMonster(hit: any, monMagic: boolean)
		local c = cards[hit.index]
		lunge(monImg, 36, 6) -- 右のメンバーへ
		local function land()
			if c == nil then
				return
			end
			Sfx.play(if monMagic then "explore_magic_enemy" else "explore_hurt")
			shake(c.body, 9, FX.shake)
			c.red.BackgroundTransparency = 0.35
			tween(c.red, 0.35, { BackgroundTransparency = 1 })
			if monMagic then
				ring(c.face, FXC.enemyMagic, 30, 150, 0.35, 38)
				burst(c.face, "impact", FXC.enemyMagic, 30, 130, 0.3)
			else
				for k = -1, 1 do
					task.delay((k + 1) * 0.04, function()
						slash(c.face, C.dangerRed, -55 + k * 8, 110)
					end)
				end
				burst(c.face, "impact", C.dangerRed, 30, 130, 0.3)
			end
			pop(c.root, tostring(hit.amount), C.warn, 30)
			-- 不屈（D-313）：倒れる攻撃を HP 1 で耐えた
			if hit.undying then
				task.delay(0.25, function()
					ring(c.face, C.numHi, 30, 170, 0.6, 38)
					burst(c.face, "flare", C.numHi, 40, 200, 0.6)
				end)
			end
			-- 反撃（D-313）：受けた分を敵へ返す
			if (hit.thorns or 0) > 0 then
				task.delay(0.2, function()
					shake(monImg, 6, FX.shake)
					burst(monHolder, "impact", C.bronzeHi, 40, 160, 0.3)
					pop(monHolder, tostring(hit.thorns), C.bronzeHi, 26, 0.55)
				end)
			end
		end
		if monMagic and c then
			task.delay(0.05, function()
				projectile(monImg, c.face, FXC.enemyMagic, 34, land)
			end)
		else
			task.delay(0.1, land)
		end
	end

	-- 戦闘の1ターンの演出
	local function playTurn(st: Replay.State, info: Info)
		for i, a in st.actions do
			local idx = table.find(info.slots, a.slot)
			local c = if idx then cards[idx] else nil
			task.delay((i - 1) * FX.step, function()
				if a.kind == "attack" then
					local magic = c ~= nil and c.magic
					if c then
						lunge(c.body, 0, -16)
					end
					if a.double or a.again then
						-- 2回攻撃のもう1回・連続行動（D-425）：速さの筋
						fadeOut(
							fxImage(monHolder, "speed", C.inkWhite, Vector2.new(MONSTER * 1.4, MONSTER * 1.4), 33),
							0.25
						)
					end
					if magic and c then
						projectile(c.face, monImg, FXC.magic, 48, function()
							hitMonster(a, true)
						end)
					else
						task.delay(0.08, function()
							slash(
								monHolder,
								if a.crit then C.numHi else C.inkWhite,
								if a.double then 35 else -35,
								if a.crit then 300 else 220
							)
							hitMonster(a, false)
						end)
					end
					if a.leech and c then
						task.delay(0.3, function()
							playLeech(c, a.leech)
						end)
					end
				elseif a.kind == "heal" then
					local ti = table.find(info.slots, a.target or a.slot)
					local target = if ti then cards[ti] else nil
					if target then
						playHeal(c, target, a.amount)
					end
				end
			end)
		end
		if st.hit and st.hit.amount > 0 then
			local hit = st.hit
			local mon = if st.monsterId then master.monsters[st.monsterId] else nil
			task.delay(FX.monsterAt, function()
				playMonster(hit, mon ~= nil and mon.attackType == "magic")
			end)
		end
	end

	-- 敵を倒した：光ってはじけ、煙を残して消える
	local function playDefeat(name: string)
		if defeated then
			return
		end
		defeated = true
		task.delay(FX.monsterAt, function()
			Sfx.play("explore_defeat")
			burst(monHolder, "flare", C.inkWhite, 80, 360, 0.5)
			ring(monHolder, C.inkWhite, 60, 340, 0.5)
			flash(C.inkWhite, 0.6)
			for k = 1, 3 do
				local s = fxImage(monHolder, "smoke", C.inkLight, Vector2.new(90, 90), 7)
				if s then
					s.Position = UDim2.fromScale(0.3 + k * 0.1, 0.75)
					s.ImageTransparency = 0.3
					fadeOut(s, 0.8, {
						Position = UDim2.fromScale(0.2 + k * 0.15, 0.45),
						Size = UDim2.fromOffset(170, 170),
					})
				end
			end
			tween(
				monImg,
				0.5,
				{ ImageTransparency = 1, Size = UDim2.fromScale(0.6, 0.6), Position = UDim2.fromScale(0.2, 0.4) }
			)
			addLog(Loc.fmt(W.defeated, name), C.numHi)
		end)
	end

	function self.update(view: any, e: any, st: Replay.State, info: Info, isRepeat: boolean)
		local animate = curUid == e.uid
		local eventHp = false -- 罠・泉の演出の中で HP の棒を合わせる
		if curUid ~= e.uid then
			curUid = e.uid
			lastFloor = nil
			lastTurnKey = ""
			shownChests = st.chests
			chestN.Text = tostring(shownChests)
			buildCards(view, info)
			-- 背景（レアダンジョンは専用、レイドはレイドの絵：D-304・D-309）
			local rare = e.chestPile ~= nil and string.sub(e.chestPile, 1, #Chest.RARE_PREFIX) == Chest.RARE_PREFIX
			bg.Image = (
				if rare
					then (Art.rareDungeonBackground() or Art.background(e.dungeonId))
					elseif e.raidDamage ~= nil then (Art.eventBackground("raid") or Art.background(e.dungeonId))
					else Art.background(e.dungeonId)
			) or ""
			for i, hp in st.hp do
				setHp(i, hp, info.maxHp[i] or 1, false)
			end
			lastHp = table.clone(st.hp)
		end
		setRepeat(isRepeat)
		-- レイドボス（D-423）：ボスのフロア1つだけ。繰り返しはない（その時間帯だけのイベント）
		local raid = e.raidDamage ~= nil
		repeatHolder.Visible = not raid
		-- フロアが変わった
		local d = if raid then nil else master.dungeons[e.dungeonId]
		if st.floorIndex ~= lastFloor then
			lastFloor = st.floorIndex
			lastTurnKey = ""
			defeated = false
			-- 大型ダンジョン（D-441）は今の層のフロアだけ（層の最後が中ボス・最後のボス）
			local from = e.log.floorFrom
			if d and d.layerFloors and from then
				local count = math.min(d.layerFloors, d.floors - from + 1)
				floorMarks(count, (st.floor or from - 1) - from + 1, e.log)
			else
				floorMarks(if d then d.floors else st.floors, st.floor or 0, e.log)
			end
			if st.kind == "battle" then
				local mon = if st.monsterId then master.monsters[st.monsterId] else nil
				local name = if mon
					then Loc.text("Monsters." .. tostring(st.monsterId) .. ".name", mon.nameEn or mon.name)
					else "?"
				prop.Visible = false
				monHolder.Visible = true
				monInfo.Visible = true
				Loc.set(monName, name)
				local bossFloor = if d
						and d.layerFloors
						and e.log.floorFrom
					then math.min(e.log.floorFrom + d.layerFloors - 1, d.floors)
					elseif d then d.floors
					else st.floors
				bossTag.Visible = st.floor ~= nil and st.floor == bossFloor
				monImg.Image = Art.monster(st.monsterId) or ""
				monImg.ImageTransparency = 0
				monImg.Size = UDim2.fromScale(1, 1)
				monImg.ImageColor3 = Color3.new(1, 1, 1)
				monImg:SetAttribute("BasePos", nil)
				monImg.Position = UDim2.fromOffset(if animate then -120 else 0, 0) -- 左から出てくる
				if animate then
					Sfx.play("explore_appear")
					monImg.ImageTransparency = 1
					tween(
						monImg,
						0.4,
						{ Position = UDim2.fromOffset(0, 0), ImageTransparency = 0 },
						Enum.EasingStyle.Quint
					)
				end
				monFill.Size = UDim2.fromScale(st.monsterRatio or 1, 1)
				addLog(Loc.fmt(W.appears, name), C.bronzeHi)
			else
				monHolder.Visible = false
				monInfo.Visible = false
				local img = if st.event == "trap"
					then Art.event("trap")
					elseif st.event == "fountain" then Art.event("fountain")
					elseif st.event == "item" then Art.item("itm_slot_ticket")
					else nil
				prop.Visible = img ~= nil
				local function writeLog()
					for _, line in Replay.eventLines(st, plainNames(info.names), logWords(), bonusName) do
						-- 罠の行は数字だけ赤（行全体は普通の色）。泉は今までどおり行を緑
						addLog(line, if st.event == "fountain" then C.okGreen else nil)
					end
				end
				if img then
					prop.Image = img
					prop.ImageTransparency = if animate then 1 else 0
					prop.Position = UDim2.new(0.22, 0, 1, if animate then -60 else -24)
				end
				if animate then
					-- 順番：罠・泉の絵が出る → 絵が働く（罠は揺れて衝撃、泉は光る）→ メンバーの HP が増減する。
					-- 絵の読み込みが遅いときは、出るまで待つ（絵より先にダメージが入らないように）
					eventHp = true
					local floorAt = st.floorIndex
					local deltas = st.deltas
					local hpNow = table.clone(st.hp)
					local event = st.event
					task.spawn(function()
						if img then
							local waited = 0
							while not prop.IsLoaded and waited < FX.propWait do
								waited += task.wait()
							end
							if lastFloor ~= floorAt or scene.Parent == nil then
								return
							end
							tween(
								prop,
								FX.propIn,
								{ ImageTransparency = 0, Position = UDim2.new(0.22, 0, 1, -24) },
								Enum.EasingStyle.Back
							)
							task.wait(FX.propIn)
						end
						if lastFloor ~= floorAt or scene.Parent == nil then
							return
						end
						writeLog()
						if event == "trap" then
							Sfx.play("explore_trap")
							shake(prop, 6, 0.3)
							burst(prop, "impact", C.warn, 60, 220, 0.3)
						elseif event == "fountain" then
							Sfx.play("explore_fountain")
							burst(prop, "sparkle", C.okGreen, 80, 260, 0.6)
							ring(prop, FXC.heal, 60, 240, 0.5)
						end
						task.wait(FX.propAct)
						if lastFloor ~= floorAt or scene.Parent == nil then
							return
						end
						for _, dl in deltas do
							local c = cards[dl.index]
							if c then
								if dl.amount < 0 then
									shake(c.body, 9, FX.shake)
									c.red.BackgroundTransparency = 0.35
									tween(c.red, 0.35, { BackgroundTransparency = 1 })
									burst(c.face, "impact", C.dangerRed, 30, 130, 0.3)
									pop(c.root, tostring(-dl.amount), C.warn, 30)
								else
									playHeal(nil, c, dl.amount)
								end
							end
						end
						task.wait(0.1)
						for i, hp in hpNow do
							setHp(i, hp, info.maxHp[i] or 1, true)
						end
					end)
				else
					writeLog()
				end
			end
		end
		-- 戦闘のターンが進んだ
		if st.kind == "battle" and st.turn then
			local key = tostring(st.floorIndex) .. ":" .. tostring(st.turn)
			if key ~= lastTurnKey then
				lastTurnKey = key
				if animate then
					playTurn(st, info)
				end
				for _, line in
					Replay.battleLines(st, plainNames(info.names), info.slots, plainName(monName.Text), logWords()) :: { string }
				do
					addLog(line)
				end
				tween(monFill, 0.3, { Size = UDim2.fromScale(st.monsterRatio or 0, 1) })
				if (st.monsterRatio or 1) <= 0 then
					playDefeat(monName.Text)
				end
			end
		end
		-- メンバーの HP（演出の後に棒を合わせる）
		for i, hp in st.hp do
			if lastHp[i] ~= hp then
				local wasUp = (lastHp[i] or 1) > 0
				if not eventHp then -- 罠・泉のフロアは、上の順番の最後に棒を合わせる
					task.delay(if st.kind == "battle" then FX.monsterAt + 0.1 else 0.1, function()
						setHp(i, hp, info.maxHp[i] or 1, true)
					end)
				end
				if wasUp and hp <= 0 then
					addLog(Loc.fmt(W.down, info.names[i] or "?"), C.warnDark)
				end
			end
		end
		lastHp = table.clone(st.hp)
		-- 宝箱が増えた：落ちてくる（宝箱1つ＝装備1つなので1回で何個も落ちる。8つまで絵を落とし、数はまとめて合わせる）
		-- 効果で増えた箱（D-471）は、最後の1個が数に入るときに「Bonus +N」を浮かべる
		if st.chests > shownChests then
			local gained = st.chests - shownChests
			local target = st.chests
			shownChests = target
			local bonus = 0
			for _, b in st.chestBonus or {} do
				bonus += b.count
			end
			if animate then
				local drops = math.min(gained, 8)
				for k = 1, drops do
					dropChest((k - 1) * 0.15 + (if st.kind == "battle" then 0.8 else 0.2), function()
						chestN.Text = tostring(target)
						Motion.bump(chestChip)
						if k == drops and bonus > 0 then
							Motion.floatText(chestChip, Loc.words("explore.bonusChests", bonus), C.rewardGlow)
							Sfx.play("explore_chest_bonus") -- 効果で宝箱が増えた（D-471）
						end
					end)
				end
			else
				chestN.Text = tostring(target)
			end
		end
	end

	function self.destroy()
		panel:Destroy()
		close:Destroy()
	end

	return self
end

return ExploreView
