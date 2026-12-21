--!strict
-- マスターデータ（クライアントで1回だけ読み込む）。表示用の計算と再生にだけ使う（11章 §1）

local MasterData = require("@game/ReplicatedStorage/Core/MasterData")
local Data = require("@game/ReplicatedStorage/Data")

-- 本番のエクスペリエンスでは、商品・ゲームパスの番号を本番のものにする（サーバーと同じ）
return MasterData.load(MasterData.forUniverse(Data, game.GameId))
