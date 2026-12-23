--!strict
-- メイン画面の部品（ボタン・一覧・所持金の札）を隠しておく幕（D-507）。
--   ゲームに入ったときは隠しておき、ログインのまとめ「おかえりなさい」（S-01）を回収したところで見せる。
--   まとめの前後で宝箱の数が増減して見えないように、部品は増えたあとの数で初めて現れる。
--   まとめがないときは、カメラが街に着いたら見せる（hub/LoginSequence が決める）。
--   3D の地図・カメラ・獲得の演出（ui/RewardBurst）は隠さない。

local Signal = require("../ui/Signal")

local HubVeil = {}

HubVeil.lifted = Signal.new() :: Signal.Signal<boolean> -- 部品を見せたとき（1回だけ）

local on = true

-- まだ隠しているか
function HubVeil.on(): boolean
	return on
end

-- 部品を見せる
function HubVeil.lift()
	if on then
		on = false
		HubVeil.lifted:fire(true)
	end
end

return HubVeil
