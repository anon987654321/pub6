import { test } from 'node:test';
import assert from 'node:assert/strict';
import { proseHygiene } from './bp_hygiene.mjs';

test('ignores non-prose markup and accepts all six heading levels', () => {
  const html = '<!-- <h1>TODO</h1> --><style>.x { content: "NaN"; }</style>' +
    '<script>const value = undefined;</script><template><h1>XXX</h1></template>' +
    '<h1 title="<h3>TODO</h3>">Title</h1><h2>Section</h2><h3>Part</h3>' +
    '<h4>Detail</h4><h5>Topic</h5><h6>Note</h6><h2>Next</h2>\n';
  assert.deepEqual(proseHygiene(html), []);
});

test('reports missing or duplicate primary headings and skipped levels', () => {
  assert.match(proseHygiene('<h2>First</h2>\n').join('\n'), /expected exactly one h1, found 0/);
  assert.match(proseHygiene('<h2>First</h2><h1>Title</h1>\n').join('\n'), /first heading must be h1/);
  assert.match(proseHygiene('<h1>A</h1><h1>B</h1>\n').join('\n'), /found 2/);
  assert.match(proseHygiene('<h1>A</h1><h3>B</h3>\n').join('\n'), /h1 skips to h3/);
  assert.match(proseHygiene('<h1>A</h1><h2>B</h2><h3>C</h3><h4>D</h4><h6>E</h6>\n').join('\n'), /h4 skips to h6/);
});

test('reports unresolved prose and line hygiene', () => {
  const findings = proseHygiene('<h1>A</h1> \n<p>TODO FIXME XXX undefined NaN 【draft】</p>');
  assert.deepEqual(findings, [
    'unresolved prose markers: TODO, FIXME, XXX, undefined, NaN, 【draft】',
    'trailing whitespace: 1 line(s)',
    'missing final newline',
  ]);
});
