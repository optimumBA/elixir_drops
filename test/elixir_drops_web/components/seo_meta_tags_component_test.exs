defmodule ElixirDropsWeb.SeoMetaTagsComponentTest do
  use ElixirDropsWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias ElixirDropsWeb.SeoMetaTagsComponent

  describe "seo_meta_tags/1" do
    @describetag error_path_exemption:
                   "Rendering uses defaults when attributes are absent; it does not return an error."

    test "renders meta tags with the values passed" do
      assigns = %{
        description: "Test description",
        title: "Elixir Drops"
      }

      assert render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: assigns) =~
               "<meta name=\"twitter:card\" content=\"summary_large_image\">\n"

      assert render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: assigns) =~
               "<meta name=\"twitter:site\" content=\"@optimumBA\">\n"

      assert render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: assigns) =~
               "<meta name=\"description\" content=\"Test description\">\n"

      assert render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: assigns) =~
               "<meta property=\"og:description\" content=\"Test description\">\n"

      assert render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: assigns) =~
               "<meta property=\"og:title\" content=\"Elixir Drops\">"
    end

    test "renders meta tags with default values if no attributes are given" do
      expected_description =
        "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."

      html = render_component(&SeoMetaTagsComponent.seo_meta_tags/1, attributes: nil)

      assert html =~ "<meta name=\"twitter:card\" content=\"summary_large_image\">"
      assert html =~ "<meta name=\"twitter:description\" content=\"#{expected_description}\">"
      assert html =~ "<meta name=\"twitter:title\" content=\"ElixirDrops\">"

      assert html =~
               "<meta name=\"twitter:image\" content=\"#{url(~p"/images/seo_default_image.png")}\">"

      assert html =~ "<meta name=\"twitter:site\" content=\"@optimumBA\">"
      assert html =~ "<meta name=\"twitter:url\" content=\"#{url(~p"/")}\">"
      assert html =~ "<meta name=\"description\" content=\"#{expected_description}\">"
      assert html =~ "<meta property=\"og:description\" content=\"#{expected_description}\">"

      assert html =~
               "<meta property=\"og:image\" content=\"#{url(~p"/images/seo_default_image.png")}\">"

      assert html =~ "<meta property=\"og:title\" content=\"ElixirDrops\">"
      assert html =~ "<meta property=\"og:type\" content=\"website\">"
      assert html =~ "<meta property=\"og:url\" content=\"#{url(~p"/")}\">"
    end

    test "renders canonical defaults when only canonical_url is provided" do
      expected_description =
        "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."

      html =
        render_component(&SeoMetaTagsComponent.seo_meta_tags/1,
          attributes: %{canonical_url: url(~p"/")}
        )

      assert html =~ "<meta property=\"og:title\" content=\"ElixirDrops\">"
      assert html =~ "<meta name=\"twitter:title\" content=\"ElixirDrops\">"
      assert html =~ "<meta name=\"description\" content=\"#{expected_description}\">"
      assert html =~ "<meta property=\"og:description\" content=\"#{expected_description}\">"
      assert html =~ "<meta name=\"twitter:description\" content=\"#{expected_description}\">"
      assert html =~ "<link rel=\"canonical\" href=\"#{url(~p"/")}\">"
    end
  end
end
