# 03 プレイヤー状態（セーブデータ）

プレイヤー1人分の状態。これがそのままセーブデータになる（M7でDataStoreに保存）。JSONにできる値だけを持つ（関数・インスタンス禁止）。

```lua
export type StatBlock = { str: number, mag: number, agi: number, dex: number, hp: number }

export type Adventurer = {
	uid: string,              -- "adv_<連番>" 一意。再利用しない
	uniqueId: string?,        -- ユニークキャラならマスターID（D-055）
	name: string,
	appearanceId: string,     -- 例 "chr_m_bea_phy_01"（D-042）
	gender: "m" | "f",        -- 引き直しでも固定（D-051）
	jobId: string,            -- 例 "job_warrior"
	level: number,
	levelCap: number,
	exp: number,
	rebirthCount: number,
	baseStats: StatBlock,     -- 素の値（装備・ギフト補正を含まない）
	giftIds: { string },      -- 最大4（D-024）
	equipment: { weapon: string?, armor: string?, sub: string? }, -- 武器・防具・補助（盾/アクセサリー）。装備個体の uid
	locked: boolean,          -- 保護（お気に入り）
	hiredAt: number,
}

export type EquipmentItem = {
	uid: string,              -- "eq_<連番>"
	baseId: string,           -- 基本アイテムID
	rarity: number,           -- 1=コモン … 6=ミシック（増やせる：D-085）
	grade: number,            -- 0〜6（宝箱・商人の品は 0〜3。鍛冶で +6 まで：D-485）
	forged: number?,          -- 鍛冶で変わったグレードの合計（D-487。自動売却の線の平均で除く）。0 なら nil。省略可（版は上げない）
	signatureId: string?, -- 特産品（D-411）。Signatures の ID。名前は特産品の名前、固有の効果を1つ持つ。省略可（版は上げない）
	modifierIds: { string }?, -- エンチャント（D-313）。数はレアリティで決まる（D-410。同じ系統は重ねない。v24 で modifierId から並びに）。値は Modifiers の段ごとの値（品には持たない。v16 で modifierValue をなくした）
	equippedBy: string?,      -- 冒険者 uid
	locked: boolean,
	look: number?,            -- 見た目の種類 1〜3（D-426）。旅の商人で買った品だけが持つ（棚の番号と並び順で決まる）。ほかの品は持たず、uid の数字 N から N mod 3 + 1 で決まる。省略可（版は上げない）
	fromMerchant: boolean?,   -- 旅の商人で買った装備。一括売却・自動売却で売らない（D-152, D-175）。M7b-4 の段階で追加（version はその段階で上げる）
}

-- 宝箱（D-084, D-166）：倉庫とは別の「宝箱置き場」。1個ずつの記録は持たず、宝箱の山×ランクの数だけ。上限なし
-- 宝箱の山の鍵（pileKey）：普通のダンジョンの宝箱は dungeonId、特別な宝箱は "special:<種類>"（例 "special:raid"。D-166）
--   レアダンジョンの宝箱は "special:rare:<相当するダンジョンの id>"（1段上のダンジョン。最深部の踏破後は天空の玉座のまま。中身はそのダンジョンの表：D-171, D-185）
-- ランクはサーバーだけが知る。クライアント・画面に渡すのは宝箱の山ごとの合計だけ（D-087）
-- 例：chests = { dng_ruins = { 12, 4, 1, 0, 0 }, ["special:raid"] = { 0, 0, 2 } }
--     … 罠の遺跡の宝箱がコモン12・アンコモン4・レア1、レイドのレアな宝箱がレア2
export type ChestCounts = { [string]: { number } }  -- pileKey → ランク1からの数（配列。出た最上位ランクまでの長さ。D-085）

export type Party = {
	index: number,                    -- 1〜（解放済みパーティ枠）
	slots: { string },                -- 隊列1〜4の冒険者 uid（D-035）。空き枠は ""（JSON/DataStore で穴あき配列にしないため）
	autoRepeat: { dungeonId: string }?, -- 自動再派遣の設定
	haul: { runs: number, gold: number, chests: { [string]: { [number]: number } }, dungeonId: string }?, -- 帰還の獲得（D-287・D-302）。オンライン中の帰還で積む（自動再派遣のパーティの帰還は積まず、宝箱はその場で山へ：D-433）。gold は入れ済みのゴールドの記録、items は直接入れた手鏡・ロケット（初回踏破・レアドロップ：D-329）の記録、chests は山ごと・ランクごとの宝箱そのもの（山には入れていない）。ClaimHaul で山へ移して消す。開けないまま次の冒険へ出たら宝箱は受け取り箱へ（source = "expedition"）。クライアントへは山ごとの数だけ送る（D-087）。version 15
	lastDungeonId: string?,           -- 最後の行き先（普通の派遣で出発したときに書く。マップイベントへの派遣は書かない）。「同じ所へ再出発」の行き先（D-228）。version 12
}

export type Expedition = {
	uid: string,
	partyIndex: number,
	dungeonId: string,
	seed: number,
	departAt: number,
	returnAt: number,
	log: ExpeditionLog,               -- 07章。出発時に確定し変更しない
	collected: boolean,
	offline: boolean?,                -- 留守番の探索（D-161）。クエストに数えない・冒険者の経験値を得ない（D-280）。M7b-3（version 7）で追加
	dailyTraitId: string?,            -- 出発時に当たっていた日替わりの特性（D-156）。留守番も出発した日の特性。M7b-3（version 7）で追加
	eventSlot: number?,               -- マップイベントへの派遣なら、そのイベントの時間帯の番号（D-152、06章 §12）
	tutorial: number?,                -- チュートリアルの洞窟への冒険なら、その回の番号（D-373 ⑤）。何にも数えない（Expedition.isTutorial）
	raidDamage: number?,              -- レイドへの派遣なら、出発時に計算したダメージ（ボスとの戦闘を流し終わった時刻＝arriveAt + log.replaySeconds に入れる。D-152, D-423）
	merchant: boolean?,               -- 旅の商人への派遣（D-274）。placeId（行き先の場所）・arriveAt（着く時刻）・leaveAt（帰り始めた時刻。まだなら nil）・
	                                  --   dungeonIds（派遣したときの品の候補のダンジョン）・bought（買った品の番号 → 装備は true、数量限定の品は買った回数：D-328）を持つ。log は floors なし、
	                                  --   replaySeconds＝とどまる長さ（Leave までは merchantStayMaxSeconds、Leave で縮める）
	smith: boolean?,                  -- 伝説の鍛冶屋への派遣（D-484）。placeId・arriveAt・leaveAt は商人と同じ。forges（この来訪で行った回数）を持つ
	arriveAt: number?,                -- レイドへの派遣なら、ボスに着く時刻（出発 + raidTravelSeconds。06章 §12）
	raidArrived: boolean?,            -- レイドのダメージを入れ終わった
	chestPile: string?,               -- レアダンジョンへの派遣なら、宝箱の山の鍵 special:rare:<相当するダンジョン>（D-171, D-185）
}

-- 受け取り箱（D-164・D-356）：受け取りそびれた物だけが入る。留守中・受け取らずに閉じたレイドの宝箱、紹介の報酬、開けずに次の冒険へ出たパーティの宝箱（expedition）、
--   所属枠がいっぱいで入れなかったログインのユニーク。プレイ時間・ログインボーナス・クエストはそれぞれの画面でその場で受け取る（D-356）。フレンドボタンの報酬は入れない（D-157）
-- 受け取れない報酬（所属枠・倉庫がいっぱいなど）は受け取り箱に残す。期限はない（D-176）
export type InboxEntry = {           -- version 8（M7b-4）
	uid: string,                      -- "inb_<連番>"（nextUid から）
	source: "quest" | "playtime" | "login" | "raid" | "referral" | "expedition",  -- referral は紹介の届け物（D-180）、expedition は開けずに出発したパーティの宝箱（D-302）。quest・playtime は D-356 の前のセーブにだけ残る
	at: number,                       -- 届いた時刻（ctx.now。クエストは達成した行動の時刻）
	rewards: {
		gold: number?,                 -- 額。マスターデータの goldMult から届いたときの踏破で決める（D-190、06章 §22）
		items: { [string]: number }?,  -- チケット・ポーション（売却用アイテムは報酬にしない）
		chests: { { pileKey: string, rank: number, count: number } }?,  -- ランクは届いたときに SpecialChests の表で決める（D-166）。山×ランクでまとめ、ランクの低い順
		uniqueId: string?,             -- ログインボーナス7日目のユニーク（D-155）
	},
}
-- まとめて受け取る（ClaimInbox）とき：ゴールド・アイテム・宝箱はいつでも受け取る（宝箱は宝箱の山へ）。
-- ユニークは所属枠に空きがあるときだけ加入し、なければその件に uniqueId だけを残す（D-176）。
-- 受け取り箱の宝箱のランクはクライアントに送らない（Protocol.view は山ごとの数に直す：D-087）

export type QuestEntry = {           -- D-153。version 8（M7b-4）
	questId: string,                  -- マスターデータ Quests の id
	target: number,                   -- 量（パーティ数から決めた値。06章 §15）
	progress: number,
	done: boolean,                    -- 達成済み（受け取れる。D-286）
	claimed: boolean?,                -- 受け取り済み（クエストの面の Claim。受け取らないまま期間が終わったら破棄：D-356）。version 14
}
-- 期間の帳（daily / weekly）は entries・bonusDone（全部達成）に加え、bonusClaimed（ボーナスを受け取った：D-286。version 14）を持つ

export type HireSession = {          -- 面接中の状態（再接続での引き直し逃れ防止）
	candidates: { Candidate },
	pickedIndex: number?,
	previousRoll: StatBlock?,
	currentRoll: StatBlock?,
	freeRerollsLeft: number,
}

export type RebirthSession = {       -- 転生中の状態（D-322：顔の段 → 能力の段）
	adventurerUid: string,
	stage: "appearance" | "stats" | nil, -- 顔の段→能力の段。nil は旧版の途中のセッション（能力の段として扱う）
	appearance: {                     -- 顔（D-322）。旧版の途中のセッションは持たない
		originalId: string,           -- 転生前の顔
		currentId: string,            -- 今の顔（始めるときに引く。顔を残したときとユニークは originalId。引き直すと置き換わり、前に引いた顔には戻せない）
		chosenId: string?,            -- 顔の段で決めた顔（RebirthChoose で冒険者に入れる）
		kept: boolean,                -- 見た目維持ポーションで顔を残した
	}?,
	giftRolled: boolean?,             -- ギフトを始めるときに引いた（D-322。旧版は RebirthChoose で引く）
	giftId: string?,                  -- 増えるギフト（D-024 の回だけ）。顔を引き直しても変わらない
	bonusMax: StatBlock,              -- 加算分の上限（表示用）
	inherited: StatBlock,             -- 固定の1/2（端数切り捨て、Q-009）
	previousBonus: StatBlock?,
	currentBonus: StatBlock,
	freeRerollsLeft: number,
	newAppearanceId: string?,         -- 旧版の途中のセッションだけ（始めるときに見た目を決めていた）。今は持たない（D-230）
}

export type PlayerState = {
	version: number,                  -- セーブ形式の版
	seed: number,                     -- プレイヤー固有の乱数の元
	rngCounter: number,               -- 乱数を使うたびに進める（08章）
	nextUid: number,
	gold: number,
	-- guild（ギルドLv・経験値）は D-325 で廃止（セーブ v19 で消す）
	expansions: {
		partySlots: number, candidateSlots: number, rosterSize: number, warehouseSize: number,
		trainingLevel: number, -- トレーニング場のレベル（D-077、初期1）
	},                         -- version 2 で trainingLevel・unlockRank を追加（Migration v1→v2）
	adventurers: { [string]: Adventurer },
	parties: { Party },
	equipment: { [string]: EquipmentItem },
	chests: ChestCounts,       -- version 3 で一覧から数に変更（Migration v2→v3）。version 4 で unlockRank → unlockTier（v3→v4）、version 5 で解錠技術を削除（v4→v5、D-091）。version 6 で鍵を宝箱の山に広げる（v5→v6、D-166）
	items: { [string]: number },      -- アイテムID → 所持数（チケット・ポーション・売却用）
	expeditions: { [string]: Expedition },
	unlockedDungeons: { [string]: boolean },
	clearedDungeons: { [string]: boolean },   -- 初回踏破の判定
	hireSession: HireSession?,
	rebirthSession: RebirthSession?,
	-- rebirthAppearance（D-230 の確定の後の見た目の選択）は D-322 で廃止。v16→v17 の移行で消す（新しい見た目のまま）
	-- appearanceSession（見た目変更ポーションの選択中）は D-324 で廃止。v17→v18 の移行で消し、使ったポーションを1個戻す
	settings: {
		autoSell: { ratio: number },  -- 自動売却の線の割合（D-504）：線 = ratio × 枠ごとの平均の戦力。0 は売らない
		                              -- 0〜Constants.autoSellMaxRatio。新規の初期値は Constants.autoSellDefaultRatio（0.8。D-167：最初からオン）
		                              -- 保護中・装備中・商人で買った品・特産品・レリックは売らない（D-152・D-411・D-444・D-468）
		listPrefs: { advSort, advDesc, whSort, whDesc, bulkSellRatio }?,
		                              -- 一覧の並べ方と倉庫の Bulk Sell の線の割合（D-117・D-468。保存がなければ初期値。05章 SetListPrefs）
		notifyPrompt: { firstReturn: boolean, loginDay2: boolean },
		                              -- 通知の許可の画面を出した記録（D-196 ③。設定と一緒にサーバーへ保存：D-117）。version 11
		                              -- firstReturn：初めての帰還で出した / loginDay2：ログインボーナス2日目で出した。MarkNotifyPrompt で付ける
		guideStep: number?,           -- 初回の誘導（D-244 ①）の済んだ段の数。SetGuideStep で増える（戻らない）。
		                              -- なければ Game.query.guideStep が、帰還したことのあるセーブは全部済んだ扱い・ほかは 0 とする（移行なし）
	},
	-- 開封の束（D-350・D-351）：今回開けた品。開封の画面の Keep（KeepAutoSold）で自動売却の品を戻すのに使う。CloseChestBatch か次の開封で消す
	chestBatch: { entries: { { uid: string, item: EquipmentItem, price: number, sold: boolean } } }?,
	stats: { [string]: number },      -- 集計用カウンタ（指標・実績）。クライアントには送らない
	                                  -- stats.rebirths：これまでに転生した回数の累計（RebirthChoose で +1。解雇で戻らない）。
	                                  --   紹介の進み具合はこれで数える（D-195）。version 11 で旧版の値を補う（下の移行）
	                                  -- stats.firstReturnAt：初めて探索が帰還した時刻（通知の許可の画面のきっかけ：D-196）
	lastAdvancedAt: number,
	itemLog: { ItemLogEntry },        -- 有料・無料の入手経路の記録（10章。直近N件）

	-- ここから M7b-3 以降の段階で追加（D-152〜D-168。段階ごとに version を上げる：下の「セーブの移行」）
	lastSavedAt: number,              -- 最後に保存した時刻（ふつうはログアウト時刻）。サーバーが保存のときに ctx.now を書く（11章）。version 7
	                                  -- 留守の始まりは max(lastSavedAt, lastAdvancedAt)（D-161, D-193、06章 §13）
	quests: {                         -- D-153。version 8
		daily: { dayIndex: number, entries: { QuestEntry }, bonusDone: boolean },
		weekly: { weekIndex: number, entries: { QuestEntry }, bonusDone: boolean },
	},                                -- 入れ替えるまでは dayIndex / weekIndex = -1、entries = 空
	login: {                          -- ログインボーナス（D-155・D-332）。version 8
		lastDayIndex: number,         -- 最後に受け取った日の番号（同じ日に二度受け取らない。受け取るまでは次の日に繰り越す：D-356）
		notifiedDayIndex: number?,    -- 受け取れることを知らせた（LoginBonus を出した）日の番号（D-356）
		day: number,                  -- 次に受け取るカレンダーの位置 1〜7（受け取ったら1つ進める。途切れても戻らない）
		cycle: number,                -- 1 = 受け取り中、2 = 7日目まで受け取り終えた（最初の7日だけ：D-332。後は進めない。D-332 の前のセーブで 2 以上も終わり）
	},
	playtime: {                       -- 今日のプレイ時間（D-154）。version 8
		dayIndex: number,             -- 日の区切りで 0 に戻す（ログアウトでは戻さない）
		seconds: number,              -- 今日のオンラインの合計秒（上限 playtimeDailyCapSeconds）
		reachedSteps: number,         -- 今日届いた段階の数（D-356）
		claimedSteps: number,         -- 今日受け取った段階の数（reachedSteps 以下。受け取らなかった段は日の区切りで破棄：D-356）
	},
	friend: {                         -- フレンドの宝箱（D-157, D-430）。version 9
		progress: number,             -- 同じサーバーにフレンドがいた秒（オンラインの advance で足す。friendRewardIntervalSeconds で止まる。受け取ったら 0）。version 25（前は nextAt）
		dayIndex: number, todayCount: number,  -- 1日の上限の数え方
	},
	referral: {                       -- 紹介（D-157, D-192）。version 9。他のプレイヤーの UserId を含む referredBy・rewardedInvitees・claimedDeliveries は Protocol.view で除く（D-192）
		referredBy: number?,          -- 招待した人の UserId（ReferredByPlayerId。新規のプレイヤー（初めての参加）のときだけサーバーが入れる：D-195）
		inviteeRewardDone: boolean,   -- 招待された側の報酬を渡したか（1回だけ。Friend.referralProgressReached（転生回数の累計：D-195）に届いてから：D-192）
		inviterDelivered: boolean,    -- 招待された側：招待した人へ届け物を書いたか（同じ招待で2回届けない。読み書きは Friend.inviterDelivered / markInviterDelivered。
		                              --   書くきっかけ：サーバーが Friend.referralProgressReached を見て判定する（D-192））
		rewardedInvitees: { [string]: boolean },  -- 招待した側：報酬を渡した相手の UserId（文字列キー）
		claimedDeliveries: { [string]: boolean }, -- 招待した側：受け取った届け物の id（例 "referral:<招待された人の UserId>"）。同じ id は二度受け取らない
		weekIndex: number, weekCount: number,     -- 招待した側の人数の上限（週）
	},                                -- 招待した側への報酬は「届け物」として別の保存場所に置き、次のログインで受け取り箱へ入れる（D-180。届け物そのものはこのセーブには書かない。詳細は M7b-5）
	tutorial: {                       -- チュートリアル（D-372〜D-376）。version 23。新規のプレイヤーだけ done = false で始まる
		chapter: number,              -- 済んだ章（0 着任〜9 締め、Tutorial.doneChapter で全部済み）。戻らない
		attempt: number,              -- 洞窟へ出発した回数（回ごとのボスの倍率：D-374）
		hired: boolean,               -- チュートリアル中に雇った（スキップで Aldo が加わるか：D-376 ③）
		cleared: boolean,             -- 洞窟を踏破した（締めの章へ進める）
		done: boolean,                -- 済んだ（スキップを含む）。洞窟へは出られない（D-375）
		skipped: boolean,
		hintsSeen: { [string]: boolean }?, -- 出し終えたあとの案内（D-379・D-383）。[案内の行ID] = true。ないときは1つも出していない（版は上げない）
	},
	analytics: { once: { [string]: boolean } }?,  -- 計測の1人1回の印（D-387。Analytics.collect が書く）。FirstDay の分かれ道・初めて自分で送り出した、など。
	                                  -- ないときは何も送っていない（版は上げない）。FirstDay は "FirstDay:start" の印のあるセーブだけ（古いセーブは途中から数えない）
	loot: { dry: number },            -- 宝箱の天井（D-409 ②）：今より強くなる品（開封の演出の門）が出なかった箱の数。version 24
	merchant: { eventSlot: number }?,  -- 最後にパーティを送った旅の商人の時間帯（D-274：同じ商人へ2組目を送らない）。買ったもの・候補のダンジョンは派遣の記録（expeditions[*].bought・dungeonIds）に持つ。旧版の bought・dungeonIds は読まない
	                                  -- bought は品の数だけの配列（穴なし）。dungeonIds は最初に買ったときの候補のダンジョン（3分間のうちに踏破が進んでも品ぞろえを変えない：06章 §12）
	smith: { unlockedSlot: number, eventSlot: number? }?,  -- 伝説の鍛冶屋（D-484）。解放した時間帯と、最後にパーティを送った時間帯。nil なら未解放。省略可（版は上げない）
	rareDrop: { day: number, counts: { [string]: number } }?,  -- レアダンジョンのレアドロップ（D-329・D-413）：その日（Calendar.dayIndex）に出た品ごとの数。1日 rareDungeonDrops の行ごとに dailyCap まで。version 20（v24 で count から counts に）
	raidRank: number,                 -- レイドの段位（D-412）：次に出るボスの段位（1から）。倒したら +1。version 24
	totals: { clears: number, rebirths: number },  -- 踏破・転生の回数の累計（D-414：拡張の条件。クライアントにも送る）。チュートリアルの冒険は数えない。version 24
	shop: { receipts: { [string]: true }, receiptOrder: { string }, firstTime: { [string]: true }, passes: { [string]: true }, vipDay: number?, offerDay: number?, adDay: number? }, -- adDay：広告のお礼を最後に受け取った日
	                                  -- Robux の購入の記録（D-458。src/core/Shop.luau）。receipts・receiptOrder は受け取り済みの購入の番号（同じ購入を二度渡さない。receiptMemory 件まで、古い順に忘れる。クライアントには送らない）。
	                                  -- firstTime は買った初回限定、passes は持っているゲームパス（サーバーが Roblox に確かめて SetPass で書く）、vipDay は VIP の毎日の受け取りをした日、offerDay は勧めの窓を最後に出した日（どちらも Calendar の日）。version 27
	raid: { eventSlot: number, rank: number?, hp: number, damage: number, defeated: boolean, parties: { number }, arrived: number }?,  -- 今のレイドボスの進み具合（D-152。自分専用）。version 10。rank は出発したときの段位（D-412）
	raidPending: { eventSlot: number, count: number, rank: number? }?,  -- rank は倒した段位（D-412：宝箱の表）。オンライン中に届いたレイドの宝箱の受け取り待ち（討伐のウィンドウの Claim で受け取る。閉じた・ログアウトで受け取り箱へ：D-356）
	                                  -- hp は最初に出発したときに決める。parties は出発したパーティ（1パーティ1回まで）、arrived は到着した数（宝箱の数に使う：D-179）
	rareDungeonSlots: { [string]: number }?,  -- レアダンジョンに出発したパーティ（partyIndex → eventSlot。1パーティ1回まで：D-152）。version 10
	inbox: { InboxEntry },            -- 受け取り箱（D-164）。version 8
	loginTimes: { number },           -- 直近のログイン時刻（1日の中の位置・秒。UTC 0時から）。古い順に notifyLoginHistoryCount（7）回まで（D-196）。version 11
	                                  -- サーバーがログイン（読み込み）のたびに Notify.recordLogin で足す。中央値が「いつも遊ぶ時刻」（06章 §23）。クライアントには送らない
}
```

