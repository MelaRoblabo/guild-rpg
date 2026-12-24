--!strict
-- セーブデータの移行（docs/system/03_state_model.md「セーブの移行」）
-- 形式を変えたら CURRENT を上げ、STEPS[旧版] に旧版→新版の変換を追加する。
-- M7b は段階ごとに version を上げる（v5→v6 は M7b-2、以降の段階は v6→v7 …）。
-- マスターデータが要る手順（売却価格・初期値）があるので、migrate には master を渡す。

local Chest = require("./Chest")
local ExclusiveGift = require("./ExclusiveGift")
local Growth = require("./Growth")

local Migration = {}

Migration.CURRENT = 34

local STEPS: { [number]: (any, any) -> () } = {
	-- [1] = function(state) ... state.version = 2 end,
	-- v1 → v2：トレーニング場（D-077）と解錠技術（D-078）
	[1] = function(state)
		state.expansions.trainingLevel = state.expansions.trainingLevel or 1
		state.expansions.unlockRank = state.expansions.unlockRank or 2
		state.version = 2
	end,
	-- v2 → v3：宝箱を「ダンジョン×ランクの数」で持つ（D-084）
	[2] = function(state)
		local counts = {}
		for _, c in state.chests do
			counts[c.dungeonId] = counts[c.dungeonId] or { 0, 0, 0, 0, 0 }
			counts[c.dungeonId][c.rank] += 1
		end
		state.chests = counts
		state.version = 3
	end,
	-- v3 → v4：解錠技術をダンジョン単位に（D-088）。旧ランクの上限を近い難度に置き換える
	[3] = function(state)
		local ex = state.expansions
		if ex then
			ex.unlockTier = math.max(2, 2 * ((ex.unlockRank or 2) - 1))
			ex.unlockRank = nil
		end
		state.version = 4
	end,
	-- v4 → v5：解錠技術を廃止（D-091）
	[4] = function(state)
		if state.expansions then
			state.expansions.unlockTier = nil
		end
		state.version = 5
	end,
	-- v5 → v6（M7b-2。D-177 のうちこの段階の分）
	--   宝箱の鍵：dungeonId のまま宝箱の山の鍵として使う（変換しない。D-166）
	--   自動売却：初期値（オン）に合わせる（D-167）
	--   売却用アイテム：持っている分を今までと同じ売却価格で売ってゴールドにする（D-167）
	[5] = function(state, master)
		assert(master, "version 5 → 6 の移行には master が要る")
		state.settings = state.settings or {}
		-- 自動売却の形は v28 → v29 で装備スコアの線（D-468）に変えたので、ここでは初期値の割合を置く（v29 で置き直す）
		state.settings.autoSell = { ratio = 2 / 3 } -- その版の初期値（v32 で今の割合に直す）
		local items = state.items or {}
		local ids = {}
		for itemId in items do
			table.insert(ids, itemId)
		end
		table.sort(ids)
		for _, itemId in ids do
			local item = master.items[itemId]
			local n = items[itemId]
			if item and item.kind == "sellable" then
				if n > 0 then
					local gold = item.sellPrice * n
					state.gold = (state.gold or 0) + gold
					if state.stats then
						state.stats.goldFromSales = (state.stats.goldFromSales or 0) + gold
					end
				end
				items[itemId] = nil
			end
		end
		state.version = 6
	end,
	-- v6 → v7（M7b-3。留守番・休息ボーナス・日替わりの特性：D-161, D-156）
	--   lastSavedAt：lastAdvancedAt を入れる / restBonusSeconds：0
	--   探索の offline・dailyTraitId：nil のまま（旧版の探索は普通の探索で、特性なし）
	[6] = function(state)
		if state.lastSavedAt == nil then
			state.lastSavedAt = state.lastAdvancedAt
		end
		state.restBonusSeconds = state.restBonusSeconds or 0
		state.version = 7
	end,
	-- v7 → v8（M7b-4 前半。受け取り箱・クエスト・ログインボーナス・プレイ時間：D-164, D-153, D-155, D-154）
	--   quests：空（次のオンラインの advance で今日・今週の分を作る）
	--   login：lastDayIndex = -1, day = 1, cycle = 1（次のオンラインの advance で1日目）
	--   playtime：dayIndex = -1, seconds = 0, claimedSteps = 0
	--   inbox：空
	-- 形は Quest.newState・Login.newState・Playtime.newState と同じ（循環を避けるためここに書く）
	[7] = function(state)
		state.quests = state.quests
			or {
				daily = { dayIndex = -1, entries = {}, bonusDone = false },
				weekly = { weekIndex = -1, entries = {}, bonusDone = false },
			}
		state.login = state.login or { lastDayIndex = -1, day = 1, cycle = 1 }
		state.playtime = state.playtime or { dayIndex = -1, seconds = 0, claimedSteps = 0 }
		state.inbox = state.inbox or {}
		state.version = 8
	end,
	-- v8 → v9（M7b-4 後半の担当A。フレンドボタン・紹介・専用ギフト：D-157, D-180, D-165, D-177, D-185）
	--   friend：nextAt = 0, dayIndex = -1, todayCount = 0
	--   referral：まだ何も受け取っていない形（届け物の id の記録・招待した人へ届けた印を含む）
	--   ユニークの冒険者：専用ギフトを足す。枠がいっぱいなら giftIds の先頭（一番古いギフト）と入れ替える
	-- 形は Friend.newState・Friend.newReferralState と同じ（循環を避けるためここに書く）
	[8] = function(state, master)
		assert(master, "version 8 → 9 の移行には master が要る")
		state.friend = state.friend or { nextAt = 0, dayIndex = -1, todayCount = 0 }
		state.referral = state.referral
			or {
				inviteeRewardDone = false,
				inviterDelivered = false,
				rewardedInvitees = {},
				claimedDeliveries = {},
				weekIndex = -1,
				weekCount = 0,
			}
		local uids = {}
		for uid in state.adventurers or {} do
			table.insert(uids, uid)
		end
		table.sort(uids)
		for _, uid in uids do
			ExclusiveGift.grant(state.adventurers[uid], master)
		end
		state.version = 9
	end,
	-- v9 → v10（M7b-4 後半・担当B。マップイベント・レアダンジョン・レイド・旅の商人：D-152, D-175）
	--   expeditions[*] の eventSlot・raidDamage・arriveAt・chestPile：nil のまま（旧版の探索は普通の探索）
	--   equipment[*].fromMerchant：nil のまま（旧版の装備は商人で買ったものではない）
	--   merchant・raid・rareDungeonSlots：nil のまま（参加したイベントはない）
	[9] = function(state)
		state.merchant = nil
		state.raid = nil
		state.rareDungeonSlots = nil
		state.version = 10
	end,
	-- v10 → v11（M7b-5 の決定 D-195・D-196 の反映）
	--   stats.rebirths（転生回数の累計。紹介の進み具合：D-195）：今いる冒険者の rebirthCount の合計を下限にする
	--     （すでに数えている累計のほうが大きければそのまま。解雇した冒険者の分を失わない）
	--   loginTimes：空（次のログインからサーバーが足す：D-196）
	--   settings.notifyPrompt：firstReturn = false, loginDay2 = false（通知の許可の画面をまだ出していない：D-196）
	-- 形は Notify.newPromptState と同じ（循環を避けるためここに書く）
	[10] = function(state)
		local sum = 0
		for _, a in state.adventurers or {} do
			sum += a.rebirthCount or 0
		end
		state.stats = state.stats or {}
		state.stats.rebirths = math.max(state.stats.rebirths or 0, sum)
		state.loginTimes = state.loginTimes or {}
		state.settings = state.settings or {}
		state.settings.notifyPrompt = state.settings.notifyPrompt or { firstReturn = false, loginDay2 = false }
		state.version = 11
	end,
	-- v11 → v12（M8-2 の決定 D-228）
	--   parties[*].lastDungeonId（最後の行き先。「同じ所へ再出発」の行き先）：今いる普通の探索があればその行き先、
	--   なければ自動再派遣の行き先、どちらもなければ nil
	[11] = function(state)
		for _, party in state.parties or {} do
			if party.lastDungeonId == nil then
				for _, e in state.expeditions or {} do
					if e.partyIndex == party.index and e.eventSlot == nil and e.raidDamage == nil then
						party.lastDungeonId = e.dungeonId
					end
				end
				if party.lastDungeonId == nil and party.autoRepeat then
					party.lastDungeonId = party.autoRepeat.dungeonId
				end
			end
		end
		state.version = 12
	end,
	-- v12 → v13（D-280）：休息ボーナスを廃止。restBonusSeconds を消す
	[12] = function(state)
		state.restBonusSeconds = nil
		state.version = 13
	end,
	-- v13 → v14：クエストはクエストの面で受け取る（D-286）。前の版で達成済みのお題は受け取り箱へ入れ済みなので、受け取り済みにする
	[13] = function(state)
		local q = state.quests
		if type(q) == "table" then
			for _, period in { "daily", "weekly" } do
				local book = q[period]
				if type(book) == "table" then
					for _, entry in book.entries or {} do
						if entry.done then
							entry.claimed = true
						end
					end
					if book.bonusDone then
						book.bonusClaimed = true
					end
				end
			end
		end
		state.version = 14
	end,
	-- v14 → v15：パーティの haul に宝箱そのもの（山ごと・ランクごと）を持つ（D-302）。v14 の haul は記録だけで、宝箱は山に入っているので消す
	[14] = function(state)
		for _, p in state.parties or {} do
			p.haul = nil
		end
		state.version = 15
	end,
	-- v15 → v16：エンチャントの作り直し（D-313）と退魔の才の廃止（D-314）。公開前なので一番簡単な形
	--   今の4種類のエンチャントは新しい系統の低ランクに読み替え、値（modifierValue）は捨てる（値は段ごとに1つ）
	--   退魔の才は頑健に入れ替え、すでに頑健を持っていれば外すだけ
	[15] = function(state)
		local MOD = {
			mod_trapward = "mod_dex_1",
			mod_swift = "mod_agi_1",
			mod_exorcism = "mod_undead_1",
			mod_healing = "mod_heal_1",
		}
		for _, item in state.equipment or {} do
			if item.modifierId and MOD[item.modifierId] then
				item.modifierId = MOD[item.modifierId]
			end
			item.modifierValue = nil
		end
		local function fixGifts(ids: { string }?)
			if ids == nil then
				return
			end
			local i = table.find(ids, "gift_exorcist")
			if i then
				if table.find(ids, "gift_sturdy") then
					table.remove(ids, i)
				else
					ids[i] = "gift_sturdy"
				end
			end
		end
		for _, adv in state.adventurers or {} do
			fixGifts(adv.giftIds)
		end
		for _, c in (state.hireSession and state.hireSession.candidates) or {} do
			fixGifts(c.giftIds)
		end
		local lp = state.settings and state.settings.listPrefs
		if lp and type(lp.bulkSellEnchanted) == "boolean" then
			lp.bulkSellEnchantMask = if lp.bulkSellEnchanted then 7 else 0 -- D-313 ③：ランクごとの入切へ
			lp.bulkSellEnchanted = nil
		end
		state.version = 16
	end,
	-- v16 → v17：転生の流れを6段に（D-322）。確定の後の見た目の選択（D-230）は廃止したので、残っていたら新しい見た目のまま閉じる。
	--   途中の転生のセッション（段の印がない）は能力の段として続く（Game.RebirthChoose）
	[16] = function(state)
		state.rebirthAppearance = nil
		state.version = 17
	end,
	-- v17 → v18：転生以外での見た目の変更をなくす（D-324）。途中の見た目変更は今の見た目のまま閉じ、使ったポーションを1個戻す
	[17] = function(state)
		if state.appearanceSession then
			state.items = state.items or {}
			state.items.itm_potion_appearance_change = (state.items.itm_potion_appearance_change or 0) + 1
			state.appearanceSession = nil
		end
		state.version = 18
	end,
	-- v18 → v19：ギルドレベルをなくす（D-325）。ギルドLv・ギルド経験値と、その集計を消す。買った拡張はそのまま
	[18] = function(state)
		state.guild = nil
		if state.stats then
			state.stats.guildExpTotal = nil
			state.stats.ticketsFromGuild = nil
		end
		state.version = 19
	end,
	-- v19 → v20：初回踏破の報酬（D-329）。すでに踏破したダンジョンの分の手鏡・ロケットを配る（仮）
	[19] = function(state, master)
		assert(master, "version 19 → 20 の移行には master が要る")
		local items = master.K.firstClearRewards.items or {}
		state.items = state.items or {}
		for dungeonId in state.clearedDungeons or {} do
			if master.dungeons[dungeonId] then
				for itemId, n in items do
					state.items[itemId] = (state.items[itemId] or 0) + n
				end
			end
		end
		state.version = 20
	end,
	-- v20 → v21：自動売却に「弱い品も売る」（D-350）。初期値はオン。開封の束（chestBatch）は無ければ作らない
	[20] = function(state)
		local a = state.settings and state.settings.autoSell
		if a and a.sellWeaker == nil then
			a.sellWeaker = true
		end
		state.version = 21
	end,
	-- v21 → v22：外した見た目（D-369）。セーブの中の見た目の ID（冒険者・雇用の候補・転生の途中など）を置き換え先に替える
	[21] = function(state, master)
		assert(master, "version 21 → 22 の移行には master が要る")
		local repl = master.K.appearanceReplacements or {}
		local KEYS = { appearanceId = true, originalId = true, currentId = true, previousAppearanceId = true }
		local seen: { [any]: boolean } = {}
		local function walk(t: any)
			if seen[t] then
				return
			end
			seen[t] = true
			for k, v in t do
				if type(v) == "table" then
					walk(v)
				elseif type(v) == "string" and KEYS[k] and repl[v] then
					t[k] = repl[v]
				end
			end
		end
		walk(state)
		state.version = 22
	end,
	-- v22 → v23：チュートリアル（D-372〜D-376）。既存のセーブは済んだ扱い。冒険者の数は変えない（D-376 ④）
	[22] = function(state)
		if state.tutorial == nil then
			state.tutorial = {
				chapter = 0,
				attempt = 0,
				hired = false,
				cleared = false,
				done = true,
				skipped = false,
			}
		end
		state.version = 23
	end,
	-- v23 → v24：全体バランスの再設計（MR-2）
	--   宝箱の天井（D-409 ②）：今より強くなる品が出なかった箱の数
	--   エンチャントの数（D-410）：装備の modifierId（1つ）を modifierIds（並び）に替える
	[23] = function(state)
		if state.loot == nil then
			state.loot = { dry = 0 }
		end
		-- レイドの段位（D-412）
		if state.raidRank == nil then
			state.raidRank = 1
		end
		-- 踏破・転生の回数の累計（D-414）。踏破の回数は記録がないので、初回踏破したダンジョンの数から始める
		if state.totals == nil then
			local cleared = 0
			for _, v in state.clearedDungeons or {} do
				if v then
					cleared += 1
				end
			end
			state.totals = { clears = cleared, rebirths = (state.stats and state.stats.rebirths) or 0 }
		end
		-- レアドロップを品ごとの数に（D-413。今までは手鏡だけ）
		local rd = state.rareDrop
		if rd ~= nil and rd.counts == nil then
			state.rareDrop = { day = rd.day, counts = { itm_potion_appearance_change = rd.count or 0 } }
		end
		for _, item in state.equipment or {} do
			if item.modifierId ~= nil then
				item.modifierIds = { item.modifierId }
				item.modifierId = nil
			end
		end
		state.version = 24
	end,
	-- v24 → v25：フレンドの宝箱（D-430）。次に押せる時刻（nextAt）をやめ、フレンドといた秒（progress）にする
	[24] = function(state)
		local F = state.friend
		if F ~= nil then
			F.nextAt = nil
			F.progress = F.progress or 0
		end
		state.version = 25
	end,
	-- v25 → v26（D-449・D-450）：上限レベルを職の上限（基本職80・レア職90・上位ジョブ100）でそろえ、
	-- 職の上限に届いている冒険者は今の職を習得したことにする。上限を超えているレベルは下げない
	[25] = function(state, master)
		if master then
			for _, adv in state.adventurers or {} do
				if adv.jobId and master.jobs[adv.jobId] then
					Growth.syncLevelCap(adv, master)
					Growth.markMastery(adv, master)
				end
			end
		end
		state.version = 26
	end,
	-- v26 → v27（D-458）：Robux の購入の記録
	[26] = function(state)
		state.shop = state.shop or { receipts = {}, receiptOrder = {}, firstTime = {}, passes = {}, vipDay = nil }
		state.version = 27
	end,
	-- v27 → v28（D-462）：お気に入り・コミュニティを勧める記録。今までの接続・帰還は数えない（0 から）
	[27] = function(state)
		if type(state.engage) ~= "table" then
			state.engage = {
				returns = 0,
				sessions = 0,
				favoriteAsked = 0,
				favoriteAskedSession = nil,
				communityShown = 0,
				communityShownRebirth = nil,
				communityRewarded = false,
			}
		end
		state.version = 28
	end,
	-- v28 → v29：自動売却と倉庫の Bulk Sell を装備スコアの線1本にする（D-468）。公開前なので古い設定は捨てて初期値にする（D-177 の流儀）
	--   settings.autoSell = { ratio }、listPrefs の Bulk Sell はレアリティ・エンチャント・プラスの入切をやめて bulkSellRatio
	[28] = function(state, master)
		assert(master, "version 28 → 29 の移行には master が要る")
		state.settings = state.settings or {}
		state.settings.autoSell = { ratio = 2 / 3 } -- その版の初期値（v32 で今の割合に直す）
		local lp = state.settings.listPrefs
		if type(lp) == "table" then
			for _, key in
				{
					"bulkSellRarityMask",
					"bulkSellEnchantMask",
					"bulkSellPlus",
					"bulkSellMaxRarity",
					"bulkSellEnchanted",
				}
			do
				lp[key] = nil
			end
			lp.bulkSellRatio = nil -- 保存がなければ初期値（ListPrefs.get）
		end
		state.version = 29
	end,
	-- v29 → v30：宝箱1つ＝装備1つ（D-409 ①の格ごとの数を、落ちる箱の数に置き換えた）。
	--   今ある宝箱は1箱に装備が格ごとの数だけ入っていたので、同じ価値になるよう格ごとの数の箱にする：
	--   宝箱の山・受け取り箱・パーティの宝箱（haul）は数を掛ける。出発済みの探索の記録（e.log・大型ダンジョンの背負い袋）は
	--   1箱ごとに n を書き、帰還で n 箱として入れる（記録の並び・フロアの範囲は変えない）
	[29] = function(state, master)
		assert(master, "version 29 → 30 の移行には master が要る")
		local function n(rank: any): number
			local r = tonumber(rank)
			return if r then Chest.dropCount(r, master) else 1
		end
		for _, row in state.chests or {} do
			for rank, c in row do
				row[rank] = c * n(rank)
			end
		end
		for _, entry in state.inbox or {} do
			local r = entry.rewards
			for _, c in (r and r.chests) or {} do
				c.count *= n(c.rank)
			end
		end
		for _, p in state.parties or {} do
			local h = type(p) == "table" and p.haul
			if type(h) == "table" and type(h.chests) == "table" then
				for _, byRank in h.chests do
					for rank, c in byRank do
						byRank[rank] = c * n(rank)
					end
				end
			end
		end
		local function mark(list: any)
			for _, c in list or {} do
				c.n = n(c.rank)
			end
		end
		for _, e in state.expeditions or {} do
			if e.log and e.log.rewards then
				mark(e.log.rewards.chests)
			end
			if e.great and e.great.bag then
				mark(e.great.bag.chests)
			end
		end
		state.version = 30
	end,
	-- v30 → v31（D-498）：所属枠の初期値を 8 → 10 に。拡張を買っていない人も10人にそろえる（買った人の値は下げない）
	[30] = function(state, master)
		assert(master, "version 30 → 31 の移行には master が要る")
		local ex = state.expansions
		if ex then
			ex.rosterSize = math.max(ex.rosterSize or 0, master.raw.StarterSet.expansions.rosterSize)
		end
		state.version = 31
	end,
	-- v31 → v32：売る線を戦力で比べる（D-504）。同じくらいの量が売れるよう、保存した割合を初期値の比（0.8 ÷ 2/3）で直す。0（売らない）はそのまま
	[31] = function(state, master)
		assert(master, "version 31 → 32 の移行には master が要る")
		local K = master.K
		local function convert(r: any): any
			if type(r) ~= "number" then
				return r
			elseif math.abs(r - 2 / 3) < 1e-3 then
				return K.autoSellDefaultRatio -- 前の初期値のまま（画面から送った値は小数4桁）
			end
			return math.clamp(r * K.autoSellDefaultRatio / (2 / 3), 0, K.autoSellMaxRatio)
		end
		local settings = state.settings or {}
		if type(settings.autoSell) == "table" then
			settings.autoSell.ratio = convert(settings.autoSell.ratio)
		end
		if type(settings.listPrefs) == "table" then
			settings.listPrefs.bulkSellRatio = convert(settings.listPrefs.bulkSellRatio)
		end
		state.version = 32
	end,
	-- v32 → v33：別の世界の開封演出の記録。もう踏破している人も、次に開ける宝箱で初めて見る
	[32] = function(state)
		if type(state.chestWorlds) ~= "table" then
			state.chestWorlds = { seen = {}, last = nil }
		end
		state.version = 33
	end,
	-- v33 → v34：演出の初出しを、踏破でなく遊んだ時間で決める（D-522）。時計は 0 から（もう深くまで進んだ人にも、続けてでなく間をあけて見せる）
	[33] = function(state)
		local W = state.chestWorlds
		W.playedSeconds = W.playedSeconds or 0
		W.quietFrom = W.quietFrom or 0
		state.version = 34
	end,
}

