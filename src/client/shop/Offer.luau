--!strict
-- 足りない瞬間の Robux の入口（D-458 ③⑥・D-459）と、買えたときの獲得の演出（D-458 ⑤）
--   place はどの画面の入口か（計測。Track.storeViewed の place）
--   - button：足りない札の横に置く「品の絵＋R$ 値段」のボタン。押すと Roblox の購入画面を重ねる（閉じるとその画面に戻る：D-226 ④）。
--     まだ Roblox の商品がない（robloxId 0）なら押せない色で、押すと理由の吹き出し。
--     品がない（PolicyService で有料の抽選を買えない人の手鏡・チケット）なら nil（入口を出さない）
--   - window：足りなくなった画面を開いたときに1回だけ出す勧めの窓。1日1回まで・最初の接続では出さない（D-458 ⑥。
--     出したらサーバーに MarkOffer を送って記録する）。中身はショップのカードと同じ見た目（紅紫と金：D-459）
--   - start：買えた品（PurchaseGranted）と VIP の毎日の品（VipClaimed）を、ほかの報酬と同じ獲得の演出で見せる（D-269）

local TweenService = game:GetService("TweenService")

local Art = require("../ui/Art")
local Calendar = require("@game/ReplicatedStorage/Core/Calendar")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local Nav = require("../ui/Nav")
local RewardBurst = require("../ui/RewardBurst")
local Root = require("../ui/Root")
local Session = require("../Session")
local Store = require("./Store")
local StoreList = require("./StoreList")
local Tokens = require("../ui/Tokens")
local Track = require("../Track")
local Training = require("@game/ReplicatedStorage/Core/Training")
local Words = require("../ui/Words")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local Offer = {}

local function robux(n: number): string
	return "R$ " .. tostring(n)
end

-- 足りない札の横の入口
function Offer.button(itemId: string, place: string, o: { width: number?, height: number? }?): GuiObject?
	local e = Store.offerFor(itemId)
	if e == nil then
		return nil
	end
	local entry = e :: StoreList.Entry
	return Components.button({
		kind = if entry.ready then "gold" else "disabled",
		width = (o and o.width) or 190,
		height = (o and o.height) or 66,
		image = Art.item(itemId),
		label = robux(entry.price),
		name = "Offer",
		reason = if entry.ready then nil else Words.reason.robuxSoon,
		onClick = function()
			Store.prompt(entry, place)
		end,
	})
end

-- トレーニングチケットの数（D-458 ④）
function Offer.tickets(view: any): number
	return (view.items and view.items[Training.TICKET]) or 0
end

-- 費用の札（数が0のとき）に添える値段。品がなければ nil
function Offer.cost(itemId: string): string?
	local e = Store.offerFor(itemId)
	return if e then robux(e.price) else nil
end

-- 押したときに購入画面を出す（引き直しのボタンの数が0のとき）。品がなければ false
function Offer.buy(itemId: string, place: string, anchor: GuiObject): boolean
	local e = Store.offerFor(itemId)
	if e == nil then
		return false
	end
	if not e.ready then
		Motion.reason(anchor, Words.reason.robuxSoon)
		return true
	end
	Store.prompt(e, place)
	return true
end

-- 勧めの窓を今出してよいか（サーバーの Shop.offerAllowed と同じ判定。最後はサーバーが MarkOffer で決める）
local function allowed(): boolean
	local v = Session.view
	if v == nil or not v.returning then
		return false
	end
	local day = Calendar.dayIndex(Session.now())
	return v.shop == nil or v.shop.offerDay ~= day
end

local open: Frame? = nil

