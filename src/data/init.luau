--!strict
-- マスターデータの束（docs/system/04_master_data.md）
-- ファイルを追加したらここに登録する。検証は src/core/MasterData.luau が行う。

return {
	Constants = require("@self/Constants"),
	Rarities = require("@self/Rarities"),
	Jobs = require("@self/Jobs"),
	Gifts = require("@self/Gifts"),
	Modifiers = require("@self/Modifiers"),
	EquipmentBases = require("@self/EquipmentBases"),
	EquipmentLooks = require("@self/EquipmentLooks"),
	Items = require("@self/Items"),
	Monsters = require("@self/Monsters"),
	Dungeons = require("@self/Dungeons"),
	LootTables = require("@self/LootTables"),
	StarterSet = require("@self/StarterSet"),
	Tutorial = require("@self/Tutorial"), -- チュートリアル（D-372〜D-380）。洞窟は Dungeons に入れない
	Appearances = require("@self/Appearances"),
	Names = require("@self/Names"),
	Uniques = require("@self/Uniques"),
	Signatures = require("@self/Signatures"), -- 特産品（D-411）
	GreatDungeons = require("@self/GreatDungeons"), -- 大型ダンジョン（D-441）。Dungeons の一覧には入れない
	Relics = require("@self/Relics"), -- レリック（D-444）
	Expansions = require("@self/Expansions"),
	Products = require("@self/Products"), -- Robux で売る品（D-458）
	Engage = require("@self/Engage"), -- お気に入り・コミュニティを勧める（D-462）
	DailyTraits = require("@self/DailyTraits"),
	SpecialChests = require("@self/SpecialChests"),
	ChestFxScripts = require("@self/ChestFxScripts"), -- 開封演出の台本の信頼度の表（D-321）
	ChestFxWorlds = require("@self/ChestFxWorlds"), -- 別の世界の開封演出の解放の表
	Quests = require("@self/Quests"),
	LoginBonus = require("@self/LoginBonus"),
	PlaytimeRewards = require("@self/PlaytimeRewards"),
	MapEvents = require("@self/MapEvents"),
	Images = require("@self/Images"),
	BalanceTargets = require("@self/BalanceTargets"), -- バランスの目標（ツール用。MB）
	ExperienceScores = require("@self/ExperienceScores"), -- 体験スコアの線（ツール用。MX、D-301）
	Analytics = require("@self/Analytics"), -- 計測の名前と段の表（D-387・D-390）
	Music = require("@self/Music"), -- BGM（D-392）
	Sounds = require("@self/Sounds"), -- 効果音（D-393）
	LocAliases = require("@self/LocAliases"), -- ローカライズ表でまとめた Key の読み替え（D-437）
	LocSources = require("@self/LocSources"), -- Source で引くときの取り違えを防ぐ表（D-437）
	AnalyticsReport = require("@self/AnalyticsReport"), -- 毎週の報告の判定の表（ツール用。MA-3、D-388・D-390）
}
