--!strict
-- S-01 ログイン時のまとめ（D-132・D-208・D-231 ⑬・D-232 ④・D-281）。留守の間に受け取った報酬があれば1回だけ出す。
--   - 獲得の演出（ui/RewardBurst：Playtime の Claim・Post と同じ）で、メイン画面の上に重ねて出す。題の帯は「Welcome Back!」。
--     中身は受け取った報酬の合計だけ（D-281）：ゴールドの合計／宝箱（レアリティごとの数。分からないときはレアリティを
--     表さない閉じた箱：D-087）／受け取り箱に届いた物。増えたものだけ出す（D-218 ⑥）。物は1つずつ大きく飛び出し、数は 0 から数え上がる。
--   - 触ると回収：ゴールドは右上の所持金へ、宝箱は右下の Chests へ、受け取り箱の物は右上の Post へ飛ぶ。
--     留守の報酬はもう持っている数に入っているので、メイン画面の所持金・宝箱の数は留守の前の数にしておき、
--     着いたときに弾んで数え上がる（HubState.holdBack）。宝箱は最後の1つが着いたときに数え上がる。
--   - 画面（Nav）としては開かない。飛んでいく先の Chests ボタンが見えている必要があるため（hub/LoginSequence）。
--   - パーティの行・メンバーの顔・休息ボーナスの月・ギルドLv の行は出さない（D-280・D-281）。
--     パーティごとの獲得は、このあと左の帰還のトーストで見せる（hub/LoginSequence）。

local Art = require("../../ui/Art")
local ChestCommon = require("../chest/ChestCommon")
local HubState = require("../../hub/HubState")
local LoginFlow = require("../../login/LoginFlow")
local RewardBurst = require("../../ui/RewardBurst")
local Sfx = require("../../audio/Sfx")
local Words = require("../../ui/Words")

local CLOSED_CHEST = 1 -- レアリティが分からない宝箱の絵（閉じた箱。レアリティを見せない：D-087）

local LoginSummary = {}

-- 宝箱の絵と後ろの光（レアリティが分かるときだけその色。コモンと不明は報酬の光）
local function chestItem(rank: number?, n: number): RewardBurst.Item
	return {
		image = Art.chest(rank or CLOSED_CHEST, false),
		icon = ChestCommon.icon.chest,
		n = n,
		prefix = "×",
		glow = if rank and rank >= 2 then ChestCommon.rarityColor(rank) else nil,
	}
end

-- まとめを出す。回収して物が飛び終えたら onDone
function LoginSummary.play(sum: LoginFlow.Summary, onDone: () -> ())
	local hub = RewardBurst.hubTarget
	local items: { RewardBurst.Item } = {}
	if sum.gold > 0 then
		HubState.holdBack("gold", sum.gold)
		table.insert(items, {
			image = Art.reward("gold"),
			icon = ChestCommon.icon.gold,
			n = sum.gold,
			prefix = "+",
			coin = true,
			to = hub("Gold"),
			onArrive = function()
				HubState.release("gold")
			end,
		})
	end
	if sum.chests > 0 then
		HubState.holdBack("chests", sum.chests)
		local left = #sum.chestsByRank
		for _, c in sum.chestsByRank do
			local it = chestItem(c.rank, c.n)
			it.to = hub("ChestButton")
			it.onArrive = function()
				left -= 1
				if left <= 0 then
					HubState.release("chests") -- 最後の1つが着いたら数え上がる
				end
			end
			table.insert(items, it)
		end
	end
	-- 受け取り箱に届いた物（まだ受け取っていないので Post へ）
	for _, l in sum.inbox do
		local it: RewardBurst.Item
		if l.kind == "gold" then
			it = { image = Art.reward("gold"), icon = ChestCommon.icon.gold, n = l.n, prefix = "+", coin = true }
		elseif l.kind == "chest" then
			it = chestItem(l.rank, l.n)
		elseif l.kind == "item" then
			it = { image = Art.item(l.id), icon = "◈", n = l.n, prefix = "×" }
		else
			it = { icon = ChestCommon.icon.unique, n = l.n, prefix = "×" }
		end
		it.to = hub("Post")
		table.insert(items, it)
	end
	if #items == 0 and sum.inboxCount > 0 then
		-- 中身が要約にまだない：届いた件数だけ
		table.insert(items, { icon = ChestCommon.icon.inbox, n = sum.inboxCount, prefix = "×", to = hub("Post") })
	end
	if #items == 0 then
		onDone()
		return
	end
	Sfx.play("login_summary") -- 朝の和音（D-393）
	RewardBurst.play({
		items = items,
		title = Words.title.welcomeBack,
		onDone = function()
			-- 行き先が見つからず飛ばなかったときも、数は必ず戻す
			HubState.release("gold")
			HubState.release("chests")
			onDone()
		end,
	})
end

return LoginSummary
