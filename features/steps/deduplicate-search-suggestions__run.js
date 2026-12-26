'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Given, Then } = require('@cucumber/cucumber')

const P = 'deduplicate-search-suggestions'
const DIR = `features/steps/${P}__driver`
const TIMEOUT = { timeout: 115000 }

function mixTest(args, extra) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const command = ['exec', '--', 'mix', 'test', ...args]
  const result = spawnSync('mise', command, {
    encoding: 'utf8',
    timeout: 110000,
    maxBuffer: 64 * 1024 * 1024,
    env: {
      ...process.env,
      MIX_ENV: 'test',
      MIX_ARCHIVES: archives,
      ...extra,
    },
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const context = `${P}: ran "mise ${command.join(' ')}" (exit ${result.status}, signal ${result.signal}); output:\n${output.slice(-4000)}`

  assert.ok(summary, `no ExUnit summary. ${context}`)
  assert.ok(Number(summary[1]) > 0, `no test ran. ${context}`)
  assert.equal(Number(summary[2]), 0, `tests failed. ${context}`)
  assert.equal(result.status, 0, `mix test did not exit 0. ${context}`)
}

function drive(file, data, extra = {}, args = []) {
  mixTest([...args, `${DIR}/${file}`], {
    ...extra,
    DEDUP_CASE: JSON.stringify(data),
  })
}

const column = (table) => table.raw().map((row) => row[0])

Given(
  `${P}: a signed-in user searched these queries, oldest first:`,
  function (table) {
    this.searches = column(table)
  }
)

Given(
  `${P}: the popular searches were recorded with these counts:`,
  function (table) {
    this.popular = table.raw().map(([query, count]) => [query, Number(count)])
  }
)

Then(
  `${P}: the user's suggestions for {string} are exactly these, history entries being the newest search of their query:`,
  TIMEOUT,
  function (prefix, table) {
    drive('history_test.exs', {
      prefix,
      searches: this.searches,
      popular: this.popular,
      expected: table.raw(),
    })
  }
)

Then(
  `${P}: with {int} and then {int} searches of {string} after one of {string}, suggestions for {string} list each once and the larger history uses no more search queries than the smaller`,
  TIMEOUT,
  function (first, second, repeated, single, prefix) {
    drive('count_test.exs', {
      counts: [first, second],
      repeated,
      single,
      prefix,
    })
  }
)

Then(
  `${P}: focusing the search for a visitor assigns and shows exactly these popular searches:`,
  TIMEOUT,
  function (table) {
    drive('focus_test.exs', {
      popular: this.popular,
      expected: column(table),
    })
  }
)

Then(
  `${P}: a visitor who opens the homepage and focuses the search box sees exactly these suggestions:`,
  TIMEOUT,
  function (table) {
    drive(
      'browser_test.exs',
      { popular: this.popular, expected: column(table) },
      { FEATURE_TESTS: 'true', PW_TIMEOUT: '5000' },
      ['--include', 'feature']
    )
  }
)

Then(
  `${P}: "mix test test\\/elixir_drops\\/search_suggestions_dedup_test.exs" runs at least one test with no failures`,
  TIMEOUT,
  function () {
    mixTest(['test/elixir_drops/search_suggestions_dedup_test.exs'], {})
  }
)
