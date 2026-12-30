--!strict
-- HTTPS の呼び出し（tools/analytics）。Lune の net は自前の証明書の一覧しか見ず、間にプロキシが入る環境
-- （クラウド）で UnknownIssuer になるので、OS の証明書と CURL_CA_BUNDLE・HTTPS_PROXY を読む curl を呼ぶ。
-- 証明書の検証は切らない。キーは引数に出さない（ほかのプロセスから見える）ので、設定ごと標準入力で渡す。

local process = require("@lune/process")

local Http = {}

export type Response = { status: number, body: string } -- status 0 = つながらなかった（body は curl の理由）

-- -q：利用者の .curlrc を読まない（検証を切る設定を持ち込まない）。必ず最初に置く
Http.ARGS = { "-q", "--silent", "--show-error", "--config", "-" }
Http.MAX_SECONDS = 60

local function quote(s: string): string
	local escaped = string.gsub(s, '[\\"\r\n\t]', {
		["\\"] = "\\\\",
		['"'] = '\\"',
		["\r"] = "\\r",
		["\n"] = "\\n",
		["\t"] = "\\t",
	})
	return `"{escaped}"`
end

-- curl の設定（--config の書式）
function Http.config(method: string, url: string, headers: { [string]: string }, body: string?): string
	local lines = {
		`url = {quote(url)}`,
		`request = {quote(method)}`,
		`max-time = {Http.MAX_SECONDS}`,
		`write-out = {quote("\n%{http_code}")}`,
	}
	local names = {}
	for name in headers do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		table.insert(lines, `header = {quote(`{name}: {headers[name]}`)}`)
	end
	if body then
		table.insert(lines, `data-raw = {quote(body)}`)
	end
	return table.concat(lines, "\n") .. "\n"
end

-- curl の出力（本文の後ろの行に状態の番号）→ 答え
function Http.parse(ok: boolean, stdout: string, stderr: string): Response
	local body, status = string.match(stdout, "^(.*)\n(%d%d%d)$")
	if not ok or body == nil then
		return { status = 0, body = stderr }
	end
	return { status = tonumber(status) :: number, body = body }
end

function Http.request(method: string, url: string, headers: { [string]: string }, body: string?): Response
	local res = process.exec("curl", Http.ARGS, { stdio = { stdin = Http.config(method, url, headers, body) } })
	return Http.parse(res.ok, res.stdout, res.stderr)
end

return Http
