--!strict
-- 受付嬢 Nora の会話の枠（D-372・D-380。見本：デザインキャンバスの NoraTalk）。
--   - 左に Nora の絵、右に羊皮紙の吹き出し（640×160）。名前の札の横のスピーカーは声が出ている間だけ揺れる。
--   - 置き場所は画面の下が基本（dock "bottom"）。押させたい所が下にあるときは上へ移す（dock "top"：押す所と重ねない）。
--   - 進み方：tap＝▼が弾み、画面のどこを押しても次へ（ほかの操作は止める）／action＝印なし（光る所を押したら次へ）／
--     auto＝下の細い棒が伸びきったら次へ。
--   - Skip は着任の章（0章）の行の間だけ、吹き出しの右上に出す（D-382）。押すと確認を1回（Back 茶／Skip 金）。
--   - 文はタイプライター風に1文字ずつ出し、新しい行では縁を一度金に光らせる（D-382：枠がほかの UI に埋もれないように）。
--     出している途中に押すと全部出す。自動で進む棒は出し終えてから伸ばす。小さい枠は顔だけで名前の札は出さない。
--   - 表情（normal / smile / surprise）は、絵ができるまで笑顔の絵1枚で出す（D-380。絵は MT-3）。
--   画面の部品は Root.canvas の上の層（ZIndex 900）に置き、開いている画面（宝箱の開封など）の上にも出す。

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Root = require("../ui/Root")
local Tokens = require("../ui/Tokens")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local NoraTalk = {}

export type Line = {
	text: string,
	face: string,
	advance: string, -- "tap" | "action" | "auto"
	dock: string?, -- "bottom" | "top" | "compact"（左下の小さい枠。大きな絵の代わりに顔だけ・Skip なし）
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
}
local COMPACT_W, COMPACT_H = 560, 96
local FACE = 68 -- 小さい枠の顔（羊皮紙の左に正方形で切り抜く）

-- 置き場所（縦に長い画面でも下の端・上の帯の下に付ける）
local function dockPos(dock: string, lift: number): UDim2
	if dock == "top" then
		return UDim2.fromOffset(DOCK.top.x, Root.bandBottom() + DOCK.top.y + lift)
	end
	local d = DOCK[dock] or DOCK.bottom
	return UDim2.new(0, d.x, 1, d.y - AREA_H + lift)
end
local DEFAULT_AUTO = 3

local layer: Frame? = nil
local area: Frame
local artFrame: Frame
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
		s:Stop()
		s:Destroy()
		sound = nil
	end
	speaker.Visible = false
end

local function playVoice(id: string?)
	stopVoice()
	if id == nil or id == "" then
		return
	end
	local s: Sound = new("Sound", { Name = "NoraVoice", SoundId = id, Volume = 1, Parent = SoundService })
	sound = s
	speaker.Visible = true
	s.Ended:Connect(function()
		if sound == s then
			speaker.Visible = false
		end
	end)
	s:Play()
end

-- 文の出し方（タイプライター風。会話の枠がほかの UI に埋もれないよう、動きで目を引く）
local TYPE_PER_SECOND = 32 -- 1秒に出す文字数
local TYPE_PAUSE = 0.18 -- 句点・感嘆符・疑問符のあとの間（秒）
local PAUSE_AFTER = { ["。"] = true, ["！"] = true, ["？"] = true, ["."] = true, ["!"] = true, ["?"] = true }
local typing = false
local typeSerial = 0
local afterTyping: (() -> ())? = nil -- 出し終えたら（自動で進む棒を始めるなど）

local function finishTyping()
	typeSerial += 1
	typing = false
	textLabel.MaxVisibleGraphemes = -1
	local l = current
	tapMark.Visible = l ~= nil and l.advance == "tap"
	local f = afterTyping
	afterTyping = nil
	if f then
		f()
	end
end

local function startTyping(text: string)
	typeSerial += 1
	local my = typeSerial
	typing = true
	tapMark.Visible = false
	textLabel.MaxVisibleGraphemes = 0
	local chars = {}
	for _, c in utf8.codes(text) do
		table.insert(chars, utf8.char(c))
	end
	task.spawn(function()
		local shown = 0
		local budget = 0
		while typeSerial == my and shown < #chars do
			budget += RunService.Heartbeat:Wait() * TYPE_PER_SECOND
			while budget >= 1 and shown < #chars do
				budget -= 1
				shown += 1
				if PAUSE_AFTER[chars[shown]] and shown < #chars then
					budget -= TYPE_PAUSE * TYPE_PER_SECOND
				end
			end
			if typeSerial == my then
				textLabel.MaxVisibleGraphemes = shown
			end
		end
		if typeSerial == my then
			finishTyping()
		end
	end)
end

local function tapNext()
	-- 出している途中なら、まず全部出す（次へは進まない）
	if typing then
		finishTyping()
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
	Art.put(artFrame, Art.npc("npc_receptionist"))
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
	boxStroke = Components.stroke(C.ch28, 2)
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
	faceFrame = new("Frame", {
		Name = "Face",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(FACE, FACE),
		BackgroundColor3 = C.ch45,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 5,
		[CHILDREN] = { Components.corner(6) },
		Parent = paper,
	})
	local faceArt: Frame = new("Frame", {
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(150, 176),
		ZIndex = 5,
		Parent = faceFrame,
	})
	local faceImg = Art.put(faceArt, Art.npc("npc_receptionist"))
	if faceImg then
		faceImg.ZIndex = 5
	end
	-- 名前の札とスピーカー（声が出ている間だけ揺れる）
	local chip: Frame = new("Frame", {
		Name = "NameChip",
		Position = UDim2.fromOffset(20, -22),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch45,
		ZIndex = 6,
		[CHILDREN] = {
			Components.corner(6),
			Components.stroke(C.ch28, 2),
			Components.padding(0, 18, 0, 18),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = box,
	})
	nameChip = chip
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
	local compact = dock == "compact"
	artFrame.Visible = line.art ~= false and not compact
	faceFrame.Visible = compact
	nameChip.Visible = not compact -- 小さい枠は顔で話し手が分かる（札は顔に重なる）
	compactNow = compact
	applySkip()
	boxButton.Position = UDim2.new(0, if compact then 0 else 196, 1, 0)
	boxButton.Size = if compact then UDim2.fromOffset(COMPACT_W, COMPACT_H) else UDim2.fromOffset(BOX_W, BOX_H)
	paperFrame.Size = boxButton.Size - UDim2.fromOffset(20, 20)
	-- 小さい枠は顔の右から（顔 68 ＋ 余白）
	local textX = if compact then FACE + 18 else 26
	textLabel.Position = UDim2.fromOffset(textX, if compact then 8 else 22)
	textLabel.Size = UDim2.new(1, -(textX + 36), 1, if compact then -14 else -36)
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
		local secs = line.autoSeconds or DEFAULT_AUTO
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
		boxStroke.Color = C.rewardGlow
		boxStroke.Thickness = 4
		TweenService:Create(boxStroke, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Color = C.ch28,
			Thickness = 2,
		}):Play()
	else
		afterTyping = nil
		typeSerial += 1
		typing = false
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
	typeSerial += 1
	typing = false
	local root = layer
	if root then
		root.Visible = false
		root:SetAttribute("LineKey", nil)
		stopVoice()
	end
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
