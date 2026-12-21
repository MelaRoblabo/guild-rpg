--!strict
-- 受付嬢 Nora の会話の枠（D-372・D-380。見本：デザインキャンバスの NoraTalk）。
--   - 左に Nora の絵、右に羊皮紙の吹き出し（640×160）。名前の札の横のスピーカーは声が出ている間だけ揺れる。
--   - 置き場所は画面の下が基本（dock "bottom"）。押させたい所が下にあるときは上へ移す（dock "top"：押す所と重ねない）。
--   - 進み方：tap＝▼が弾み、画面のどこを押しても次へ（ほかの操作は止める）／action＝印なし（光る所を押したら次へ）／
--     auto＝下の細い棒が伸びきったら次へ。
--   - Skip は着任の章（0章）の行の間だけ、吹き出しの右上に出す（D-382）。押すと確認を1回（Back 茶／Skip 金）。
--   - 文はタイプライター風に1文字ずつ出し、新しい行では縁を一度金に光らせる（D-382：枠がほかの UI に埋もれないように）。
--     出している途中に押すと全部出す。自動で進む棒は出し終えてから伸ばす。小さい枠は顔だけで名前の札は出さない。
--   - 表情（normal / smile / surprise / worried）で絵を替える（D-380・D-385。顔の位置は4枚とも同じ）。
--   画面の部品は Root.canvas の上の層（ZIndex 900）に置き、開いている画面（宝箱の開封など）の上にも出す。

local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Lines = require("./Lines")
local Root = require("../ui/Root")
local Tokens = require("../ui/Tokens")
local Typewriter = require("./Typewriter")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local NoraTalk = {}

export type Line = {
	text: string,
	face: string,
	advance: string, -- "tap" | "action" | "auto"
	dock: string?, -- "bottom" | "top" | "compact"（左下の小さい枠。大きな絵の代わりに顔だけ・Skip なし）| "side"（右の中ほどの小さい枠）
	art: boolean?, -- 受付嬢の絵を出すか（既定は出す）
	voice: string?, -- 声のアセット（なければ読み上げない）
	autoSeconds: number?,
	onNext: (() -> ())?, -- tap・auto で次へ進むとき
}

export type Words = { skip: string, confirm: string, back: string }

local Z = 900 -- 開いている画面（Nav の層は 10〜）・動きの層（Motion 950）の間
local BOX_W, BOX_H = 640, 160
local ART_W, ART_H = 220, 258
local AREA_W, AREA_H = 920, 260
-- bottom：画面の下の端から 16（基準の画面 720 で y 444）。top：Roblox の帯の下から 6（基準で y 112）
local DOCK = {
	bottom = { x = 16, y = -16, skipY = 22 },
	top = { x = 200, y = 6, skipY = 272 },
	-- 雇用・編成・開封の画面（16:9 では上の札と下のボタンの間が 65px しかない）：絵を出さず、左下に低く細く置く。
	-- 幅は右下のボタンの列（左端 約 590）に届かない 560、高さ 96
	compact = { x = 16, y = -16, skipY = 22 },
	-- 左の面（パーティの面：左端 276・幅 460・閉じる×まで 約 750）を開いたまま、下の Depart を押させるとき：
	-- 小さい枠を右の端に寄せ、縦は中ほど（右上の時計・ショップと右下の宝箱の間）に置く。16:9 で左端 764
	side = { x = -16, y = 48, skipY = 22 },
}
local COMPACT_W, COMPACT_H = 560, 96
local SIDE_W = 500
local FACE = 68 -- 小さい枠の顔（羊皮紙の左に正方形で切り抜く）

-- 置き場所（縦に長い画面でも下の端・上の帯の下に付ける）
local function dockPos(dock: string, lift: number): UDim2
	if dock == "top" then
		return UDim2.fromOffset(DOCK.top.x, Root.bandBottom() + DOCK.top.y + lift)
	end
	if dock == "side" then
		return UDim2.new(1, DOCK.side.x - SIDE_W, 0.5, DOCK.side.y - AREA_H + lift)
	end
	local d = DOCK[dock] or DOCK.bottom
	return UDim2.new(0, d.x, 1, d.y - AREA_H + lift)
