'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'normalize-drop-control-labels'
const DRIVER = `features/steps/${P}__driver/labels_test.exs`
const DRIVER_TESTS = 7
const cache = new Map()

function mix(args, extraEnv) {
  const key = JSON.stringify([args, extraEnv])
  if (cache.has(key)) return cache.get(key)
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const command = ['exec', '--', 'mix', 'test', '--trace', ...args]
  const result = spawnSync('mise', command, {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: 105_000,
    env: {
      ...process.env,
      MIX_ARCHIVES: archives,
      MIX_ENV: 'test',
      ...extraEnv,
    },
  })
  const output = `${result.stdout || ''}\n${result.stderr || ''}`
  const ran = new Set(
    [...output.matchAll(/^\s+\* test (.+?) \(\d[\d.]*m?s\)/gm)].map((m) => m[1])
  )
  const failed = new Set(
    [...output.matchAll(/^\s+\d+\) test (.+?) \(/gm)].map((m) => m[1])
  )
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const report = {
    result,
    output,
    ran,
    failed,
    summary,
    command: `mise ${command.join(' ')}`,
  }
  cache.set(key, report)
  return report
}

function context(report, name) {
  return `Test "${name}": ${report.command} (exit ${report.result.status}).\n${report.output.slice(-3500)}`
}

const isNamed = (n, name) => n === name || n.endsWith(` ${name}`)

// Judges one named test. A whole-file run may contain other failing tests, so the
// file-level exit status and failure count are only required for a single-test run.
function judge(report, name, { expectedTotal, single }) {
  const ctx = context(report, name)
  assert.ifError(report.result.error)
  assert.ok(
    report.summary,
    `No ExUnit summary line was printed, so the test did not run. ${ctx}`
  )
  if (expectedTotal)
    assert.equal(
      Number(report.summary[1]),
      expectedTotal,
      `Expected ${expectedTotal} tests in the file. ${ctx}`
    )
  const ran = [...report.ran].filter((n) => isNamed(n, name))
  assert.equal(ran.length, 1, `Test was absent or did not run. ${ctx}`)
  assert.ok(
    ![...report.failed].some((n) => isNamed(n, name)),
    `Test failed. ${ctx}`
  )
  if (single) {
    assert.equal(report.summary[2], '0', `ExUnit reported failures. ${ctx}`)
    assert.equal(report.result.status, 0, `mix test exited nonzero. ${ctx}`)
  }
}

function testLines(file, name) {
  const lines = fs.readFileSync(file, 'utf8').split('\n')
  const index = lines.findIndex((line) =>
    line.trim().startsWith(`test "${name}"`)
  )
  assert.ok(index >= 0, `${file} has no test named "${name}".`)
  return { lines, line: index + 1 }
}

function runExisting(name, file) {
  const { line } = testLines(file, name)
  const report = mix(['--include', 'feature', `${file}:${line}`], {
    FEATURE_TESTS: 'true',
  })
  const ctx = context(report, name)
  assert.ifError(report.result.error)
  assert.ok(report.summary, `No ExUnit summary line was printed. ${ctx}`)
  assert.equal(
    report.ran.size,
    1,
    `Expected exactly the one selected test to run. ${ctx}`
  )
  judge(report, name, { single: true })
}

Then(
  `${P}: the driver test {string} passes`,
  { timeout: 115_000 },
  async function (name) {
    const report = mix([DRIVER], {})
    await this.attach(context(report, name), 'text/plain')
    judge(report, name, { expectedTotal: DRIVER_TESTS })
  }
)

Then(
  `${P}: the existing test {string} in {string} passes`,
  { timeout: 115_000 },
  async function (name, file) {
    runExisting(name, file)
  }
)

Then(
  `${P}: the existing test {string} in {string} opens the options menu before asserting Edit Drop for the owner and refuting it for the non-owner, and passes`,
  { timeout: 115_000 },
  async function (name, file) {
    const { lines, line } = testLines(file, name)
    let end = line
    while (end < lines.length && !/^ {4}end\s*$/.test(lines[end])) end++
    const body = lines.slice(line, end)
    const clicks = (indexes) =>
      indexes.filter((i) => /\bclick\w*\(/.test(body[i]))
    const asserted = body.findIndex(
      (l) => /Edit Drop/.test(l) && /assert_has/.test(l)
    )
    const refuted = body.findIndex(
      (l) => /Edit Drop/.test(l) && /refute_has/.test(l)
    )
    const all = body.map((_, i) => i)
    assert.ok(
      asserted >= 0,
      `The test must assert the owner sees Edit Drop with assert_has.`
    )
    assert.ok(
      refuted > asserted,
      `The test must then refute Edit Drop for the non-owner with refute_has.`
    )
    assert.ok(
      clicks(all.filter((i) => i < asserted)).length >= 1,
      `The owner must open the options menu before asserting Edit Drop.`
    )
    assert.ok(
      clicks(all.filter((i) => i > asserted && i < refuted)).length >= 1,
      `The non-owner must open the options menu before refuting Edit Drop.`
    )
    runExisting(name, file)
  }
)
