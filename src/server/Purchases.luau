--!strict
-- Robux の購入（D-458、10章、11章）
--   ProcessReceipt：商品（Developer Products）を渡す。同じ購入の番号は core が二度渡さない（GrantPurchase → ALREADY_GRANTED）。
--     渡したら（渡し済みでも）すぐ保存し、保存できてから PurchaseGranted を返す。保存できなければ NotProcessedYet（Roblox がやり直す）。
--     セッションがまだない・別のサーバーにいるときも NotProcessedYet（次に入ったときに Roblox がやり直す）。
--   ゲームパス：読み込みのあとと買った直後に UserOwnsGamePassAsync で確かめ、SetPass で書く（サーバーだけが書ける）。
--   PolicyService：有料の抽選の品（手鏡・チケット：Products の random）を買えない人には、プレイヤーの属性
--     PaidRandomItemsRestricted = true を付ける。端末はこの属性を見て品を出さない。確かめられないときは買えない側にする。
--   robloxId が 0 の品はまだ Roblox で作っていないので扱わない。

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")

local AnalyticsCore = require("@game/ReplicatedStorage/Core/Analytics")
local Game = require("@game/ReplicatedStorage/Core/Game")

local Purchases = {}

Purchases.RESTRICTED_ATTRIBUTE = "PaidRandomItemsRestricted"

-- Roblox の番号 → 商品・パスの ID
local function index(rows: { any }): { [number]: string }
	local out = {}
	for _, row in rows do
		if row.robloxId and row.robloxId > 0 then
			out[row.robloxId] = row.id
		end
	end
	return out
end

-- サーバー専用の命令を1つ実行して、端末へ知らせ、計測に渡す
local function runServerCommand(sessions: any, session: any, command: any): any
	while session.busy do
		task.wait()
	end
	if sessions.sessions[session.userId] ~= session then
		return { ok = false, error = "NOT_READY" }
	end
	session.busy = true
	local ok, resultOrErr = pcall(function()
		local before = AnalyticsCore.snapshot(session.state)
		local result = Game.execute(session.state, command, sessions:ctxFor(session, true))
		return { result = result, before = before }
	end)
	session.busy = false
	if not ok then
		warn(`[Purchases] {command.type} の処理でエラー（{session.userId}）：{resultOrErr}`)
		return { ok = false, error = "SERVER_ERROR" }
	end
	local result = resultOrErr.result
	if result.ok and #(result.events or {}) > 0 then
		if sessions.onChanged then
			sessions.onChanged(session, result.events)
		end
		sessions.analytics:track(session, resultOrErr.before, result.events)
	end
	return result
end

-- セッションの読み込みを待つ（退出したら nil）
local function waitSession(sessions: any, player: Player, timeout: number): any?
	local started = os.clock()
	while player.Parent ~= nil and os.clock() - started < timeout do
		local session = sessions:get(player)
		if session then
			return session
		end
		task.wait(0.5)
	end
	return nil
end

local function checkPasses(sessions: any, player: Player, passIds: { [number]: string })
	local session = waitSession(sessions, player, 120)
	if session == nil then
		return
	end
	for robloxId, passId in passIds do
		local ok, owned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, robloxId)
		if ok then
			runServerCommand(sessions, session, { type = "SetPass", passId = passId, owned = owned == true })
		else
			-- 確かめられなかった：書き換えない（前に持っていた記録はそのまま）
			warn(`[Purchases] ゲームパスを確かめられなかった（{player.UserId}、{passId}）：{owned}`)
		end
	end
end

local function checkPolicy(player: Player)
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	local restricted = true
	if ok and type(info) == "table" then
		restricted = info.ArePaidRandomItemsRestricted == true
	else
		warn(`[Purchases] PolicyService を読めなかった（{player.UserId}）：{info}`)
	end
	player:SetAttribute(Purchases.RESTRICTED_ATTRIBUTE, restricted)
end

function Purchases.start(sessions: any, master: any)
	local productIds = index(master.raw.Products.products)
	local adProduct = master.raw.Products.ad -- 広告のお礼の品（ショップでも買える）
	if adProduct.robloxId > 0 then
		productIds[adProduct.robloxId] = adProduct.id
	end
	local passIds = index(master.raw.Products.passes)

	MarketplaceService.ProcessReceipt = function(info: any): Enum.ProductPurchaseDecision
		local productId = productIds[info.ProductId]
		if productId == nil then
			warn(`[Purchases] 知らない商品（{info.ProductId}）`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if player == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local session = waitSession(sessions, player, 60)
		if session == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local result = runServerCommand(sessions, session, {
			type = "GrantPurchase",
			productId = productId,
			purchaseId = tostring(info.PurchaseId),
			ad = info.ProductPurchaseChannel == Enum.ProductPurchaseChannel.AdReward, -- 広告を見たお礼
		})
		if not result.ok and result.error ~= "ALREADY_GRANTED" then
			warn(`[Purchases] 購入を渡せなかった（{info.PlayerId}、{productId}）：{result.error}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if not sessions:saveAndWait(session) then
			warn(
				`[Purchases] 購入のあとの保存に失敗（{info.PlayerId}、{productId}）。Roblox がやり直す`
			)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, robloxId: number, purchased: boolean)
			local passId = passIds[robloxId]
			local session = sessions:get(player)
			if passId and session then
				sessions.analytics:promptClosed(session, passId, purchased)
			end
			if purchased and passId and session then
				runServerCommand(sessions, session, { type = "SetPass", passId = passId, owned = true })
				sessions:saveNow(session)
			end
		end
	)

	-- 計測だけ（品を渡すのは ProcessReceipt）
	MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, robloxId: number, purchased: boolean)
			local player = Players:GetPlayerByUserId(userId)
			local session = player and sessions:get(player)
			local productId = productIds[robloxId]
			if session and productId then
				sessions.analytics:promptClosed(session, productId, purchased)
			end
		end
	)

	local function onPlayerAdded(player: Player)
		task.spawn(checkPolicy, player)
		task.spawn(checkPasses, sessions, player, passIds)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return Purchases
