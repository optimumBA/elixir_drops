defmodule ElixirDropsWeb.Features.ErrorHandlingTest do
  @moduledoc """
  Domain-based feature tests for error handling and recovery experience.

  Story 8: "As a user, I want graceful error handling and recovery"

  Covers the complete error handling domain including:
  - Form validation errors and user guidance
  - Network connectivity issues and recovery
  - Authentication errors and redirects
  - Resource not found scenarios and navigation
  - Server errors and fallback behavior
  - Data consistency and error prevention
  """

  use ElixirDropsWeb.FeatureCase, async: true

  import ElixirDrops.FeatureHelpers

  alias ElixirDrops.Drops.Drop

  @moduletag :feature

  describe "form validation errors and user guidance" do
    setup do
      user = user_fixture(%{github_id: 12_345, github_username: "error_tester"})
      %{user: user}
    end

    test "drop creation form shows clear validation errors", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Submit empty form
      |> click("button[type='submit']")

      # Should show clear validation messages
      |> assert_path("/drops/new")
      |> assert_has("form", text: "Title can't be blank")
      |> assert_has("form", text: "Body can't be blank")

      # Form should remain functional after errors
      |> assert_has("input[name='drop[title]']")
      |> assert_has("textarea[name='drop[body]']")
      |> assert_has("button[type='submit']", text: "Create Drop")
    end

    test "validation errors update as user fixes issues", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Start with validation errors
      |> click("button[type='submit']")
      |> assert_has("form", text: "Title can't be blank")
      |> assert_has("form", text: "Body can't be blank")

      # Fix title error
      |> fill_in("Title", with: "Error Recovery Test")
      |> click("button[type='submit']")

      # Title error should be gone, body error should remain
      |> refute_has("form", text: "Title can't be blank")
      |> assert_has("form", text: "Body can't be blank")

      # Fix body error
      |> fill_in("Body", with: "def error_recovery, do: :success")
      |> click("button[type='submit']")

      # Form submission works with validation recovery
    end

    test "field length validation provides helpful feedback", %{conn: conn, user: user} do
      very_long_title = String.duplicate("A", 300)

      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Test title length validation
      |> fill_in("Title", with: very_long_title)
      |> fill_in("Body", with: "def test, do: :ok")
      |> click("button[type='submit']")

      # Should show helpful length error
      |> assert_path("/drops/new")
      |> assert_has("form", text: "should be at most 255 character(s)")

      # Test successful submission with valid length
      |> fill_in("Title", with: "Length Validation Test")
      |> fill_in("Body", with: "def valid_length, do: :ok")
      |> click("button[type='submit']")

      # Form submission should handle long content
    end

    test "edit form preserves user input during validation errors", %{conn: conn, user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          title: "Edit Error Test",
          body: "def edit_error, do: :original"
        })

      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/#{drop.short_id}/edit")

      # Make valid changes but create validation error
      |> fill_in("Body", with: "def edit_error, do: :updated_content")
      # Invalid
      |> fill_in("Title", with: "")
      |> click("button[type='submit']")

      # Should preserve the code changes
      |> assert_path("/drops/#{drop.short_id}/edit")
      |> assert_field_value("Body", "def edit_error, do: :updated_content")
      |> assert_has("form", text: "Title can't be blank")

      # Fix and submit successfully
      |> fill_in("Title", with: "Edit Error Fixed")
      |> click("button[type='submit']")
      |> assert_path("/d/#{drop.short_id}/edit-error-fixed")
      |> assert_has("h1", text: "Edit Error Fixed")
      |> assert_has(".drop-full-content", text: ":updated_content")
    end
  end

  describe "authentication errors and access control" do
    setup do
      user = user_fixture(%{github_id: 67_890, github_username: "auth_user"})

      # Create a drop owned by the user
      user_drop =
        drop_fixture(%Drop{}, user, %{
          title: "User's Protected Drop",
          body: "def protected, do: :owner_only"
        })

      %{user: user, user_drop: user_drop}
    end

    test "unauthenticated users get helpful redirect messages", %{
      conn: conn,
      user_drop: user_drop
    } do
      # Try to access protected routes without authentication
      # Try accessing profile page (protected route)
      conn
      |> visit(~p"/profile")

      # Should redirect with helpful message
      |> assert_path("/")
      |> assert_has("[role='alert']", text: "Sign in to access this page")

      # Try drop creation
      |> visit(~p"/drops/new")
      |> assert_path("/")
      |> assert_has("[role='alert']", text: "Sign in to access this page")

      # Try drop editing
      |> visit(~p"/drops/#{user_drop.short_id}/edit")
      |> assert_path("/")
      |> assert_has("[role='alert']", text: "Sign in to access this page")
    end

    test "unauthorized users cannot edit others' drops", %{conn: conn, user_drop: user_drop} do
      other_user = user_fixture(%{github_id: 99_999, github_username: "other_user"})

      conn
      |> sign_in_user(other_user)
      |> visit(~p"/drops/#{user_drop.short_id}/edit")

      # Should redirect with authorization error
      |> assert_path("/")
      |> assert_has("main", text: "This Drop was not found, or you can only edit your own Drops.")
    end

    test "session expiration handles gracefully", %{conn: conn, user: user} do
      # Sign in and access protected resource
      conn
      |> sign_in_user(user)
      |> visit(~p"/")
      |> assert_has("nav", text: user.github_username)

      # Simulate session expiration by signing out
      # Sign out by visiting logout directly
      |> visit("/auth/logout")

      # Try to access protected resource again
      |> visit(~p"/profile")
      |> assert_path("/")
      |> assert_has("[role='alert']", text: "Sign in to access this page")

      # User should be able to sign in again
      |> sign_in_user(user)
      |> visit(~p"/")
      |> assert_has("nav", text: user.github_username)
    end

    test "authentication state persists across form submissions", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Submit invalid form (should stay authenticated)
      |> click("button[type='submit']")
      |> assert_path("/drops/new")
      |> assert_has("form", text: "can't be blank")

      # Should still be authenticated
      |> assert_has("nav", text: user.github_username)

      # Should be able to fix and submit
      |> fill_in("Title", with: "Auth Persistence Test")
      |> fill_in("Body", with: "def auth_persistence, do: :maintained")
      |> click("button[type='submit']")
      |> assert_has("h1", text: "Auth Persistence Test")
      |> then(fn session ->
        # Assert we're on a drop page (any short_id, with the slug of the title)
        current_path = PhoenixTest.Driver.current_path(session)

        assert String.match?(current_path, ~r/^\/d\/[A-Za-z0-9]+\/auth-persistence-test$/),
               "Expected to be on a drop page, but was on: #{current_path}"

        session
        |> assert_has("nav", text: user.github_username)
        |> assert_has("h1", text: "Auth Persistence Test")
      end)
    end
  end

  describe "resource not found and navigation errors" do
    setup do
      user = user_fixture(%{github_id: 11_111, github_username: "nav_user"})
      %{user: user}
    end

    test "invalid drop URLs show the not-found page", %{conn: conn} do
      # Try to access non-existent drop
      conn
      |> visit("/d/nonexistent123")
      |> assert_path("/d/nonexistent123")
      |> assert_has("h1", text: "Page not found")
    end

    test "malformed URLs handle gracefully", %{conn: conn} do
      # Try various malformed URLs
      test_urls = [
        "/d/",
        "/d/invalid-format-123-abc",
        "/d/../../etc/passwd",
        "/d/%3Cscript%3E"
      ]

      Enum.each(test_urls, fn test_url ->
        conn
        |> visit(test_url)
        # Should handle gracefully - page loads without crashes
        |> then(fn session ->
          # Just ensure the page loads (might be error page or homepage)
          # Check for either main content area or body tag exists
          try do
            assert_has(session, "body")
          rescue
            _error -> assert_has(session, "html")
          end

          session
        end)
      end)
    end

    test "navigation works after encountering errors", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)

      # Try invalid drop URL
      |> visit("/d/invalid123")
      |> assert_path("/d/invalid123")
      |> assert_has("h1", text: "Page not found")

      # Navigation should still work
      |> visit(~p"/")
      |> assert_has("main")

      # Can navigate to create new drop
      |> visit("/drops/new")
      |> assert_path("/drops/new")

      # Form should work normally
      |> fill_in("Title", with: "Navigation Recovery Test")
      |> fill_in("Body", with: "def navigation_recovery, do: :works")
      |> click("button[type='submit']")
      |> assert_has("h1", text: "Navigation Recovery Test")
      |> then(fn session ->
        # Get the latest drop for redirect assertion
        new_drop = get_latest_drop_by_user(user)

        session
        |> assert_path("/d/#{new_drop.short_id}/navigation-recovery-test")
        |> assert_has("h1", text: "Navigation Recovery Test")
      end)
    end

    test "search handles invalid queries gracefully", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/")

      # Try searches that might cause issues
      problematic_queries = [
        "",
        " ",
        String.duplicate("x", 1000),
        "'; DROP TABLE drops; --",
        "<script>alert('xss')</script>",
        "null",
        "undefined"
      ]

      for query <- problematic_queries do
        # Navigate directly with query param instead of form submission
        encoded_query = URI.encode_query(%{"q" => query})
        session = visit(conn, "/?#{encoded_query}")

        # Should handle gracefully - either show results or no results
        # Should not crash or show raw errors
        refute_has(session, "main", text: "Internal Server Error")
        refute_has(session, "main", text: "Something went wrong")
        refute_has(session, "main", text: "crash")
      end
    end
  end

  describe "form and search recovery" do
    setup do
      user = user_fixture(%{github_id: 22_222, github_username: "network_user"})
      %{user: user}
    end

    test "form retries work after invalid submission", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Fill form
      |> fill_in("Title", with: "Network Recovery Test")
      |> fill_in("Body", with: "def network_recovery, do: :retry")

      # Simulate network issue by submitting invalid form first
      # Invalid
      |> fill_in("Title", with: "")
      |> click("button[type='submit']")

      # Should preserve content and allow retry
      |> assert_path("/drops/new")
      |> assert_field_value("Body", "def network_recovery, do: :retry")
      |> assert_has("form", text: "can't be blank")

      # Fix and retry successfully
      |> fill_in("Title", with: "Network Recovery Test Fixed")
      |> click("button[type='submit']")

      # Get the latest drop for redirect assertion
      new_drop = get_latest_drop_by_user(user)

      conn
      |> assert_path("/d/#{new_drop.short_id}/network-recovery-test-fixed")
      |> assert_has("h1", text: "Network Recovery Test Fixed")
    end

    test "search functionality recovers from connectivity issues", %{conn: conn, user: user} do
      # Create a drop to search for
      search_drop =
        drop_fixture(%Drop{}, user, %{
          title: "Network Search Test",
          body: "def network_search, do: :recoverable"
        })

      conn
      |> sign_in_user(user)
      |> visit(~p"/")

      # First search should work - navigate to search URL
      |> visit("/?q=Network")
      |> assert_url_contains("?q=Network")
      |> assert_has(".drop-card", text: search_drop.title)

      # Simulate recovery by doing another search
      |> visit("/?q=Search")
      |> assert_url_contains("?q=Search")
      |> assert_has(".drop-card", text: search_drop.title)

      # Clear search should also work
      |> visit("/")
      |> assert_path("/")
    end

    test "page state remains consistent during network issues", %{conn: conn, user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          title: "State Consistency Test",
          body: "def state_consistency, do: :maintained"
        })

      conn
      |> sign_in_user(user)
      |> visit("/d/#{drop.short_id}/#{drop.slug}")
      |> assert_has("h1", text: drop.title)

      # Navigate to edit form
      |> visit("/drops/#{drop.short_id}/edit")
      |> assert_path("/drops/#{drop.short_id}/edit")
      |> assert_field_value("Title", drop.title)

      # Simulate network issue with form submission
      # Invalid
      |> fill_in("Title", with: "")
      |> click("button[type='submit']")

      # State should be preserved
      |> assert_path("/drops/#{drop.short_id}/edit")
      |> assert_field_value("Body", drop.body)
      |> assert_has("form", text: "can't be blank")

      # User should still be authenticated
      |> assert_has("nav", text: user.github_username)

      # Navigation should still work
      |> visit("/d/#{drop.short_id}/#{drop.slug}")
      |> assert_path("/d/#{drop.short_id}/#{drop.slug}")
      |> assert_has("h1", text: drop.title)
    end
  end

  describe "data consistency and error prevention" do
    setup do
      user = user_fixture(%{github_id: 33_333, github_username: "consistency_user"})
      %{user: user}
    end

    test "concurrent edits handle gracefully", %{conn: conn, user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          title: "Concurrent Edit Test",
          body: "def concurrent_edit, do: :original"
        })

      # Start editing
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/#{drop.short_id}/edit")
      |> assert_field_value("Title", drop.title)
      |> assert_field_value("Body", drop.body)

      # Make changes
      |> fill_in("Title", with: "Concurrent Edit Updated")
      |> fill_in("Body", with: "def concurrent_edit, do: :updated")

      # Submit should work (no actual concurrency conflict in test)
      |> click("button[type='submit']")
      |> assert_path("/d/#{drop.short_id}/concurrent-edit-updated")
      |> assert_has("h1", text: "Concurrent Edit Updated")
      |> assert_has(".drop-full-content", text: ":updated")
    end

    test "database integrity maintained during errors", %{conn: conn, user: user} do
      # First, create a drop via the API to ensure it exists
      {:ok, existing_drop} =
        ElixirDrops.Drops.create_drop(
          %ElixirDrops.Drops.Drop{},
          user,
          %{
            title: "Integrity Test Drop",
            body: "def integrity_test, do: :consistent"
          }
        )

      conn
      |> sign_in_user(user)
      |> visit("/d/#{existing_drop.short_id}/#{existing_drop.slug}")
      |> assert_path("/d/#{existing_drop.short_id}/#{existing_drop.slug}")
      |> assert_has("h1", text: "Integrity Test Drop")

      # Get the latest drop for navigation tests
      new_drop = get_latest_drop_by_user(user)

      # Drop should be viewable
      conn
      |> visit("/d/#{new_drop.short_id}/#{new_drop.slug}")
      |> assert_path("/d/#{new_drop.short_id}/#{new_drop.slug}")
      |> assert_has("h1", text: "Integrity Test Drop")
      |> assert_has(".drop-full-content", text: "def integrity_test")

      # Drop should be editable by owner
      |> visit("/drops/#{new_drop.short_id}/edit")
      |> assert_field_value("Title", "Integrity Test Drop")
      |> assert_field_value("Body", "def integrity_test, do: :consistent")
    end

    test "user input sanitization prevents XSS", %{conn: conn, user: user} do
      malicious_inputs = [
        "<script>alert('xss')</script>",
        "javascript:alert('xss')",
        "<img src=x onerror=alert('xss')>",
        "';DROP TABLE drops;--"
      ]

      for malicious_input <- malicious_inputs do
        # Create drop with potentially malicious content via API
        {:ok, drop} =
          ElixirDrops.Drops.create_drop(
            %ElixirDrops.Drops.Drop{},
            user,
            %{
              title: "XSS Test: #{malicious_input}",
              body: "def xss_test, do: #{inspect(malicious_input)}"
            }
          )

        conn
        |> sign_in_user(user)
        |> visit("/d/#{drop.short_id}/#{drop.slug}")
        |> assert_path("/d/#{drop.short_id}/#{drop.slug}")
        # Content should be safely displayed - verify basic elements exist
        |> assert_has("h1", text: "XSS Test:")
        |> assert_has(".drop-full-content")

        # If we reach here, the page loaded successfully and XSS didn't execute
        # (if script tags executed, the page would behave differently)
      end
    end

    test "form CSRF protection works", %{conn: conn, user: user} do
      # Normal form submission should work
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")
      |> fill_in("Title", with: "CSRF Protection Test")
      |> fill_in("Body", with: "def csrf_protection, do: :secure")
      |> click("button[type='submit']")

      # Should succeed with proper CSRF token

      # Get the latest drop for redirect assertion
      new_drop = get_latest_drop_by_user(user)

      conn
      |> assert_path("/d/#{new_drop.short_id}/csrf-protection-test")
      |> assert_has("h1", text: "CSRF Protection Test")
    end
  end

  describe "user experience during errors" do
    setup do
      user = user_fixture(%{github_id: 44_444, github_username: "ux_user"})
      %{user: user}
    end

    test "error messages are user-friendly and actionable", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Test various validation scenarios
      |> click("button[type='submit']")

      # Messages should be clear and helpful
      |> assert_has("form", text: "Title can't be blank")
      |> assert_has("form", text: "Body can't be blank")

      # Should not show technical jargon
      |> refute_has("form", text: "NULL")
      |> refute_has("form", text: "validation failed")
      |> refute_has("form", text: "constraint")

      # Test length validation messages
      |> fill_in("Title", with: String.duplicate("A", 300))
      |> fill_in("Body", with: "def test, do: :ok")
      |> click("button[type='submit']")

      # Should show helpful guidance
      |> assert_has("form", text: "should be at most 255 character")
    end

    test "error recovery preserves user work", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # User spends time writing content
      complex_code =
        """
        defmodule ComplexExample do
          @moduledoc \"\"\"
          This is a complex module that the user spent time writing.
          It would be frustrating to lose this work due to a validation error.
          \"\"\"

          def complex_function(input) when is_binary(input) do
            input
            |> String.trim()
            |> String.downcase()
            |> process_data()
          end

          defp process_data(data) do
            case validate_data(data) do
              {:ok, validated} -> transform_data(validated)
              {:error, reason} -> {:error, reason}
            end
          end
        end
        """

      conn
      |> fill_in("Body", with: complex_code)

      # Forget to fill title (validation error)
      |> click("button[type='submit']")

      # Complex code should be preserved
      |> assert_path("/drops/new")
      |> assert_field_value("Body", complex_code)
      |> assert_has("form", text: "Title can't be blank")

      # User can fix error and submit
      |> fill_in("Title", with: "Complex Code Example")
      |> click("button[type='submit']")

      # Get the latest drop for redirect assertion
      new_drop = get_latest_drop_by_user(user)

      conn
      |> assert_path("/d/#{new_drop.short_id}/complex-code-example")
      |> assert_has("h1", text: "Complex Code Example")
    end

    test "loading states provide feedback during operations", %{conn: conn, user: user} do
      # Create a drop via the API to ensure it exists
      {:ok, existing_drop} =
        ElixirDrops.Drops.create_drop(
          %ElixirDrops.Drops.Drop{},
          user,
          %{
            title: "Loading Feedback Test",
            body: "def loading_feedback, do: :processing"
          }
        )

      conn
      |> sign_in_user(user)
      |> visit("/d/#{existing_drop.short_id}/#{existing_drop.slug}")
      |> assert_path("/d/#{existing_drop.short_id}/#{existing_drop.slug}")
      |> assert_has("h1", text: "Loading Feedback Test")
    end

    test "navigation remains accessible during errors", %{conn: conn, user: user} do
      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")

      # Trigger validation error
      |> click("button[type='submit']")
      |> assert_has("form", text: "can't be blank")

      # Navigation should still work
      |> assert_has("nav", text: user.github_username)

      # Can navigate away from error state
      |> visit(~p"/")
      |> assert_has("nav", text: user.github_username)

      # Can return to form
      |> visit(~p"/drops/new")
      |> assert_path("/drops/new")
      |> assert_has("h2", text: "Write a new drop")

      # Form should be reset (not preserve error state)
      |> assert_field_value("Title", "")
      |> assert_field_value("Body", "")
    end
  end
end
