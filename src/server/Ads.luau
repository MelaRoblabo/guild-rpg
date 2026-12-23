--!strict
-- 広告を見たお礼（Roblox 公式の動画の広告：AdService。D-512）。
--   端末は、広告があるときだけボタンを出し、押したら WatchAd を送る（Network が受ける）。ここで見てよいかを確かめ、広告を出す。
--   お礼はここでは渡さない。最後まで見ると Roblox が商品の受け取り（ProcessReceipt）を起こし、Purchases が渡す。
--   戻り値の error：NOT_READY（今日の分は済み・まだ持っている・商品がない）、AD_CLOSED（途中で閉じた）、AD_FAILED（出せなかった）

local AdService = game:GetService("AdService")

local ShopCore = require("@game/ReplicatedStorage/Core/Shop")

local Ads = {}

local showing: { [Player]: boolean } = {} -- 見ている間に続けて押されても2つ出さない

function Ads.watch(player: Player, session: any, master: any): any
	if showing[player] or not ShopCore.adReady(session.state, os.time(), master) then
		return { ok = false, error = "NOT_READY" }
	end
	showing[player] = true
	local ok, result = pcall(function()
		local reward = AdService:CreateAdRewardFromDevProductId(master.shop.ad.robloxId)
		return AdService:ShowRewardedVideoAdAsync(player, reward)
	end)
	showing[player] = nil
	if not ok then
		warn(`[Ads] 広告を出せなかった（{player.UserId}）：{result}`)
		return { ok = false, error = "AD_FAILED" }
	end
	if result == Enum.ShowAdResult.ShowInterrupted then
		return { ok = false, error = "AD_CLOSED" }
	elseif result ~= Enum.ShowAdResult.ShowCompleted then
		return { ok = false, error = "AD_FAILED" }
	end
	return { ok = true }
end

return Ads
