const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync, spawnSync } = require("node:child_process");
const { Given, When, Then } = require("@cucumber/cucumber");

const RENDER_HOMEPAGE_EXS = `
host = System.fetch_env!("PLAUSIBLE_ENDPOINT_HOST")
out_path = System.fetch_env!("PLAUSIBLE_OUTPUT_PATH")
prev = Application.get_env(:elixir_drops, ElixirDropsWeb.Endpoint)
updated = Keyword.put(prev, :url, [host: host, port: 443, scheme: "https"])
Application.put_env(:elixir_drops, ElixirDropsWeb.Endpoint, updated)
ElixirDropsWeb.Endpoint.config_change([{ElixirDropsWeb.Endpoint, updated}], [])
owner = Ecto.Adapters.SQL.Sandbox.start_owner!(ElixirDrops.Repo, shared: true)

try do
  conn =
    Phoenix.ConnTest.build_conn()
    |> Plug.Conn.put_req_header("accept", "text/html")
    |> ElixirDropsWeb.Endpoint.call(ElixirDropsWeb.Endpoint.init([]))

  scripts =
    conn.resp_body
    |> Floki.parse_document!()
    |> Floki.find("head script")
    |> Enum.map(fn {_tag, attrs, _children} -> Map.new(attrs) end)

  File.write!(out_path, Jason.encode!(%{status: conn.status, scripts: scripts}))
after
  Ecto.Adapters.SQL.Sandbox.stop_owner(owner)
end
`;

Given(
  "track-outbound-link-clicks-in-plausible: the root layout file {string} exists",
  function (relativePath) {
    const fullPath = path.resolve(process.cwd(), relativePath);
    assert.strictEqual(
      fs.existsSync(fullPath),
      true,
      `Expected root layout file to exist at ${relativePath}`
    );
    this.layoutPath = fullPath;
    this.layoutRelativePath = relativePath;
  }
);

When(
  "track-outbound-link-clicks-in-plausible: I check the root layout with grep for {string}",
  function (pattern) {
    const result = spawnSync("grep", ["-q", pattern, this.layoutPath], {
      encoding: "utf8",
    });
    assert.strictEqual(
      result.error,
      undefined,
      `grep failed to run: ${result.error ? result.error.message : ""}`
    );
    this.grepPattern = pattern;
    this.grepExitCode = result.status;
  }
);

Then(
  "track-outbound-link-clicks-in-plausible: the grep command exits with status {int}",
  function (expectedStatus) {
    assert.strictEqual(
      this.grepExitCode,
      expectedStatus,
      `Expected grep -q '${this.grepPattern}' ${this.layoutRelativePath} to exit ${expectedStatus}, got ${this.grepExitCode}`
    );
  }
);

Then(
  "track-outbound-link-clicks-in-plausible: the root layout does not reference {string}",
  function (forbiddenUrl) {
    const content = fs.readFileSync(this.layoutPath, "utf8");
    assert.strictEqual(
      content.includes(forbiddenUrl),
      false,
      `Expected ${this.layoutRelativePath} not to contain ${forbiddenUrl}`
    );
  }
);

Given(
  "track-outbound-link-clicks-in-plausible: the endpoint host is configured as {string}",
  function (host) {
    this.endpointHost = host;
  }
);

When(
  "track-outbound-link-clicks-in-plausible: I render the homepage HTML",
  { timeout: 90000 },
  function () {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "plausible-home-"));
    const outPath = path.join(tmpDir, "result.json");
    const mixHome = process.env.MIX_HOME || path.join(os.homedir(), ".mix");
    const mixArchives =
      process.env.MIX_ARCHIVES || path.join(mixHome, "archives-otp27");

    try {
      execFileSync(
        "mise",
        [
          "exec",
          "--",
          "mix",
          "do",
          "ecto.create",
          "--quiet,",
          "ecto.migrate",
          "--quiet,",
          "run",
          "-e",
          RENDER_HOMEPAGE_EXS,
        ],
        {
          cwd: process.cwd(),
          env: {
            ...process.env,
            MIX_ENV: "test",
            MIX_ARCHIVES: mixArchives,
            PLAUSIBLE_ENDPOINT_HOST: this.endpointHost,
            PLAUSIBLE_OUTPUT_PATH: outPath,
          },
          encoding: "utf8",
        }
      );

      const payload = JSON.parse(fs.readFileSync(outPath, "utf8"));
      assert.strictEqual(
        payload.status,
        200,
        `Expected GET / to return HTTP 200, got ${payload.status}`
      );
      this.headScripts = payload.scripts;
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  }
);

Then(
  "track-outbound-link-clicks-in-plausible: the rendered HTML head includes a deferred script with src {string} and data-domain {string}",
  function (expectedSrc, expectedDomain) {
    const matching = this.headScripts.filter(
      (script) =>
        Object.prototype.hasOwnProperty.call(script, "defer") &&
        script.src === expectedSrc &&
        script["data-domain"] === expectedDomain
    );
    assert.strictEqual(
      matching.length,
      1,
      `Expected one deferred <script> in <head> with src="${expectedSrc}" and data-domain="${expectedDomain}", found ${JSON.stringify(this.headScripts)}`
    );
  }
);

Then(
  "track-outbound-link-clicks-in-plausible: the rendered HTML head does not include a script with src {string}",
  function (forbiddenSrc) {
    const matching = this.headScripts.filter(
      (script) => script.src === forbiddenSrc
    );
    assert.strictEqual(
      matching.length,
      0,
      `Expected no <script> in <head> with src="${forbiddenSrc}", found ${JSON.stringify(matching)}`
    );
  }
);
