--!strict
-- あとの案内（D-379・D-383。見本：デザインキャンバスの TutHint）。
--   チュートリアルの後、初めての場面で1回だけ、受付嬢が上の帯の下の真ん中に1行だけ出る。
--   声あり・文はタイプライター風（D-382）・数秒で消える・操作を止めない（押せる部品を持たない）。
--   出し終えたら HintSeen をサーバーへ送り、二度と出さない（state.tutorial.hintsSeen）。
--   きっかけ：
--     状態で決まるもの（Tutorial.stateTriggers）…… 要約が変わるたびに見る（2つ目のパーティ枠・転生・倉庫）
--     画面が知らせるもの（Hints.trigger）……………… raidAppeared・rareDungeonAppeared（EventWorld）・riskyForecast（行き先の目安）・
--                                                   greatCampChoice（大型ダンジョンのキャンプの面）・
--                                                   smithAppeared（EventWorld）・smithOpened（鍛冶の面）
--   同時に来たら1つずつ順に出す。
--   ログインのまとめ・カレンダー・プレイ時間などの窓が出ている間は待ち、閉じてから出して声を鳴らす（D-456。窓かは Hub が setBusy で渡す）。
--   続けて出す行（talk）がある案内は、上の1行ではなく、会話の小さい枠（左下・押して次へ）で続けて出す（D-455）。

local TweenService = game:GetService("TweenService")

local Tutorial = require("@game/ReplicatedStorage/Core/Tutorial")
local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Interrupts = require("./Interrupts")
local Lines = require("./Lines")
local NoraTalk = require("./NoraTalk")
local Root = require("../ui/Root")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Typewriter = require("./Typewriter")
local master = require("../Master")

local C = Tokens.color
local new = Create.new

local Hints = {}

local Z = 890 -- 会話の枠（900）の下・画面（Nav の層）の上
local W, H = 560, 96 -- 左上のパーティの札（宝箱のボタンまで）に重ならない幅。会話の小さい枠と同じ
local FACE = 78
local HOLD_SECONDS = 4 -- 出し終えてから消えるまで（声がそれより長ければ声の終わりまで）
local GAP_SECONDS = 0.6 -- 続けて出すときの間

local BY_TRIGGER: { [string]: any } = {}
for _, h in master.tutorial.hints do
	BY_TRIGGER[h.trigger] = h
end

local busy: () -> boolean = function()
	return false
end

-- 窓が出ているか（D-456）。Hub が差し込む（ほかの画面の部品を require しないため）
function Hints.setBusy(f: () -> boolean)
	busy = f
end

local queued: { [string]: boolean } = {} -- 出した・出す予定の行（サーバーの記録が届くまでの二重出しを防ぐ）
local queue: { any } = {}
local running = false
local frame: Frame? = nil
local textLabel: TextLabel
local faceImg: ImageLabel? = nil -- 案内の顔（案内の表情で替える：D-380）
local speaker: TextLabel
local plateFill: Frame? = nil -- 枠の部品の面（出入りで薄くする）
local plateRim: ImageLabel? = nil -- 枠の部品の縁の絵

-- 枠の部品の面と縁の透明度を t へ（time 0 ならすぐ。D-395：枠そのものは透明なので中の部品を薄くする）
local function fade(t: number, time: number, style: Enum.EasingStyle, dir: Enum.EasingDirection)
	local info = TweenInfo.new(time, style, dir)
	local fill = plateFill
	if fill then
		if time > 0 then
			TweenService:Create(fill, info, { BackgroundTransparency = t }):Play()
		else
			fill.BackgroundTransparency = t
		end
	end
	local rim = plateRim
	if rim then
		if time > 0 then
			TweenService:Create(rim, info, { ImageTransparency = t }):Play()
		else
			rim.ImageTransparency = t
		end
	end
end

local function build(): Frame
	-- 枠：会話の枠と同じ暗い木の四角い札の部品（D-395）。出入りの薄さは部品の面と縁で変える（fade）
	local holder, holderFill = Components.skin("plate", {
		name = "NoraHint",
		anchor = Vector2.new(0.5, 0),
		size = UDim2.fromOffset(W, H),
		material = "wood",
	})
	local f = holder :: Frame
	f.Visible = false
	f.ZIndex = Z
	f.Parent = Root.canvas
	plateFill = holderFill
	plateRim = f:FindFirstChild("Rim") :: ImageLabel?
	-- 顔の枠はくぼんだ溝の部品（D-395）。絵は溝の面の中で切り抜く
	local face, faceFill = Components.skin("well", {
		name = "Face",
		position = UDim2.fromOffset(9, 9),
		size = UDim2.fromOffset(FACE, FACE),
		material = "well",
	})
	face.ZIndex = Z + 1
	faceFill.ClipsDescendants = true
	face.Parent = f
	local art: Frame = new("Frame", {
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -5),
		Size = UDim2.fromOffset(172, 202),
		ZIndex = 2,
		Parent = faceFill,
	})
	local img = Art.put(art, Lines.faceImage("normal"))
	faceImg = img
	if img then
		img.ZIndex = Z + 1
	end
	textLabel = new("TextLabel", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(FACE + 24, 8),
		Size = UDim2.new(1, -(FACE + 24 + 50), 1, -16),
		Text = "",
		TextSize = 24,
		TextColor3 = C.inkLight,
		FontFace = Tokens.font.bodyStrong,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		LineHeight = 1.1,
		ZIndex = Z + 1,
		Parent = f,
	})
	speaker = new("TextLabel", {
		Name = "Speaker",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(28, 24),
		Text = "🔊",
		TextSize = 20,
		TextColor3 = C.inkLight,
		Visible = false,
		ZIndex = Z + 1,
		Parent = f,
	})
	frame = f
	return f
