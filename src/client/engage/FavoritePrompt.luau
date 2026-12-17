--!strict
-- お気に入りを勧める（D-462）。初日の慣れてきたころ（チュートリアルのあとのオンラインの帰還が数回）に、受付嬢が1行で聞く。
--   - 受付嬢の小さい枠（NoraTalk の compact、左下）と、右下に金の Favorite・茶の Later（D-219：メインは右下、サブはその左）。
--     後ろは薄い幕で、ほかの操作は止める（2つのどちらかを押すまで）。
--   - Favorite を押したときだけ Roblox のお気に入りの窓（AvatarEditorService:PromptSetFavorite。ゲームのプレイスの番号）を出す。
--     どちらを押しても MarkFavorite を送る（Later なら次の接続でもう1回：core の Engage）。お礼はない。
--   - いつ出すかはサーバーが要約の engage.favoriteDue で知らせる。画面・窓・演出・会話が出ている間は待つ（D-456 と同じ待ち方）。

local AvatarEditorService = game:GetService("AvatarEditorService")

local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Interrupts = require("../tutorial/Interrupts")
local Loc = require("../ui/Loc")
local LoginSequence = require("../hub/LoginSequence")
local Nav = require("../ui/Nav")
local NoraTalk = require("../tutorial/NoraTalk")
local RewardBurst = require("../ui/RewardBurst")
local Root = require("../ui/Root")
local Screen = require("../screens/Screen")
local Session = require("../Session")
local Tokens = require("../ui/Tokens")
local Words = require("../ui/Words")

local C = Tokens.color
local new = Create.new

local FavoritePrompt = {}

local Z = 895 -- 幕：会話の枠（900）の下・画面（Nav の層）の上
local Z_BUTTONS = 905 -- 2つのボタン：会話の枠（画面いっぱいの層）より上でないと押せない
local showing = false
local askedThisSession = false -- 1回の接続で聞くのは1回だけ（記録が届く前に要約が変わっても出し直さない）

-- 割り込んでよいか（画面・窓・演出・会話が出ていない）
local function idle(): boolean
	return Nav.depth() == 0
		and not RewardBurst.active()
		and LoginSequence.idle()
		and not NoraTalk.visible()
		and Interrupts.allowed("popup")
end

local function due(): boolean
	local v = Session.view
	return v ~= nil and type(v.engage) == "table" and v.engage.favoriteDue == true
end

local function show()
	local layer: TextButton = new("TextButton", {
		Name = "FavoritePrompt",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.scrim,
		BackgroundTransparency = 0.3, -- 後ろ（宝箱のボタンなど）を沈めて、2つのボタンだけを見せる
		ZIndex = Z,
		Parent = Root.canvas,
	})
	NoraTalk.show({
		text = Loc.words("engage.favoriteLine"),
		face = "smile",
		advance = "action",
		dock = "compact",
	}, "engage:favorite")
	local host: Frame = new("Frame", {
		Name = "FavoritePromptButtons",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = Z_BUTTONS,
		Parent = Root.canvas,
	})
	local actions = Screen.actionRow(host)
	local done = false
	local function finish(favorite: boolean)
		if done then
			return
		end
		done = true
		askedThisSession = true
		Session.send({ type = "MarkFavorite" })
		NoraTalk.hide()
		layer:Destroy()
		host:Destroy()
		showing = false
		if favorite then
			local ok, err = pcall(function()
				AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
			end)
			if not ok then
				warn(`[FavoritePrompt] お気に入りの窓を出せなかった：{err}`)
			end
		end
	end
	local later = Components.button({
		kind = "brown",
		width = 180,
		height = 66,
		label = Words.engage.later,
		name = "Later",
		glyph = "B",
		onClick = function()
			finish(false)
		end,
	})
	later.LayoutOrder = 1
	later.Parent = actions
	local fav = Components.button({
		kind = "gold",
		width = 280,
		icon = "@special",
		label = Words.engage.favorite,
		name = "Favorite",
		glyph = "A",
		onClick = function()
			finish(true)
		end,
	})
	fav.LayoutOrder = 2
	fav.Parent = actions
end

local function check()
	if showing or askedThisSession or not due() then
		return
	end
	showing = true
	task.spawn(function()
		-- 同じ更新で開く窓・演出が先に立つよう、少し待ってから見る
		task.wait(1)
		while not idle() do
			task.wait(0.5)
		end
		if not due() then
			showing = false
			return
		end
		show()
	end)
end

function FavoritePrompt.mount()
	Session.changed:connect(check)
	check()
end

return FavoritePrompt
