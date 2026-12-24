"""Opens the landing page in Chrome at three widths and plays its demo. python3 tools/page.py [folder for pictures]"""
import functools, http.server, pathlib, sys, threading
from playwright.sync_api import sync_playwright

site = pathlib.Path(__file__).resolve().parent.parent / "site"
out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=str(site)))
threading.Thread(target=server.serve_forever, daemon=True).start()
bad = []
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    for name, w, h in (("wide", 1440, 900), ("mid", 760, 900), ("phone", 375, 800)):
        g = b.new_page(viewport={"width": w, "height": h})
        g.on("console", lambda m: bad.append(m.text) if m.type == "error" else None)
        g.on("pageerror", lambda e: bad.append(str(e)))
        g.on("response", lambda r: bad.append(f"{r.status} {r.url}") if r.status >= 400 else None)
        g.goto(f"http://127.0.0.1:{server.server_port}/")
        if g.evaluate("document.documentElement.scrollWidth > innerWidth"): bad.append(f"{name}: scrolls sideways")
        if name == "wide":
            right = {}
            for mode in ("eyes", "head"):
                g.locator(f"input[value={mode}]").check(force=True)
                for _ in range(8):
                    t = g.locator("#tools .t", has_text=g.locator("#ask b").inner_text()).bounding_box()
                    g.mouse.move(t["x"] + t["width"] / 2, t["y"] + t["height"] / 2, steps=4); g.wait_for_timeout(1700); g.mouse.down(); g.mouse.up()
                right[mode] = int(g.locator("#score").inner_text().split(" of ")[0].split()[-1])
            print("the demo, right of 8:", right)
            if right["head"] < 7 or right["eyes"] > 3: bad.append(f"the demo does not show the difference: {right}")
        g.locator(".typing img").scroll_into_view_if_needed(); g.wait_for_timeout(300)
        if not g.evaluate("[...document.images].every(i => i.complete && i.naturalWidth)"): bad.append(f"{name}: a picture is missing")
        if out: g.evaluate("scrollTo(0,0)"); g.screenshot(path=str(out / f"{name}_all.png"), full_page=True)
    b.close()
print("\n".join("FAIL " + x for x in bad) or "ok   the page works at three widths")
sys.exit(bool(bad))
