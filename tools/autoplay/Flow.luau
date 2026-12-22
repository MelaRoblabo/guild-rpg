--!strict
-- ゴールドと消費アイテムの出入り（供給と消費）の記録（docs/system/09_cli_sim_autoplay.md §5）
-- コマンドと advance の前後で「持っている数」を比べ、増えた分を入り、減った分を出として、理由ごとに数える。
-- ゲームのルールは持たない。新しいコマンド・新しい種類のアイテムが増えても、直さずにそのまま数えられる。
-- 出入りの合計は必ず持ち高の増減と合う（始めの数 ＋ 入り − 出 ＝ 終わりの数）。
--   資源：gold（ゴールド）と、アイテムの kind（ticket・training_ticket・potion_* など。売るだけの素材は除く）
--   理由：コマンドの名前（HireStart など）、advance は return（オンライン）・offline（留守番）
-- 1つのコマンドの中で増減の両方があるときは、差し引きで数える。

local Flow = {}

export type Snap = { [string]: number }
export type Day = {
	["in"]: { [string]: { [string]: number } }, -- 資源 → 理由 → 量
	out: { [string]: { [string]: number } },
	short: { [string]: number }, -- ゴールドが足りずにできなかったコマンド → 回数
}

function Flow.newDay(): Day
	return { ["in"] = {}, out = {}, short = {} }
end

function Flow.new(master: any): any
	return { master = master, day = Flow.newDay() }
end

function Flow.snapshot(f: any, state: any): Snap
	local s: Snap = { gold = state.gold }
	for itemId, n in state.items do
		local row = f.master.items[itemId]
		if row and row.kind ~= "sellable" then
			s[row.kind] = (s[row.kind] or 0) + n
		end
	end
	return s
end

local function add(side: { [string]: { [string]: number } }, resource: string, reason: string, n: number)
	side[resource] = side[resource] or {}
	side[resource][reason] = (side[resource][reason] or 0) + n
end

function Flow.record(f: any, before: Snap, state: any, reason: string)
	local after = Flow.snapshot(f, state)
	for resource, n in after do
		local d = n - (before[resource] or 0)
		if d > 0 then
			add(f.day["in"], resource, reason, d)
		elseif d < 0 then
			add(f.day.out, resource, reason, -d)
		end
	end
	for resource, n in before do
		if after[resource] == nil and n > 0 then
			add(f.day.out, resource, reason, n)
		end
	end
end

-- できなかったコマンド：ゴールド不足だけを数える
function Flow.failed(f: any, command: string, err: string?)
	if err == "NOT_ENOUGH_GOLD" then
		f.day.short[command] = (f.day.short[command] or 0) + 1
	end
end

function Flow.takeDay(f: any): Day
	local d = f.day
	f.day = Flow.newDay()
	return d
end

return Flow
