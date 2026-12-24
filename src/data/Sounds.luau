--!strict
-- 効果音（SE）の表（D-393。04章 §19。一覧と音の中身は docs/reports/SFX_list.md）。
-- 鳴らすのは src/client/audio/Sfx（Sfx.play("ui_tap")）。連打の間引きと音程のゆらぎは src/client/audio/SfxGate（純粋な関数）。
--   asset   rbxassetid://<数字>。まだ選んでいない音は書かない（鳴らさずに飛ばす）
--   by      上げた人（Creator Store の音。"Roblox" は公式）。ほかの人の音は消されて鳴らなくなることがあるので、差し替えるときの目印
--   volume  音ごとの大きさ（1 が基準。設定の効果音の音量 × 表の volume × これ）
--   gap     同じ音を続けて鳴らさない秒（カウントアップの刻みなど連打する音）
--   jitter  鳴らすたびに音程をばらす幅（0.05 なら 0.95〜1.05 倍の速さ）
--   length  長い音の頭だけ鳴らす秒（その後 0.2 秒で小さくして止める）。書かなければ最後まで
--   file    自分たちで作って上げた音の元のファイル（assets/se。by はグループ）。2026-12-05 の 41 個は Kenney（CC0）と ElevenLabs で作り、
--           無音を切って音量をそろえてから上げた（ユーザーが聞き比べて選んだ）
--   same    別の鍵と同じ音を使う（asset・length はその鍵のもの、volume は掛け合わせ）。似た音は1つにまとめる（2026-12-05）
--   minDistance・maxDistance  3D の音（Sfx.attach で物から鳴らす）の聞こえる範囲。minDistance までは全部の大きさ、maxDistance で 0
--   duckMusic  true なら鳴っている間 BGM を下げる（Music.duckFadeSeconds で 0 へ、鳴り終わったら fadeSeconds で戻す：D-453）。ジングル用
--   speed   いつもの速さ（音程）。same で同じ音を段ごとに高く・低く鳴らすとき（封印の割れ・昇格・商人の退場）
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
		odds_count_loop = {
			asset = "rbxassetid://130479753741888",
			by = "group 377268203",
			file = "assets/se/Number_up2.mp3",
			volume = 2,
			gap = 0,
			jitter = 0,
		}, -- 開封の装備の戦力の数字が数え上がっている間（ループ。ユーザーが作った音。D-505）
		odds_count_fix = {
			asset = "rbxassetid://116841983382932",
			by = "group 377268203",
			file = "assets/se/Number_fix3.mp3",
			volume = 1.5,
			gap = 0.1,
			jitter = 0,
		}, -- 開封の装備の戦力の数字が決まった（ユーザーが作った音。D-505）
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

		-- 2. メイン画面（3D マップ）（まだ選んでいない音は asset なし）
		loading_reveal = { same = "fx_enchant", volume = 1, gap = 1, jitter = 0 }, -- 読み込み画面の羅針盤が開いて地図が見える（D-431。仮：fx_enchant と同じ音）
		map_tap_object = { same = "ui_select", volume = 1, gap = 0.1, jitter = 0 }, -- ダンジョン・ギルド・馬車を押した
		map_cart_depart = {
			asset = "rbxassetid://139146625743817",
			by = "group 377268203",
			file = "assets/se/The_sound_of_a_woode_#3-1796455022983.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 馬車が出発（ダンジョンへ。ユーザーが作る音）
		map_cart_return = {
			asset = "rbxassetid://78566812571277",
			by = "group 377268203",
			file = "assets/se/map_cart_return.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 馬車が帰還
		map_result_clear = {
			asset = "rbxassetid://74196451955405",
			by = "group 377268203",
			file = "assets/se/success.mp3",
			volume = 1.5,
			gap = 0.5,
			jitter = 0,
		}, -- ダンジョン攻略成功のハンコと同時に鳴るジングル（ユーザーが作った音）
		map_result_fail = {
			asset = "rbxassetid://140661512426836",
			by = "group 377268203",
			file = "assets/se/fail.mp3",
			volume = 1.5,
			gap = 0.5,
			jitter = 0,
		}, -- ダンジョン攻略失敗のハンコと同時に鳴るジングル（ユーザーが作った音）
		map_merchant_appear = {
			asset = "rbxassetid://83716269776593",
			by = "group 377268203",
			file = "assets/se/map_merchant_appear.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 旅の商人が現れる（煙）
		map_merchant_leave = { same = "map_merchant_appear", speed = 0.8, volume = 1, gap = 0.1, jitter = 0 }, -- 商人が去る
		map_raid_appear = {
			asset = "rbxassetid://134705199118654",
			by = "group 377268203",
			file = "assets/se/map_raid_appear.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- レイドボスが現れる
		map_raid_defeat = { same = "fx_shockwave", volume = 1, gap = 0.1, jitter = 0 }, -- レイドボスを討伐
		map_rare_appear = { same = "dungeon_unlock", volume = 1, gap = 0.1, jitter = 0 }, -- 水晶の祠がせり上がる
		map_rare_leave = { same = "dungeon_unlock", volume = 1, gap = 0.1, jitter = 0 }, -- 祠が沈む
		map_event_ending = { same = "fx_count_tick", volume = 1, gap = 0.1, jitter = 0 }, -- マップイベントの締め切り間近（3回まで）
		map_daily = {
			asset = "rbxassetid://139760236997706",
			by = "group 377268203",
			file = "assets/se/map_daily.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 日替わりのダンジョンの目印が変わる
		-- 戦っている所（ふつうのダンジョン・レアダンジョンを探索している間、レイドボスと戦っている間）の物から鳴らすループ。
		-- 3D の音：カメラが minDistance より近いと全部の大きさ、maxDistance で聞こえなくなる（物へ寄ったときの距離は 26）。
		-- パーティの面を開いている間は鳴らさない（hub/BattleSounds）
		-- 探索の面（バトル中：screens/party/ExploreView）。1ターンに何人も攻撃するので、攻撃の音は間引いて音程をばらす
		explore_appear = {
			asset = "rbxassetid://95954720808513",
			by = "group 377268203",
			file = "assets/se/explore_appear.ogg",
			volume = 1,
			gap = 0.2,
			jitter = 0.03,
		}, -- 敵が左から出てくる
		explore_slash = {
			asset = "rbxassetid://120302052575302",
			by = "group 377268203",
			file = "assets/se/explore_slash.mp3",
			volume = 1,
			gap = 0.06,
			jitter = 0.08,
		}, -- 物理の攻撃が当たる
		explore_magic = {
			asset = "rbxassetid://130441948756401",
			by = "group 377268203",
			file = "assets/se/explore_magic.mp3",
			volume = 1,
			gap = 0.06,
			jitter = 0.08,
		}, -- 魔法の弾が敵に当たる
		explore_magic_enemy = { same = "explore_magic", speed = 0.8, volume = 1, gap = 0.06, jitter = 0.05 }, -- 敵の魔法がメンバーに当たる（低く）
		explore_crit = {
			asset = "rbxassetid://138840290542925",
			by = "group 377268203",
			file = "assets/se/explore_crit.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0.03,
		}, -- 会心の一撃
		explore_hurt = {
			asset = "rbxassetid://97895590537143",
			by = "group 377268203",
			file = "assets/se/explore_hurt.ogg",
			volume = 1,
			gap = 0.08,
			jitter = 0.08,
		}, -- メンバーが敵の攻撃を受ける
		explore_heal = {
			asset = "rbxassetid://90020818699131",
			by = "group 377268203",
			file = "assets/se/explore_heal.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0.05,
		}, -- 回復（回復役・吸収）
		explore_fountain = { same = "explore_heal", volume = 1, gap = 0.1, jitter = 0 }, -- 回復の泉
		explore_defeat = {
			asset = "rbxassetid://124206936606100",
			by = "group 377268203",
			file = "assets/se/explore_defeat.ogg",
			volume = 1,
			gap = 0.2,
			jitter = 0.03,
		}, -- 敵を倒す（光ってはじけて消える）
		explore_trap = {
			asset = "rbxassetid://101232359716871",
			by = "group 377268203",
			file = "assets/se/explore_trap.ogg",
			volume = 1,
			gap = 0.2,
			jitter = 0.03,
		}, -- 罠が働く
		explore_chest_land = {
			asset = "rbxassetid://119013753122557",
			by = "group 377268203",
			file = "assets/se/explore_chest_land.ogg",
			volume = 1,
			gap = 0.08,
			jitter = 0.06,
		}, -- 宝箱が上から落ちて床に当たる
		explore_chest_bonus = {
			asset = "rbxassetid://71802192579635",
			by = "group 377268203",
			file = "assets/se/explore_chest_bonus.ogg",
			volume = 1,
			gap = 0.2,
			jitter = 0,
		}, -- 探索の再生：効果で宝箱が増えて「Bonus +N」（D-471）
		map_battle = {
			asset = "rbxassetid://135328294455255",
			by = "group 377268203",
			file = "assets/se/From_outside_the_doo_#2-1796456302875.mp3",
			volume = 1.5,
			gap = 0,
			jitter = 0,
			minDistance = 20,
			maxDistance = 50,
		},
		map_ambience = {
			asset = "rbxassetid://121767679919573",
			by = "group 377268203",
			file = "assets/se/map_ambience.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 部屋の空気（ループ）

		-- 3.1 宝箱の開封中・一覧（まだ選んでいない音は asset なし）
		chest_open_small = {
			asset = "rbxassetid://115452283395136",
			by = "group 377268203",
			file = "assets/se/chest_open_small.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 宝箱が1つ開く（演出なし。連打）
		chest_item = { same = "explore_chest_bonus", volume = 0.6, gap = 0.08, jitter = 0.04 }, -- 開封の一覧：残る装備のマスが出る（連打：D-514）
		chest_hold = {
			asset = "rbxassetid://132783020987191",
			by = "group 377268203",
			file = "assets/se/chest_hold.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 演出つきの箱が取り置きの列へ・並ぶ場面で弱い光（D-470）
		chest_lineup_land = {
			asset = "rbxassetid://112679966515446",
			by = "group 377268203",
			file = "assets/se/chest_lineup_land.ogg",
			volume = 1,
			gap = 0.08,
			jitter = 0.06,
		}, -- 並ぶ場面：宝箱が木の台に落ちて弾む（D-470）
		chest_lineup_hot = {
			asset = "rbxassetid://126789151628291",
			by = "group 377268203",
			file = "assets/se/chest_lineup_hot.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 並ぶ場面：強い光（3・4）で期待を煽る（D-470）
		chest_sleeper = {
			asset = "rbxassetid://94827102448831",
			by = "group 377268203",
			file = "assets/se/chest_sleeper.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 確変：明かす舞台で本当の光まで上がり切った一打（D-470）
		chest_to_gold = {
			asset = "rbxassetid://105035027453602",
			by = "group 377268203",
			file = "assets/se/chest_to_gold.ogg",
			volume = 1,
			gap = 0.06,
			jitter = 0.05,
		}, -- 開封の一覧：開いた宝箱がゴールドのマスに変わる（D-469）
		chest_hold_up = {
			asset = "rbxassetid://108826059477733",
			by = "group 377268203",
			file = "assets/se/chest_hold_up.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 取り置きの光が1段上がる
		chest_foreshadow = { volume = 1, gap = 0.1, jitter = 0 }, -- 取り置きの箱がカタカタ
		chest_swarm = { volume = 1, gap = 0.1, jitter = 0 }, -- 金の羽根の群れ
		chest_autosell = { same = "sell", volume = 1, gap = 0.1, jitter = 0 }, -- 自動売却（コインのチャリン）

		-- 3.2 宝箱の1箱ずつ（3D の舞台）（まだ選んでいない音は asset なし）
		fx_stage_in = { same = "fx_fly_start", volume = 1, gap = 0.1, jitter = 0 }, -- 地図から舞台へカメラが移る
		fx_power_off = {
			asset = "rbxassetid://123620126633632",
			by = "group 377268203",
			file = "assets/se/fx_power_off.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 暗転「プツッ」
		fx_heartbeat = {
			asset = "rbxassetid://82832847004526",
			by = "group 377268203",
			file = "assets/se/fx_heartbeat.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 確定演出の鼓動
		fx_pillar = {
			asset = "rbxassetid://85370147970346",
			by = "group 377268203",
			file = "assets/se/fx_pillar.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 光の柱が落ちる
		fx_rumble = {
			asset = "rbxassetid://94007523112695",
			by = "group 377268203",
			file = "assets/se/fx_rumble.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 予告の地鳴り（ループ）
		fx_seal_break_1 = {
			asset = "rbxassetid://110825243075867",
			by = "group 377268203",
			file = "assets/se/Number_fix2.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 封印の石が割れる 1つ目（2026-12-06 ユーザーが作った Number_fix2 に替えた。前は 88164887219984）
		fx_seal_break_2 = { same = "fx_seal_break_1", speed = 1.08, volume = 1, gap = 0.1, jitter = 0 }, -- 封印の石が割れる 2つ目
		fx_seal_break_3 = { same = "fx_seal_break_1", speed = 1.17, volume = 1, gap = 0.1, jitter = 0 }, -- 封印の石が割れる 3つ目
		fx_seal_break_4 = { same = "fx_seal_break_1", speed = 1.26, volume = 1, gap = 0.1, jitter = 0 }, -- 封印の石が割れる 4つ目（強く）
		fx_lid_rattle = {
			asset = "rbxassetid://98769047261659",
			by = "group 377268203",
			file = "assets/se/fx_lid_rattle.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 擬似連の溜め（箱が震える）
		fx_lid_burst = {
			asset = "rbxassetid://122176473680566",
			by = "group 377268203",
			file = "assets/se/fx_lid_burst.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 擬似連でふたが弾けて光が漏れる
		fx_lid_slam = { same = "fx_shockwave", volume = 1, gap = 0.1, jitter = 0 }, -- 擬似連でふたが叩きつけるように閉じる
		fx_lightning = {
			asset = "rbxassetid://107626030617013",
			by = "group 377268203",
			file = "assets/se/fx_lightning.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 稲妻
		fx_cutin = {
			asset = "rbxassetid://121112311366107",
			by = "group 377268203",
			file = "assets/se/fx_cutin.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- カットインの板が飛び込む
		fx_chance_loop = {
			asset = "rbxassetid://90321272618186",
			by = "group 377268203",
			file = "assets/se/fx_chance_loop.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- Open を待つ間（ループ）
		fx_open = {
			asset = "rbxassetid://107250733335525",
			by = "group 377268203",
			file = "assets/se/fx_open.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- Open を押した・ふたが開く
		fx_burst = {
			asset = "rbxassetid://97585309542868",
			by = "group 377268203",
			file = "assets/se/fx_burst.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 開いた瞬間の光の爆発
		fx_card_spin = { same = "fx_fly_start", volume = 1, gap = 0.1, jitter = 0 }, -- カードが回る
		fx_climb_1 = {
			asset = "rbxassetid://100458375474413",
			by = "group 377268203",
			file = "assets/se/fx_climb_1.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 昇格で格が上がる 1段目
		fx_climb_2 = { same = "fx_climb_1", speed = 1.06, volume = 1, gap = 0.1, jitter = 0 }, -- 昇格 2段目
		fx_climb_3 = { same = "fx_climb_1", speed = 1.12, volume = 1, gap = 0.1, jitter = 0 }, -- 昇格 3段目
		fx_climb_4 = { same = "fx_climb_1", speed = 1.19, volume = 1, gap = 0.1, jitter = 0 }, -- 昇格 4段目
		fx_climb_5 = { same = "fx_climb_1", speed = 1.26, volume = 1, gap = 0.1, jitter = 0 }, -- 昇格 5段目
		fx_reveal_rank_1 = {
			asset = "rbxassetid://74620681022264",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_1～fx_reveal_rank_4.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表が見えた（Common）
		fx_reveal_rank_2 = {
			asset = "rbxassetid://74620681022264",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_1～fx_reveal_rank_4.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表（Uncommon）
		fx_reveal_rank_3 = {
			asset = "rbxassetid://74620681022264",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_1～fx_reveal_rank_4.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表（Rare）
		fx_reveal_rank_4 = {
			asset = "rbxassetid://74620681022264",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_1～fx_reveal_rank_4.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表（Epic）
		fx_reveal_rank_5 = {
			asset = "rbxassetid://136314338446861",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_5.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表（Legendary）
		fx_reveal_rank_6 = {
			asset = "rbxassetid://78912408664059",
			by = "group 377268203",
			file = "assets/se/fx_reveal_rank_6.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 最後の表（Mythic）
		fx_enchant = {
			asset = "rbxassetid://111866924803943",
			by = "group 377268203",
			file = "assets/se/fx_enchant.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- エンチャント開眼
		fx_impact = {
			asset = "rbxassetid://71089770202703",
			by = "group 377268203",
			file = "assets/se/fx_impact.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 衝撃（ヒットストップ）
		fx_shockwave = {
			asset = "rbxassetid://122303981133702",
			by = "group 377268203",
			file = "assets/se/fx_shockwave.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 衝撃波の輪
		fx_feathers = {
			asset = "rbxassetid://136000603085044",
			by = "group 377268203",
			file = "assets/se/fx_feathers.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 羽根が舞う
		fx_tree_sprout = {
			asset = "rbxassetid://140089376366302",
			by = "group 377268203",
			file = "assets/se/fx_tree_sprout.ogg",
			volume = 0.8,
			gap = 0.1,
			jitter = 0,
		}, -- 「世界樹」：光のしずくが落ちて芽が出る
		fx_tree_grow = {
			asset = "rbxassetid://127150856923854",
			by = "group 377268203",
			file = "assets/se/fx_tree_grow.ogg",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「世界樹」：根と枝が伸びてきしむ
		fx_tree_snap = {
			asset = "rbxassetid://115693257883223",
			by = "group 377268203",
			file = "assets/se/fx_tree_snap.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「世界樹」：しなった枝がはじける
		fx_tree_bloom = {
			asset = "rbxassetid://134795369409041",
			by = "group 377268203",
			file = "assets/se/fx_tree_bloom.ogg",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「世界樹」：一面に花が開く
		fx_ocean_drop = {
			asset = "rbxassetid://134687612971159",
			by = "group 377268203",
			file = "assets/se/fx_ocean_drop.ogg",
			volume = 0.8,
			gap = 0.1,
			jitter = 0,
		}, -- 「部屋が海に沈む」：光る水がひとしずく
		fx_ocean_flood = {
			asset = "rbxassetid://123589765264215",
			by = "group 377268203",
			file = "assets/se/fx_ocean_flood.ogg",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「部屋が海に沈む」：水が流れこみ、もぐる
		fx_ocean_whale = {
			asset = "rbxassetid://82501819743446",
			by = "group 377268203",
			file = "assets/se/fx_ocean_whale.ogg",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「部屋が海に沈む」：くじらの声
		fx_ocean_breach = {
			asset = "rbxassetid://81330555872014",
			by = "group 377268203",
			file = "assets/se/fx_ocean_breach.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「部屋が海に沈む」：水面を突き破る
		fx_ocean_deep = {
			asset = "rbxassetid://101135983162267",
			by = "group 377268203",
			file = "assets/se/fx_ocean_deep.ogg",
			volume = 0.5,
			gap = 0.1,
			jitter = 0,
		}, -- 「部屋が海に沈む」：水の中（ループ）
		fx_clock_wind = {
			asset = "rbxassetid://92459872468208",
			by = "group 377268203",
			file = "assets/se/fx_clock_wind.mp3",
			volume = 5,
			gap = 0.1,
			jitter = 0,
		}, -- 「からくり宝箱」：ゼンマイが1歯ずつ進む（元の音が小さいので大きめに鳴らす）
		fx_clock_build = {
			asset = "rbxassetid://109957664465021",
			by = "group 377268203",
			file = "assets/se/fx_clock_build.mp3",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「からくり宝箱」：箱が開き続けて城になる
		fx_clock_gate = {
			asset = "rbxassetid://80895504591064",
			by = "group 377268203",
			file = "assets/se/fx_clock_gate.mp3",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「からくり宝箱」：大きな門が開く
		fx_clock_spring = {
			asset = "rbxassetid://128603978197378",
			by = "group 377268203",
			file = "assets/se/fx_clock_spring.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「からくり宝箱」：巨大なばねが弾ける
		fx_sky_rise = {
			asset = "rbxassetid://117809803270888",
			by = "group 377268203",
			file = "assets/se/fx_pillar_rise.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「天を貫く光の柱」：白い柱が宝箱を下から打ち上げる
		fx_sky_cloud = {
			asset = "rbxassetid://99748546064339",
			by = "group 377268203",
			file = "assets/se/fx_pillar_cloud.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「天を貫く光の柱」：厚い雲を突き抜けて青空が開ける
		fx_sky_star = {
			asset = "rbxassetid://113803307082183",
			by = "group 377268203",
			file = "assets/se/fx_pillar_star.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「天を貫く光の柱」：ふたのすき間から夜と星がこぼれる
		fx_sky_night = {
			asset = "rbxassetid://138989472607731",
			by = "group 377268203",
			file = "assets/se/fx_pillar_night.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「天を貫く光の柱」：夜の輪が青空をのみこみ、七色の柱が貫く
		fx_forge_open = {
			asset = "rbxassetid://127239942869599",
			by = "group 377268203",
			file = "assets/se/fx_forge_open.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「星の鍛冶場」：熱い割れ目が走り、床が割れて宝箱が沈む
		fx_forge_lava = {
			asset = "rbxassetid://109591446294291",
			by = "group 377268203",
			file = "assets/se/fx_forge_lava.mp3",
			volume = 0.6,
			gap = 0.1,
			jitter = 0,
		}, -- 「星の鍛冶場」：溶岩の川（くり返し）
		fx_forge_hammer = {
			asset = "rbxassetid://107295608388099",
			by = "group 377268203",
			file = "assets/se/fx_forge_hammer.mp3",
			volume = 0.8,
			gap = 0.1,
			jitter = 0,
		}, -- 「星の鍛冶場」：星の槌の一打目
		fx_forge_hammer_2 = { same = "fx_forge_hammer", speed = 1.12, volume = 0.9, gap = 0.1, jitter = 0 }, -- 二打目（高く）
		fx_forge_hammer_3 = { same = "fx_forge_hammer", speed = 0.86, volume = 1, gap = 0.1, jitter = 0 }, -- 三打目（最大）
		fx_forge_hammer_4 = { same = "fx_forge_hammer", speed = 0.72, volume = 0.7, gap = 0.1, jitter = 0 }, -- 金床へ落ちる（低く）
		fx_forge_quench = {
			asset = "rbxassetid://129064608452698",
			by = "group 377268203",
			file = "assets/se/fx_forge_quench.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「星の鍛冶場」：赤く焼けた品が冷えて、蒸気が立つ
		fx_dragon_inhale = {
			asset = "rbxassetid://129778260183883",
			by = "group 377268203",
			file = "assets/se/fx_dragon_inhale.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「竜の宝」：竜が深く息を吸う
		fx_dragon_inhale_2 = { same = "fx_dragon_inhale", speed = 0.8, volume = 0.9, gap = 0.1, jitter = 0 }, -- 箱が炎を飲みこむ（低く）
		fx_dragon_fire = {
			asset = "rbxassetid://71264372779849",
			by = "group 377268203",
			file = "assets/se/fx_dragon_fire.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「竜の宝」：炎の咆哮
		fx_dragon_fire_2 = { same = "fx_dragon_fire", speed = 0.78, volume = 0.9, gap = 0.1, jitter = 0 }, -- 山場のほえ声（低く）
		fx_dragon_growl = {
			asset = "rbxassetid://111559626753591",
			by = "group 377268203",
			file = "assets/se/fx_dragon_growl.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「竜の宝」：竜ののど鳴り
		fx_dragon_coins = {
			asset = "rbxassetid://138879319843922",
			by = "group 377268203",
			file = "assets/se/fx_dragon_coins.mp3",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 「竜の宝」：金貨の山が崩れる
		fx_warp_aura = {
			asset = "rbxassetid://102886890545238",
			by = "group 377268203",
			file = "assets/se/fx_warp_aura.mp3",
			volume = 1,
			gap = 0.05,
			jitter = 0,
		}, -- 「異空間ワープ」：箱から黒いオーラが噴き出す
		fx_warp_suck = {
			asset = "rbxassetid://115662190920770",
			by = "group 377268203",
			file = "assets/se/fx_warp_suck.mp3",
			volume = 1,
			gap = 0.05,
			jitter = 0,
		}, -- 「異空間ワープ」：門に吸い込まれ、最後にふっと切れる
		fx_warp_void = {
			asset = "rbxassetid://105743769379090",
			by = "group 377268203",
			file = "assets/se/fx_warp_void.mp3",
			volume = 0.8,
			gap = 0.05,
			jitter = 0,
		}, -- 「異空間ワープ」：静かな亜空間（繰り返す）
		fx_warp_crack = {
			asset = "rbxassetid://97726274073226",
			by = "group 377268203",
			file = "assets/se/fx_warp_crack.mp3",
			volume = 0.8,
			gap = 0.05,
			jitter = 0,
		}, -- 「異空間ワープ」：空間にひびが1本走る（1本ごとに高く。6 まで）
		fx_warp_crack_2 = { same = "fx_warp_crack", speed = 1.09, volume = 1, gap = 0.05, jitter = 0 },
		fx_warp_crack_3 = { same = "fx_warp_crack", speed = 1.19, volume = 1, gap = 0.05, jitter = 0 },
		fx_warp_crack_4 = { same = "fx_warp_crack", speed = 1.3, volume = 1, gap = 0.05, jitter = 0 },
		fx_warp_crack_5 = { same = "fx_warp_crack", speed = 1.41, volume = 1, gap = 0.05, jitter = 0 },
		fx_warp_crack_6 = { same = "fx_warp_crack", speed = 1.54, volume = 1, gap = 0.05, jitter = 0 },
		fx_warp_shatter = {
			asset = "rbxassetid://125331625611310",
			by = "group 377268203",
			file = "assets/se/fx_warp_shatter.mp3",
			volume = 1,
			gap = 0.05,
			jitter = 0,
		}, -- 「異空間ワープ」：宝箱が空間を突き破る
		fx_meadow_leak_1 = {
			asset = "rbxassetid://114323101125711",
			by = "group 377268203",
			file = "assets/se/fx_meadow_leak.ogg",
			volume = 0.7,
			gap = 0.05,
			jitter = 0,
		}, -- 「光の大草原」：ふたの隙間から光が1本もれる（出るたびに高く。4 まで）
		fx_meadow_leak_2 = { same = "fx_meadow_leak_1", speed = 1.12, volume = 1, gap = 0.05, jitter = 0 },
		fx_meadow_leak_3 = { same = "fx_meadow_leak_1", speed = 1.26, volume = 1, gap = 0.05, jitter = 0 },
		fx_meadow_leak_4 = { same = "fx_meadow_leak_1", speed = 1.41, volume = 1, gap = 0.05, jitter = 0 },
		fx_meadow_swell = {
			asset = "rbxassetid://138704592689277",
			by = "group 377268203",
			file = "assets/se/fx_meadow_swell.ogg",
			volume = 0.9,
			gap = 0.1,
			jitter = 0,
		}, -- 「光の大草原」：光が扇になって真っ白に満ちる
		fx_meadow_wind = {
			asset = "rbxassetid://136927916321948",
			by = "group 377268203",
			file = "assets/se/fx_meadow_wind.ogg",
			volume = 0.6,
			gap = 0.1,
			jitter = 0,
		}, -- 「光の大草原」：草原の風（ループ）
		fx_finale_sting = { same = "fx_reveal_rank_6", volume = 1, gap = 0.1, jitter = 0 }, -- 大以上の最後（短いファンファーレ）
		fx_equip = {
			asset = "rbxassetid://130167244146847",
			by = "group 377268203",
			file = "assets/se/fx_equip.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 明かす画面で Equip

		-- 4. 雇用（まだ選んでいない音は asset なし）
		hire_greet = { same = "fx_toast", volume = 1, gap = 0.1, jitter = 0 }, -- 受付嬢に話しかける（ベル）
		hire_card_zoom = {
			asset = "rbxassetid://76760729293538",
			by = "group 377268203",
			file = "assets/se/hire_card_zoom.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 求人票が真ん中に大きくなる
		hire_reroll = { same = "hire_card_zoom", volume = 1, gap = 0.1, jitter = 0 }, -- 求人票を引き直す
		hire_stat_roll = {
			asset = "rbxassetid://81494798949899",
			by = "group 377268203",
			file = "assets/se/hire_stat_roll.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 面接で数字が回る（ループ。転生でも使う）
		hire_stat_lock = { same = "ui_select", volume = 1, gap = 0.1, jitter = 0 }, -- 数字が1つ決まる（転生でも使う）
		hire_stat_good = { same = "quest_done", volume = 1, gap = 0.1, jitter = 0 }, -- 良い数字・最高値
		hire_total_great = { same = "fx_reveal_rank_4", volume = 1, gap = 0.1, jitter = 0 }, -- Total が Great
		hire_total_amazing = { same = "fx_reveal_rank_5", volume = 1, gap = 0.1, jitter = 0 }, -- Total が Amazing
		hire_unique = { same = "dungeon_unlock", volume = 1, gap = 0.1, jitter = 0 }, -- 特別な訪問者・ユニーク

		-- 5. 転生（まだ選んでいない音は asset なし）
		rebirth_charge_loop = { same = "fx_chance_loop", volume = 1, gap = 0.1, jitter = 0 }, -- 転生の溜め（ループ）
		rebirth_lightning = { same = "fx_lightning", volume = 0.6, gap = 0.1, jitter = 0.06 }, -- 溜めの稲妻（続けて5回走るので小さめ）
		rebirth_reveal = { same = "fx_burst", volume = 1, gap = 0.1, jitter = 0 }, -- 新しい顔が現れる瞬間
		rebirth_bonus = { same = "fx_reveal_rank_4", volume = 1, gap = 0.1, jitter = 0 }, -- BONUS の札が飛び出す
		rebirth_high = { same = "fx_reveal_rank_5", volume = 1, gap = 0.1, jitter = 0 }, -- 上限の9割を超えた特別な演出
		-- ジョブチェンジの演出：職名のハンコが押される瞬間（D-453。ElevenLabs で作り、ユーザーが6案から選んだ）
		job_change = {
			asset = "rbxassetid://104482595012649",
			by = "group 377268203",
			file = "assets/se/job_change.ogg",
			duckMusic = true,
			volume = 1,
			gap = 0.1,
			jitter = 0,
		},
		rebirth_done = {
			asset = "rbxassetid://85588310220110",
			by = "group 377268203",
			file = "assets/se/rebirth_done.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 転生の完了

		-- 6. 冒険・成長・ギルド（まだ選んでいない音は asset なし）
		party_levelup = {
			asset = "rbxassetid://91034624649163",
			by = "group 377268203",
			file = "assets/se/party_levelup.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 冒険者のレベルアップ
		guild_levelup = { volume = 1, gap = 0.1, jitter = 0 }, -- ギルドLvアップ
		dungeon_unlock = {
			asset = "rbxassetid://90140095575525",
			by = "group 377268203",
			file = "assets/se/dungeon_unlock.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- ダンジョン解放
		expand_buy = {
			asset = "rbxassetid://72850377078209",
			by = "group 377268203",
			file = "assets/se/expand_buy.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 拡張を買った
		gold_spend = {
			asset = "rbxassetid://131317086677794",
			by = "group 377268203",
			file = "assets/se/gold_spend.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- ゴールドを使った（コインを払う）
		sell = {
			asset = "rbxassetid://90694915582519",
			by = "group 377268203",
			file = "assets/se/sell.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 売却（コインのチャリン。一括売却はジャラジャラ）
		equip_change = { same = "fx_equip", volume = 1, gap = 0.1, jitter = 0 }, -- 装備の付け替え
		equip_power_up = { same = "party_levelup", volume = 1, gap = 0.1, jitter = 0 }, -- 自動装備で戦力が上がった（金具の音に続けて鳴る明るい上昇の音）
		look_change = {
			asset = "rbxassetid://104247411254056",
			by = "group 377268203",
			file = "assets/se/look_change.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 見た目の変更

		-- 7. ログイン・クエスト・報酬（まだ選んでいない音は asset なし）
		login_summary = { same = "quest_done", volume = 1, gap = 0.1, jitter = 0 }, -- ログイン時のまとめ
		quest_done = {
			asset = "rbxassetid://129447684199866",
			by = "group 377268203",
			file = "assets/se/quest_done.ogg",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- クエストを達成した
		quest_claim = { same = "map_daily", volume = 1, gap = 0.1, jitter = 0 }, -- クエストの報酬を受け取る
		quest_bonus = { same = "fx_reveal_rank_4", volume = 1, gap = 0.1, jitter = 0 }, -- 全部達成のボーナス
		reward_get = { same = "map_daily", volume = 1, gap = 0.1, jitter = 0 }, -- 報酬の受け取り
		merchant_buy = { same = "gold_spend", volume = 1, gap = 0.1, jitter = 0 }, -- 商人で買う
		-- 伝説の鍛冶屋（D-485。大成功のほかは ElevenLabs で作った音）
		smith_hit = {
			asset = "rbxassetid://87431469577521",
			by = "group 377268203",
			file = "assets/se/smith_hit.wav",
			volume = 0.8,
			gap = 0.1,
			jitter = 0.04,
		}, -- 槌を打つ
		smith_hit_last = { same = "smith_hit", speed = 0.88, volume = 1.25, gap = 0.1, jitter = 0 }, -- 最後の一打（低く強く）
		smith_great = { same = "fx_reveal_rank_5", volume = 1, gap = 0.1, jitter = 0 }, -- 大成功
		smith_success = {
			asset = "rbxassetid://100159446123195",
			by = "group 377268203",
			file = "assets/se/smith_success.wav",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 成功（鉄琴が3音かけ上がる）
		smith_fail = {
			asset = "rbxassetid://108740988223757",
			by = "group 377268203",
			file = "assets/se/smith_fail.wav",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 失敗（弱い打音のあと、蒸気で冷める）
		smith_down = {
			asset = "rbxassetid://124564859228604",
			by = "group 377268203",
			file = "assets/se/smith_down.wav",
			volume = 1,
			gap = 0.1,
			jitter = 0,
		}, -- 大失敗（槌が滑り、鉄が落ちる）
	},
}
