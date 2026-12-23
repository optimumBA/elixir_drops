'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'dependency-audit-passes: '
const ROOT = process.cwd()
const ANSI = /\u001b\[[0-9;]*m/g
const LOCK_LINE = /^\s+"([^"]+)":\s*\{:(hex|git),\s*(?::\w+|"[^"]*"),\s*"([^"]+)"/
const GIT_REVISION = /^[0-9a-f]{40}$/
const CLEAN = 'No retired or security advisory packages found'
// The request treats only advisories published after 23 December 2026 as new.
const NEW_FROM = '2026-12-24'

function mix(args, timeout) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const env = { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives }
  // The audit is judged without anything the host itself may ignore or cache.
  for (const name of ['HEX_IGNORE_ADVISORIES', 'HEX_IGNORE_RETIREMENTS', 'HEX_OFFLINE']) {
    delete env[name]
  }
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    cwd: ROOT,
    encoding: 'utf8',
    timeout,
    maxBuffer: 64 * 1024 * 1024,
    env,
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, '')
  return { status: result.status, output }
}

function readLock() {
  const packages = new Map()
  const text = fs.readFileSync(path.join(ROOT, 'mix.lock'), 'utf8')
  for (const line of text.split('\n')) {
    const m = line.match(LOCK_LINE)
    if (!m) continue
    const requires = [...line.matchAll(/\{:(\w+), "/g)].map((d) => d[1])
    packages.set(m[1], { version: m[3], requires })
  }
  return packages
}

function compare(a, b) {
  const pa = a.split('.').map((n) => parseInt(n, 10))
  const pb = b.split('.').map((n) => parseInt(n, 10))
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const d = (pa[i] || 0) - (pb[i] || 0)
    if (d !== 0) return d
  }
  return 0
}

async function hexApi(resource) {
  const response = await fetch(`https://hex.pm/api/${resource}`)
  assert.ok(response.ok, `${P}hex.pm answered ${response.status} for ${resource}`)
  return response.json()
}

async function advisories(pkg, version) {
  const release = await hexApi(`packages/${pkg}/releases/${version}`)
  return release.security_advisories || []
}

async function newAdvisories(pkg, version) {
  return (await advisories(pkg, version)).filter((a) => a.published_at >= NEW_FROM)
}

async function hasFixedRelease(pkg, id) {
  const { latest_stable_version: latest } = await hexApi(`packages/${pkg}`)
  return !(await advisories(pkg, latest)).some((a) => a.id === id)
}

When(`${P}a maintainer fetches the locked dependencies and runs mix hex.audit`, function () {
  this.fetch = mix(['deps.get', '--check-locked'], 65000)
  this.audit = mix(['hex.audit'], 45000)
  this.context =
    `ran "mix deps.get --check-locked" (exit ${this.fetch.status}) then ` +
    `"mix hex.audit" (exit ${this.audit.status}).\n` +
    `deps.get output tail:\n${this.fetch.output.slice(-1500)}\n` +
    `hex.audit output:\n${this.audit.output.slice(-3000)}`
})

Then(`${P}the output of mix hex.audit names none of these advisories:`, function (table) {
  const { output } = this.audit
  const named = table.raw().map(([id]) => id).filter((id) => output.includes(id))
  assert.deepEqual(named, [], `${P}mix hex.audit still names advisories. ${this.context}`)
  assert.ok(
    output.includes(CLEAN) || output.includes('Found '),
    `${P}mix hex.audit did not print its result. ${this.context}`
  )
})

// Exit 0, or every remaining finding is a new advisory that no release fixes.
Then(
  `${P}mix hex.audit exits 0, or fails only on advisories published after 23 December 2026 that no release fixes`,
  { timeout: 60000 },
  async function () {
    assert.equal(
      this.fetch.status,
      0,
      `${P}mix.lock does not resolve against mix.exs. ${this.context}`
    )
    const { status, output } = this.audit
    if (status === 0) {
      assert.ok(output.includes(CLEAN), `${P}the audit is not clean. ${this.context}`)
      return
    }
    assert.doesNotMatch(output, /^(Retired|Ignored|Denied)/m, `${P}${this.context}`)
    const findings = [...output.matchAll(/^ {2}(\S+) (\d\S*) - (\S+)/gm)]
    assert.ok(findings.length > 0, `${P}mix hex.audit failed without a finding. ${this.context}`)
    for (const [, pkg, version, id] of findings) {
      const isNew = (await newAdvisories(pkg, version)).some((a) => a.id === id)
      assert.ok(
        isNew,
        `${P}${id} on ${pkg} ${version} was published by 23 December 2026. ${this.context}`
      )
      assert.equal(
        await hasFixedRelease(pkg, id),
        false,
        `${P}${id} on ${pkg} ${version} has a fixed release that is not locked. ${this.context}`
      )
    }
  }
)

Then(`${P}mix.lock has these packages at this version or later:`, function (table) {
  const lock = readLock()
  const low = table
    .rows()
    .map(([pkg, minimum]) => ({ pkg, minimum, locked: lock.get(pkg)?.version }))
    .filter(({ minimum, locked }) => !locked || compare(locked, minimum) < 0)
  assert.deepEqual(low, [], `${P}packages are missing or locked below the required version`)
})

// A package may leave its recorded version only when a new advisory affects it
// or a package it is directly linked to in the lock. Git revisions never move.
Then(
  `${P}mix.lock keeps these packages at their recorded version, unless an advisory published after 23 December 2026 moves them:`,
  { timeout: 60000 },
  async function (table) {
    const lock = readLock()
    const recorded = new Map(table.rows())
    const unexplained = []
    for (const [pkg, version] of recorded) {
      const locked = lock.get(pkg)
      if (locked?.version === version) continue
      const linked = locked
        ? [pkg, ...locked.requires, ...[...lock.keys()].filter((p) => lock.get(p).requires.includes(pkg))]
        : []
      let explained = false
      if (!GIT_REVISION.test(version)) {
        for (const name of linked) {
          const from = recorded.get(name)
          if (!from || GIT_REVISION.test(from)) continue
          if ((await newAdvisories(name, from)).length > 0) explained = true
        }
      }
      if (!explained) unexplained.push(`${pkg}: ${version} -> ${locked?.version ?? 'removed'}`)
    }
    assert.deepEqual(unexplained, [], `${P}packages moved without a reason the request allows`)
  }
)

Then(`${P}{string} still contains these lines:`, function (file, text) {
  const lines = (s) => s.split('\n').map((l) => l.trim()).join('\n')
  assert.ok(
    lines(fs.readFileSync(path.join(ROOT, file), 'utf8')).includes(lines(text)),
    `${P}${file} no longer contains:\n${text}`
  )
})