end
local DEFAULT_AUTO = 3
local VOICE_TAIL = 0.8 -- 自動で進む行：声を言い終えてから次へ進むまでの間

local layer: Frame? = nil
local area: Frame
local artFrame: Frame
local artImg: ImageLabel? = nil -- 大きな絵（行の表情で替える：D-380）
local faceImg: ImageLabel? = nil -- 小さい枠の顔（同じ絵の上の方）
local boxButton: TextButton
local paperFrame: Frame
local textLabel: TextLabel
local tapMark: TextLabel
local autoTrack: Frame
local autoFill: Frame
local speaker: TextLabel
local skipButton: Frame
local faceFrame: Frame
local nameChip: Frame
local boxStroke: UIStroke
local skipWanted = false -- 章として Skip を出してよいか（小さい枠の間は出さない）
local compactNow = false
local catcher: TextButton
local confirm: Frame? = nil
local sound: Sound? = nil
local current: Line? = nil
local serial = 0
local words: Words = { skip = "Skip", confirm = "Skip the tutorial?", back = "Back" }

NoraTalk.onSkip = nil :: (() -> ())?

local function stopVoice()
	local s = sound
	if s then
		s:Stop() -- Sound は Lines が使い回すので消さない
		sound = nil
	end
	speaker.Visible = false
end

local function playVoice(id: string?)
	stopVoice()
	if id == nil or id == "" then
		return
	end
	local s = Lines.sound(id) -- 先に読み込んである（Lines.preload）ので、文と同時に鳴る
	sound = s
	speaker.Visible = true
	s.TimePosition = 0
	local function done()
		if sound == s then
			speaker.Visible = false
		end
	end
	s.Ended:Once(done)
	s.Stopped:Once(done) -- 設定で声を切ったとき（Lines が止める：D-377）
	s:Play()
end

-- 今の声があと何秒で言い終わるか（鳴っていなければ 0）
local function voiceLeft(): number
	local s = sound
	if s == nil or not s.IsPlaying then
		return 0
	end
	return math.max(0, s.TimeLength - s.TimePosition)
end

-- 文の出し方（タイプライター風：Typewriter。会話の枠がほかの UI に埋もれないよう、動きで目を引く）
local typer: Typewriter.Handle? = nil
local afterTyping: (() -> ())? = nil -- 出し終えたら（自動で進む棒を始めるなど）

local function onTyped()
	typer = nil
	local l = current
	tapMark.Visible = l ~= nil and l.advance == "tap"
	local f = afterTyping
	afterTyping = nil
	if f then
		f()
	end
end

local function cancelTyping()
	local h = typer
	typer = nil
	if h then
		h.cancel()
	end
end

local function startTyping(text: string)
	cancelTyping()
	tapMark.Visible = false
	typer = Typewriter.start(textLabel, text, onTyped)
end

local function tapNext()
	-- 出している途中なら、まず全部出す（次へは進まない）
	local h = typer
	if h then
		h.finish()
		return
	end
	local l = current
	if l and l.advance == "tap" and l.onNext then
		l.onNext()
	end
end

