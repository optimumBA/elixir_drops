const { After, Given, Then, When } = require('@cucumber/cucumber')
const assert = require('node:assert')
const { execFileSync, spawn, spawnSync } = require('node:child_process')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const slow = { timeout: 110000 }
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

const pg = (name) =>
  path.join(
    execFileSync('pg_config', ['--bindir'], { encoding: 'utf8' }).trim(),
    name
  )

const answers = (port) =>
  spawnSync(pg('pg_isready'), ['-q', '-h', 'localhost', '-p', `${port}`])
    .status !== 2

const silentPort = () => {
  for (;;) {
    const port = 40000 + Math.floor(Math.random() * 20000)
    if (!answers(port)) return port
  }
}

const stub = (psql) => `#!/bin/sh
if [ "$1" = compile ]; then
  echo compile >> "$STUB_LOG"
  exit 0
fi
seen=$(PGPASSWORD=postgres "${psql}" -X -w -h localhost -p "\${PGPORT:-5432}" -U postgres -d postgres -tA -c 'show data_directory' -c 'show server_encoding' 2>&1) || {
  echo "** (DBConnection.ConnectionError) failed to connect: $seen"
  exit 1
}
echo "$1|\${PGPORT:-5432}|$(echo "$seen" | tr '\\n' '|')" >> "$STUB_LOG"
if [ "$1" = "$STUB_HOLD" ]; then
  : > "$STUB_LOG.held"
  exec sleep 100
fi
if [ "$1" = "$STUB_FAIL" ]; then
  exit 1
fi
`

const environment = (world) => {
  const env = { ...process.env }
  for (const name of [
    'PGHOST',
    'PGUSER',
    'PGPASSWORD',
    'PGDATABASE',
    'MAKEFLAGS',
    'MFLAGS',
    'MAKELEVEL',
  ]) {
    delete env[name]
  }
  env.PATH = `${path.join(world.root, 'bin')}${path.delimiter}${env.PATH}`
  env.PGPORT = `${world.port}`
  env.STUB_LOG = world.log
  env.STUB_FAIL = world.fail || ''
  env.STUB_HOLD = world.hold || ''
  return env
}

const calls = (world) =>
  fs.existsSync(world.log)
    ? fs
        .readFileSync(world.log, 'utf8')
        .trim()
        .split('\n')
        .map((line) => {
          const [command, port, data, encoding] = line.split('|')
          return { command, port, data, encoding }
        })
    : []

const output = (world) => fs.readFileSync(world.output, 'utf8')

const makeCi = (world) => {
  fs.rmSync(world.log, { force: true })
  const file = fs.openSync(world.output, 'w')
  const run = spawnSync('make', ['ci'], {
    env: environment(world),
    stdio: ['ignore', file, file],
    timeout: 90000,
  })
  fs.closeSync(file)
  world.status = run.status
}

const oneServer = (world) => {
  const seen = calls(world).filter((call) => call.command !== 'compile')
  assert.ok(
    seen.length > 0,
    `no mix database command reached a server\n${output(world)}`
  )
  assert.strictEqual(
    new Set(seen.map((call) => `${call.port} ${call.data}`)).size,
    1,
    `the commands reached different servers: ${JSON.stringify(seen)}`
  )
  return seen[0]
}

After({ tags: '@repair-main-ab17ec71' }, function () {
  if (!this.root) return
  if (this.child && this.child.exitCode === null) {
    try {
      process.kill(-this.child.pid, 'SIGKILL')
    } catch (error) {
      if (error.code !== 'ESRCH') throw error
    }
  }
  const temporary = [os.tmpdir(), '/tmp']
    .filter((folder) => fs.existsSync(folder))
    .map((folder) => fs.realpathSync(folder) + path.sep)
  const left = [this.own, ...calls(this).map((call) => call.data)]
  for (const data of left) {
    if (!data || !fs.existsSync(data)) continue
    const real = fs.realpathSync(data)
    if (!temporary.some((folder) => real.startsWith(folder))) continue
    spawnSync(pg('pg_ctl'), ['-D', real, '-w', '-m', 'immediate', 'stop'], {
      stdio: 'ignore',
    })
  }
  fs.rmSync(this.root, { recursive: true, force: true })
})