## ルール

- `uid` は `nextUid` から払い出し、削除しても再利用しない。
- 配列に穴（nil）を作らない。DataStore は穴あき配列を保存できない。探索ログの hpAfter もメンバー順の配列。
- 冒険者・装備は辞書（uidキー）で持つ。将来の所有権移転（D-065）で、個体をそのまま移せる。
- 倉庫の使用量＝`equipment` のうち `equippedBy == nil` の数（Q-020）。
- 未開封宝箱は倉庫容量に含めない別枠（Q-020）。
- 形式を変えるときは `version` を上げ、`Migration.luau` に旧版からの変換を追加する。
- 日・週で区切る状態（`quests`・`login`・`playtime`・`friend`・`referral`）は、保存した `dayIndex`／`weekIndex` と `ctx.now` から出した番号（06章 §11）を比べて切り替える。時刻を自分で取らない（08章, D-168）。
- マップイベント・旅の商人・レイドの状態は「今のイベントの時間帯」の分だけ持つ。`eventSlot` が今のものと違えば古い分として捨てる（D-152）。
- 売却用アイテム（素材）は常に自動で売るので、`items` には入らない（D-167）。
- 専用ギフト（D-165）は状態の形を変えない。`giftIds` に入るギフトの1つで、専用かどうかはマスターデータ Gifts の印で見る（04章 §8）。

