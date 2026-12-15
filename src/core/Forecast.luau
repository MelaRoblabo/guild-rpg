--!strict
-- 送り出しの目安（D-352、06章 §25）。出発前に、本番と同じ探索の計算を決まった種で K.forecast.runs 回まわし、
-- 「最後まで踏破できた割合」と「最初の戦闘に勝てた割合」で4段階に分ける。状態の乱数は使わない（同じパーティなら毎回同じ段）。
--   safe     … 全回踏破
--   fair     … 踏破の割合が fairMin 以上（適正）
--   hard     … 踏破の割合が fairMin 未満で、最初の戦闘に勝つ割合が firstWinMin 以上（踏破までは無理）
--   hopeless … 最初の戦闘に勝つ割合が firstWinMin 未満（最初の敵にも勝てない）

local Expedition = require("./Expedition")
local Formulas = require("./Formulas")

local Forecast = {}

export type Grade = "safe" | "fair" | "hard" | "hopeless"

export type Result = {
	grade: Grade,
	clears: number, -- 踏破した回数
	firstWins: number, -- 最初の戦闘に勝った回数
	runs: number,
}

export type Options = {
	dailyTraitId: string?, -- 出発時刻の日の日替わりの特性（本番と同じ：D-156）
	chestMult: number?, -- レアダンジョンの宝箱の倍率（本番と同じ乱数の使い方にするため：D-152）
	bossMult: number?, -- チュートリアルの洞窟のその回のボスの倍率（目安と結果を合わせる：D-374 ③）
	layer: any?, -- 大型ダンジョンの層（Expedition.LayerInput。D-441）。その層を抜けられるかで判定する
}

-- 回数から段を決める
function Forecast.gradeOf(clears: number, firstWins: number, runs: number, K: any): Grade
	local f = K.forecast
	if clears >= runs then
		return "safe"
	elseif clears / runs >= f.fairMin then
		return "fair"
	elseif firstWins / runs >= f.firstWinMin then
		return "hard"
	end
	return "hopeless"
end

-- members：隊列順の出発時点の実効値（Party.snapshots）。メンバーがいなければ nil
function Forecast.run(members: { Formulas.MemberSnapshot }, dungeonId: string, master: any, opts: Options?): Result?
	if #members == 0 or master.dungeons[dungeonId] == nil then
		return nil
	end
	local f = master.K.forecast
	local o = opts or {}
	local clears, firstWins = 0, 0
	for i = 1, f.runs do
		local log = Expedition.simulate({
			seed = i * f.seedStep,
			departAt = 0,
			dungeonId = dungeonId,
			members = members,
			dailyTraitId = o.dailyTraitId,
			chestMult = o.chestMult,
			bossMult = o.bossMult,
			layer = o.layer, -- 大型ダンジョンの層（D-441）。その層を抜けたら clear
		}, master)
		if log.result == "clear" then
			clears += 1
		end
		local first = log.floors[1]
		if first and first.outcome == "win" then
			firstWins += 1
		end
	end
	return {
		grade = Forecast.gradeOf(clears, firstWins, f.runs, master.K),
		clears = clears,
		firstWins = firstWins,
		runs = f.runs,
	}
end

return Forecast
