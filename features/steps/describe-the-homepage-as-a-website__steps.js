const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { Given, When, Then, setDefaultTimeout } = require('@cucumber/cucumber');

setDefaultTimeout(60 * 1000);

const HELPER_PATH = path.join(
  'features',
  'steps',
  'describe-the-homepage-as-a-website__helper',
  'fetch_html.exs'
);

let dbPrepared = false;

function mixEnv(extra) {
  const mixHome = process.env.MIX_HOME || path.join(os.homedir(), '.mix');
  const mixArchives = process.env.MIX_ARCHIVES || path.join(mixHome, 'archives-otp27');
  return {
    ...process.env,
    MIX_ENV: 'test',
    MIX_ARCHIVES: mixArchives,
    ...extra
  };
}

function fetchPage(requestPath) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'kogen-website-ld-'));
  const outputPath = path.join(tmpDir, 'response.json');
  try {
    const args = dbPrepared
      ? ['exec', '--', 'mix', 'run', '--no-compile', HELPER_PATH]
      : [
          'exec',
          '--',
          'mix',
          'do',
          'ecto.create',
          '--quiet,',
          'ecto.migrate',
          '--quiet,',
          'run',
          HELPER_PATH
        ];

    try {
      execFileSync('mise', args, {
        cwd: process.cwd(),
        env: mixEnv({
          KOGEN_FETCH_PATH: requestPath,
          KOGEN_FETCH_OUT: outputPath
        }),
        stdio: 'pipe',
        encoding: 'utf8'
      });
    } catch (err) {
      const details = [err.stdout, err.stderr].filter(Boolean).join('\n');
      throw new Error(`Failed to fetch ${requestPath} via ${HELPER_PATH}: ${err.message}\n${details}`);
    }

    dbPrepared = true;
    const raw = fs.readFileSync(outputPath, 'utf8');
    return JSON.parse(raw);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

Given('describe-the-homepage-as-a-website: the application is ready to handle requests', function () {
  this.response = null;
  this.ldJsonScripts = [];
  this.parsedLdJson = null;
});

When('describe-the-homepage-as-a-website: an HTTP GET request is sent to {string}', function (requestPath) {
  this.response = fetchPage(requestPath);
  this.ldJsonScripts = [];
  this.parsedLdJson = null;
});

Then('describe-the-homepage-as-a-website: the response status is {int}', function (expectedStatus) {
  assert.equal(this.response.status, expectedStatus);
});

Then(
  'describe-the-homepage-as-a-website: the rendered HTML contains a script tag with type {string}',
  function (expectedType) {
    const matches = (this.response.scripts || []).filter(
      (script) =>
        typeof script.type === 'string' && script.type.toLowerCase() === expectedType.toLowerCase()
    );
    assert.ok(
      matches.length > 0,
      `Expected at least one <script type="${expectedType}"> block in rendered HTML, found none`
    );
    this.ldJsonScripts = matches;
  }
);

Then(
  'describe-the-homepage-as-a-website: the JSON-LD block is valid JSON with {string} equal to {string}',
  function (key, expectedValue) {
    assert.ok(this.ldJsonScripts.length > 0, 'No JSON-LD script block was found');
    let parsed = null;
    let parseError = null;
    for (const script of this.ldJsonScripts) {
      try {
        const candidate = JSON.parse(script.content);
        if (candidate && typeof candidate === 'object' && !Array.isArray(candidate)) {
          parsed = candidate;
          break;
        }
      } catch (err) {
        parseError = err;
      }
    }
    assert.ok(
      parsed !== null,
      `Expected valid JSON object in JSON-LD script block${parseError ? `: ${parseError.message}` : ''}`
    );
    assert.equal(parsed[key], expectedValue);
    this.parsedLdJson = parsed;
  }
);

Then(
  'describe-the-homepage-as-a-website: the JSON-LD block has {string} equal to {string}',
  function (key, expectedValue) {
    assert.ok(this.parsedLdJson !== null, 'No parsed JSON-LD object available');
    assert.equal(this.parsedLdJson[key], expectedValue);
  }
);

Then(
  'describe-the-homepage-as-a-website: the rendered HTML does not contain a {string} JSON-LD block',
  function (disallowedType) {
    const ldScripts = (this.response.scripts || []).filter(
      (script) =>
        typeof script.type === 'string' && script.type.toLowerCase() === 'application/ld+json'
    );
    for (const script of ldScripts) {
      const parsed = JSON.parse(script.content);
      assert.notEqual(
        parsed['@type'],
        disallowedType,
        `Expected rendered HTML not to contain a "${disallowedType}" JSON-LD block`
      );
    }
  }
);
