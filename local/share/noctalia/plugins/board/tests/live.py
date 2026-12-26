#!/usr/bin/env python3
"""Drive the running plugin end to end against a throwaway TaskWarrior database.

Puts a test-taskrc in the plugin's data dir (service.luau then uses that instead
of the real tasks), sends commands over IPC, checks the database, and always
restores the real setup afterwards. The panel shows test goals while it runs
(about 15 seconds). Never touches the real tasks.
"""
import json, os, shutil, subprocess, sys, tempfile, time
from calendar import monthrange
from datetime import datetime, timedelta, timezone
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
STATE_HOME = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
DATA = STATE_HOME / "noctalia/plugins/data/daya/board"
HOOK, STATE = DATA / "test-taskrc", DATA / "state.json"

if HOOK.exists():
    sys.exit(f"{HOOK} already exists: another test is running, or one was killed. "
             "Remove it and touch service.luau to return to the real tasks.")

tmp = Path(tempfile.mkdtemp(prefix="board-live-"))
(tmp / "db").mkdir()
rc = tmp / "taskrc"
rc.write_text(f"data.location={tmp}/db\nnews.version=99\n" + "".join(
    f"uda.goal_{n}.type={t}\n" for n, t in
    [("target", "numeric"), ("done", "numeric"), ("slips", "numeric"), ("outcome", "string")]))

# Same rules as lib/model.luau.
today = (datetime.now() - timedelta(hours=4)).date()
tomorrow = today + timedelta(1)
sunday = today + timedelta(7 if today.weekday() == 6 else 6 - today.weekday())
last = today.replace(day=monthrange(today.year, today.month)[1])
if (last - today).days + 1 <= 5:
    first = last + timedelta(1)
    last = first.replace(day=monthrange(first.year, first.month)[1])


def task(*args):
    env = {k: v for k, v in os.environ.items() if k not in ("TASKRC", "TASKDATA")}
    return subprocess.run(["task", f"rc:{rc}", "rc.verbose=nothing", "rc.confirmation=no", *args],
                          capture_output=True, text=True, stdin=subprocess.DEVNULL, env=env).stdout


def ipc(event, payload=""):
    subprocess.run(["noctalia", "msg", "plugin", "daya/board:service", "all", event, payload],
                   check=True, capture_output=True, timeout=20)


def cmd(**fields):
    ipc("cmd", json.dumps(fields))


def get(text, status=None):
    found = [t for t in json.loads(task("rc.recurrence=0", "rc.gc=0", "export") or "[]")
             if t["description"] == text and status in (None, t["status"])]
    return found[-1] if found else {}


def day(task_, field):
    if field not in task_:
        return None
    return datetime.strptime(task_[field], "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc).astimezone().date()


failures = 0


def check(name, test):
    global failures
    end = time.time() + 5
    while time.time() < end:
        try:
            if test():
                print("ok  ", name)
                time.sleep(0.2)  # let the service publish its new snapshot
                return
        except (KeyError, TypeError, AttributeError):  # not saved yet
            pass
        time.sleep(0.05)
    failures += 1
    print("FAIL", name)


def run():
    odd = "read \"ch 3\" $(echo hi) due:friday +x; it's"
    ipc("add", odd + " !")
    check("text is taken literally, starred",
          lambda: get(odd)["priority"] == "H" and day(get(odd), "scheduled") == today and "due" not in get(odd))
    ipc("add", "t Pack bag")
    check("tomorrow", lambda: day(get("Pack bag"), "scheduled") == tomorrow)
    ipc("add", "w Read /3")
    check("weekly with target", lambda: get("Read")["goal_target"] == 3 and day(get("Read"), "due") == sunday)
    ipc("add", "m Finish DP /40")
    check("monthly", lambda: get("Finish DP")["tags"] == ["month"] and day(get("Finish DP"), "due") == last)
    ipc("add", "Essay @2099-12-30 17:00")
    check("deadline", lambda: day(get("Essay"), "due").year == 2099 and "scheduled" not in get("Essay"))
    ipc("add-week", "- [ ] One\n2. Two\n* Three")
    check("pasted list", lambda: all(get(x)["tags"] == ["week"] for x in ("One", "Two", "Three")))
    check("pasted list keeps its order", lambda: get("One")["id"] < get("Two")["id"] < get("Three")["id"])

    ipc("add-month", "- Four /40\n- Five")
    check("pasted monthly list", lambda: all(get(x)["tags"] == ["month"] and day(get(x), "due") == last
          for x in ("Four", "Five")) and get("Four")["goal_target"] == 40)

    uuid = get("Read")["uuid"]
    for _ in range(3):
        cmd(op="count", uuid=uuid, delta=1)
    check("three quick counts finish it", lambda: get("Read")["status"] == "completed" and get("Read")["goal_done"] == 3)
    cmd(op="count", uuid=uuid, delta=-1)
    check("counting down reopens it", lambda: get("Read")["status"] == "pending")

    uuid = get("Two")["uuid"]
    cmd(op="move", uuid=uuid, section="week", scope="tomorrow")
    check("weekly goal on a day stays weekly", lambda: day(get("Two"), "scheduled") == tomorrow
          and get("Two")["tags"] == ["week"] and day(get("Two"), "due") == sunday)
    cmd(op="move", uuid=uuid, section="week", scope="week")
    check("and can be taken off it", lambda: "scheduled" not in get("Two"))

    uuid, due = get("Essay")["uuid"], get("Essay")["due"]
    cmd(op="move", uuid=uuid, section="deadlines", scope="tomorrow")
    check("planning never moves a deadline", lambda: day(get("Essay"), "scheduled") == tomorrow and get("Essay")["due"] == due)
    cmd(op="star", uuid=uuid)
    check("star", lambda: get("Essay")["priority"] == "H")

    ipc("add", "d Stretch")
    check("habit", lambda: get("Stretch", "pending")["parent"] == get("Stretch", "recurring")["uuid"])
    entry, uuid = get("Stretch", "recurring")["entry"], get("Stretch", "pending")["uuid"]
    cmd(op="toggle", uuid=uuid)
    check("tick", lambda: get("Stretch", "completed")["uuid"] == uuid)
    cmd(op="toggle", uuid=uuid)
    check("untick", lambda: get("Stretch", "pending")["uuid"] == uuid)
    cmd(op="change", uuid=uuid, text="Stretch 5 min")
    check("renamed habit keeps its place", lambda: get("Stretch 5 min", "recurring")["entry"] == entry
          and not get("Stretch", "recurring") and not get("Stretch", "pending"))
    cmd(op="drop", uuid=get("Stretch 5 min", "pending")["uuid"])
    check("drop habit", lambda: not get("Stretch 5 min", "pending") and not get("Stretch 5 min", "recurring"))


saved = STATE.read_bytes() if STATE.exists() else None
try:
    DATA.mkdir(parents=True, exist_ok=True)
    shutil.copy(rc, HOOK)
    ipc("refresh")
    time.sleep(1)
    run()
finally:
    HOOK.unlink(missing_ok=True)
    if saved is not None:
        STATE.write_bytes(saved)
    os.utime(PLUGIN / "service.luau")  # hot reload: back to the real tasks and state
    shutil.rmtree(tmp, ignore_errors=True)
print(f"{failures} failed")
sys.exit(failures > 0)
