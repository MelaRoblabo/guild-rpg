--!strict
-- 効果音を鳴らす（D-393。表は src/data/Sounds.luau、間引きと音程は SfxGate）。
--   Sfx.play(key)  鍵の音を1回鳴らす。まだ選んでいない音・読み込めない音（消された音など）は黙って飛ばす
--   Sfx.loop(key)  ループの音（地鳴り・溜め・部屋の空気など）を鳴らし続ける。戻り値の関数で止める（0.2 秒で小さくして）
--   Sfx.attach(key, inst)  3D の音：地図の物（inst）から鳴らし続ける（ループ）。聞こえる範囲は表の minDistance・maxDistance。
--                  戻り値は (止める関数, 消す・戻す関数(muted))。物の中の BasePart に置く
--   Sfx.hush(on)   確定演出の「止まる・無音」（D-321）：on で鳴っている効果音を全部止め、BGM も消す。false で BGM を戻す。
--                  無音の間に新しく鳴らした音（鼓動など）は鳴る
--   Sfx.start()    SoundGroup「SE」を作り、設定の効果音の音量に合わせる。ボタンを押した音をつなぐ
--
-- ボタンの音：PlayerGui の中のボタン（GuiButton）を押すと、ボタンの属性 Sfx の鍵を鳴らす（なければ ui_tap）。
--   属性は Components が付ける（金のメイン＝ui_tap_main、閉じる×＝ui_back、スイッチ＝ui_toggle）。"none" は鳴らさない。
--   属性がなく名前が Tab_ で始まるボタンはタブ（ui_tab）
--   （押せないボタンは Motion.reason が ui_disabled を鳴らすので none）。

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Session = require("../Session")
local SfxGate = require("./SfxGate")
local master = require("../Master")

local Sfx = {}

local FADE = 0.2 -- length で止めるときに小さくする秒（Sounds.luau の length の説明と同じ）

local gate = SfxGate.new(master.sounds)
local rng = Random.new()
local group: SoundGroup? = nil
local templates: { [string]: Sound } = {}
local playing: { [Sound]: boolean } = {} -- 鳴っている写し（hush で止める）

local function ratio(): number
	local view = Session.view
	if view then
		local ok, p = pcall(Game.query.preferences, view, master)
		if ok and p and type(p.soundVolume) == "number" then
			return p.soundVolume / math.max(1, master.K.volumeSteps)
		end
	end
	return 1
end

local function ensureGroup(): SoundGroup
	if group == nil then
		local found = SoundService:FindFirstChild("SE")
		if found and found:IsA("SoundGroup") then
			group = found
			return found
		end
		local g = Instance.new("SoundGroup")
		g.Name = "SE"
		g.Volume = gate:groupVolume(ratio())
		g.Parent = SoundService
		group = g
	end
	return group :: SoundGroup
end

local function template(key: string, asset: string): Sound
	local t = templates[key]
	if t == nil then
		local s = Instance.new("Sound")
		s.Name = "SE_" .. key
		s.SoundId = asset
		s.Volume = gate:volume(key)
		s.SoundGroup = ensureGroup()
		s.Parent = ensureGroup()
		templates[key] = s
		t = s
	end
	return t :: Sound
end

local function fadeOut(s: Sound)
	if s.Parent == nil then
		return
	end
	local tw = TweenService:Create(s, TweenInfo.new(FADE), { Volume = 0 })
	tw.Completed:Once(function()
		s:Destroy()
	end)
	tw:Play()
end

-- 音を先に読み込んでおく（鳴らさない）。初めて鳴らす瞬間に遅れると困る演出で使う
function Sfx.prepare(keys: { string })
	for _, key in keys do
		local asset = gate:asset(key)
		if asset then
			template(key, asset)
		end
	end
end

function Sfx.play(key: string)
	local asset = gate:asset(key)
	if asset == nil or not gate:allow(key, os.clock()) then
		return
	end
	local t = template(key, asset)
	-- 重ねて鳴らせるように写しを鳴らし、終わったら消す
	local s = t:Clone()
	s.PlaybackSpeed = gate:speed(key, rng:NextNumber())
	s.Parent = t.Parent
	playing[s] = true
	s.Destroying:Once(function()
		playing[s] = nil
	end)
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	if gate:ducksMusic(key) then
		-- ジングル：鳴っている間 BGM を下げ、鳴り終わったら戻す（D-453）
		local release = (require("./Music") :: any).duck()
		s.Destroying:Once(release)
	end
	local length = gate:length(key)
	if length then
		-- 長い音は頭だけ：length 秒で小さくして止める
		task.delay(length, function()
			fadeOut(s)
		end)
	end
	task.delay(10, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

function Sfx.loop(key: string): () -> ()
	local asset = gate:asset(key)
	if asset == nil then
		return function() end
	end
	local s = template(key, asset):Clone()
	s.Looped = true
	s.PlaybackSpeed = gate:speed(key, 0.5)
	s.Parent = ensureGroup()
	playing[s] = true
	s.Destroying:Once(function()
		playing[s] = nil
	end)
	s:Play()
	return function()
		fadeOut(s)
	end
end

-- 物の中の、音を置ける BasePart（物そのもの・PrimaryPart・中の最初の BasePart）
local function partOf(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") and inst.PrimaryPart then
		return inst.PrimaryPart
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

function Sfx.attach(key: string, inst: Instance): (() -> (), (boolean) -> ())
	local asset = gate:asset(key)
	local part = partOf(inst)
	if asset == nil or part == nil then
		return function() end, function(_m: boolean) end
	end
	local row = master.sounds.sounds[key]
	local base = gate:volume(key)
	local s = template(key, asset):Clone()
	s.Looped = true
	s.PlaybackSpeed = gate:speed(key, 0.5)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = row.minDistance or 10
	s.RollOffMaxDistance = row.maxDistance or 100
	s.TimePosition = rng:NextNumber(0, 1) * math.max(s.TimeLength, 0) -- いくつも鳴るときに揃わないように
	s.Parent = part
	playing[s] = true
	s.Destroying:Once(function()
		playing[s] = nil
	end)
	s:Play()
	local muted = false
	return function()
		fadeOut(s)
	end, function(m: boolean)
		if m == muted or s.Parent == nil then
			return
		end
		muted = m
		TweenService:Create(s, TweenInfo.new(FADE), { Volume = if m then 0 else base }):Play()
	end
end

function Sfx.hush(on: boolean)
	if on then
		local list = {}
		for s in playing do
			table.insert(list, s)
		end
		for _, s in list do
			s:Destroy()
		end
	end
	local Music = require("./Music") :: any
	Music.setMuted(on)
end

local function hook(b: GuiButton)
	b.Activated:Connect(function()
		local key = b:GetAttribute("Sfx")
		if key == "none" then
			return
		end
		if type(key) ~= "string" then
			-- タブ（名前が Tab_ で始まるボタン：倉庫・宝箱の一覧・装備の選択）
			key = if string.sub(b.Name, 1, 4) == "Tab_" then "ui_tab" else "ui_tap"
		end
		Sfx.play(key :: string)
	end)
end

local started = false
function Sfx.start()
	if started then
		return
	end
	started = true
	ensureGroup()
	Session.changed:connect(function()
		ensureGroup().Volume = gate:groupVolume(ratio())
	end)
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, d in gui:GetDescendants() do
		if d:IsA("GuiButton") then
			hook(d)
		end
	end
	gui.DescendantAdded:Connect(function(d)
		if d:IsA("GuiButton") then
			hook(d)
		end
	end)
end

return Sfx
