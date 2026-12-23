'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')

const P = 'notification-read-test-decides-reliably'
const SHOW = 'lib/elixir_drops_web/live/drop_live/show.ex'
const HELPERS = 'lib/elixir_drops_web/live/live_helpers.ex'
const CLICK_MARKER = 'MARK_ALL_AS_READ_HANDLED'

function copy(from, to) {
  const result = spawnSync('cp', ['-a', from, to], { encoding: 'utf8' })
  assert.equal(result.status, 0, `${P}: cp ${from} failed: ${result.stderr}`)
}

// Copies every entry of `from` into `to`, except the named ones.
function copyEntries(from, to, except) {
  fs.mkdirSync(to, { recursive: true })
  for (const name of fs.readdirSync(from)) {
    if (!except.includes(name))
      copy(fs.realpathSync(path.join(from, name)), path.join(to, name))
  }
}

// The committed application stays untouched: each forced order is made in a
// temporary copy that shares only the fetched dependencies.
function throwawayCopy() {
  const root = process.cwd()
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'notification-read-'))
  copyEntries(root, dir, ['.git', '.kogen', '_build', 'assets', 'deps', 'tmp'])
  copyEntries(path.join(root, 'assets'), path.join(dir, 'assets'), ['node_modules'])
  if (fs.existsSync(path.join(root, '_build'))) {
    copyEntries(path.join(root, '_build'), path.join(dir, '_build'), ['dev'])
  }
  for (const shared of ['deps', 'assets/node_modules']) {
    fs.symlinkSync(path.join(root, shared), path.join(dir, shared))
  }
  return dir
}

function mutate(dir, file, anchor, replacement) {
  const full = path.join(dir, file)
  const source = fs.readFileSync(full, 'utf8')
  const found = source.match(new RegExp(anchor.source, 'g')) || []
  assert.equal(found.length, 1, `${P}: expected ${anchor} once in ${file}`)
  fs.writeFileSync(full, source.replace(anchor, replacement))
}

function delayNewComment(dir, milliseconds) {
  mutate(
    dir,
    SHOW,
    /def handle_info\(\{:new_comment,.*\bdo\n/,
    (head) => `${head}    Process.sleep(${milliseconds})\n`
  )
}

function keepShownCount(dir) {
  mutate(
    dir,
    HELPERS,
    /\|> assign\(:notification_count, 0\)/,
    () => `|> tap(fn _socket -> IO.puts(:stderr, "${CLICK_MARKER}") end)`
  )
}

function testLine(dir, name, file) {
  const lines = fs.readFileSync(path.join(dir, file), 'utf8').split('\n')
  const index = lines.findIndex((text) => text.includes(`test "${name}"`))
  assert.ok(index >= 0, `${P}: no test "${name}" in ${file}`)
  return index + 1
}

// Runs exactly the named test with `mix test` and reports how ExUnit decided it.
// ExUnit exits 0 for a skipped test, so the executed count is read as well.
function runTest(dir, name, file) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const target = `${file}:${testLine(dir, name, file)}`
  const args = ['exec', '--', 'mix', 'test', target]
  const result = spawnSync('mise', args, {
    cwd: dir,
    encoding: 'utf8',
    maxBuffer: 32 * 1024 * 1024,
    timeout: 100_000,
    killSignal: 'SIGKILL',
    env: {
      ...process.env,
      MIX_ARCHIVES: archives,
      MIX_ENV: 'test',
      MISE_TRUSTED_CONFIG_PATHS: dir,
    },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const start = Math.max(output.indexOf('  1) test'), 0)
  const context = `${P}: test "${name}": mise ${args.join(' ')} (exit ${result.status}); output:\n${output.slice(start, start + 1500)}\n...\n${output.slice(-1500)}`
  assert.ifError(result.error)

  const summary = output.match(/^(\d+) tests?, (\d+) failures?(.*)$/m)
  assert.ok(summary, `${P}: no ExUnit summary. ${context}`)
  const count = (label) =>
    Number((summary[3].match(new RegExp(`(\\d+) ${label}`)) || [0, 0])[1])
  const executed = Number(summary[1]) - count('excluded') - count('skipped')
  assert.equal(executed, 1, `${P}: the test did not run. ${context}`)

  return {
    status: result.status,
    failures: Number(summary[2]),
    output,
    context,
  }
}

function assertPasses({ status, failures, context }) {
  assert.equal(failures, 0, context)
  assert.equal(status, 0, context)
}

// The marker shows that the test got past the count of 1 and clicked.
function assertFailsAfterClick({ status, failures, output, context }) {
  assert.equal(failures, 1, `${P}: the test did not fail. ${context}`)
  assert.notEqual(status, 0, context)
  assert.ok(output.includes(CLICK_MARKER), context)
}

// Observer controls: the same observers on a known-good and a known-bad copy.
function control(mode) {
  const name = 'user can mark notifications as read'
  const file = 'test/elixir_drops_web/live/drop_live/show_test.exs'
  const observe = (change, assertion) => {
    const dir = throwawayCopy()
    try {
      change(dir)
      const report = runTest(dir, name, file)
      assertion(report)
    } finally {
      fs.rmSync(dir, { recursive: true, force: true })
    }
  }
  const unchanged = () => {}
  const skipTest = (dir) => {
    const lines = fs.readFileSync(path.join(dir, file), 'utf8').split('\n')
    lines.splice(testLine(dir, name, file) - 1, 0, '    @tag :skip')
    fs.writeFileSync(path.join(dir, file), lines.join('\n'))
  }
  const rejects = (change, assertion, reason) =>
    assert.throws(() => observe(change, assertion), reason)

  if (mode === 'good') {
    observe(unchanged, assertPasses)
    console.log('observer accepted a passing run')
    observe(keepShownCount, assertFailsAfterClick)
    console.log('observer accepted a failure after the click')
  } else {
    assert.equal(mode, 'bad')
    rejects(skipTest, assertPasses, /the test did not run/)
    console.log('observer rejected a skipped test')
    rejects(unchanged, assertFailsAfterClick, /the test did not fail/)
    console.log('observer rejected a run that passed')
    process.exitCode = 1
  }
}

if (require.main === module) {
  try {
    control(process.argv[2])
  } catch (error) {
    console.log(error.message)
    process.exitCode = 3
  }
} else {
  const { After, Given, Then } = require('@cucumber/cucumber')

  After(function () {
    if (this.notificationReadCopy) {
      fs.rmSync(this.notificationReadCopy, { recursive: true, force: true })
    }
  })

  Given(
    `${P}: a copy of the repository in which DropLive.Show delays the new_comment handling by {int} s before the comment is created`,
    { timeout: 60_000 },
    function (seconds) {
      this.notificationReadCopy = throwawayCopy()
      delayNewComment(this.notificationReadCopy, seconds * 1000)
    }
  )

  Given(
    `${P}: a copy of the repository in which handling the mark-all-as-read click leaves the shown count unchanged`,
    { timeout: 60_000 },
    function () {
      this.notificationReadCopy = throwawayCopy()
      keepShownCount(this.notificationReadCopy)
    }
  )

  Then(
    `${P}: in that copy mix test runs the test {string} of {string} and it passes`,
    { timeout: 115_000 },
    function (name, file) {
      assertPasses(runTest(this.notificationReadCopy, name, file))
    }
  )

  Then(
    `${P}: in that copy mix test runs the test {string} of {string} and it still fails after the click is handled`,
    { timeout: 115_000 },
    function (name, file) {
      assertFailsAfterClick(runTest(this.notificationReadCopy, name, file))
    }
  )
}
