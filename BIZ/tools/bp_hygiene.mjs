// Prose and heading checks for BIZ's generated static HTML, not a general HTML parser.
export function proseHygiene(html) {
  const findings = [];
  const headings = [];
  const markup = /<!--[\s\S]*?-->|<(script|style|template)\b(?:[^>"']|"[^"]*"|'[^']*')*>[\s\S]*?<\/\1\s*>|<\/?([a-z][\w:-]*)\b(?:[^>"']|"[^"]*"|'[^']*')*>|<![^>]*>/gi;
  const prose = html.replace(markup, (tag, _raw, name) => {
    if (name && /^h[1-6]$/i.test(name) && !tag.startsWith('</')) headings.push(Number(name[1]));
    return ' ';
  });

  const h1s = headings.filter(level => level === 1).length;
  if (h1s !== 1) findings.push('heading structure: expected exactly one h1, found ' + h1s);
  if (headings.length && headings[0] !== 1) findings.push('heading structure: first heading must be h1');
  for (let i = 1; i < headings.length; i++) {
    if (headings[i] > headings[i - 1] + 1) {
      findings.push('heading structure: h' + headings[i - 1] + ' skips to h' + headings[i]);
    }
  }

  const markers = [...new Set(prose.match(/\b(?:TODO|FIXME|XXX|undefined|NaN)\b|【[^】]*】/g) || [])];
  if (markers.length) findings.push('unresolved prose markers: ' + markers.join(', '));
  const trailing = html.split(/\r?\n/).filter(line => /[ \t]+$/.test(line)).length;
  if (trailing) findings.push('trailing whitespace: ' + trailing + ' line(s)');
  if (!html.endsWith('\n')) findings.push('missing final newline');
  return findings;
}
