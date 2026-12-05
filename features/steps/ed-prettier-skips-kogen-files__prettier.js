'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const P = 'ed-prettier-skips-kogen-files: '
const ROOT = process.cwd()
const UNFORMATTED = 'const  a = {b:1};\nmodule.exports=a\n'
const UNFORMATTED_JSON = '{"a":1,\n"b":[1,2]}\n'
const PRETTIER = 'assets/node_modules/prettier/bin/prettier.cjs'
const ANSI = /\u001b\[[0-9;]*m/g

const FIXTURES = {
  intent: {
    file: '.kogen/intents/ed-prettier-skips-kogen-files-fixture/unformatted.json',
    content: UNFORMATTED_JSON,
  },
  asset: {
    file: 'assets/js/ed-prettier-skips-kogen-files-unformatted.js',
    content: UNFORMATTED,
  },
  plain: {
    file: 'features/steps/ed-prettier-skips-kogen-files-fixture.js',
    content: UNFORMATTED,
  },
  generated: {
    file: 'features/steps/ed-prettier-skips-kogen-files-fixture__unformatted.js',
    content: UNFORMATTED,
  },
}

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

function withFixtures(world, names, fn) {
  const created = []
  const createdDirs = []
  const empty = path.join(ROOT, 'tmp', 'ed-prettier-skips-kogen-files-empty-ignore')
  try {
    fs.mkdirSync(path.dirname(empty), { recursive: true })
    fs.writeFileSync(empty, '')
    for (const name of names) {
      const { file, content } = FIXTURES[name]
      const abs = path.join(ROOT, file)
      let dir = path.dirname(abs)
      const missing = []
      while (!fs.existsSync(dir)) {
        missing.push(dir)
        dir = path.dirname(dir)
      }
      createdDirs.push(...missing)
      fs.mkdirSync(path.dirname(abs), { recursive: true })
      fs.writeFileSync(abs, content)
      created.push(abs)
      // The fixture must really be unformatted, or a pass would be vacuous.
      const direct = run('node', [PRETTIER, '--check', '--ignore-path', empty, file])
      assert.notEqual(
        direct.status,
        0,
        `${P}fixture ${file} is already formatted; prettier said: ${direct.output}`
      )
    }
    fn()
  } finally {
    for (const abs of created) fs.rmSync(abs, { force: true })
    for (const dir of createdDirs) fs.rmSync(dir, { recursive: true, force: true })
    fs.rmSync(empty, { force: true })
  }
  world.named = names.map((n) => FIXTURES[n].file)
}

function check(world) {
  const result = run('make', ['prettier-check'])
  assert.equal(result.error, undefined, `${P}make prettier-check could not run: ${result.error}`)
  assert.ok(
    result.output.includes('Checking formatting'),
    `${P}make prettier-check did not reach Prettier; exit ${result.status}, output: ${result.output}`
  )
  world.result = result
}

function names(world, name) {
  return world.result.output.includes(FIXTURES[name].file)
}

When(`${P}a maintainer runs make prettier-check`, function () {
  check(this)
})

When(`${P}a maintainer adds an unformatted JSON Intent file and runs make prettier-check`, function () {
  withFixtures(this, ['intent'], () => check(this))
  this.added = 'intent'
})

When(
  `${P}a maintainer adds an unformatted hand-written JavaScript file to assets and runs make prettier-check`,
  function () {
    withFixtures(this, ['asset'], () => check(this))
    this.added = 'asset'
  }
)

When(
  `${P}a maintainer adds an unformatted step file without a double underscore and one with a double underscore and runs make prettier-check`,
  function () {
    withFixtures(this, ['plain', 'generated'], () => check(this))
  }
)

Then(`${P}it exits 0`, function () {
  assert.equal(
    this.result.status,
    0,
    `${P}make prettier-check exited ${this.result.status}, output: ${this.result.output}`
  )
})

Then(`${P}the check output does not name the added file`, function () {
  assert.equal(
    this.result.output.includes(FIXTURES[this.added].file),
    false,
    `${P}make prettier-check named ${FIXTURES[this.added].file}: ${this.result.output}`
  )
})

Then(`${P}it exits non-zero and names the added file`, function () {
  assert.notEqual(this.result.status, 0, `${P}make prettier-check exited 0: ${this.result.output}`)
  assert.ok(
    this.result.output.includes(FIXTURES[this.added].file),
    `${P}make prettier-check did not name ${FIXTURES[this.added].file}: ${this.result.output}`
  )
})

Then(`${P}the check output names the hand-written step file`, function () {
  assert.ok(
    names(this, 'plain'),
    `${P}make prettier-check did not name ${FIXTURES.plain.file}: ${this.result.output}`
  )
})

Then(`${P}the check output does not name the generated step file`, function () {
  assert.equal(
    names(this, 'generated'),
    false,
    `${P}make prettier-check named ${FIXTURES.generated.file}: ${this.result.output}`
  )
})
