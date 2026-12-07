'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const fs = require('node:fs')
const { Given, When, Then } = require('@cucumber/cucumber')

const P = 'notifications-fk-indexes'
const BASE = '8c65771dd3d81b6dfe3d51dc7607973171088825'
const MIGRATIONS = 'priv/repo/migrations'
const TEST_FILE = 'test/elixir_drops/notifications_test.exs'
const LISTER = `features/steps/${P}__driver/indexes.exs`
const PARTITION = '_notifications_fk_indexes'
const COLUMNS = ['recipient_id', 'actor_id', 'comment_id']
const TIMEOUT = 115000

function run(command, args, timeout) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync(command, args, {
    cwd: process.cwd(),
    encoding: 'utf8',
    timeout: timeout || 60000,
    maxBuffer: 64 * 1024 * 1024,
    env: {
      ...process.env,
      MIX_ENV: 'test',
      MIX_TEST_PARTITION: PARTITION,
      MIX_ARCHIVES: archives,
    },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  return {
    command: `${command} ${args.join(' ')}`,
    status: result.status,
    signal: result.signal,
    output,
  }
}

function mix(args, timeout) {
  return run('mise', ['exec', '--', 'mix', ...args], timeout)
}

function describe(r) {
  return `${P}: ran "${r.command}" (exit ${r.status}, signal ${r.signal}); output:\n${r.output.slice(-3000)}`
}

function mustSucceed(r) {
  assert.equal(r.status, 0, describe(r))
  return r
}

function listIndexes() {
  const r = mustSucceed(mix(['run', '--no-start', LISTER]))
  assert.match(r.output, /^LISTED \d+$/m, describe(r))
  const columns = [...r.output.matchAll(/^INDEXED (\S+)$/gm)].map((m) => m[1])
  return { columns, result: r }
}

function addedMigrations() {
  const base = run('git', ['ls-tree', '--name-only', BASE, `${MIGRATIONS}/`])
  mustSucceed(base)
  const known = new Set(base.output.split('\n').filter(Boolean))
  return fs
    .readdirSync(MIGRATIONS)
    .filter((name) => name.endsWith('.exs'))
    .map((name) => `${MIGRATIONS}/${name}`)
    .filter((file) => !known.has(file))
}

function column(name) {
  const match = name.match(/^notifications\.(\w+)$/)
  assert.ok(match, `${P}: "${name}" is not a notifications column reference`)
  return match[1]
}

Given(
  `${P}: a fresh test database is migrated`,
  { timeout: TIMEOUT },
  function () {
    mustSucceed(mix(['ecto.drop', '--quiet'], 100000))
    mustSucceed(mix(['ecto.create', '--quiet'], 100000))
    mustSucceed(mix(['ecto.migrate'], 100000))
  }
)

When(
  `${P}: the indexes of the notifications table are listed`,
  { timeout: TIMEOUT },
  function () {
    this.indexes = listIndexes()
  }
)

When(
  `${P}: the migration added after the base commit is rolled back`,
  { timeout: TIMEOUT },
  function () {
    this.added = addedMigrations()
    this.before = listIndexes()
    this.rollback = null
    if (this.added.length === 1) {
      const version = this.added[0].split('/').pop().split('_')[0]
      this.rollback = mix(['ecto.rollback', '--to', version], 100000)
    }
    this.after = listIndexes()
  }
)

When(
  `${P}: the existing notifications tests are run`,
  { timeout: TIMEOUT },
  function () {
    this.tests = mix(['test', '--trace', TEST_FILE], 110000)
  }
)

Then(
  `${P}: PostgreSQL lists an index on {string}`,
  function (name) {
    const col = column(name)
    assert.ok(
      this.indexes.columns.includes(col),
      `${P}: no index on ${name}; indexed leading columns: [${this.indexes.columns.join(', ')}]`
    )
  }
)

Then(
  `${P}: exactly one migration file was added after the base commit`,
  function () {
    assert.deepEqual(
      this.added.length,
      1,
      `${P}: expected exactly one migration file not present at ${BASE}, found [${this.added.join(', ')}]`
    )
  }
)

Then(
  `${P}: the three foreign key columns were indexed before the rollback`,
  function () {
    for (const col of COLUMNS) {
      assert.ok(
        this.before.columns.includes(col),
        `${P}: no index on notifications.${col} before the rollback; indexed: [${this.before.columns.join(', ')}]`
      )
    }
  }
)

Then(`${P}: the rollback succeeded`, function () {
  assert.ok(this.rollback, `${P}: no rollback ran because no migration was added`)
  mustSucceed(this.rollback)
})

Then(
  `${P}: no foreign key column of notifications is indexed after the rollback`,
  function () {
    for (const col of COLUMNS) {
      assert.ok(
        !this.after.columns.includes(col),
        `${P}: notifications.${col} is still indexed after the rollback; indexed: [${this.after.columns.join(', ')}]`
      )
    }
  }
)

Then(
  `${P}: the file {string} is byte-for-byte as at the base commit`,
  function (file) {
    const base = mustSucceed(run('git', ['rev-parse', `${BASE}:${file}`]))
    const current = mustSucceed(run('git', ['hash-object', '--', file]))
    assert.equal(
      current.output.trim(),
      base.output.trim(),
      `${P}: ${file} differs from its content at ${BASE}`
    )
  }
)

Then(`${P}: the existing notifications tests passed`, function () {
  const r = this.tests
  const summary = r.output.match(/(\d+) tests?, (\d+) failures?/)
  assert.ok(summary, `${P}: no ExUnit summary line found. ${describe(r)}`)
  assert.ok(Number(summary[1]) > 0, `${P}: no tests ran. ${describe(r)}`)
  assert.equal(Number(summary[2]), 0, `${P}: tests failed. ${describe(r)}`)
  assert.equal(r.status, 0, describe(r))
})
