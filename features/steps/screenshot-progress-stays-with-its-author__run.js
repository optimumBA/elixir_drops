'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'screenshot-progress-stays-with-its-author'
const DRIVER = `features/steps/${P}__driver/screenshot_progress_test.exs`
const cache = {}

function runFile(file) {
  if (cache[file]) return cache[file]
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync(
    'mise',
    ['exec', '--', 'mix', 'test', '--trace', file],
    {
      cwd: process.cwd(),
      encoding: 'utf8',
      timeout: 110000,
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, MIX_ARCHIVES: archives },
    }
  )
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const failures = {}
  const blocks = output.split(/^(?= +\d+\) test )/m).slice(1)
  for (const block of blocks) {
    failures[block.match(/\d+\) test (.+?) \(/)[1]] = block.slice(0, 2000)
  }
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  cache[file] = { output, summary, failures, ran, status: result.status }
  return cache[file]
}

function assertPasses(file, name) {
  const r = runFile(file)
  const command = `${P}: "mix test --trace ${file}" (exit ${r.status})`
  const tail = r.output.slice(-3000)
  assert.ok(
    r.summary,
    `${command} printed no test summary, wanted test "${name}":\n${tail}`
  )
  assert.ok(r.ran.has(name), `${command} did not run test "${name}":\n${tail}`)
  assert.ok(
    !(name in r.failures),
    `${command}: test "${name}" failed:\n${r.failures[name]}`
  )
}

Then(`${P}: the page test {string} passes`, function (name) {
  assertPasses(DRIVER, name)
})

Then(
  `${P}: {string} still runs at least {int} tests without a failure, among them:`,
  function (file, count, table) {
    for (const [name] of table.raw()) assertPasses(file, name)

    const r = runFile(file)
    assert.ok(
      Number(r.summary[1]) >= count,
      `${P}: ${file} ran ${r.summary[1]} tests, wanted at least ${count}`
    )
    assert.equal(
      Number(r.summary[2]),
      0,
      `${P}: ${file} reported failures: ${Object.keys(r.failures).join('; ')}`
    )
  }
)