Given(
  'repair-main-ab17ec71: a stand-in mix that records the PostgreSQL server it reaches',
  function () {
    this.root = fs.mkdtempSync(path.join(os.tmpdir(), 'rm-'))
    this.log = path.join(this.root, 'calls')
    this.output = path.join(this.root, 'output')
    fs.mkdirSync(path.join(this.root, 'bin'))
    fs.writeFileSync(path.join(this.root, 'bin', 'mix'), stub(pg('psql')), {
      mode: 0o755,
    })
  }
)

Given(
  'repair-main-ab17ec71: nothing answers on the configured PostgreSQL port',
  function () {
    this.port = silentPort()
  }
)

Given('repair-main-ab17ec71: the mix ci command fails', function () {
  this.fail = 'ci'
})

Given('repair-main-ab17ec71: the mix ci command keeps running', function () {
  this.hold = 'ci'
})

When('repair-main-ab17ec71: I run make ci', slow, function () {
  makeCi(this)
})

When(
  'repair-main-ab17ec71: I run make ci against a PostgreSQL server I started myself',
  slow,
  function () {
    const data = path.join(this.root, 'own')
    const password = path.join(this.root, 'password')
    const env = { ...process.env, LC_ALL: 'en_US.UTF-8' }
    fs.writeFileSync(password, 'postgres\n')
    this.port = silentPort()
    execFileSync(
      pg('initdb'),
      [
        '-D',
        data,
        '-U',
        'postgres',
        `--pwfile=${password}`,
        '--auth=scram-sha-256',
        '--encoding=UTF8',
        '--locale=en_US.UTF-8',
      ],
      { env, stdio: 'ignore' }
    )
    this.own = data
    execFileSync(
      pg('pg_ctl'),
      [
        '-D',
        data,
        '-w',
        '-o',
        `-p ${this.port} -c listen_addresses=localhost -c unix_socket_directories=''`,
        '-l',
        path.join(this.root, 'server.log'),
        'start',
      ],
      { env, stdio: 'ignore' }
    )
    makeCi(this)
  }
)

When(
  'repair-main-ab17ec71: the process group of make ci is killed with SIGKILL while mix ci is running',
  slow,
  async function () {
    const file = fs.openSync(this.output, 'w')
    this.child = spawn('make', ['ci'], {
      detached: true,
      env: environment(this),
      stdio: ['ignore', file, file],
    })
    fs.closeSync(file)
    const exited = new Promise((resolve) => this.child.on('exit', resolve))
    const held = `${this.log}.held`
    const end = Date.now() + 90000
    while (
      !fs.existsSync(held) &&
      this.child.exitCode === null &&
      Date.now() < end
    ) {
      await sleep(100)
    }
    this.held = fs.existsSync(held)
    if (this.child.exitCode === null) {
      process.kill(-this.child.pid, 'SIGKILL')
      await exited
    }
  }
)

Then('repair-main-ab17ec71: make ci succeeds', function () {
  assert.strictEqual(this.status, 0, `make ci failed\n${output(this)}`)
})

Then('repair-main-ab17ec71: make ci fails', function () {
  assert.ok(
    this.status !== null && this.status !== 0,
    `make ci exit status ${this.status}\n${output(this)}`
  )
})

Then(
  'repair-main-ab17ec71: the gate ran mix compile, ecto.create, ci and ecto.rollback in that order',
  function () {
    assert.deepStrictEqual(
      calls(this).map((call) => call.command),
      ['compile', 'ecto.create', 'ci', 'ecto.rollback']
    )
  }
)

Then(
  'repair-main-ab17ec71: the database commands reached one UTF8 server as the postgres role',
  function () {
    assert.strictEqual(oneServer(this).encoding, 'UTF8')
  }
)

Then(
  'repair-main-ab17ec71: mix ci had reached a running server before the kill',
  function () {
    assert.ok(this.held, `mix ci never ran\n${output(this)}`)
  }
)

Then(
  'repair-main-ab17ec71: that server is stopped and its data folder is removed',
  slow,
  async function () {
    const { port, data } = oneServer(this)
    const end = Date.now() + 30000
    while ((answers(port) || fs.existsSync(data)) && Date.now() < end) {
      await sleep(200)
    }
    assert.ok(!answers(port), `a server still answers on port ${port}`)
    assert.ok(!fs.existsSync(data), `the data folder ${data} is still there`)
  }
)

Then(
  'repair-main-ab17ec71: the database commands used my server and it is still running',
  function () {
    const { data } = oneServer(this)
    assert.strictEqual(fs.realpathSync(data), fs.realpathSync(this.own))
    assert.ok(answers(this.port), 'my server was stopped')
  }
)