## セーブの移行（M7b は段階ごとに version を上げる）

D-152〜D-168 で足す状態は、まとめて1つの版にせず、**M7b の段階ごとに version を1つ上げる**（影響と修正リスト #8-1）。段階ごとにテストつきで動く形にするため。まだ公開前なので、どの段階も一番簡単な形にする（D-177）。

- `Migration.migrate(state, master)` にはマスターデータを渡す（売却価格・初期値を使う手順があるため）。master が無いと v5 → v6 で失敗し、状態は変えない。Roblox のサーバー（`src/server/PlayerSessions`）も master を渡す（2026-11-23 に対応済み）。

### version 5 → 6（M7b-2）　`Migration.CURRENT = 6`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `chests` | 鍵は dungeonId のまま宝箱の山の鍵として扱う（変換しない） | D-166, D-177 |
| `settings.autoSell` | 初期値（オン）に合わせる。形は v28→v29 で `{ ratio }` に変えた（D-468） | D-167, D-177, D-468 |
| `items` の売却用アイテム | 売ってゴールドにする（売却価格は今までと同じ `sellPrice × 数`）。`items` から消す | D-167, D-177 |

### version 6 → 7（M7b-3）　`Migration.CURRENT = 7`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `lastSavedAt` | `lastAdvancedAt` を入れる（すでにあれば変えない） | D-161 |
| `restBonusSeconds` | 0 | D-161 |
| `expeditions[*]` | `offline`・`dailyTraitId` は nil のまま（旧版の探索は普通の探索で、日替わりの特性なし） | D-161, D-156 |

