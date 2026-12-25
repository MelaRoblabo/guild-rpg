--!strict
-- 編成の手助け（D-463）：ほかのパーティの人との入れ替え、おまかせ編成（Best Party）
local Formation = require("../src/core/Formation")
local Game = require("../src/core/Game")
local Hiring = require("../src/core/Hiring")
local Inventory = require("../src/core/Inventory")
local Party = require("../src/core/Party")
local Protocol = require("../src/core/Protocol")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()

	local function ctx()
		return { now = T0, master = master, online = true }
	end
	local function exec(s: any, cmd: any): any
		return Game.execute(s, cmd, ctx())
	end
	local function hire(s: any, stats: any, jobId: string?): string
		local uid = `adv_{s.nextUid}`
		s.nextUid += 1
		s.adventurers[uid] = Hiring.newAdventurer(uid, {
			name = "x",
			gender = "m",
			appearanceId = "chr_m_nor_phy_01",
			jobId = jobId or "job_warrior",
			giftIds = {},
		}, stats, T0, master)
		return uid
	end
	local WEAK = { str = 5, mag = 1, agi = 5, dex = 5, hp = 20 }
	local STRONG = { str = 60, mag = 1, agi = 10, dex = 5, hp = 200 }
	-- パーティ2を足して、4人を入れる
	local function secondParty(s: any): number
		local i = #s.parties + 1
		s.parties[i] = { index = i, slots = Party.newSlots(), autoRepeat = nil }
		s.expansions.partySlots = i
		for slot = 1, 4 do
			s.parties[i].slots[slot] = hire(s, WEAK)
		end
		return i
	end

	describe("D-463 ① ほかのパーティの人との入れ替え", function()
		it(
			"D-463 入れた人の隊列に入り、押し出された人はその人の元の隊列へ移る",
			function()
				local s = Game.newState(master, 1, T0)
				local p2 = secondParty(s)
				local incoming = s.parties[p2].slots[3]
				local outgoing = s.parties[1].slots[2]
				local r = exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 2, adventurerUid = incoming })
				expect(r.ok).toBe(true)
				expect(s.parties[1].slots[2]).toBe(incoming)
				expect(s.parties[p2].slots[3]).toBe(outgoing)
			end
		)

		it("D-463 空きの隊列へ入れると、元のパーティのその隊列は空きになる", function()
			local s = Game.newState(master, 1, T0)
			local p2 = secondParty(s)
			s.parties[1].slots[4] = Party.EMPTY
			local incoming = s.parties[p2].slots[1]
			expect(exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 4, adventurerUid = incoming }).ok).toBe(
				true
			)
			expect(s.parties[1].slots[4]).toBe(incoming)
			expect(s.parties[p2].slots[1]).toBe(Party.EMPTY)
		end)

		it(
			"D-463 元のパーティのリーダーが移ったら、そのパーティのリーダーの記録を消す",
			function()
				local s = Game.newState(master, 1, T0)
				local p2 = secondParty(s)
				local leader = s.parties[p2].slots[2]
				s.parties[p2].leaderUid = leader
				exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = leader })
				expect(s.parties[p2].leaderUid).toBe(nil)
			end
		)

		it("D-266 入れ替えを元に戻すと、両方のパーティのリーダーも元に戻る", function()
			local s = Game.newState(master, 1, T0)
			local p2 = secondParty(s)
			local mine, theirs = s.parties[1].slots[2], s.parties[p2].slots[3]
			exec(s, { type = "SetPartyLeader", partyIndex = 1, adventurerUid = mine })
			exec(s, { type = "SetPartyLeader", partyIndex = p2, adventurerUid = theirs })
			local before = Party.chosenLeaders(s)
			exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 2, adventurerUid = theirs })
			expect(next(Party.leadersToRestore(s, before))).toBe(nil) -- 外れている間は戻さない
			exec(s, { type = "SwapPartyMember", partyIndex = p2, slot = 3, adventurerUid = theirs })
			for i, uid in Party.leadersToRestore(s, before) do
				expect(exec(s, { type = "SetPartyLeader", partyIndex = i, adventurerUid = uid }).ok).toBe(true)
			end
			expect(Party.leader(s, 1)).toBe(mine)
			expect(Party.leader(s, p2)).toBe(theirs)
		end)

		it(
			"D-266 リーダーを選んでいないパーティは、元に戻しても選んだことにしない",
			function()
				local s = Game.newState(master, 1, T0)
				local p2 = secondParty(s)
				local theirs = s.parties[p2].slots[1]
				local before = Party.chosenLeaders(s)
				exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = theirs })
				exec(s, { type = "SwapPartyMember", partyIndex = p2, slot = 1, adventurerUid = theirs })
				expect(next(Party.leadersToRestore(s, before))).toBe(nil)
				expect(Party.leader(s, p2)).toBe(theirs)
			end
		)

		it("D-463 どちらかのパーティが冒険に出ている間は入れ替えられない", function()
			local s = Game.newState(master, 1, T0)
			local p2 = secondParty(s)
			local incoming = s.parties[p2].slots[1]
			exec(s, { type = "Dispatch", partyIndex = p2, dungeonId = "dng_graveyard" })
			expect(exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = incoming }).error).toBe(
				"OTHER_PARTY_BUSY"
			)
			local s2 = Game.newState(master, 1, T0)
			local q = secondParty(s2)
			exec(s2, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			expect(
				exec(s2, { type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = s2.parties[q].slots[1] }).error
			).toBe("PARTY_BUSY")
		end)

		it(
			"D-463 控えの人・同じパーティの人には使わない（今までの SetPartySlot のまま）",
			function()
				local s = Game.newState(master, 1, T0)
				local free = hire(s, WEAK)
				expect(exec(s, { type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = free }).error).toBe(
					"NOT_IN_OTHER_PARTY"
				)
				expect(
					exec(
						s,
						{ type = "SwapPartyMember", partyIndex = 1, slot = 1, adventurerUid = s.parties[1].slots[2] }
					).error
				).toBe("NOT_IN_OTHER_PARTY")
			end
		)
	end)

	describe("D-463 ② おまかせ編成（Best Party）", function()
		it(
			"D-463 このパーティと控えの人から、自動装備後の攻撃力＋最大HP の強い順に4人を選ぶ",
			function()
				local s = Game.newState(master, 1, T0)
				local strong = hire(s, STRONG)
				local weakest = hire(s, WEAK)
				local r = exec(s, { type = "FormBestParty", partyIndex = 1 })
				expect(r.ok).toBe(true)
				expect(table.find(s.parties[1].slots, strong) ~= nil).toBe(true)
				expect(table.find(s.parties[1].slots, weakest)).toBe(nil)
			end
		)

		it(
			"D-463 最大HP の高い人ほど狙われやすい隊列（hitWeights の大きい順）に置く",
			function()
				local s = Game.newState(master, 1, T0)
				local strong = hire(s, STRONG)
				local slots = Formation.best(s, 1, master) :: { string }
				local w = master.K.hitWeights
				local top = 1
				for slot = 2, 4 do
					if w[slot] > w[top] then
						top = slot
					end
				end
				expect(slots[top]).toBe(strong)
			end
		)

		it("D-463 ほかのパーティの人は候補に入れない", function()
			local s = Game.newState(master, 1, T0)
			local p2 = secondParty(s)
			local other = s.parties[p2].slots[1]
			s.adventurers[other].baseStats = STRONG
			local slots = Formation.best(s, 1, master) :: { string }
			expect(table.find(slots, other)).toBe(nil)
			exec(s, { type = "FormBestParty", partyIndex = 1 })
			expect(s.parties[p2].slots[1]).toBe(other)
		end)

		it(
			"D-463 選んだあと自動装備もまとめて行い、変わらなければ NOTHING_TO_CHANGE",
			function()
				local s = Game.newState(master, 1, T0)
				local strong = hire(s, STRONG)
				local spare =
					Inventory.newEquipment(s, { baseId = "eq_wpn_sword", rarity = 6, grade = 3, itemLevel = 1 }).uid
				exec(s, { type = "FormBestParty", partyIndex = 1 })
				expect(s.equipment[spare].equippedBy ~= nil).toBe(true)
				expect(table.find(s.parties[1].slots, strong) ~= nil).toBe(true)
				expect(exec(s, { type = "FormBestParty", partyIndex = 1 }).error).toBe("NOTHING_TO_CHANGE")
			end
		)

		it("D-463 冒険に出ている間は使えない", function()
			local s = Game.newState(master, 1, T0)
			hire(s, STRONG)
			exec(s, { type = "Dispatch", partyIndex = 1, dungeonId = "dng_graveyard" })
			expect(exec(s, { type = "FormBestParty", partyIndex = 1 }).error).toBe("PARTY_BUSY")
		end)
	end)

	describe("D-495 パーティの役割", function()
		it("D-495 おまかせ編成は、控えに回復役がいれば必ず1人入れる", function()
			local s = Game.newState(master, 1, T0)
			for _, adv in s.adventurers do
				adv.jobId = "job_warrior"
				adv.baseStats = table.clone(STRONG)
			end
			hire(s, STRONG)
			hire(s, STRONG)
			local low = hire(s, WEAK, "job_priest")
			local high = hire(s, { str = 5, mag = 20, agi = 5, dex = 5, hp = 40 }, "job_priest")
			local slots = Formation.best(s, 1, master) :: { string }
			expect(table.find(slots, high) ~= nil).toBe(true)
			expect(table.find(slots, low)).toBe(nil)
		end)

		it("D-495 強い順の4人に回復役がいれば、そのまま選ぶ", function()
			local s = Game.newState(master, 1, T0)
			local healer = hire(s, STRONG, "job_priest")
			local spare = hire(s, WEAK, "job_priest")
			local slots = Formation.best(s, 1, master) :: { string }
			expect(table.find(slots, healer) ~= nil).toBe(true)
			expect(table.find(slots, spare)).toBe(nil)
		end)

		it("D-495 パーティにいない職業系統の人だけを「足りない役割」とする", function()
			local s = Game.newState(master, 1, T0)
			s.parties[1].slots = Party.newSlots()
			expect(Formation.fillsLine(s, 1, "job_priest", master)).toBe(false) -- 誰もいない
			local a = hire(s, WEAK, "job_thief")
			local b = hire(s, WEAK, "job_ninja")
			s.parties[1].slots[1], s.parties[1].slots[3] = a, b
			local lines = Formation.lineMembers(s, 1, master)
			expect(#lines.scout).toBe(2)
			expect(lines.support).toBe(nil)
			expect(Formation.fillsLine(s, 1, "job_priest", master)).toBe(true)
			expect(Formation.fillsLine(s, 1, "job_thief", master)).toBe(false)
		end)
	end)

	describe("D-463 命令の形", function()
		it("D-463 SwapPartyMember と FormBestParty を受け付ける", function()
			expect((Protocol.validateCommand({
				type = "SwapPartyMember",
				partyIndex = 1,
				slot = 2,
				adventurerUid = "adv_1",
			}))).toBe(true)
			expect((Protocol.validateCommand({ type = "FormBestParty", partyIndex = 1 }))).toBe(true)
		end)
	end)
end
