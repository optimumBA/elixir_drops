'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { existsSync } = require('node:fs')
const { Then } = require('@cucumber/cucumber')

const P = 'remove-public-sponsors-prices'
const PAGE = `features/steps/${P}__driver/page_test.exs`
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

function mixTest(file) {
  if (runs.has(file)) return runs.get(file)
  const run = mix(['test', '--trace', file], {})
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

function page() {
  const run = mixTest(PAGE)
  assertPassed(PAGE, run)
  return printed(PAGE, 'REMOVE_SPONSORS_PRICES_OBSERVED', run)
}

function coverage(file, breaks) {
  const args = [
    'do',
    'ecto.create',
    '--quiet',
    '+',
    'ecto.migrate',
    '--quiet',
    '+',
    'run',
    COVERAGE,
  ]
  const run = mix(args, {
    REMOVE_SPONSORS_PRICES_TESTS: file,
    REMOVE_SPONSORS_PRICES_BREAKS: JSON.stringify(breaks),
  })
  return printed(COVERAGE, 'REMOVE_SPONSORS_PRICES_COVERAGE', run)
}

Then(
  `${P}: GET \\/sponsors contains none of {string}, {string} and {string}`,
  TIMEOUT,
  function (first, second, third) {
    const { html } = page()
    for (const forbidden of [first, second, third]) {
      assert.ok(
        !html.includes(forbidden),
        `${P}: GET /sponsors still contains "${forbidden}"`
      )
    }
  }
)

Then(
  `${P}: GET \\/sponsors links {string} with visible text {string}`,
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
  `${P}: GET \\/sponsors mentions a rotating sidebar shared by {string}`,
  TIMEOUT,
  function (limit) {
    const text = page().main_text
    assert.match(text, /rotat/i, `${P}: page text lacks rotating sidebar copy: ${text}`)
    assert.match(text, /sidebar/i, `${P}: page text lacks sidebar copy: ${text}`)
    assert.ok(
      text.includes(limit),
      `${P}: page text lacks "${limit}": ${text}`
    )
  }
)

Then(
  `${P}: GET \\/sponsors leaves skip_analytics unset and includes the analytics script tag`,
  TIMEOUT,
  function () {
    const seen = page()
    assert.equal(
      seen.skip_analytics_set,
      false,
      `${P}: GET /sponsors sets skip_analytics`
    )
    assert.ok(
      seen.analytics_scripts.length > 0,
      `${P}: GET /sponsors has no analytics script tag`
    )
    assert.deepEqual(
      seen.analytics_scripts,
      seen.archive_analytics_scripts,
      `${P}: analytics script on /sponsors differs from /archive`
    )
  }
)

Then(
  `${P}: GET \\/sponsors keeps the canonical URL, sitemap entry and footer {string} link`,
  TIMEOUT,
  function (label) {
    const seen = page()
    assert.deepEqual(
      seen.canonicals,
      [seen.expected_canonical],
      `${P}: canonical URL on /sponsors`
    )
    assert.equal(seen.sitemap_entries, 1, `${P}: sitemap entries for /sponsors`)
    assert.deepEqual(
      seen.footer_sponsors_links,
      [label],
      `${P}: footer links to /sponsors`
    )
  }
)

Then(
  `${P}: GET \\/sponsors excludes {string}, {string} and {string}`,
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
  `${P}: the controller tests in {string} pass and fail when the served page is broken in any of these ways`,
  TIMEOUT,
  function (file, table) {
    assert.ok(existsSync(file), `${P}: ${file} does not exist`)
    assertPassed(file, mixTest(file))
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
      `${P}: ${file} does not notice these broken points`
    )
  }
)