新規のセーブは `lastSavedAt = 作成時刻`、`restBonusSeconds = 0` を持つ（`restBonusSeconds` は version 13 で消した：D-280）。

### version 7 → 8（M7b-4 前半）　`Migration.CURRENT = 8`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `quests` | `daily = { dayIndex = -1, entries = {}, bonusDone = false }`, `weekly = { weekIndex = -1, entries = {}, bonusDone = false }`（次のオンラインの advance で今日・今週の分を作る） | D-153 |
| `login` | `lastDayIndex = -1, day = 1, cycle = 1`（次のオンラインの advance で1日目） | D-155 |
| `playtime` | `dayIndex = -1, seconds = 0, claimedSteps = 0` | D-154 |
| `inbox` | 空 | D-164 |

新規のセーブも同じ初期値を持つ（`Game.newState`）。

### version 8 → 9（M7b-4 後半の担当A）　`Migration.CURRENT = 9`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `friend` | `nextAt = 0, dayIndex = -1, todayCount = 0` | D-157 |
| `referral` | `inviteeRewardDone = false, inviterDelivered = false, rewardedInvitees = {}, claimedDeliveries = {}, weekIndex = -1, weekCount = 0`（`referredBy` は nil。サーバーが入れる） | D-157, D-180 |
| ユニークの冒険者 | `exclusiveGiftId` のギフトを `giftIds` に足す。ギフトの枠（giftMax）がいっぱいなら一番古いギフト（`giftIds` の先頭）と入れ替える（その位置に置く）。今は専用ギフトを持つユニークがいないので何も変わらない | D-165, D-177, D-185 |