end

local function topPos(lift: number): UDim2
	return UDim2.new(0.5, 0, 0, Root.bandBottom() + 6 + lift)
end

-- 続けて出す案内（D-455）：会話の小さい枠で1行ずつ、押したら次へ。最後の行を押したら閉じる
local function showTalk(h: any)
	local rows = { { id = h.id, face = h.face } }
	for _, t in h.talk do
		table.insert(rows, t)
	end
	for _, r in rows do
		local nextPressed = false
		NoraTalk.show({
			text = Lines.text(r.id),
			face = r.face,
			advance = "tap",
			dock = "compact",
			voice = Lines.voice(r.id),
			onNext = function()
				nextPressed = true
			end,
		}, "hint:" .. r.id)
		while not nextPressed do
			task.wait(0.05)
		end
	end
	NoraTalk.hide()
end

-- 1つ出して、消えるまで待つ（呼ぶのは runQueue の中だけ）
local function showOne(h: any)
	if h.talk then
		showTalk(h)
		return
	end
	local f = frame or build()
	local text = Lines.text(h.id)
	local faceArt = Lines.faceImage(h.face) -- 案内の表情（D-380）
	if faceImg and faceArt then
		faceImg.Image = faceArt
	end
	textLabel.AutoLocalize = false -- 字幕は訳した文をそのまま出す（D-377 ④）
	textLabel.Text = text
	local size = 24
	textLabel.TextSize = size
	while not textLabel.TextFits and size > 17 do
		size -= 1
		textLabel.TextSize = size
	end
	-- 出す（上から少し降りてくる）
	f.Position = topPos(-16)
	fade(0.2, 0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	f.Visible = true
	TweenService:Create(f, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = topPos(0),
	}):Play()
	fade(0, 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local sound: Sound? = nil
	local voice = Lines.voice(h.id)
	if voice then
		local s = Lines.sound(voice) -- 先に読み込んである（Lines.preload）
		sound = s
		speaker.Visible = true
		s.TimePosition = 0
		s:Play()
	end
	local typed = false
	Typewriter.start(textLabel, text, function()
		typed = true
	end)
	while not typed do
		task.wait(0.05)
	end
	task.wait(HOLD_SECONDS)
	local s = sound
	if s then
		while s.IsPlaying do
			task.wait(0.1)
		end
	end
	speaker.Visible = false
	-- 消す（上へ少し戻りながら）
	local out = TweenService:Create(f, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = topPos(-16),
	})
	fade(1, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	textLabel.Text = ""
	out:Play()
	out.Completed:Wait()
	f.Visible = false
end

local function runQueue()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			if not Interrupts.allowed("hint") then
				break -- チュートリアルに戻ることはないが、念のため止める
			end
			-- 窓が閉じるまで待つ（閉じてから出して声を鳴らす：D-456）。同じ更新で開く窓・見せ場が先に立つよう、少し待ってから見る
			task.wait(0.2)
			while busy() do
				task.wait(0.3)
			end
			local h = table.remove(queue, 1)
			Session.send({ type = "HintSeen", id = h.id })
			showOne(h)
			task.wait(GAP_SECONDS)
		end
		running = false
	end)
end

local function seen(id: string): boolean
	local v = Session.view
	return queued[id] == true or (v ~= nil and Tutorial.hintSeen(v, id))
end

-- 画面からのきっかけ（raidAppeared・rareDungeonAppeared・riskyForecast・greatCampChoice）。チュートリアル中・出し終えた案内は何もしない
function Hints.trigger(trigger: string)
	local h = BY_TRIGGER[trigger]
	if h == nil or not Interrupts.allowed("hint") or seen(h.id) then
		return
	end
	queued[h.id] = true
	table.insert(queue, h)
	runQueue()
end

local function checkState()
	local v = Session.view
	if v == nil or not Interrupts.allowed("hint") then
		return
	end
	for trigger in Tutorial.stateTriggers(v, master) do
		Hints.trigger(trigger)
	end
end

function Hints.mount()
	Lines.preload()
	Session.changed:connect(function()
		checkState()
	end)
	checkState()
end

return Hints
