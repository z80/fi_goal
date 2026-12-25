"""Runs three copies of the app (a master and two family members) and checks that they agree.

Usage: python tests/sync_test.py <path to the Godot executable>
"""
import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

GODOT = sys.argv[1]
PROJECT = Path(__file__).resolve().parent.parent
WORK = Path(tempfile.mkdtemp(prefix="fi_goal_sync_"))
results_list = []


class Device:
    def __init__(self, name):
        self.name = name
        self.folder = WORK / name
        self.number = 0
        self.start()

    def start(self):
        self.folder.mkdir(parents=True, exist_ok=True)
        for old in [*self.folder.glob("command_*"), *self.folder.glob("answer_*")]:
            old.unlink()
        self.number = 0
        self.log = open(self.folder / "log.txt", "a", encoding="utf-8")
        self.process = subprocess.Popen(
            [GODOT, "--headless", "--path", str(PROJECT), "res://tests/sync_agent.tscn", "--", "--data-dir", str(self.folder)],
            stdout=self.log, stderr=self.log)

    def do(self, action, **arguments):
        temporary = self.folder / "next.tmp"
        temporary.write_text(json.dumps({"do": action, **arguments}), encoding="utf-8")
        temporary.rename(self.folder / f"command_{self.number}.json")
        answer = self.folder / f"answer_{self.number}.json"
        self.number += 1
        deadline = time.time() + 25
        while time.time() < deadline:
            if answer.exists():
                try:
                    return json.loads(answer.read_text(encoding="utf-8"))["answer"]
                except (json.JSONDecodeError, PermissionError):
                    pass
            time.sleep(0.02)
        raise TimeoutError(f"{self.name}: no answer to {action}: {(self.folder / 'log.txt').read_text()[-1500:]}")

    def kill(self):
        self.process.kill()
        self.process.wait()
        self.log.close()


def expect(title, passed, detail=""):
    results_list.append(passed)
    print(("ok    " if passed else "FAIL  ") + title, "" if passed else str(detail or getattr(same_records, "last", ""))[:900])


def wait_for(condition, seconds=20):
    deadline = time.time() + seconds
    while time.time() < deadline:
        if condition():
            return True
        time.sleep(0.15)
    return False


def difference(first, second, kinds=None):
    a, b = first.do("state")["records"], second.do("state")["records"]
    found = []
    for kind in kinds or sorted(set(a) | set(b)):
        for key in set(a.get(kind, {})) | set(b.get(kind, {})):
            left, right = a.get(kind, {}).get(key), b.get(kind, {}).get(key)
            if left != right:
                changed = {f: (left[f], right[f]) for f in left if left[f] != right[f]} if left and right else (left, right)
                found.append((kind, key, changed))
    return found


def same_records(*devices, kinds=None):
    differences = difference(devices[0], devices[1], kinds)
    same_records.last = differences[:4]
    return not differences


