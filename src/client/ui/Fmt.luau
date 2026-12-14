--!strict
-- 文字の組み立て口（D-437）。Lune でもテストするモジュール（Replay・HallInfo など）は Roblox の Translator を使えないので、
-- ここを通して組み立てる。初めは英語のまま（string.format・{1} を埋めるだけ）で、ゲームでは Loc.init が表から引く関数に差し替える。

local Fmt = {}

-- string.format の代わり（Words の語なら表から引く：Loc.fmt）
Fmt.format = string.format :: (string, ...any) -> string

-- Key で引く（表にないときは英語の型 en の {1}{2} を埋める：Loc.key）
Fmt.key = function(_key: string, en: string, args: { string }?): string
	local a = args or {}
	return (string.gsub(en, "{(%d+)}", function(d: string)
		return a[tonumber(d) :: number]
	end))
end

-- 冒険者の名前（D-436 A案：Loc.name）
Fmt.name = function(name: string): string
	return name
end

-- 英語の Source で引く（Loc.src）。画面の決まった語はすべてここを通す（D-438：Roblox の自動翻訳は使わない）
Fmt.src = function(text: string): string
	return text
end

return Fmt
