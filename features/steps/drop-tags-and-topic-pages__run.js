'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { Then, AfterAll } = require('@cucumber/cucumber')

const P = 'drop-tags-and-topic-pages'
const DIR = `features/steps/${P}__driver`
// A database of its own for this run, so the tree's migrations are applied from scratch.
const PARTITION = `_dtags${process.pid}`
// The server-side files share one run so the application boots once for them.
const SERVER_FILES = ['normalize_test.exs', 'storage_test.exs', 'topic_test.exs']
const cache = new Map()

function mixEnv(extra) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  return {
    ...process.env,
    MIX_ENV: 'test',
    MIX_ARCHIVES: archives,
    MIX_TEST_PARTITION: PARTITION,
    ...extra,
  }
}

// The first step passes its table as environment; a cached run without it is repeated.
function runFile(file, extra) {
  const browser = file === 'browser_test.exs'
  const group = browser ? 'browser' : 'server'
  const cached = cache.get(group)
  if (cached && (!extra || cached.extra)) return cached
  const files = browser ? [file] : SERVER_FILES
  const args = ['exec', '--', 'mix', 'test', '--trace']
  if (browser) args.push('--include', 'feature')
  args.push(...files.map((name) => `${DIR}/${name}`))
  const env = mixEnv(
    browser ? { FEATURE_TESTS: 'true', PW_TIMEOUT: '5000' } : extra
  )
  const result = spawnSync('mise', args, {
    encoding: 'utf8',
    timeout: 110000,
    maxBuffer: 64 * 1024 * 1024,
    env,
  })
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const run = {
    command: `mise ${args.join(' ')}`,
    output,
    failed,
    ran,
    summary: /\d+ tests?, \d+ failures?/.test(output),
    status: result.status,
    signal: result.signal,
    extra,
  }
  cache.set(group, run)
  return run
}

function assertPasses(file, name, extra) {
  const run = runFile(file, extra)
  const failureStart = run.output.indexOf(`) test ${name} (`)
  const excerpt =
    failureStart >= 0
      ? run.output.slice(failureStart, failureStart + 3000)
      : run.output.slice(-3000)
  const context = `test "${name}"; ran "${run.command}" (exit ${run.status}, signal ${run.signal}); output:\n${excerpt}`
  assert.ok(run.summary, `${P}: no ExUnit summary for ${context}`)
  assert.ok(run.ran.has(name), `${P}: did not run ${context}`)
  assert.ok(!run.failed.has(name), `${P}: failed ${context}`)
}

function step(sentence, file, name) {
  Then(`${P}: ${sentence}`, { timeout: 115000 }, function () {
    assertPasses(file, name)
  })
}

Then(
  `${P}: creating and updating a Drop stores or rejects these tags`,
  { timeout: 115000 },
  function (table) {
    const cases = table.hashes().map((row) => ({
      typed: JSON.parse(row.typed),
      stored: row.stored === 'rejected' ? null : JSON.parse(row.stored),
    }))
    assertPasses(
      'normalize_test.exs',
      'create and update store or reject the tag lists',
      { DROP_TAG_CASES: JSON.stringify(cases) }
    )
  }
)

step(
  'the drops table keeps tags as a non-null array that defaults to empty and has a GIN index',
  'storage_test.exs',
  'tags is a non-null array column with an empty default and a GIN index'
)
step(
  'full-text search finds a Drop by its tag at weight B',
  'storage_test.exs',
  'full-text search finds a Drop by its tag at weight B'
)
step(
  'an author tags a new Drop with suggestions and inline tags, and a reader follows a chip to the topic page',
  'browser_test.exs',
  'an author tags a new Drop and a reader follows a chip to the topic page'
)
step(
  'an author changes and then removes all tags of a Drop',
  'browser_test.exs',
  'an author changes and then removes all tags of a Drop'
)
step(
  'the editor shows an error and saves nothing for an invalid tag or a sixth tag',
  'browser_test.exs',
  'the editor refuses an invalid tag and a sixth tag'
)
step(
  'the topic page lists only published Drops of the topic, newest first, with a self-canonical link',
  'topic_test.exs',
  'the topic page lists published Drops newest first with a self-canonical link'
)
step(
  'an unknown, unused or unpublished-only topic answers 404',
  'topic_test.exs',
  'topics without published Drops answer 404'
)
step(
  'the sitemap lists each topic of published Drops once and no other topic',
  'topic_test.exs',
  'the sitemap lists each active topic once'
)
step(
  'the work of the topic page and the sitemap does not grow with the number of Drops',
  'topic_test.exs',
  'topic page and sitemap queries do not grow with the number of Drops'
)

AfterAll({ timeout: 60000 }, function () {
  if (cache.size === 0) return
  spawnSync('mise', ['exec', '--', 'mix', 'ecto.drop', '--quiet'], {
    encoding: 'utf8',
    timeout: 55000,
    env: mixEnv({}),
  })
})
