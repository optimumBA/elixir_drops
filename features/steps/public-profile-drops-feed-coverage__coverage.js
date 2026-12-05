'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'public-profile-drops-feed-coverage: '
const RUN_TIMEOUT_MS = 105000
const STEP_TIMEOUT_MS = 115000
const ANSI = /\u001b\[[0-9;]*m/g
const ALLOWED_PREFIXES = ['test/', '.kogen/', 'features/']
const UNTOUCHED = ['coveralls.json', 'test/test_helper.exs']
const LINE_REPORT = `features/steps/${P.trim().slice(0, -1)}__driver/line_report_test.exs`

function git(root, args) {
  return spawnSync('git', args, {
    cwd: root,
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  })
}

function gitOut(root, args) {
  const result = git(root, args)
  assert.equal(
    result.status,
    0,
    `${P}git ${args.join(' ')} failed with status ${result.status}: ${result.stderr}`
  )
  return result.stdout
}

function baseRevision(root) {
  const main = git(root, ['rev-parse', '--verify', '--quiet', 'main^{commit}'])
  if (main.status !== 0) return 'HEAD'
  const base = git(root, ['merge-base', 'HEAD', 'main'])
  return base.status === 0 ? base.stdout.trim() : 'HEAD'
}

function changedFiles(root, base) {
  const tokens = gitOut(root, [
    '-c',
    'core.quotepath=off',
    'diff',
    '--name-status',
    '--no-renames',
    '-z',
    base,
    '--',
  ])
    .split('\0')
    .filter(Boolean)
  const changes = []
  for (let i = 0; i + 1 < tokens.length; i += 2) {
    changes.push({ status: tokens[i][0], path: tokens[i + 1] })
  }
  gitOut(root, ['ls-files', '--others', '--exclude-standard', '-z'])
    .split('\0')
    .filter(Boolean)
    .forEach((file) => changes.push({ status: 'A', path: file }))
  return changes
}

const declaration = (line) => /^\s*(test|describe)\s/.test(line)

function runMix(world, args) {
  const result = spawnSync('mise', ['exec', '--', 'mix', 'test', '--cover', ...args], {
    cwd: process.cwd(),
    env: { ...process.env, MIX_ENV: 'test' },
    encoding: 'utf8',
    timeout: RUN_TIMEOUT_MS,
    maxBuffer: 256 * 1024 * 1024,
  })
  world.mixRun = {
    command: `MIX_ENV=test mix test --cover ${args.join(' ')}`.trim(),
    status: result.status,
    error: result.error ? String(result.error) : '',
    output: `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, ''),
  }
}

function tail(run) {
  return `${run.command}: exit status ${run.status}${run.error ? ` (${run.error})` : ''}, output tail:\n${run.output.slice(-3000)}`
}

function recordedRun(world) {
  assert.ok(world.mixRun, `${P}no mix test run was recorded`)
  return world.mixRun
}

When(
  P + 'the ExUnit suite runs with coverage in the test environment',
  { timeout: STEP_TIMEOUT_MS },
  function () {
    runMix(this, [])
  }
)

When(
  P +
    'the ExUnit suite runs with coverage and the feed line report in the test environment',
  { timeout: STEP_TIMEOUT_MS },
  function () {
    runMix(this, ['test', LINE_REPORT])
  }
)

Then(
  P +
    'the run exits with status 0 and reports 0 failures, 210 excluded and none skipped',
  function () {
    const run = recordedRun(this)
    const summary = run.output.match(/(\d+) tests?, (\d+) failures?/)
    assert.ok(summary, `${P}no ExUnit summary line found; ${tail(run)}`)
    assert.equal(Number(summary[2]), 0, `${P}tests failed; ${tail(run)}`)
    const excluded = run.output.match(/(\d+) excluded\b/)
    assert.equal(
      excluded ? Number(excluded[1]) : 0,
      210,
      `${P}the :feature exclusion changed; ${tail(run)}`
    )
    const skipped = run.output.match(/(\d+) skipped\b/)
    assert.equal(
      skipped ? Number(skipped[1]) : 0,
      0,
      `${P}tests were skipped; ${tail(run)}`
    )
    assert.equal(run.status, 0, `${P}mix test --cover did not exit 0; ${tail(run)}`)
  }
)

Then(P + 'the total coverage is at least {float} percent', function (minimum) {
  const run = recordedRun(this)
  const total = run.output.match(/\[TOTAL\]\s+(\d+(?:\.\d+)?)%/)
  assert.ok(total, `${P}no ExCoveralls [TOTAL] line found; ${tail(run)}`)
  assert.ok(
    Number(total[1]) >= minimum,
    `${P}total coverage ${total[1]}% is below ${minimum}%; ${tail(run)}`
  )
})

Then(
  P +
    'only files under test were added or changed, coveralls.json and test_helper.exs are unchanged and no existing test was removed',
  function () {
    const root = process.cwd()
    const base = baseRevision(root)
    const changes = changedFiles(root, base)
    const outside = changes.filter(
      (c) => !ALLOWED_PREFIXES.some((prefix) => c.path.startsWith(prefix))
    )
    assert.deepEqual(
      outside.map((c) => c.path),
      [],
      `${P}paths outside test/ changed relative to ${base}`
    )
    const touched = changes.filter((c) => UNTOUCHED.includes(c.path))
    assert.deepEqual(
      touched.map((c) => c.path),
      [],
      `${P}the coverage minimum, skip list or test helper changed relative to ${base}`
    )
    const removed = changes.filter(
      (c) => c.status === 'D' && c.path.startsWith('test/')
    )
    assert.deepEqual(
      removed.map((c) => c.path),
      [],
      `${P}existing test files were deleted relative to ${base}`
    )
    const lost = []
    for (const change of changes) {
      if (change.status !== 'M' || !change.path.startsWith('test/')) continue
      const before = gitOut(root, ['show', `${base}:${change.path}`])
        .split('\n')
        .filter(declaration)
        .map((line) => line.trim())
      const after = new Set(
        fs
          .readFileSync(path.join(root, change.path), 'utf8')
          .split('\n')
          .map((line) => line.trim())
      )
      before
        .filter((line) => !after.has(line))
        .forEach((line) => lost.push(`${change.path}: ${line}`))
    }
    assert.deepEqual(
      lost,
      [],
      `${P}existing test or describe declarations were removed or renamed`
    )
  }
)

// Regions of the public profile Drops feed, located by the text of the
// unchanged production source: [module, file, first line prefix, last line
// prefix, whether the last line belongs to the region, require the first line
// to be reported with calls above zero].
const REGIONS = {
  'the contributor-listing connection-error branch of the Drops feed query is exercised': [
    'ElixirDrops.Drops',
    'lib/elixir_drops/drops.ex',
    '    DBConnection.ConnectionError ->',
    '      {:error, :db_connection_error}',
    true,
    true,
  ],
  'the synchronous load_more path of the shared Drops list helper is exercised': [
    'ElixirDropsWeb.DropsListHelper',
    'lib/elixir_drops_web/live/drops_list_helper.ex',
    '  def load_more(socket, batch_size \\\\ 10)',
    '  defp assign_drop_cursor(socket, drops, search_query)',
    false,
    false,
  ],
  'the profile LiveView search, navbar and notification-loading handlers are exercised': [
    'ElixirDropsWeb.ProfileLive.Show',
    'lib/elixir_drops_web/live/profile_live/show.ex',
    '  def handle_event("profile_search_submit"',
    '  # The hook saves stream dom ids',
    false,
    false,
  ],
  'the profile LiveView new-notification and unknown-message handlers are exercised': [
    'ElixirDropsWeb.ProfileLive.Show',
    'lib/elixir_drops_web/live/profile_live/show.ex',
    '  def handle_info(',
    '  defp feed_state(%{batch_status: :loading})',
    false,
    false,
  ],
}

function reportedCalls(run, module) {
  const calls = new Map()
  for (const line of run.output.split('\n')) {
    const match = line.trim().match(/^PPDFC (\S+) (\d+) (\d+)$/)
    if (match && match[1] === module) {
      const number = Number(match[2])
      calls.set(number, (calls.get(number) || 0) + Number(match[3]))
    }
  }
  return calls
}

function regionAssertion(label) {
  Then(P + label, function () {
    const run = recordedRun(this)
    const [module, file, startText, endText, inclusiveEnd, requireHead] = REGIONS[label]
    const calls = reportedCalls(run, module)
    assert.ok(calls.size > 0, `${P}no PPDFC line report for ${module}; ${tail(run)}`)
    const lines = fs.readFileSync(path.join(process.cwd(), file), 'utf8').split('\n')
    const start = lines.findIndex((line) => line.startsWith(startText))
    assert.ok(start >= 0, `${P}${file}: cannot locate "${startText}"`)
    const end = lines.findIndex((line, i) => i > start && line.startsWith(endText))
    assert.ok(end >= 0, `${P}${file}: cannot locate "${endText}" after line ${start + 1}`)
    const last = inclusiveEnd ? end : end - 1
    const zero = []
    let reported = 0
    for (let i = start; i <= last; i++) {
      const hits = calls.get(i + 1)
      if (hits === undefined) continue
      reported += 1
      if (hits === 0) zero.push(`${i + 1}: ${lines[i].trim()}`)
    }
    assert.ok(reported > 0, `${P}${file}: no line of the region is reported by :cover`)
    assert.deepEqual(zero, [], `${P}${file} still has lines no test runs`)
    if (requireHead) {
      const head = calls.get(start + 1)
      assert.ok(
        head !== undefined && head > 0,
        `${P}${file}:${start + 1} "${lines[start].trim()}" is not reported with calls above zero`
      )
    }
  })
}

Object.keys(REGIONS).forEach(regionAssertion)
