--!strict
-- 広告（Roblox 公式の動画の広告）を見てロケットをもらうボタン（D-512）。
--   - 出すのは、持っている数が0・今日まだ・Roblox に見せられる広告があるときだけ。見られない人（13歳未満・対象外の端末など）には出さない。
--   - 何をすると何がもらえるかをボタンに書く（Roblox の決まり）。画面を開いたときに広告があるかを聞く。
--   - お礼はサーバーの出来事 AdRewarded で届き、Offer が獲得の演出を見せる。

local AdService = game:GetService("AdService")

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Motion = require("../ui/Motion")
local Session = require("../Session")
local ShopCore = require("@game/ReplicatedStorage/Core/Shop")
local Words = require("../ui/Words")
local master = require("../Master")

local AdOffer = {}

function AdOffer.gives(itemId: string): boolean
	return master.shop.ad.items[itemId] ~= nil
end

-- 広告があるかの答えを少しの間だけ使い回す（倉庫は状態が変わるたびに画面を作り直すので、毎回聞かない）
local CACHE_SECONDS = 60
local cached, cachedAt = false, -math.huge

function AdOffer.available(): boolean
	if os.clock() - cachedAt < CACHE_SECONDS then
		return cached
	end
	local ok, r = pcall(function()
		return AdService:GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
	end)
	cached = ok and r.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
	cachedAt = os.clock()
	return cached
end

local function build(itemId: string, width: number, picture: boolean): Frame
	local holder: Frame
	local busy = false
	holder = Components.button({
		kind = "blue",
		width = width,
		height = 66,
		image = if picture then Art.item(itemId) else nil,
		label = Words.watchAd,
		name = "WatchAd",
		onClick = function()
			if busy then
				return
			end
			busy = true
			local r = Session.send({ type = "WatchAd" })
			cachedAt = -math.huge -- 1つの答えで見られる広告は1回だけ。次は聞き直す
			busy = false
			if holder.Parent == nil then
				return
			end
			if r and r.ok then
				holder.Visible = false -- 1回分は見終わった（お礼が届くと画面も作り直す）
			else
				Motion.reason(
					holder,
					if r and r.error == "AD_CLOSED" then Words.reason.adClosed else Words.reason.adFailed
				)
			end
		end,
	})
	-- 長い言葉の言語でもはみ出さないよう、ボタンの幅に収まるまで語を縮める
	local face = holder:FindFirstChild("Face") :: GuiButton
	local label = face:FindFirstChildOfClass("TextLabel")
	if label then
		local size = label.TextSize
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromOffset(width - (if picture then 86 else 28), 40)
		label.TextScaled = true
		Create.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 12, Parent = label })
	end
	return holder
end

-- 出せるときだけ parent にボタンを足す（広告があるかを聞く間は待たせない）。place：足す前に位置・順番を決める
function AdOffer.attach(
	parent: GuiObject,
	itemId: string,
	o: { width: number, picture: boolean },
	place: (button: Frame) -> ()
)
	if not AdOffer.gives(itemId) or not ShopCore.adReady(Session.view, Session.now(), master) then
		return
	end
	task.spawn(function()
		if not AdOffer.available() then
			return
		end
		task.wait() -- 答えを使い回したときはすぐ来るので、画面が置かれるのを待つ
		if not parent:IsDescendantOf(game) then
			return
		end
		local b = build(itemId, o.width, o.picture)
		place(b)
		b.Parent = parent
		-- 計測：ボタンが見えた回数（Creator Hub の広告の分析）
		pcall(function()
			AdService:RegisterAdOpportunityAsync(b:FindFirstChild("Face") :: GuiButton)
		end)
	end)
end

return AdOffer
