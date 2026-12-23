--!strict
-- 開封で出た装備で「誰が強くなるか」（S-31 の明かす画面と結果：D-130・D-223）。純粋な関数。
--   - 比べる値は冒険者の戦力（Power：D-500・D-505）。指輪・護符も同じ物差しで比べる。
--   - 強くなる＝その品が職業に合い（D-501）、付けると戦力が上がる冒険者。
--   - ギルドにいない（冒険中の）人は勧めない。帰ってきてからのお楽しみにする（D-285 ①）。
--   - core の関数は呼び出し側から deps で受け取る（Roblox と Lune で require の道が違うため）。

export type Deps = {
	fits: (jobId: string, baseId: string, master: any) -> boolean, -- Inventory.fitsJob
	current: (state: any, adv: any, master: any) -> number, -- Power.adventurer（今の戦力）
	wearing: (state: any, adv: any, slot: string, item: any, master: any) -> number, -- Power.wearing（付けたあとの戦力）
	busy: ((state: any, advUid: string) -> boolean)?, -- Party.isAdventurerBusy（ギルドにいない人は勧めない：D-285）
}

export type Upgrade = {
	itemUid: string,
	advUid: string,
	slot: string,
	value: number, -- 付けたあとの、その人の戦力
	current: number, -- 今の、その人の戦力
	delta: number,
}

local Upgrades = {}

-- 1つの品で強くなる冒険者を、戦力の上がる幅の大きい順に。
-- now：冒険者ごとの今の戦力の控え。続けて何品も調べるときに同じ表を渡すと、数え直さない
function Upgrades.forItem(state: any, itemUid: string, master: any, deps: Deps, now: { [string]: number }?): { Upgrade }
	local out: { Upgrade } = {}
	local item = state.equipment[itemUid]
	local base = if item then master.equipmentBases[item.baseId] else nil
	if item == nil or item.equippedBy ~= nil or base == nil then
		return out
	end
	local memo: { [string]: number } = now or {}
	for advUid, adv in state.adventurers do
		local away = deps.busy ~= nil and deps.busy(state, advUid)
		if not away and deps.fits(adv.jobId, item.baseId, master) then
			local cv = memo[advUid]
			if cv == nil then
				cv = deps.current(state, adv, master)
				memo[advUid] = cv
			end
			local v = deps.wearing(state, adv, base.slot, item, master)
			if v > cv then
				table.insert(out, {
					itemUid = itemUid,
					advUid = advUid,
					slot = base.slot,
					value = v,
					current = cv,
					delta = v - cv,
				})
			end
		end
	end
	table.sort(out, function(a, b)
		if a.delta ~= b.delta then
			return a.delta > b.delta
		end
		return a.advUid < b.advUid
	end)
	return out
end

-- 品の束から、1人に1つ・1つの品は1人に割り当てた強化の一覧（差の大きい順）。
-- 結果の画面は先頭のカードを見せ、残りは数だけ出す（D-223 ①）。2つ目の戻り値は、誰かを強くする品の数
function Upgrades.plan(state: any, itemUids: { string }, master: any, deps: Deps): ({ Upgrade }, number)
	local all: { Upgrade } = {}
	local now: { [string]: number } = {}
	local n = 0
	for _, uid in itemUids do
		local list = Upgrades.forItem(state, uid, master, deps, now)
		if #list > 0 then
			n += 1
		end
		for _, u in list do
			table.insert(all, u)
		end
	end
	table.sort(all, function(a, b)
		if a.delta ~= b.delta then
			return a.delta > b.delta
		end
		if a.itemUid ~= b.itemUid then
			return a.itemUid < b.itemUid
		end
		return a.advUid < b.advUid
	end)
	local usedItem: { [string]: boolean } = {}
	local usedAdv: { [string]: boolean } = {}
	local out: { Upgrade } = {}
	for _, u in all do
		if not usedItem[u.itemUid] and not usedAdv[u.advUid] then
			usedItem[u.itemUid] = true
			usedAdv[u.advUid] = true
			table.insert(out, u)
		end
	end
	return out, n
end

return Upgrades
