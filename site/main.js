{
const $ = (q, r = document) => r.querySelector(q), $$ = (q, r = document) => [...r.querySelectorAll(q)], calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const svg = (n, a, t) => { const e = document.createElementNS('http://www.w3.org/2000/svg', n); for (const k in a) e.setAttribute(k, a[k]); if (t != null) e.textContent = t; return e; };

// the two o's look at whatever the visitor points at
const word = $('#word'), look = (x, y) => { const m = word.getScreenCTM(); if (!m) return; for (const e of $$('.eye', word)) { const cx = +e.dataset.x, cy = +e.dataset.y, dx = (x - m.e) / m.a - cx, dy = (y - m.f) / m.d - cy, d = Math.hypot(dx, dy) || 1, r = Math.min(68, d * .22); $('.pupil', e).setAttribute('transform', `translate(${dx / d * r} ${dy / d * r})`); } };
const shut = () => { $('#eyes').classList.add('shut'); setTimeout(() => $('#eyes').classList.remove('shut'), 420); };
addEventListener('pointermove', e => look(e.clientX, e.clientY), { passive: true }); requestAnimationFrame(() => { const b = word.getBoundingClientRect(); look(b.left + b.width * .44, b.bottom + 240); });

// a mail window with small buttons, and the app's own pointing rules in a few lines
const names = ['Reply', 'Forward', 'Archive', 'Move', 'Flag', 'Mute', 'Print', 'Delete'], desk = $('#desk'), tools = $('#tools'), mail = $('#mail'), CM = 38, MISS = 1.4 * CM;
const make = (c, t) => { const e = document.createElement('div'); e.className = c; e.textContent = t; return e; };
for (const n of names) tools.append(make('t', n));
for (const [who, what] of [['Amal', 'Photos from the weekend'], ['Library', 'Two books are due on Friday'], ['Joseph', 'Can you check the second page?'], ['Clinic', 'Your visit is on Monday at ten'], ['Mina', 'Dinner at our place?'], ['Bank', 'Your monthly statement is ready']]) { const r = make('row', ''); const b = document.createElement('b'), e = document.createElement('em'); b.textContent = who; e.textContent = what; r.append(b, e, make('t', 'Open'), make('t', 'Pin')); mail.append(r); }
const buttons = $$('.t', desk); let mode = 'head', at = null, bias = { x: MISS * .8, y: MISS * .6 }, fix = 0, rest = 0, raw = null, cross = null, caught = null, goal = buttons[2], human = false, tries = 0, right = 0, last = 0, wait = 0, run = false;
const boxes = () => { const d = desk.getBoundingClientRect(); return buttons.map(b => { const r = b.getBoundingClientRect(); return { b, x: r.left - d.left, y: r.top - d.top, w: r.width, h: r.height }; }).filter(r => r.y < d.height); };
const edge = (r, p) => Math.hypot(Math.max(r.x - p.x, 0, p.x - r.x - r.w), Math.max(r.y - p.y, 0, p.y - r.y - r.h)), centre = r => ({ x: r.x + r.w / 2, y: r.y + r.h / 2 });
const gone = () => { const a = Math.random() * 6.283; bias = { x: Math.cos(a) * MISS, y: Math.sin(a) * MISS }; fix = 0; rest = 0; };
const step = t => {
  if (!run) return; requestAnimationFrame(step); const dt = Math.min(.05, (t - last) / 1000); last = t; const all = boxes();
  if (!human) { wait += dt; const g = all.find(r => r.b === goal); if (!g) return; const c = centre(g); at = at || { x: c.x + 160, y: c.y + 190 }; at.x += (c.x - at.x) * dt * 3.2; at.y += (c.y - at.y) * dt * 3.2; if (wait > 3) { wait = 0; press(true); } }
  if (!at) return; rest += dt; if (mode === 'head' && rest > .45) fix = Math.min(1, fix + dt * 1.1); const k = 1 - fix, w = { x: at.x + bias.x * k + (Math.random() - .5) * 26 * (k * .8 + .2), y: at.y + bias.y * k + (Math.random() - .5) * 26 * (k * .8 + .2) };
  raw = raw ? { x: raw.x + (w.x - raw.x) * .16, y: raw.y + (w.y - raw.y) * .16 } : w; const pull = r => { const c = centre(r); return edge(r, raw) + .22 * Math.min(4 * CM, Math.hypot(raw.x - c.x, raw.y - c.y)); };
  let best = null; if (mode === 'eyes') best = all.find(r => edge(r, raw) === 0) || null; else { const near = all.filter(r => edge(r, raw) < 2 * CM).sort((a, b) => pull(a) - pull(b)); best = near[0] || null; const was = all.find(r => r.b === caught); if (was && best && best.b !== caught && pull(was) - pull(best) < (fix > .3 ? 5 : 13)) best = was; }
  caught = best && best.b; buttons.forEach(b => b.classList.toggle('on', b === caught)); const to = best && mode !== 'eyes' ? centre(best) : raw; cross = cross ? { x: cross.x + (to.x - cross.x) * .3, y: cross.y + (to.y - cross.y) * .3 } : { ...to };
  $('#cross').style.transform = `translate(${cross.x}px,${cross.y}px)`; const tag = $('#tag'); tag.style.visibility = best && mode !== 'eyes' ? 'visible' : 'hidden'; if (best) { tag.textContent = best.b.textContent; const x = Math.min(Math.max(best.x + best.w / 2 - tag.offsetWidth / 2, 6), desk.clientWidth - tag.offsetWidth - 6); tag.style.transform = `translate(${x}px,${best.y > 48 ? best.y - 42 : best.y + best.h + 12}px)`; }
};
const say = () => { $('#ask b').textContent = goal.textContent; };
const press = auto => { shut(); if (caught) { const b = caught; b.classList.add('hit'); setTimeout(() => b.classList.remove('hit'), 380); } if (!auto) { tries++; if (caught === goal) right++; $('#score').textContent = `${caught === goal ? 'Right.' : caught ? `That pressed ${caught.textContent}.` : 'Nothing was there.'} ${right} of ${tries} right this way.`; } const pick = buttons.slice(0, names.length).filter(b => b !== goal); goal = pick[Math.floor(Math.random() * pick.length)]; say(); gone(); };
const point = e => { const d = desk.getBoundingClientRect(), p = { x: e.clientX - d.left, y: e.clientY - d.top }; if (!human || !at || Math.hypot(p.x - at.x, p.y - at.y) > 55) gone(); else if (Math.hypot(p.x - at.x, p.y - at.y) > 3) rest = Math.min(rest, .3); human = true; at = p; };
desk.addEventListener('pointermove', point); desk.addEventListener('click', e => { if (e.detail && e.pointerType === 'touch') return point(e); press(false); }); $('#blink').addEventListener('click', () => { if (!human) { human = true; } press(false); });
$$('input[name=mode]').forEach(i => i.addEventListener('change', () => { mode = i.value; tries = right = 0; gone(); $('#score').textContent = { eyes: 'No help now. Try to hit one.', magnet: 'The nearest button pulls the crosshair in.', head: 'Rest on a button and watch it close in.' }[mode]; }));
new IntersectionObserver(e => { const now = e[0].isIntersecting; if (now && !run) { run = true; last = performance.now(); requestAnimationFrame(step); } run = now; }).observe(desk); if (calm) { human = true; const s = () => { const g = boxes().find(r => r.b === goal); if (g) at = centre(g); }; s(); }

// 15 real people: later days, first network and now
const before = [2.47, 2.27, 2.31, 2.33, 2.75, 2.59, 3.06, 5.82, 5.18, 4.29, 3.78, 4.17, 4.91, 5.08, 2.03], now = [1.64, 1.89, 1.69, 1.85, 2.34, 1.80, 2.22, 4.64, 3.93, 3.02, 2.58, 2.75, 3.88, 3.56, 1.57], rows = before.map((b, i) => [b, now[i], i + 1]).sort((a, b) => a[1] - b[1]);
for (const [b, n, i] of rows) { const r = $('#table tbody').insertRow(); [i, b.toFixed(2) + ' cm', n.toFixed(2) + ' cm'].forEach(v => r.insertCell().textContent = v); }
const chart = $('#people'), draw = () => { const W = chart.clientWidth, L = 8, R = 16, x = v => L + v / 6 * (W - L - R), top = 42, h = 26; if (!W) return; chart.setAttribute('viewBox', `0 0 ${W} 490`); chart.replaceChildren();
  for (let c = 0; c <= 6; c++) chart.append(svg('line', { x1: x(c), x2: x(c), y1: top - 8, y2: top + 15 * h, stroke: '#d4e1dd' }), svg('text', { x: x(c), y: top + 15 * h + 20, 'text-anchor': c === 6 ? 'end' : c ? 'middle' : 'start', fill: '#48666b' }, c));
  rows.forEach(([b, n, i], k) => { const y = top + k * h + 10, g = svg('g'); g.append(svg('title', {}, `Person ${i}: ${b.toFixed(2)} cm before, ${n.toFixed(2)} cm now`), svg('rect', { x: 0, y: y - 13, width: W, height: h, fill: 'transparent' }), svg('line', { x1: x(n), x2: x(b), y1: y, y2: y, stroke: '#a9bfba', 'stroke-width': 3 }), svg('circle', { cx: x(b), cy: y, r: 6, fill: '#fff', stroke: '#48666b', 'stroke-width': 2.5 }), svg('circle', { cx: x(n), cy: y, r: 7.5, fill: '#d9421f' })); chart.append(g); });
  chart.append(svg('text', { x: L, y: top + 15 * h + 42, fill: '#48666b' }, 'Centimetres away from where the person looked'), svg('text', { x: x(rows[0][1]), y: 20, 'text-anchor': 'end', fill: '#b8330f', 'font-weight': 700 }, 'Now'), svg('text', { x: x(rows[0][0]) + 4, y: 20, fill: '#48666b', 'font-weight': 700 }, 'First network')); };
const size = new ResizeObserver(draw); size.observe(chart);
}
