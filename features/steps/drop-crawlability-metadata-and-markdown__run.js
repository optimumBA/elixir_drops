'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'drop-crawlability-metadata-and-markdown'
const DRIVER = `features/steps/${P}__driver/http_test.exs`
const TIMEOUT = { timeout: 115000 }
let cached

function exunit() {
  if (cached) return cached
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync(
    'mise',
    ['exec', '--', 'mix', 'test', '--trace', DRIVER],
    {
      cwd: process.cwd(),
      encoding: 'utf8',
      timeout: 110000,
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives },
    }
  )
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  cached = { output, summary, ran, failed, status: result.status }
  return cached
}

// The part of the output that explains one test, or the end of the run.
function excerpt(run, name) {
  const at = run.output.indexOf(`) test ${name} (`)
  return at < 0 ? run.output.slice(-3000) : run.output.slice(at, at + 3000)
}

Then(`${P}: the driver test {string} passes`, TIMEOUT, function (name) {
  const run = exunit()
  const where = `${P}: ran "mix test --trace ${DRIVER}" (exit ${run.status}); output:\n${excerpt(run, name)}`
  assert.ok(run.summary, `${P}: test "${name}": no ExUnit summary. ${where}`)
  assert.ok(run.ran.has(name), `${P}: test "${name}" did not run. ${where}`)
  assert.ok(!run.failed.has(name), `${P}: test "${name}" failed. ${where}`)
})
