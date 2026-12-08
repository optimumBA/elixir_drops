'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'ed-prettier-skips-vendored-assets: '
const ROOT = process.cwd()
const PRETTIER = 'assets/node_modules/prettier/bin/prettier.cjs'
const ANSI = /\u001b\[[0-9;]*m/g
const BAD_JS = 'const  edFixture = {a:"b"};\n'
const BAD_CSS = '\n.ed-fixture {\n      color: red;\n  margin:0\n}\n'

function run(cmd, args) {
  const nodeDir = path.dirname(process.execPath)
  const result = spawnSync(cmd, args, {
    cwd: ROOT,
    encoding: 'utf8',
    timeout: 100000,
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, PATH: `${nodeDir}${path.delimiter}${process.env.PATH}` },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, '')
  return { status: result.status, output, error: result.error }
}

// Edits (or creates) one file, confirms it is really unformatted, runs the
// real make target, and always puts the repository back.
function editAndCheck(world, file, mode) {
  const abs = path.join(ROOT, file)
  const existed = fs.existsSync(abs)
  const original = existed ? fs.readFileSync(abs) : null
  const empty = path.join(ROOT, 'tmp', 'ed-prettier-skips-vendored-assets-empty-ignore')
  const tmpDirExisted = fs.existsSync(path.join(ROOT, 'tmp'))
  try {
    assert.equal(existed, mode === 'append', `${P}${file} existence is ${existed}, expected ${mode === 'append'}`)
    fs.mkdirSync(path.dirname(empty), { recursive: true })
    fs.writeFileSync(empty, '')
    const bad = file.endsWith('.css') ? BAD_CSS : BAD_JS
    fs.writeFileSync(abs, existed ? Buffer.concat([original, Buffer.from(bad)]) : bad)
    // The edit must really be unformatted, or a pass would be vacuous.
    const direct = run('node', [PRETTIER, '--check', '--ignore-path', empty, file])
    assert.notEqual(direct.status, 0, `${P}edited ${file} is still formatted; prettier said: ${direct.output}`)
    const result = run('make', ['prettier-check'])
    assert.equal(result.error, undefined, `${P}make prettier-check could not run: ${result.error}`)
    assert.ok(
      result.output.includes('Checking formatting'),
      `${P}make prettier-check did not reach Prettier; exit ${result.status}, output: ${result.output}`
    )
    world.result = result
    world.file = file
  } finally {
    if (existed) fs.writeFileSync(abs, original)
    else fs.rmSync(abs, { force: true })
    fs.rmSync(empty, { force: true })
    if (!tmpDirExisted) fs.rmSync(path.join(ROOT, 'tmp'), { recursive: true, force: true })
  }
}

When(`${P}a maintainer mis-formats {string} and runs make prettier-check`, function (file) {
  editAndCheck(this, file, 'append')
})

When(`${P}a maintainer creates the badly formatted {string} and runs make prettier-check`, function (file) {
  editAndCheck(this, file, 'create')
})

Then(`${P}it exits 0`, function () {
  assert.equal(
    this.result.status,
    0,
    `${P}make prettier-check exited ${this.result.status} with ${this.file} mis-formatted, output: ${this.result.output}`
  )
})

Then(`${P}it exits non-zero and names the edited file`, function () {
  assert.notEqual(this.result.status, 0, `${P}make prettier-check exited 0 with ${this.file} mis-formatted: ${this.result.output}`)
  assert.ok(
    this.result.output.includes(this.file),
    `${P}make prettier-check did not name ${this.file}: ${this.result.output}`
  )
})
