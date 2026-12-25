// The word "Look" in 3D, traced per pixel on the graphics chip. No library: two glass eyes, five solid strokes, one glowing dot that lights them.
const FRAG = `#version 300 es
precision highp float;
uniform vec2 R, C; uniform float S, T, lid, wink, pup, away, roll, yaw, ground, orb; uniform vec3 G; out vec4 o;
const vec3 KEY = vec3(-.49, .69, .53);
float hash(vec3 p) { p = fract(p * .3183099 + .1); p *= 17.; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) { vec3 i = floor(x), f = fract(x); f = f * f * (3. - 2. * f);
  return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y), mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z); }
// the room: dark teal, one large soft window up on the left, a thin warm strip on the right
vec3 room(vec3 d) { vec3 c = mix(vec3(.006,.03,.037), vec3(.05,.17,.185), smoothstep(-.5, 1., d.y));
  vec3 u = normalize(cross(vec3(0,1,0), KEY)), v = cross(KEY, u); float k = dot(d, KEY); if (k > 0.) { vec2 q = vec2(dot(d, u), dot(d, v)) / k; vec2 e = smoothstep(vec2(.44,.52), vec2(.36,.44), abs(q)); c += vec3(3.1,3.2,3.1) * e.x * e.y * (.7 + .5 * q.y); }
  c += vec3(1.3,.30,.12) * smoothstep(.72, .98, d.x) * smoothstep(.7, .1, abs(d.y)) * .5; return c; }
vec3 light(vec3 p, vec3 n) { vec3 l = G - p; float d = length(l); return vec3(1.,1.02,1.) * (.98 * pow(max(0., .5 + .5 * dot(n, KEY)), 2.8) + .05) + vec3(.03,.13,.15) * (.6 - .4 * n.y) + vec3(.9,.25,.1) * .16 * pow(max(0., dot(n, normalize(vec3(.9,.1,-.35)))), 2.) + orb * vec3(2.3,.36,.11) * max(0., .25 + .75 * dot(n, l / d)) / (.35 + d * d * 1.1); }
mat3 turn(float r, float y) { float a = cos(r), b = sin(r), c = cos(y), s = sin(y); return mat3(vec3(c,0,-s), vec3(0,1,0), vec3(s,0,c)) * mat3(vec3(a,b,0), vec3(-b,a,0), vec3(0,0,1)); }

vec4 eye(vec3 ro, vec3 rd, vec3 ce, mat3 head, float shut) {
  vec3 oc = ro - ce; float b = dot(oc, rd), c = dot(oc, oc) - 1., near = sqrt(max(0., c + 1. - b * b)), al = clamp((1. - near) * S * .95 + .5, 0., 1.); if (al <= 0.) return vec4(0);
  float t = -b - sqrt(max(0., b * b - c)); vec3 p = ro + rd * t, n = normalize(p - ce), h = n * head;
  float up = mix(1.02, -.25, shut), lo = mix(-1.12, -.19, shut), an = atan(h.y, h.z), px = 1.6 / S / max(.12, length(h.yz)); float L = max(smoothstep(up - px, up + px, an), smoothstep(lo + px, lo - px, an));
  vec3 w = normalize(G - ce), u = normalize(cross(vec3(0,1,0), w)), v = cross(w, u), q = vec3(dot(n, u), dot(n, v), dot(n, w)), col;
  float rim = length(q.xy), iris = q.z > 0. ? smoothstep(.565 + 1.5 / S, .565 - 1.5 / S, rim) : 0.;
  // the white, a little pink towards the back
  vec3 li = light(p, n), white = mix(vec3(.90,.89,.85), vec3(.80,.50,.42), smoothstep(.35, -.55, q.z) * .8); white *= 1. - .5 * smoothstep(.66, .56, rim) * step(0., q.z); col = white * li;
  vec3 nb = n;
  if (iris > 0.) { nb = normalize(n - w * .42); vec3 nl = vec3(dot(nb, u), dot(nb, v), dot(nb, w)), rl = refract(vec3(dot(rd, u), dot(rd, v), dot(rd, w)), nl, .76); vec2 ip = q.xy + rl.xy * (.72 - q.z) / rl.z; float r = length(ip) / .56, a = atan(ip.y, ip.x); vec3 ring = vec3(cos(a), sin(a), 0.);
    float f1 = noise(ring * 11. + vec3(0,0,r * 1.6)), f2 = noise(ring * 31. + vec3(0,0,r * 2.5 + 7.)), f3 = noise(ring * 5. + vec3(0,0,r * 5. + 3.)), f = f1 * .5 + f2 * .5;
    vec3 ic = mix(vec3(.003,.07,.085), vec3(.03,.50,.47), smoothstep(.22, .85, f)); ic = mix(ic, vec3(.55,.95,.80), pow(f2, 5.) * 1.6 * smoothstep(1., .5, r)); ic = mix(ic, vec3(1.,.36,.12), smoothstep(pup + .27 + f3 * .16, pup + .03, r) * .85 * (.45 + f)); ic *= smoothstep(1.03, .74, r) * .92 + .08;
    vec2 g = normalize(vec2(dot(KEY, u), dot(KEY, v)) + 1e-4); ic *= .45 + 1.5 * pow(max(0., .5 - .62 * dot(ip / .56, g)), 1.6) + .35 * li; ic += orb * vec3(.9,.2,.07) * .35 * ic; ic *= smoothstep(pup - .02, pup + .03, r); col = mix(col, ic, iris); }
  vec3 rf = reflect(rd, nb); float fr = .05 + .95 * pow(clamp(1. + dot(nb, rd), 0., 1.), 5.); col += room(rf) * min(fr * mix(.55, 1., iris) + .05 + .20 * iris, .8); vec3 gl = normalize(G - p); col += orb * vec3(1.,.42,.2) * pow(max(0., dot(rf, gl)), 220.) * 3.;
  col *= mix(1., .34, smoothstep(.55, 0., up - an) * step(an, up)) * mix(1., .6, smoothstep(.3, 0., an - lo) * step(lo, an));      // shadow under the lids
  vec3 lc = mix(vec3(.95,.155,.065), vec3(1.,.27,.13), smoothstep(.12, 0., abs(an - up))), ln = li * (1. - .32 * smoothstep(.07, .0, abs(an - up - .30 - .15 * h.x * h.x)) * (1. - shut)); col = mix(col, lc * ln * 1.05 + room(reflect(rd, n)) * .05, L);
  return vec4(col, al); }

float box2(vec2 p, vec2 a, vec2 b) { vec2 d = abs(p - (a + b) * .5) - (b - a) * .5; return length(max(d, 0.)) + min(max(d.x, d.y), 0.); }
const vec2 K[7] = vec2[7](vec2(2.857,.20), vec2(3.657,.98), vec2(4.457,.98), vec2(3.543,.13), vec2(4.543,-.97), vec2(3.771,-.97), vec2(2.857,.05));
float arms(vec2 p) { float d = dot(p - K[0], p - K[0]), s = 1.; for (int i = 0, j = 6; i < 7; j = i, i++) { vec2 e = K[j] - K[i], w = p - K[i], b = w - e * clamp(dot(w, e) / dot(e, e), 0., 1.); d = min(d, dot(b, b)); bvec3 c = bvec3(p.y >= K[i].y, p.y < K[j].y, e.x * w.y > e.y * w.x); if (all(c) || all(not(c))) s = -s; } return s * sqrt(d); }
float solid(vec3 p) { float d = p.x < 0. ? min(box2(p.xy + vec2(away, 0), vec2(-4.07,-.97), vec2(-3.457,1.786)), box2(p.xy + vec2(away, 0), vec2(-4.07,-.97), vec2(-2.27,-.386))) : min(box2(p.xy - vec2(away, 0), vec2(2.27,-.97), vec2(2.87,1.786)), arms(p.xy - vec2(away, 0)));
  vec2 w = vec2(d + .07, abs(p.z + .1) - .38); return min(max(w.x, w.y), 0.) + length(max(w, 0.)) - .07; }
vec4 letters(vec3 ro, vec3 rd, int n) { float t = (ro.z - .5) / -rd.z, m = 9.; for (int i = 0; i < n; i++) { vec3 p = ro + rd * t; float d = solid(p); m = min(m, d); if (d < .0025) { vec2 e = vec2(.004, -.004); vec3 k = normalize(e.xyy * solid(p + e.xyy) + e.yyx * solid(p + e.yyx) + e.yxy * solid(p + e.yxy) + e.xxx * solid(p + e.xxx)); float ao = .55 + .45 * smoothstep(0., .28, solid(p + k * .28)); vec3 rf = reflect(rd, k); float fr = .04 + .5 * pow(clamp(1. + dot(k, rd), 0., 1.), 4.); return vec4(vec3(.90,.91,.87) * light(p, k) * ao * mix(.72, 1., smoothstep(-1., -.3, p.y)) + room(rf) * fr, 1.); } t += d; if (p.z < -.7) break; } return vec4(vec3(.6), clamp(.5 - m * S, 0., .5)); }

void scene(vec3 ro, vec3 rd, vec2 at, mat3 head, int n, inout vec3 col) {
  vec3 a = head * vec3(-1.045,0,0), b = head * vec3(1.045,0,0); float sa = clamp(lid, 0., 1.), sb = clamp(lid + wink, 0., 1.); vec4 A = eye(ro, rd, a, head, sa), B = eye(ro, rd, b, head, sb);
  if (away < 7. && abs(at.x) > 1.6) { vec4 l = letters(ro, rd, n); col = mix(col, l.rgb, l.a); }
  if (a.z < b.z) { col = mix(col, A.rgb, A.a); col = mix(col, B.rgb, B.a); } else { col = mix(col, B.rgb, B.a); col = mix(col, A.rgb, A.a); } }

void main() {
  vec2 f = vec2(gl_FragCoord.x, R.y - gl_FragCoord.y), at = vec2(f.x - C.x, C.y - f.y) / S; vec3 ro = vec3(0,.35,11.), rd = normalize(vec3(at, 0) - ro); mat3 head = turn(roll, yaw);
  vec2 s = (f - R * .5) / R.y; vec3 back = mix(vec3(.0040,.0305,.040), vec3(.011,.070,.078), exp(-dot(at * vec2(.17,.36), at * vec2(.17,.36)))), col = back; vec3 g = G - ro; float along = dot(g, rd), miss = length(g - rd * along);
  if (ground > 0. && rd.y < -.03) { float t = (-1.0 - ro.y) / rd.y; vec3 p = ro + rd * t; float fade = ground * smoothstep(-3.6, -.4, p.z) * smoothstep(6.5, 2.2, p.z) * smoothstep(7.5, 4., abs(p.x)), sh = 1.;
    for (int i = 0; i < 2; i++) { vec3 d = vec3(i == 0 ? -1.045 : 1.045, 0, 0) - p; float l = length(d); sh *= 1. - .75 * clamp(d.y / l / (l * l), 0., 1.); } float w = away < 7. ? solid(vec3(p.x, -.93, p.z)) : 9.; sh *= mix(1., .30 + .70 * smoothstep(-.05, .8, w), .8);
    vec3 fl = back * 1.9 * sh + orb * vec3(1.,.2,.08) * .16 / (.4 + dot(G - p, G - p)) * sh; vec3 rr = vec3(rd.x, -rd.y, rd.z), rc = fl, q = p - rr * 9.; scene(q, rr, vec2(p.x, 0), head, 26, rc); fl = mix(fl, rc, .26 * smoothstep(3.2, -.2, p.z)); col = mix(col, fl, fade); }
  scene(ro, rd, at, head, 44, col);
  float ball = clamp((.085 - miss) * S * .8 + .5, 0., 1.) * orb; col += orb * vec3(1.1,.15,.045) * (.020 / (miss * miss + .02) * .12 + .16 * exp(-miss * 3.2)); col = mix(col, vec3(2.1,.17,.045) * (1.25 - .5 * miss / .085), ball);
  col = col * (2.51 * col + .03) / (col * (2.43 * col + .59) + .14); col = pow(clamp(col, 0., 1.), vec3(1. / 2.2)); col += (hash(vec3(f, 1.)) - .5) / 200.; o = vec4(col, 1);
}`;

