--!strict
-- パーティが今何をしているか・ピンチかどうか（D-212・D-214、11章 S-10）。
-- Roblox API を使わない純粋な関数（tests/ から Lune でテストする）。進み具合は core の
-- Expedition.progressAt を引数で受け取る（クライアントは @game、テストは相対パスで渡す）。

local PartyStatus = {}

export type State = "waiting" | "moving" | "exploring" | "returning"

export type Status = {
	state: State,
	dungeonId: string?,
	along: number, -- ギルド（0）→ダンジョン（1）の道のりの位置。帰りは 1 → 0
	floorIndex: number?, -- 探索中のフロア
	floors: number?, -- 探索するフロアの数（ログのフロア数）
	pinch: boolean,
	downCount: number,
	hp: { number }?, -- 今の時点のメンバーの HP（隊列順。ログのメンバー順）
	returnAt: number?,
	remaining: number?, -- 帰るまでの残り秒（行き・探索・帰りを通して。D-249 ①）
	exploreRatio: number?, -- ダンジョンの中の進み 0〜1（探索中だけ。マップの輪：D-249 ②）
	inBattle: boolean, -- 今のフロアが戦闘か（馬車が揺れて ⚔：D-249 ②）
	merchant: boolean?, -- 商人へ向かっている・とどまっている（D-274。行き先はダンジョンでなく商人の場所）
	smith: boolean?, -- 伝説の鍛冶屋へ向かっている・とどまっている（D-484。行き先は鍛冶屋の場所）
	raid: boolean?, -- レイドボスへ（D-275。行き先はレイドボスの場所）
	rareSlot: number?, -- レアダンジョンへの派遣ならその時間帯（D-304。行き先はダンジョンでなく水晶の祠の場所）
	hpRatio: number?, -- メンバーの HP の合計 ÷ 最大 HP の合計（D-307：パーティ一覧の棒。まだ戦っていなければ 1、待機中は nil）
	camping: boolean?, -- 行き・帰りの途中でキャンプしている（D-344。馬車は道の真ん中で止まる）
	-- 大型ダンジョン（D-441）：層・層の数・キャンプで待っているか・自動で撤退するまでの秒
	great: { layer: number, layers: number, phase: string }?,
	greatCamp: boolean?,
	campLeft: number?,
}

-- マップの面の Go を押せない理由（D-152・D-264 ②）。送れるパーティがあれば nil。
--   states：パーティ番号 → 状態、joined：このイベントへ出発済みのパーティ番号
--   "onceEach"＝待機中のパーティはいるが、みな出発済み（1パーティ1回まで）／"allOut"＝待機中のパーティがいない
function PartyStatus.goBlock(states: { [number]: State }, joined: { [number]: boolean }): string?
	local onceEach = false
	for i, state in states do
		if state == "waiting" then
			if not joined[i] then
				return nil
			end
			onceEach = true
		end
	end
	return if onceEach then "onceEach" else "allOut"
end

export type Progress = { phase: string, ratio: number, floorIndex: number?, camping: boolean? }

-- 今の時点のメンバーの HP（終わったフロアのうち最後の hpAfter。まだ戦っていなければ nil＝満タン）
-- 大型ダンジョンの2層目から・帰り道は、層の始まりの HP（log.hpStart）から（D-441 ⑤）
function PartyStatus.hpAt(log: any, now: number): { number }?
	local t = now - log.departAt
	local hp = log.hpStart
	for _, f in log.floors or {} do
		if f.startOffset + f.duration <= t then
			hp = f.hpAfter
		else
			break
		end
	end
	return hp
end

-- expedition：そのパーティの探索（なければ nil＝待機）。maxHp：メンバーの最大 HP（隊列順）。
-- pinchHpRatio：パーティの HP の割合がこれより低いとピンチ（マスターデータ。なければ戦闘不能だけで判定）
function PartyStatus.compute(
	expedition: any?,
	now: number,
	progressAt: (log: any, now: number) -> Progress,
	maxHp: { number },
	pinchHpRatio: number?
): Status
	if expedition == nil or expedition.collected then
		return { state = "waiting", along = 0, pinch = false, downCount = 0, inBattle = false }
	end
	local log = expedition.log
	local p = progressAt(log, now)
	local s: Status = {
		state = "waiting",
		dungeonId = expedition.dungeonId,
		along = 0,
		floors = #(log.floors or {}),
		pinch = false,
		downCount = 0,
		returnAt = expedition.returnAt,
		remaining = math.max(0, (expedition.returnAt or (log.departAt + log.totalSeconds)) - now),
		inBattle = false,
	}
	s.merchant = expedition.merchant == true
	s.smith = expedition.smith == true
	local g = expedition.great
	if g then
		s.great = { layer = g.layer, layers = g.layers, phase = g.phase }
		if g.phase == "layer" or g.phase == "camp" then
			-- 層の中・キャンプの間は帰る時刻が決まっていない（returnAt は層の終わり・キャンプの上限：D-441）
			s.remaining = nil
		end
		if g.phase == "camp" and g.campUntil and now < g.campUntil then
			s.greatCamp = true
			s.campLeft = math.max(0, g.campUntil - now)
		end
	end
	s.raid = expedition.raidDamage ~= nil
	-- レアダンジョン（宝箱の山が special:rare: で始まる：Chest.RARE_PREFIX）
	local pile = expedition.chestPile
	if expedition.eventSlot and type(pile) == "string" and string.sub(pile, 1, 13) == "special:rare:" then
		s.rareSlot = expedition.eventSlot
	end
	if expedition.merchant or expedition.smith then
		-- 商人へ（D-274）・鍛冶屋へ（D-484）：着くまでの残り。とどまっている間は帰る時刻が決まっていないので残りなし
		if p.phase == "floor" then
			s.state, s.along, s.remaining = "exploring", 1, nil
			return s
		elseif p.phase == "outbound" then
			s.remaining = math.max(0, (expedition.arriveAt or now) - now)
		end
	end
	s.camping = p.camping == true -- D-344：道の途中のキャンプ
	if p.phase == "outbound" then
		s.state, s.along = "moving", p.ratio
	elseif p.phase == "floor" then
		s.state, s.along, s.floorIndex = "exploring", 1, p.floorIndex
		local t = now - log.departAt - log.travelSeconds
		s.exploreRatio = math.clamp(t / math.max(log.replaySeconds, 1), 0, 1)
		local f = log.floors and p.floorIndex and log.floors[p.floorIndex]
		s.inBattle = f ~= nil and f.kind == "battle"
	elseif p.phase == "inbound" then
		s.state, s.along = "returning", 1 - p.ratio
	else
		s.state, s.along = "waiting", 0
		s.remaining = nil
		return s -- 帰ってきた（受け取りはサーバーが行う）
	end
	local hp = PartyStatus.hpAt(log, now)
	s.hp = hp
	s.hpRatio = 1
	if hp then
		local sum, total = 0, 0
		for i, h in hp do
			local m = maxHp[i] or 0
			if m > 0 and h <= 0 then
				s.downCount += 1
			end
			sum += math.max(h, 0)
			total += m
		end
		if total > 0 then
			s.hpRatio = sum / total
		end
		local low = pinchHpRatio ~= nil and total > 0 and sum / total < pinchHpRatio
		-- 帰り道はもう戦わないので、ピンチの印は出さない（見る理由がない：D-214 ①）
		s.pinch = s.state ~= "returning" and (s.downCount > 0 or low)
	end
	return s
end

return PartyStatus
