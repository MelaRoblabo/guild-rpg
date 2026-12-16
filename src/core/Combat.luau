--!strict
-- 戦闘1回分（docs/system/07_expedition_engine.md §2「戦闘1回」）
-- 乱数の消費順（07章 §3）：各行動のクリティカル判定（→ 2回攻撃を持つ者だけ2回攻撃の判定 → もう1回のクリティカル判定）
--   → 連続行動の確率が 0 より大きい者だけ連続行動の判定（当たればもう1回の行動を同じ順で：D-425）
--   → モンスターの被弾対象抽選。吸収・反撃・不屈は乱数を使わない（D-313）
-- 上位ジョブの特殊能力（D-449）：一撃（assassinate）は暗殺者の攻撃ごとに、クリティカル（と2回攻撃）の判定のあとで
--   ボス・中ボス以外のときだけ判定する（暗殺者のいないパーティの乱数の消費は変わらない）。
--   大詠唱（openingStrike）・かばう（cover）は乱数を使わない

local Formulas = require("./Formulas")
local Rng = require("./Rng")

local Combat = {}

export type MemberState = {
	slot: number,
	snap: Formulas.MemberSnapshot,
	hp: number,
	undyingUsed: boolean?, -- 不屈を使った（探索1回に1度：D-313）
}

export type MonsterState = {
	id: string,
	raceTag: string,
	attackType: string,
	hp: number,
	atk: number,
	pdef: number,
	mdef: number,
	boss: boolean?, -- ボス（最下層の戦闘）。特産品のボスの攻撃を防ぐ効果に使う（D-411）
	refAgi: number?, -- ダンジョンの基準の俊敏。連続行動の確率に使う（D-425。nil なら連続行動なし）
}

export type Action = {
	kind: "attack" | "heal",
	slot: number,
	amount: number,
	crit: boolean?,
	target: number?, -- heal の対象の隊列番号
	double: boolean?, -- 2回攻撃のもう1回（D-313）
	leech: number?, -- 吸収で戻った HP（D-313）
	again: boolean?, -- 連続行動のもう1回の行動（D-425）
	opening: boolean?, -- 大詠唱で強くなった攻撃（D-449）
	assassinate: boolean?, -- 一撃で倒した（D-449）
}

export type TurnLog = {
	actions: { Action },
	monster: { target: number, amount: number, thorns: number?, undying: boolean?, cover: number? }?, -- 反撃で返したダメージ・不屈で耐えた（D-313）・かばった相手の隊列番号（D-449）
	monsterHp: number,
}

export type CombatResult = {
	outcome: "win" | "wipe" | "timeout",
	turns: { TurnLog },
	giftTriggers: { { uid: string, giftId: string } },
}

local function alive(members: { MemberState }): { MemberState }
	local out = {}
	for _, m in members do
		if m.hp > 0 then
			table.insert(out, m)
		end
	end
	return out
end

-- D-004：俊敏の降順、同値は隊列番号の小さい順
function Combat.actionOrder(members: { MemberState }): { MemberState }
	local list = alive(members)
	table.sort(list, function(a, b)
		if a.snap.agi ~= b.snap.agi then
			return a.snap.agi > b.snap.agi
		end
		return a.slot < b.slot
	end)
	return list
end

-- D-034：回復が必要な味方（HP割合が最小、同値は隊列順）。不要なら nil
function Combat.healTarget(members: { MemberState }, K: any): MemberState?
	local target: MemberState? = nil
	local best = math.huge
	for _, m in members do
		if m.hp > 0 then
			local ratio = m.hp / m.snap.maxHp
			if ratio < K.healThreshold and (ratio < best or (ratio == best and target and m.slot < target.slot)) then
				best, target = ratio, m
			end
		end
	end
	return target
end

-- D-005：生存者の被弾率を按分して抽選
function Combat.pickTarget(members: { MemberState }, rng: Rng.Rng, K: any): MemberState
	local list = alive(members)
	table.sort(list, function(a, b)
		return a.slot < b.slot
	end)
	return rng:pickWeighted(list, function(m)
		return K.hitWeights[m.slot] * (m.snap.aggro or 1) -- 挑発・隠密（D-313）
	end)
end

