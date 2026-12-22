--!strict
-- BGM の表（D-392・D-490。04章 §18）。曲はグループの持ち物で上げた音声（元の MP3 は assets/bgm）。
-- どの場面でどの曲かを決めるのは src/client/audio/MusicPlan（純粋な関数）、鳴らすのは src/client/audio/Music。
--   main      通常の画面（マップを開いているときなど）。曲が終わるたびに、この中からランダムに次の曲
--   guild     ギルドを開いている間（guildScreens の画面が開いている間）。終わったら同じ曲をもう一度
--   raid      マップにレイドボスが現れたとき1回。終わったら main へ
--   merchant  マップに旅の商人が現れたとき1回。終わったら main へ
--   smith     マップに伝説の鍛冶屋が現れたとき1回。終わったら main へ（D-484）
--   rareDungeon  マップにレアダンジョン（水晶の祠）が現れたとき1回。終わったら main へ（D-490）
-- ギルドを開いている間に現れた分は、閉じて地図に戻ったとき、まだ地図にいれば流す（ユーザーの判断 2026-12-05）。
-- そろっていればレイド → 商人 → 鍛冶屋 → レアダンジョンの順。チュートリアル中は地図のイベントを出さないので、その間は流さない（Interrupts）。

return {
	tracks = {
		main01 = { asset = "rbxassetid://121350975837698", file = "guild RPG BGM01.mp3" },
		main02 = { asset = "rbxassetid://132933411979867", file = "guild RPG BGM02.mp3" },
		guild01 = { asset = "rbxassetid://105556593904370", file = "guild RPG guildhouse BGM01.mp3" },
		raid01 = { asset = "rbxassetid://97205216706110", file = "guild RPG RadeBOSS01.mp3" },
		merchant01 = { asset = "rbxassetid://110308555215253", file = "guild RPG merchant BGM01.mp3" },
		smith01 = { asset = "rbxassetid://92494769660416", file = "The Forge Beyond the Wastes" },
		rare01 = { asset = "rbxassetid://129319097885350", file = "The Arcane Crystal Sanctuary" },
	},
	main = { "main01", "main02" },
	guild = "guild01",
	raid = "raid01",
	merchant = "merchant01",
	smith = "smith01",
	rareDungeon = "rare01",
	-- ギルドの曲にする画面（Nav の画面の id。どれかが重なりのどこかに開いている間）。
	-- ギルドの中の画面（拡張・訓練・ショップ・設定）はギルドの上に重なるので GuildHall だけでよい。
	-- 設定はマップの右上からも開くので入れない（そのときはメインの曲のまま）
	guildScreens = { "GuildHall" },
	-- 曲の切り替え：前の曲を小さくしながら次の曲を大きくする秒
	fadeSeconds = 1.5,
	-- ジングルなど BGM を下げて聞かせる効果音（Sounds の duckMusic）が鳴るとき、BGM を 0 まで下げる秒（D-453）。
	-- 鳴り終わったら fadeSeconds で戻す
	duckFadeSeconds = 0.4,
	-- 音楽の音量が最大（musicVolume = volumeSteps）のときの Sound.Volume
	volume = 0.5,
}
