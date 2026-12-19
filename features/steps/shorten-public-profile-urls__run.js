'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Given, Then } = require('@cucumber/cucumber')

const P = 'shorten-public-profile-urls'
const DIR = `features/steps/${P}__driver`
const PARTITION = '_shorten_public_profile_urls'
const PRE_CUTOVER_VERSION = '20261124000000'
const TIMEOUT = 115000

function mixEnv(extra) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  return {
    ...process.env,
    MIX_ENV: 'test',
    MIX_TEST_PARTITION: PARTITION,
    MIX_ARCHIVES: archives,
    ...(extra || {}),
  }
}

function runMix(args, opts) {
  const extraEnv = (opts && opts.env) || {}
  const timeout = (opts && opts.timeout) || 110000
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout,
    maxBuffer: 64 * 1024 * 1024,
    env: mixEnv(extraEnv),
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  return {
    command: `mix ${args.join(' ')}`,
    status: result.status,
    signal: result.signal,
    output,
  }
}

function mustSucceed(r) {
  assert.equal(
    r.status,
    0,
    `${P}: "${r.command}" failed (exit ${r.status}, signal ${r.signal}); output:\n${r.output.slice(-3000)}`
  )
  return r
}

function assertExUnitPass(file, testName, opts) {
  const browser = Boolean(opts && opts.browser)
  const extraEnv = Object.assign(
    {},
    browser ? { FEATURE_TESTS: 'true' } : {},
    (opts && opts.env) || {}
  )
  const args = ['test', '--trace']
  if (browser) args.push('--include', 'feature')
  args.push(`${DIR}/${file}`)
  const r = runMix(args, { env: extraEnv, timeout: 110000 })
  const context = `${P}: ran "${r.command}" (exit ${r.status}, signal ${r.signal}); output:\n${r.output.slice(-3000)}`
  const summary = r.output.match(/(\d+) tests?, (\d+) failures?/)
  const ran = new Set()
  for (const m of r.output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const failed = new Set()
  for (const m of r.output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])

  assert.ok(summary, `${P}: no ExUnit summary found for test "${testName}". ${context}`)
  assert.ok(
    ran.has(testName),
    `${P}: required test "${testName}" did not run in ${file}. ${context}`
  )
  assert.ok(
    !failed.has(testName),
    `${P}: required test "${testName}" failed in ${file}. ${context}`
  )
  assert.equal(
    Number(summary[2]),
    0,
    `${P}: ${file} reported failures for "${testName}". ${context}`
  )
  assert.equal(r.status, 0, `${P}: ${file} exited nonzero for "${testName}". ${context}`)
}

Given(`${P}: the test environment is ready`, { timeout: TIMEOUT }, function () {
  mustSucceed(runMix(['ecto.drop', '--quiet']))
  mustSucceed(runMix(['ecto.create', '--quiet']))
  mustSucceed(runMix(['ecto.migrate', '--quiet']))
})

Given(
  `${P}: a pre-cutover contributor exists in the database before the latest migrations run`,
  { timeout: TIMEOUT },
  function () {
    mustSucceed(runMix(['ecto.drop', '--quiet']))
    mustSucceed(runMix(['ecto.create', '--quiet']))
    mustSucceed(runMix(['ecto.migrate', '--to', PRE_CUTOVER_VERSION]))
    mustSucceed(runMix(['run', `${DIR}/seed_pre_cutover.exs`]))
    mustSucceed(runMix(['ecto.migrate']))
  }
)

Then(
  `${P}: following the contributor link from the Drop opens that contributor's short profile URL, and Drops and Comments links, comment and reply attribution, and the signed-in account menu all open each contributor's short URL`,
  { timeout: TIMEOUT },
  function () {
    assertExUnitPass(
      'journey_test.exs',
      'guest follows contributor link from an existing Drop to short profile URL and tabs',
      { browser: true }
    )
    assertExUnitPass(
      'attributions_test.exs',
      'comment and reply attribution and signed-in account menu open each contributor short URL',
      { browser: false }
    )
  }
)

Then(
  `${P}: both contributors have distinct stable short IDs in the Drop ID format and reloading either profile or opening either tab shows the correct contributor's profile visibility and content`,
  { timeout: TIMEOUT },
  function () {
    assertExUnitPass(
      'cutover_test.exs',
      'existing and newly created contributors have distinct stable short IDs and working profile tabs',
      { browser: false }
    )
  }
)

Then(
  `${P}: the UUID profile URL, both UUID tab URLs, and an unknown short ID each return 404 without redirecting while an existing Drop short URL still resolves`,
  { timeout: TIMEOUT },
  function () {
    assertExUnitPass(
      'retired_urls_test.exs',
      'retired UUID profile URLs and unknown short IDs return 404 without redirecting while Drop short URLs resolve',
      { browser: false }
    )
  }
)
