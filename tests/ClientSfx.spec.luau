--!strict
-- 効果音の間引きと音程（D-393。src/client/audio/SfxGate）
local SfxGate = require("../src/client/audio/SfxGate")

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect
	local table_ = {
		volume = 0.5,
		sounds = {
			a = { asset = "rbxassetid://1", volume = 1, gap = 0.1, jitter = 0.05 },
			b = { asset = "rbxassetid://2", volume = 1, gap = 0, jitter = 0 },
			none = { volume = 1, gap = 0, jitter = 0 }, -- まだ選んでいない
			c = { asset = "rbxassetid://3", volume = 0.5, gap = 0, jitter = 0, length = 1.5 },
			jingle = { asset = "rbxassetid://4", volume = 1, gap = 0, jitter = 0, duckMusic = true },
			jingleNone = { volume = 1, gap = 0, jitter = 0, duckMusic = true }, -- まだ選んでいない
			alias = { same = "c", speed = 1.2, volume = 2, gap = 0, jitter = 0 },
			aliasNone = { same = "none", volume = 1, gap = 0, jitter = 0 },
		},
	}

	describe("D-453 ジングルの間は BGM を下げる", function()
		it(
			"D-453 duckMusic の音だけ BGM を下げる（まだ選んでいない音・表にない鍵は下げない）",
			function()
				local g = SfxGate.new(table_)
				expect(g:ducksMusic("jingle")).toBe(true)
				expect(g:ducksMusic("a")).toBe(false)
				expect(g:ducksMusic("jingleNone")).toBe(false)
				expect(g:ducksMusic("nothing")).toBe(false)
			end
		)
	end)

	describe("D-393 鳴らすかどうか", function()
		it("D-393 まだ選んでいない音・表にない鍵は鳴らさない", function()
			local g = SfxGate.new(table_)
			expect(g:allow("none", 0)).toBe(false)
			expect(g:allow("nothing", 0)).toBe(false)
			expect(g:asset("none")).toBe(nil)
		end)
		it("D-393 同じ音は gap 秒の中で続けて鳴らさない（別の音は鳴らす）", function()
			local g = SfxGate.new(table_)
			expect(g:allow("a", 1)).toBe(true)
			expect(g:allow("a", 1.05)).toBe(false)
			expect(g:allow("b", 1.05)).toBe(true)
			expect(g:allow("a", 1.11)).toBe(true)
		end)
	end)

	describe("D-393 同じ音（same）", function()
		it("D-393 same の鍵は、その鍵の音と長さを使い、音量は掛け合わせる", function()
			local g = SfxGate.new(table_)
			expect(g:asset("alias")).toBe("rbxassetid://3")
			expect(g:length("alias")).toBe(1.5)
			expect(g:volume("alias")).toBe(1)
			expect(g:volume("c")).toBe(0.5)
		end)
		it("D-393 same の鍵は speed の速さで鳴らす（段ごとに高くする）", function()
			local g = SfxGate.new(table_)
			expect(g:speed("alias", 0.5)).toBe(1.2)
		end)
		it("D-393 same の先がまだ選んでいない音なら鳴らさない", function()
			local g = SfxGate.new(table_)
			expect(g:allow("aliasNone", 0)).toBe(false)
			expect(g:allow("alias", 0)).toBe(true)
		end)
	end)

	describe("D-393 音程と音量", function()
		it("D-393 音程は 1 ± jitter の中でばらす", function()
			local g = SfxGate.new(table_)
			expect(g:speed("a", 0)).toBe(0.95)
			expect(g:speed("a", 1)).toBe(1.05)
			expect(g:speed("b", 0.3)).toBe(1)
		end)
		it("D-393 SoundGroup の大きさは設定の効果音の音量 × 表の音量", function()
			local g = SfxGate.new(table_)
			expect(g:groupVolume(1)).toBe(0.5)
			expect(g:groupVolume(0.5)).toBe(0.25)
			expect(g:groupVolume(2)).toBe(0.5)
		end)
	end)
end
