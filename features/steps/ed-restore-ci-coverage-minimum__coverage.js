'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'ed-restore-ci-coverage-minimum: '
const RUN_TIMEOUT_MS = 105000
const STEP_TIMEOUT_MS = 115000
const ANSI = /\u001b\[[0-9;]*m/g
const ALLOWED_PREFIXES = ['test/', '.kogen/', 'features/']
const UNTOUCHED = ['coveralls.json', 'test/test_helper.exs']

function git(root, args) {
  const result = spawnSync('git', args, {
    cwd: root,
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  })
  return result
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

When(
  P + 'the ExUnit suite runs once with coverage in the test environment',
  { timeout: STEP_TIMEOUT_MS },
  function () {
    const result = spawnSync('mise', ['exec', '--', 'mix', 'test', '--cover'], {
      cwd: process.cwd(),
      env: { ...process.env, MIX_ENV: 'test' },
      encoding: 'utf8',
      timeout: RUN_TIMEOUT_MS,
      maxBuffer: 256 * 1024 * 1024,
    })
    this.mixRun = {
      status: result.status,
      error: result.error ? String(result.error) : '',
      output: `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, ''),
    }
  }
)

function tail(run) {
  return `exit status ${run.status}${run.error ? ` (${run.error})` : ''}, output tail:\n${run.output.slice(-3000)}`
}

Then(
  P +
    'the run exits with status 0 and reports 0 failures, at least {int} tests and exactly {int} excluded',
  function (minTests, excluded) {
    const run = this.mixRun
    assert.ok(run, `${P}no mix test run was recorded`)
    const summary = run.output.match(/(\d+) tests?, (\d+) failures?/)
    assert.ok(summary, `${P}no ExUnit summary line found; ${tail(run)}`)
    const count = (word) => {
      const found = run.output.match(new RegExp(`(\\d+) ${word}\\b`))
      return found ? Number(found[1]) : 0
    }
    assert.equal(Number(summary[2]), 0, `${P}tests failed; ${tail(run)}`)
    assert.ok(
      Number(summary[1]) >= minTests,
      `${P}expected at least ${minTests} tests, got ${summary[1]}; ${tail(run)}`
    )
    assert.equal(
      count('excluded'),
      excluded,
      `${P}the :feature exclusion changed; ${tail(run)}`
    )
    assert.equal(count('skipped'), 0, `${P}tests were skipped; ${tail(run)}`)
    assert.equal(
      run.status,
      0,
      `${P}mix test --cover did not exit 0; ${tail(run)}`
    )
  }
)

Then(P + 'the total coverage is at least {float} percent', function (minimum) {
  const run = this.mixRun
  assert.ok(run, `${P}no mix test run was recorded`)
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
