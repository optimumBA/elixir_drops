'use strict'

const assert = require('node:assert/strict')
const crypto = require('node:crypto')
const fs = require('node:fs')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const { Given, When, Then } = require('@cucumber/cucumber')

const P = 'spec-check-uses-the-rust-simulator: '

function sha256File(filePath) {
  return crypto.createHash('sha256').update(fs.readFileSync(filePath)).digest('hex')
}

Given(`${P}the repository checkout`, function () {
  this.quintRoot = process.cwd()
})

When(
  `${P}I run the model gate for model {string} with {int} samples and seed {int}`,
  { timeout: 110 * 1000 },
  function (model, samples, seed) {
    const result = spawnSync(
      'python3',
      ['scripts/check_quint.py', '--model', model, '--samples', String(samples), '--seeds', String(seed)],
      {
        cwd: this.quintRoot,
        encoding: 'utf8',
        timeout: 100 * 1000,
      }
    )
    assert.equal(result.error, undefined, `${P}python3 scripts/check_quint.py could not run: ${result.error}`)
    this.quintGateResult = result
    this.quintGateModel = model
    this.quintGateSamples = samples
  }
)

Then(`${P}the model gate succeeds and {string} records backend {string}`, function (receiptRelPath, expectedBackend) {
  const result = this.quintGateResult
  const output = `${result.stdout || ''}${result.stderr || ''}`
  assert.equal(result.status, 0, `${P}scripts/check_quint.py exited ${result.status}; output: ${output}`)

  const receiptPath = path.join(this.quintRoot, receiptRelPath)
  assert.ok(fs.existsSync(receiptPath), `${P}expected receipt at ${receiptRelPath}`)
  const raw = fs.readFileSync(receiptPath, 'utf8')
  const backendLine = `"backend": "${expectedBackend}"`
  const matchingLines = raw.split('\n').filter((line) => line.includes(backendLine)).length
  assert.equal(
    matchingLines,
    1,
    `${P}expected 1 line containing ${backendLine} in ${receiptRelPath}, found ${matchingLines}`
  )

  const receipt = JSON.parse(raw)
  assert.equal(receipt.backend, expectedBackend, `${P}expected receipt backend ${expectedBackend}, got ${receipt.backend}`)
  assert.equal(receipt.models.length, 1, `${P}expected 1 model in focused receipt, got ${receipt.models.length}`)
  assert.equal(receipt.models[0].model, this.quintGateModel)
  assert.equal(receipt.models[0].result, 'passed')
  assert.equal(receipt.models[0].simulation_traces, this.quintGateSamples)
})

When(`${P}I read {string}`, function (relPath) {
  const fullPath = path.join(this.quintRoot, relPath)
  assert.ok(fs.existsSync(fullPath), `${P}expected file at ${relPath}`)
  this.quintFilePath = relPath
  this.quintFileText = fs.readFileSync(fullPath, 'utf8')
})

Then(`${P}the file has {int} occurrences of {string}`, function (expectedCount, needle) {
  const count = this.quintFileText.split('\n').filter((line) => line.includes(needle)).length
  assert.equal(
    count,
    expectedCount,
    `${P}expected ${expectedCount} lines matching "${needle}" in ${this.quintFilePath}, found ${count}`
  )
})

Then(`${P}the file has {int} case-insensitive occurrences of {string}`, function (expectedCount, needle) {
  const lower = needle.toLowerCase()
  const count = this.quintFileText.split('\n').filter((line) => line.toLowerCase().includes(lower)).length
  assert.equal(
    count,
    expectedCount,
    `${P}expected ${expectedCount} lines case-insensitively matching "${needle}" in ${this.quintFilePath}, found ${count}`
  )
})

Then(`${P}the file mentions {string} at least once`, function (needle) {
  const count = this.quintFileText.split('\n').filter((line) => line.includes(needle)).length
  assert.ok(count > 0, `${P}expected ${this.quintFilePath} to mention "${needle}" at least once, found ${count}`)
})

When(`${P}I validate {string} against {string}`, function (receiptRelPath, scriptRelPath) {
  const receiptPath = path.join(this.quintRoot, receiptRelPath)
  const scriptPath = path.join(this.quintRoot, scriptRelPath)
  assert.ok(fs.existsSync(receiptPath), `${P}expected receipt at ${receiptRelPath}`)
  assert.ok(fs.existsSync(scriptPath), `${P}expected script at ${scriptRelPath}`)
  this.quintReceiptPath = receiptRelPath
  this.quintScriptPath = scriptRelPath
  this.quintReceipt = JSON.parse(fs.readFileSync(receiptPath, 'utf8'))
  this.quintScriptSha256 = sha256File(scriptPath)
})

Then(`${P}the validation receipt summary is {string}`, function (expectedSummary) {
  const receipt = this.quintReceipt
  const inputs = receipt.inputs_sha256 || {}
  const hashMatches = inputs[this.quintScriptPath] === this.quintScriptSha256
  const models = Array.isArray(receipt.models) ? receipt.models : []
  const mutations = Array.isArray(receipt.mutation_checks) ? receipt.mutation_checks : []
  const actualSummary = `${receipt.backend} ${hashMatches ? 'True' : 'False'} ${models.length} ${mutations.length}`
  assert.equal(
    actualSummary,
    expectedSummary,
    `${P}expected validation receipt summary "${expectedSummary}", got "${actualSummary}"`
  )

  assert.equal(receipt.samples_per_seed, 500, `${P}expected samples_per_seed 500, got ${receipt.samples_per_seed}`)
  assert.equal(receipt.max_steps, 300, `${P}expected max_steps 300, got ${receipt.max_steps}`)
  assert.deepEqual(receipt.seeds, [1009, 1019, 1029], `${P}expected seeds [1009, 1019, 1029]`)

  for (const inputPath of ['quint/package.json', 'quint/package-lock.json']) {
    const expectedHash = sha256File(path.join(this.quintRoot, inputPath))
    assert.equal(inputs[inputPath], expectedHash, `${P}inputs_sha256 mismatch for ${inputPath}`)
  }

  for (const model of models) {
    assert.equal(model.result, 'passed', `${P}model ${model.model} did not pass`)
    assert.equal(model.simulation_traces, 1500, `${P}model ${model.model} simulation_traces != 1500`)
    const modelHash = sha256File(path.join(this.quintRoot, `quint/${model.model}.qnt`))
    assert.equal(model.sha256, modelHash, `${P}model sha256 mismatch for quint/${model.model}.qnt`)
    for (const [witness, count] of Object.entries(model.witness_trace_counts || {})) {
      assert.ok(count > 0, `${P}witness ${model.model}/${witness} count must be > 0, got ${count}`)
    }
  }

  for (const check of mutations) {
    assert.equal(check.detected, true, `${P}mutation check ${check.model}/${check.scenario} not detected`)
  }
})
