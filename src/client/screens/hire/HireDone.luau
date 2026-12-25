--!strict
-- S-21e 採用（D-220・D-265 ①②・D-283）。HIRED のハンコのあと、決まった能力（Total つき）と、
-- 右下に金の「Add to Party」、その左に茶の「Back」（ギルド＝受付の広間へ戻る：D-283）を出す。
--   - Add to Party：待機中のパーティを 1, 2, … の順に見て、最初の空き枠に入れる（SetPartySlot：D-283）。
--     入れた瞬間に Auto Equip（D-266）。カードがその隊列の辺りへ飛び、そのパーティの編成の面（Edit Party）が開く。
--   - 待機中のパーティに空き枠がなければ：カードが画面の下（控えの列）へ飛び、最初の待機中のパーティの編成の面が開く。
--     控えの列では雇った人が先頭で NEW・脈打つ（D-265 ①）。
--   - 全員が冒険中なら：「Can't add to a party on an adventure」のアラートを出し、カードはマップのギルドの建物へ
--     飛び込む（建物に NEW の顔）。パーティが帰ったら、馬車 → Edit Party を一度だけ光らせる（HubState.newcomers）。
--   - Add to Party の左に茶の「Hire Again」（ベル＋雇用費）：続けて次の冒険者を雇う（Hire のページの Hire と同じ。
--     雇った人は控えの列に残る）。枠がいっぱい・お金が足りないときは押せない色で、押すと理由を1行（D-264 ②）。
--   - 閉じる × はメイン画面へ。

local TweenService = game:GetService("TweenService")

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HireCommon = require("./HireCommon")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Rich = require("../../ui/Rich")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Session = require("../../Session")
local PowerUp = require("../../ui/PowerUp")
local Sfx = require("../../audio/Sfx")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local I = Components.icon
local new = Create.new
local CHILDREN = Create.Children

-- 控えの列が出る所（編成の面の左下。PartyMenu の Reserve と同じ辺り。基準の単位）
local RESERVE_AT = Vector2.new(260, 650)

-- 編成の面の隊列のカードの辺り（PartyMenu の Formation：左右 40 空けた面を4等分。基準の単位）
local function slotPoint(slot: number): Vector2
	return Vector2.new(64 + (slot - 0.5) * 288, Root.bandBottom() + 190)
end

