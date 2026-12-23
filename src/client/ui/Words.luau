--!strict
-- ボタンに添える語（D-245）。全画面で同じ操作には同じ語を使うため、ここ1か所にまとめる。
--   英語ベース＋Roblox の自動翻訳（D-136）。動詞か名詞の1・2語。
--   語を添えないのは、閉じる×と、物そのもの（マップのダンジョン・馬車・品のカード・冒険者の札など）を触るものだけ。

local Words = {
	-- 出発・パーティ
	go = "Go",
	goAgain = "Go Again", -- 帰還のトースト：同じ所へもう一度
	returned = "Returned", -- 帰還のトーストの見出し
	goAll = "Go All",
	editParty = "Edit Party", -- 編成の面・その入口（D-265 ⑥。Menu・Party をそろえた）
	addToParty = "Add to Party", -- 採用の後・控えの人（D-265）
	makeLeader = "Make Leader", -- パーティのリーダーにする（D-271 ①）
	undo = "Undo", -- 入れ替えと自動装備を戻す（D-266 ③）
	skip = "Skip", -- 開封の演出を飛ばす（D-267 ②）
	repeatOn = "Repeat",
	autoRepeat = "Auto Repeat", -- 自動再派遣のスイッチ（D-269 ②）
	form = "Form",
	destination = "Destination",
	autoEquip = "Auto Equip",
	bestParty = "Best Party", -- おまかせ編成（D-463 ②）
	-- 出発の面の攻略ヒントの行の見出し（ボタンではないが、同じ語をそろえるためここに置く：D-250 ③）
	foes = "Foes",
	traps = "Traps",
	-- 宝箱・受け取り箱
	chests = "Chests",
	chestEmpty = "Send a party to a dungeon to bring back chests", -- 宝箱の一覧の左が空のとき
	unopened = "Unopened", -- 宝箱の一覧のタブ（まだ開けていない宝箱。題の Chests と分ける）
	tapForDetails = "Tap an item for details", -- 倉庫の右の詳細が空のとき
	open = "Open",
	openAll = "Open All",
	claim = "Claim",
	equip = "Equip",
	unequip = "Unequip",
	next = "Next",
	again = "Again",
	sell = "Sell",
	bulkSell = "Bulk Sell",
	-- ギルド・雇用
	guild = "Guild",
	hire = "Hire",
	hireAgain = "Hire Again", -- 採用の後：続けて次の冒険者を雇う
	expand = "Expand",
	home = "Home",
	-- 冒険者
	adventurers = "Heroes", -- 冒険者の一覧（2026-12-14 に Adventurers から。Roblox でよく見る語：D-433）
	train = "Train",
	jobChange = "Job",
	changeJob = "Change job", -- 職の上限レベルで転生できないときの札（D-450）
	mastered = "Mastered", -- 職の上限レベルに届いた職の印（習得：D-449・D-450）
	jobMaxLv = "Max Lv %d", -- 転職の面の行：その職の上限レベル（D-450・D-452）
	dismiss = "Dismiss",
	keepLook = "Keep Look",
	ok = "OK",
	lock = "Lock",
	locked = "Locked",
	cancel = "Cancel",
	-- 倉庫・ショップ・その他
	warehouse = "Inventory", -- 倉庫（2026-12-14 に Warehouse から。Roblox でよく見る語：D-433）
	buy = "Buy",
	odds = "Odds",
	quests = "Quests",
	settings = "Settings",
	feedback = "Feedback", -- 右上：Roblox の Feedback の窓（D-511）
	friends = "Friends",
	-- フレンドの宝箱（D-430）
	friendTomorrow = "Again tomorrow",
	friendNotReady = "Chest when the bar fills",
	friendDailyDone = "No more friend chests today",
	friendGone = "Your friend left",
	friendInviteOff = "Invites aren't available here",
	invite = "Invite",
	allow = "Allow",
	sort = "Sort",
	all = "All",
	full = "Full",
	weapons = "Weapons",
	armor = "Armor",
	accessories = "Accessories",
	items = "Items",
	inbox = "Inbox",
	autoSell = "Auto Sell",
	-- 旅の商人（D-274）
	merchant = "Merchant",
	raidBoss = "Raid Boss", -- レイドボス（D-275。照準の札）
	raidRank = "Rank %d", -- レイドの段位（D-412。面とウィンドウの札）
	rareDungeon = "Rare Dungeon", -- レアダンジョンの水晶の祠（D-304。照準の札）
	leave = "Leave", -- 商人のところから帰る（D-457 で商人の画面からは外した）
	endTrade = "End Trade", -- 商人との取引を終える＝商人が帰る（D-457。確認の窓の題とボタン）
	merchantWillLeave = "The merchant will leave.", -- 取引を終える確認の窓の1行（D-457）
	keepShopping = "Keep Shopping", -- 取引を続ける（D-457）
	leavesIn = "Leaves in", -- 商人が去るまで（頭上の時計）
	arrivesIn = "Arrives in", -- パーティが商人に着くまで
	oneWay = "One way", -- 商人までの片道
	openShop = "Open Shop", -- パーティが商人に着いた。押すと店が開く（D-503）
	openForge = "Open Forge", -- パーティが鍛冶屋に着いた。押すと鍛冶屋の面が開く（D-503）
	atShop = "At the shop", -- パーティの面の時計の行：商人のところにいる
	backIn = "Back in", -- パーティが帰るまで（水晶の祠の頭上の時計：D-304）
	-- 日替わりの特性の効果（D-307：ダンジョンの面の絵の右下。%s は値）
	dailyTrait = {
		chestMult = "Chests ×%s",
		expMult = "EXP ×%s",
		atkPctPhysical = "Physical ATK +%s%%",
		atkPctMagic = "Magic ATK +%s%%",
		travelMult = "Travel −%s%%",
	},
	boss = "Boss", -- レイドの面のボスの HP の行（D-309）
	joined = "Joined", -- レイドの面の出発したパーティの行（D-309）
	clear = "Clear!", -- ダンジョンを踏破して出るとき（D-307）
	fail = "Fail...", -- 途中で撤退して出るとき（D-307）
	unlock = "Unlock", -- ゴールドでダンジョンを先に解放する（D-279）
	unlocked = "Unlocked", -- 解放できたときのハンコ（D-279・D-269）
}