def sync_scenario():
    results_list.clear()
    pc, anna, ben = Device("pc"), Device("anna"), Device("ben")
    devices = [pc, anna, ben]
    try:
        pc.do("put", kind="checkpoint", id="c1", fields={"date": "2026-12-01", "balances": {"brokerage": 77777700}})
        pc.do("share", owner="Pat")
        for member, role, savings in [("anna", "editor", True), ("ben", "member", False)]:
            pc.do("put", kind="member", id=member, fields={"name": member.title(), "role": role, "savings": savings})
            pc.do("put", kind="person", id=f"p_{member}", fields={"name": member.title(), "member": member})
        invites = {member: pc.do("invite", member=member) for member in ["anna", "ben"]}
        expect("a broken invite is refused", anna.do("join", invite=invites["anna"][:-3]) != "" and anna.do("join", invite=invites["anna"][:-1] + ("7" if invites["anna"][-1] != "7" else "8")) != "")
        expect("invites are accepted", anna.do("join", invite=invites["anna"]) == "" and ben.do("join", invite=invites["ben"]) == "")
        expect("a master cannot join itself", pc.do("join", invite=invites["anna"]) != "")
        anna.do("put", kind="purchase", id="early", fields={"cents": 100, "date": "2026-12-20", "member": ""})
        anna.do("on")
        ben.do("on")
        time.sleep(1)
        expect("nothing happens before the master presses Sync", "Looking" in anna.do("state")["status"], anna.do("state")["status"])
        pc.do("on")
        found = wait_for(lambda: set(pc.do("state")["present"]) == {"Pat", "Anna", "Ben"})
        expect("everybody finds the master, in any order", found, pc.do("state"))
        expect("a purchase made before the first sync arrives", wait_for(lambda: pc.do("state")["records"].get("purchase", {}).get("early", {}).get("member") == "anna"), [pc.do("state")["records"].get("purchase"), anna.do("state")["records"].get("purchase"), anna.do("state")["notices"]])
        expect("the master and the editor are identical", wait_for(lambda: same_records(pc, anna)))

        ben.do("put", kind="purchase", id="b1", fields={"cents": 2500, "date": "2026-12-24", "member": "ben"})
        expect("a purchase reaches everybody while connected", wait_for(lambda: all("b1" in device.do("state")["records"]["purchase"] for device in devices)))
        visible = ben.do("state")
        leaked = " ".join(path.read_text(encoding="utf-8", errors="ignore") for path in Path(visible["folder"]).rglob("*") if path.is_file())
        hidden_kinds = {"goal", "checkpoint", "destination", "job", "expenses", "breaks", "saved_plan", "item"}
        expect("no savings data on Ben's device", "77777700" not in leaked and not hidden_kinds & {k for k, v in visible["records"].items() if v} and '"k":"goal"' not in leaked, visible["records"].keys())

        ben.do("force", kind="goal", id="goal", fields={"cents": 1, "mode": "amount", "prices_of": "2026-01-01"})
        ben.do("force", kind="purchase", id="early", fields={"cents": 999999})
        expect("the master refuses a cheating app", wait_for(lambda: ben.do("state")["unsynced"] == 0 and len([n for n in ben.do("state")["notices"] if "Not accepted" in n]) >= 2), ben.do("state")["notices"])
        master = pc.do("state")["records"]
        expect("the goal and other people's purchases are untouched", master["goal"]["goal"]["cents"] == 230000000 and master["purchase"]["early"]["cents"] == 100)
        expect("the refused changes are undone on Ben's device", ben.do("state")["records"]["purchase"]["early"]["cents"] == 100 and not ben.do("state")["records"].get("goal"))

        for device in devices:
            device.do("off")
        anna.do("put", kind="goal", id="goal", fields={"rate": 0.04})
        time.sleep(0.1)
        pc.do("put", kind="goal", id="goal", fields={"rate": 0.03})
        time.sleep(0.1)
        anna.do("put", kind="purchase", id="b1", fields={"note": "from Anna"})
        ben.do("put", kind="purchase", id="b1", fields={"cents": 2600})
        for index in range(30):
            ben.do("put", kind="purchase", id=f"off{index}", fields={"cents": index + 1, "date": "2026-12-23", "member": "ben"})
        anna.do("on")
        pc.do("on")
        wait_for(lambda: anna.do("state")["unsynced"] == 0)
        ben.do("on")
        expect("the first device gets what the last one brought", wait_for(lambda: "off29" in anna.do("state")["records"]["purchase"]))
        expect("the latest edit wins, not the last to sync", wait_for(lambda: all(d.do("state")["records"]["goal"]["goal"]["rate"] == 0.03 for d in (pc, anna))))
        merged = pc.do("state")["records"]["purchase"]["b1"]
        expect("edits to different fields are both kept", merged["cents"] == 2600 and merged["note"] == "from Anna", merged)

        for device in devices:
            device.do("off")
        pc.do("put", kind="purchase", id="b1", fields={"category": "older"})
        time.sleep(0.2)
        # Anna's clock runs an hour behind, but her edit is really the newest.
        real_offset = -3600 * 1000
        anna.do("clock", ms=real_offset)
        anna.do("put", kind="purchase", id="b1", fields={"category": "newest"})
        anna.do("state")
        pc.do("on")
        anna.do("on")
        expect("a wrong clock does not decide", wait_for(lambda: pc.do("state")["records"]["purchase"]["b1"]["category"] == "newest", 12), pc.do("state")["records"]["purchase"]["b1"])

        ben.do("on")
        for index in range(60):
            ben.do("put", kind="purchase", id=f"cut{index}", fields={"cents": 7, "date": "2026-12-22", "member": "ben"})
            if index == 20:
                pc.kill()
            if index == 40:
                pc.start()
                pc.do("on")
        expect("a master killed in the middle loses nothing", wait_for(lambda: sum(key.startswith("cut") for key in pc.do("state")["records"]["purchase"]) == 60, 30))
        expect("nothing is counted twice", wait_for(lambda: same_records(pc, anna)) and same_records(pc, ben, kinds=["purchase", "allowance", "member"]))

        pc.do("put", kind="member", id="ben", fields={"savings": True})
        expect("granting access downloads the savings", wait_for(lambda: ben.do("state")["records"].get("checkpoint", {}).get("c1") is not None, 25), ben.do("state")["status"])
        pc.do("put", kind="member", id="ben", fields={"savings": False})
        expect("removing access deletes them again", wait_for(lambda: not ben.do("state")["records"].get("checkpoint"), 25))
        leaked = " ".join(path.read_text(encoding="utf-8", errors="ignore") for path in Path(ben.do("state")["folder"]).rglob("*") if path.is_file())
        expect("also from Ben's files", "77777700" not in leaked)

        pc.do("put", kind="member", id="anna", fields={"role": "owner"})
        wait_for(lambda: anna.do("state")["records"]["member"]["anna"]["role"] == "owner")
        ben.do("off")
        anna.do("put", kind="purchase", id="last", fields={"cents": 1, "date": "2026-12-24", "member": "anna"})
        wait_for(lambda: anna.do("state")["unsynced"] == 0)
        for device in (pc, anna):
            device.do("off")
        ben.do("put", kind="purchase", id="waiting", fields={"cents": 42, "date": "2026-12-24", "member": "ben"})
        pc.do("put", kind="purchase", id="unsent", fields={"cents": 43, "date": "2026-12-24"})
        anna.do("take_over")
        ben.do("join", invite=anna.do("invite", member="ben"))
        anna.do("on")
        ben.do("on")
        expect("a new master takes over and keeps waiting purchases", wait_for(lambda: "waiting" in anna.do("state")["records"]["purchase"]), ben.do("state"))
        owner = next(key for key, value in anna.do("state")["records"]["member"].items() if value["name"] == "Pat")
        # As the user guide says: open a new private book on the old master, then join.
        pc.do("new_book")
        expect("the old master can join", pc.do("join", invite=anna.do("invite", member=owner)) == "" and pc.do("state")["mode"] == "joined")
        pc.do("on")
        expect("the old master's own change is kept", wait_for(lambda: "unsent" in anna.do("state")["records"]["purchase"]), pc.do("state")["status"])
        expect("everything is identical at the end", wait_for(lambda: same_records(pc, anna)) and same_records(pc, ben, kinds=["purchase", "allowance", "member"]))
        phone = Device("phone")
        devices.append(phone)
        phone.do("join", invite=anna.do("invite", member="anna"))
        phone.do("on")
        expect("the same person can use a second device", wait_for(lambda: same_records(anna, phone)), phone.do("state")["status"])
        expect("and it is listed separately", wait_for(lambda: any(name.startswith("Anna (") for name in anna.do("state")["present"])), anna.do("state")["present"])
        tablet = Device("tablet")
        devices.append(tablet)

        def numbers():
            first, second = anna.do("pair_state"), tablet.do("pair_state")
            return first["master"], second["own"]

        tablet.do("pair_look")
        time.sleep(3)
        expect("nothing is found while nobody invites", tablet.do("pair_state")["own"] == "", tablet.do("pair_state"))
        anna.do("pair_invite", member="ben")
        expect("both devices show the same number", wait_for(lambda: numbers()[0] != "" and numbers()[0] == numbers()[1]), numbers())
        earlier = numbers()[0]
        anna.do("pair_answer", same=False)
        expect("after a No there is a new number", wait_for(lambda: numbers()[0] not in ("", earlier) and numbers()[0] == numbers()[1]), numbers())
        books = tablet.do("pair_state")["books"]
        tablet.do("pair_accept")
        time.sleep(3)
        expect("the master has to confirm too", not tablet.do("state")["records"].get("purchase") and "Yes" in tablet.do("state")["status"], tablet.do("state")["status"])
        anna.do("pair_answer", same=False)
        expect("a No on the master undoes the joining", wait_for(lambda: tablet.do("pair_state")["books"] == books and tablet.do("state")["mode"] == "private"), [tablet.do("pair_state"), tablet.do("state")["mode"]])
        tablet.do("pair_look")
        wait_for(lambda: numbers()[0] != "" and numbers()[0] == numbers()[1])
        anna.do("pair_answer", same=True)
        tablet.do("pair_accept")
        expect("after Yes on both, the device joins", wait_for(lambda: "Up to date" in tablet.do("state")["status"] and len(tablet.do("state")["records"].get("purchase", {})) > 50), tablet.do("state")["status"])
        expect("as the invited person, with that person's rights", tablet.do("state")["records"]["member"].get("ben") is not None and not tablet.do("state")["sees"] and not tablet.do("state")["records"].get("checkpoint"))
        expect("and the invitation cannot be used again", anna.do("pair_state")["master_state"] == "joined", anna.do("pair_state"))
        anna.do("pair_close")
        liar = Device("liar")
        devices.append(liar)
        liar.do("join", invite=anna.do("other_certificate", invite=anna.do("invite", member="anna")))
        liar.do("on")
        time.sleep(5)
        expect("a master with another certificate is not accepted", "Looking" in liar.do("state")["status"] and not liar.do("state")["records"].get("purchase"), liar.do("state")["status"])
        anna.do("remove", kind="member", id="ben")
        expect("a removed person can no longer sync", wait_for(lambda: not ben.do("state")["on"], 20), ben.do("state")["status"])
    finally:
        for device in devices:
            try:
                device.kill()
            except Exception:
                pass
        for device in devices:
            log = (device.folder / "log.txt").read_text(encoding="utf-8", errors="replace")
            errors = [line for line in log.split("\n") if "ERROR" in line or "at:" in line]
            if errors:
                print(device.name, "log:", "\n".join(dict.fromkeys(errors))[:1800])
    print(f"{len(results_list)} checks, {results_list.count(False)} failures")


if __name__ == "__main__":
    try:
        sync_scenario()
    finally:
        shutil.rmtree(WORK, ignore_errors=True)
    sys.exit(1 if False in results_list else 0)
