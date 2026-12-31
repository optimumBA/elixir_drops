'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { Given, When, Then, After } = require('@cucumber/cucumber')

const P = 'elixirdrops-add-quint-spec: '
const SKIPPED = new Set(['.git', '.mise.toml', '_build', 'deps', 'node_modules', 'cover', 'tmp'])
const INVARIANT = /\bval\s+inv\s*(?::\s*bool\s*)?=/

function filesIn(copy, directory, extension) {
  const full = path.join(copy, directory)
  if (!fs.existsSync(full)) return []
  return fs
    .readdirSync(full)
    .filter((name) => name.endsWith(extension))
    .map((name) => path.join(full, name))
}

Given(`${P}a disposable copy of the checkout`, function () {
  const root = process.cwd()
  const copy = fs.mkdtempSync(path.join(os.tmpdir(), 'ed-spec-'))
  for (const name of fs.readdirSync(root)) {
    if (SKIPPED.has(name)) continue
    fs.cpSync(path.join(root, name), path.join(copy, name), {
      recursive: true,
      verbatimSymlinks: true,
      filter: (source) => path.basename(source) !== 'node_modules',
    })
  }
  fs.symlinkSync(path.join(root, 'quint/node_modules'), path.join(copy, 'quint/node_modules'))
  this.specCopy = copy
})

After(function () {
  if (this.specCopy) fs.rmSync(this.specCopy, { recursive: true, force: true })
})

Given(`${P}the root model gate is replaced by a passing stand-in`, function () {
  fs.writeFileSync(path.join(this.specCopy, 'scripts/check_quint.py'), '')
})

When(`${P}I run {string} in the copy`, { timeout: 110 * 1000 }, function (command) {
  const result = spawnSync('sh', ['-c', command], {
    cwd: this.specCopy,
    encoding: 'utf8',
    timeout: 100 * 1000,
    maxBuffer: 32 * 1024 * 1024,
  })
  assert.equal(result.error, undefined, `${P}${command} could not finish: ${result.error}`)
  this.specCommand = command
  this.specResult = result
})

Then(`${P}the command succeeds`, function () {
  const { status, stdout, stderr } = this.specResult
  assert.equal(status, 0, `${P}${this.specCommand} exited ${status}: ${`${stdout}${stderr}`.slice(-4000)}`)
})

Then(`${P}the command fails`, function () {
  assert.notEqual(this.specResult.status, 0, `${P}${this.specCommand} passed with a violated invariant`)
})

Then(`${P}{string} holds a feature with a scenario`, function (directory) {
  const found = filesIn(this.specCopy, directory, '.feature').some((file) => {
    const text = fs.readFileSync(file, 'utf8')
    return /^Feature:/m.test(text) && /^\s*Scenario:/m.test(text)
  })
  assert.ok(found, `${P}no feature with a scenario under ${directory}`)
})

Then(`${P}the models under {string} use the state {string}`, function (directory, state) {
  const found = filesIn(this.specCopy, directory, '.qnt').some((file) =>
    fs.readFileSync(file, 'utf8').includes(`"${state}"`)
  )
  assert.ok(found, `${P}no model under ${directory} uses the state "${state}"`)
})

Then(`${P}there is a state model under {string}`, function (directory) {
  assert.ok(filesIn(this.specCopy, directory, '.qnt').length > 0, `${P}no .qnt model under ${directory}`)
})

When(`${P}I break the invariant of the models under {string}`, function (directory) {
  const models = filesIn(this.specCopy, directory, '.qnt').filter((file) =>
    INVARIANT.test(fs.readFileSync(file, 'utf8'))
  )
  assert.ok(models.length > 0, `${P}no model under ${directory} defines val inv`)
  for (const file of models) {
    const text = fs.readFileSync(file, 'utf8')
    fs.writeFileSync(file, text.replace(INVARIANT, 'val inv = false val invBeforeBreak ='))
  }
})