-- 押せない理由・アラート（1行・12語まで：D-264 ②③）
Words.reason = {
	partyOut = "Can't add to a party on an adventure", -- D-265 ②
	noBetterGear = "No better gear in Inventory", -- D-266 ④
	allOut = "All parties are out", -- D-269 ④
	onceEach = "Each party can go only once", -- 待機中のパーティがみな出発済みのレアダンジョン・レイド（D-152）
	noneCanEquip = "No one can equip this now", -- D-265 ⑤（付けられる人がいない・全員が冒険中）
	partyOnTheWay = "Your party is still on the way", -- D-274（商人に着くまで買えない）
	equipOut = "Can't equip during an adventure", -- 冒険中の人には付けられない（宝箱の結果の Equip：D-264）
	editOut = "Can't edit a party on an adventure", -- 冒険中は編成できない（パーティの面の Edit Party：D-265 ②）
	prevLocked = "Unlock the previous dungeon first", -- D-279（前のダンジョンが未解放）
	inRebirth = "Finish the rebirth first", -- 転生の途中の人がいるパーティは出発できない（D-323・D-264 ②）
	continueRebirth = "Continue your rebirth", -- 続きが残っていたら知らせて転生の画面へ（D-323）
	feedbackOff = "Feedback isn't available right now", -- Roblox の Feedback の窓を出せない
	alreadyBest = "This is already your best party", -- おまかせ編成で変わるものがない（D-463 ②）
}

-- 画面のタイトル（1〜3語：D-264 ②）
Words.title = {
	editParty = "Edit Party",
}

