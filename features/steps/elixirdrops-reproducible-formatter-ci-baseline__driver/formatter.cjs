const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { createHash } = require('node:crypto')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const cli = 'assets/node_modules/prettier/bin/prettier.cjs'
const versions = { prettier: '3.6.2', 'prettier-plugin-toml': '2.0.6' }
const configFiles = [
  'Makefile',
  '.prettierrc.js',
  '.prettierignore',
  '.gitignore',
]

function fixture(root, kind) {
  if (kind === 'unformatted TOML') {
    return { name: 'formatter-fixture.toml', bytes: 'answer=42\n' }
  }
  assert.equal(kind, 'signed-base JavaScript')
  const bytes = fs.readFileSync(
    path.join(
      root,
      '.kogen/intents/elixirdrops-reproducible-formatter-ci-baseline/signed-base-drops_container.js.txt'
    )
  )
  assert.equal(
    createHash('sha256').update(bytes).digest('hex'),
    '2a1a65ec1d420c14b0e591686986d2e51ea40a0224f20378206905342345fbac',
    'signed-base drops_container.js fixture bytes changed'
  )
  return { name: 'assets/js/hooks/drops_container.js', bytes }
}

function run(root, command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: 'utf8',
    env: { ...process.env, NO_COLOR: '1' },
    timeout: 25_000,
  })
  if (result.error) throw result.error
  return {
    ...result,
    diagnostic: `${[command, ...args].join(' ')} exited ${result.status}\n${result.stdout}${result.stderr}`,
  }
}

function check(root, unformattedFile) {
  const result = run(root, 'make', ['prettier-check'])
  if (unformattedFile) {
    assert.equal(result.status, 2, result.diagnostic)
    assert.ok(
      result.stderr.split(/\r?\n/).includes(`[warn] ${unformattedFile}`),
      `Expected a formatting warning for ${unformattedFile}\n${result.diagnostic}`
    )
  } else {
    assert.equal(result.status, 0, result.diagnostic)
    assert.ok(
      result.stdout
        .split(/\r?\n/)
        .includes('All matched files use Prettier code style!'),
      `Expected Prettier's clean-check summary\n${result.diagnostic}`
    )
  }
}

function withTemp(fn) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'elixirdrops-formatter-'))
  try {
    return fn(temp)
  } finally {
    fs.rmSync(temp, { recursive: true, force: true })
  }
}

function write(root, { name, bytes }) {
  const file = path.join(root, name)
  fs.mkdirSync(path.dirname(file), { recursive: true })
  fs.writeFileSync(file, bytes)
}

function checkFixture(root, input) {
  withTemp((temp) => {
    for (const name of configFiles) {
      fs.copyFileSync(path.join(root, name), path.join(temp, name))
    }
    fs.mkdirSync(path.join(temp, 'assets'))
    fs.symlinkSync(
      path.join(root, 'assets/node_modules'),
      path.join(temp, 'assets/node_modules'),
      'dir'
    )
    write(temp, input)
    check(temp, input.name)
    const repaired = run(temp, process.execPath, [cli, '--write', input.name])
    assert.equal(repaired.status, 0, repaired.diagnostic)
    check(temp)
  })
}

function readJson(root, file) {
  return JSON.parse(fs.readFileSync(path.join(root, file), 'utf8'))
}

function checkCheckout(root) {
  check(root)
  const manifest = readJson(root, 'assets/package.json')
  const lock = readJson(root, 'assets/package-lock.json')
  for (const [name, version] of Object.entries(versions)) {
    assert.equal(
      manifest.devDependencies[name],
      version,
      `${name} must be pinned in assets/package.json`
    )
    assert.equal(
      lock.packages[`node_modules/${name}`]?.version,
      version,
      `${name} must be locked`
    )
    assert.equal(
      readJson(root, `assets/node_modules/${name}/package.json`).version,
      version,
      `${name} must be installed from the pin`
    )
  }
}

module.exports = { checkCheckout, checkFixture, fixture }

// Focused observer controls, independent of not-yet-implemented production wiring.
if (require.main === module) {
  const outcome = process.argv[2]
  assert.ok(['good', 'bad'].includes(outcome))
  const root = process.cwd()
  withTemp((temp) => {
    write(temp, {
      name: 'assets/package.json',
      bytes:
        JSON.stringify({ private: true, devDependencies: versions }, null, 2) +
        '\n',
    })
    const installed = run(temp, 'npm', [
      'install',
      '--prefix',
      'assets',
      '--ignore-scripts',
      '--include=dev',
      '--no-audit',
      '--no-fund',
      '--fetch-retries=0',
    ])
    assert.equal(installed.status, 0, installed.diagnostic)
    write(temp, {
      name: 'Makefile',
      bytes: `prettier-check:\n\t@node ${cli} --check .\n`,
    })
    write(temp, {
      name: '.prettierrc.js',
      bytes: `module.exports = {\n  trailingComma: 'es5',\n  tabWidth: 2,\n  semi: false,\n  singleQuote: true,\n  plugins: [require.resolve('./assets/node_modules/prettier-plugin-toml')],\n}\n`,
    })
    write(temp, { name: '.prettierignore', bytes: '' })
    write(temp, { name: '.gitignore', bytes: '' })
    for (const kind of ['signed-base JavaScript', 'unformatted TOML']) {
      checkFixture(temp, fixture(root, kind))
    }
    checkCheckout(temp)
    if (outcome === 'bad') {
      write(temp, fixture(root, 'unformatted TOML'))
      try {
        checkCheckout(temp)
      } catch (error) {
        if (!error.message.includes('[warn] formatter-fixture.toml'))
          throw error
        console.error('observer rejected a checkout with unformatted TOML')
        process.exitCode = 1
        return
      }
      throw new Error('observer falsely accepted an unformatted checkout')
    }
    console.log(
      'observer accepted the formatted checkout and both fixture round trips'
    )
  })
}
