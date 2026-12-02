--!strict
-- 送り出しの目安の札（D-352）。4本の目盛り（段が上がるほど多く塗る）＋段の語を、段ごとの色の丸い札に入れる。
-- 行き先の一覧・待機中のパーティの一覧・ダンジョンの面で同じ札を使う（画面ごとに作り分けない）。
--   ForecastTag.make(grade, textSize?)：札の Frame（横は中身に合わせて伸びる）。grade が nil なら nil
--   ForecastTag.grade(view, partyIndex, dungeonId, rare?)：今送ったときの段（Game.query.forecast）。
--     メンバーの実効値・日替わりの特性が同じあいだは前の結果を使う（画面は 0.25 秒ごとに描き直しを確かめるため）

local HttpService = game:GetService("HttpService")

local DailyTrait = require("@game/ReplicatedStorage/Core/DailyTrait")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Components = require("../ui/Components")
local Session = require("../Session")
local master = require("../Master")
local Create = require("../ui/Create")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local ForecastTag = {}

-- 段ごとの 塗る本数・目盛りの色・地の色・語の色
local STYLE = {
	safe = { pips = 1, pip = C.forecastSafe, bg = C.forecastSafeBg, ink = C.forecastSafe },
	fair = { pips = 2, pip = C.forecastFair, bg = C.forecastFairBg, ink = C.forecastFair },
	hard = { pips = 3, pip = C.forecastHard, bg = C.forecastHardBg, ink = C.forecastHard },
	hopeless = { pips = 4, pip = C.forecastHopeless, bg = C.forecastHopelessBg, ink = C.forecastHopeless },
}

local cache: { [string]: { sig: string, grade: string? } } = {}

function ForecastTag.grade(view: any, partyIndex: number, dungeonId: string, rare: boolean?): string?
	if view == nil then
		return nil
	end
	local now = Session.now()
	local snaps = Game.query.partySnapshots(view, partyIndex, master)
	local traitId = if rare then nil else DailyTrait.traitIdFor(dungeonId, now, master)
	local ok, encoded = pcall(HttpService.JSONEncode, HttpService, snaps)
	local sig = (if ok then encoded else tostring(now)) .. "|" .. tostring(traitId)
	local key = partyIndex .. "|" .. dungeonId .. "|" .. tostring(rare == true)
	local hit = cache[key]
	if hit and hit.sig == sig then
		return hit.grade
	end
	local r = Game.query.forecast(view, partyIndex, dungeonId, master, now, rare)
	local grade = if r then r.grade else nil
	cache[key] = { sig = sig, grade = grade }
	return grade
end

function ForecastTag.make(grade: string?, textSize: number?): Frame?
	local st = if grade then (STYLE :: any)[grade] else nil
	if st == nil then
		return nil
	end
	local size = textSize or 21
	local pipH = math.floor(size * 0.8)
	local pipW = math.max(5, math.floor(size * 0.3))
	local tag: Frame = new("Frame", {
		Name = "Forecast",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size + 14),
		BackgroundColor3 = st.bg,
		[CHILDREN] = {
			Components.corner(math.floor((size + 14) / 2)),
			Components.padding(0, math.floor(size * 0.6), 0, math.floor(size * 0.5)), -- 上・右・下・左
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, math.floor(size * 0.35)),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
	tag:SetAttribute("Grade", grade)
	local meter: Frame = new("Frame", {
		Name = "Meter",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(pipW * 4 + 3 * 3, pipH),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = tag,
	})
	for i = 1, 4 do
		new("Frame", {
			Name = "Pip" .. i,
			LayoutOrder = i,
			Size = UDim2.fromOffset(pipW, pipH),
			BackgroundColor3 = if i <= st.pips then st.pip else C.forecastPipOff,
			BackgroundTransparency = if i <= st.pips then 0 else 0.35,
			[CHILDREN] = { Components.corner(2) },
			Parent = meter,
		})
	end
	local word = Components.text({
		text = (Words.forecast :: any)[grade :: string],
		size = size,
		color = st.ink,
		font = Tokens.font.display,
	})
	word.Name = "Word"
	word.LayoutOrder = 2
	word.Parent = tag
	return tag
end

return ForecastTag