-- 初回の誘導の指に添える1行（D-264 ④）
Words.hint = {
	dragReserve = "Drag a reserve onto a member",
}

-- 装備の枠・倉庫のタブの語（D-245）と、語が入るタブの幅
-- 倉庫の詳細：装備できる職業（全部なら1つの札、少ない側だけを並べる）とアイテムの説明の見出し
Words.gearJobs = { all = "All jobs", notFor = "Not for", more = "+%d more" }
Words.itemInfo = { useAt = "Use at", getAt = "Get for free" }
-- 無料の入手先（倉庫の詳細・手鏡がないとき。shop/FreeSources の kind：D-513）
Words.source = {
	daily = "Daily Quests %d/%d",
	weekly = "Weekly Quests %d/%d",
	playtime = "Play %d min in a day",
	firstClear = "Clear new dungeons",
}
Words.watchAd = "Watch ad for 1 Locket" -- 広告を見てもらえる物を書く（Roblox の決まり：D-512）
Words.slot = { weapon = "Weapons", armor = "Armor", sub = "Accessories", items = "Items" }
Words.slotWidth = { weapon = 160, armor = 140, sub = 190, items = 130 }

-- ログイン時のまとめ（S-01、D-281）：題の札と、組の見出し
Words.title.welcomeBack = "Welcome Back!" -- ログインのまとめの帯（獲得の演出の「Rewards!」とそろえる）
Words.bonus = "Bonus" -- クエストの全部済んだときのボーナスの札
Words.questLockedHint = "Unlocks at max Lv" -- クエストの鍵の行（転生：D-250 ⑦）の下の1行
Words.gold = "Gold"

-- 拡張（S-22 Upgrades）の押せない理由（D-264 ②。%s＝ダンジョン名。ギルドLvは D-325 で廃止）
Words.reason.expandNeedClear = "Clear %s first"
Words.reason.expandNeedClears = "Clear dungeons %d more times" -- 踏破の回数の累計（D-414）
Words.reason.expandNeedRebirths = "Rebirth %d more times" -- 転生の回数の累計（D-414）
Words.reason.fullyExpanded = "Fully upgraded"

