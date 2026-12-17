--!strict
-- お気に入り登録・コミュニティ参加を勧める（D-462）：お気に入りを聞く時と回数、コミュニティの入口を出す回数、
-- 参加のお礼（1人1回・参加はサーバーが確かめる）、状態の要約、セーブの移行、マスターデータの検証
local Engage = require("../src/core/Engage")
local Game = require("../src/core/Game")
local MasterData = require("../src/core/MasterData")
local Migration = require("../src/core/Migration")
local Protocol = require("../src/core/Protocol")
local Tutorial = require("../src/core/Tutorial")
local Data = require("../src/data")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1767225600 -- 2026-01-01 00:00 UTC
local TICKET = "itm_slot_ticket"

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local master = Fixtures.master()
	local E = master.engage

	local function newState(): any
		return Game.newState(master, 1, T0)
	end
	local function exec(s: any, cmd: any, inCommunity: boolean?): any
		return Game.execute(s, cmd, { now = T0, master = master, online = true, inCommunity = inCommunity })
	end
	local function returns(s: any, n: number)
		for _ = 1, n do
			Engage.onReturn(s, master)
		end
	end

	describe("D-462 お気に入りを聞く時", function()
		it(
			"D-462 チュートリアルのあとのオンラインの帰還が favoriteReturns 回に届いたら聞く",
			function()
				local s = newState()
				returns(s, E.favoriteReturns - 1)
				expect(Engage.favoriteDue(s, master)).toBe(false)
				returns(s, 1)
				expect(Engage.favoriteDue(s, master)).toBe(true)
			end
		)

		it("D-462 チュートリアル中の帰還は数えず、聞かない", function()
			local s = Game.newState(master, 1, T0, { tutorial = true })
			expect(s.tutorial.done).toBe(false)
			returns(s, E.favoriteReturns + 2)
			expect(s.engage.returns).toBe(0)
			s.tutorial = Tutorial.doneState()
			expect(Engage.favoriteDue(s, master)).toBe(false)
		end)

		it("D-462 Later のあとは同じ接続では聞かず、次の接続でもう1回だけ聞く", function()
			local s = newState()
			Engage.onLogin(s)
			returns(s, E.favoriteReturns)
			expect(exec(s, { type = "MarkFavorite" }).ok).toBe(true)
			expect(Engage.favoriteDue(s, master)).toBe(false)
			expect(exec(s, { type = "MarkFavorite" }).error).toBe("NOT_DUE")
			Engage.onLogin(s) -- 次の接続
			expect(Engage.favoriteDue(s, master)).toBe(E.favoriteAsks >= 2)
			for _ = 2, E.favoriteAsks do
				expect(exec(s, { type = "MarkFavorite" }).ok).toBe(true)
				Engage.onLogin(s)
			end
			expect(Engage.favoriteDue(s, master)).toBe(false) -- 上限まで聞いたら、もう聞かない
		end)
	end)

	describe("D-462 コミュニティの入口（転生の比べる画面）", function()
		it("D-462 転生の途中だけ出し、転生ごとに1回と数えて communityAsks 回まで", function()
			local s = newState()
			expect(Engage.communityOffer(s, master)).toBe(false) -- 転生の途中でない
			s.rebirthSession = {}
			s.stats.rebirths = 0
			expect(Engage.communityOffer(s, master)).toBe(true)
			expect(exec(s, { type = "MarkCommunity" }).ok).toBe(true)
			expect(exec(s, { type = "MarkCommunity" }).ok).toBe(true) -- 同じ転生の中では数えない
			expect(s.engage.communityShown).toBe(1)
			for i = 1, E.communityAsks - 1 do
				s.stats.rebirths = i
				expect(exec(s, { type = "MarkCommunity" }).ok).toBe(true)
			end
			expect(s.engage.communityShown).toBe(E.communityAsks)
			expect(Engage.communityOffer(s, master)).toBe(true) -- 最後に出した転生の中ではまだ出す
			s.stats.rebirths = E.communityAsks
			expect(Engage.communityOffer(s, master)).toBe(false)
			expect(exec(s, { type = "MarkCommunity" }).error).toBe("NOT_DUE")
		end)
	end)

	describe("D-462 コミュニティ参加のお礼", function()
		it("D-462 参加していればお礼を1回だけ渡す", function()
			local s = newState()
			local before = s.items[TICKET] or 0
			local r = exec(s, { type = "ClaimCommunity" }, true)
			expect(r.ok).toBe(true)
			expect(r.events[1].type).toBe("CommunityRewarded")
			expect(s.items[TICKET]).toBe(before + E.communityReward[TICKET])
			expect(exec(s, { type = "ClaimCommunity" }, true).error).toBe("ALREADY_CLAIMED")
			expect(s.items[TICKET]).toBe(before + E.communityReward[TICKET])
		end)

		it("D-462 参加していない（確かめられない）ときは渡さない", function()
			local s = newState()
			expect(exec(s, { type = "ClaimCommunity" }, false).error).toBe("NOT_MEMBER")
			expect(exec(s, { type = "ClaimCommunity" }).error).toBe("NOT_MEMBER") -- サーバーが確かめていない
			expect(Engage.communityClaimable(s)).toBe(true)
		end)

		it("D-462 お礼を受け取ったら、転生の入口は出さない", function()
			local s = newState()
			s.rebirthSession = {}
			exec(s, { type = "ClaimCommunity" }, true)
			expect(Engage.communityOffer(s, master)).toBe(false)
		end)
	end)

	describe("D-462 通信と要約", function()
		it("D-462 3つの命令は端末から送れる。参加の有無は命令では受け取らない", function()
			expect((Protocol.validateCommand({ type = "MarkFavorite" }))).toBe(true)
			expect((Protocol.validateCommand({ type = "MarkCommunity" }))).toBe(true)
			expect((Protocol.validateCommand({ type = "ClaimCommunity" }))).toBe(true)
			expect((Protocol.validateCommand({ type = "ClaimCommunity", inCommunity = true }))).toBe(false)
		end)

		it(
			"D-462 要約は聞く時・入口・受け取れるかだけを送り、数えている中身は送らない",
			function()
				local s = newState()
				returns(s, E.favoriteReturns)
				local v = Protocol.view(s, master)
				expect(v.engage.favoriteDue).toBe(true)
				expect(v.engage.communityOffer).toBe(false)
				expect(v.engage.communityClaimable).toBe(true)
				expect(v.engage.returns).toBe(nil)
			end
		)
	end)

	describe("D-462 セーブの移行とマスターデータ", function()
		it("D-462 v27 のセーブに記録を足す（今までの分は0から）", function()
			local s = newState()
			s.engage = nil
			s.version = 27
			Migration.migrate(s, master)
			expect(s.version).toBe(Migration.CURRENT)
			expect(s.engage.returns).toBe(0)
			expect(s.engage.communityRewarded).toBe(false)
		end)

		it("D-462 お礼のアイテムが表にないと検証で止める", function()
			local d = Fixtures.clone(Data)
			d.Engage.communityReward = { itm_nothing = 5 }
			local ok, err = pcall(MasterData.load, d)
			expect(ok).toBe(false)
			expect(string.find(tostring(err), "Engage.communityReward", 1, true) ~= nil).toBe(true)
		end)
	end)
end
