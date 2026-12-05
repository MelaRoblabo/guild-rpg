--!strict
-- A/B テストの値の上書き（D-389。MA-4、src/core/Overrides）
-- 一覧に載せた値だけを範囲の中で上書きし、マスターデータを作り直す。core は ConfigService を呼ばない（値を読む関数を受け取る）

local Game = require("../src/core/Game")
local MasterData = require("../src/core/MasterData")
local Overrides = require("../src/core/Overrides")
local Fixtures = require("./helpers/Fixtures")

local T0 = 1_800_000_000

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local ENTRY = { config = "hire_cost", path = "Constants.hireCost", min = 300, max = 1200, integer = true }
	local master = Fixtures.master(function(d)
		d.Analytics.overrides = { ENTRY }
	end)
	local list = master.analytics.overrides

	local function hasError(mutate: (any) -> (), prefix: string): boolean
		local raw = Fixtures.clone(master.raw)
		mutate(raw)
		for _, i in MasterData.validate(raw) do
			if i.level == "error" and string.sub(i.path, 1, #prefix) == prefix then
				return true
			end
		end
		return false
	end

	describe("D-389 上書きできる値の一覧", function()
		it("D-389 今の一覧（空）は検証を通り、例の1行も通る", function()
			expect(#Fixtures.master().analytics.overrides).toBe(0)
			for _, i in MasterData.validate(master.raw) do
				expect(string.find(i.path, "^Analytics%.overrides") == nil).toBe(true)
			end
		end)
		it("D-389 場所に数がない・今の値が範囲の外・キーの重複は止まる", function()
			expect(hasError(function(raw)
				raw.Analytics.overrides[1].path = "Constants.noSuchValue"
			end, "Analytics.overrides")).toBe(true)
			expect(hasError(function(raw)
				raw.Analytics.overrides[1].max = 500 -- 今の 600 が範囲の外
			end, "Analytics.overrides")).toBe(true)
			expect(hasError(function(raw)
				table.insert(raw.Analytics.overrides, table.clone(ENTRY))
			end, "Analytics.overrides")).toBe(true)
		end)
	end)

	describe("D-389 値を読む", function()
		it(
			"D-389 範囲の中の数だけを使う（範囲の外・型の違い・整数でない・テストなしは使わない）",
			function()
				local function got(v: any): number?
					return Overrides.resolve(list, function()
						return v
					end).hire_cost
				end
				expect(got(900)).toBe(900)
				expect(got(1500)).toBe(nil)
				expect(got(100)).toBe(nil)
				expect(got("900")).toBe(nil)
				expect(got(900.5)).toBe(nil)
				expect(got(nil)).toBe(nil)
			end
		)
		it("D-389 一覧にないキーは読まない", function()
			local asked = {}
			Overrides.resolve(list, function(k)
				table.insert(asked, k)
				return nil
			end)
			expect(#asked).toBe(1)
			expect(asked[1]).toBe("hire_cost")
		end)
	end)

	describe("D-389 マスターデータを作り直す", function()
		it("D-389 上書きした値が core に届き、元のマスターデータは変わらない", function()
			local m = Overrides.master(master.raw, { hire_cost = 900 }, list)
			expect(m and m.K.hireCost).toBe(900)
			expect(master.K.hireCost).toBe(600)
			-- core はマスターデータを ctx で受け取るだけ（雇用の費用が上書きの値になる）
			local s = Game.newState(master, 1, T0)
			s.gold = 1000
			local r = Game.execute(s, { type = "HireStart" }, { now = T0, master = m, online = true })
			expect(r.ok).toBe(true)
			expect(s.gold).toBe(100)
		end)
		it("D-389 値がなければ作り直さない", function()
			expect(Overrides.master(master.raw, {}, list)).toBe(nil)
		end)
		it("D-389 端末用：作り直したものを今の表に書き写し、表の同一性を保つ", function()
			local old = Fixtures.master(function(d)
				d.Analytics.overrides = { ENTRY }
			end)
			local K = old.K
			local rebuilt = Overrides.master(old.raw, { hire_cost = 450 }, list)
			Overrides.sync(old, rebuilt)
			expect(K.hireCost).toBe(450)
			expect(old.K).toBe(K)
		end)
	end)
end
