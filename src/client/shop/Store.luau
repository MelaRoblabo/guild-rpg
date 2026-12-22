--!strict
-- Robux の購入の入口（D-458）。Roblox の購入画面を出し、品の一覧（StoreList）に端末の状態を渡す。
--   購入の付与はサーバーの ProcessReceipt が行い、状態の差分（PurchaseGranted）で届く。ここでは画面を出すだけ。
--   有料の抽選を買えない人かは、サーバーが付けるプレイヤーの属性 PaidRandomItemsRestricted で見る（まだ付いていなければ買えない側）

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Calendar = require("@game/ReplicatedStorage/Core/Calendar")
local Session = require("../Session")
local StoreList = require("./StoreList")
local Track = require("../Track")
local master = require("../Master")

local Store = {}

local RESTRICTED_ATTRIBUTE = "PaidRandomItemsRestricted"

function Store.restricted(): boolean
	local v = Players.LocalPlayer:GetAttribute(RESTRICTED_ATTRIBUTE)
	return v ~= false
end

function Store.today(): number
	return Calendar.dayIndex(Session.now())
end

function Store.entries(): { StoreList.Entry }
	return StoreList.entries(Session.view, master, Store.today(), Store.restricted())
end

function Store.offerFor(itemId: string): StoreList.Entry?
	return StoreList.offerFor(itemId, Session.view, master, Store.today(), Store.restricted())
end

-- Roblox の購入画面を出す。place はどこから開いたか（計測：Track.storePrompted）。まだ商品がない（robloxId 0）・持っているパスなら false
function Store.prompt(entry: StoreList.Entry, place: string): boolean
	if not entry.ready or entry.owned then
		return false
	end
	local player = Players.LocalPlayer
	local ok, err = pcall(function()
		if entry.kind == "pass" then
			MarketplaceService:PromptGamePassPurchase(player, entry.robloxId)
		else
			MarketplaceService:PromptProductPurchase(player, entry.robloxId)
		end
	end)
	if ok then
		Track.storePrompted(place, entry.id)
	else
		warn(`[Store] 購入画面を出せなかった（{entry.id}）：{err}`)
	end
	return ok
end

return Store
