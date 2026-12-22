--!strict
-- 自動プレイの「1日の流れ」の設定（docs/system/09_cli_sim_autoplay.md §3、D-161）
-- ゲームの数値ではなく、試し方の設定。ログインの回数・時刻は仮（M7b-6）。
--   at      ログインする時刻（その日の 0時からの時間。時刻は tzOffsetHours の地域の時計）
--   minutes そのログインで遊ぶ分数
-- 型は D-319（ライト1回15分・コア2回で1時間・ヘビー3回で4時間。受け取りだけのログインを含む）。

local Schedule = {}

-- 時計の地域（日本時間）。ゲームの日の区切りは UTC 0時＝日本の朝9時（06章 §11、D-168）
Schedule.tzOffsetHours = 9

-- 遊び方の型（D-319）。受け取りだけのログイン（RECEIVE 分）は、留守の報酬を受け取り、宝箱を開け、出し直してすぐ閉じる
local RECEIVE = 3 -- 受け取りだけのログインの分数
Schedule.profiles = {
	light = { -- 1日1回・15分
		{ at = 21.0, minutes = 15 },
	},
	core = { -- 1日2回：朝は受け取りだけ、夜に1時間
		{ at = 7.5, minutes = RECEIVE },
		{ at = 21.0, minutes = 60 },
	},
	heavy = { -- 1日3回：朝・昼は受け取りだけ、夜に4時間
		{ at = 7.0, minutes = RECEIVE },
		{ at = 12.5, minutes = RECEIVE },
		{ at = 19.0, minutes = 240 },
	},
	-- 人に近い型（D-405 ③：序盤の転生の時刻・節目の間隔をオンライン時間で測る）。続けて23時間遊ぶ。方針は player
	player = {
		{ at = 0.5, minutes = 23 * 60 },
	},
}

-- 友達がいる想定（ctx.friendCount。フレンドボタン：D-157）。初期値は「いない」。--friends で変える
Schedule.friendCount = 0

-- 方針の行動の設定（tools/autoplay/Policy.luau の Policy.configure に入れる）
Schedule.behavior = {
	mapEvents = true, -- マップイベント（レアダンジョン・レイド）に空いているパーティを向かわせる
	merchant = true, -- 旅の商人で、誰かの今の装備より良い品を買う
	smith = true, -- 伝説の鍛冶屋で装備のグレードを上げる（D-484。smithOpen が true のときだけ出る）
	smithBudgetShare = 0.3, -- 鍛冶1回に使うのは所持金のこの割合まで
	smithStoneStock = 30, -- 強化石をこの数まで持っていたら、商人から買わない
	merchantBudgetShare = 0.3, -- 商人に使うのは「転生の備え」を除いた所持金のこの割合まで
	bulkSell = true, -- 開封のあとに一括売却（D-167）
	-- 顔の道具（手鏡・ロケット）を使いたい転生の割合（D-405 ⑥の計測）。1 = 毎回「顔を残したい（ロケット）か、
	-- 気に入る顔に引き直したい（手鏡）」と考える。足りなければ不足と数える（Policy の rebirthCapped）
	faceItemShare = 1,
	-- 出ているクエストの雇用・トレーニングをこなす（人はお題を見て動く。D-434 の計測）
	chaseQuests = true,
}

-- 型ごとの方針（指定がなければ --policy の方針）。player は人に近い型（D-405 ③）
Schedule.profilePolicy = { player = "player" }

return Schedule
