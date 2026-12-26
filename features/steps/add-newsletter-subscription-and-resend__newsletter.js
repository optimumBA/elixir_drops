const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { Given, When, Then } = require("@cucumber/cucumber");

const DRIVER = path.join(
  "features",
  "steps",
  "add-newsletter-subscription-and-resend__driver",
  "check.exs"
);

function runDriver(mode) {
  const mixHome = process.env.MIX_HOME || path.join(process.env.HOME || "", ".mix");
  const mixArchives = process.env.MIX_ARCHIVES || path.join(mixHome, "archives-otp27");
  const res = spawnSync(
    "mise",
    ["exec", "--", "mix", "run", DRIVER, mode],
    {
      encoding: "utf8",
      env: {
        ...process.env,
        MIX_ENV: "test",
        MIX_ARCHIVES: mixArchives,
      },
      timeout: 110000,
    }
  );
  return {
    status: res.status === null ? 1 : res.status,
    output: `${res.stdout || ""}${res.stderr || ""}`.trim(),
  };
}

Given("add-newsletter-subscription-and-resend: the test database is ready", function () {
  assert.ok(fs.existsSync("mix.exs"), "mix.exs must exist");
});

When(
  "add-newsletter-subscription-and-resend: the newsletter migration check runs",
  { timeout: 115000 },
  function () {
    this.newsletterResult = runDriver("migration");
  }
);

Then(
  "add-newsletter-subscription-and-resend: the newsletter_subscribers table has all required columns, unique lowercased email index, and clean rollback",
  function () {
    assert.equal(
      this.newsletterResult.status,
      0,
      `migration check failed:\n${this.newsletterResult.output}`
    );
  }
);

Given("add-newsletter-subscription-and-resend: newsletter subscriptions are enabled", function () {
  this.newsletterResult = null;
});

When(
  "add-newsletter-subscription-and-resend: a visitor submits subscribe requests across new, pending, active, unsubscribed, invalid, and rate-limited cases",
  { timeout: 115000 },
  function () {
    this.newsletterResult = runDriver("subscribe");
  }
);

Then(
  "add-newsletter-subscription-and-resend: subscribe enforces CSRF, uniform valid responses, active suppression, invalid rejection, and hourly address and IP limits",
  function () {
    assert.equal(
      this.newsletterResult.status,
      0,
      `subscribe check failed:\n${this.newsletterResult.output}`
    );
  }
);

Given("add-newsletter-subscription-and-resend: a pending newsletter subscriber exists", function () {
  this.newsletterResult = null;
});

When(
  "add-newsletter-subscription-and-resend: a visitor exercises confirm and unsubscribe routes with GET, POST, expired, and unknown tokens",
  { timeout: 115000 },
  function () {
    this.newsletterResult = runDriver("confirm_unsubscribe");
  }
);

Then(
  "add-newsletter-subscription-and-resend: GET changes nothing, POST confirms only non-expired pending tokens within 7 days, POST unsubscribes and clears tokens, and invalid tokens return non-500",
  function () {
    assert.equal(
      this.newsletterResult.status,
      0,
      `confirm_unsubscribe check failed:\n${this.newsletterResult.output}`
    );
  }
);

Given("add-newsletter-subscription-and-resend: a published Drop exists", function () {
  this.newsletterResult = null;
});

When(
  "add-newsletter-subscription-and-resend: the Drop page, archive page, and production runtime configuration are checked with and without RESEND_API_KEY",
  { timeout: 115000 },
  function () {
    this.newsletterResult = runDriver("pages_and_config");
  }
);

Then(
  "add-newsletter-subscription-and-resend: enabled pages render the subscribe form, auth routes stay unchanged, privacy is absent, and missing RESEND_API_KEY disables forms and returns 404",
  function () {
    assert.equal(
      this.newsletterResult.status,
      0,
      `pages_and_config check failed:\n${this.newsletterResult.output}`
    );
  }
);

Given(
  "add-newsletter-subscription-and-resend: the repository housekeeping and specification files exist",
  function () {
    for (const f of [
      "priv/repo/sanitize_prod_data.exs",
      ".env.prod.sample",
      "spec/domain.md",
      "spec/http.md",
      "spec/coverage.md",
    ]) {
      assert.ok(fs.existsSync(f), `expected ${f} to exist`);
    }
  }
);

When(
  "add-newsletter-subscription-and-resend: the sanitization script, env sample, and spec files are checked",
  { timeout: 115000 },
  function () {
    this.newsletterResult = runDriver("housekeeping_and_specs");
  }
);

Then(
  "add-newsletter-subscription-and-resend: sanitization deletes newsletter_subscribers rows, env sample includes RESEND_API_KEY, and domain, http, and coverage specs are updated",
  function () {
    assert.equal(
      this.newsletterResult.status,
      0,
      `housekeeping_and_specs check failed:\n${this.newsletterResult.output}`
    );
  }
);
