// Made by tools/metal.py from site/eyes.js. Change it there.
let eyesShader = #"""
#include <metal_stdlib>
using namespace metal;
constant float3 KEY = float3(-.49, .69, .53);
constant float2 K[7] = {float2(2.857,.20), float2(3.657,.98), float2(4.457,.98), float2(3.543,.13), float2(4.543,-.97), float2(3.771,-.97), float2(2.857,.05)};
struct Scene {
float2 R, C; float S, lid, wink, pup, away, roll, yaw, ground, orb; float3 G;
float hash(float3 p) { p = fract(p * .3183099 + .1); p *= 17.; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(float3 x) { float3 i = floor(x), f = fract(x); f = f * f * (3. - 2. * f);
  return mix(mix(mix(hash(i), hash(i + float3(1,0,0)), f.x), mix(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y), mix(mix(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x), mix(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y), f.z); }
// the room: dark teal, one large soft window up on the left, a thin warm strip on the right
float3 room(float3 d) { float3 c = mix(float3(.006,.03,.037), float3(.05,.17,.185), smoothstep(-.5, 1., d.y));
  float3 u = normalize(cross(float3(0,1,0), KEY)), v = cross(KEY, u); float k = dot(d, KEY); if (k > 0.) { float2 q = float2(dot(d, u), dot(d, v)) / k; float2 e = smoothstep(float2(.44,.52), float2(.36,.44), abs(q)); c += float3(3.1,3.2,3.1) * e.x * e.y * (.7 + .5 * q.y); }
  c += float3(1.3,.30,.12) * smoothstep(.72, .98, d.x) * smoothstep(.7, .1, abs(d.y)) * .5; return c; }
float3 light(float3 p, float3 n) { float3 l = G - p; float d = length(l); return float3(1.,1.02,1.) * (.98 * pow(max(0., .5 + .5 * dot(n, KEY)), 2.8) + .05) + float3(.03,.13,.15) * (.6 - .4 * n.y) + float3(.9,.25,.1) * .16 * pow(max(0., dot(n, normalize(float3(.9,.1,-.35)))), 2.) + orb * float3(2.3,.36,.11) * max(0., .25 + .75 * dot(n, l / d)) / (.35 + d * d * 1.1); }
float3x3 turn(float r, float y) { float a = cos(r), b = sin(r), c = cos(y), s = sin(y); return float3x3(float3(c,0,-s), float3(0,1,0), float3(s,0,c)) * float3x3(float3(a,b,0), float3(-b,a,0), float3(0,0,1)); }

float4 eye(float3 ro, float3 rd, float3 ce, float3x3 head, float shut) {
  float3 oc = ro - ce; float b = dot(oc, rd), c = dot(oc, oc) - 1., near = sqrt(max(0., c + 1. - b * b)), al = clamp((1. - near) * S * .95 + .5, 0., 1.); if (al <= 0.) return float4(0);
  float t = -b - sqrt(max(0., b * b - c)); float3 p = ro + rd * t, n = normalize(p - ce), h = n * head;
  float up = mix(1.02, -.25, shut), lo = mix(-1.12, -.19, shut), an = atan2(h.y, h.z), px = 1.6 / S / max(.12, length(h.yz)); float L = max(smoothstep(up - px, up + px, an), smoothstep(lo + px, lo - px, an));
  float3 w = normalize(G - ce), u = normalize(cross(float3(0,1,0), w)), v = cross(w, u), q = float3(dot(n, u), dot(n, v), dot(n, w)), col;
  float rim = length(q.xy), iris = q.z > 0. ? smoothstep(.565 + 1.5 / S, .565 - 1.5 / S, rim) : 0.;
  // the white, a little pink towards the back
  float3 li = light(p, n), white = mix(float3(.90,.89,.85), float3(.80,.50,.42), smoothstep(.35, -.55, q.z) * .8); white *= 1. - .5 * smoothstep(.66, .56, rim) * step(0., q.z); col = white * li;
  float3 nb = n;
  if (iris > 0.) { nb = normalize(n - w * .42); float3 nl = float3(dot(nb, u), dot(nb, v), dot(nb, w)), rl = refract(float3(dot(rd, u), dot(rd, v), dot(rd, w)), nl, .76); float2 ip = q.xy + rl.xy * (.72 - q.z) / rl.z; float r = length(ip) / .56, a = atan2(ip.y, ip.x); float3 ring = float3(cos(a), sin(a), 0.);
    float f1 = noise(ring * 11. + float3(0,0,r * 1.6)), f2 = noise(ring * 31. + float3(0,0,r * 2.5 + 7.)), f3 = noise(ring * 5. + float3(0,0,r * 5. + 3.)), f = f1 * .5 + f2 * .5;
    float3 ic = mix(float3(.003,.07,.085), float3(.03,.50,.47), smoothstep(.22, .85, f)); ic = mix(ic, float3(.55,.95,.80), pow(f2, 5.) * 1.6 * smoothstep(1., .5, r)); ic = mix(ic, float3(1.,.36,.12), smoothstep(pup + .27 + f3 * .16, pup + .03, r) * .85 * (.45 + f)); ic *= smoothstep(1.03, .74, r) * .92 + .08;
    float2 g = normalize(float2(dot(KEY, u), dot(KEY, v)) + 1e-4); ic *= .45 + 1.5 * pow(max(0., .5 - .62 * dot(ip / .56, g)), 1.6) + .35 * li; ic += orb * float3(.9,.2,.07) * .35 * ic; ic *= smoothstep(pup - .02, pup + .03, r); col = mix(col, ic, iris); }
  float3 rf = reflect(rd, nb); float fr = .05 + .95 * pow(clamp(1. + dot(nb, rd), 0., 1.), 5.); col += room(rf) * min(fr * mix(.55, 1., iris) + .05 + .20 * iris, .8); float3 gl = normalize(G - p); col += orb * float3(1.,.42,.2) * pow(max(0., dot(rf, gl)), 220.) * 3.;
  col *= mix(1., .34, smoothstep(.55, 0., up - an) * step(an, up)) * mix(1., .6, smoothstep(.3, 0., an - lo) * step(lo, an));      // shadow under the lids
  float3 lc = mix(float3(.95,.155,.065), float3(1.,.27,.13), smoothstep(.12, 0., abs(an - up))), ln = li * (1. - .32 * smoothstep(.07, .0, abs(an - up - .30 - .15 * h.x * h.x)) * (1. - shut)); col = mix(col, lc * ln * 1.05 + room(reflect(rd, n)) * .05, L);
  return float4(col, al); }

float box2(float2 p, float2 a, float2 b) { float2 d = abs(p - (a + b) * .5) - (b - a) * .5; return length(max(d, 0.)) + min(max(d.x, d.y), 0.); }
float arms(float2 p) { float d = dot(p - K[0], p - K[0]), s = 1.; for (int i = 0, j = 6; i < 7; j = i, i++) { float2 e = K[j] - K[i], w = p - K[i], b = w - e * clamp(dot(w, e) / dot(e, e), 0., 1.); d = min(d, dot(b, b)); bool3 c = bool3(p.y >= K[i].y, p.y < K[j].y, e.x * w.y > e.y * w.x); if (all(c) || all(!c)) s = -s; } return s * sqrt(d); }
float solid(float3 p) { float d = p.x < 0. ? min(box2(p.xy + float2(away, 0), float2(-4.07,-.97), float2(-3.457,1.786)), box2(p.xy + float2(away, 0), float2(-4.07,-.97), float2(-2.27,-.386))) : min(box2(p.xy - float2(away, 0), float2(2.27,-.97), float2(2.87,1.786)), arms(p.xy - float2(away, 0)));
  float2 w = float2(d + .07, abs(p.z + .1) - .38); return min(max(w.x, w.y), 0.) + length(max(w, 0.)) - .07; }
float4 letters(float3 ro, float3 rd, int n) { float t = (ro.z - .5) / -rd.z, m = 9.; for (int i = 0; i < n; i++) { float3 p = ro + rd * t; float d = solid(p); m = min(m, d); if (d < .0025) { float2 e = float2(.004, -.004); float3 k = normalize(e.xyy * solid(p + e.xyy) + e.yyx * solid(p + e.yyx) + e.yxy * solid(p + e.yxy) + e.xxx * solid(p + e.xxx)); float ao = .55 + .45 * smoothstep(0., .28, solid(p + k * .28)); float3 rf = reflect(rd, k); float fr = .04 + .5 * pow(clamp(1. + dot(k, rd), 0., 1.), 4.); return float4(float3(.90,.91,.87) * light(p, k) * ao * mix(.72, 1., smoothstep(-1., -.3, p.y)) + room(rf) * fr, 1.); } t += d; if (p.z < -.7) break; } return float4(float3(.6), clamp(.5 - m * S, 0., .5)); }

void scene(float3 ro, float3 rd, float2 at, float3x3 head, int n, thread float3 &col) {
  float3 a = head * float3(-1.045,0,0), b = head * float3(1.045,0,0); float sa = clamp(lid, 0., 1.), sb = clamp(lid + wink, 0., 1.); float4 A = eye(ro, rd, a, head, sa), B = eye(ro, rd, b, head, sb);
  if (away < 7. && abs(at.x) > 1.6) { float4 l = letters(ro, rd, n); col = mix(col, l.rgb, l.a); }
  if (a.z < b.z) { col = mix(col, A.rgb, A.a); col = mix(col, B.rgb, B.a); } else { col = mix(col, B.rgb, B.a); col = mix(col, A.rgb, A.a); } }

float4 run(float2 at_) {
  float2 f = at_, at = float2(f.x - C.x, C.y - f.y) / S; float3 ro = float3(0,.35,11.), rd = normalize(float3(at, 0) - ro); float3x3 head = turn(roll, yaw);
  float2 s = (f - R * .5) / R.y; float3 back = mix(float3(.0040,.0305,.040), float3(.011,.070,.078), exp(-dot(at * float2(.17,.36), at * float2(.17,.36)))), col = back; float3 g = G - ro; float along = dot(g, rd), miss = length(g - rd * along);
  if (ground > 0. && rd.y < -.03) { float t = (-1.0 - ro.y) / rd.y; float3 p = ro + rd * t; float fade = ground * smoothstep(-3.6, -.4, p.z) * smoothstep(6.5, 2.2, p.z) * smoothstep(7.5, 4., abs(p.x)), sh = 1.;
    for (int i = 0; i < 2; i++) { float3 d = float3(i == 0 ? -1.045 : 1.045, 0, 0) - p; float l = length(d); sh *= 1. - .75 * clamp(d.y / l / (l * l), 0., 1.); } float w = away < 7. ? solid(float3(p.x, -.93, p.z)) : 9.; sh *= mix(1., .30 + .70 * smoothstep(-.05, .8, w), .8);
    float3 fl = back * 1.9 * sh + orb * float3(1.,.2,.08) * .16 / (.4 + dot(G - p, G - p)) * sh; float3 rr = float3(rd.x, -rd.y, rd.z), rc = fl, q = p - rr * 9.; scene(q, rr, float2(p.x, 0), head, 26, rc); fl = mix(fl, rc, .26 * smoothstep(3.2, -.2, p.z)); col = mix(col, fl, fade); }
  scene(ro, rd, at, head, 44, col);
  float ball = clamp((.085 - miss) * S * .8 + .5, 0., 1.) * orb; col += orb * float3(1.1,.15,.045) * (.020 / (miss * miss + .02) * .12 + .16 * exp(-miss * 3.2)); col = mix(col, float3(2.1,.17,.045) * (1.25 - .5 * miss / .085), ball);
  col = col * (2.51 * col + .03) / (col * (2.43 * col + .59) + .14); col = pow(clamp(col, 0., 1.), float3(1. / 2.2)); col += (hash(float3(f, 1.)) - .5) / 200.; return float4(col, 1);
}};
vertex float4 corner(uint i [[vertex_id]]) { return float4(i == 1 ? 3. : -1., i == 2 ? 3. : -1., 0., 1.); }
fragment float4 eyes(float4 p [[position]], constant float *v [[buffer(0)]]) { Scene s; s.R = float2(v[0], v[1]); s.C = float2(v[2], v[3]); s.S = v[4]; s.lid = v[5]; s.wink = v[6]; s.pup = v[7]; s.away = v[8]; s.roll = v[9]; s.yaw = v[10]; s.ground = v[11]; s.orb = v[12]; s.G = float3(v[13], v[14], v[15]); return s.run(p.xy); }
"""#