local function build()
	local root: Frame = new("Frame", {
		Name = "NoraTalk",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = Z,
		Visible = false,
		Parent = Root.canvas,
	})
	layer = root
	-- tap の行の間だけ、画面のどこを押しても次へ（ほかの操作は止める）
	catcher = new("TextButton", {
		Name = "TapCatcher",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Visible = false,
		Parent = root,
	})
	catcher.Activated:Connect(tapNext)
	area = new("Frame", {
		Name = "Area",
		Size = UDim2.fromOffset(AREA_W, AREA_H),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = root,
	})
	artFrame = new("Frame", {
		Name = "Nora",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(ART_W, ART_H),
		ZIndex = 2,
		Parent = area,
	})
	artImg = Art.put(artFrame, Lines.faceImage("normal"))
	-- 吹き出し：濃い木の縁（10px）の中に羊皮紙
	local box: TextButton
	box = new("TextButton", {
		Name = "Box",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 196, 1, 0),
		Size = UDim2.fromOffset(BOX_W, BOX_H),
		BackgroundColor3 = C.ch16,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(12) },
		Parent = area,
	})
	-- 縁と地：暗い木の四角い札の部品（D-395）
	Components.backdrop(box, "plate", { material = "wood", grain = 0.45 })
	-- 新しい行で一度だけ金に光る縁（ふだんは見せない。部品の外側に沿うよう角を付け直す）
	if box:FindFirstChildOfClass("UICorner") == nil then
		Components.corner(8).Parent = box
	end
	boxStroke = Components.stroke(C.rewardGlow, 2, 1)
	boxStroke.Parent = box
	box.Activated:Connect(tapNext)
	boxButton = box
	local paper: Frame
	paper = new("Frame", {
		Name = "Paper",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(BOX_W - 20, BOX_H - 20),
		BackgroundColor3 = C.ch68,
		ClipsDescendants = true,
		ZIndex = 4,
		[CHILDREN] = { Components.corner(8), Components.stroke(C.ch75, 2) },
		Parent = box,
	})
	Components.backdrop(paper, "card", { material = "parchment", grain = 0.85 }) -- 羊皮紙のカードの部品（D-395）
	paperFrame = paper
	textLabel = new("TextLabel", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(26, 22),
		Size = UDim2.new(1, -62, 1, -36),
		Text = "",
		TextSize = 25,
		TextColor3 = C.inkDark,
		FontFace = Tokens.font.bodyStrong,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LineHeight = 1.12,
		ZIndex = 5,
		Parent = paper,
	})
	tapMark = new("TextLabel", {
		Name = "TapMark",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -8),
		Size = UDim2.fromOffset(28, 22),
		Text = "▼",
		TextSize = 22,
		TextColor3 = C.inkMid,
		FontFace = Tokens.font.number,
		ZIndex = 5,
		Visible = false,
		Parent = paper,
	})
	TweenService:Create(tapMark, TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Position = UDim2.new(1, -16, 1, -2),
	}):Play()
	autoTrack = new("Frame", {
		Name = "AutoBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = C.inkDark,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		ZIndex = 5,
		Visible = false,
		Parent = paper,
	})
	autoFill = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.inkMid,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = autoTrack,
	})
	-- 小さい枠の顔（大きな絵の上の方を切り抜く。だれが話しているかを小さい枠でも見せる）
	-- 顔の枠はくぼんだ溝の部品（D-395）。絵は溝の面の中で切り抜く
	local faceHolder, faceFill = Components.skin("well", {
		name = "Face",
		position = UDim2.fromOffset(4, 4),
		size = UDim2.fromOffset(FACE, FACE),
		material = "well",
	})
	faceFrame = faceHolder :: Frame
	faceFrame.Visible = false
	faceFrame.ZIndex = 5
	faceFill.ClipsDescendants = true
	faceFrame.Parent = paper
	local faceArt: Frame = new("Frame", {
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(150, 176),
		ZIndex = 5,
		Parent = faceFill,
	})
	faceImg = Art.put(faceArt, Lines.faceImage("normal"))
	if faceImg then
		faceImg.ZIndex = 5
	end
	-- 名前の札とスピーカー（声が出ている間だけ揺れる）
	-- 名前の札：四角い札の部品（D-395）。外の枠に下地、中の列（Row）に名前とスピーカーを並べる（並べる枠には下地を敷けない）
	local chipOuter: Frame = new("Frame", {
		Name = "NameChip",
		Position = UDim2.fromOffset(20, -22),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = box,
	})
	local chip: Frame = new("Frame", {
		Name = "Row",
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 1,
		[CHILDREN] = {
			Components.padding(0, 18, 0, 18),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = chipOuter,
	})
	Components.backdrop(chipOuter, "plate", { material = "tab" })
	nameChip = chipOuter
	local name = Components.text({ text = "Nora", size = 23, color = C.inkLight, font = Tokens.font.display })
	name.ZIndex = 7
	name.LayoutOrder = 1
	name.Parent = chip
	speaker = new("TextLabel", {
		Name = "Speaker",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(28, 24),
		Text = "🔊",
		TextSize = 20,
		TextColor3 = C.inkLight,
		LayoutOrder = 2,
		ZIndex = 7,
		Visible = false,
		Parent = chip,
	})
	TweenService:Create(speaker, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		TextTransparency = 0.65,
	}):Play()
	-- Skip（茶。右上に最初から）
	skipButton = Components.button({
		kind = "brown",
		width = 132,
		height = 66,
		label = words.skip,
		name = "Skip",
		onClick = function()
			NoraTalk.openConfirm()
		end,
	})
	skipButton.ZIndex = 8
	skipButton.Parent = area
