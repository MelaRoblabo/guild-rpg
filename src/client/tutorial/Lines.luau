--!strict
-- 受付嬢の文と声を端末の言語で引く（D-377・D-384・D-437）。会話（TutorialFlow）とあとの案内（Hints）で使う。
--   文：Tutorial.luau に訳がある7言語はそれを、ない言語（ar・hi・it・ko・nl・pl・th・vi）はローカライズ表の Tutorial.<行ID> を出す。
--   声：Tutorial.luau の voice にある言語だけ（ないときは英語の声）。
-- ほかの画面の部品を require しない（どこからでも呼べるように）。
-- 声は設定の音量とオンオフに従う（D-377）。切っている・音量 0 のときは声なし（自動で進む行も声を待たない）。

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

local Game = require("@game/ReplicatedStorage/Core/Game")
local Art = require("../ui/Art")
local Loc = require("../ui/Loc")
local Session = require("../Session")
local master = require("../Master")

local Lines = {}

local T = master.tutorial

-- 今の言語（2文字）。Tutorial.luau に文を持つ7言語でなければ "en"（声と、持っている文を選ぶ）
--   表（Loc）と同じ言語を使う（画面の文とチュートリアルの文が別の言語にならないように）
function Lines.lang(): string
	local code = Loc.lang()
	return if table.find(T.languages, code) then code else "en"
end

function Lines.text(id: string): string
	local row = T.text[id]
	if row == nil then
		return id
	end
	local own = row[Lines.lang()]
	if own and Lines.lang() ~= "en" then
		return own
	end
	-- Tutorial.luau にない言語は表から（表に訳がない・英語なら英語の文：D-437）
	return Loc.text("Tutorial." .. id, row.en or id)
end

-- 受付嬢の表情の絵（normal / smile / surprise / worried：D-380・D-385）。絵がなければいつもの絵
function Lines.faceImage(face: string?): string?
	return (if face then Art.npc("npc_receptionist_" .. face) else nil) or Art.npc("npc_receptionist")
end

-- 設定の声の音量（0〜1）。声を切っているときは 0（D-377）
function Lines.volume(): number
	local view = Session.view
	if view == nil then
		return 1
	end
	local ok, p = pcall(Game.query.preferences, view, master)
	if not ok or p == nil then
		return 1
	end
	if p.voice == false then
		return 0
	end
	return math.clamp(p.voiceVolume / math.max(1, master.K.volumeSteps), 0, 1)
end

-- 今の言語の声のアセット（設定にかかわらず。まだ録っていない行は nil。ない言語は英語の声：D-377）
local function assetFor(id: string): string?
	local row = T.voice and T.voice[id]
	if type(row) ~= "table" then
		return nil
	end
	return row[Lines.lang()] or row.en
end

-- 鳴らす声のアセット（声を切っている・音量 0 のときは nil：D-377）
function Lines.voice(id: string): string?
	if Lines.volume() <= 0 then
		return nil
	end
	return assetFor(id)
end

-- 声の Sound はアセットごとに1つ作って使い回す（行が出るたびに読み込むと、文より声が 0.5〜1 秒遅れる）
local sounds: { [string]: Sound } = {}
function Lines.sound(asset: string): Sound
	local s = sounds[asset]
	if s == nil then
		local made = Instance.new("Sound")
		made.Name = "NoraVoice"
		made.SoundId = asset
		made.Volume = Lines.volume()
		made.Parent = SoundService
		sounds[asset] = made
		s = made
	end
	return s :: Sound
end

-- 設定を変えたら、鳴っている声にもすぐ効かせる（切ったら止める）
Session.changed:connect(function()
	local v = Lines.volume()
	for _, s in sounds do
		s.Volume = v
		if v <= 0 and s.IsPlaying then
			s:Stop()
		end
	end
end)

-- 今の言語の声を全部先に読み込んでおく（チュートリアルとあとの案内の始めに1回）
local preloaded = false
function Lines.preload()
	if preloaded then
		return
	end
	preloaded = true
	local list: { any } = {}
	for id in T.voice or {} do
		local asset = assetFor(id) -- あとで声をオンにしても遅れないよう、切っていても読み込む
		if asset then
			table.insert(list, Lines.sound(asset))
		end
	end
	-- 表情の絵も（行ごとに替えたときにちらつかないように）
	for _, face in { "normal", "smile", "surprise", "worried" } do
		local img = Lines.faceImage(face)
		if img then
			table.insert(list, img)
		end
	end
	if #list > 0 then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		end)
	end
end

return Lines
