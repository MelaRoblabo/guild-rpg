--!strict
-- ギルドの分かれ道（S-20、D-326 ①）の見せ方。純粋な関数（Lune でテストする）。
--   facts：画面が core から集めた事実
--     { emptyParty: boolean, members: number, rosterSize: number, buyable: number（Upgrades の買える数）,
--       visitorName: string?（今週の訪問者。持っていれば nil）, visitorDaysLeft: number?, trainingCap: number }
--   tip(facts, now)：受付嬢の台詞の TIPS を1つ（1行・12語まで）。
--     新しいパーティ枠（空のパーティ）→ 満員 → 買える拡張 → 回り持ち（訪問者・練習場の上限・拡張の解き方。1分ごとに次へ）
--   status(facts)：3つの導線の状態の札

local Words = require("../ui/Words")
local Fmt = require("../ui/Fmt")

local HallInfo = {}

export type Facts = {
	emptyParty: boolean,
	members: number,
	rosterSize: number,
	seats: number?, -- パーティの席の数（パーティ枠×4）
	buyable: number,
	visitorName: string?,
	visitorDaysLeft: number?,
	trainingCap: number,
}

function HallInfo.tip(f: Facts, now: number): string
	if f.emptyParty then
		return Words.guildTip.slot
	end
	if f.members >= f.rosterSize then
		return Words.guildTip.heroLimit
	end
	if f.buyable > 0 then
		return Words.guildTip.ready
	end
	-- 控えが1人もいない間は、パーティの席より多く雇えることを言う（D-499。パーティの分しか雇えないと思われた）
	if f.seats and f.members <= f.seats and f.rosterSize > f.seats then
		return Fmt.format(Words.guildTip.spare, f.rosterSize)
	end
	local tips = {}
	if f.visitorName then
		table.insert(tips, Fmt.format(Words.guildTip.visitor, Fmt.name(f.visitorName)))
	end
	table.insert(tips, Fmt.format(Words.guildTip.training, f.trainingCap))
	table.insert(tips, Words.guildTip.upgrades)
	return tips[(now // 60) % #tips + 1]
end

-- 状態の札：{ hire = { { icon, text, warn? } }, training = {...}, upgrades = {...}, upgradesNew }
function HallInfo.status(f: Facts): any
	-- 数字だけでは何の数か分からないので語を添える（D-264 ②）：在籍の数／訪問者の残り日数／練習場の上限
	local hire = {
		{
			icon = "@roster",
			text = Fmt.src(Words.adventurers) .. " " .. f.members .. " / " .. f.rosterSize,
			warn = f.members >= f.rosterSize,
		},
	}
	if f.visitorDaysLeft then
		table.insert(hire, {
			icon = "@special",
			text = if f.visitorDaysLeft <= 1
				then Words.visitorOneDay
				else Fmt.format(Words.visitorDaysLeft, f.visitorDaysLeft),
		})
	end
	return {
		hire = hire,
		training = { { icon = "@up", text = Fmt.format(Words.trainUpTo, f.trainingCap) } },
		upgrades = if f.buyable > 0 then { { icon = "@expand", text = Fmt.format(Words.ready, f.buyable) } } else {},
		upgradesNew = f.buyable > 0,
	}
end

return HallInfo
