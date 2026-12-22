--!strict
-- トレーニングの長押し中に、画面を作り直さずに見せる値（D-232 ⑦）。純粋な関数（Lune でテストする）。
-- 長押し中は押しているボタンを作り直せない（指離れを受け取れなくなる）ので、数字だけをその場で書き換える。

local TrainHold = {}

-- 長押しを始めてから増えた能力。レベルが上がっていなければ nil（まだ増えた分を出さない）
function TrainHold.gains(
	fromLevel: number,
	fromStats: { [string]: number },
	level: number,
	stats: { [string]: number }
): { [string]: number }?
	if level <= fromLevel then
		return nil
	end
	local out = {}
	for k, v in stats do
		out[k] = v - (fromStats[k] or v)
	end
	return out
end

return TrainHold