end

local function place(dock: string)
	local d = DOCK[dock] or DOCK.bottom
	area.Position = dockPos(dock, 0)
	skipButton.Position = UDim2.fromOffset(704, d.skipY)
end

local function applySkip()
	skipButton.Visible = skipWanted and not compactNow
end

function NoraTalk.setWords(w: Words)
	words = w
end

-- 行を出す。同じ行（key）をもう一度渡したときは onNext だけ新しくする（毎回の更新で呼んでよい）
function NoraTalk.show(line: Line, key: string)
	if layer == nil then
		build()
	end
	local root = layer :: Frame
	if root:GetAttribute("LineKey") == key and root.Visible then
		current = line
		return
	end
	root:SetAttribute("LineKey", key)
	serial += 1
	local my = serial
	current = line
	root.Visible = true
	local dock = line.dock or "bottom"
	place(dock)
	local compact = dock == "compact" or dock == "side" -- side も小さい枠（顔だけ・Skip なし）
	artFrame.Visible = line.art ~= false and not compact
	-- 行の表情（D-380）。顔の位置は4枚とも同じなので、絵を替えるだけでよい
	local faceArt = Lines.faceImage(line.face)
	if faceArt then
		if artImg then
			artImg.Image = faceArt
		end
		if faceImg then
			faceImg.Image = faceArt
		end
	end
	faceFrame.Visible = compact
	nameChip.Visible = not compact -- 小さい枠は顔で話し手が分かる（札は顔に重なる）
	compactNow = compact
	applySkip()
	boxButton.Position = UDim2.new(0, if compact then 0 else 196, 1, 0)
	boxButton.Size = if dock == "side"
		then UDim2.fromOffset(SIDE_W, COMPACT_H)
		elseif compact then UDim2.fromOffset(COMPACT_W, COMPACT_H)
		else UDim2.fromOffset(BOX_W, BOX_H)
	paperFrame.Size = boxButton.Size - UDim2.fromOffset(20, 20)
	-- 小さい枠は顔の右から（顔 68 ＋ 余白）
	local textX = if compact then FACE + 18 else 26
	textLabel.Position = UDim2.fromOffset(textX, if compact then 8 else 22)
	textLabel.Size = UDim2.new(1, -(textX + 36), 1, if compact then -14 else -36)
	textLabel.AutoLocalize = false -- 字幕は訳した文をそのまま出す（D-377 ④）
	textLabel.Text = line.text
	-- 入りきらないときだけ小さくする（長い言語。語は縮めない：D-264）
	local size = if compact or (utf8.len(line.text) or 0) > 64 then 23 else 25
	textLabel.TextSize = size
	while not textLabel.TextFits and size > 17 do
		size -= 1
		textLabel.TextSize = size
	end
	catcher.Visible = line.advance == "tap"
	autoTrack.Visible = line.advance == "auto"
	autoFill.Size = UDim2.fromScale(0, 1)
	-- 自動で進む行は、文を出し終えてから棒を伸ばす
	local function startAuto()
		if line.advance ~= "auto" then
			return
		end
		-- 声を言い終えるまでは進まない（声が長い行で、途中で枠が閉じて声が切れないように）
		local secs = math.max(line.autoSeconds or DEFAULT_AUTO, voiceLeft() + VOICE_TAIL)
		TweenService:Create(autoFill, TweenInfo.new(secs, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
			:Play()
		task.delay(secs, function()
			local l = current
			if serial == my and l and l.onNext then
				l.onNext()
			end
		end)
	end
	-- 同じ行が置き場所だけ変えて出直すとき（ギルドの画面へ移ったなど）は読み上げ・タイプし直さない
	if root:GetAttribute("LineText") ~= line.text then
		root:SetAttribute("LineText", line.text)
		playVoice(line.voice)
		afterTyping = startAuto
		startTyping(line.text)
		-- 新しい行のたびに縁を一度金に光らせる
		-- （縁は部品の絵なので、光の線は消えていく：D-395）
		boxStroke.Transparency = 0
		boxStroke.Thickness = 4
		TweenService:Create(boxStroke, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
			Thickness = 2,
		}):Play()
	else
		afterTyping = nil
		cancelTyping()
		textLabel.MaxVisibleGraphemes = -1
		tapMark.Visible = line.advance == "tap"
		startAuto()
	end
	-- 出るときに下から少し持ち上がる
	area.Position = dockPos(dock, 24)
	TweenService:Create(area, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = dockPos(dock, 0),
	}):Play()
