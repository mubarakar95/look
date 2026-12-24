"""Stops a worse or unknown eye network from being shipped, and keeps the numbers we publish honest. No packages needed: python3 tools/gate.py"""
import hashlib, json, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
MEASURES = ("same", "same_bottom", "later", "later_bottom")


def mean(people, key):
    return sum(p[key] for p in people) / len(people)


def check(registry, weights, page, readme):
    """Returns everything that is wrong. An empty list means it may be shipped."""
    wrong, models = [], registry["models"]
    live = next((m for m in models if m["id"] == registry["live"]), None)
    if live is None:
        return ["the live model is not in the registry"]
    if hashlib.sha256(weights).hexdigest() != live["sha256"]:
        wrong.append("eyes.bin is not the file that was tested")
    if len(weights) != live["numbers"] * 4:
        wrong.append("eyes.bin does not have the size it claims")
    for m in models:
        for k in MEASURES:
            if abs(mean(m["people"], k) - m["mean"][k]) > 0.002:
                wrong.append(f"{m['id']}: the average for {k} does not match its {len(m['people'])} people")
    for old in models[: models.index(live)]:
        for k in MEASURES:
            if live["mean"][k] > old["mean"][k] * 1.02:
                wrong.append(f"{live['id']} is worse than {old['id']} on {k}: {live['mean'][k]:.2f} against {old['mean'][k]:.2f} cm")
        worse = [a["person"] for a, b in zip(live["people"], old["people"]) if a["later"] > b["later"] * 1.15]
        if worse:
            wrong.append(f"{live['id']} is much worse for {', '.join(worse)}")
    first = models[0]
    for name, m in (("before", first), ("now", live)):
        found = re.search(name + r" = \[([^\]]+)\]", page)
        if not found or [float(x) for x in found[1].split(",")] != [p["later"] for p in m["people"]]:
            wrong.append(f"the page shows other numbers than the registry ({name})")
    for m in (first, live):
        for k in ("same", "later"):
            if f"{m['mean'][k]:.1f} cm" not in readme:
                wrong.append(f"the README lacks {m['mean'][k]:.1f} cm ({m['id']}, {k})")
    return wrong


def load():
    return (json.loads((root / "models/registry.json").read_text()), (root / "Sources/GazeCore/Resources/eyes.bin").read_bytes(),
            (root / "site/main.js").read_text(), (root / "README.md").read_text())


if __name__ == "__main__":
    wrong = check(*load())
    print("\n".join("FAIL " + w for w in wrong) or "ok   the shipped network is the tested one, it is not worse, and the published numbers match")
    sys.exit(bool(wrong))