-- ギルド（D-326）：分かれ道（S-20）と Hire・Training・Upgrades のページ
Words.upgrades = "Upgrades"
Words.upgrade = "Upgrade"
Words.training = "Training"
Words.guildDesc = { -- 分かれ道の札の説明（1行・12語まで）
	hire = "Find new heroes", -- D-434 ④：adventurer → hero
	training = "Level up with gold",
	upgrades = "Grow your guild",
}
Words.guildHelp = { -- ギルドの機能の説明の窓（D-499）
	title = "About the Guild",
	hire = "Hire more heroes than your parties need. Spares wait in the guild, ready to swap in.",
	training = "Spend gold to give any hero XP, without going on an adventure.",
	upgrades = "Spend gold to raise your limits: parties, heroes, storage and more.",
}
Words.guildTip = { -- 受付嬢の台詞の TIPS（1行・12語まで。%s＝名前など）
	slot = "Your new party needs members. Hire someone!",
	heroLimit = "We're at our hero limit. Upgrades can make room.",
	spare = "Hire up to %d heroes! Spares can wait here in the guild.", -- 控えがいない間（D-499）
	ready = "An upgrade is ready. Check Upgrades!",
	visitor = "%s joins more often this week.",
	training = "Gold can level up anyone, up to Max Lv %d.",
	upgrades = "First clears of dungeons unlock new upgrades.",
}
Words.ready = "%d ready" -- Upgrades の札：買える拡張の数
Words.maxLv = "Max Lv" -- 練習場で上げられる上限
Words.xpEach = "XP each" -- 練習場の1回の経験値
Words.xpOf = "%s / %s XP" -- 選んだ人の XP の棒の下：今の XP／次の Lv に必要な XP
Words.xpEachGain = "+%s each" -- 1回のトレーニングで得る XP
Words.xpGain = "+%s XP" -- Train を押したときに浮かぶ
Words.away = "Away" -- 冒険中
Words.max = "Max"
Words.holdToRepeat = "Hold to repeat"
Words.trainingGrounds = "Training Grounds"
Words.thisWeek = "This Week's Visitor"
Words.chanceEach = "%s%% each" -- 訪問者の候補1人ごとの出やすさ（D-326 ⑥）
Words.usually = "(usually %s%%)"
Words.daysLeft = "%d days left"
Words.oneDayLeft = "1 day left"
-- ギルドの札の状態（意味の決まらない数字に語：D-264 ②）
Words.visitorDaysLeft = "Visitor %d days left" -- 今週の訪問者があと何日いるか
Words.visitorOneDay = "Visitor 1 day left"
Words.trainUpTo = "Up to Lv %d" -- 練習場で上げられる上限
Words.rebirthCount = "Rebirth %d" -- 転生した回数（編成の札）
Words.inYourGuild = "Already in your guild"
Words.pickOneOf = "Pick 1 of"
Words.freeRerolls = "Free rerolls"
Words.limited = "Limited" -- 旅の商人の数量限定の品（D-325）
Words.reason.heroLimit = "Hero limit reached. Upgrade it in Guild first"
Words.reason.trainAway = "On an adventure. Train after return"
-- 伝説の鍛冶屋（D-484・D-485）
Words.smith = {
	title = "Legendary Smith",
	forge = "Forge", -- 1回打つ
	forging = "Forging", -- パーティが鍛冶屋のところにいる（地図の札・パーティの面）
	forgesLeft = "Forges left", -- この来訪で打てる残り（金床の印を並べる）
	equipped = "Equipped", -- 身につけている装備のタブ
	great = "Great!", -- +2
	success = "Success!", -- +1
	fail = "Fail", -- ±0
	bigFail = "Big Fail", -- −1
	endForging = "End Forging", -- 鍛冶を終える確認の窓の題とボタン
	willLeave = "The smith will leave.",
	keepForging = "Keep Forging",
}
Words.reason.smithLeaving = "The smith is packing up"
Words.reason.nothingToForge = "No gear to forge"
Words.reason.gradeMax = "Already at max grade"
Words.reason.noForgeStones = "No Forge Stones. Fight Raid Bosses!"
Words.reason.trainMax = "Max Lv %d. Upgrade Training Grounds"
Words.reason.trainCap = "Max Lv %d. Rebirth to go higher"

