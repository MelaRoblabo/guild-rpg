--!strict
-- 見た目と名前の抽選（ゲーム仕様書07章 §4、D-042, D-050〜D-054, D-062）
-- 乱数の消費順：性別（指定がなければ）→ タイプ → カテゴリ内の1種 → 名前

local Rng = require("./Rng")

local Appearance = {}

local function weightOf(e: any): number
	return e.weight
end

local function uniform(_e: any): number
	return 1
end

-- 職業 → 見た目の職業区分（D-042）
function Appearance.outfitClassOf(jobId: string, master: any): string
	return master.jobs[jobId].outfitClass
end

-- 見た目を抽選する
--   gender: 指定すれば固定（転生・見た目変更：D-051）。nil なら抽選（雇用：D-050）
--   excludeId: 直前と同じ見た目を除外（D-051）
--   looks: 指定すればそのタイプに固定（チュートリアルの求人の美形の枠）。nil なら抽選
function Appearance.roll(
	gender: string?,
	outfitClass: string,
	rng: Rng.Rng,
	master: any,
	excludeId: string?,
	looksFixed: string?
)
	local K = master.K
	local g = gender or rng:pickWeighted(K.appearanceGenderWeights, weightOf).id
	local looks = looksFixed or rng:pickWeighted(K.appearanceLooksWeights, weightOf).id
	local candidates = {}
	for _, a in master.raw.Appearances do
		if a.gender == g and a.looks == looks and a.outfitClass == outfitClass and a.id ~= excludeId then
			table.insert(candidates, a)
		end
	end
	local a = rng:pickWeighted(candidates, uniform)
	return { appearanceId = a.id, gender = g, looks = looks }
end

-- 名前を抽選する（D-054：亜人は亜人用のリスト）
-- taken：同じ回の候補の名前（D-260）。owned：ギルドに在籍中の人の名前（D-510）。引いた名前がどちらかにあれば、
-- 両方を除いた候補から1回だけ引き直す（重ならないときの乱数の消費は今までどおり）。
-- 除くと空なら taken だけを除き、それも空なら最初の名前のまま
function Appearance.rollName(
	gender: string,
	looks: string,
	rng: Rng.Rng,
	master: any,
	taken: { [string]: boolean }?,
	owned: { [string]: boolean }?
): string
	local names = master.raw.Names
	local list = if looks == "dem" then names.dem else names[gender]
	local name = rng:pickWeighted(list, uniform)
	local function has(set: { [string]: boolean }?, n: string): boolean
		return set ~= nil and set[n] == true
	end
	if not has(taken, name) and not has(owned, name) then
		return name
	end
	local free, notTaken = {}, {}
	for _, n in list do
		if not has(taken, n) then
			table.insert(notTaken, n)
			if not has(owned, n) then
				table.insert(free, n)
			end
		end
	end
	local rest = if #free > 0 then free else notTaken
	if #rest == 0 then
		return name
	end
	return rng:pickWeighted(rest, uniform)
end

-- 見た目のタイプ（appearanceId から引く。ユニークは nil）
function Appearance.looksOf(appearanceId: string, master: any): string?
	local a = master.appearances[appearanceId]
	return if a then a.looks else nil
end

return Appearance
