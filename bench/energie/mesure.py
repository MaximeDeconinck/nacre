"""Énergie de tout le Mac pendant une commande, écran compris, repos mesuré juste avant.

    clang -O2 -framework IOKit -framework CoreFoundation bench/energie/watts.c -o /tmp/watts
    python3 bench/energie/mesure.py /tmp/watts swift/.build/release/skyfall bench questions --split final
"""
import subprocess, sys, tempfile, time
outil, cmd = sys.argv[1], sys.argv[2:]
releve = tempfile.NamedTemporaryFile("w+", suffix=".txt")
w = subprocess.Popen([outil, "600"], stdout=releve)
time.sleep(12); a = time.time(); r = subprocess.run(cmd, capture_output=True, text=True); b = time.time(); time.sleep(3); w.terminate(); w.wait()
p = [tuple(map(float, l.split())) for l in open(releve.name) if len(l.split()) == 2]
repos = sorted(x for t, x in p if t < a - 1); base = repos[len(repos) // 2]
q = [(t, x) for t, x in p if a <= t <= b + 1.5]
joules = sum((q[i + 1][0] - q[i][0]) * q[i][1] for i in range(len(q) - 1)); duree = q[-1][0] - q[0][0]
print("\n".join((r.stdout + r.stderr).strip().split("\n")[-4:]))
print(f"{b - a:.1f} s, repos {base:.1f} W, moyenne {joules / duree:.1f} W, {joules / 3600:.3f} Wh en tout, {(joules - base * duree) / 3600:.3f} Wh en plus du repos")
