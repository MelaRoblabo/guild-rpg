--!strict
-- 宝箱の開封の結果の内訳（D-339）。純粋な関数（Lune でテストする）。
--   開封の結果（core の ChestsOpened の normal・special の1件ずつ）を足し込み、結果の画面の列に使う数を作る。
--   - opened・ranks：開けた宝箱の数と、レアリティ（rank）ごとの数（開けた後なので見せてよい：D-087 は開けるまで）
--   - goldFound（宝箱の中のゴールド）・goldMaterials（素材のその場の売却）・goldAuto（装備の自動売却）・goldSell（画面の Sell）
--   - sold：自動売却した装備（baseId・rarity・grade。絵を出すため）
--   - kept：残した道具（指南書など。id → 数）
--   autoClose：Equip できる品・Sell できる品・続けて開けられる宝箱のどれもなければ、結果を見せて自動で閉じる（D-339 ⑥）

local ResultSummary = {}

export type Summary = {
	opened: number,
	ranks: { [number]: number },
	goldFound: number,
	goldMaterials: number,
	goldAuto: number,
	goldSell: number,
	sold: { any },
	kept: { [string]: number },
}

function ResultSummary.new(): Summary
	return {
		opened = 0,
		ranks = {},
		goldFound = 0,
		goldMaterials = 0,
		goldAuto = 0,
		goldSell = 0,
		sold = {},
		kept = {},
	}
end

-- 開けた宝箱1つ分の結果を足す
function ResultSummary.add(s: Summary, res: any)
	s.opened += 1
	if res.rank then
		s.ranks[res.rank] = (s.ranks[res.rank] or 0) + 1
	end
	s.goldFound += res.gold or 0
	s.goldMaterials += res.soldItemsGold or 0
	s.goldAuto += res.autoSoldGold or 0
	for _, e in res.autoSold or {} do
		table.insert(s.sold, e)
	end
	for id, n in res.items or {} do
		s.kept[id] = (s.kept[id] or 0) + n
	end
end

-- 入ったゴールドの合計
function ResultSummary.gold(s: Summary): number
	return s.goldFound + s.goldMaterials + s.goldAuto + s.goldSell
end

-- レアリティの低い順の内訳 { { rank, n } }
function ResultSummary.rankList(s: Summary): { { rank: number, n: number } }
	local out = {}
	for r, n in s.ranks do
		if n > 0 then
			table.insert(out, { rank = r, n = n })
		end
	end
	table.sort(out, function(a, b)
		return a.rank < b.rank
	end)
	return out
end

-- 一番高いレアリティ（左の大きな宝箱の絵）
function ResultSummary.topRank(s: Summary): number
	local top = 1
	for r, n in s.ranks do
		if n > 0 and r > top then
			top = r
		end
	end
	return top
end

-- できることがなければ自動で閉じる（Sell はプレイヤーが判断する操作なので、残っていれば閉じない）
function ResultSummary.autoClose(o: { equipable: number, sellable: number, canOpen: boolean }): boolean
	return o.equipable <= 0 and o.sellable <= 0 and not o.canOpen
end

return ResultSummary
