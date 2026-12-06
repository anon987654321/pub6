// Build the completed pub5.good BIZ into BIZ_OUT_DIR for operator review.
// Ported from the retired bp_build.py with the same insertion order. Content
// additions come from content_add.mjs: a leading '+' appends to the ported
// block, any other value replaces it, and govt_bergen.tech_extra is composed
// here so the FETAT facts land inside the Plattformforslag 1 group.
// Completed bases are authored as full documents and staged untouched, never
// injected. The arithmetic and typographic contracts have one owner,
// bp_check.mjs, which re-reads them from the published HTML.
// Usage: node BIZ/tools/bp_build.mjs
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { OUTPUT_DIR as OUT, SOURCE_DIR as SRC } from './paths.mjs';
import { PLANS_A } from './plans_a.mjs';
import { PLANS_B } from './plans_b.mjs';
import { ADDITIONS } from './content_add.mjs';

const PLANS = { ...PLANS_A, ...PLANS_B };
const PUB_SYRE = `${SRC}/syre.html`;
const ORDER = ['syre', 'ragnhild', 'nordvakt', 'norwegianfinancial', 'pubhealthcare',
  'govt_bergen', 'future_healthcare_os', 'neolimb'];
// Authored complete per their proposals; staged and re-verified, not injected.
const COMPLETED = new Set(['nordvakt', 'norwegianfinancial', 'future_healthcare_os', 'neolimb']);
const TITLES = {
  syre: 'SYRE™ – forretningsplan',
  ragnhild: 'Ragnhild – forretningsplan',
  nordvakt: 'NORDVAKT Arctic Systems – forretningsplan',
  norwegianfinancial: 'Norwegian Financial – forretningsplan',
  pubhealthcare: 'pub.healthcare – forretningsplan',
  govt_bergen: 'Bergen Selvstyreparti – forretningsplan',
  future_healthcare_os: 'Fremtidens helse-OS – forretningsplan',
  neolimb: 'NEOLIMB – forretningsplan',
};

mkdirSync(OUT, { recursive: true });
const occupied = ORDER.filter(name => existsSync(`${OUT}/${name}`));
if (occupied.length) {
  throw new Error('BIZ build output directories already exist for: ' + occupied.join(', ') +
    '; use a fresh empty BIZ_OUT_DIR to preserve every prior build artefact');
}

function mergeAdditions() {
  for (const [plan, fields] of Object.entries(ADDITIONS)) {
    for (const [field, value] of Object.entries(fields)) {
      if (field === 'tech_extra_fetat' || field === 'tech_extra_forslag3') continue;
      if (typeof value === 'string' && value.startsWith('+')) {
        PLANS[plan][field] = PLANS[plan][field] + value.slice(1);
      } else {
        PLANS[plan][field] = value;
      }
    }
  }
  const g = PLANS.govt_bergen;
  const anchor = '</p>\n<h3>Plattformforslag 2';
  if (!g.tech_extra.includes(anchor)) {
    throw new Error('govt_bergen: FETAT anchor not found in tech_extra');
  }
  g.tech_extra = g.tech_extra.replace(
    anchor,
    '</p>\n' + ADDITIONS.govt_bergen.tech_extra_fetat.trim() + '\n<h3>Plattformforslag 2',
  ) + ADDITIONS.govt_bergen.tech_extra_forslag3;
}
mergeAdditions();

// The SYRE fractal is the only archive artwork that ships as a plan mark: its
// SMIL animation is stripped so the printed page holds still.
function staticFractal() {
  const src = readFileSync(PUB_SYRE, 'utf8');
  const m = src.match(/<svg id="(?:fractalText|syreMark)"[\s\S]*?<\/svg>/);
  if (!m) throw new Error('SYRE source has no recoverable fractal SVG');
  return m[0]
    .replace(/<animate[^>]*?\/>/g, '')
    .replace(/<animateTransform[^>]*?\/>/g, '')
    .replace(/<animate\b[^>]*>/g, '')
    .replace('id="fractalText"', 'id="syreMark" aria-hidden="true" focusable="false"')
    .replace(/font-family="Roboto, sans-serif"/g,
      'font-family="Roboto, DejaVu Sans, sans-serif"')
    .replace("font-family=\"'Roboto', sans-serif\"",
      "font-family=\"'Roboto', 'DejaVu Sans', sans-serif\"");
}

