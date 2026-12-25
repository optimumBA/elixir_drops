'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { readFileSync } = require('node:fs')
const { Then } = require('@cucumber/cucumber')

const P = 'root-markdown-canonical-header'
const DRIVER = `features/steps/${P}__driver/http_test.exs`
const TIMEOUT = { timeout: 115000 }
const runs = new Map()

// One `mix test --trace <file>` run per file, shared by the steps that read it.
function mixTest(file) {
  if (runs.has(file)) return runs.get(file)
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync('mise', ['exec', '--', 'mix', 'test', '--trace', file], {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: 110000,
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const run = { output, summary, ran, failed, status: result.status }
  runs.set(file, run)
  return run
}

// The part of the output that explains one test, or the end of the run.
function excerpt(run, name) {
  const at = run.output.indexOf(`) test ${name} (`)
  return at < 0 ? run.output.slice(-3000) : run.output.slice(at, at + 3000)
}

Then(`${P}: the driver test {string} passes`, TIMEOUT, function (name) {
  const run = mixTest(DRIVER)
  const where = `${P}: ran "mix test --trace ${DRIVER}" (exit ${run.status}); output:\n${excerpt(run, name)}`
  assert.ok(run.summary, `${P}: test "${name}": no ExUnit summary. ${where}`)
  assert.ok(run.ran.has(name), `${P}: test "${name}" did not run. ${where}`)
  assert.ok(!run.failed.has(name), `${P}: test "${name}" failed. ${where}`)
})

Then(`${P}: line {int} of {string} contains {string}`, function (number, file, text) {
  const line = readFileSync(file, 'utf8').split('\n')[number - 1] || ''
  assert.ok(line.includes(text), `${P}: line ${number} of ${file} is "${line.trim()}", expected it to contain ${text}`)
})

Then(`${P}: the test file {string} passes`, TIMEOUT, function (file) {
  const run = mixTest(file)
  const where = `${P}: ran "mix test --trace ${file}" (exit ${run.status}); output:\n${run.output.slice(-4000)}`
  assert.ok(run.summary, `${P}: no ExUnit summary. ${where}`)
  assert.ok(Number(run.summary[1]) > 0, `${P}: no test ran. ${where}`)
  assert.equal(Number(run.summary[2]), 0, `${P}: tests failed. ${where}`)
  assert.equal(run.status, 0, `${P}: nonzero exit. ${where}`)
})
