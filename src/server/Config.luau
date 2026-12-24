--!strict
-- サーバーの運用の値（11章 §1・§3・§4）。ゲームの数値ではないものだけを置く（ゲームの数値は src/data）。
-- （仮）の値は運用しながら調整する。

return {
	-- 保存（D-099）
	dataStoreName = "PlayerData_v1", -- 仮。形式を根本から変えるときだけ番号を上げる
	keyPrefix = "player_",
	autosaveSeconds = 60, -- 仮
	lockTimeoutSeconds = 600, -- 仮。これより古いロックは落ちたサーバーのものとみなす
	lockRetrySeconds = 5, -- 仮
	lockRetryCount = 6, -- 仮
	saveRetryCount = 3, -- 仮。待ち時間は 1・2・4 秒と倍にする
	saveSizeWarnBytes = 3000000, -- 仮。DataStore の上限は 4MB
	closeWaitSeconds = 25, -- サーバー終了時に保存を待つ上限（Roblox の BindToClose は最大30秒）

	-- 届け物（D-180、11章 §3.6）。プレイヤーのセーブとは別の DataStore に置く
	deliveryStoreName = "Deliveries_v1", -- 仮
	deliveryKeyPrefix = "delivery_",
	deliveryMaxItems = 100, -- 仮。1人の届け物の箱に置ける数の上限（DataStore の大きさの保護）

	-- 管理者モード（D-306、src/server/Admin）。Studio のテストプレイのほか、ここに登録した UserId だけが使える。
	-- ServerScriptService にあるので端末からは見えない
	adminUserIds = {
		[3407099658] = true,
		[5138611155] = true, -- 2026-12-21 追加
	} :: { [number]: boolean },

	-- サーバー権限・通信（M7-3 で使う）
	advanceIntervalSeconds = 1, -- 仮
	commandRateLimit = 10, -- 仮。1人あたり1秒の上限

	-- 宝箱の演出のバッジ（src/server/Badges）。表の番号が使える体験だけで動かす（未公開の Studio などでは何もしない）
	badgeUniverses = { [10780161110] = true, [10791994147] = true } :: { [number]: boolean }, -- 開発版・本番
	badgeRetrySeconds = { 5, 20, 60 }, -- 仮。失敗したときに次に試すまでの秒

	-- 紹介の届け物を書くきっかけ（D-157・D-180・D-192、11章 §3.7）
	referralRetrySeconds = 60, -- 仮。届け物を書けなかった（DataStore のエラー・箱がいっぱい）ときに次に試すまでの秒

	-- ゲーム外の通知（D-159・D-181、11章 §8）。Open Cloud の CreateUserNotification を HttpService で呼ぶ
	notifyEnabled = true, -- 仮。false なら予約も送信もしない
	notifySecretName = "OpenCloudApiKey", -- 仮。Creator Hub の Secrets に登録する API キーの名前（apis.roblox.com に結び付ける）
	notifyQueueName = "NotifyQueue_v1", -- 仮。送る予約（MemoryStore の SortedMap。鍵 = UserId、並びの鍵 = 送る時刻）
	notifySentMapName = "NotifySent_v1", -- 仮。最後に送った日（MemoryStore の HashMap。1人1日1通の判定）
	notifyPollSeconds = 30, -- 仮。送る時刻が来た予約を探す間隔
	notifyBatch = 20, -- 仮。1回に取り出す予約の数（GetRangeAsync の上限は 200）
	notifyMinAwaySeconds = 6 * 3600, -- 仮。退出からこれだけ空けた最初の「いつも遊ぶ時刻」に送る
	notifyQueueExpirationSeconds = 3 * 24 * 3600, -- 仮。予約の寿命（送られなかった予約は消える。上限 45 日）
	-- 登録した通知の文面の id（Creator Dashboard の Notification strings の asset id）。空なら、その種類は送らない。2026-12-20 に5つ登録した
	-- 文面の差し込み名は count（宝箱の数・冒険者の数）だけ。launchData は "notify:<種類>"（M8 で画面へつなぐ）
	-- 文面はエクスペリエンス（宇宙）ごとに登録するので、宇宙の番号（game.GameId）ごとに持つ。載っていない宇宙では送らない
	notifyMessageIdsByUniverse = {
		[10780161110] = { -- 開発版
			loginUnique = "bc101bfc-6fa9-7c4d-a30e-79d52453086a", -- ① あと1日でログインボーナスのユニーク
			offlineDone = "5cb352da-d3d7-154d-9576-34f45ad0f5c9", -- ② 全パーティ帰還・宝箱 {count} 個（留守番の終わり）
			dailyTrait = "e9e303c3-4623-3948-9db8-9b526c5c8596", -- ③ 今日の日替わりが得意なダンジョン
			rebirthReady = "8ecbed1d-87c9-ca4b-873d-ac98ea030670", -- ④ 転生できる冒険者 {count} 人
			dailyReset = "eced4921-b45f-f34f-9c3c-5d1699dc31c6", -- ⑤ デイリー更新
		},
		[10791994147] = { -- 本番（2026-12-21 登録）
			loginUnique = "ce69051b-5aac-994e-ad0a-37b745d12345",
			offlineDone = "397e65ef-a1b7-7842-9ef7-7ac79c68eeb5",
			dailyTrait = "fecf29fc-3a46-6c42-990c-18190ba19ca3",
			rebirthReady = "c85ff203-d50d-9746-a1cd-de39a405a803",
			dailyReset = "f25fd602-65d9-f14e-a209-336e6c007471",
		},
	} :: { [number]: { [string]: string } },
}