-- 雇用の画面（D-283）
Words.back = "Back" -- 採用の後にギルド（受付の広間）へ戻る
-- 能力の説明の窓（S-?：雇用の面接・トレーニング・転生の能力の面の ? から開く）。中身は 06章 §3〜§6 の式の言い換え。
-- 数字（会心の上限・倍率）は Constants から入れる
Words.statHelp = {
	title = "Stats",
	str = "ATK for physical fighters, added to the weapon's ATK.",
	mag = "ATK for magic users. Healers also heal more.",
	agi = "Acts sooner. Faster than the dungeon: may act twice, up to %d%%. Travels faster.", -- D-425
	dex = "Critical hit chance, up to %d%% (×%s damage). Helps avoid traps.",
	hp = "Max HP. At 0, the hero is out of the fight.", -- D-434 ④
}
Words.growth = "Growth" -- 求人票の職業を押すと出る伸びやすさの見出し（D-046・D-269 ④）
Words.rebirthHelp = { -- 転生のやり方の窓（D-497。Upgrades の転生の条件から開く）
	title = "How to Rebirth",
	level = "Raise any hero to max level with adventures or training.",
	tap = "Open that hero's page and tap Rebirth.",
	result = "Back to Lv 1, then grows even stronger. Their face changes.",
	ready = "Ready to Rebirth!",
	view = "View Hero",
}
-- 求人票の役割（D-495）。鍵は職業系統（Jobs の line）。lineRole＝票の1行、lineShort＝今のパーティの札
Words.lineRole = {
	warrior = "Tough, takes hits",
	scout = "Fast, avoids traps",
	mage = "Strong magic attacks",
	support = "Heals allies",
}
Words.lineShort = {
	warrior = "Tough",
	scout = "Fast",
	mage = "Magic",
	support = "Heals",
}
Words.yourParty = "Your party" -- 求人票の左下：雇った人が入るパーティの役割のそろい具合（D-495）
Words.partyNeeds = "Party needs this" -- 今のパーティにいない役割の求人票の札（D-495）
Words.total = "Total" -- 面接の最後の合計（HP を含む5項目：D-404）
Words.greatTier = "Great" -- Total が hireTotalGreat 以上（Words.great は大型ダンジョンの語の表なので別の名前）
Words.amazing = "Amazing" -- Total が hireTotalAmazing 以上
-- 転生（D-322・D-370）
Words.statsHalved = "Stats are halved." -- 確認：能力の面の1行（加算分は出さない：D-370 ⑤）
Words.faceNow = "Now" -- 確認：今の顔の見出し
Words.faceAfter = "After rebirth" -- 確認：転生後の顔の見出し
Words.newFaceStamp = "New Face!" -- 確認：新しい顔の札（D-370 ②）
Words.sameFace = "Same Face" -- 確認：顔を残すときの札（D-370 ③）
Words.locketCount = "Keepsake Locket ×%d" -- 確認：持っているロケットの数
Words.faceWillChange = "Your face will change" -- ロケットがあるのに顔を残さないときの確認（D-370 ④）
Words.giftPlus = "+1 Gift" -- 確認：ギフトが増える回の札（D-370 ⑥）
Words.rebirthBonus = "Rebirth Bonus!" -- 能力の段の始めの札（D-370 ⑦）
Words.keepFace = "Keep Face" -- 確認：顔を残す（見た目維持ポーション）
Words.newFace = "New Face" -- 顔の段：顔の引き直し（見た目変更ポーション）
Words.done = "Done" -- 転生の完了
Words.reborn = "REBORN" -- 完了のハンコ
Words.giftNew = "New Gift" -- 顔の段：増えたギフトの札
Words.reason.pickPosting = "Pick a posting first" -- 求人票を選ぶ前の Hire
Words.reason.notEnoughGold = "Not enough gold" -- お金が足りない（求人票の Reroll：D-310。拡張・ダンジョンの解放でも使う）
Words.reroll = "Reroll" -- 引き直し（D-220。求人票の引き直し：D-310）
Words.leftCount = "%d left" -- 開封の Next の残りの数（点を並べない）

-- 記号の補い（D-288。13歳のプレイテストで ▲・的・レアリティの形が分からなかった）
Words.hitMost = "Hit most" -- 編成の面：一番狙われる隊列の的に添える語（D-502）
Words.hitLeast = "Hit least" -- 一番狙われない隊列の的に添える語（D-502）
Words.hint.highHpLeft = "Put heroes with high HP on the left" -- 的を押したときの1行（D-502）

-- 戦力（D-500）と自動装備（D-501）
Words.power = "Power" -- 冒険者・装備の強さの目安
Words.partyPower = "Party Power" -- 4人の戦力の合計
Words.auto = "Auto" -- 編成のカードの、その人だけの自動装備（短い語）

-- 倉庫の Bulk Sell と自動売却（S-51）の線（D-504）。バーの上の1行。0 のときは Off
Words.sellPower = "Sell gear with Power %s or less" -- 倉庫：今の枠の線
Words.sellPercent = "Sell gear below %s%% of worn Power" -- 自動売却：枠ごとの線は下の札
Words.sellOff = "Off"
Words.enchant = "Enchant" -- 品名の下のエンチャントの効果の行「Enchant: STR +2%」（D-315）
Words.reason.keepLocked = "Locked items stay" -- 保護中は売らない
Words.reason.pickToSell = "Pick an item to sell" -- 倉庫で何も選ばずに Sell