新規のセーブも同じ初期値を持つ（`Game.newState`）。移行には master が要る（無ければ何も変えずに失敗する）。ユニークは雇用・初回踏破・受け取り箱のどれで加入しても、加入したときに専用ギフトを持つ（`Hiring.newAdventurer`）。

### version 9 → 10（M7b-4 後半の担当B。マップイベント）　`Migration.CURRENT = 10`

担当A（今週の訪問者・専用ギフト・フレンド：v8 → 9）と同時に作業したため、まとめるときに v8 → 9 から振り直した。

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `expeditions[*]` | `eventSlot`・`raidDamage`・`arriveAt`・`raidArrived`・`chestPile` は nil（旧版の探索は普通の探索） | D-152 |
| `equipment[*]` | `fromMerchant` は nil | D-175 |
| `merchant`・`raid`・`rareDungeonSlots` | nil | D-152 |

### version 10 → 11（M7b-5 の決定 D-195・D-196 の反映）　`Migration.CURRENT = 11`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `stats.rebirths` | 今いる冒険者の `rebirthCount` の合計を下限にする（`max(今の stats.rebirths, 合計)`。すでに数えている累計のほうが大きければそのまま＝解雇した冒険者の分を失わない） | D-195 |
| `loginTimes` | 空（次のログインからサーバーが足す） | D-196 |
| `settings.notifyPrompt` | `firstReturn = false, loginDay2 = false`（まだ出していない） | D-196, D-117 |

