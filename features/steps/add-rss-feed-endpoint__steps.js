const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { Given, When, Then, setDefaultTimeout } = require("@cucumber/cucumber");

setDefaultTimeout(60_000);

const DRIVER_SCRIPT = path.join(
  "features",
  "steps",
  "add-rss-feed-endpoint__driver",
  "check.exs"
);
const JSON_MARKER = "__KOGEN_RSS_JSON__";
const RFC822_UTC_REGEX =
  /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), \d{2} (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{4} \d{2}:\d{2}:\d{2} (\+0000|GMT)$/;

let dbMigrated = false;

function mixEnv() {
  const mixHome = process.env.MIX_HOME || path.join(os.homedir(), ".mix");
  const mixArchives =
    process.env.MIX_ARCHIVES || path.join(mixHome, "archives-otp27");
  return {
    ...process.env,
    MIX_ENV: "test",
    MIX_ARCHIVES: mixArchives,
  };
}

function ensureTestDbMigrated() {
  if (dbMigrated) {
    return;
  }
  execFileSync(
    "mise",
    ["exec", "--", "mix", "do", "ecto.create", "--quiet,", "ecto.migrate", "--quiet"],
    {
      encoding: "utf8",
      env: mixEnv(),
      maxBuffer: 10 * 1024 * 1024,
    }
  );
  dbMigrated = true;
}

function runDriver(mode, acceptHeader) {
  ensureTestDbMigrated();
  const stdout = execFileSync(
    "mise",
    ["exec", "--", "mix", "run", DRIVER_SCRIPT, mode, acceptHeader],
    {
      encoding: "utf8",
      env: mixEnv(),
      maxBuffer: 10 * 1024 * 1024,
    }
  );
  const line = stdout
    .split(/\r?\n/)
    .find((entry) => entry.startsWith(JSON_MARKER));
  assert.ok(
    line,
    `Expected driver JSON marker ${JSON_MARKER} in output:\n${stdout}`
  );
  return JSON.parse(line.slice(JSON_MARKER.length));
}

function getHeaderValues(headers, name) {
  const target = name.toLowerCase();
  return (headers && headers[target]) || [];
}

Given(
  "add-rss-feed-endpoint: a database with {int} Drops including Markdown formatting and an author with an email address",
  function (count) {
    this.driverMode = "populated";
    this.dropCount = count;
  }
);

Given(
  "add-rss-feed-endpoint: a Drop whose title and body contain XML special characters",
  function () {
    this.driverMode = "escaping";
  }
);

Given("add-rss-feed-endpoint: a database with zero Drops", function () {
  this.driverMode = "empty";
});

Given("add-rss-feed-endpoint: the application router", function () {
  this.driverMode = null;
});

Given(
  "add-rss-feed-endpoint: the repository specification and SEO documentation",
  function () {
    this.docContents = {};
  }
);

Given("add-rss-feed-endpoint: the RSS controller test file path", function () {
  this.testRun = null;
});

When(
  "add-rss-feed-endpoint: I request GET {string} with Accept {string}",
  function (requestPath, acceptHeader) {
    let mode = this.driverMode;
    if (!mode) {
      if (requestPath === "/rss.xml") {
        mode = "redirect";
      } else if (requestPath === "/") {
        mode = "autodiscovery";
      } else {
        throw new Error(`Unsupported request path without mode: ${requestPath}`);
      }
    }
    this.result = runDriver(mode, acceptHeader);
  }
);

When(
  "add-rss-feed-endpoint: I inspect the specification and SEO documentation files",
  function () {
    for (const relPath of ["spec/http.md", "spec/delivery.md", "docs/seo.md"]) {
      this.docContents[relPath] = fs.readFileSync(relPath, "utf8");
    }
  }
);

When("add-rss-feed-endpoint: I run {string}", function (command) {
  const parts = command.trim().split(/\s+/);
  assert.equal(parts[0], "mix", `Expected mix command, got: ${command}`);
  try {
    const output = execFileSync("mise", ["exec", "--", ...parts], {
      encoding: "utf8",
      env: mixEnv(),
      stdio: ["ignore", "pipe", "pipe"],
      maxBuffer: 10 * 1024 * 1024,
    });
    this.testRun = { exitCode: 0, output };
  } catch (err) {
    const stdout = err.stdout ? String(err.stdout) : "";
    const stderr = err.stderr ? String(err.stderr) : "";
    this.testRun = {
      exitCode: typeof err.status === "number" ? err.status : 1,
      output: `${stdout}\n${stderr}`,
    };
  }
});

Then(
  "add-rss-feed-endpoint: the feed responds with HTTP {int}, content-type starting with {string}, and no session cookie",
  function (expectedStatus, expectedContentTypePrefix) {
    assert.equal(
      this.result.status,
      expectedStatus,
      `Expected HTTP ${expectedStatus}, got ${this.result.status}`
    );
    const contentTypes = getHeaderValues(this.result.headers, "content-type");
    assert.ok(
      contentTypes.length > 0 &&
        contentTypes[0].toLowerCase().startsWith(expectedContentTypePrefix),
      `Expected content-type starting with ${expectedContentTypePrefix}, got ${JSON.stringify(contentTypes)}`
    );
    const setCookies = getHeaderValues(this.result.headers, "set-cookie");
    assert.equal(
      setCookies.length,
      0,
      `Expected no set-cookie header, got ${JSON.stringify(setCookies)}`
    );
  }
);

Then(
  "add-rss-feed-endpoint: the response is valid RSS 2.0 XML with channel title {string}, channel description {string}, and the latest {int} Drops",
  function (expectedTitle, expectedDescription, expectedCount) {
    assert.equal(
      this.result.xml_valid,
      true,
      `Expected valid RSS XML, got parse error: ${this.result.xml_error || "unknown"}`
    );
    const rss = this.result.rss;
    assert.equal(rss.version, "2.0", `Expected rss version 2.0, got ${rss.version}`);
    assert.equal(rss.channel_title, expectedTitle);
    assert.equal(rss.channel_description, expectedDescription);
    assert.equal(
      rss.items.length,
      expectedCount,
      `Expected ${expectedCount} RSS items, got ${rss.items.length}`
    );
    const actualTitles = rss.items.map((item) => item.title);
    const expectedTitles = this.result.expected_drops.map((d) => d.title);
    assert.deepEqual(actualTitles, expectedTitles);
  }
);

Then(
  "add-rss-feed-endpoint: each item has its title, absolute drop link and guid, Markdown-stripped description without author email, and RFC 822 UTC pubDate from inserted_at",
  function () {
    const items = this.result.rss.items;
    const expectedDrops = this.result.expected_drops;
    const endpointUrl = this.result.endpoint_url;
    const authorEmail = this.result.author_email;

    assert.equal(
      this.result.body.includes(authorEmail),
      false,
      `Feed body must not contain author email ${authorEmail}`
    );

    for (let i = 0; i < expectedDrops.length; i += 1) {
      const item = items[i];
      const drop = expectedDrops[i];
      const expectedUrl = `${endpointUrl}/d/${drop.short_id}/${drop.slug}`;

      assert.equal(item.title, drop.title);
      assert.equal(
        item.link,
        expectedUrl,
        `Expected absolute link ${expectedUrl}, got ${item.link}`
      );
      assert.equal(
        item.guid,
        expectedUrl,
        `Expected absolute guid ${expectedUrl}, got ${item.guid}`
      );
      assert.ok(
        item.description && item.description.trim().length > 0,
        `Expected non-empty description for ${drop.title}`
      );
      assert.equal(
        item.description.includes("**"),
        false,
        `Expected Markdown bold stripped from description: ${item.description}`
      );
      assert.equal(
        item.description.includes("```"),
        false,
        `Expected Markdown code fences stripped from description: ${item.description}`
      );
      assert.equal(
        item.description.includes("](https://"),
        false,
        `Expected Markdown links stripped from description: ${item.description}`
      );
      assert.equal(
        item.description.includes(authorEmail),
        false,
        `Description must not include author email`
      );
      assert.match(
        item.pub_date,
        RFC822_UTC_REGEX,
        `Expected RFC 822 UTC pubDate, got ${item.pub_date}`
      );
      assert.equal(
        Date.parse(item.pub_date),
        Date.parse(drop.inserted_at_iso),
        `Expected pubDate ${item.pub_date} to match ${drop.inserted_at_iso}`
      );
    }
  }
);

Then(
  "add-rss-feed-endpoint: the number of database queries for {int} Drops does not exceed the number of database queries for {int} Drops",
  function (largeCount, smallCount) {
    assert.ok(
      this.result.queries_small > 0,
      `Expected at least 1 DB query for ${smallCount} Drops, got ${this.result.queries_small}`
    );
    assert.ok(
      this.result.queries_large <= this.result.queries_small,
      `Expected query count for ${largeCount} Drops (${this.result.queries_large}) not to exceed query count for ${smallCount} Drops (${this.result.queries_small})`
    );
  }
);

Then(
  "add-rss-feed-endpoint: the XML parses cleanly and decodes the Drop title and body text containing special characters",
  function () {
    assert.equal(
      this.result.xml_valid,
      true,
      `Expected valid XML after escaping, got error: ${this.result.xml_error || "unknown"}`
    );
    assert.equal(this.result.rss.items.length, 1);
    const item = this.result.rss.items[0];
    assert.equal(item.title, this.result.expected_title);
    for (const token of ["&", "<", ">", '"', "'"]) {
      assert.ok(
        item.title.includes(token),
        `Expected decoded title to contain ${token}, got: ${item.title}`
      );
      assert.ok(
        item.description.includes(token),
        `Expected decoded description to contain ${token}, got: ${item.description}`
      );
    }
  }
);

Then(
  "add-rss-feed-endpoint: the response is valid RSS 2.0 XML with a valid channel and zero item elements",
  function () {
    assert.equal(
      this.result.xml_valid,
      true,
      `Expected valid RSS XML, got error: ${this.result.xml_error || "unknown"}`
    );
    assert.equal(this.result.rss.version, "2.0");
    assert.equal(this.result.rss.channel_title, "ElixirDrops");
    assert.equal(
      this.result.rss.channel_description,
      "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."
    );
    assert.equal(this.result.rss.items.length, 0);
  }
);

Then(
  "add-rss-feed-endpoint: the response is HTTP {int} redirecting to {string} with no session cookie",
  function (expectedStatus, expectedLocation) {
    assert.equal(
      this.result.status,
      expectedStatus,
      `Expected HTTP ${expectedStatus}, got ${this.result.status}`
    );
    const locations = getHeaderValues(this.result.headers, "location");
    assert.ok(
      locations.length > 0 &&
        (locations[0] === expectedLocation ||
          locations[0].endsWith(expectedLocation)),
      `Expected location redirecting to ${expectedLocation}, got ${JSON.stringify(locations)}`
    );
    const setCookies = getHeaderValues(this.result.headers, "set-cookie");
    assert.equal(
      setCookies.length,
      0,
      `Expected no set-cookie header, got ${JSON.stringify(setCookies)}`
    );
  }
);

Then(
  "add-rss-feed-endpoint: the HTML head contains an alternate {string} link titled {string} pointing to the absolute {string} URL",
  function (expectedType, expectedTitle, expectedPath) {
    assert.equal(this.result.status, 200);
    const expectedHref = `${this.result.endpoint_url}${expectedPath}`;
    const match = (this.result.rss_links || []).find(
      (link) =>
        link.rel === "alternate" &&
        link.type === expectedType &&
        link.title === expectedTitle &&
        link.href === expectedHref
    );
    assert.ok(
      match,
      `Expected <link rel="alternate" type="${expectedType}" title="${expectedTitle}" href="${expectedHref}"> in <head>, found: ${JSON.stringify(this.result.rss_links)}`
    );
  }
);

Then(
  "add-rss-feed-endpoint: {string} documents both {string} and {string}, and {string} and {string} mention {string}",
  function (httpSpec, feedRoute, rssRoute, deliverySpec, seoDoc, mentionedFeed) {
    assert.ok(
      this.docContents[httpSpec].includes(feedRoute),
      `Expected ${httpSpec} to document ${feedRoute}`
    );
    assert.ok(
      this.docContents[httpSpec].includes(rssRoute),
      `Expected ${httpSpec} to document ${rssRoute}`
    );
    assert.ok(
      this.docContents[deliverySpec].includes(mentionedFeed),
      `Expected ${deliverySpec} to mention ${mentionedFeed}`
    );
    assert.ok(
      this.docContents[seoDoc].includes(mentionedFeed),
      `Expected ${seoDoc} to mention ${mentionedFeed}`
    );
  }
);

Then(
  "add-rss-feed-endpoint: ExUnit exits 0 with at least {int} passing test and 0 failures",
  function (minTests) {
    assert.equal(
      this.testRun.exitCode,
      0,
      `Expected ExUnit exit 0, got ${this.testRun.exitCode}:\n${this.testRun.output}`
    );
    const match = this.testRun.output.match(
      /(\d+)\s+tests?,\s+(\d+)\s+failures?(?:,\s+(\d+)\s+skipped)?/
    );
    assert.ok(
      match,
      `Could not parse ExUnit summary from output:\n${this.testRun.output}`
    );
    const totalTests = Number.parseInt(match[1], 10);
    const failures = Number.parseInt(match[2], 10);
    const skipped = match[3] ? Number.parseInt(match[3], 10) : 0;
    assert.ok(
      totalTests >= minTests,
      `Expected at least ${minTests} tests to run, got ${totalTests}:\n${this.testRun.output}`
    );
    assert.equal(failures, 0, `Expected 0 failures, got ${failures}`);
    assert.equal(skipped, 0, `Expected 0 skipped tests, got ${skipped}`);
  }
);
