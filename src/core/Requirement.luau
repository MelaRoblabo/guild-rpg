--!strict
-- 拡張の段の解放の条件（D-414。08章 §4、04章 §5）。Expansions の steps[].requires
--   { kind = "cleared", dungeonId }：そのダンジョンの初回踏破（D-325 の条件）
--   { kind = "clears", count }     ：全ダンジョンの踏破の回数の累計（state.totals.clears）が count 以上
--   { kind = "rebirths", count }   ：転生した回数の累計（state.totals.rebirths）が count 以上
-- 状態を持たない（関数の集合）。クライアント（画面の鍵の札・押せない理由）とサーバーで同じ判定を使う

local Requirement = {}

Requirement.KINDS = { cleared = true, clears = true, rebirths = true }

-- 今の値と要る値（cleared は 0/1）
function Requirement.progress(state: any, req: any): (number, number)
	if req == nil then
		return 0, 0
	end
	if req.kind == "cleared" then
		return if state.clearedDungeons[req.dungeonId] then 1 else 0, 1
	end
	local totals = state.totals or {}
	if req.kind == "clears" then
		return totals.clears or 0, req.count
	elseif req.kind == "rebirths" then
		return totals.rebirths or 0, req.count
	end
	return 0, 1
end

-- 満たしているか（条件がなければ true）
function Requirement.met(state: any, req: any): boolean
	if req == nil then
		return true
	end
	local have, need = Requirement.progress(state, req)
	return have >= need
end

-- 踏破・転生の累計を数える（D-414）。totals がない古い状態でも動く
function Requirement.bump(state: any, key: string, n: number?)
	local t = state.totals
	if t == nil then
		t = { clears = 0, rebirths = 0 }
		state.totals = t
	end
	t[key] = (t[key] or 0) + (n or 1)
end

return Requirement
