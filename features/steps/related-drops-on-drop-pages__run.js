'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'related-drops-on-drop-pages'
const DIR = `features/steps/${P}__driver`
const cache = new Map()

function mixEnv(extra) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  return {
    ...process.env,
    MIX_ENV: 'test',
    MIX_ARCHIVES: archives,
    ...extra,
  }
}

function runFile(file) {
  const browser = file === 'browser_test.exs'
  const group = browser ? 'browser' : 'server'
  const cached = cache.get(group)
  if (cached) return cached

  const args = ['exec', '--', 'mix', 'test', '--trace']
  if (browser) args.push('--include', 'feature')
  args.push(`${DIR}/${file}`)

  const env = mixEnv(
    browser ? { FEATURE_TESTS: 'true', PW_TIMEOUT: '5000' } : {}
  )

  const result = spawnSync('mise', args, {
    encoding: 'utf8',
    timeout: 110000,
    maxBuffer: 64 * 1024 * 1024,
    env,
  })

  const output = `${result.stdout || ''}${result.stderr || ''}`
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])

  const run = {
    command: `mise ${args.join(' ')}`,
    output,
    failed,
    ran,
    summary: /\d+ tests?, \d+ failures?/.test(output),
    status: result.status,
    signal: result.signal,
  }

  cache.set(group, run)
  return run
}

function assertPasses(file, name) {
  const run = runFile(file)
  const failureStart = run.output.indexOf(`) test ${name} (`)
  const excerpt =
    failureStart >= 0
      ? run.output.slice(failureStart, failureStart + 3000)
      : run.output.slice(-3000)
  const context = `test "${name}"; ran "${run.command}" (exit ${run.status}, signal ${run.signal}); output:\n${excerpt}`
  assert.ok(run.summary, `${P}: no ExUnit summary for ${context}`)
  assert.ok(run.ran.has(name), `${P}: did not run ${context}`)
  assert.ok(!run.failed.has(name), `${P}: failed ${context}`)
}

function step(sentence, file, name) {
  Then(`${P}: ${sentence}`, { timeout: 115000 }, function () {
    assertPasses(file, name)
  })
}

step(
  'list_related_drops excludes the source Drop and pending or failed Drops and preloads user',
  'related_drops_test.exs',
  'list_related_drops excludes self and unpublished Drops and preloads user'
)
step(
  'list_related_drops ranks shared-tag and lexical matches deterministically and caps results at limit',
  'related_drops_test.exs',
  'list_related_drops ranks shared-tag and lexical matches deterministically and caps at limit'
)
step(
  'list_related_drops returns empty when none match and only the matching Drops without filler',
  'related_drops_test.exs',
  'list_related_drops never pads with unrelated Drops'
)
step(
  'GET \\/d\\/:short_id renders #related-drops between the Drop body and newsletter or comments when matches exist and omits it when none match',
  'related_drops_test.exs',
  'GET /d/:short_id renders #related-drops when matches exist and omits it when none match'
)
step(
  'a reader opens a Drop from the homepage and navigates via keyboard to a Related Drop',
  'browser_test.exs',
  'a reader navigates from the homepage to a Drop and follows a Related Drop link'
)
step(
  'the query count of list_related_drops and GET \\/d\\/:short_id does not grow with the number of Drops',
  'related_drops_test.exs',
  'query count of list_related_drops and GET /d/:short_id does not grow with the number of Drops'
)