新規のセーブも同じ初期値を持つ（`Game.newState`。`stats.rebirths` は最初の転生で 1 になる）。

### version 11 → 12（M8-2 の決定 D-228）　`Migration.CURRENT = 12`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `parties[*].lastDungeonId` | 今いる普通の探索があればその行き先、なければ自動再派遣の行き先、どちらもなければ nil | D-228 |

新規のセーブは nil（最初の派遣で書く）。

### version 12 → 13（D-280）　`Migration.CURRENT = 13`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `restBonusSeconds` | 消す（休息ボーナスの廃止） | D-280 |

新規のセーブは `restBonusSeconds` を持たない。

### version 19 → 20（D-328・D-329）　`Migration.CURRENT = 20`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `items` | すでに踏破したダンジョン（`clearedDungeons`）1つにつき、初回踏破の報酬（`Constants.firstClearRewards`：手鏡・ロケット各1）を足す（仮） | D-329 |
| `rareDrop` | nil（最初のレアドロップの判定で書く） | D-329 |
| `expeditions[*].bought` | そのまま。数量限定の品の行の `true`（D-325 の版）は在庫を全部買ったものとして読む | D-328 |

### version 21 → 22（D-369）　`Migration.CURRENT = 22`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| 見た目の ID（`appearanceId`・`originalId`・`currentId`・`previousAppearanceId`。冒険者・雇用の候補・転生の途中・記録のどこでも） | `Constants.appearanceReplacements` にある外した ID を置き換え先に替える | D-369 |

