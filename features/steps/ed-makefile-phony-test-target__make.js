'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { Given, When, Then, After } = require('@cucumber/cucumber')

const P = 'ed-makefile-phony-test-target: '

// Copies the repository Makefile into a scratch directory in which a directory
// or file with the name of every target already exists, as the repository's own
// test directory does for the test target. A target that is not declared phony
// is then treated as already built.
Given(
  `${P}a scratch copy of the repository Makefile beside existing entries named ci and test and prettier-check and spec`,
  function () {
    const makefile = path.join(process.cwd(), 'Makefile')
    assert.ok(fs.existsSync(makefile), `${P}the repository root has no Makefile at ${makefile}`)
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ed-makefile-phony-'))
    this.edMakefileDir = dir
    fs.copyFileSync(makefile, path.join(dir, 'Makefile'))
    fs.mkdirSync(path.join(dir, 'ci'))
    fs.mkdirSync(path.join(dir, 'test'))
    fs.writeFileSync(path.join(dir, 'prettier-check'), '')
    fs.writeFileSync(path.join(dir, 'spec'), '')
  }
)

When(`${P}make -n {string} is run in the scratch copy`, function (target) {
  const env = { ...process.env, LC_ALL: 'C' }
  delete env.MAKEFLAGS
  delete env.MAKELEVEL
  delete env.MFLAGS
  const result = spawnSync('make', ['-n', target], {
    cwd: this.edMakefileDir,
    encoding: 'utf8',
    timeout: 30000,
    env,
  })
  assert.equal(result.error, undefined, `${P}make -n ${target} could not run: ${result.error}`)
  this.edTarget = target
  this.edStatus = result.status
  this.edOutput = `${result.stdout || ''}${result.stderr || ''}`
})

Then(`${P}the dry run succeeds and prints these lines in order:`, function (table) {
  const expected = table.raw().map((row) => row[0])
  const target = this.edTarget
  const output = this.edOutput
  assert.equal(this.edStatus, 0, `${P}make -n ${target} exited ${this.edStatus}; output: ${output}`)
  assert.ok(
    !/is up to date|Nothing to be done/.test(output),
    `${P}make -n ${target} treated the target as already built; output: ${output}`
  )
  const lines = output.split('\n').map((line) => line.trim())
  let from = 0
  for (const want of expected) {
    const at = lines.indexOf(want, from)
    assert.ok(at >= 0, `${P}make -n ${target} did not print the line "${want}" in order; output: ${output}`)
    from = at + 1
  }
})

After(function () {
  if (this.edMakefileDir) {
    fs.rmSync(this.edMakefileDir, { recursive: true, force: true })
  }
})
