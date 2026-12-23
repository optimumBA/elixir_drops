'use strict'

const assert = require('node:assert/strict')
const crypto = require('node:crypto')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { Then } = require('@cucumber/cucumber')

const P = 'search-works-on-every-page-that-shows-it'
const DRIVER = `features/steps/${P}__driver/search_test.exs`
const TIMEOUT = { timeout: 115000 }
const runs = new Map()

// The number of tests each ExUnit file declared when this change was approved.
const DECLARED = {
  'test/elixir_drops/accounts_test.exs': 32,
  'test/elixir_drops/bookmarks_test.exs': 8,
  'test/elixir_drops/comments_test.exs': 47,
  'test/elixir_drops/drops/short_id_generator_test.exs': 1,
  'test/elixir_drops/drops_test.exs': 36,
  'test/elixir_drops/integration/drops_feed_query_test.exs': 3,
  'test/elixir_drops/integration/drops_search_test.exs': 4,
  'test/elixir_drops/integration/sponsor_reliability_test.exs': 4,
  'test/elixir_drops/markdown_cache_test.exs': 14,
  'test/elixir_drops/markdown_formatter_test.exs': 12,
  'test/elixir_drops/notifications_test.exs': 17,
  'test/elixir_drops/s3_helper_test.exs': 2,
  'test/elixir_drops/screenshot_generator_worker_helper_test.exs': 3,
  'test/elixir_drops/search_test.exs': 28,
  'test/elixir_drops/sitemap_test.exs': 8,
  'test/elixir_drops/sponsors_test.exs': 3,
  'test/elixir_drops/structured_data_test.exs': 7,
  'test/elixir_drops/workers/screenshot_completion_worker_test.exs': 6,
  'test/elixir_drops/workers/screenshot_generator_worker_test.exs': 6,
  'test/elixir_drops/workers/sitemap_generator_worker_test.exs': 6,
  'test/elixir_drops_web/code_snippet_helper_test.exs': 1,
  'test/elixir_drops_web/components/seo_meta_tags_component_test.exs': 2,
  'test/elixir_drops_web/controllers/archive_controller_test.exs': 1,
  'test/elixir_drops_web/controllers/code_snippet_controller_test.exs': 7,
  'test/elixir_drops_web/controllers/error_html_test.exs': 3,
  'test/elixir_drops_web/controllers/error_json_test.exs': 2,
  'test/elixir_drops_web/controllers/github_auth_controller_test.exs': 14,
  'test/elixir_drops_web/controllers/health_controller_test.exs': 1,
  'test/elixir_drops_web/controllers/markdown_controller_test.exs': 9,
  'test/elixir_drops_web/controllers/sponsor_redirect_controller_test.exs': 4,
  'test/elixir_drops_web/features/accessible_controls_test.exs': 12,
  'test/elixir_drops_web/features/card_footer_layout_test.exs': 1,
  'test/elixir_drops_web/features/dnsimple_sponsor_test.exs': 2,
  'test/elixir_drops_web/features/error_handling_test.exs': 23,
  'test/elixir_drops_web/features/masonry_scroll_flash_test.exs': 1,
  'test/elixir_drops_web/features/mobile_experience_test.exs': 21,
  'test/elixir_drops_web/features/realtime_test.exs': 16,
  'test/elixir_drops_web/features/sponsor_tracking_test.exs': 3,
  'test/elixir_drops_web/features/sponsor_visibility_test.exs': 1,
  'test/elixir_drops_web/features/ui_visual_test.exs': 10,
  'test/elixir_drops_web/features/user_drop_creation_test.exs': 19,
  'test/elixir_drops_web/features/user_drop_management_test.exs': 23,
  'test/elixir_drops_web/features/user_search_test.exs': 21,
  'test/elixir_drops_web/features/visitor_authentication_test.exs': 18,
  'test/elixir_drops_web/features/visitor_browsing_test.exs': 15,
  'test/elixir_drops_web/integration/dnsimple_sponsor_test.exs': 5,
  'test/elixir_drops_web/integration/sponsor_impression_test.exs': 4,
  'test/elixir_drops_web/integration/sponsor_redirect_reliability_test.exs': 1,
  'test/elixir_drops_web/live/bookmark_live_test.exs': 9,
  'test/elixir_drops_web/live/code_block_helper_test.exs': 9,
  'test/elixir_drops_web/live/drop_components_test.exs': 7,
  'test/elixir_drops_web/live/drop_live/show_test.exs': 28,
  'test/elixir_drops_web/live/drop_live_test.exs': 82,
  'test/elixir_drops_web/live/drops_batch_calculator_test.exs': 8,
  'test/elixir_drops_web/live/drops_list_helper_test.exs': 5,
  'test/elixir_drops_web/live/profile_live/show_test.exs': 18,
  'test/elixir_drops_web/live/search_helper_test.exs': 7,
  'test/elixir_drops_web/live/user_drop_live_test.exs': 64,
  'test/elixir_drops_web/user_auth_test.exs': 23,
}

