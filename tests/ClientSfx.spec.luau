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
		},
	}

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
