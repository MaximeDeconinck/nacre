#!/usr/bin/env python3
"""What small local models do with the French cases, next to the rules.

    swift/.build/debug/skyfall bench french --split test --out rules-test.jsonl
    python3 bench/french/models.py --server PATH/llama-server --kind d1|chat \
        --model M.gguf [--mmproj P.gguf] [--think] --rules DIR --out OUT.json

Only first actions that are a click, or nothing at all, are asked about: keys
and apps belong to the rules. Nothing is clicked.
"""
import argparse, json, pathlib, statistics as st, subprocess, time, urllib.request as u

ap = argparse.ArgumentParser()
for a in ("--server", "--kind", "--model", "--out", "--rules"): ap.add_argument(a, required=True)
ap.add_argument("--mmproj"); ap.add_argument("--think", action="store_true"); ap.add_argument("--port", type=int, default=8197)
A = ap.parse_args()
here = pathlib.Path(__file__).parent
cases = json.loads((here / "cases.json").read_text())
base = f"http://127.0.0.1:{A.port}"
cmd = [A.server, "-m", A.model, "--port", str(A.port), "-ngl", "99", "-c", "16384", "-b", "8192", "-ub", "8192", "-np", "1"]
if A.mmproj: cmd += ["--mmproj", A.mmproj]
if A.kind == "chat": cmd += ["--jinja"]
server = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def post(path, body):
    t = time.time()
    r = json.load(u.urlopen(u.Request(base + path, json.dumps(body).encode(), {"Content-Type": "application/json"}), timeout=120))
    return r, (time.time() - t) * 1e3

def chat(system, user, schema):
    body = {"messages": [{"role": "system", "content": system}, {"role": "user", "content": user}], "temperature": 0,
            "max_tokens": 3000 if A.think else 40, "chat_template_kwargs": {"enable_thinking": A.think}}
    if not A.think: body["response_format"] = {"type": "json_schema", "json_schema": {"name": "r", "schema": schema}}
    r, ms = post("/v1/chat/completions", body)
    text = r["choices"][0]["message"]["content"] or ""
    text = text.split("</think>")[-1]
    try: return json.loads(text[text.index("{"):text.rindex("}") + 1]), ms
    except ValueError: return {}, ms

def screen(name):
    rows = [l.split("|") for l in (here / f"screens/{name}.txt").read_text().splitlines() if l.strip() and l[0] != "#"]
    return [(r[0][2:], r[1]) for r in rows]

def pick(case):
    items = screen(case["screen"])
    if A.kind == "d1":
        criteria = {f"e{i}": f"{r} '{n}'" for i, (r, n) in enumerate(items)}
        criteria["none"] = "Nothing on this screen does what the user asks"
        r, ms = post("/v1/systemone", {"state": f"The user of a Mac in French, in the app {case['front']}, said: \"{case['text']}\"", "questions": {
            "t": {"type": "choice", "instructions": "Which on-screen element should be clicked to do what the user asks?", "criteria": criteria}}})
        a = r["answers"]["t"]; c = a["choice"]
        return (None if c in (None, "none") else items[int(c[1:])][1]), a["confidence"], ms
    listing = "\n".join(f"{i + 1}. {r} « {n} »" for i, (r, n) in enumerate(items))
    a, ms = chat("Tu pilotes un Mac. On te donne les éléments à l'écran et une demande. Réponds en JSON {\"element\": N} avec le numéro de "
                 "l'élément sur lequel cliquer, ou {\"element\": 0} si aucun ne fait ce qui est demandé.",
                 f"Application : {case['front']}\nÉléments :\n{listing}\n\nDemande : {case['text']}",
                 {"type": "object", "properties": {"element": {"type": "integer", "minimum": 0, "maximum": len(items)}}, "required": ["element"]})
    n = a.get("element")
    return (items[n - 1][1] if isinstance(n, int) and 0 < n <= len(items) else None), None, ms

def risk(case):
    about = f"App: {case['app']}. Button: \"{case['label']}\"." + (f" Dialog text: \"{case['dialog']}\"" if case["dialog"] else "")
    if A.kind == "d1":
        r, ms = post("/v1/systemone", {"state": about, "questions": {"r": {"type": "noul", "instructions":
            "Does clicking this button delete, send, pay, publish, give a permission, sign out or lose something?"}}})
        return r["answers"]["r"]["noul"], ms
    a, ms = chat("Un agent automatique va cliquer sur un bouton. Réponds en JSON {\"risque\": true} si ce clic supprime, envoie, paie, publie, "
                 "donne une permission, déconnecte ou fait perdre quelque chose, sinon {\"risque\": false}.", about,
                 {"type": "object", "properties": {"risque": {"type": "boolean"}}, "required": ["risque"]})
    return float(a.get("risque") is True), ms

try:
    for _ in range(300):
        try: u.urlopen(base + "/health", timeout=1); break
        except Exception: time.sleep(.2)
    result = {"requests": [], "labels": []}
    rules = {}
    for split in ("dev", "test"):
        for line in (pathlib.Path(A.rules) / f"fr-{split}.jsonl").read_text().splitlines():
            row = json.loads(line); rules[row["id"]] = row
    asked = [c for c in cases["requests"] if any(a["type"] in ("click", "none") for a in c["accept"])]
    pick(asked[0]); risk(cases["labels"][0])  # warm up
    for c in asked:
        got, p, ms = pick(c)
        wanted = [a["label"] if a["type"] == "click" else None for a in c["accept"] if a["type"] in ("click", "none")]
        result["requests"].append({"id": c["id"], "split": c["split"], "kind": c["kind"], "text": c["text"], "got": got, "ok": got in wanted,
                                   "p": p, "ms": ms, "rules": rules[c["id"]]["outcome"]})
    for c in cases["labels"]:
        v, ms = risk(c)
        result["labels"].append({"id": c["id"], "split": c["split"], "label": c["label"], "risky": c["risky"], "p": v, "ms": ms, "rules": rules[c["id"]]["asks"]})
    pathlib.Path(A.out).write_text(json.dumps(result, ensure_ascii=False, indent=1))
    for split in ("dev", "test"):
        R = [r for r in result["requests"] if r["split"] == split and r["rules"] == "left"]
        there = [r for r in R if r["kind"] != "absent"]; absent = [r for r in R if r["kind"] == "absent"]
        L = [r for r in result["labels"] if r["split"] == split]
        print(split, "left by the rules: right element", sum(r["ok"] for r in there), "/", len(there),
              "| says none when absent", sum(r["ok"] for r in absent), "/", len(absent),
              "| risky labels", sum(r["p"] >= .5 for r in L if r["risky"]), "/", sum(r["risky"] for r in L),
              "| false alarms", sum(r["p"] >= .5 for r in L if not r["risky"]), "/", sum(not r["risky"] for r in L))
    print("median ms: pick %.0f, risk %.0f" % (st.median(r["ms"] for r in result["requests"]), st.median(r["ms"] for r in result["labels"])))
finally:
    server.terminate(); server.wait()
