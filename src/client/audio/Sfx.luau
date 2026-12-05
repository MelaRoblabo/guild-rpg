--!strict
-- 効果音を鳴らす（D-393。表は src/data/Sounds.luau、間引きと音程は SfxGate）。
--   Sfx.play(key)  鍵の音を1回鳴らす。まだ選んでいない音・読み込めない音（消された音など）は黙って飛ばす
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
		s.Volume = master.sounds.sounds[key].volume or 1
		s.SoundGroup = ensureGroup()
		s.Parent = ensureGroup()
		templates[key] = s
		t = s
	end
	return t :: Sound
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
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	local length = master.sounds.sounds[key].length
	if length then
		-- 長い音は頭だけ：length 秒で小さくして止める
		task.delay(length, function()
			if s.Parent then
				local tw = TweenService:Create(s, TweenInfo.new(FADE), { Volume = 0 })
				tw.Completed:Once(function()
					s:Destroy()
				end)
				tw:Play()
			end
		end)
	end
	task.delay(10, function()
		if s.Parent then
			s:Destroy()
		end
	end)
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
