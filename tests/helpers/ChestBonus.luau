--!strict
-- テスト用：宝箱を増やす効果（D-471）のログを読む部品
-- v9 から、増えた箱は元の箱の直後に「日替わり → 専用ギフト → レアダンジョン」の順で並ぶ。
-- *ChestSources（増えた箱の元の箱の番号）から、元の箱の番号と、その直後に並ぶ増えた箱の数を出す

local ChestBonus = {}

-- 元の箱の番号 → その箱から増えた箱の数
function ChestBonus.extraBySource(log: any): { [number]: number }
	local extra: { [number]: number } = {}
	for _, list in { log.traitChestSources or {}, log.partyChestSources or {}, log.eventChestSources or {} } do
		for _, src in list do
			extra[src] = (extra[src] or 0) + 1
		end
	end
	return extra
end

-- rewards.chests のうち元の箱（増えた箱でない）の番号の一覧（並び順）
function ChestBonus.originals(log: any): { number }
	local extra = ChestBonus.extraBySource(log)
	local out = {}
	local i = 1
	while i <= #log.rewards.chests do
		table.insert(out, i)
		i += 1 + (extra[i] or 0)
	end
	return out
end

-- 元の箱のランクの一覧（倍率のない探索の rewards.chests と同じになるはず）
function ChestBonus.originalRanks(log: any): { number }
	local out = {}
	for _, i in ChestBonus.originals(log) do
		table.insert(out, log.rewards.chests[i].rank)
	end
	return out
end

return ChestBonus
