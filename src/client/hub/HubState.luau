--!strict
-- メイン画面とその上の面（パーティの面・ダンジョンの面）が共有する状態と計算。

local Expedition = require("@game/ReplicatedStorage/Core/Expedition")
local Game = require("@game/ReplicatedStorage/Core/Game")
local PartyStatus = require("./PartyStatus")
local Session = require("../Session")
local master = require("../Master")
local Fmt = require("../ui/Fmt")

local HubState = {}

-- 選んでいるパーティ（カメラが追う：D-212）
HubState.selected = nil :: number?
HubState.following = false

-- 全員が冒険中に雇った人（D-265 ②）。パーティに入れるか、帰還後の誘導で Edit Party を開くまで残す。
-- マップのギルドの建物に NEW の顔を付け、帰ってきたパーティの馬車 → Edit Party を一度だけ光らせる。
-- 保存はしない（この接続の間だけ）
HubState.newcomers = {} :: { [string]: boolean }
-- 転職で倉庫へ移った装備の数（D-452）。メイン画面に戻ったら、倉庫のボタンがこの数だけ点滅して 0 に戻す
HubState.warehouseBlinks = 0
HubState.guildPoint = nil :: (() -> Vector2?)? -- 画面の上のギルドの位置（雇った人のカード・宝箱が飛ぶ：3D マップ D-270）

-- メイン画面の所持金・宝箱の数を止めておく（獲得の演出：D-356）。受け取った結果は先に届くが、
-- 物が飛んで着いた瞬間に数え上がるように、着くまでは前の数のまま見せる。release で止めるのをやめて数え上がる
HubState.held = { gold = false, chests = false } :: { [string]: boolean }
HubState.onRelease = nil :: ((key: string) -> ())? -- メイン画面が入れる
-- 留守の間に増えた分（ログインのまとめ：S-01）。持っている数からこれだけ引いた数を、着くまで見せる
HubState.heldBack = {} :: { [string]: number }
HubState.onHold = nil :: ((key: string) -> ())? -- メイン画面が入れる（引いた数をすぐ見せる）
function HubState.hold(key: string)
	HubState.held[key] = true
end
-- 既に持っている数に入っている分を、着くまで引いて見せる（ログインでは留守の報酬がもう入っている）
function HubState.holdBack(key: string, amount: number)
	HubState.held[key] = true
	HubState.heldBack[key] = amount
	if HubState.onHold then
		HubState.onHold(key)
	end
end
function HubState.release(key: string)
	if HubState.held[key] then
		HubState.held[key] = false
		HubState.heldBack[key] = nil
		if HubState.onRelease then
			HubState.onRelease(key)
		end
	end
end

-- まだどのパーティにも入っていない、全員が冒険中に雇った人
function HubState.pendingNewcomers(view: any): { string }
	local out = {}
	for uid in HubState.newcomers do
		local inParty = false
		for _, p in (view and view.parties) or {} do
			if table.find(p.slots, uid) then
				inParty = true
			end
		end
		if view == nil or view.adventurers[uid] == nil or inParty then
			HubState.newcomers[uid] = nil
		else
			table.insert(out, uid)
		end
	end
	table.sort(out)
	return out
end

function HubState.dungeonIndex(id: string?): number?
	if id == nil then
		return nil
	end
	for i, d in master.dungeonList do
		if d.id == id then
			return i
		end
	end
	return nil
end

-- 解放済みで一番浅いダンジョン（行き先のない Go の行き先：D-244 ②）
function HubState.firstUnlocked(view: any): string?
	for _, d in master.dungeonList do
		if view.unlockedDungeons and view.unlockedDungeons[d.id] then
			return d.id
		end
	end
	return nil
end

-- そのパーティの状態（今何をしているか・ピンチ：D-212）
function HubState.status(view: any, partyIndex: number): PartyStatus.Status
	local e = Game.query.expeditionOf(view, partyIndex)
	local maxHp = {}
	local ok, snaps = pcall(Game.query.partySnapshots, view, partyIndex, master)
	if ok and type(snaps) == "table" then
		for i, s in snaps do
			maxHp[i] = s.maxHp or 0
		end
	end
	return PartyStatus.compute(e, Session.now(), Expedition.progressAt, maxHp, master.K.pinchHpRatio)
end

-- パーティに転生の途中の人がいるか（出発できない：Game.Dispatch の ADVENTURER_IN_REBIRTH）
function HubState.inRebirth(view: any, partyIndex: number): boolean
	local r = view and view.rebirthSession
	local p = view and view.parties and view.parties[partyIndex]
	return r ~= nil and p ~= nil and table.find(p.slots, r.adventurerUid) ~= nil
end

-- 残り時間の表示（分:秒。1時間以上は 時:分:秒）
function HubState.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s // 60) % 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

-- 3桁ごとのカンマ
function HubState.formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local sign = ""
	if string.sub(s, 1, 1) == "-" then
		sign, s = "-", string.sub(s, 2)
	end
	local out = ""
	while #s > 3 do
		out = "," .. string.sub(s, -3) .. out
		s = string.sub(s, 1, -4)
	end
	return sign .. s .. out
end

-- 狭い所（開封の画面のマスなど）に入れる短い書き方：9,999 まではそのまま、それより大きいと 12.3K・123K・1.2M
function HubState.formatShort(n: number): string
	local a = math.abs(n)
	local sign = if n < 0 then "-" else ""
	if a < 10000 then
		return HubState.formatNumber(n)
	elseif a < 100000 then
		return sign .. Fmt.key("UI.HubState.thousands", "{1}K", { string.format("%.1f", math.floor(a / 100) / 10) })
	elseif a < 1000000 then
		return sign .. Fmt.key("UI.HubState.thousands", "{1}K", { string.format("%d", math.floor(a / 1000)) })
	end
	return sign .. Fmt.key("UI.HubState.millions", "{1}M", { string.format("%.1f", math.floor(a / 100000) / 10) })
end

return HubState
