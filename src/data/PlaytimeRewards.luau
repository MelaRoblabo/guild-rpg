--!strict
-- プレイ時間の段階（D-154、docs/system/04_master_data.md §10、06章 §20）
-- 今日のオンラインの合計（日の区切りで 0 に戻す。1日 Constants.playtimeDailyCapSeconds まで）が minutes に届いたら、
-- その段階の報酬を受け取り箱へ入れる。宝箱は特別な宝箱 special:playtime（D-171）
-- 各行：minutes（昇順）, rewards（形は Quests と同じ。ゴールドは goldMult：D-190）。報酬の量は M7b-6 で配分（D-160, D-200：プレイ時間の列はゴールド10・宝箱5・チケット5%）に寄せた。
-- ゴールドはコアで配分の約10%（D-205：D-154 の「数%」より D-160 を優先。1段あたりオンライン1時間の直接のゴールドの約10%）
-- MB-6：D-319 の遊び方の型で、ゴールドを約0.6倍にした（16・20・24 → 10・12・14。docs/reports/MB6_balance.md）
-- D-356：宝箱は後の段ほどレアが出やすい（段ごとの rarityWeights。画面の宝箱の絵はその段で一番出やすいレアリティ）。
--   宝箱の価値（売値の倍率 sellRarityMult の期待値 × 数）が前と同じになるよう数を減らした：30分 40→30・1時間 60→35・2時間 80→35
-- D-422：ゴールドの配分で冒険が 71%（目標 60）だったので、プレイ時間・クエストのゴールドを約1.6倍（10・12・14 → 16・19・22）
-- D-421：宝箱を減らした（D-408）ので、宝箱の配分でプレイ時間が 14%（目標5%）になっていた。数を減らす：10分 20・30分 20・1時間 12・2時間 12（最初の1時間の段は減らしすぎない。10で人に近い型の30分〜2時間の節目のない間が延びた）

local PLAYTIME_CHEST = "special:playtime"

return {
	{ minutes = 5, rewards = { goldMult = 16 } }, -- M7b-6
	{
		minutes = 10,
		rewards = {
			goldMult = 16,
			chests = { { pileKey = PLAYTIME_CHEST, count = 20, rarityWeights = { 70, 20, 8, 2 } } },
		},
	},
	{ minutes = 20, rewards = { goldMult = 19 } },
	{
		minutes = 30,
		rewards = {
			goldMult = 19,
			chests = { { pileKey = PLAYTIME_CHEST, count = 20, rarityWeights = { 25, 55, 15, 5 } } }, -- D-356。D-421：30 → 20
			items = { itm_slot_ticket = 1, itm_potion_appearance_change = 1 }, -- 手鏡は30分の段で1日1個（D-329）
		},
	},
	{ minutes = 45, rewards = { goldMult = 19 } },
	{
		minutes = 60,
		rewards = {
			goldMult = 19,
			chests = { { pileKey = PLAYTIME_CHEST, count = 12, rarityWeights = { 10, 25, 55, 10 } } }, -- D-356。D-421：35 → 12
			items = { itm_slot_ticket = 1 },
		},
	},
	{ minutes = 90, rewards = { goldMult = 22 } },
	{
		minutes = 120,
		rewards = {
			goldMult = 22,
			chests = { { pileKey = PLAYTIME_CHEST, count = 12, rarityWeights = { 5, 15, 35, 45 } } }, -- D-356。D-421：35 → 12
			items = { itm_slot_ticket = 2 },
		},
	},
}
