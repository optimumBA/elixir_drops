const { Given, Then } = require('@cucumber/cucumber')
const formatter = require('./elixirdrops-reproducible-formatter-ci-baseline__driver/formatter.cjs')

const prefix = 'elixirdrops-reproducible-formatter-ci-baseline: '

Given(prefix + 'the formatter input is {string}', function (kind) {
  this.formatterInput = formatter.fixture(process.cwd(), kind)
})

Then(
  prefix +
    'the repository formatter rejects it before repair and accepts it after formatting',
  function () {
    formatter.checkFixture(process.cwd(), this.formatterInput)
  }
)

Then(
  prefix + 'the pinned formatter accepts the complete checkout',
  function () {
    formatter.checkCheckout(process.cwd())
  }
)