end

function NoraTalk.hide()
	serial += 1
	current = nil
	afterTyping = nil
	cancelTyping()
	local root = layer
	if root then
		root.Visible = false
		root:SetAttribute("LineKey", nil)
		stopVoice()
	end
end

-- 話している途中か：タップ・自動で進む行が出ているか、文を出している途中（光る所を押す行は話し終えている）
function NoraTalk.talking(): boolean
	local root = layer
	local l = current
	return root ~= nil and root.Visible and l ~= nil and (l.advance ~= "action" or typer ~= nil)
end

function NoraTalk.visible(): boolean
	local root = layer
	return root ~= nil and root.Visible
end

-- 右上の Skip を出すか（着任の章だけ出す：D-382）
function NoraTalk.setSkip(on: boolean)
	if layer == nil then
		build()
	end
	skipWanted = on
	applySkip()
end

-- Skip の確認（1回だけ）。Back 茶・Skip 金・閉じる×は右上（D-222）
function NoraTalk.openConfirm()
	if confirm or layer == nil then
		return
	end
	local root = layer :: Frame
	local holder: TextButton = new("TextButton", {
		Name = "SkipConfirm",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ch05,
		BackgroundTransparency = 0.4,
		ZIndex = 20,
		Parent = root,
	})
	confirm = holder
	local function close()
		holder:Destroy()
		confirm = nil
	end
	local frame: Frame = new("Frame", {
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 280),
		BackgroundColor3 = C.ch16,
		ZIndex = 21,
		[CHILDREN] = { Components.corner(12), Components.stroke(C.ch28, 2) },
		Parent = holder,
	})
	local paper: Frame = new("Frame", {
		Name = "Paper",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		BackgroundColor3 = C.ch68,
		ZIndex = 22,
		[CHILDREN] = { Components.corner(8), Components.stroke(C.ch75, 2) },
		Parent = frame,
	})
	-- 会話の枠と同じ部品：暗い木の四角い札の中に羊皮紙のカード（D-395）
	Components.backdrop(frame, "plate", { material = "wood", grain = 0.45 })
	Components.backdrop(paper, "card", { material = "parchment", grain = 0.85 })
	local title = Components.text({ text = words.confirm, size = 29, color = C.inkDark, font = Tokens.font.display })
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 44)
	title.ZIndex = 23
	title.Parent = paper
	local row: Frame = new("Frame", {
		Name = "Buttons",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(0, 86),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 23,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = paper,
	})
	local back = Components.button({
		kind = "brown",
		width = 170,
		height = 80,
		label = words.back,
		name = "Back",
		onClick = close,
	})
	back.LayoutOrder = 1
	back.Parent = row
	local skip = Components.button({
		kind = "gold",
		width = 200,
		height = 80,
		label = words.skip,
		name = "Confirm",
		glyph = "A",
		onClick = function()
			close()
			local f = NoraTalk.onSkip
			if f then
				f()
			end
		end,
	})
	skip.LayoutOrder = 2
	skip.Parent = row
	local x = Components.closeButton(close)
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.new(1, -12, 0, 12)
	x.ZIndex = 30
	x.Parent = frame
end

return NoraTalk