function exunit(file) {
  if (runs.has(file)) return runs.get(file)
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync(
    'mise',
    ['exec', '--', 'mix', 'test', '--trace', file],
    {
      cwd: process.cwd(),
      encoding: 'utf8',
      timeout: 110000,
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives },
    }
  )
  const output = `${result.stdout || ''}${result.stderr || ''}`
  const summary = output.match(/(\d+) tests?, (\d+) failures?/)
  const ran = new Set()
  for (const m of output.matchAll(/^\s+\* test (.+?) \(\d/gm)) ran.add(m[1])
  const failed = new Set()
  for (const m of output.matchAll(/^\s+\d+\) test (.+?) \(/gm)) failed.add(m[1])
  const run = { output, summary, ran, failed, status: result.status }
  runs.set(file, run)
  return run
}

// The part of the output that explains one test, or the end of the run.
function excerpt(run, name) {
  const at = run.output.indexOf(`) test ${name} (`)
  return at < 0 ? run.output.slice(-3000) : run.output.slice(at, at + 3000)
}

function context(file, run, name) {
  return `${P}: ran "mix test --trace ${file}" (exit ${run.status}); output:\n${excerpt(run, name)}`
}

Then(`${P}: the driver test {string} passes`, TIMEOUT, function (name) {
  const run = exunit(DRIVER)
  const where = context(DRIVER, run, name)
  assert.ok(run.summary, `${P}: test "${name}": no ExUnit summary. ${where}`)
  assert.ok(run.ran.has(name), `${P}: test "${name}" did not run. ${where}`)
  assert.ok(!run.failed.has(name), `${P}: test "${name}" failed. ${where}`)
})

Then(
  `${P}: the existing tests in {string} pass, the file unchanged at SHA-256 {string}`,
  TIMEOUT,
  function (file, sha256) {
    const bytes = fs.readFileSync(path.join(process.cwd(), file))
    assert.equal(
      crypto.createHash('sha256').update(bytes).digest('hex'),
      sha256,
      `${P}: ${file} was changed`
    )
    const run = exunit(file)
    const where = context(file, run, '')
    assert.ok(run.summary, `${P}: no ExUnit summary. ${where}`)
    assert.ok(Number(run.summary[1]) > 0, `${P}: no test ran. ${where}`)
    assert.equal(Number(run.summary[2]), 0, `${P}: tests failed. ${where}`)
    assert.equal(run.status, 0, `${P}: mix test did not exit 0. ${where}`)
  }
)

Then(
  `${P}: no ExUnit test file declares fewer tests than at approval`,
  function () {
    const fewer = []
    for (const [file, expected] of Object.entries(DECLARED)) {
      const full = path.join(process.cwd(), file)
      const source = fs.existsSync(full) ? fs.readFileSync(full, 'utf8') : ''
      const declared = source.match(/^\s*(test|feature|property)[ (]+["~]/gm)
      const found = declared ? declared.length : 0
      if (found < expected) fewer.push(`${file}: ${found} of ${expected}`)
    }
    assert.deepEqual(fewer, [], `${P}: tests were removed`)
  }
)
