--!strict
-- BGM を鳴らす（D-392。表は src/data/Music.luau、どの曲かは MusicPlan）。
--   - 曲ごとに Sound を1つ作って SoundService に置き、使い回す（止めた main は続きから）。
--   - 切り替えは、前の曲を fadeSeconds で小さくして止め、同時に次の曲を 0 から大きくする（バチッと切り替えない）。
--   - 音量は設定の音楽の音量（musicVolume ÷ volumeSteps）× Music.volume。設定を変えたらすぐ合わせる。
--   - 見るもの：ギルドの画面が開いているか（Nav）、地図のレイドボス・旅の商人・伝説の鍛冶屋・レアダンジョン（Game.query の presence。
--     チュートリアル中は地図のイベントを出さないので見ない：Interrupts）、曲の終わり（Sound.Ended）。1秒ごとと、画面が変わったときに決め直す。

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Interrupts = require("../tutorial/Interrupts")
local MusicPlan = require("./MusicPlan")
local Nav = require("../ui/Nav")
local Session = require("../Session")
local master = require("../Master")

local Music = {}

local M = master.music
local sounds: { [string]: Sound } = {}
local tweens: { [string]: Tween } = {}
local active: string? = nil
local plan: any = nil
local rng = Random.new()
local muted = false -- 確定演出の無音（Sfx.hush）の間は鳴らさない
local ducks = 0 -- BGM を下げて聞かせる効果音（ジングル）が鳴っている数（D-453）

-- 設定の音楽の音量（0〜1）× 表の音量
local function targetVolume(): number
	if muted or ducks > 0 then
		return 0
	end
	local ratio = 1
	local view = Session.view
	if view then
		local ok, p = pcall(Game.query.preferences, view, master)
		if ok and p and type(p.musicVolume) == "number" then
			ratio = math.clamp(p.musicVolume / math.max(1, master.K.volumeSteps), 0, 1)
		end
	end
	return M.volume * ratio
end

local function fadeTo(id: string, volume: number, after: (() -> ())?, seconds: number?)
	local s = sounds[id]
	if tweens[id] then
		tweens[id]:Cancel()
	end
	local tw =
		TweenService:Create(s, TweenInfo.new(seconds or M.fadeSeconds, Enum.EasingStyle.Linear), { Volume = volume })
	tweens[id] = tw
	tw.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			tweens[id] = nil
			if after then
				after()
			end
		end
	end)
	tw:Play()
end

local onEnded: (string) -> ()

local function sound(id: string): Sound
	local s = sounds[id]
	if s == nil then
		local made = Instance.new("Sound")
		made.Name = "BGM_" .. id
		made.SoundId = M.tracks[id].asset
		made.Looped = false
		made.Volume = 0
		made.Parent = SoundService
		made.Ended:Connect(function()
			onEnded(id)
		end)
		sounds[id] = made
		s = made
	end
	return s :: Sound
end

local function play(out: any)
	local id = out.track
	if id == active and not out.fromStart then
		return
	end
	local s = sound(id)
	if id == active then
		-- 同じ曲を頭から（ギルドの曲・main の次がまた同じ曲）：音量はそのまま
		s.TimePosition = 0
		s:Play()
		return
	end
	-- 前の曲は小さくして止める（続きは残る）
	local old = active
	if old then
		fadeTo(old, 0, function()
			if active ~= old then
				sounds[old]:Pause()
			end
		end)
	end
	active = id
	if out.fromStart then
		s.TimePosition = 0
		s:Play()
	elseif s.IsPaused then
		s:Resume()
	else
		s:Play()
	end
	fadeTo(id, targetVolume())
end

local function inGuild(): boolean
	for _, id in M.guildScreens do
		if Nav.has(id) then
			return true
		end
	end
	return false
end

local function firstSlot(list: { any }): number?
	local p = list[1]
	return if p then p.eventSlot else nil
end

local function step(ended: string?)
	local view = Session.view
	local raid, merchant, smith, rare = nil, nil, nil, nil
	if view and Interrupts.allowed("mapEvent") then
		local now = Session.now()
		local okR, r = pcall(Game.query.raidPresence, view, now, master)
		local okM, mp = pcall(Game.query.merchantPresence, view, now, master)
		local okS, sp = pcall(Game.query.smithPresence, view, now, master)
		local okD, dp = pcall(Game.query.rarePresence, view, now, master)
		raid = if okR then firstSlot(r) else nil
		merchant = if okM then firstSlot(mp) else nil
		smith = if okS then firstSlot(sp) else nil
		rare = if okD then firstSlot(dp) else nil
	end
	play(plan:step({
		inGuild = inGuild(),
		raid = raid,
		merchant = merchant,
		smith = smith,
		rareDungeon = rare,
		ended = ended,
	}))
end

onEnded = function(id: string)
	if id == active then
		step(id)
	end
end

-- 確定演出の「止まる・無音」（D-321）。true で今の曲をすぐ消し、false でフェードで戻す
function Music.setMuted(on: boolean)
	muted = on
	if active then
		if on then
			if tweens[active] then
				tweens[active]:Cancel()
				tweens[active] = nil
			end
			sounds[active].Volume = 0
		else
			fadeTo(active, targetVolume())
		end
	end
end

-- ジングルを聞かせる間 BGM を下げる（D-453）。duckFadeSeconds で 0 へ。返す関数を呼ぶと fadeSeconds で戻す（何度呼んでも1回だけ）
function Music.duck(): () -> ()
	ducks += 1
	if active then
		fadeTo(active, 0, nil, M.duckFadeSeconds)
	end
	local released = false
	return function()
		if released then
			return
		end
		released = true
		ducks -= 1
		if ducks == 0 and active and not muted then
			fadeTo(active, targetVolume())
		end
	end
end

function Music.start()
	if plan then
		return
	end
	plan = MusicPlan.new(M, function(n: number): number
		return rng:NextInteger(1, n)
	end)
	Nav.changed:connect(function()
		step(nil)
	end)
	Session.changed:connect(function()
		-- 設定の音量を変えたとき（切り替えの途中でなければ）
		if active and tweens[active] == nil then
			sounds[active].Volume = targetVolume()
		end
	end)
	task.spawn(function()
		while true do
			step(nil)
			task.wait(1)
		end
	end)
end

return Music
