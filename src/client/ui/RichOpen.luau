--!strict
-- 画面を開いたときの共通の動き（D-526 をほかの画面へ広げる）。Nav が画面を置いたあとに呼ぶ。
--   窓が奥からせり出し、一覧の絵と棒が順に出て、並んだカードを光が順に渡り、右下のボタンが下から上がり、最後に金のボタンを光が横切る。
--   位置と大きさの最後の値は変えない。「点滅を減らす」なら動かさない（Rich の側で見る）。
-- 自分の開き方を持つ画面（冒険者の詳細・編成・求人票から先・開封・転生・転職・受け取りの演出など）は入れない。

local Rich = require("./Rich")
local Root = require("./Root")

local RichOpen = {}

local SCREENS = {
	AdvList = true,
	AutoSell = true,
	ChestEquip = true,
	ChestList = true,
	DungeonPanel = true,
	DungeonPick = true,
	EquipSelect = true,
	Expand = true,
	GreatCamp = true,
	GuildHall = true,
	GuildHelp = true,
	GuildTraining = true,
	HireDesk = true,
	Merchant = true,
	PartyPanel = true,
	Post = true,
	Quests = true,
	RebirthCompare = true,
	RebirthHelp = true,
	Settings = true,
	Shop = true,
	Smith = true,
	StatHelp = true,
	Warehouse = true,
}
local MAX_WELLS, MAX_BARS, MAX_ITEMS = 14, 10, 18 -- 順に出す物の数（多いと出そろうのが遅い）

-- 窓（Components.panel）か
local function isPanel(g: Instance): boolean
	return g:FindFirstChild("Shadow") ~= nil and g:FindFirstChild("Frame") ~= nil
end

-- 親の並べ方（UIListLayout など）で位置が決まる部品か
local function laidOut(g: GuiObject): boolean
	local p = g.Parent
	return p ~= nil and p:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil
end

-- 画面（窓の一覧なら窓）の中に見えているか
local function onScreen(g: GuiObject): boolean
	local clip = g:FindFirstAncestorWhichIsA("ScrollingFrame")
	if clip == nil then
		return true
	end
	local y, h = g.AbsolutePosition.Y, g.AbsoluteSize.Y
	return y + h > clip.AbsolutePosition.Y and y < clip.AbsolutePosition.Y + clip.AbsoluteWindowSize.Y
end

function RichOpen.play(id: string, frame: GuiObject)
	if not SCREENS[id] then
		return
	end
	local panels: { GuiObject } = {}
	local rows: { GuiObject } = {}
	local wells: { GuiObject } = {}
	local bars: { GuiObject } = {}
	local items: { GuiObject } = {} -- 並んだカード・行
	local main: GuiObject? = nil
	-- 並べ方で位置が決まる物は動かせない（隣がずれる）ので、光だけを渡す。窓の外に並ぶ札は、並びごと寄せる
	local function item(c: GuiObject, inPanel: boolean)
		local size = c.AbsoluteSize / Root.frame.scale
		local long = size.X > 300
		if #items >= MAX_ITEMS or size.X < 80 or size.Y < 70 or not (inPanel or long) then
			return
		end
		if c:FindFirstChildWhichIsA("UIGridStyleLayout") or not onScreen(c) then
			return
		end
		table.insert(items, c)
		local list = c.Parent :: GuiObject
		if
			not inPanel
			and not table.find(panels, list)
			and not laidOut(list)
			and list.Size ~= UDim2.fromScale(1, 1)
			and list:FindFirstChildOfClass("UIScale") == nil
		then
			table.insert(panels, list)
		end
	end
	local function look(parent: Instance, inPanel: boolean)
		for _, c in parent:GetChildren() do
			if c:IsA("GuiObject") and c.Visible then
				local inside = inPanel
				if c:IsA("GuiButton") and c.Name ~= "Face" and laidOut(c) then
					item(c, inPanel)
				end
				if c:GetAttribute("Sfx") == "ui_tap_main" and main == nil then
					main = c.Parent :: GuiObject -- 金のボタン
				elseif not inPanel and isPanel(c) then
					inside = true
					if not laidOut(c) and c:FindFirstChildOfClass("UIScale") == nil then
						table.insert(panels, c)
					end
				elseif c.Name == "PickupArt" or (id == "HireDesk" and c.Name == "Info") then
					table.insert(panels, c) -- 今週の訪問者の絵と名前
				elseif not inPanel and c.Name == "Actions" then
					table.insert(rows, c)
				elseif id == "Shop" and c.Name == "Art" then
					table.insert(wells, c) -- 棚の品
				elseif c.Name == "Icon" and #wells < MAX_WELLS and not laidOut(c) and onScreen(c) then
					if c:FindFirstChildOfClass("UIScale") == nil then
						table.insert(wells, c)
					end
				elseif c.Name == "Fill" and parent.Name == "Bar" and #bars < MAX_BARS then
					table.insert(bars, c)
				end
				look(c, inside)
			end
		end
	end
	look(frame, false)
	local center = Root.canvas.AbsolutePosition.X + Root.canvas.AbsoluteSize.X / 2
	for i, p in panels do
		-- 並んだ窓は、それぞれ外側から寄ってくる。1枚だけの窓はまっすぐせり出す
		local side = p.AbsolutePosition.X + p.AbsoluteSize.X / 2 - center
		Rich.rise(
			p,
			(i - 1) * 0.04,
			if #panels == 1 then 0 else math.sign(side) * 40,
			p:FindFirstChildWhichIsA("UIGridLayout", true) ~= nil
		)
	end
	for i, c in items do
		Rich.sheen(c, 8, 20, 0.35, 0.2 + i * 0.035)
	end
	Rich.enter({ rows = rows, bars = bars, wells = wells, main = main })
end

return RichOpen
