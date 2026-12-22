"""バランスの実験室（docs/system/09_cli_sim_autoplay.md §5）

計測の中身は Lune（tools/balance/worker・simworker）が本物のゲームのコードで行う。この Python は、
PC に負担をかけない回し方・結果の使い回し・案どうしの比較・画面作りだけを受け持つ（標準ライブラリだけ）。

  python tools/balance/lab.py run                                  ふだんの確認（standard）
  python tools/balance/lab.py run --preset start                   序盤だけ（1分ほど）
  python tools/balance/lab.py run --name 案1 --set Constants.hireCost=200 --vs 現行
  python tools/balance/lab.py compare 現行 案1                      保存した実行を並べる（回さない）
  python tools/balance/lab.py list                                 保存した実行の一覧
  python tools/balance/lab.py stop                                 回っている計測を止める（済んだ分は残る）

結果：out/lab/runs/<名前>.json と、画面 out/lab/report.html。
"""

import argparse
import ctypes
import hashlib
import json
import math
import os
import re
import shutil
import statistics
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "out" / "lab"
CACHE = OUT / "cache"
RUNS = OUT / "runs"
STOP = OUT / "STOP"
REPORT = OUT / "report.html"
TEMPLATE = Path(__file__).with_name("lab_report.html")
DAY = 86400

# 回し方の設定（ゲームの数値でも目標でもない） ---------------------------------------
# 型の名前の後ろの +great は、大型ダンジョンと転職もするボット。+friend は友達が1人いる想定
PRESETS = {
    "start": {"seeds": 5, "scenarios": ["player"]},
    "quick": {"seeds": 2, "scenarios": ["player", "core"]},
    "standard": {"seeds": 3, "scenarios": ["player", "light", "core", "heavy"]},
    "full": {"seeds": 5, "scenarios": ["player", "light", "core", "heavy", "core+friend", "core+great", "heavy+great"]},
}
# 回す日数。目標の1.5倍＋更新が静かになったと分かるまでの7日（tools/balance/Settings.luau と同じ考え方）
DAYS = {"player": 1, "light": 148, "core": 52, "heavy": 22}
# 1回にかかる秒の目安（重い順に始めるためと、最初の見積もりだけに使う。回すたびに実測で置き換える）
COST = {"player": 25, "light": 115, "core": 155, "heavy": 245, "core+great": 200, "heavy+great": 300, "sim": 5}

