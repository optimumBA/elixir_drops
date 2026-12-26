'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Given, Then } = require('@cucumber/cucumber')

const P = 'canonical-drop-slugs'
const DIR = `features/steps/${P}__driver`
const DRIVER = `${DIR}/drops_test.exs`
const TIMEOUT = { timeout: 115000 }

function mix(args, env = {}) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: 100000,
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives, ...env },
  })
  return { output: `${result.stdout || ''}${result.stderr || ''}`, status: result.status }
}

function mustMix(args, env) {
  const run = mix(args, env)
  assert.equal(run.status, 0, `${P}: "mix ${args.join(' ')}" exit ${run.status}:\n${run.output.slice(-3000)}`)
  return run.output
}

Given(`${P}: these titles and slugs:`, function (table) {
  this.slugExamples = table.hashes().map((row) => [JSON.parse(row.title), row.slug])
})

// One `mix test --trace` run of the driver, shared by the steps that read it.
let cached
function exunit(examples) {
  if (cached) return cached
  // A private database, so the run neither depends on nor changes the shared one.
  // The `mix test` alias creates and migrates it.
  const env = {
    MIX_TEST_PARTITION: `_cds_driver_${process.pid}`,
    CDS_SLUG_EXAMPLES: JSON.stringify(examples),
  }
  mix(['ecto.drop', '--quiet'], env)
  const run = mix(['test', '--trace', DRIVER], env)
  mix(['ecto.drop', '--quiet'], env)
  const ran = new Set()
  for (const m of run.output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const failed = new Set()
  for (const m of run.output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const summary = run.output.match(/(\d+) tests?, (\d+) failures?/)
  cached = { ...run, ran, failed, summary }
  return cached
}

function assertDriver(run, name) {
  const at = run.output.indexOf(`) test ${name} (`)
  const excerpt = at < 0 ? run.output.slice(-3000) : run.output.slice(at, at + 3000)
  const where = `${P}: ran "mix test --trace ${DRIVER}" (exit ${run.status}); output:\n${excerpt}`
  assert.ok(run.summary, `${P}: test "${name}": no ExUnit summary. ${where}`)
  assert.ok(run.ran.has(name), `${P}: test "${name}" did not run. ${where}`)
  assert.ok(!run.failed.has(name), `${P}: test "${name}" failed. ${where}`)
}

Then(`${P}: the driver test {string} passes`, TIMEOUT, function (name) {
  assertDriver(exunit(this.slugExamples), name)
})

// A private database, so that rolling migrations back never touches the shared one.
Then(
  `${P}: rolling the slug migration back and running it again fills the slug of every existing Drop, 200 more included, and forbids a missing slug`,
  { timeout: 115000 },
  function () {
    const env = {
      MIX_TEST_PARTITION: `_cds_migration_${process.pid}`,
      CDS_SLUG_EXAMPLES: JSON.stringify(this.slugExamples),
    }
    const state = () => {
      const output = mustMix(['run', `${DIR}/migration_check.exs`], env)
      const line = output.split('\n').find((l) => l.startsWith('CDS_STATE '))
      assert.ok(line, `${P}: no table state:\n${output.slice(-3000)}`)
      return JSON.parse(line.slice('CDS_STATE '.length))
    }
    try {
      mustMix(['do', 'ecto.drop', '--quiet', '+', 'ecto.create', '--quiet', '+', 'ecto.migrate', '--quiet'], env)
      assert.equal(state().column, true, `${P}: no migration adds drops.slug`)
      let steps = 0
      while (state().column) {
        assert.ok(steps < 3, `${P}: rolling back ${steps} migrations did not remove drops.slug`)
        mustMix(['ecto.rollback', '--step', '1', '--quiet'], env)
        steps += 1
      }
      mustMix(['run', `${DIR}/migration_seed.exs`], env)
      mustMix(['ecto.migrate', '--quiet'], env)
      const after = state()
      assert.equal(after.column, true, `${P}: drops.slug missing after migrating again`)
      assert.equal(after.nullable, 'NO', `${P}: drops.slug is nullable`)
      assert.equal(after.rows.length, this.slugExamples.length + 200)
      const slugs = new Map(after.rows)
      for (const [title, slug] of this.slugExamples) {
        assert.equal(slugs.get(title), slug, `${P}: backfilled slug of ${JSON.stringify(title)}`)
      }
      for (let n = 1; n <= 200; n += 1) {
        assert.equal(slugs.get(`Bulk Drop ${n}`), `bulk-drop-${n}`)
      }
    } finally {
      mix(['ecto.drop', '--quiet'], env)
    }
  }
)
