'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'ed-ci-run-format-checks-first: '
const ROOT = process.cwd()
const ANSI = /\u001b\[[0-9;]*m/g
const HEX_AUDIT = /-> Running mix (cmd mix hex\.audit|hex\.audit)\b/
const SOBELOW = /-> Running mix sobelow\b/
const FORMAT = /-> Running mix format --check-formatted\b/
const PRETTIER = /-> Running mix cmd make prettier-check\b/
const BAD_ELIXIR = 'defmodule  EdCiOrderFixture  do\n  def a( x ),do: x\nend\n'
const BAD_JS = 'const  edCiOrderFixture = {a:"b"};\n'

function mixEnv(extra) {
  const nodeDir = path.dirname(process.execPath)
  const archives =
    process.env.MIX_ARCHIVES || path.join(process.env.MIX_HOME || path.join(os.homedir(), '.mix'), 'archives-otp27')
  return {
    ...process.env,
    ...extra,
    MIX_ARCHIVES: archives,
    PATH: `${nodeDir}${path.delimiter}${process.env.PATH}`,
  }
}

function mix(args, extraEnv) {
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    cwd: ROOT,
    encoding: 'utf8',
    timeout: 115000,
    maxBuffer: 64 * 1024 * 1024,
    env: mixEnv(extraEnv),
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, '')
  return { status: result.status, output, error: result.error }
}

// Adds one new file, runs the real `mix ci` with Mix's task tracing on, and
// always removes the file again.
When(`${P}a new file {string} that is not formatted is added and mix ci is run`, function (file) {
  const abs = path.join(ROOT, file)
  assert.equal(fs.existsSync(abs), false, `${P}${file} already exists`)
  try {
    fs.writeFileSync(abs, file.endsWith('.ex') ? BAD_ELIXIR : BAD_JS)
    this.file = file
    this.result = mix(['ci'], { MIX_DEBUG: '1' })
  } finally {
    fs.rmSync(abs, { force: true })
  }
  assert.equal(this.result.error, undefined, `${P}mix ci could not run: ${this.result.error}`)
})

function assertNoSecurityStep(world) {
  const { output } = world.result
  assert.ok(
    !HEX_AUDIT.test(output),
    `${P}the Hex audit had started before ci stopped (exit ${world.result.status}); output: ${output}`
  )
  assert.ok(
    !SOBELOW.test(output),
    `${P}sobelow had started before ci stopped (exit ${world.result.status}); output: ${output}`
  )
}

Then(`${P}mix ci exits non-zero with the formatter error and no Hex audit or sobelow has started`, function () {
  const { status, output } = this.result
  assert.ok(status !== 0 && status !== null, `${P}mix ci exited ${status} with ${this.file} unformatted; output: ${output}`)
  assert.ok(FORMAT.test(output), `${P}the Elixir format check never ran; output: ${output}`)
  assert.ok(
    output.includes('mix format failed due to --check-formatted') && output.includes(path.basename(this.file)),
    `${P}no formatter error naming ${this.file}; output: ${output}`
  )
  assertNoSecurityStep(this)
})

Then(`${P}mix ci exits non-zero with the prettier complaint and no Hex audit or sobelow has started`, function () {
  const { status, output } = this.result
  assert.ok(status !== 0 && status !== null, `${P}mix ci exited ${status} with ${this.file} unformatted; output: ${output}`)
  assert.ok(PRETTIER.test(output), `${P}the prettier check never ran; output: ${output}`)
  assert.ok(
    output.includes(`[warn] ${this.file}`),
    `${P}no prettier complaint naming ${this.file}; output: ${output}`
  )
  assertNoSecurityStep(this)
})

When(`${P}the steps of the mix ci alias are listed`, function () {
  const code =
    'IO.puts("ED_CI_BEGIN\\n" <> Enum.join(Mix.Project.config()[:aliases][:ci], "\\n") <> "\\nED_CI_END")'
  const result = mix(['eval', code], { MIX_ENV: 'test' })
  assert.equal(result.error, undefined, `${P}mix eval could not run: ${result.error}`)
  const match = /ED_CI_BEGIN\n([\s\S]*?)\nED_CI_END/.exec(result.output)
  assert.ok(match, `${P}could not read the ci alias (exit ${result.status}); output: ${result.output}`)
  this.steps = match[1].split('\n')
})

Then(`${P}the steps are exactly, in this order:`, function (table) {
  const expected = table.raw().map((row) => row[0])
  assert.deepEqual(this.steps, expected, `${P}the ci alias steps are not the expected sequence`)
})

// Runs the whole gate on the clean tree. Mix's task tracing prints one
// "-> Running mix <step> (inside ...)" line per alias step.
Then(`${P}mix ci on the clean tree exits zero and runs each of these steps once, in this order:`, function (table) {
  const expected = table.raw().map((row) => row[0])
  const result = mix(['ci'], { MIX_DEBUG: '1' })
  assert.equal(result.error, undefined, `${P}mix ci could not run: ${result.error}`)
  const lines = result.output.split('\n')
  const positions = expected.map((step) => {
    const hits = lines.flatMap((line, i) => (line === `-> Running mix ${step} (inside ElixirDrops.MixProject)` ? [i] : []))
    assert.equal(hits.length, 1, `${P}step "${step}" ran ${hits.length} times, expected once; exit ${result.status}`)
    return hits[0]
  })
  const sorted = [...positions].sort((a, b) => a - b)
  assert.deepEqual(positions, sorted, `${P}the steps did not run in the expected order: ${expected.join(' | ')}`)
  assert.equal(result.status, 0, `${P}mix ci exited ${result.status} on the clean tree; output tail: ${result.output.slice(-3000)}`)
})
