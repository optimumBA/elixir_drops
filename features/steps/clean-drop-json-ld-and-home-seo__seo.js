const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const os = require("node:os");
const path = require("node:path");
const { Given, When, Then, setDefaultTimeout } = require("@cucumber/cucumber");

setDefaultTimeout(60 * 1000);

const PROBE_SCRIPT = path.join(
  "features",
  "steps",
  "clean-drop-json-ld-and-home-seo__driver",
  "probe.exs"
);

function runProbe(mode, payload) {
  const mixHome = process.env.MIX_HOME || path.join(os.homedir(), ".mix");
  const mixArchives =
    process.env.MIX_ARCHIVES || path.join(mixHome, "archives-otp27");

  const args =
    mode === "json_ld"
      ? ["exec", "--", "mix", "run", "--no-start", PROBE_SCRIPT, mode]
      : ["exec", "--", "mix", "run", PROBE_SCRIPT, mode];

  const result = spawnSync("mise", args, {
    encoding: "utf8",
    env: {
      ...process.env,
      MIX_ENV: "test",
      MIX_ARCHIVES: mixArchives,
      PROBE_INPUT: JSON.stringify(payload || {})
    }
  });

  assert.equal(
    result.status,
    0,
    `probe (${mode}) exited ${result.status}\nstdout:\n${result.stdout}\nstderr:\n${result.stderr}`
  );

  const lines = result.stdout.split(/\r?\n/);
  const markerLine = lines.find((line) => line.startsWith("PROBE_JSON:"));
  assert.ok(
    markerLine,
    `probe (${mode}) did not emit PROBE_JSON marker\nstdout:\n${result.stdout}\nstderr:\n${result.stderr}`
  );

  return JSON.parse(markerLine.slice("PROBE_JSON:".length));
}

Given(
  "clean-drop-json-ld-and-home-seo: a Drop with a Markdown body containing a heading, inline code, link, image, and fenced code block",
  function () {
    this.dropInput = {
      title: "Chunking lists",
      body: [
        "## Heading",
        "",
        "Use `Enum.chunk_by/2` with [docs](https://hexdocs.pm/elixir).",
        "",
        "![img](https://example.com/a.png)",
        "",
        "```elixir",
        "Enum.chunk_by([1], & &1)",
        "```"
      ].join("\n")
    };
  }
);

Given(
  "clean-drop-json-ld-and-home-seo: a Drop with a long Markdown body containing script tags",
  function () {
    const repeated = "Practical Elixir tips with `Enum.map/2` and [guides](https://hexdocs.pm/elixir). ";
    this.dropInput = {
      title: "Safety",
      body:
        "## Intro\n\n</script><script>alert('xss')</script> javascript:void(0) " +
        repeated.repeat(4)
    };
  }
);

When("clean-drop-json-ld-and-home-seo: Drop JSON-LD is generated", function () {
  this.jsonLd = runProbe("json_ld", this.dropInput);
});

Then(
  "clean-drop-json-ld-and-home-seo: the JSON-LD description is plain text {string} without Markdown syntax or URLs",
  function (expected) {
    const desc = this.jsonLd.description;
    assert.equal(desc, expected);
    assert.ok(!desc.includes("##"), `unexpected heading marker in: ${desc}`);
    assert.ok(!desc.includes("`"), `unexpected backtick in: ${desc}`);
    assert.ok(!desc.includes("```"), `unexpected code fence in: ${desc}`);
    assert.ok(!desc.includes("https://"), `unexpected URL in: ${desc}`);
    assert.ok(!desc.includes("!["), `unexpected image markdown in: ${desc}`);
  }
);

Then(
  "clean-drop-json-ld-and-home-seo: the JSON-LD articleBody preserves the drop body",
  function () {
    assert.equal(this.jsonLd.articleBody, this.dropInput.body);
  }
);

Then(
  "clean-drop-json-ld-and-home-seo: the JSON-LD description is at most 160 characters long and contains no unescaped script or scheme tokens",
  function () {
    const desc = this.jsonLd.description;
    assert.ok(desc.length > 0, "expected non-empty description");
    assert.ok(
      desc.length <= 160,
      `expected description length <= 160, got ${desc.length}: ${desc}`
    );
    assert.ok(!desc.includes("##"), `unexpected heading marker in: ${desc}`);
    assert.ok(!desc.includes("`"), `unexpected backtick in: ${desc}`);
    assert.ok(!/<\/script>/i.test(desc), `unescaped closing script tag in: ${desc}`);
    assert.ok(!/<script/i.test(desc), `unescaped opening script tag in: ${desc}`);
    assert.ok(!/javascript:/i.test(desc), `unescaped javascript: scheme in: ${desc}`);
    assert.ok(!/vbscript:/i.test(desc), `unescaped vbscript: scheme in: ${desc}`);
    assert.ok(!/data:/i.test(desc), `unescaped data: scheme in: ${desc}`);
  }
);

Given(
  "clean-drop-json-ld-and-home-seo: SeoMetaTagsComponent attributes without title or description",
  function () {
    this.seoProbeInput = { canonical_url: "http://localhost:4100/" };
  }
);

When(
  "clean-drop-json-ld-and-home-seo: SeoMetaTagsComponent is rendered",
  function () {
    this.seoResults = runProbe("seo_defaults", this.seoProbeInput);
  }
);

Then(
  "clean-drop-json-ld-and-home-seo: og:title and twitter:title default to {string}",
  function (expectedTitle) {
    for (const variant of ["nil_attributes", "canonical_only"]) {
      const tags = this.seoResults[variant];
      assert.equal(tags["og:title"], expectedTitle, `${variant} og:title mismatch`);
      assert.equal(tags["twitter:title"], expectedTitle, `${variant} twitter:title mismatch`);
    }
  }
);

Then(
  "clean-drop-json-ld-and-home-seo: description, og:description, and twitter:description default to {string}",
  function (expectedDescription) {
    for (const variant of ["nil_attributes", "canonical_only"]) {
      const tags = this.seoResults[variant];
      assert.equal(tags["description"], expectedDescription, `${variant} description mismatch`);
      assert.equal(
        tags["og:description"],
        expectedDescription,
        `${variant} og:description mismatch`
      );
      assert.equal(
        tags["twitter:description"],
        expectedDescription,
        `${variant} twitter:description mismatch`
      );
    }
  }
);