### version 22 → 23（D-372〜D-376）　`Migration.CURRENT = 23`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `tutorial` | `done = true`（済んだ扱い）。ほかは 0・false。冒険者の数は変えない | D-376 ④ |

### version 23 → 24（D-409）　`Migration.CURRENT = 24`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `loot` | `{ dry = 0 }`（天井の数は 0 から） | D-409 ② |
| 装備の `modifierId` | `modifierIds = { modifierId }` に替えて `modifierId` を消す | D-410 |
| `raidRank` | 1 | D-412 |
| `totals` | `clears` ＝ 初回踏破したダンジョンの数（踏破の回数の記録がないため）、`rebirths` ＝ `stats.rebirths` | D-414 |
| `rareDrop.count` | `counts = { 手鏡 = count }` に替える | D-413 |

### version 24 → 25（D-430）　`Migration.CURRENT = 25`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `friend` | `nextAt` を消し、`progress = 0`（フレンドといた秒は 0 から） | D-430 |

### version 26 → 27（D-458）　`Migration.CURRENT = 27`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `shop` | `{ receipts = {}, receiptOrder = {}, firstTime = {}, passes = {} }`（買った記録はない） | D-458 |

### version 28 → 29（D-468）　`Migration.CURRENT = 29`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `settings.autoSell` | 古い設定（enabled・maxRarity・keepModified・sellWeaker）は捨てて `{ ratio = 2/3 }`（v32 で今の割合に直す）（公開前なので読み替えない：D-177 の流儀） | D-468 |
| `settings.listPrefs` | Bulk Sell の入切（bulkSellRarityMask・bulkSellEnchantMask・bulkSellPlus・bulkSellMaxRarity・bulkSellEnchanted）を消す。`bulkSellRatio` は保存がなければ初期値（`autoSellDefaultRatio`）。並べ方はそのまま | D-468 |