-- 足りなくなった画面を開いたときに呼ぶ。出したら true
function Offer.window(itemId: string, place: string): boolean
	if open ~= nil or not allowed() then
		return false
	end
	local e = Store.offerFor(itemId)
	if e == nil then
		return false
	end
	local entry = e :: StoreList.Entry
	local first = entry.firstTime
	-- 返事を待たない（画面を作る途中で呼ばれる。待つと画面が置かれるのが遅れ、下の画面が見えてしまう）
	task.spawn(Session.send, { type = "MarkOffer" })
	Track.storeViewed(place, "window")

	local layer: TextButton = new("TextButton", {
		Name = "OfferWindow",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.scrim,
		BackgroundTransparency = 0.4,
		ZIndex = 700,
		Parent = Root.canvas,
	})
	open = layer :: any
	local stop: (() -> ())? = nil
	local function close()
		if stop then
			stop()
		end
		open = nil
		layer:Destroy()
	end
	layer.Activated:Connect(close)
	-- 窓（ショップの初回限定のカードと同じ紅紫と金。通常の品は葡萄色：D-459 ②）
	local card: TextButton = new("TextButton", {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 400),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 701,
		[CHILDREN] = {
			Components.corner(18),
			Components.stroke(if first then C.shopGold else C.shopRim, 3),
			new("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(
					if first then C.shopRuby else C.shopPlum,
					if first then C.shopRubyLow else C.shopPlumLow
				),
			}),
		},
		Parent = layer,
	})
	local rays: ImageLabel = new("ImageLabel", {
		Name = "Rays",
		Image = Art.fx("rays") or "",
		ImageColor3 = C.shopGoldLight,
		ImageTransparency = 0.45,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 150),
		Size = UDim2.fromOffset(360, 360),
		ZIndex = 702,
		Parent = card,
	})
	new("ImageLabel", {
		Name = "Art",
		Image = Art.item(entry.itemId) or "",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 150),
		Size = UDim2.fromOffset(210, 210),
		ZIndex = 703,
		Parent = card,
	})
	if first then
		local tag = Components.text({
			text = Words.shop.starter,
			size = 22,
			color = C.inkDark,
			font = Tokens.font.display,
		})
		tag.Name = "Starter"
		tag.BackgroundTransparency = 0
		tag.BackgroundColor3 = C.shopGoldLight
		tag.Position = UDim2.fromOffset(-8, 14)
		tag.ZIndex = 704
		Components.corner(8).Parent = tag
		Components.padding(2, 10, 2, 10).Parent = tag
		tag.Parent = card
	end
	local count = Components.text({
		text = "×" .. tostring(entry.count or 1),
		size = 34,
		color = C.inkWhite,
		font = Tokens.font.number,
		stroke = true,
	})
	count.AnchorPoint = Vector2.new(0.5, 0.5)
	count.Position = UDim2.new(0.5, 0, 0, 270)
	count.ZIndex = 704
	count.Parent = card
	if entry.regularPrice then
		local was = Components.text({
			text = "<s>" .. robux(entry.regularPrice) .. "</s>",
			size = 20,
			color = C.shopGoldLight,
			font = Tokens.font.number,
		})
		was.RichText = true
		was.AnchorPoint = Vector2.new(1, 0.5)
		was.Position = UDim2.new(1, -18, 0, 270)
		was.ZIndex = 704
		was.Parent = card
	end
	local buy = Components.button({
		kind = if entry.ready then "gold" else "disabled",
		width = 320,
		height = 66,
		label = robux(entry.price),
		name = "Buy",
		reason = if entry.ready then nil else Words.reason.robuxSoon,
		onClick = function()
			if Store.prompt(entry, place) then
				close()
			end
		end,
	})
	buy.AnchorPoint = Vector2.new(0.5, 1)
	buy.Position = UDim2.new(0.5, 0, 1, -18)
	Components.zAll(buy, 705)
	buy.Parent = card
	-- 閉じる×（右上：D-222）
	local x = Components.closeButton(close)
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.new(1, -6, 0, 6)
	Components.zAll(x, 706)
	x.Parent = card
	-- 動き：光の筋が回り、窓が弾んで出る（動きを減らす設定では止める）
	if not Motion.reduced() then
		local spin = TweenService:Create(
			rays,
			TweenInfo.new(12, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ Rotation = 360 }
		)
		spin:Play()
		stop = function()
			spin:Cancel()
		end
		local scale = new("UIScale", { Scale = 0.6, Parent = card })
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
	return true
end

-- 買えた品・VIP の毎日の品・コミュニティ参加のお礼（D-462）を獲得の演出で見せる
-- （サーバーの出来事 PurchaseGranted・VipClaimed・CommunityRewarded）
local function burst(items: { [string]: number })
	local list: { RewardBurst.Item } = {}
	for itemId, n in items do
		table.insert(list, { image = Art.item(itemId), n = n, prefix = "×" })
	end
	table.sort(list, function(a, b)
		return (a.image or "") < (b.image or "")
	end)
	if #list == 0 then
		return
	end
	-- ほかの演出（ログインのまとめなど）の途中なら、終わってから見せる
	task.spawn(function()
		while RewardBurst.active() do
			task.wait(0.25)
		end
		RewardBurst.play({ items = list })
	end)
end

function Offer.start()
	-- 買えた品の数は、出来事より後に届く要約で増える。要約が変わってから、開いている画面を作り直す
	local purchased = false
	Session.changed:connect(function()
		if purchased then
			purchased = false
			Nav.refreshOnPurchase()
		end
	end)
	Session.events:connect(function(_reason: string, events: { any })
		for _, ev in events do
			if ev.type == "PurchaseGranted" or ev.type == "AdRewarded" then
				purchased = true
			end
			if
				(
					ev.type == "PurchaseGranted"
					or ev.type == "VipClaimed"
					or ev.type == "CommunityRewarded"
					or ev.type == "AdRewarded"
				) and type(ev.items) == "table"
			then
				if open then
					(open :: any):Destroy()
					open = nil
				end
				burst(ev.items)
			end
		end
	end)
end

return Offer
