'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { Given, When, Then, After } = require('@cucumber/cucumber')

const P = 'ed-dialyzer-shared-plt-cache: '
const ROOT = process.cwd()
const ANSI = /\u001b\[[0-9;]*m/g

// Loads the repository mix.exs the way Mix does and prints the Dialyzer settings
// the project function returns. When ED_CONFIG_OUT is set it also writes the
// settings, without plt_add_apps, as an Elixir term for a scratch project.
const READ_CODE = `
Mix.start()
Code.require_file(System.fetch_env!("ED_MIX_EXS"))
config = ElixirDrops.MixProject.project()[:dialyzer]
file = case config[:plt_file] do
  {:no_warn, file} -> file
  file -> file
end
IO.puts("plt_file=#{file}")
IO.puts("plt_core_path=#{config[:plt_core_path] || "(absent)"}")
if out = System.get_env("ED_CONFIG_OUT") do
  File.write!(out, inspect(Keyword.delete(config, :plt_add_apps), limit: :infinity))
end
`

function buildEnv(sets, extra) {
  const realHome = process.env.HOME || os.homedir()
  const env = { ...process.env }
  delete env.ELIXIR_DROPS_PLT_DIR
  delete env.XDG_CACHE_HOME
  // Keep the toolchain findable when a scenario points HOME somewhere else.
  env.MIX_HOME = process.env.MIX_HOME || path.join(realHome, '.mix')
  env.MIX_ARCHIVES = process.env.MIX_ARCHIVES || path.join(env.MIX_HOME, 'archives-otp27')
  env.MISE_DATA_DIR = process.env.MISE_DATA_DIR || path.join(realHome, '.local', 'share', 'mise')
  env.MISE_CONFIG_DIR = process.env.MISE_CONFIG_DIR || path.join(realHome, '.config', 'mise')
  env.MISE_STATE_DIR = process.env.MISE_STATE_DIR || path.join(realHome, '.local', 'state', 'mise')
  env.PATH = `${path.dirname(process.execPath)}${path.delimiter}${process.env.PATH}`
  for (const [name, value] of Object.entries(sets)) {
    if (value === null) delete env[name]
    else env[name] = value
  }
  return { ...env, ...extra }
}

function run(command, args, cwd, env, timeout) {
  const started = Date.now()
  const result = spawnSync(command, args, {
    cwd,
    encoding: 'utf8',
    timeout,
    maxBuffer: 64 * 1024 * 1024,
    env,
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`.replace(ANSI, '')
  return { status: result.status, output, error: result.error, ms: Date.now() - started }
}

function readConfig(cwd, sets, outFile) {
  const extra = { ED_MIX_EXS: path.join(ROOT, 'mix.exs') }
  if (outFile) extra.ED_CONFIG_OUT = outFile
  const result = run('mise', ['exec', '--', 'elixir', '-e', READ_CODE], cwd, buildEnv(sets, extra), 60000)
  assert.equal(result.error, undefined, `${P}reading the Dialyzer configuration failed to run: ${result.error}`)
  assert.equal(result.status, 0, `${P}reading the Dialyzer configuration exited ${result.status}; output: ${result.output}`)
  const file = /^plt_file=(.*)$/m.exec(result.output)
  const core = /^plt_core_path=(.*)$/m.exec(result.output)
  assert.ok(file && core, `${P}the configuration reader printed no plt_file and plt_core_path lines; output: ${result.output}`)
  return { pltFile: file[1], pltCorePath: core[1], output: result.output }
}

Given(`${P}the environment variable {string} is set to {string}`, function (name, value) {
  this.edSets = { ...(this.edSets || {}), [name]: value }
})

Given(`${P}the environment variable {string} is unset`, function (name) {
  this.edSets = { ...(this.edSets || {}), [name]: null }
})

When(`${P}the Dialyzer configuration is read from the Mix project config`, function () {
  this.edRead = readConfig(ROOT, this.edSets || {})
})

Then(`${P}the printed plt_file value is {string}`, function (expected) {
  assert.equal(this.edRead.pltFile, expected, `${P}plt_file was ${this.edRead.pltFile}; output: ${this.edRead.output}`)
})

Then(`${P}the printed plt_core_path value is {string}`, function (expected) {
  assert.equal(
    this.edRead.pltCorePath,
    expected,
    `${P}plt_core_path was ${this.edRead.pltCorePath}; output: ${this.edRead.output}`
  )
})

// Two scratch checkouts are tiny Mix projects in different directories. Each takes
// its Dialyzer settings from the repository mix.exs, evaluated with the scratch
// checkout as working directory, and runs the real dialyxir task against them.
Given(`${P}two scratch checkouts in different directories and an empty shared PLT directory`, function () {
  const base = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'ed-dialyzer-plt-')))
  this.edBase = base
  this.edShared = path.join(base, 'shared-plts')
  fs.mkdirSync(this.edShared)
  const deps = path.join(ROOT, 'deps')
  assert.ok(fs.existsSync(path.join(deps, 'dialyxir')), `${P}${deps}/dialyxir is missing; run mix deps.get`)
  this.edCheckouts = ['checkout-a', 'checkout-b'].map((name) => {
    const dir = path.join(base, name)
    fs.mkdirSync(path.join(dir, 'lib'), { recursive: true })
    fs.writeFileSync(
      path.join(dir, 'mix.exs'),
      `defmodule ScratchDialyzer.MixProject do
  use Mix.Project

  def project do
    [
      app: :scratch_dialyzer,
      version: "0.1.0",
      elixir: "~> 1.15",
      deps: [
        {:dialyxir, path: ${JSON.stringify(path.join(deps, 'dialyxir'))}, runtime: false},
        {:erlex, path: ${JSON.stringify(path.join(deps, 'erlex'))}, override: true}
      ],
      dialyzer: dialyzer_config()
    ]
  end

  def application, do: [extra_applications: []]

  defp dialyzer_config do
    {config, _bindings} = Code.eval_file(Path.join(__DIR__, "dialyzer_config.exs"))
    Keyword.put(config, :plt_ignore_apps, [:erlex, :dialyxir, :logger, :compiler])
  end
end
`
    )
    fs.writeFileSync(path.join(dir, 'lib', 'scratch.ex'), 'defmodule Scratch do\n  def one, do: 1\nend\n')
    fs.copyFileSync(path.join(ROOT, '.tool-versions'), path.join(dir, '.tool-versions'))
    return dir
  })
})

When(
  `${P}the Dialyzer configuration of the Mix project is read in each scratch checkout with ELIXIR_DROPS_PLT_DIR set to the shared directory`,
  function () {
    this.edReads = this.edCheckouts.map((dir) =>
      readConfig(dir, { ELIXIR_DROPS_PLT_DIR: this.edShared }, path.join(dir, 'dialyzer_config.exs'))
    )
  }
)

Then(
  `${P}in each scratch checkout the project PLT file is dialyzer.plt in the shared directory and the core PLT path is the shared directory`,
  function () {
    const expectedFile = path.join(this.edShared, 'dialyzer.plt')
    this.edReads.forEach((read, index) => {
      const dir = this.edCheckouts[index]
      assert.equal(read.pltFile, expectedFile, `${P}plt_file in ${dir} was ${read.pltFile}; output: ${read.output}`)
      assert.equal(
        read.pltCorePath,
        this.edShared,
        `${P}plt_core_path in ${dir} was ${read.pltCorePath}; output: ${read.output}`
      )
    })
  }
)

function dialyze(world, index) {
  const dir = world.edCheckouts[index]
  const env = buildEnv({ MIX_ENV: 'test' }, {})
  for (const args of [['deps.get'], ['deps.compile']]) {
    const prep = run('mise', ['exec', '--', 'mix', ...args], dir, env, 100000)
    assert.equal(prep.status, 0, `${P}mix ${args[0]} in ${dir} exited ${prep.status}; output: ${prep.output}`)
  }
  const result = run('mise', ['exec', '--', 'mix', 'dialyzer'], dir, env, 110000)
  assert.equal(result.error, undefined, `${P}mix dialyzer in ${dir} did not finish: ${result.error}`)
  assert.equal(result.status, 0, `${P}mix dialyzer in ${dir} exited ${result.status}; output: ${result.output}`)
  world.edRuns = world.edRuns || []
  world.edRuns[index] = result
}

When(`${P}mix dialyzer is run in the first scratch checkout`, function () {
  dialyze(this, 0)
})

When(`${P}mix dialyzer is run in the second scratch checkout`, function () {
  dialyze(this, 1)
})

Then(`${P}the first run built the PLT files in the shared directory`, function () {
  const first = this.edRuns[0]
  assert.match(first.output, /Adding \d+ modules to dialyzer\.plt/, `${P}the first run did not build dialyzer.plt; output: ${first.output}`)
  const files = fs.readdirSync(this.edShared)
  assert.ok(files.includes('dialyzer.plt'), `${P}the shared directory holds ${files.join(', ')} and no dialyzer.plt`)
  assert.ok(
    files.some((file) => /^dialyxir_erlang-.*\.plt$/.test(file)),
    `${P}the shared directory holds ${files.join(', ')} and no core PLT`
  )
})

Then(
  `${P}the second run printed no PLT-building output and finished in less time than the first run`,
  function () {
    const [first, second] = this.edRuns
    assert.doesNotMatch(second.output, /Adding \d+ modules/, `${P}the second run rebuilt the PLT; output: ${second.output}`)
    assert.match(second.output, /PLT is up to date/, `${P}the second run did not report an up-to-date PLT; output: ${second.output}`)
    assert.ok(
      second.ms < first.ms,
      `${P}the second run took ${second.ms} ms against ${first.ms} ms for the first run`
    )
  }
)

After(function () {
  if (this.edBase) fs.rmSync(this.edBase, { recursive: true, force: true })
})