-- パーティが持つ宝箱（haul.chests の山ごと・ランクごとの数）の鍵を数字に戻す（D-302）。
-- 抜けのあるランクの表は、Roblox の保存で鍵が文字（"2"）になる。版に関係なく、読み込むたびに直す
local function fixHaulRanks(state: any)
	for _, p in state.parties or {} do
		local h = type(p) == "table" and p.haul
		if type(h) == "table" and type(h.chests) == "table" then
			for pileKey, byRank in h.chests do
				local fixed = {}
				local top = 0
				for k, c in byRank do
					local r = tonumber(k)
					if r and type(c) == "number" then
						fixed[r] = (fixed[r] or 0) + c
						top = math.max(top, r)
					end
				end
				for r = 1, top do
					fixed[r] = fixed[r] or 0
				end
				h.chests[pileKey] = fixed
			end
		end
	end
end

function Migration.migrate(state: any, master: any?): any
	assert(type(state) == "table" and type(state.version) == "number", "セーブデータに version がない")
	assert(state.version <= Migration.CURRENT, `未来の版のセーブデータ: {state.version}`)
	while state.version < Migration.CURRENT do
		local step = STEPS[state.version]
		assert(step, `移行手順がない: {state.version}`)
		step(state, master)
	end
	fixHaulRanks(state)
	return state
end

return Migration
