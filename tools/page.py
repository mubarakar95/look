"""Opens the landing page in Chrome in several ways at once and plays its demo. python3 tools/page.py [folder for pictures]"""
import functools, http.server, pathlib, sys, threading
from concurrent.futures import ThreadPoolExecutor
from playwright.sync_api import sync_playwright

site = pathlib.Path(__file__).resolve().parent.parent / "site"
out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=str(site)))
threading.Thread(target=server.serve_forever, daemon=True).start()


def open_page(name, w, h, chrome=(), demo=False, flat=None, **how):
    """flat: whether the drawn version should stand in for the 3D one. None when it depends on the machine."""
    bad = []
    with sync_playwright() as p:
        b = p.chromium.launch(channel="chrome", args=list(chrome))
        g = b.new_context(viewport={"width": w, "height": h}, **how).new_page()
        g.set_default_timeout(15000)
        g.on("console", lambda m: bad.append(m.text) if m.type == "error" else None)
        g.on("pageerror", lambda e: bad.append(str(e)))
        g.on("response", lambda r: bad.append(f"{r.status} {r.url}") if r.status >= 400 else None)
        g.goto(f"http://127.0.0.1:{server.server_port}/"); g.wait_for_timeout(500)
        if g.evaluate("document.documentElement.scrollWidth > innerWidth"): bad.append("scrolls sideways")
        if flat is not None and g.evaluate("document.documentElement.classList.contains('flat')") != flat: bad.append("the wrong version of the word is shown")
        if not g.locator("h1").is_visible(): bad.append("the title can't be seen")
        if demo:
            right = {}
            for mode in ("eyes", "head"):
                g.locator(f"input[value={mode}]").check(force=True)
                for _ in range(8):
                    t = g.locator("#tools .t", has_text=g.locator("#ask b").inner_text()).bounding_box()
                    g.mouse.move(t["x"] + t["width"] / 2, t["y"] + t["height"] / 2, steps=4); g.wait_for_timeout(1700); g.mouse.down(); g.mouse.up()
                right[mode] = int(g.locator("#score").inner_text().split(" of ")[0].split()[-1])
            print("the demo, right of 8:", right)
            if right["head"] < 7 or right["eyes"] > 3: bad.append(f"the demo does not show the difference: {right}")
        elif how.get("java_script_enabled", True):
            # the small print must not hide the eyes behind it, and the demo's screen must fit
            if not g.evaluate("getComputedStyle(document.querySelector('#foot')).backgroundColor").startswith("rgba") and not g.evaluate("document.documentElement.classList.contains('flat')"): bad.append("the footer hides the eyes")
            if g.evaluate("(() => { const r = document.querySelector('.lid3').getBoundingClientRect(); return r.left < 0 || r.right > innerWidth; })()"): bad.append("the demo's screen is cut off")
            # the three parts of the story, one after another, each readable while its button does what the words say
            for at, words, state in ((.12, "Your eyes get close", ".near"), (.56, "Your head finishes", ".on"), (.88, "A long blink presses", ".down")):
                g.evaluate(f"(() => {{ const s = document.querySelector('#how'); scrollTo({{ top: s.offsetTop + (s.offsetHeight - innerHeight) * {at}, behavior: 'instant' }}); }})()")
                try: g.wait_for_function("([t, s]) => +getComputedStyle([...document.querySelectorAll('.part')].find(p => p.textContent.includes(t))).opacity > .95 && document.querySelector('#slab ' + s)", arg=[words, state], timeout=5000)
                except Exception: bad.append(f"the story is wrong while telling: {words}")
            g.locator("#typer").scroll_into_view_if_needed(); g.wait_for_timeout(300)
            if g.locator("#keys .k").count() != 33: bad.append("the keyboard is not whole")
        else:
            for t in ("Your eyes get close", "Your head finishes", "A long blink presses"):
                if not g.get_by_text(t, exact=True).is_visible(): bad.append(f"can't read without the script: {t}")
        if not g.evaluate("[...document.images].every(i => i.complete && i.naturalWidth)"): bad.append("a picture is missing")
        if out: g.evaluate("scrollTo({top:0,behavior:'instant'})"); g.wait_for_timeout(400); g.screenshot(path=str(out / f"{name}.png"))
        b.close()
    return [f"{name}: {x}" for x in bad]


ways = [dict(name="demo", w=1440, h=900, demo=True), dict(name="wide", w=1440, h=900), dict(name="mid", w=760, h=900), dict(name="phone", w=375, h=760), dict(name="calm", w=1280, h=800, reduced_motion="reduce"),
        dict(name="no 3D", w=1280, h=800, chrome=("--disable-3d-apis",), flat=True),
        dict(name="slow chip", w=1280, h=800, chrome=("--use-angle=swiftshader", "--enable-unsafe-swiftshader"), flat=True), dict(name="no script", w=375, h=760, java_script_enabled=False)]
with ThreadPoolExecutor(4) as pool: bad = sum(pool.map(lambda k: open_page(**k), ways), [])
print("\n".join("FAIL " + x for x in bad) or f"ok   the page works in {len(ways)} different ways")
sys.exit(bool(bad))
