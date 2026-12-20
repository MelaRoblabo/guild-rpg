--!strict
-- 開封演出の台本の信頼度の表（D-321・D-140。06章 §25b）。値はすべて仮（M8-FX で自動プレイと実機で調整する）
-- levels[段]：段（D-317・D-363：1 一覧・2 小・3 中・4 大・5 最大）ごとの語彙の出方。段の数は Constants.chestFxLevelDigits の線の数 + 1（D-402）
--   1 一覧は宝箱一覧の GUI だけで見せ、3D の台本を使わない（ChestFx.script は nil）。行は段の番号をそろえるための空の語彙
--   omen         予告（暗転と地鳴り）が出る確率
--   seals        封印の石が割れる数（1〜4）の重み。4 は大以上だけ（D-141：4つ目は大以上の確定。検査で止める）
--   falseStarts  擬似連（ふたが少し開いて閉じる）の回数の重み
--   cutIn        カットインの枠（none・bronze・silver・gold）の重み
--   chanceButton チャンスボタン（Open を押すまで待つ）。大以上だけ（Q1）
--   lock         確定演出（止まる・無音・光の柱）が出る確率。最大だけ（D-141：出たら必ず最大。検査で止める）
--   climb        昇格で上がる段数（実際の格 − climb から上がり、実際の格で止まる。コモンより下にはしない）
--   hold         取り置きの箱の光（0 なし・1 白・2 淡い金・3 金・4 強い金）の重み
--   holdChange   開封中に光が1段上がる瞬間を見せる確率（保留変化）
--   sleeper      確変（D-470）：レア演出の前に宝箱が並ぶ場面で、本当の光（hold）を隠して弱い光（1 白）で見せる確率。
--                明かす舞台の始めに、弱い光から本当の光まで一気に上がる。弱く見せるだけで、実際より強くは見せない（D-141）
--                値（小 0・中 0.05・大 0.10・最大 0.15）はユーザー承認済み（2026-12-20）
--   seconds      長さの目安（秒。再生の部品が合わせる）
-- batch：束ごとの語彙。[段] ＝ その束でいちばん良い箱の段のときの確率
--   foreshadow 先読み（取り置きの箱が揺れる） / swarm 群予告（金の羽根）

local function w(list: { { any } }): { any }
	local out = {}
	for _, e in list do
		table.insert(out, { v = e[1], weight = e[2] })
	end
	return out
end

return {
	levels = {
		{ -- 一覧（D-363。3D の台本は使わない）
			omen = 0,
			seals = w({ { 1, 1 } }),
			falseStarts = w({ { 0, 1 } }),
			cutIn = w({ { "none", 1 } }),
			chanceButton = false,
			lock = 0,
			climb = 0,
			hold = w({ { 0, 1 } }),
			holdChange = 0,
			sleeper = 0,
			seconds = 0,
		},
		{ -- 小
			omen = 0,
			seals = w({ { 1, 1 } }),
			falseStarts = w({ { 0, 1 } }),
			cutIn = w({ { "none", 1 } }),
			chanceButton = false,
			lock = 0,
			climb = 0,
			hold = w({ { 0, 70 }, { 1, 30 } }),
			holdChange = 0.05,
			sleeper = 0,
			seconds = 1.2,
		},
		{ -- 中
			omen = 0.3,
			seals = w({ { 2, 70 }, { 3, 30 } }),
			falseStarts = w({ { 0, 60 }, { 1, 40 } }),
			cutIn = w({ { "none", 80 }, { "bronze", 20 } }),
			chanceButton = false,
			lock = 0,
			climb = 1,
			hold = w({ { 1, 50 }, { 2, 40 }, { 3, 10 } }),
			holdChange = 0.25,
			sleeper = 0.05,
			seconds = 2.5,
		},
		{ -- 大
			omen = 0.7,
			seals = w({ { 3, 60 }, { 4, 40 } }),
			falseStarts = w({ { 1, 50 }, { 2, 40 }, { 3, 10 } }),
			cutIn = w({ { "none", 30 }, { "silver", 42 }, { "gold", 28 } }),
			chanceButton = true,
			lock = 0,
			climb = 2,
			hold = w({ { 2, 20 }, { 3, 60 }, { 4, 20 } }),
			holdChange = 0.5,
			sleeper = 0.10,
			seconds = 4.5,
		},
		{ -- 最大
			omen = 1,
			seals = w({ { 3, 20 }, { 4, 80 } }),
			falseStarts = w({ { 2, 40 }, { 3, 60 } }),
			cutIn = w({ { "gold", 1 } }),
			chanceButton = true,
			lock = 0.4,
			climb = 3,
			hold = w({ { 3, 30 }, { 4, 70 } }),
			holdChange = 0.7,
			sleeper = 0.15,
			seconds = 10,
		},
	},
	batch = {
		foreshadow = { 0, 0, 0.10, 0.60, 0.90 }, -- [1] 一覧は 3D へ行かないので 0（D-363）
		swarm = { 0, 0, 0.02, 0.15, 0.50 },
	},
}
