'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'elixirdrops-sponsors-page-20261121'
const DIR = `features/steps/${P}__driver`
const cache = {}

function runFile(file, browser) {
  if (cache[file]) return cache[file]
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const args = ['exec', '--', 'mix', 'test', '--trace']
  if (browser) args.push('--include', 'feature')
  args.push(`${DIR}/${file}`)
  const result = spawnSync('mise', args, {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: 110000,
    env: {
      ...process.env,
      MIX_ARCHIVES: archives,
      MIX_ENV: 'test',
      ...(browser ? { FEATURE_TESTS: 'true' } : {}),
    },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  cache[file] = { output, summary, failed, ran, status: result.status, args }
  return cache[file]
}

function assertPasses(file, name, count, browser) {
  const r = runFile(file, browser)
  const context = `${P}: ran "mise ${r.args.join(' ')}" (exit ${r.status}); output:\n${r.output.slice(-3000)}`
  assert.ok(r.summary, `${P}: no ExUnit summary line found. ${context}`)
  assert.equal(
    Number(r.summary[1]),
    count,
    `${P}: expected exactly ${count} tests to run in ${file}. ${context}`
  )
  assert.ok(r.ran.has(name), `${P}: test "${name}" did not run. ${context}`)
  assert.ok(!r.failed.has(name), `${P}: test "${name}" failed. ${context}`)
  assert.equal(
    Number(r.summary[2]),
    0,
    `${P}: ${file} reported failures. ${context}`
  )
}

Then(
  `${P}: at 390 by 844 and 1280 by 800 an anonymous visitor on a Drop page follows the footer Sponsorship link to the sponsors page, which shows the three labelled format diagrams and the inquiry link to the product contact without horizontal overflow`,
  function () {
    assertPasses(
      'journey_test.exs',
      'anonymous visitor reaches the sponsors page from a Drop page',
      1,
      true
    )
  }
)

Then(
  `${P}: the homepage, archive, a Drop page and the sponsors page each render one visible ordinary footer link to the sponsors page with the text "Sponsorship"`,
  function () {
    assertPasses(
      'page_test.exs',
      'public pages render one visible Sponsorship footer link',
      3,
      false
    )
  }
)

Then(
  `${P}: the sponsors page shows the Sponsor Link, detail banner and desktop sidebar as labelled diagrams, states that ads are labelled and editorial content is independent beside the single inquiry link, and contains no prices, figures, analytics vendor names or availability promises`,
  function () {
    assertPasses(
      'page_test.exs',
      'sponsors page copy is complete and free of private commercial details',
      3,
      false
    )
  }
)

Then(
  `${P}: the sponsors page has its own title, description and canonical URL, the trailing-slash path serves the same page, and the sitemap lists it once without private commercial details`,
  function () {
    assertPasses(
      'page_test.exs',
      'sponsors page has one canonical route and sitemap discovery',
      3,
      false
    )
  }
)
