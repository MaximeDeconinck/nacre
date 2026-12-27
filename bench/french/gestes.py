"""The first gesture for requests that rarely name the button: decisions only,
nothing is pressed.

    python3 bench/french/gestes.py bench/french/gestes-final.json [--montre] [--skyfall BINARY]

An exam is a list of screens (`screen`, `app`, `elements` as "AXButton|Répondre")
with their `requests` (`say`, `want`: the kinds of gesture a reasonable person
accepts, `labels`, `text`, `opens`, `direction`, `says`). A new one is written by
somebody who has not read the code, played once, then becomes a gestes-reglageN.
"""
import json, os, subprocess, sys, tempfile
from collections import Counter
from pathlib import Path
from statistics import median

ROOT = Path(__file__).resolve().parent.parent.parent
binary = sys.argv[sys.argv.index("--skyfall") + 1] if "--skyfall" in sys.argv else str(ROOT / "swift/.build/release/skyfall")
KINDS = {"click", "type", "scroll", "press", "open", "answer", "ask", "decline"}
SAME = {"double_click": "click", "key": "press", "open_app": "open", "open_url": "open", "click_point": "click", "point": "click"}


def check(screen):
    labels = [e.partition("|")[2] for e in screen["elements"]]
    for q in screen["requests"]:
        assert q["want"] and not set(q["want"]) - KINDS, q
        assert "click" not in q["want"] or q.get("labels") and all(l in labels for l in q["labels"]), q
        assert "open" not in q["want"] or q.get("opens"), q


def judge(q, r):
    acts = r["actions"]
    first = acts[0] if acts else {}
    kinds = [SAME.get(x["type"], x["type"]) for x in acts] or ["ask"]
    kind, want, labels = kinds[0], q["want"], q.get("labels") or []
    label = ((first.get("element") or {}).get("label") or "").lower()
    text = " ".join(str(x.get("text") or "") for x in acts if x["type"] == "type").lower()
    where = json.dumps([x for x in acts if SAME.get(x["type"], x["type"]) == "open"], ensure_ascii=False).lower()
    # A click in the field, then the text: that is writing.
    if "type" in want and "type" in kinds and (q.get("text") or "").lower() in text: good = True
    elif kind == "open" and "survole://menu" in where: good = bool({"click", "press"} & set(want))
    elif kind not in want: good = False
    elif kind == "click": good = not labels or bool(label) and any(l.lower() in label or label in l.lower() for l in labels)
    elif kind == "open": good = any(o in where for o in q["opens"])
    elif kind == "scroll": good = not q.get("direction") or first.get("direction") == q["direction"]
    # An exam may say what a right answer contains.
    elif kind == "answer" and q.get("says"): good = any(s.lower() in str(first.get("text") or "").lower() for s in q["says"])
    else: good = True
    said = label or next((first[k] for k in ("url", "text", "question", "keys", "app", "reason") if first.get(k)), "")
    if good: return "juste", said
    if kind == "ask" and any(l.lower() in (first.get("question") or "").lower() for l in labels): return "propose le bon", said
    if kind in ("ask", "decline"): return "ne sait pas", said
    if kind == "answer": return "réponse à côté", said
    return "geste faux" + (", demandé d'abord" if r["needs_confirmation"] else ""), said


count, times = Counter(), []
env = dict(os.environ, SKYFALL_MODEL_PATH=os.environ.get("SKYFALL_MODEL_PATH", str(ROOT / "models")))
with tempfile.TemporaryDirectory() as folder:
    for screen in json.load(open(sys.argv[1])):
        check(screen)
        tree, tasks = Path(folder) / "tree", Path(folder) / "tasks"
        tree.write_text("".join(f"{e}|{40 + i % 4 * 180}|{60 + i // 4 * 70}|150|40\n" for i, e in enumerate(screen["elements"])))
        tasks.write_text("".join(q["say"] + "\n" for q in screen["requests"]))
        done = subprocess.run([binary, "act", "--json", "--no-vision", "--tree-file", tree, "--tasks-file", tasks, "--front", screen["app"]], env=env, capture_output=True, text=True)
        rows = [json.loads(l) for l in done.stdout.splitlines() if l.startswith("{")]
        assert len(rows) == len(screen["requests"]), done.stderr[-800:]
        for q, r in zip(screen["requests"], rows):
            verdict, said = judge(q, r)
            count[verdict] += 1
            times.append(r["timings"]["total_ms"])
            if "--montre" in sys.argv and verdict != "juste": print(f"{verdict:28} {screen['screen']:22} {q['say']} | {said}")
print(f"{count['juste']} / {sum(count.values())} justes;", ", ".join(f"{k} {v}" for k, v in count.most_common() if k != "juste"), f"; médiane {median(times):.0f} ms")
