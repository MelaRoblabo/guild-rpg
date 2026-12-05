--!strict
-- どの BGM を流すかを決める（D-392。表は src/data/Music.luau）。Roblox API を使わない純粋な処理（Lune でテストする）。
-- 鳴らすのは Music.luau。ここは「今流すべき曲」と「頭から流すか（続きからか）」を返すだけ。
--
--   local plan = MusicPlan.new(music, pick)   pick(n) は 1〜n の番号を返す（ランダム。テストでは決まった番号）
--   plan:step({ inGuild, raid, merchant, ended }) → { track, fromStart }
--     inGuild   ギルドの画面が開いているか
--     raid      地図に出ているレイドボスの時間帯の番号（なければ nil）
--     merchant  地図に出ている旅の商人の時間帯の番号（なければ nil）
--     ended     いま終わった曲の id（なければ nil）
--
-- 決まり：
--   - 新しいレイドボス・商人が現れたら、その曲を1回流す（終わったら main へ）。現れたときギルドを開いていたら、閉じたときに
--     まだ地図にいれば流す。両方なら先にレイド。流し始めたら「流した」とする（途中でギルドを開いて戻っても、もう一度は流さない）
--   - ギルドを開いている間はギルドの曲（終わったら頭からもう一度）
--   - それ以外は main。終わるたびにランダムに次の曲。ギルドやイベントの曲のあとに戻るときは、止めた main の続きから

local MusicPlan = {}
MusicPlan.__index = MusicPlan

export type Input = { inGuild: boolean, raid: number?, merchant: number?, ended: string? }
export type Output = { track: string, fromStart: boolean }

function MusicPlan.new(music: any, pick: (number) -> number)
	local self = setmetatable({}, MusicPlan)
	self.music = music
	self.pick = pick
	self.current = nil :: string?
	self.mainTrack = music.main[pick(#music.main)] :: string
	self.seen = { raid = nil :: number?, merchant = nil :: number? } -- 最後に見た時間帯
	self.pending = { raid = nil :: number?, merchant = nil :: number? } -- まだ流していない現れ
	self.event = nil :: string? -- いま流しているイベントの曲（raid・merchant）
	return self
end

local function decide(self: any, input: Input): (string, boolean)
	local m = self.music
	-- 新しい現れを覚える
	for _, kind in { "raid", "merchant" } do
		local slot = (input :: any)[kind]
		if slot ~= nil and slot ~= self.seen[kind] then
			self.pending[kind] = slot
		end
		self.seen[kind] = slot
		-- 地図から去ったら、流していない分は捨てる
		if slot == nil then
			self.pending[kind] = nil
		end
	end
	-- 曲が終わった
	if input.ended ~= nil then
		if self.event ~= nil and input.ended == m[self.event] then
			self.event = nil
		elseif input.ended == self.mainTrack then
			self.mainTrack = m.main[self.pick(#m.main)]
			if
				not input.inGuild
				and self.event == nil
				and self.pending.raid == nil
				and self.pending.merchant == nil
			then
				return self.mainTrack, true
			end
		elseif input.ended == m.guild and input.inGuild then
			return m.guild, true
		end
	end
	if input.inGuild then
		self.event = nil -- 流し始めたイベントの曲は「流した」とする（戻ってもう一度は流さない）
		return m.guild, self.current ~= m.guild
	end
	-- イベントの曲を流している間は、それを最後まで
	if self.event ~= nil then
		return m[self.event], false
	end
	for _, kind in { "raid", "merchant" } do
		if self.pending[kind] ~= nil then
			self.pending[kind] = nil
			self.event = kind
			return m[kind], true
		end
	end
	return self.mainTrack, false
end

function MusicPlan.step(self: any, input: Input): Output
	local track, fromStart = decide(self, input)
	-- ギルド・イベントの曲は、別の曲から入るときはいつも頭から
	if track ~= self.current and track ~= self.mainTrack then
		fromStart = true
	end
	self.current = track
	return { track = track, fromStart = fromStart }
end

return MusicPlan
