'use strict'

const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const { When, Then } = require('@cucumber/cucumber')

const DRIVER =
  'features/steps/update-drop-sponsor-campaign-tag-q1-2027__driver/observe_test.exs'
const TIMEOUT = { timeout: 180000 }
let observation

function mix(args) {
  const archives =
    process.env.MIX_ARCHIVES ||
    `${process.env.MIX_HOME || `${process.env.HOME}/.mix`}/archives-otp27`
  const result = spawnSync('mise', ['exec', '--', 'mix', ...args], {
    encoding: 'utf8',
    timeout: 170000,
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, MIX_ENV: 'test', MIX_ARCHIVES: archives },
  })
  return {
    status: result.status,
    output: `${result.stdout || ''}${result.stderr || ''}`,
  }
}

function observe() {
  if (observation) return observation
  const run = mix(['test', '--trace', DRIVER])
  const marker = 'DROP_CAMPAIGN_OBSERVED '
  const line = run.output.split('\n').find((row) => row.includes(marker))
  assert.ok(run.status === 0 && line, run.output.slice(-4000))
  observation = JSON.parse(line.slice(line.indexOf(marker) + marker.length))
  return observation
}

When('drop-campaign: a visitor requests {string}', TIMEOUT, function (path) {
  this.dropCampaignResponse = observe().redirects[path]
})

Then('drop-campaign: the response status is {int}', function (status) {
  assert.equal(this.dropCampaignResponse.status, status)
})

Then('drop-campaign: the Location header is {string}', function (location) {
  assert.deepEqual(this.dropCampaignResponse.location, [location])
})

When(
  'drop-campaign: a visitor opens a Drop page, its placements are seen and clicked',
  TIMEOUT,
  function () {
    this.dropCampaignPage = observe()
  }
)

Then(
  'drop-campaign: no link on the page or redirect it leads to contains {string}',
  function (tag) {
    const { links, followed } = this.dropCampaignPage
    assert.equal(followed.length, 2)
    const emitted = [...links, ...followed.flat()]
    assert.deepEqual(
      emitted.filter((url) => url.includes(tag)),
      []
    )
  }
)

Then(
  'drop-campaign: the placement {string} links to {string} and reads {string}',
  function (selector, href, copy) {
    const placement = this.dropCampaignPage.placements[selector]
    assert.deepEqual(placement.href, [href])
    assert.ok(placement.text.includes(copy), placement.text)
  }
)

Then(
  'drop-campaign: one {string} event is recorded for each of {string} and {string}',
  function (kind, first, second) {
    const recorded = this.dropCampaignPage.events.filter((event) =>
      event.startsWith(`${kind} `)
    )
    assert.deepEqual(recorded.sort(), [`${kind} ${first}`, `${kind} ${second}`])
  }
)