-- 獲得の画面（D-286・D-287）
Words.title.rewards = "Rewards" -- クエストの報酬を受け取ったときの題

-- 手鏡・ロケットの入手の導線（D-328・D-331）
Words.soldOut = "Sold out" -- 商人のチケットの在庫がなくなった（D-328）
Words.inStock = "%d in stock" -- 商人のチケットの残りの在庫（D-328）
-- プレイ時間の画面（D-154・D-356）。ホームの札は時計と残りだけ「11m」、届いたら「Claim」
Words.playtime = {
	title = "Playtime",
	ready = "Ready",
	next = "Next %s", -- 次の段「Next 45m」
	nextIn = "In",
	dailyMax = "Up to %s a day", -- 1日の上限「Up to 2h a day」
	allDone = "All claimed today",
	resets = "Resets in",
	lost = "Unclaimed rewards end at day reset", -- 日の区切りで消える（D-356）
}
-- Post の画面（受け取り箱：D-164・D-356）。ホームの右上のボタンも同じ語
Words.post = {
	title = "Post",
	claimAll = "Claim All",
	rosterFull = "Roster full",
	rosterFullReason = "Roster full. Make room in Guild", -- 受け取れる物がユニークだけで枠がいっぱい（D-264 ②）
}
-- レイドの終わり（D-356：screens/event/RaidReward・hub/RaidWatch）
Words.raidEnd = {
	title = "Raid Boss",
	defeated = "Clear!", -- 討伐のハンコ（ダンジョンの踏破と同じ絵：Images.stamps.clear）
	claim = "Claim",
	escaped = "Raid Boss escaped", -- 倒せなかったときの一時的な札
	failed = "Fail", -- 倒せなかったときのハンコ（Images.stamps.fail）
}
-- 獲得の演出（D-356：ui/RewardBurst）
Words.rewardBurst = { title = "Rewards!", collect = "Tap to collect" }
Words.reason.keepPlaying = "Keep playing to reach %s" -- 届いた段がないときの Claim（D-264 ②）
Words.firstClear = "First clear" -- 未踏破のダンジョンの初回踏破の報酬（D-331 ③）
Words.weekly = "Weekly" -- 転生でロケットがないとき：ウィークリーの進み（D-331 ②）
Words.rareMirror = "May drop" -- レアダンジョンの札：手鏡が出ることがある（D-331 ④）
Words.reason.noLocket = "No Locket. Clear all weekly quests or buy one" -- 顔を残すを押せない（D-331 ②）
Words.reason.noMirror = "No Mirror. Finish your quests to get more" -- 手鏡が0で、買えない人（有料の抽選の制限：D-513）
Words.reason.adClosed = "Watch the whole ad to get the Locket" -- 広告を途中で閉じた
Words.reason.adFailed = "No ad right now. Try again later" -- 広告を出せなかった
Words.reason.robuxSoon = "Robux shop opens soon" -- Robux の購入はまだ（M9）
Words.reason.passOwned = "You already own this" -- 持っているゲームパス（D-458）
-- ショップ（D-458）
Words.shop = {
	title = "Shop",
	starter = "Starter", -- 初回限定の札
	owned = "Owned", -- 持っているゲームパス
	vip = "VIP",
	speed2x = "Speed x2", -- 馬車の速度2倍のゲームパス
	speed2xShort = "x2", -- カードの短い名前
	daily = "Every Day", -- VIP の毎日の受け取り
	speedLine = "Carts travel to dungeons 2x faster", -- 絵を触ったときの1行（12語まで：D-264）
	vipLine = "Speed x2 and daily gifts, forever",
	oddsMirror = "Face Type", -- 確率の表の見出し（手鏡）
	oddsHire = "Hiring", -- 確率の表の見出し（チケット：面接の引き直し）
	oddsRebirth = "Rebirth Bonus (of max)", -- 確率の表の見出し（チケット：転生の引き直し。1項目が上限の何%以上か × 何回目の転生）
	open = "Shop", -- メイン画面の入口のボタン
}

