'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { existsSync } = require('node:fs')
const { Then } = require('@cucumber/cucumber')

const P = 'fix-sponsors-page-cta-and-analytics'
const PAGE = `features/steps/${P}__driver/page_test.exs`
const JOURNEY = `features/steps/${P}__driver/journey_test.exs`
const COVERAGE = `features/steps/${P}__driver/coverage.exs`
const TIMEOUT = { timeout: 115000 }
const runs = new Map()

function mix(args, env) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: 110000,
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives, ...env },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  return { output, status: result.status }
}

// One `mix test --trace <file>` run per file, shared by the steps that read it.
function mixTest(file, browser) {
  if (runs.has(file)) return runs.get(file)
  const args = ['test', '--trace']
  if (browser) args.push('--include', 'feature')
  args.push(file)
  const run = mix(args, browser ? { FEATURE_TESTS: 'true' } : {})
  run.summary = run.output.match(/(\d+) tests?, (\d+) failures?/)
  runs.set(file, run)
  return run
}

function assertPassed(file, run) {
  const where = `${P}: ran "mix test --trace ${file}" (exit ${run.status}); output:\n${run.output.slice(-4000)}`
  assert.ok(run.summary, `${P}: no ExUnit summary. ${where}`)
  assert.ok(Number(run.summary[1]) > 0, `${P}: no test ran. ${where}`)
  assert.equal(Number(run.summary[2]), 0, `${P}: tests failed. ${where}`)
  assert.equal(run.status, 0, `${P}: nonzero exit. ${where}`)
}

// The JSON printed after `marker`. With --trace the line starts with the test
// name, so the marker is looked for inside the line.
function printed(file, marker, run) {
  const line = run.output
    .split('\n')
    .find((candidate) => candidate.includes(`${marker} `))
  assert.ok(
    line,
    `${P}: ${file} printed no ${marker} line (exit ${run.status}); output:\n${run.output.slice(-4000)}`
  )
  return JSON.parse(line.slice(line.indexOf(`${marker} `) + marker.length + 1))
}

function observed(file, marker, browser) {
  const run = mixTest(file, browser)
  assertPassed(file, run)
  return printed(file, marker, run)
}

// Runs the controller tests on the real page and on each broken one.
function coverage(file, breaks) {
  const args = ['do', 'ecto.create', '--quiet', '+', 'ecto.migrate', '--quiet']
  args.push('+', 'run', COVERAGE)
  const run = mix(args, {
    SPONSORS_TESTS: file,
    SPONSORS_BREAKS: JSON.stringify(breaks),
  })
  return printed(COVERAGE, 'SPONSORS_COVERAGE', run)
}

const page = () => observed(PAGE, 'SPONSORS_OBSERVED', false)

const escape = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')

// True when each price stands next to its own period. Both pairs must read in
// the same order (price first or period first), so swapped prices do not pass.
function paired(text, pairs) {
  const gap = '[^$]{0,60}?'
  return [false, true].some((periodFirst) =>
    pairs.every(([price, period]) => {
      const [first, second] = periodFirst ? [period, price] : [price, period]
      return new RegExp(`${escape(first)}${gap}${escape(second)}`).test(text)
    })
  )
}

Then(
  `${P}: GET \\/sponsors links {string} and shows the plain text {string} on that link`,
  TIMEOUT,
  function (href, address) {
    const links = page().mailto_links
    assert.ok(
      links.some((link) => link.href === href && link.text.includes(address)),
      `${P}: no ${href} link showing ${address}; mailto links: ${JSON.stringify(links)}`
    )
  }
)

Then(
  `${P}: the page prices {string} for {string} or {string} for {string}`,
  TIMEOUT,
  function (price, period, otherPrice, otherPeriod) {
    const text = page().main_text
    assert.ok(
      paired(text, [
        [price, period],
        [otherPrice, otherPeriod],
      ]),
      `${P}: expected ${price} for ${period} or ${otherPrice} for ${otherPeriod} in: ${text}`
    )
  }
)

Then(
  `${P}: the page offers a rotating Drop sidebar with up to {int} sponsors`,
  TIMEOUT,
  function (count) {
    const text = page().main_text
    for (const pattern of [
      /rotat/i,
      /drop sidebar/i,
      new RegExp(`up to ${count}\\b`, 'i'),
    ]) {
      assert.match(text, pattern, `${P}: page text lacks ${pattern}: ${text}`)
    }
  }
)