function Combat.run(members: { MemberState }, monster: MonsterState, rng: Rng.Rng, K: any): CombatResult
	local turns: { TurnLog } = {}
	local triggers = {}

	-- 種族タグに効くギフト（退魔の才など）の発動記録
	for _, m in members do
		if m.hp > 0 then
			for _, g in m.snap.tagGiftIds[monster.raceTag] or {} do
				table.insert(triggers, { uid = m.snap.uid, giftId = g })
			end
		end
	end

	-- 大詠唱を使った者・かばうを使った者（戦闘1回に1度：D-449）
	local openingUsed: { [MemberState]: boolean } = {}
	local coverUsed: { [MemberState]: boolean } = {}

	for _ = 1, K.maxTurns do
		local turn: TurnLog = { actions = {}, monsterHp = monster.hp }
		table.insert(turns, turn)

		-- 1人の1回の行動。モンスターを倒したら true
		local function act(m: MemberState, again: boolean): boolean
			local healTarget = if m.snap.heals then Combat.healTarget(members, K) else nil
			if healTarget then
				local amount = math.min(Formulas.healAmount(m.snap, K), healTarget.snap.maxHp - healTarget.hp)
				healTarget.hp += amount
				table.insert(
					turn.actions,
					{ kind = "heal", slot = m.slot, amount = amount, target = healTarget.slot, again = again or nil }
				)
			else
				-- 2回攻撃（D-313）：もう1回では判定しない
				local hits = 1
				for h = 1, 2 do
					if h > hits then
						break
					end
					local atk = Formulas.attackAgainst(m.snap, monster.raceTag, m.hp / m.snap.maxHp, K)
					local def = if m.snap.attackType == "physical" then monster.pdef else monster.mdef
					local dmg = Formulas.damage(atk, def, K)
					local crit = rng:chance(Formulas.critRate(m.snap.dex, K))
					if crit then
						dmg = Formulas.critDamage(dmg, K, m.snap.critMultAdd)
					end
					if h == 1 and (m.snap.doubleHit or 0) > 0 and rng:chance(m.snap.doubleHit) then
						hits = 2
					end
					local ability = m.snap.ability
					local opening, assassinate = false, false
					if ability and ability.kind == "openingStrike" and not openingUsed[m] then
						-- 大詠唱（D-449）：戦闘の最初の攻撃が mult 倍（ボス・中ボスには bossMult 倍）
						openingUsed[m] = true
						opening = true
						dmg = math.floor(dmg * (if monster.boss then ability.bossMult else ability.mult))
					end
					if
						ability
						and ability.kind == "assassinate"
						and not monster.boss
						and rng:chance(ability.chance)
					then
						-- 一撃（D-449）：ボス・中ボス以外を一撃で倒す
						assassinate = true
						dmg = math.max(dmg, monster.hp)
					end
					monster.hp = math.max(0, monster.hp - dmg)
					local action: Action = { kind = "attack", slot = m.slot, amount = dmg, crit = crit }
					if opening then
						action.opening = true
					end
					if assassinate then
						action.assassinate = true
					end
					if h == 2 then
						action.double = true
					elseif again then
						action.again = true
					end
					-- 吸収（D-313）：与えたダメージの割合だけ戻る
					if (m.snap.lifesteal or 0) > 0 then
						local back = math.min(math.floor(dmg * m.snap.lifesteal), m.snap.maxHp - m.hp)
						if back > 0 then
							m.hp += back
							action.leech = back
						end
					end
					table.insert(turn.actions, action)
					if monster.hp <= 0 then
						return true
					end
				end
			end
			return false
		end

		for _, m in Combat.actionOrder(members) do
			local won = act(m, false)
			-- 連続行動（D-425）：確率が 0 より大きい者だけ判定する（乱数の消費を変えないため）
			if not won then
				local rate = Formulas.extraActionRate(m.snap.agi, monster.refAgi, K)
				if rate > 0 and rng:chance(rate) then
					won = act(m, true)
				end
			end
			if won then
				turn.monsterHp = 0
				return { outcome = "win", turns = turns, giftTriggers = triggers }
			end
		end
		turn.monsterHp = monster.hp

		-- モンスターの攻撃（D-005, D-008）
		local function damageTo(m: MemberState): number
			local def = if monster.attackType == "physical" then m.snap.pdef else m.snap.mdef
			local d = Formulas.damage(monster.atk, def, K)
			local cut = m.snap.bossDamageCut or 0
			if monster.boss and cut > 0 then
				d = math.max(1, math.floor(d * (1 - cut))) -- 特産品（D-411）：ボスから受けるダメージを減らす
			end
			return d
		end
		local target = Combat.pickTarget(members, rng, K)
		local dmg = damageTo(target)
		local covered: number? = nil
		if dmg >= target.hp then
			-- かばう（D-449）：仲間が倒れるほどの攻撃を、守護騎士が代わりに受ける（damageMult 倍。戦闘1回に1度）
			for _, g in members do
				local a = g.snap.ability
				if g ~= target and g.hp > 0 and a and a.kind == "cover" and not coverUsed[g] then
					coverUsed[g] = true
					covered = target.slot
					target = g
					dmg = math.max(1, math.floor(damageTo(g) * a.damageMult))
					break
				end
			end
		end
		local hit: { target: number, amount: number, thorns: number?, undying: boolean?, cover: number? } =
			{ target = target.slot, amount = dmg, cover = covered }
		if dmg >= target.hp and target.snap.undying and not target.undyingUsed then
			-- 不屈（D-313）：探索1回に1度、倒れる攻撃を HP 1 で耐える
			target.undyingUsed = true
			target.hp = 1
			hit.undying = true
		else
			target.hp = math.max(0, target.hp - dmg)
		end
		-- 反撃（D-313）：受けたダメージの割合を返す。倒れた攻撃でも返す（ただし全滅なら勝ちにしない）
		if (target.snap.thorns or 0) > 0 then
			local back = math.floor(dmg * target.snap.thorns)
			if back > 0 then
				monster.hp = math.max(0, monster.hp - back)
				hit.thorns = back
			end
		end
		turn.monster = hit
		-- 全滅が先（反撃で倒しても、生き残りがいなければ勝ちにしない：D-313）
		if #alive(members) == 0 then
			turn.monsterHp = monster.hp
			return { outcome = "wipe", turns = turns, giftTriggers = triggers }
		end
		if monster.hp <= 0 then
			turn.monsterHp = 0
			return { outcome = "win", turns = turns, giftTriggers = triggers }
		end
	end

	return { outcome = "timeout", turns = turns, giftTriggers = triggers } -- D-009
end

Combat._alive = alive

return Combat