export function start(canvas, state) {
  const gl = canvas.getContext('webgl2', { antialias: false, alpha: false, powerPreference: 'high-performance', failIfMajorPerformanceCaveat: true }); if (!gl) return null;
  const chip = gl.getExtension('WEBGL_debug_renderer_info'); if (chip && /swiftshader|llvmpipe|softpipe|software|basic render/i.test(gl.getParameter(chip.UNMASKED_RENDERER_WEBGL))) return null;      // no graphics chip: show the drawn word instead
  const add = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
  const p = gl.createProgram(); gl.attachShader(p, add(gl.VERTEX_SHADER, '#version 300 es\nvoid main(){vec2 p=vec2(gl_VertexID==1?3:-1,gl_VertexID==2?3:-1);gl_Position=vec4(p,0,1);}')); gl.attachShader(p, add(gl.FRAGMENT_SHADER, FRAG)); gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p)); gl.useProgram(p); gl.bindVertexArray(gl.createVertexArray());
  const u = {}; for (const n of ['R', 'C', 'S', 'T', 'lid', 'wink', 'pup', 'away', 'roll', 'yaw', 'ground', 'orb', 'G']) u[n] = gl.getUniformLocation(p, n);
  let q = Math.min(devicePixelRatio || 1, 1.75), slow = 16, seen = 0, spent = 0;
  // `ms` is the time since the last picture. When the chip can't keep up it draws fewer pixels, and if even that is too slow it gives up and returns 0
  return (ms) => { if (ms > 0 && ms < 900) { seen++; spent += ms; slow += (ms - slow) * .08; if (seen > 6 && spent > 700) { if (slow > 60 && q <= .6) return 0; if (slow > 24 && q > .6) { q = Math.max(.55, q * (slow > 60 ? .55 : .82)); slow = 16; } seen = spent = 0; } }
    const w = canvas.clientWidth, h = canvas.clientHeight, W = Math.round(w * q), H = Math.round(h * q); if (canvas.width !== W || canvas.height !== H) { canvas.width = W; canvas.height = H; } gl.viewport(0, 0, W, H);
    gl.uniform2f(u.R, W, H); gl.uniform2f(u.C, state.cx * q, state.cy * q); gl.uniform1f(u.S, state.s * q); for (const n of ['lid', 'wink', 'pup', 'away', 'roll', 'yaw', 'ground', 'orb']) gl.uniform1f(u[n], state[n]); gl.uniform3f(u.G, ...state.g); gl.drawArrays(gl.TRIANGLES, 0, 3); return q; };
}