-- 飛ばす顔のカード
local function faceCard(appearanceId: string?): Frame
	local card: Frame = new("Frame", {
		Name = "FlyingCard",
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner(14), Components.stroke(C.selAmber, 4) },
	})
	Portrait.fill(card, appearanceId)
	return card
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local view = Session.view
	local uid = params and (params :: any).uid
	local adv = view and uid and view.adventurers[uid]
	local frame = HireCommon.scene("HireDone")
	HireCommon.closeTopRight(frame, api.home)
	if not adv then
		return { frame = frame, scrim = 1 }
	end
	local candidate = {
		kind = if adv.uniqueId then "unique" else "general",
		name = adv.name,
		jobId = adv.jobId,
		giftIds = adv.giftIds,
		appearanceId = adv.appearanceId,
	}
	local portrait = HireCommon.portrait(frame, candidate)
	HireCommon.card(portrait, candidate)
	local panel = HireCommon.statPanel(frame, candidate, adv.baseStats, nil)
	panel.frame.Visible = false

	-- 1拍目：ハンコ（共通の動きの部品：D-269 ⑤）
	local stamp = Motion.stamp(portrait, "HIRED", C.warn, 320)

	-- 2拍目：決まった能力と Add to Party
	local actions = HireCommon.actionRow(frame)
	actions.Visible = false
	local sent = false
	local add = Components.button({
		kind = "gold",
		width = 300,
		icon = I.party,
		label = Words.addToParty,
		name = "AddToParty",
		glyph = "A",
		onClick = function()
			if sent then
				return
			end
			sent = true
			local card = faceCard(adv.appearanceId)
			-- 1) 待機中のパーティの空き枠（パーティ1から）に入れる（D-283）
			local target, slot = HireCommon.openSlot(Session.view)
			if target and slot then
				local r = Session.sendAndWait({
					type = "SetPartySlot",
					partyIndex = target,
					slot = slot,
					adventurerUid = uid,
				})
				if r and r.ok then
					HubState.newcomers[uid] = nil
					-- パーティに入れた瞬間に Auto Equip（確認なし：D-266）
					local v2 = Session.view
					if v2 and #AutoEquip.plan(v2, target, master, uid) > 0 then
						local before = Power.party(v2, target, master)
						local e = Session.sendAndWait({
							type = "AutoEquip",
							partyIndex = target,
							adventurerUid = uid,
						})
						if e and e.ok then
							PowerUp.sound(Power.party(Session.view, target, master) - before)
						end
					end
					local partyIndex = target
					Motion.fly({
						from = portrait,
						to = slotPoint(slot),
						visual = card,
						size = 220,
						endSize = 96,
						onArrive = function()
							api.home()
							Nav.open("PartyMenu", { partyIndex = partyIndex })
						end,
					})
					return
				end
			end
			-- 2) 空き枠がない：控えの列へ飛び、最初の待機中のパーティの編成の面を開く（D-265 ①）
			local idle = HireCommon.idleParty(Session.view)
			if idle then
				Motion.fly({
					from = portrait,
					to = RESERVE_AT,
					visual = card,
					size = 220,
					endSize = 80,
					onArrive = function()
						api.home()
						Nav.open("PartyMenu", { partyIndex = idle, newcomer = uid })
					end,
				})
			else
				-- 3) 全員が冒険中：アラート → カードはギルドの建物へ（D-265 ②）
				HubState.newcomers[uid] = true
				Motion.alert(Words.reason.partyOut)
				local from = Motion.center(portrait)
				api.home()
				local guild = HubState.guildPoint and HubState.guildPoint()
				Motion.fly({
					from = from,
					to = guild or Vector2.new(640, 360),
					visual = card,
					size = 200,
					endSize = 60,
					delay = 0.6,
				})
			end
		end,
	})
	add.LayoutOrder = 2
	add.Parent = actions
	Guide.mark(add, Guide.is("addParty"), 18, true) -- チュートリアルの雇う章：Add to Party（D-372 ②）
	-- Back（茶）：ギルド＝受付の広間へ戻る（D-283）
	local back = Components.button({
		kind = "brown",
		width = 220,
		height = 66,
		icon = I.home,
		label = Words.back,
		name = "Back",
		glyph = "B",
		onClick = function()
			if sent then
				return
			end
			sent = true
			api.replace("HireDesk")
		end,
	})
	back.LayoutOrder = 0
	back.Parent = actions
	-- Hire Again（茶）：続けて次の冒険者を雇う（Hire のページの Hire と同じ流れ）
	local v = Session.view
	local members = 0
	for _ in (v and v.adventurers) or {} do
		members += 1
	end
	local full = v == nil or members >= v.expansions.rosterSize
	local cost = master.K.hireCost
	local canPay = v ~= nil and v.gold >= cost
	local again = Components.button({
		kind = if full or not canPay then "disabled" else "brown",
		width = 280,
		height = 66,
		icon = I.bell,
		label = Words.hireAgain,
		name = "HireAgain",
		cost = HubState.formatNumber(cost),
		glyph = "X",
		reason = if full then Words.reason.heroLimit elseif not canPay then Words.reason.notEnoughGold else nil,
		blocked = { reason = if full then "condition" else "gold", target = "hire" }, -- 計測（D-390）
		onClick = function()
			if sent then
				return
			end
			sent = true
			local r = Session.sendAndWait({ type = "HireStart" })
			if r and r.ok then
				Sfx.play("gold_spend") -- 雇用費を払った
				api.replace("HirePostings")
			else
				sent = false
			end
		end,
	})
	again.LayoutOrder = 1
	again.Visible = not Guide.is("addParty") -- チュートリアルで Add to Party へ導いている間は出さない（D-372 ②）
	again.Parent = actions
	task.delay(0.9, function()
		if frame.Parent then
			TweenService:Create(stamp, TweenInfo.new(0.3), { Size = UDim2.fromOffset(110, 110) }):Play()
			stamp.Position = UDim2.new(1, -70, 1, -70)
			panel.frame.Visible = true
			actions.Visible = true
			Rich.enter({ right = panel.frame, rows = { actions }, bars = {}, wells = {}, main = add })
		end
	end)
	return { frame = frame, scrim = 1 }
end

Nav.register("HireDone", build)

return {}