### version 30 → 31（D-498）　`Migration.CURRENT = 31`

| 項目 | 旧版からの変換 | 根拠 |
| --- | --- | --- |
| `expansions.rosterSize` | `StarterSet.expansions.rosterSize`（10）より小さければ10にする。拡張を買った人の値は下げない | D-498 |

### version 31 → 32（D-504）　`Migration.CURRENT = 32`

| 項目 | 変換 | 根拠 |
| --- | --- | --- |
| `settings.autoSell.ratio`・`settings.listPrefs.bulkSellRatio` | 線を戦力で比べるので、保存した割合 × 0.8 ÷ (2/3)（右端 `autoSellMaxRatio` まで）。前の初期値 2/3 は今の初期値に、0（売らない）はそのまま | D-504 |

### version 32 → 33（別の世界の開封演出：D-518）

| 項目 | 変換 | 根拠 |
| --- | --- | --- |
| `chestWorlds` | `{ seen = {}, last = nil }` を足す。`seen` は見た演出、`last` は最後に流した別の世界の演出（なければ nil）。33 の間は解放を `clearedDungeons` から決めていた（34 で変更） | D-518 |

### version 33 → 34（別の世界の開封演出の初出し：D-522）　`Migration.CURRENT = 34`

| 項目 | 変換 | 根拠 |
| --- | --- | --- |
| `chestWorlds` | `playedSeconds`（遊んだ時間の累計。オンラインだけ）と `quietFrom`（最後の初回踏破・転生のときの累計）を 0 で足す。`shownAt`（最後に別の世界の演出を流したときの累計）は初めて見せるまで nil。`seen`・`last` はそのまま | D-522 |

### version 13 → 14 以降

まだ足していない項目は今はない。次の段階で状態を足すときは、ここに表（項目・旧版からの変換・根拠・足す段階）を作ってから version を上げ、足した段階でこの表を「version n → n+1」の節に移す。

新規のセーブ（`Game.newState`）は、その時点の version で足した項目を初期値で持ち、`opts.tutorial = true` のとき（サーバーの新規プレイヤー）はチュートリアルから始める（初期の冒険者は3人：D-376）。省略時（ツール・テスト）はチュートリアル済みで、戦士の Aldo（`Tutorial.skipReinforcement`）が先頭にいる（D-376 の前の初期の4人と同じ）。`settings.autoSell` は `{ ratio = Constants.autoSellDefaultRatio }`（D-167 の最初からオン、D-468 の線の割合）にする。
