--!strict
-- 効果音を鳴らしてよいかと、鳴らす速さ（音程）を決める（D-393。表は src/data/Sounds.luau）。
-- Roblox API を使わない純粋な処理（Lune でテストする）。鳴らすのは Sfx.luau。
--
--   local gate = SfxGate.new(sounds)
--   gate:asset(key)         鳴らす音のアセット（表にない鍵・まだ選んでいない音は nil）
--   gate:allow(key, now)    同じ音を gap 秒の中で続けて鳴らさない（鳴らすなら true を返して時刻を覚える）
--   gate:speed(key, r)      r は 0〜1 の乱数。1 ± jitter の速さ
--   gate:groupVolume(ratio) SoundGroup「SE」の大きさ＝設定の効果音の音量（0〜1）× 表の音量（音ごとの大きさは Sound.Volume）

local SfxGate = {}
SfxGate.__index = SfxGate

function SfxGate.new(sounds: any)
	local self = setmetatable({}, SfxGate)
	self.sounds = sounds
	self.last = {} :: { [string]: number }
	return self
end

local function row(self: any, key: string): any
	return self.sounds.sounds[key]
end

function SfxGate.asset(self: any, key: string): string?
	local r = row(self, key)
	return if r then r.asset else nil
end

function SfxGate.allow(self: any, key: string, now: number): boolean
	local r = row(self, key)
	if r == nil or r.asset == nil then
		return false
	end
	local last = self.last[key]
	if last ~= nil and now - last < (r.gap or 0) then
		return false
	end
	self.last[key] = now
	return true
end

function SfxGate.speed(self: any, key: string, r: number): number
	local j = (row(self, key) or {}).jitter or 0
	return 1 + (r * 2 - 1) * j
end

function SfxGate.groupVolume(self: any, ratio: number): number
	return self.sounds.volume * math.clamp(ratio, 0, 1)
end

return SfxGate
