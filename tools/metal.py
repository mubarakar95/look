"""The page and the app draw the same eyes. This turns the page's drawing code (WebGL) into the app's (Metal), so there is one source.
python3 tools/metal.py          writes Sources/Look/EyesShader.swift
python3 tools/metal.py check    only checks that it is up to date"""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
glsl = re.search(r"const FRAG = `(.*?)`;", (root / "site/eyes.js").read_text(), re.S)[1]
body = glsl[glsl.index("const vec3 KEY"):]
for a, b in ((r"\bvec([234])", r"float\1"), (r"\bmat3\b", "float3x3"), (r"\bbvec3\b", "bool3"), (r"\batan\(", "atan2("), (r"\bnot\(c\)", "!c"), (r"inout (\w+) ", r"thread \1 &")):
    body = re.sub(a, b, body)
fixed = "".join(re.findall(r"^const float3 KEY.*?;\n|^const float2 K\[7\].*?;\n", body, re.M))
body = re.sub(r"^const float3 KEY.*?;\n|^const float2 K\[7\].*?;\n", "", body, flags=re.M)
fixed = fixed.replace("const ", "constant ").replace("float2[7](", "{").replace("));\n", ")};\n", 2) if "float2[7](" in fixed else fixed
fixed = re.sub(r"(KEY = float3\([^)]*\))\}?;", r"\1;", fixed)
body = body.replace("void main() {", "float4 run(float2 at_) {").replace("float2(gl_FragCoord.x, R.y - gl_FragCoord.y)", "at_").replace("o = float4(col, 1);", "return float4(col, 1);")
metal = f"""#include <metal_stdlib>
using namespace metal;
{fixed}struct Scene {{
float2 R, C; float S, lid, wink, pup, away, roll, yaw, ground, orb; float3 G;
{body}}};
vertex float4 corner(uint i [[vertex_id]]) {{ return float4(i == 1 ? 3. : -1., i == 2 ? 3. : -1., 0., 1.); }}
fragment float4 eyes(float4 p [[position]], constant float *v [[buffer(0)]]) {{ Scene s; s.R = float2(v[0], v[1]); s.C = float2(v[2], v[3]); s.S = v[4]; s.lid = v[5]; s.wink = v[6]; s.pup = v[7]; s.away = v[8]; s.roll = v[9]; s.yaw = v[10]; s.ground = v[11]; s.orb = v[12]; s.G = float3(v[13], v[14], v[15]); return s.run(p.xy); }}
"""
swift = '// Made by tools/metal.py from site/eyes.js. Change it there.\nlet eyesShader = #"""\n' + metal + '"""#\n'
out = root / "Sources/Look/EyesShader.swift"
if sys.argv[1:] == ["check"]:
    same = out.read_text() == swift
    print("ok   the app and the page draw the same eyes" if same else "FAIL run python3 tools/metal.py")
    sys.exit(not same)
out.write_text(swift)
