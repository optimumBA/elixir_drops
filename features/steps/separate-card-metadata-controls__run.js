'use strict'

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { performance } = require('node:perf_hooks')

const P = 'separate-card-metadata-controls'
const FILE = `features/steps/${P}__driver/footer_test.exs`
const AUTHOR = 'contributor_with_an_unusually_long_github_login'
const SHORT_AUTHOR = 'short_author'
const COMMENTS = 23
const READABILITY = /is not readable|cut with no title/

function run(viewports, author, comments) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const args = ['exec', '--', 'mix', 'test', '--trace', '--only', 'card_footer', FILE]
  const env = {
    ...process.env,
    MIX_ARCHIVES: archives,
    MIX_ENV: 'test',
    FEATURE_TESTS: 'true',
    PW_TIMEOUT: '5000',
    // A fresh port per run, so concurrent or orphaned test servers never collide.
    PORT_TEST: String(20000 + Math.floor(Math.random() * 20000)),
    FOOTER_AUTHOR: author,
    FOOTER_COMMENTS: String(comments),
    FOOTER_VIEWPORTS: viewports.map(([w, h]) => `${w}x${h}`).join(','),
  }
  const start = performance.now()
  // Output goes to a file, not pipes, so a hung browser child cannot keep this
  // process waiting after the timeout kills the runner.
  const log = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'footer-')), 'out.log')
  const fd = fs.openSync(log, 'w')
  const result = spawnSync('mise', args, {
    stdio: ['ignore', fd, fd],
    timeout: 100_000,
    killSignal: 'SIGKILL',
    env,
  })
  fs.closeSync(fd)
  const elapsed = ((performance.now() - start) / 1000).toFixed(1)
  const output = fs.readFileSync(log, 'utf8')
  const context = `Test "card footer keeps its metadata and options button apart": mise ${args.join(' ')} at ${env.FOOTER_VIEWPORTS} (exit ${result.status}, ${elapsed}s).`
  return { result, output, context }
}

function evidence(report, viewports, status) {
  const { result, output, context } = report
  assert.ifError(result.error)
  if (status !== undefined) {
    assert.equal(result.status, status, `${context}\n${output}`)
    const summary = status === 0 ? '1 test, 0 failures' : '1 test, 1 failure'
    assert.ok(
      output.includes(summary),
      `${context}\nExpected the footer test to run: ${summary}.\n${output}`
    )
  }
  const records = [...output.matchAll(/FOOTER_EVIDENCE (\[[^\r\n]+\])$/gm)]
  assert.equal(
    records.length,
    1,
    `${context}\nExpected one completed browser evidence record.\n${output}`
  )
  const rows = JSON.parse(records[0][1])
  assert.deepEqual(
    rows.map((row) => [row.width, row.height]),
    viewports,
    context
  )
  return rows
}

if (require.main === module) {
  // Shape-only focused observer controls: the same browser test and
  // assertions as acceptance, on one viewport each.
  try {
    const mode = process.argv[2]
    assert.ok(['good', 'bad'].includes(mode))
    if (mode === 'good') {
      const viewports = [[1280, 800]]
      const report = run(viewports, SHORT_AUTHOR, COMMENTS)
      const rows = evidence(report, viewports, 0)
      assert.ok(
        rows.every((row) => row.problems.length === 0 && row.intersects === false && row.opened === true),
        `${report.context}\n${JSON.stringify(rows)}`
      )
      console.log('observer accepted the separated footer at 1280')
    } else {
      const viewports = [[320, 640]]
      const report = run(viewports, AUTHOR, COMMENTS)
      const rows = evidence(report, viewports, 2)
      assert.ok(
        rows.every((row) => row.problems.length > 0),
        `${report.context}\nBaseline footer was expected to have problems at 320: ${JSON.stringify(rows)}`
      )
      console.log('observer rejected the overlapping footer at 320')
      process.exitCode = 1
    }
  } catch (error) {
    console.error(error.message)
    process.exitCode = 3
  }
} else {
  const { Then } = require('@cucumber/cucumber')

  Then(
    `${P}: at {int} by {int}, {int} by {int} and {int} by {int} the footer metadata of a Drop card by {string} with {int} comments never intersects its options button, which stays visible and opens its menu`,
    { timeout: 115_000 },
    async function (w1, h1, w2, h2, w3, h3, author, comments) {
      const viewports = [
        [w1, h1],
        [w2, h2],
        [w3, h3],
      ]
      const report = run(viewports, author, comments)
      await this.attach(`${report.context}\n${report.output}`, 'text/plain')
      const rows = evidence(report, viewports)
      const layout = rows.map((row) => ({
        width: row.width,
        problems: row.problems.filter((problem) => !READABILITY.test(problem)),
      }))
      assert.ok(
        layout.every((row) => row.problems.length === 0) &&
          rows.every((row) => row.intersects === false && row.opened === true),
        `${report.context}\nLayout problems: ${JSON.stringify(layout)}`
      )
    }
  )

  Then(
    `${P}: at {int} by {int} the metadata of that Drop card by {string} with {int} comments still holds the full author name and the comment count in its text or accessible name while its options button stays clear of it`,
    { timeout: 115_000 },
    async function (w, h, author, comments) {
      const viewports = [[w, h]]
      const report = run(viewports, author, comments)
      await this.attach(`${report.context}\n${report.output}`, 'text/plain')
      const rows = evidence(report, viewports)
      const problems = rows.map((row) => ({
        width: row.width,
        problems: row.problems,
      }))
      assert.ok(
        rows.every(
          (row) =>
            row.problems.length === 0 &&
            row.intersects === false &&
            row.text.includes(author) &&
            row.text.includes(String(comments))
        ),
        `${report.context}\nMeaning problems: ${JSON.stringify(problems)}`
      )
    }
  )
}
