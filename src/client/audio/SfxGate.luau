--!strict
-- 効果音を鳴らしてよいかと、鳴らす速さ（音程）を決める（D-393。表は src/data/Sounds.luau）。
-- Roblox API を使わない純粋な処理（Lune でテストする）。鳴らすのは Sfx.luau。
--
--   local gate = SfxGate.new(sounds)
--   gate:asset(key)         鳴らす音のアセット（表にない鍵・まだ選んでいない音は nil）。same の鍵は、その鍵の音
--   gate:volume(key)        Sound.Volume（自分の volume。same の鍵は、その鍵の volume も掛ける）
--   gate:length(key)        頭だけ鳴らす秒（自分の length、なければ same の鍵の length）
--   gate:allow(key, now)    同じ音を gap 秒の中で続けて鳴らさない（鳴らすなら true を返して時刻を覚える）
--   gate:speed(key, r)      r は 0〜1 の乱数。speed（なければ 1）× (1 ± jitter) の速さ
--   gate:ducksMusic(key)    鳴っている間 BGM を下げる音か（自分の duckMusic。D-453）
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

-- same（別の鍵と同じ音）をたどった先の行。たどるのは1段だけ（検証で same の先に same を置かない）
local function source(self: any, key: string): any
	local r = row(self, key)
	if r and r.same then
		return row(self, r.same)
	end
	return r
end

function SfxGate.asset(self: any, key: string): string?
	local r = source(self, key)
	return if r then r.asset else nil
end

-- 音ごとの大きさ（Sound.Volume）。same の鍵は、その鍵の volume × 自分の volume
function SfxGate.volume(self: any, key: string): number
	local r = row(self, key)
	if r == nil then
		return 1
	end
	local v = r.volume or 1
	if r.same then
		v *= (row(self, r.same) or {}).volume or 1
	end
	return v
end

function SfxGate.length(self: any, key: string): number?
	local r = row(self, key)
	if r == nil then
		return nil
	end
	return r.length or (source(self, key) or {}).length
end

function SfxGate.ducksMusic(self: any, key: string): boolean
	local r = row(self, key)
	return r ~= nil and r.duckMusic == true and self:asset(key) ~= nil
end

function SfxGate.allow(self: any, key: string, now: number): boolean
	local r = row(self, key)
	if r == nil or self:asset(key) == nil then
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
	local x = row(self, key) or {}
	return (x.speed or 1) * (1 + (r * 2 - 1) * (x.jitter or 0))
end

function SfxGate.groupVolume(self: any, ratio: number): number
	return self.sounds.volume * math.clamp(ratio, 0, 1)
end

return SfxGate