-- お気に入り・コミュニティを勧める（D-462）
Words.engage = {
	favoriteLine = "Add us to Favorites to come back in one tap!", -- 受付嬢の1行（初日の慣れてきたころ）
	favorite = "Favorite", -- お気に入りのボタン
	favorites = "Favorites", -- 設定の行（ボタンは add）
	add = "Add", -- 設定の行のお気に入りのボタン
	later = "Later",
	communityLine = "Like the game and join our community!", -- 転生の比べる画面の入口の上の1行
	join = "Join", -- コミュニティに参加するボタン（費用の札にお礼のチケット）
	member = "Member", -- お礼を受け取ったあと（設定の行。参加済み）
	community = "Community", -- 設定の行
}
Words.reason.notJoined = "Join the community to get the gift" -- 参加の窓を閉じた・参加を確かめられない
Words.reason.joinPending = "Waiting for the community to accept you" -- 参加が承認待ち

-- ログインボーナスの画面（D-335）
Words.login = {
	title = "Login Bonus",
	button = "Login", -- ホームの右上のボタン（受け取っていない日だけ：D-356）
	dayOf = "Day %d of 7",
	day = "Day %d",
	today = "Today",
	tomorrow = "Tomorrow",
	todayDay = "Today · Day %d",
	day7Reward = "Day 7 Reward",
	daysLeft = "%d days left",
	oneDayLeft = "1 day left",
	joinsOnDay7 = "Joins on Day 7",
	joinsToday = "Joins today",
	joinsTomorrow = "%s joins!",
	nextIn = "Next in",
	unique = "Unique",
	newAlly = "New Ally",
	finalDay = "Final day",
	endsToday = "The bonus ends today",
	claimed = "CLAIMED",
	joined = "JOINED",
	gold = "Gold",
}
Words.reason.rosterFullInbox = "Roster full. %s waits in your Inbox" -- 7日目に所属枠がいっぱい（D-176・D-335）

-- ダンジョンの中の探索の面（D-336）：テキストのログ
Words.explore = {
	appears = "%s appears!",
	hits = "%s hits %s for %d",
	crit = "Critical! %s hits %s for %d",
	again = "%s strikes again for %d",
	heals = "%s heals %s for %d",
	monsterHits = "%s hits %s for %d",
	defeated = "%s is defeated!",
	down = "%s is down!",
	chest = "Found a treasure chest!",
	chests = "Found %d treasure chests!", -- 宝箱のイベントで2個以上落ちたとき（宝箱1つ＝装備1つ。格ごとの数）
	chestBonus = "%s! Chests +%d", -- 宝箱を増やす効果で増えた（D-471）。%s は効果の名前（ギフト名・Daily Bonus・Rare Dungeon）
	bonusChests = "Bonus +%d", -- 増えた箱が右上の数に入るときに浮かぶ文字（D-471）
	dailyBonus = "Daily Bonus", -- 日替わりの特性で増えた（D-471 の行の効果の名前）
	item = "Found an item!",
	trap = "Trap! %s takes %d",
	trapAll = "A trap went off!",
	fountain = "Healing spring! %s +%d",
	fountainNone = "Found a healing spring",
	nothing = "Nothing here",
	floor = "Floor %d",
	critical = "Critical!",
}

Words.levelUp = "Level Up!" -- 帰還のレベルアップの札の題（D-337）

-- 宝箱の開封の結果の画面（D-339）
Words.chestResult = {
	allChests = "All Chests",
	kindChests = "%s Chests", -- 特別な宝箱（Quest Chests など）
	rareChests = "%s (Rare)", -- レアダンジョンの宝箱
	opened = "×%d opened",
	gold = "+%s Gold",
	found = "Found %s",
	materials = "Materials %s",
	autoSoldGold = "Auto-sold %s",
	soldNow = "Sold %s",
	sold = "%d items sold",
	oneSold = "%d item sold",
	soldFor = "Auto-sold for %s Gold",
	soldNote = "Auto-sold",
	soldStamp = "SOLD",
	toWarehouse = "+%d to Inventory",
	warehouseUse = "Inventory %d / %d",
	warehouseFull = "Inventory full. Opening stopped",
	items = "+%d Items",
}