CPU = os.cpu_count() or 4
JOBS_IN_USE = max(1, CPU // 6)  # PC を使っている間に並べる数
JOBS_AWAY = max(1, CPU // 2)  # 離れている間に並べる数
AWAY_SECONDS = 180  # 入力がこの秒数なければ「離れている」とみなす
MIN_FREE_GB = 4  # 空きメモリがこれより少なければ新しく始めない
TIMEOUT_SECONDS = 1800  # 1回がこれを超えたら止めて、1度だけやり直す

# 結果に影響しないファイル（音・画像・訳・目標）は、変わっても回し直さない
IGNORED_DATA = {
    "Sounds.luau", "Music.luau", "Images.luau", "LocAliases.luau", "LocSources.luau",
    "BalanceTargets.luau", "ExperienceScores.luau", "AnalyticsReport.luau", "Analytics.luau",
}
WORKER_FILES = ["worker", "simworker", "Record", "Progress", "Experience", "Metrics", "SimMetrics", "Settings", "Overrides"]


def fail(message):
    sys.exit(message)


# PC の様子（Windows） ------------------------------------------------------------

def idle_seconds():
    if os.name != "nt":
        return 0

    class Info(ctypes.Structure):
        _fields_ = [("size", ctypes.c_uint), ("time", ctypes.c_uint)]

    info = Info(ctypes.sizeof(Info), 0)
    if not ctypes.windll.user32.GetLastInputInfo(ctypes.byref(info)):
        return 0
    return ((ctypes.windll.kernel32.GetTickCount() - info.time) & 0xFFFFFFFF) / 1000


def free_gb():
    if os.name != "nt":
        return 999

    class Memory(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [
            (n, ctypes.c_ulonglong) for n in ("total", "avail", "pt", "pa", "vt", "va", "ext")
        ]

    m = Memory()
    m.length = ctypes.sizeof(Memory)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m.avail / 2**30


def slots(mode):
    if mode == "gentle":
        return JOBS_IN_USE
    if mode == "fast":
        return JOBS_AWAY
    return JOBS_AWAY if idle_seconds() >= AWAY_SECONDS else JOBS_IN_USE


# 仕事と使い回し --------------------------------------------------------------------

def lune_path():
    found = shutil.which("lune") or str(Path.home() / ".rokit" / "bin" / "lune.exe")
    if not Path(found).exists():
        fail("lune が見つからない（rokit install で入れる）")
    return found


def code_hash():
    files = list((ROOT / "src" / "core").rglob("*.luau"))
    files += [p for p in (ROOT / "src" / "data").rglob("*.luau") if p.name not in IGNORED_DATA]
    files += list((ROOT / "tools" / "autoplay").rglob("*.luau")) + list((ROOT / "tools" / "sim").rglob("*.luau"))
    files += [ROOT / "tools" / "balance" / f"{n}.luau" for n in WORKER_FILES]
    h = hashlib.sha256()
    for p in sorted(files):
        h.update(p.relative_to(ROOT).as_posix().encode())
        h.update(p.read_bytes().replace(b"\r\n", b"\n"))
    return h.hexdigest()


def make_jobs(scenarios, seeds, sets, days, code):
    jobs = []
    specs = [("sim", 1)] + [(s, seed) for s in scenarios for seed in range(1, seeds + 1)]
    for scenario, seed in specs:
        profile, *flags = scenario.split("+")
        n = days or DAYS.get(profile, 45)
        args = []
        if scenario != "sim":
            args = ["--profile", profile, "--seed", str(seed), "--days", str(n), "--metrics", "all",
                    "--friends", "1" if "friend" in flags else "0", "--great", "yes" if "great" in flags else "no"]
        for s in sets:
            args += ["--set", s]
        key = hashlib.sha256(json.dumps([code, scenario, args]).encode()).hexdigest()[:24]
        jobs.append({"scenario": scenario, "seed": seed, "days": n, "args": args, "key": key, "tries": 0})
    return jobs


def cached(job):
    return CACHE / f"{job['key']}.json"


def start(job, lune):
    tmp = CACHE / f"{job['key']}.part.json"
    rec = CACHE / f"{job['key']}.rec.json"
    job["tmp"], job["rec"], job["log"] = tmp, rec, CACHE / f"{job['key']}.log"
    if job["scenario"] == "sim":
        cmd = [lune, "run", "tools/balance/simworker", "--", "--out", str(tmp)]
    else:
        cmd = [lune, "run", "tools/balance/worker", "--", "--out", str(tmp), "--record", str(rec)]
    # 優先度「低」：ほかのアプリが CPU を使うときは、いつもそちらが先になる（子のプロセスにも引き継がれる）
    flags = subprocess.IDLE_PRIORITY_CLASS | subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    job["started"] = time.time()
    job["tries"] += 1
    with open(job["log"], "w", encoding="utf-8") as log:
        job["proc"] = subprocess.Popen(cmd + job["args"], cwd=ROOT, stdout=log, stderr=log, creationflags=flags)


def kill(job):
    if os.name == "nt":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(job["proc"].pid)], capture_output=True)
    else:
        job["proc"].kill()
    job["proc"].wait()


def collect(job):
    data = json.loads(job["tmp"].read_text(encoding="utf-8"))
    if job["scenario"] == "sim":
        result = {"sim": data}
    else:
        rec = json.loads(job["rec"].read_text(encoding="utf-8"))
        result = {"metrics": data["metrics"], "marks": rec["marks"], "dungeons": rec["dungeonCount"], "days": rec["days"]}
    result["elapsed"] = round(time.time() - job["started"], 1)
    done = CACHE / f"{job['key']}.done"
    done.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
    done.replace(cached(job))  # 書き終えたものだけを結果として扱う
    for p in (job["tmp"], job["rec"], job["log"]):
        p.unlink(missing_ok=True)


def cost(job):
    return COST.get(job["scenario"], COST.get(job["scenario"].split("+")[0], 120))


def run_jobs(jobs, mode):
    CACHE.mkdir(parents=True, exist_ok=True)
    waiting = sorted((j for j in jobs if not cached(j).exists()), key=lambda j: (j["scenario"] != "sim", -cost(j)))  # 軽い sim を最初に回し、--set の間違いにすぐ気づく
    reused = len(jobs) - len(waiting)
    total = len(waiting)
    if reused:
        print(f"前の結果を使い回す：{reused}回")
    if total and STOP.with_name("BUSY").exists() and time.time() - STOP.with_name("BUSY").stat().st_mtime < 30:
        fail("ほかの計測が回っている。終わってから回す（止めるなら stop）")
    if total:
        work = sum(cost(j) for j in waiting)
        n = slots(mode)
        minutes = max(work / n, max(cost(j) for j in waiting)) / 60
        print(f"これから回す：{total}回。約{max(1, round(minutes))}分の見込み（いま{n}本ずつ、優先度は「低」）", flush=True)
    STOP.unlink(missing_ok=True)
    lune = lune_path()
    running, errors, done, stopped = [], [], 0, False
    try:
        while waiting or running:
            if STOP.exists():
                stopped = True
                break
            STOP.with_name("BUSY").touch()  # 回っている印。30秒より古ければ残骸とみなす
            limit = slots(mode)
            while waiting and len(running) < limit and (not running or free_gb() >= MIN_FREE_GB):
                job = waiting.pop(0)
                start(job, lune)
                running.append(job)
            time.sleep(0.5)
            for job in list(running):
                late = time.time() - job["started"] > TIMEOUT_SECONDS
                if job["proc"].poll() is None and not late:
                    continue
                if late:
                    kill(job)
                running.remove(job)
                if not late and job["proc"].returncode == 0 and job["tmp"].exists():
                    collect(job)
                    done += 1
                    print(f"  {done}/{total} {job['scenario']} seed{job['seed']}（{time.time() - job['started']:.0f}秒）", flush=True)
                elif late and job["tries"] < 2:
                    waiting.append(job)
                else:
                    text = job["log"].read_text(encoding="utf-8", errors="replace")[-1500:]
                    waiting.clear()  # 1つ失敗したら新しく始めない
                    errors.append(f"{job['scenario']} seed{job['seed']}：{'時間切れ' if late else text}")
    except KeyboardInterrupt:
        stopped = True
    finally:
        for job in running:
            if job["proc"].poll() is None:
                kill(job)
        STOP.with_name("BUSY").unlink(missing_ok=True)
    if stopped:
        STOP.unlink(missing_ok=True)
        fail(f"止めた。済んだ {done}回は残っているので、同じ命令で続きから回せる")
    if errors:
        fail("失敗した計測がある：\n" + "\n".join(errors))


# まとめ --------------------------------------------------------------------------

def git(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    return r.stdout.strip() if r.returncode == 0 else "?"


def judge(groups, sim):
    source, target = CACHE / "judge.in", CACHE / "judge.out"
    source.write_text(json.dumps({"groups": groups, "sim": sim}), encoding="utf-8")
    r = subprocess.run([lune_path(), "run", "tools/balance/labjudge", "--", "--in", str(source), "--out", str(target)],
                       cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60)
    if r.returncode != 0:
        fail("判定に失敗：" + r.stderr)
    return json.loads(target.read_text(encoding="utf-8"))


def stat(values, expected=None):
    """seed ごとの値 → 中央値・最小・最大・標準誤差・届いた数"""
    values = [v for v in values if isinstance(v, (int, float))]
    out = {"n": len(values), "of": expected or len(values)}
    if values:
        out.update(mid=statistics.median(values), min=min(values), max=max(values), mean=statistics.fmean(values))
        if len(values) > 1:
            out["se"] = statistics.stdev(values) / math.sqrt(len(values))
    return out


def table(value):
    return value if isinstance(value, dict) else {}  # Lune は空の表を [] と書く


def online_at(result, day):
    """最初のログインから day 日後の、遊んだ時間（時間）"""
    prev = 0
    for row in result["days"]:
        if row["day"] > day:
            return (prev + (row["onl"] - prev) * min(1, max(0, day - (row["day"] - 1)))) / 3600
        prev = row["onl"]
    return prev / 3600


def summarize(results):
    """1つの型の、seed ごとの結果をまとめる"""
    n = len(results)
    done = [r["metrics"].get("daysToDone") for r in results]
    marks = {}
    for r in results:
        for m in r["marks"]:
            row = marks.setdefault(m["key"], {"key": m["key"], "kind": m["kind"], "name": m["name"], "h": [], "d": []})
            row["h"].append(m["onl"] / 3600)
            row["d"].append(m["day"])
    mark_rows = [{**m, "h": stat(m["h"], n), "d": stat(m["d"], n)} for m in marks.values()]
    mark_rows.sort(key=lambda m: m["h"]["mid"])

    def last_clear(r):
        clears = [m["onl"] / 3600 for m in r["marks"] if m["kind"] == "dungeon"]
        return max(clears) if len(clears) == r["dungeons"] else None

    def gap(r):
        times = sorted(m["onl"] / 3600 for m in r["marks"] if m["kind"] == "dungeon")
        return max((b - a for a, b in zip([0] + times, times)), default=None)

    # 供給と消費：やることがなくなる日まで（届かなければ回した最後の日まで）
    resources = {}
    windows = []
    for r, d in zip(results, done):
        days = [x for x in r["days"] if d is None or x["day"] <= math.ceil(d) or x["day"] == 1]
        windows.append(len(days))
        kinds = set()
        for x in days:
            kinds |= set(x["stock"]) | set(table(table(x["flow"]).get("in"))) | set(table(table(x["flow"]).get("out")))
        for k in kinds:
            res = resources.setdefault(k, {"in": {}, "out": {}, "end": [], "totalIn": [], "totalOut": []})
            sums = {"in": 0, "out": 0}
            for x in days:
                for side in ("in", "out"):
                    for reason, v in table(table(x["flow"][side]).get(k)).items():
                        res[side][reason] = res[side].get(reason, 0) + v / len(days) / n
                        sums[side] += v
            res["totalIn"].append(sums["in"])
            res["totalOut"].append(sums["out"])
            res["end"].append(days[-1]["stock"].get(k, 0))
    for res in resources.values():
        res["use"] = stat([o / i for i, o in zip(res.pop("totalIn"), res.pop("totalOut")) if i > 0])
        res["end"] = stat(res["end"])

    daily = []
    for i in range(max(len(r["days"]) for r in results)):
        rows = [r["days"][i] for r in results if i < len(r["days"])]
        gold_in = [sum(table(table(x["flow"]["in"]).get("gold")).values()) for x in rows]
        gold_out = [sum(table(table(x["flow"]["out"]).get("gold")).values()) for x in rows]
        daily.append({
            "day": i + 1,
            "h": statistics.median(x["onl"] for x in rows) / 3600,
            "goldIn": statistics.median(gold_in),
            "goldOut": statistics.median(gold_out),
            "gold": statistics.median(x["stock"]["gold"] for x in rows),
            "level": statistics.median(x["level"] for x in rows),
        })

    def stock_days(r, d):
        """手元のゴールドが、その日の収入の何日分か（やることがなくなる日までの最大）"""
        out = []
        for x in r["days"]:
            if d is not None and x["day"] > math.ceil(d):
                break
            income = sum(table(table(x["flow"]["in"]).get("gold")).values())
            if income > 0:
                out.append(x["stock"]["gold"] / income)
        return max(out, default=None)

    head = [
        ("doneH", "やることがなくなるまでの総プレイ時間", "h", [online_at(r, d) if d is not None else None for r, d in zip(results, done)]),
        ("doneD", "　同（暦の日数）", "d", done),
        ("lastH", "通常ダンジョンを全部踏破するまで", "h", [last_clear(r) for r in results]),
        ("gapH", "次のダンジョン踏破まで一番待つ間", "h", [gap(r) for r in results]),
        ("maxH", "最大の育成（指南書なしの天井）", "h", [mark_hour(r, "growth:max") for r in results]),
        ("fullH", "完全な育成（全員が上位ジョブ最大）", "h", [mark_hour(r, "growth:full") for r in results]),
        ("goldDays", "ゴールドの余り（収入の何日分か・最大）", "d", [stock_days(r, d) for r, d in zip(results, done)]),
    ]
    return {
        "seeds": n, "days": len(daily), "window": statistics.median(windows), "marks": mark_rows, "resources": resources, "daily": daily,
        "head": [{"key": k, "name": name, "unit": u, "v": stat(v, n)} for k, name, u, v in head],
    }


def mark_hour(r, key):
    return next((m["onl"] / 3600 for m in r["marks"] if m["key"] == key), None)


# 保存と画面 ------------------------------------------------------------------------

def run_path(name):
    return RUNS / (re.sub(r'[\\/:*?"<>|]', "_", name) + ".json")


def load_run(name):
    p = run_path(name)
    if not p.exists():
        fail(f"保存した実行がない：{name}（list で一覧）")
    return json.loads(p.read_text(encoding="utf-8"))


def write_report(runs):
    data = json.dumps(runs, ensure_ascii=False).replace("</", "<\\/")
    REPORT.write_text(TEMPLATE.read_text(encoding="utf-8").replace("/*DATA*/null", data), encoding="utf-8")
    print(f"画面：{REPORT}")


def fmt(s, unit):
    if not s.get("n"):
        return "未到達"
    mark = "" if s["n"] == s["of"] else f"（{s['n']}/{s['of']}回）"
    return f"{s['mid']:.1f}{'時間' if unit == 'h' else '日'}{mark}"


def print_summary(runs):
    for scenario in runs[-1]["scenarios"]:
        print(f"\n■ {scenario}")
        for i, h in enumerate(runs[-1]["scenarios"][scenario]["head"]):
            cells = [fmt(r["scenarios"][scenario]["head"][i]["v"], h["unit"]) for r in runs if scenario in r["scenarios"]]
            print(f"  {h['name']}： " + " → ".join(cells))
    for r in runs:
        bad = [f"{j['name']}（{j['profile']}）" for j in r["judged"] if j["status"] == "fail"]
        total = len([j for j in r["judged"] if j["status"] in ("pass", "fail")])
        print(f"\n目標：{r['name']} は {total - len(bad)}/{total} が範囲内" + ("。外れ：" + "、".join(bad) if bad else ""))


def command_run(a):
    preset = PRESETS[a.preset]
    scenarios = a.scenarios.split(",") if a.scenarios else preset["scenarios"]
    for s in scenarios:
        profile, *flags = s.split("+")
        if profile not in DAYS or set(flags) - {"great", "friend"}:
            fail(f"未知の型：{s}（{'・'.join(DAYS)} と、+great・+friend）")
    for s in a.set:
        if "=" not in s:
            fail(f"--set は「パス=値」：{s}")
    before = [load_run(n) for n in a.vs]  # 名前の間違いは回す前に知らせる
    seeds = a.seeds or preset["seeds"]
    jobs = make_jobs(scenarios, seeds, a.set, a.days, code_hash())
    commit = git("rev-parse", "--short", "HEAD") + ("+" if git("status", "--porcelain", "--", "src", "tools") else "")
    run_jobs(jobs, a.mode)
    results, sim = {}, None
    for job in jobs:
        r = json.loads(cached(job).read_text(encoding="utf-8"))
        if job["scenario"] == "sim":
            sim = r["sim"]
        else:
            results.setdefault(job["scenario"], []).append(r)
    groups = {}
    for scenario, rs in results.items():
        profile, *flags = scenario.split("+")
        if "great" not in flags:  # 目標は、大型ダンジョンなしのボットで決めてある（D-451）
            groups[f"{profile}/f{1 if 'friend' in flags else 0}"] = {
                "days": a.days or DAYS[profile], "metrics": [r["metrics"] for r in rs]}
    now = datetime.now()
    name = a.name or f"{now:%m%d-%H%M} {commit}"
    run = {
        "name": name, "date": f"{now:%Y-%m-%d %H:%M}", "commit": commit, "sets": a.set, "seeds": seeds, "preset": a.preset,
        "scenarios": {s: summarize(rs) for s, rs in results.items()}, "judged": judge(groups, sim),
    }
    RUNS.mkdir(parents=True, exist_ok=True)
    run_path(name).write_text(json.dumps(run, ensure_ascii=False), encoding="utf-8")
    write_report(before + [run])
    print_summary(before + [run])
    print(f"\n保存した名前：{name}")


def command_compare(a):
    if len(a.names) > 3:
        fail("並べるのは3つまで")
    runs = [load_run(n) for n in a.names]
    write_report(runs)
    print_summary(runs)


def command_list(_):
    for p in sorted(RUNS.glob("*.json"), key=lambda p: p.stat().st_mtime):
        r = json.loads(p.read_text(encoding="utf-8"))
        print(f"{r['name']}  {r['date']}  {r['commit']}  {'・'.join(r['scenarios'])} ×{r['seeds']}  {' '.join(r['sets'])}")


def command_stop(_):
    OUT.mkdir(parents=True, exist_ok=True)
    STOP.touch()
    print("止める合図を出した")


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="バランスの実験室")
    sub = parser.add_subparsers(required=True)
    p = sub.add_parser("run", help="回して画面を作る")
    p.add_argument("--preset", choices=PRESETS, default="standard")
    p.add_argument("--scenarios", help="型をコンマ区切り（例：core,heavy+great）")
    p.add_argument("--seeds", type=int)
    p.add_argument("--days", type=int)
    p.add_argument("--set", action="append", default=[], help="値の上書き（パス=値）。何度でも")
    p.add_argument("--name", help="保存する名前")
    p.add_argument("--vs", nargs="+", default=[], help="並べる保存済みの実行（2つまで）")
    p.add_argument("--mode", choices=["auto", "gentle", "fast"], default="auto", help="auto：PC を使っている間は控えめ")
    p.set_defaults(func=command_run)
    p = sub.add_parser("compare", help="保存した実行を並べる")
    p.add_argument("names", nargs="+")
    p.set_defaults(func=command_compare)
    sub.add_parser("list", help="保存した実行の一覧").set_defaults(func=command_list)
    sub.add_parser("stop", help="回っている計測を止める").set_defaults(func=command_stop)
    a = parser.parse_args()
    if len(getattr(a, "vs", [])) > 2:
        fail("並べるのは、今回の分を入れて3つまで")
    a.func(a)


if __name__ == "__main__":
    main()