Then(
  `${P}: the response contains none of {string}, {string} and {string}`,
  TIMEOUT,
  function (first, second, third) {
    const { html } = page()
    for (const removed of [first, second, third]) {
      assert.ok(
        !html.includes(removed),
        `${P}: GET /sponsors still contains "${removed}"`
      )
    }
  }
)

Then(
  `${P}: the figures left are captioned {string} and {string}, each with a labelled diagram`,
  TIMEOUT,
  function (first, second) {
    const { figures } = page()
    for (const name of [first, second]) {
      assert.ok(
        figures.some(
          (figure) => figure.caption.startsWith(name) && figure.label.trim()
        ),
        `${P}: no labelled "${name}" diagram in ${JSON.stringify(figures)}`
      )
    }
    assert.equal(
      figures.length,
      2,
      `${P}: expected 2 diagrams, got ${JSON.stringify(figures)}`
    )
  }
)

Then(`${P}: the page lists these visitor protections`, TIMEOUT, function (table) {
  const items = page().list_items
  for (const [protection] of table.raw()) {
    assert.ok(
      items.includes(protection),
      `${P}: missing protection "${protection}" in ${JSON.stringify(items)}`
    )
  }
})

Then(
  `${P}: GET \\/sponsors leaves skip_analytics unset and carries the script {string} exactly as \\/archive does`,
  TIMEOUT,
  function (src) {
    const seen = page()
    assert.equal(
      seen.skip_analytics_set,
      false,
      `${P}: GET /sponsors still sets skip_analytics`
    )
    assert.deepEqual(
      seen.analytics_scripts.map((script) => [
        script.src,
        script['data-domain'],
      ]),
      [[src, seen.analytics_domain]],
      `${P}: analytics script on /sponsors`
    )
    assert.deepEqual(seen.analytics_scripts, seen.archive_analytics_scripts)
  }
)

Then(
  `${P}: GET \\/sponsors keeps the title {string} and its canonical URL, also with a trailing slash`,
  TIMEOUT,
  function (title) {
    const seen = page()
    assert.equal(seen.title, title)
    assert.deepEqual(seen.canonicals, [seen.expected_canonical])
    assert.deepEqual(seen.trailing_slash_canonicals, [seen.expected_canonical])
  }
)

Then(
  `${P}: the sitemap lists \\/sponsors once and the footer has one {string} link to it`,
  TIMEOUT,
  function (label) {
    const seen = page()
    assert.equal(seen.sitemap_entries, 1, `${P}: sitemap entries`)
    assert.deepEqual(seen.footer_sponsors_links, [label], `${P}: footer links`)
  }
)

Then(
  `${P}: at {int} by {int} and {int} by {int} a visitor on a Drop page opens the footer Sponsorship link by keyboard and sees {string} linking {string} with {string}, {string}, {string} and {string}`,
  TIMEOUT,
  function (w1, h1, w2, h2, address, href, price, period, other, otherPeriod) {
    const terms = [price, period, other, otherPeriod]
    const rows = observed(JOURNEY, 'SPONSORS_JOURNEY', true)
    assert.deepEqual(
      rows.map((row) => row.viewport),
      [
        [w1, h1],
        [w2, h2],
      ]
    )
    for (const row of rows) {
      const where = `${P}: at ${row.viewport.join(' by ')}: ${JSON.stringify(row)}`
      assert.equal(row.path, '/sponsors', where)
      assert.ok(
        row.mailto.some(
          (link) => link.href === href && link.text.includes(address)
        ),
        `${where}: no visible ${address} link`
      )
      for (const term of terms) {
        assert.ok(row.text.includes(term), `${where}: "${term}" not visible`)
      }
      assert.equal(row.overflow, false, `${where}: horizontal overflow`)
    }
  }
)

Then(
  `${P}: the controller tests in {string} pass and fail when the served page is broken in any of these ways`,
  TIMEOUT,
  function (file, table) {
    assert.ok(existsSync(file), `${P}: ${file} does not exist`)
    assertPassed(file, mixTest(file, false))
    const breaks = {}
    for (const [point, from, to] of table.raw()) {
      breaks[point] = [...(breaks[point] || []), [from, to]]
    }
    const [unbroken, ...broken] = coverage(file, breaks)
    assert.ok(
      unbroken.ran > 0 && unbroken.failures === 0,
      `${P}: ${file} on the real page: ${JSON.stringify(unbroken)}`
    )
    assert.equal(broken.length, Object.keys(breaks).length)
    const unnoticed = broken.filter((row) => !row.applied || row.failures === 0)
    assert.deepEqual(
      unnoticed,
      [],
      `${P}: ${file} does not notice these broken points (applied false: the page lacks the text to break)`
    )
  }
)
