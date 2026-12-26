const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { Given, When, Then } = require("@cucumber/cucumber");

const DRIVER = path.join(
  "features",
  "steps",
  "add-weekly-digest-cron-worker__driver",
  "check.exs"
);

function runDriver(mode) {
  const mixHome = process.env.MIX_HOME || path.join(process.env.HOME || "", ".mix");
  const mixArchives = process.env.MIX_ARCHIVES || path.join(mixHome, "archives-otp27");
  const res = spawnSync("mise", ["exec", "--", "mix", "run", DRIVER, mode], {
    encoding: "utf8",
    env: {
      ...process.env,
      MIX_ENV: "test",
      MIX_ARCHIVES: mixArchives,
    },
    timeout: 110000,
  });
  return {
    status: res.status === null ? 1 : res.status,
    output: `${res.stdout || ""}${res.stderr || ""}`.trim(),
  };
}

Given("add-weekly-digest-cron-worker: the application configuration is available", function () {
  assert.ok(fs.existsSync("config/config.exs"), "config/config.exs must exist");
});

When(
  "add-weekly-digest-cron-worker: the Oban cron configuration is inspected",
  { timeout: 115000 },
  function () {
    this.digestResult = runDriver("cron");
  }
);

Then(
  "add-weekly-digest-cron-worker: Oban.Plugins.Cron schedules ElixirDrops.Workers.WeeklyDigestWorker at 0 9 * * 1 UTC",
  function () {
    assert.equal(
      this.digestResult.status,
      0,
      `cron check failed:\n${this.digestResult.output}`
    );
  }
);

Given("add-weekly-digest-cron-worker: the test database is ready", function () {
  assert.ok(fs.existsSync("mix.exs"), "mix.exs must exist");
  this.digestResult = null;
});

When(
  "add-weekly-digest-cron-worker: the weekly digest runs with active, pending, and unsubscribed subscribers and recent and older Drops",
  { timeout: 115000 },
  function () {
    this.digestResult = runDriver("delivery");
  }
);

Then(
  "add-weekly-digest-cron-worker: only active subscribers receive one isolated email each with recent Drops, fixed copy, their own unsubscribe link, and a List-Unsubscribe header",
  function () {
    assert.equal(
      this.digestResult.status,
      0,
      `delivery check failed:\n${this.digestResult.output}`
    );
  }
);

When(
  "add-weekly-digest-cron-worker: the weekly digest runs, a new active subscriber joins, and the worker runs again for the same ISO week",
  { timeout: 115000 },
  function () {
    this.digestResult = runDriver("idempotency");
  }
);

Then(
  "add-weekly-digest-cron-worker: already-mailed subscribers receive zero duplicates, the unmailed active subscriber receives one email, and the delivery state migration rolls back cleanly",
  function () {
    assert.equal(
      this.digestResult.status,
      0,
      `idempotency check failed:\n${this.digestResult.output}`
    );
  }
);

When(
  "add-weekly-digest-cron-worker: the weekly digest runs with zero recent Drops and with newsletter sending disabled",
  { timeout: 115000 },
  function () {
    this.digestResult = runDriver("empty_and_disabled");
  }
);

Then(
  "add-weekly-digest-cron-worker: zero emails are sent in both cases and the worker returns ok",
  function () {
    assert.equal(
      this.digestResult.status,
      0,
      `empty_and_disabled check failed:\n${this.digestResult.output}`
    );
  }
);

Given("add-weekly-digest-cron-worker: the delivery specification file exists", function () {
  assert.ok(fs.existsSync("spec/delivery.md"), "spec/delivery.md must exist");
});

When("add-weekly-digest-cron-worker: the delivery specification is inspected", function () {
  this.deliverySpecContent = fs.readFileSync("spec/delivery.md", "utf8");
});

Then(
  "add-weekly-digest-cron-worker: the delivery specification documents the weekly digest schedule, delivery rules, and per-week idempotency guarantee",
  function () {
    const text = this.deliverySpecContent || "";
    assert.ok(
      text.includes("WeeklyDigestWorker"),
      "spec/delivery.md must mention WeeklyDigestWorker"
    );
    assert.ok(
      text.includes("Oban.Plugins.Cron"),
      "spec/delivery.md must mention Oban.Plugins.Cron"
    );
    assert.ok(
      text.includes("0 9 * * 1"),
      "spec/delivery.md must document the 0 9 * * 1 cron schedule"
    );
    assert.ok(
      text.includes("List-Unsubscribe"),
      "spec/delivery.md must document the List-Unsubscribe header"
    );
    assert.ok(
      text.includes("/unsubscribe/:token"),
      "spec/delivery.md must document the /unsubscribe/:token link"
    );
    assert.ok(
      text.includes("RESEND_API_KEY"),
      "spec/delivery.md must document disabled mode when RESEND_API_KEY is absent"
    );
    assert.ok(
      /idempoten/i.test(text) && /week/i.test(text),
      "spec/delivery.md must document per-week idempotency"
    );
    assert.ok(
      text.includes("7 days"),
      "spec/delivery.md must document the past 7 days Drop window"
    );
  }
);