const MARK_STYLE = 'margin:0 0 .8rem;font-size:1.5em;line-height:1.15;font-weight:800;'
  + 'letter-spacing:.02em;width:max-content;background:%s;'
  + '-webkit-background-clip:text;background-clip:text;color:transparent;'
  + 'print-color-adjust:exact;-webkit-print-color-adjust:exact;';

function escapeHtml(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function markHtml(text, className, gradient) {
  const style = gradient ? ` style="${MARK_STYLE.replace('%s', gradient)}"` : '';
  return `<p class="${className}"${style}>${escapeHtml(text)}</p>`;
}

// The mark is artwork, never a typeface for semantic headings; govt_bergen
// asked for the plain EB Garamond wordmark, so gradient is not the only skin.
function logoHtml(plan) {
  const lg = PLANS[plan].logo;
  if (!lg) return '';
  if (lg.kind === 'gradient') return markHtml(lg.text, 'mark', lg.gradient);
  if (lg.kind === 'font') return markHtml(lg.text, 'mark-brand');
  if (lg.kind === 'plain') return markHtml(lg.text, 'mark mark-plain');
  return `<div class="mark" style="width:44mm;margin:0 0 .9rem;">${staticFractal()}</div>`;
}

const SECTION_KEYS = [
  ['sammen', 'why_now'],
  ['marked', 'kundeinnsikt_gomarket'],
  ['teknologi', 'tech_extra'],
  ['modell', 'unit'],
  ['veikart', 'milestones'],
  ['finansiering', 'finance'],
  ['team', 'ekstern'],
];

function blocksFor(plan, key) {
  const p = PLANS[plan];
  if (key === 'why_now') return p.why_now.trim();
  if (key === 'kundeinnsikt_gomarket') {
    return (p.kundeinnsikt.trim() + '\n' + p.gomarket.trim()).trim();
  }
  if (key === 'finance') {
    return (p.resultat.trim() + '\n' + p.likviditet.trim() + '\n' + p.risiko.trim()).trim();
  }
  return p[key].trim();
}

// Characters the plan canon may carry: Norwegian letters, the typographic
// marks Bringhurst requires, and the symbols the budgets use.
const ALLOWED_NONASCII = new Set('æøåÆØÅÄäÖöÜüúÚ–—‐‑‘’“”…·™²₂₃³×°éÉè§«»−');

function charCheck(txt, plan, where) {
  const bad = new Map();
  for (const ch of txt) {
    if (ch.charCodeAt(0) > 127 && !ALLOWED_NONASCII.has(ch)) {
      bad.set(ch, (bad.get(ch) || 0) + 1);
    }
  }
  return [...bad.entries()].map(([c, n]) =>
    `${plan}/${where}: U+${c.charCodeAt(0).toString(16).toUpperCase().padStart(4, '0')} ${JSON.stringify(c)} ×${n}`);
}

const report = [];
const fails = [];

// A base that already carries a completion block must not receive it again:
// the injection is detected by the block's own first heading, and a base that
// already carries its logo mark or colophon keeps its own. This is what makes
// bp_build idempotent against restored bases.
function firstHeading(content) {
  const m = content.match(/<h[2-4][^>]*>([^<]{3,120})</);
  return m ? m[1].trim() : null;
}

function hasLogo(src, lgd) {
  if (!lgd) return true;
  if (lgd.kind === 'font') return src.includes('class="mark-brand"');
  if (lgd.kind === 'plain') return src.includes('mark-plain');
  if (lgd.kind === 'gradient') {
    return src.includes('-webkit-background-clip:text')
      && src.includes('>' + escapeHtml(lgd.text) + '</p>');
  }
  return src.includes('id="syreMark"');
}

for (const plan of ORDER) {
  let src = readFileSync(`${SRC}/${plan}.html`, 'utf8');
  const origTitle = (src.match(/<title>([^<]+)<\/title>/) || [])[1];
  if (origTitle !== TITLES[plan]) report.push(`${plan}: title mismatch ${JSON.stringify(origTitle)}`);

  const starts = [...src.matchAll(/<section id="([^"]+)"/g)].map(m => [m.index, m[1]]);
  if (starts.length !== 8) {
    fails.push(`${plan}: expected 8 sections, found ${starts.length} (${starts.map(s => s[1])})`);
    continue;
  }
  if (COMPLETED.has(plan)) {
    // A completed base is the finished document: stage it verbatim and audit
    // the characters it carries. Arithmetic is bp_check.mjs's, on the output.
    const body = src.replace(/base64,[^"']+/g, '');
    for (const e of charCheck(body, plan, 'full')) fails.push(e);
    mkdirSync(`${OUT}/${plan}`, { recursive: true });
    writeFileSync(`${OUT}/${plan}/${plan}.html`, src);
    report.push(`${plan}: ok (completed base staged, ${src.length} chars)`);
    continue;
  }
  const usedKeys = new Set();
  const todo = [];
  for (const [pos, sid] of starts) {
    let key = null;
    for (const [frag, k] of SECTION_KEYS) {
      if (sid.includes(frag)) { key = k; break; }
    }
    if (key === null) {
      if (sid.includes('rekraft') || sid.includes('baerekraft')) continue;
      report.push(`${plan}: no mapping for section id ${JSON.stringify(sid)}`);
      continue;
    }
    const content = blocksFor(plan, key);
    if (!content) continue;
    const fh = firstHeading(content);
    const sectionEnd = src.indexOf('</section>', pos);
    if (fh && src.slice(pos, sectionEnd).includes(fh)) {
      // injecting again would duplicate every completion section (the
      // 22-page regression)
      report.push(`${plan}: ${key} already carried by the base; not injected again`);
      usedKeys.add(key);
      continue;
    }
    todo.push([pos, key, content]);
  }
  for (const [pos, key, content] of [...todo].reverse()) {
    const endpos = src.indexOf('</section>', pos);
    if (endpos <= pos) throw new Error(`${plan}: section end not found`);
    src = src.slice(0, endpos) + '\n' + content + '\n' + src.slice(endpos);
    for (const e of charCheck(content, plan, key)) fails.push(e);
    usedKeys.add(key);
  }
  const missing = ['why_now', 'kundeinnsikt_gomarket', 'unit', 'milestones', 'finance', 'ekstern']
    .filter(k => !usedKeys.has(k));
  if (missing.length) fails.push(`${plan}: missing insertions ${missing.join(', ')}`);

  // The ragnhild base carries its own Nosifer @font-face and .mark-brand
  // rule; the base is the owner of that face, so nothing is injected here.
  const lg = logoHtml(plan);
  if (lg && !hasLogo(src, PLANS[plan].logo)) {
    const h1pos = src.indexOf('<h1');
    src = src.slice(0, h1pos) + lg + '\n' + src.slice(h1pos);
  }

  // Cosmetic normalisation of restored archive markup: CRLF and line-end
  // spaces inside the archived SVG carry no rendering meaning.
  src = src.replace(/\r\n/g, '\n').replace(/[ \t]+$/gm, '').replace(/\n{3,}/g, '\n\n');
  if (plan === 'ragnhild') {
    // The qualifier changes no meaning; removed from the preserved anlage prose.
    src = src.replace('som virkelig gjenspeiler', 'som gjenspeiler');
  }

  const lgd = PLANS[plan].logo;
  const note = lgd ? lgd.note : 'Ingen egen merkegrafikk fantes i arkivene (pub–pub3); intet er tilføyd.';
  const colo = '<p>Gjenopprettet fra pub-, pub2- og pub3-arkivene og fullført med kundeinnsikt, '
    + 'salgsspor, enhetsøkonomi, milepæler, risikomatrise og tre-års budsjetter etter '
    + 'Innovasjon Norges vurderingskriterier · november 2026.</p>\n'
    + '<p>' + note + '</p>\n';
  if (!src.includes('Gjenopprettet fra pub-, pub2- og pub3-arkivene')) {
    src = src.replace('</footer>', colo + '</footer>');
  }
  if (!src.endsWith('\n')) src += '\n';

  const body = src.replace(/base64,[^"']+/g, '');
  for (const e of charCheck(body, plan, 'full')) fails.push(e);

  mkdirSync(`${OUT}/${plan}`, { recursive: true });
  writeFileSync(`${OUT}/${plan}/${plan}.html`, src);
  // The plan folder carries only the published trio (html, svg mark, pdf), and
  // a plan whose mark is real artwork ships that artwork as the one .svg.
  if (lgd && lgd.kind === 'fractal') writeFileSync(`${OUT}/${plan}/${plan}.svg`, staticFractal());
  report.push(`${plan}: ok (${src.length} chars, logo=${lgd ? lgd.kind : 'none'})`);
}

process.stdout.write([...report, '=== FAILS ===', fails.length ? fails.join('\n') : 'NONE'].join('\n') + '\n');
if (fails.length) process.exitCode = 1;
