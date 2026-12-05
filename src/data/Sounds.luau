--!strict
-- 効果音（SE）の表（D-393。04章 §19。一覧と音の中身は docs/reports/SFX_list.md）。
-- 鳴らすのは src/client/audio/Sfx（Sfx.play("ui_tap")）。連打の間引きと音程のゆらぎは src/client/audio/SfxGate（純粋な関数）。
--   asset   rbxassetid://<数字>。まだ選んでいない音は書かない（鳴らさずに飛ばす）
--   by      上げた人（Creator Store の音。"Roblox" は公式）。ほかの人の音は消されて鳴らなくなることがあるので、差し替えるときの目印
--   volume  音ごとの大きさ（1 が基準。設定の効果音の音量 × 表の volume × これ）
--   gap     同じ音を続けて鳴らさない秒（カウントアップの刻みなど連打する音）
--   jitter  鳴らすたびに音程をばらす幅（0.05 なら 0.95〜1.05 倍の速さ）
--   length  長い音の頭だけ鳴らす秒（その後 0.2 秒で小さくして止める）。書かなければ最後まで
--   file    自分たちで作って上げた音の元のファイル（assets/se。by はグループ）
-- 2026-12-05：UI の共通の音はユーザーが Studio で聞いて選んだ（音量の 2.5・2 と、耳で聞いて下げた音量・刻みの間もユーザーの指定）

return {
	-- 効果音の音量が最大（soundVolume = volumeSteps）のときの大きさ
	volume = 0.6,
	sounds = {
		-- 1. UI の共通の音（Guild UI・D-269 の動きの部品）
		ui_tap = { asset = "rbxassetid://15675032796", by = "Roblox", volume = 1, gap = 0.03, jitter = 0.04 }, -- ボタンを押した
		ui_tap_main = { asset = "rbxassetid://15675059323", by = "Roblox", volume = 1, gap = 0.05, jitter = 0 }, -- 金のメインのボタン
		ui_back = { asset = "rbxassetid://9120890296", by = "ProSoundEffects", volume = 1, gap = 0.05, jitter = 0 }, -- 戻る・閉じる ×
		ui_disabled = { asset = "rbxassetid://104705182812010", by = "Iampopo1701", volume = 1, gap = 0.1, jitter = 0 }, -- 押せないボタン（理由の吹き出し）
		ui_open_panel = { asset = "rbxassetid://15675037413", by = "Roblox", volume = 0.7, gap = 0.1, jitter = 0 }, -- 面が開く
		ui_close_panel = {
			asset = "rbxassetid://9125723208",
			by = "ProSoundEffects",
			volume = 2.5,
			gap = 0.1,
			jitter = 0,
		}, -- 面が閉じる
		ui_tab = { asset = "rbxassetid://82896519916504", by = "D_9173", volume = 2.5, gap = 0.05, jitter = 0 }, -- タブ・LB/RB の切り替え
		ui_toggle = { asset = "rbxassetid://9116283749", by = "ProSoundEffects", volume = 1, gap = 0.05, jitter = 0 }, -- スイッチ
		ui_select = { asset = "rbxassetid://74128299729590", by = "ZelKayser", volume = 1, gap = 0.03, jitter = 0.04 }, -- 一覧で選ぶ
		fx_fly_start = { asset = "rbxassetid://15675024286", by = "Roblox", volume = 0.5, gap = 0.06, jitter = 0.06 }, -- 飛ばすの出発（物のアイコンが画面の上を弧を描いて飛ぶ：Motion.fly。馬車の出発は map_cart_depart で別）
		fx_fly_land = {
			asset = "rbxassetid://15675055424",
			by = "Roblox",
			volume = 1,
			gap = 0.06,
			jitter = 0.06,
			length = 1.5,
		}, -- 飛ばすの到着
		fx_count_tick = {
			asset = "rbxassetid://76648782400374",
			by = "Iampopo1701",
			volume = 0.3,
			gap = 0.2,
			jitter = 0.03,
		}, -- カウントアップの刻み
		fx_count_end = {
			asset = "rbxassetid://123099598211385",
			by = "Iampopo1701",
			volume = 0.8,
			gap = 0.1,
			jitter = 0,
		}, -- カウントアップの止まり
		fx_stamp = {
			asset = "rbxassetid://130312067692211",
			by = "group 377268203",
			file = "assets/se/fx_stamp.mp3",
			volume = 1,
			gap = 0.2,
			jitter = 0,
		}, -- ハンコ（ユーザーが作った音）
		fx_alert = { asset = "rbxassetid://15675043410", by = "Roblox", volume = 1, gap = 0.3, jitter = 0 }, -- 知らせ（画面の中央のアラート）
		fx_toast = {
			asset = "rbxassetid://9125485591",
			by = "ProSoundEffects",
			volume = 1,
			gap = 0.3,
			jitter = 0,
			length = 1.5,
		}, -- 左の帰還のトースト（馬車の鈴）
	},
}
