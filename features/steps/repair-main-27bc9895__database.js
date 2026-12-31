const assert = require('node:assert');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { Given, When, Then, After } = require('@cucumber/cucumber');

const recorded = [
  '20:45:13.932 [error] Postgrex.Protocol (#PID<0.972.0> ("db_conn_1")) failed to connect: ** (DBConnection.ConnectionError) tcp connect (localhost:5432): connection refused - :econnrefused',
  'Process Label: "db_conn_1"',
  'Queue: [internal: {:connect, :init}]',
  'Postponed: []',
  'State: Postgrex.Protocol',
  'Callback mode: :handle_event_function, state_enter: false',
  "** (Mix) The database for ElixirDrops.Repo couldn't be created: killed",
  '',
].join('\n');

const stub = `#!/bin/sh
echo "$*" >> "$STUB_CALLS"
if [ "$1" = ecto.create ]; then
  cat "$STUB_OUTPUT"
  exit 1
fi
exit 0
`;

Given('repair-main-27bc9895: PostgreSQL refuses the connection when the database is created', function () {
  this.dir = fs.mkdtempSync(path.join(os.tmpdir(), 'repair-db-'));
  fs.writeFileSync(path.join(this.dir, 'mix'), stub, { mode: 0o755 });
  fs.writeFileSync(path.join(this.dir, 'output'), recorded);
  fs.writeFileSync(path.join(this.dir, 'calls'), '');
});

When('repair-main-27bc9895: a developer runs make ci', { timeout: 60000 }, function () {
  const env = {
    ...process.env,
    PATH: `${this.dir}${path.delimiter}${process.env.PATH}`,
    STUB_CALLS: path.join(this.dir, 'calls'),
    STUB_OUTPUT: path.join(this.dir, 'output'),
  };
  delete env.MAKEFLAGS;
  delete env.MAKELEVEL;
  delete env.MFLAGS;
  this.result = spawnSync('sh', ['-c', 'make --no-print-directory ci 2>&1'], {
    env,
    encoding: 'utf8',
    timeout: 50000,
  });
  this.calls = fs.readFileSync(path.join(this.dir, 'calls'), 'utf8').split('\n').filter(Boolean);
});

Then('repair-main-27bc9895: make ci exits with a failure', function () {
  assert.ok(
    Number.isInteger(this.result.status) && this.result.status !== 0,
    `make ci exit status ${this.result.status}:\n${this.result.stdout}`,
  );
});

Then("repair-main-27bc9895: the last line before make's own error contains {string}", function (text) {
  const lines = this.result.stdout
    .split('\n')
    .filter((line) => line.trim() !== '' && !/^make(\[\d+\])?: /.test(line));
  const last = lines[lines.length - 1] || '';
  assert.ok(last.includes(text), `last line was ${JSON.stringify(last)}`);
});

Then('repair-main-27bc9895: mix ci is not run', function () {
  assert.ok(!this.calls.includes('ci'), `mix calls: ${JSON.stringify(this.calls)}`);
});

After(function () {
  if (this.dir && path.basename(this.dir).startsWith('repair-db-')) {
    fs.rmSync(this.dir, { recursive: true, force: true });
  }
});