-- 開封の画面（D-351：獲得物の一覧・右の詳細・Done）
Words.chestOpen = {
	opening = "Opening %d / %d",
	gold = "Gold",
	partyGold = "From the party %s",
	autoSold = "Auto-sold",
	autoSoldCount = "Auto-sold ×%d",
	autoSoldNote = "Auto Sell. Keep sends it to the Inventory",
	sellsFor = "Turns into %s Gold at Done",
	keep = "Keep",
	tapHint = "Tap an item for details",
	equippedBy = "Equipped by %s",
	stronger = "Stronger for %s",
	warehouse = "Inventory", -- 倉庫（2026-12-14 に Warehouse から。Roblox でよく見る語：D-433）
	warehouseFull = "Inventory full. Some chests are still closed",
	noRoom = "No room in Inventory",
	noGold = "Not enough Gold",
	rareChests = "Rare Chests!", -- 演出つきの宝箱が2つ以上：レア演出の前の知らせ（数の横）
	rareOf = "Rare Chest %d of %d", -- レア演出の何個目か（★の列の横）
}

-- 送り出しの目安（D-352）。段の語（目盛りの数と色と一緒に出す）
Words.forecast = {
	safe = "Safe", -- 必ず踏破できる
	fair = "Fair", -- 適正
	hard = "Hard", -- 踏破までは無理
	hopeless = "Hopeless", -- 最初の敵にも勝てない
}

-- 大型ダンジョン（D-441〜D-444）：キャンプの画面・地図の札・帰還
Words.great = {
	greatDungeon = "Great Dungeon", -- 地図の門の札・ダンジョンの面の題の上
	camp = "Camp", -- キャンプの画面の題
	layer = "Layer %d / %d", -- 今の層
	layers = "%d Layers", -- ダンジョンの面：層の数
	goDeeper = "Go Deeper", -- 次の層へ（金）
	goBack = "Return", -- 撤退（茶）
	bag = "Bag", -- 背負い袋
	nextLayer = "Next layer", -- 次の層の見込みの行
	finalLayer = "Final layer", -- 次が最後の層
	chestsUpTo = "Chests up to %s", -- 次の層の宝箱の一番上の格
	autoReturnIn = "Auto return in", -- 自動で撤退するまで（D-443）
	wipeWarning = "If all fall, the bag is lost", -- 全滅で袋を失う（D-442）
	lost = "LOST", -- 全滅して袋を失ったハンコ
	relic = "Relic", -- レリック（D-444）
	firstClearRelic = "First clear: %s", -- ダンジョンの面：初回走破で手に入るレリック
	relicObtained = "Relic Obtained!", -- レリックの演出の題
	occupied = "Another party is inside", -- 1つの大型に1パーティまで（D-441 ⑦）
	camping = "At camp", -- パーティの状態
}

-- 上位ジョブの特殊能力（D-449・D-452）。数字はマスターデータの ability から入れる（06章）。
-- 転職の面の行と、冒険者の詳細の札（押すと説明の1行）に出す
Words.jobChangeDone = "Job Change!" -- ジョブチェンジの結果の1枚の題（D-453）
Words.abilityNew = "New Ability" -- 結果の1枚：上位ジョブで新しく使える特殊能力の帯（D-453）
Words.jobAbility = {
	cover = { name = "Cover", desc = "Takes a lethal hit for an ally (×%s)" },
	assassinate = { name = "Assassinate", desc = "%s chance to defeat a non-boss foe" },
	openingStrike = { name = "Opening Strike", desc = "First hit ×%s (boss ×%s)" },
	revive = { name = "Revive", desc = "Raises a fallen ally at %s HP" },
}

return Words
