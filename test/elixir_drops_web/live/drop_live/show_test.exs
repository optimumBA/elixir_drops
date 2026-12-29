defmodule ElixirDropsWeb.DropLive.ShowTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.NotificationsFixtures
  import ElixirDrops.SearchFixtures
  import ElixirDrops.SearchTrackingHelpers
  import Phoenix.LiveViewTest

  alias ElixirDrops.Comments
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Notifications
  alias ElixirDrops.Search

  defp create_drop_setup(%{conn: conn}) do
    user = user_fixture()
    drop = drop_fixture(%Drop{}, user)
    conn = sign_in_user(conn, user)

    %{conn: conn, drop: drop, user: user}
  end

  describe "/d/:short_id/:slug" do
    setup [:create_drop_setup]

    test "every search event leaves the page up, signed out and signed in", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      entry = search_history_fixture(%{user_id: user.id})

      events = [
        {"focus_search_input", %{}},
        {"load_suggestions", %{"query" => "zz"}},
        {"load_navbar_suggestions", %{"query" => "zz"}},
        {"blur_search_input", %{}},
        {"clear_search", %{}},
        {"close_search_overlay", %{}},
        {"delete_search_history", %{"id" => entry.id}}
      ]

      for visitor <- [build_conn(), conn] do
        {:ok, view, _html} = live(visitor, ~p"/d/#{drop.short_id}/#{drop.slug}")

        for {event, params} <- events do
          assert render_hook(view, event, params) =~ drop.title
        end
      end
    end

    test "the mobile suggestions show, hide, delete and clear in place", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      search_history_fixture(%{user_id: user.id, query: "zzdrop history"})
      popular_search_fixture(%{query: "zzdrop popular"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
      input = element(view, "#mobile-search-input input[name='query']")
      options = "#mobile-search-dropdown [role='option']"

      render_focus(input)
      assert has_element?(view, options, "zzdrop history")

      render_blur(input)
      refute has_element?(view, options)

      render_change(input, %{"query" => "zz"})
      assert has_element?(view, options, "zzdrop popular")

      view
      |> element("#mobile-search-dropdown button[aria-label$='zzdrop history']")
      |> render_click()

      refute has_element?(view, options, "zzdrop history")

      render_hook(view, "load_navbar_suggestions", %{"query" => "zz"})

      view
      |> element("#mobile-search-input button[aria-label='Clear search']")
      |> render_click()

      assert has_element?(view, "#mobile-search-input input[value='']")
      refute has_element?(view, options)
      refute_redirected(view)
    end

    test "a mobile submit opens the home search and records the home result count once", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      drop_fixture(%Drop{}, user, %{title: "zzdropfeed listed"})

      drop_fixture(%Drop{}, user, %{
        title: "zzdropfeed pending",
        screenshot: %{internal_url: nil, meta_url: nil, status: :pending}
      })

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
      form = element(view, "#search-overlay form")
      render_submit(form, %{"query" => "  zzdropfeed "})
      assert_redirect(view, ~p"/?q=zzdropfeed")
      await_search_tracking()

      # The plain list keeps repeated queries, so a second record would show
      user_id = user.id

      assert [%{query: "zzdropfeed", results_count: 1, user_id: ^user_id}] =
               Search.list_search_histories()
    end

    test "shows the AppSignal sponsor placements with distinct tracking", %{
      conn: conn,
      drop: drop
    } do
      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      banner_url =
        "/go/appsignal/drop-banner"

      sidebar_url =
        "/go/appsignal/drop-sidebar"

      assert has_element?(
               view,
               "#appsignal-drop-banner[href='#{banner_url}'][rel='sponsored noopener']",
               "Slow Ecto Query? See The Exact Line. Trace Ecto queries to the line of code. Errors, traces, logs, BEAM metrics in one tool. Start Free, No Card"
             )

      assert has_element?(
               view,
               "aside.hidden[class*='lg:block'] #appsignal-drop-sidebar[href='#{sidebar_url}'][rel='sponsored noopener']",
               "Phoenix Monitoring With BEAM Metrics No One Else Has Monitor Phoenix and LiveView end to end. Errors, performance, hosts and logs in one tool. Try AppSignal Free"
             )

      assert has_element?(view, "#appsignal-drop-banner", "AppSignal")

      assert has_element?(
               view,
               "#appsignal-drop-banner img[src='/images/appsignal.svg'][alt='AppSignal']"
             )

      assert has_element?(
               view,
               "#appsignal-drop-sidebar img[src='/images/appsignal.svg'][alt='AppSignal']"
             )
    end

    test "shows all sponsors once in the shared desktop sidebar with distinct links", %{
      conn: conn,
      drop: drop
    } do
      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert has_element?(
               view,
               "#drop-sponsor-sidebar.hidden[class*='lg:block'] #dnsimple-drop-sidebar[rel='sponsored noopener'][href*='a-late-answer-is-a-wrong-answer/'][href*='utm_campaign=dnsimple_sidebar_2026_12'][href$='utm_content=drop-sidebar']",
               "Sponsored DNSimple A Late Answer Is a Wrong Answer"
             )

      assert has_element?(
               view,
               "#drop-sponsor-sidebar #appsignal-drop-sidebar[href='/go/appsignal/drop-sidebar']"
             )

      assert has_element?(
               view,
               "#drop-sponsor-sidebar #vca-drop-sidebar[href='https://vibecodingforadults.com/?utm_source=elixirdrops&utm_medium=referral&utm_campaign=vca_course&utm_content=sidebar']",
               "Build, test, and ship apps with coding agents."
             )

      assert view
             |> element("#drop-sponsor-sidebar")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.find("a")
             |> length() == 3
    end

    test "keeps the sponsor colors even with the former native query parameter", %{
      conn: conn,
      drop: drop
    } do
      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}?variant=native")

      assert has_element?(
               view,
               "#appsignal-drop-banner[class*='bg-[#18221c]'][rel='sponsored noopener']",
               "Sponsored AppSignal Slow Ecto Query? See The Exact Line."
             )

      assert has_element?(
               view,
               "#appsignal-drop-sidebar[class*='bg-[#18221c]'][rel='sponsored noopener']",
               "Sponsored AppSignal Phoenix Monitoring With BEAM Metrics No One Else Has"
             )
    end

    test "a user who has logged in can add comments", %{conn: conn, drop: drop, user: user} do
      {:ok, view, html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      refute html =~ "Comments (0)"
      assert has_element?(view, "h2", "Comments")

      assert has_element?(view, "button#submit-button-new-comment-form[disabled]")

      view
      |> form("#new-comment-form",
        comment: %{body: "This is my test comment"}
      )
      |> render_submit()

      updated_html = render(view)
      assert updated_html =~ "Comments (1)"
      assert updated_html =~ "This is my test comment"
      assert updated_html =~ user.name
    end

    test "commenting sends a notification to the drop author", %{
      conn: conn
    } do
      drop_author = user_fixture()
      drop = drop_fixture(%Drop{}, drop_author)

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#new-comment-form",
        comment: %{body: "This is my test comment"}
      )
      |> render_submit()

      # Flush pending handle_info({:new_comment, ...}) so notifications are persisted to DB
      render(view)

      conn = sign_in_user(conn, drop_author)

      {:ok, view_2, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view_2
             |> element("#notifications-count")
             |> render() =~ "1"
    end

    test "receives live notification broadcasts while viewing a drop", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      # No notifications yet — the count badge only renders when > 0.
      refute has_element?(view, "#notifications-count")

      # Broadcasting through PubSub (not send/2 to the pid) is what proves the
      # LiveView actually subscribed. This is the resume-sensitive path: subscribe
      # must happen on connect, because on a resumed warm connect mount/3 and
      # handle_params/3 are skipped — connection-only work belongs in on_connect/1.
      actor = user_fixture()
      comment = comment_fixture(drop, actor)
      notification = notification_fixture(actor, user, comment)
      Notifications.broadcast(notification)

      assert has_element?(view, "#notifications-count", "1")
    end

    test "replying to a comment sends a notification to both the drop author and the comment author",
         %{
           conn: conn
         } do
      drop_author = user_fixture()
      parent_comment_author = user_fixture()
      drop = drop_fixture(%Drop{}, drop_author)

      {:ok, parent_comment} =
        Comments.create_comment(drop, parent_comment_author, nil, %{body: "Top level"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#reply-form-#{parent_comment.id}",
        comment: %{body: "A reply"}
      )
      |> render_submit()

      # Flush pending handle_info({:new_comment, ...}) so notifications are persisted to DB
      render(view)

      conn_2 = sign_in_user(conn, drop_author)

      {:ok, view_2, _html} = live(conn_2, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view_2
             |> element("#notifications-container")
             |> render() =~ "some_name commented on your post -"

      conn_3 = sign_in_user(conn, parent_comment_author)

      {:ok, view_3, _html} = live(conn_3, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view_3
             |> element("#notifications-container")
             |> render() =~ "some_name replied to your comment on -"
    end

    test "replying to a comment sends only one notification to a drop author if they are the comment's author",
         %{
           conn: conn
         } do
      drop_author = user_fixture()
      drop = drop_fixture(%Drop{}, drop_author)

      {:ok, parent_comment} =
        Comments.create_comment(drop, drop_author, nil, %{body: "Top level"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      # The reply form is a LiveComponent that sends {:new_comment, ...} to the
      # parent LiveView, which creates the comment and notifications in handle_info.
      # render_submit/1 only awaits the component's event, not the parent's async
      # handle_info, so subscribe and wait for the notification broadcast to be sure
      # it has been persisted before we read it back through a fresh mount.
      Notifications.subscribe(drop_author.id)

      view
      |> form("#reply-form-#{parent_comment.id}",
        comment: %{body: "A reply"}
      )
      |> render_submit()

      assert_receive {:new_notification, _notification}

      conn = sign_in_user(conn, drop_author)

      {:ok, view_2, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view_2
             |> element("#notifications-count")
             |> render() =~ "1"

      refute view_2
             |> element("#notifications-container")
             |> render() =~ "some_name commented on your post -"

      assert view_2
             |> element("#notifications-container")
             |> render() =~ "some_name replied to your comment on -"
    end

    test "user can mark notifications as read",
         %{
           conn: conn
         } do
      drop_author = user_fixture()
      drop = drop_fixture(%Drop{}, drop_author)

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#new-comment-form",
        comment: %{body: "This is my test comment"}
      )
      |> render_submit()

      # The form component only sends a message to its LiveView, which writes the
      # comment and notification when it handles it. This render waits for that.
      render(view)

      conn = sign_in_user(conn, drop_author)

      {:ok, view_2, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view_2
             |> element("#notifications-count")
             |> render() =~ "1"

      view_2
      |> element("#mark-notifications-as-read")
      |> render_click()

      refute view_2
             |> element("#notifications-count")
             |> has_element?()
    end

    test "a user who has not logged in cannot add comments", %{drop: drop} do
      conn = build_conn()
      {:ok, view, html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      refute view
             |> element("#new-comment-form")
             |> has_element?()

      assert html =~ ~s(action="/subscribe")
      assert html =~ "Email address"
      assert html =~ "Subscribe"
    end

    test "comments display for non-logged-in users" do
      user = user_fixture()
      drop = drop_fixture(%Drop{}, user)

      {:ok, _comment} =
        Comments.create_comment(
          drop,
          user,
          nil,
          %{body: "Public comment"}
        )

      conn = build_conn()
      {:ok, _view, html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert html =~ "Comments (1)"
      assert html =~ user.name
      assert html =~ "Sign in with GitHub"
    end

    test "sign in link in comment section uses encoded return_to value matching navbar link format",
         %{drop: drop} do
      conn = build_conn()
      {:ok, _view, html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      # The ~p sigil encodes path values, so /d/short_id becomes %2Fd%2Fshort_id.
      # All sign-in links should consistently encode the return_to value.
      # The comment section uses string concatenation which skips encoding, producing an
      # unencoded href="/auth/github?return_to=/d/..." instead.
      encoded_link = ~s(href="/auth/github?return_to=%2Fd%2F#{drop.short_id}%2F#{drop.slug}")
      unencoded_link = ~s(href="/auth/github?return_to=/d/#{drop.short_id}/#{drop.slug}")

      assert html =~ encoded_link
      refute html =~ unencoded_link
    end

    test "edited comments show 'edited' flag", %{conn: conn, drop: drop, user: user} do
      {:ok, comment} =
        Comments.create_comment(drop, user, nil, %{body: "Initial body"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#edit-comment-form-#{comment.id}",
        comment: %{body: "Updated body"}
      )
      |> render_submit()

      html = render(view)
      assert html =~ "Updated body"
      assert html =~ "Edited"
    end

    test "a forged update_comment event for another author's comment changes nothing", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      other = user_fixture()
      {:ok, comment} = Comments.create_comment(drop, other, nil, %{body: "Not yours"})
      {:ok, own} = Comments.create_comment(drop, user, nil, %{body: "Mine"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> with_target("#edit-comment-form-#{own.id}")
      |> render_hook("update_comment", %{
        "comment" => %{"body" => "Hijacked"},
        "comment_id" => comment.id
      })

      html = render(view)
      assert Process.alive?(view.pid)
      assert html =~ "That comment could not be edited."
      assert html =~ "Not yours"
      refute html =~ "Hijacked"
      stored = Comments.get_comment!(comment.id)
      assert stored.body == "Not yours"
      assert is_nil(stored.edited_at)
    end

    test "a forged update_comment event for a comment of another drop changes nothing", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      other_drop = drop_fixture(%Drop{}, user)
      {:ok, comment} = Comments.create_comment(other_drop, user, nil, %{body: "Elsewhere"})
      {:ok, own} = Comments.create_comment(drop, user, nil, %{body: "Mine"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> with_target("#edit-comment-form-#{own.id}")
      |> render_hook("update_comment", %{
        "comment" => %{"body" => "Hijacked"},
        "comment_id" => comment.id
      })

      assert Process.alive?(view.pid)
      assert render(view) =~ "That comment could not be edited."
      assert Comments.get_comment!(comment.id).body == "Elsewhere"
    end

    test "invalid edit keeps the not-saved flash", %{conn: conn, drop: drop, user: user} do
      {:ok, comment} = Comments.create_comment(drop, user, nil, %{body: "Some content"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> with_target("#edit-comment-form-#{comment.id}")
      |> render_hook("update_comment", %{
        "comment" => %{"body" => String.duplicate("a", 1001)},
        "comment_id" => comment.id
      })

      html = render(view)
      assert html =~ "Your changes were not saved. Try again."
      assert Comments.get_comment!(comment.id).body == "Some content"
    end

    test "empty comment edit causes submit button to be disabled", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      {:ok, comment} =
        Comments.create_comment(drop, user, nil, %{body: "Some content"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#edit-comment-form-#{comment.id}",
        comment: %{body: ""}
      )
      |> render_change()

      assert has_element?(view, "button#submit-button-edit-comment-form-#{comment.id}[disabled]")
    end

    test "character count changes as the user types more text", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      {:ok, comment} =
        Comments.create_comment(drop, user, nil, %{body: "Some content"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      form_id = "reply-form-#{comment.id}"

      view
      |> form("##{form_id}",
        comment: %{body: "Good"}
      )
      |> render_change()

      assert_push_event(view, "reply_char_count", %{
        count: 4,
        form_id: _form_id
      })
    end

    test "users can reply to a comment", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      {:ok, comment} =
        Comments.create_comment(drop, user, nil, %{body: "Top level"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      view
      |> form("#reply-form-#{comment.id}",
        comment: %{body: "A reply"}
      )
      |> render_submit()

      assert render(view) =~ "A reply"
    end

    test "users can delete a comment", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      {:ok, comment} =
        Comments.create_comment(drop, user, nil, %{body: "Delete me"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert render(view) =~ "Delete me"

      render_hook(view, :delete_comment, %{comment_id: comment.id})

      refute render(view) =~ "Delete me"
      assert Comments.count_drop_comments(drop.id) == 0
    end

    test "a guest cannot delete a comment", %{drop: drop, user: user} do
      {:ok, comment} = Comments.create_comment(drop, user, nil, %{body: "Guest target"})

      {:ok, view, _html} = live(build_conn(), ~p"/d/#{drop.short_id}/#{drop.slug}")
      render_hook(view, :delete_comment, %{comment_id: comment.id})

      assert Process.alive?(view.pid)
      assert Comments.get_comment!(comment.id)
      assert render(view) =~ "Guest target"
    end

    test "a user cannot delete another author's comment", %{conn: conn, drop: drop} do
      other = user_fixture()
      {:ok, comment} = Comments.create_comment(drop, other, nil, %{body: "Not yours"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
      render_hook(view, :delete_comment, %{comment_id: comment.id})

      assert Process.alive?(view.pid)
      assert Comments.get_comment!(comment.id)
      assert Comments.count_drop_comments(drop.id) == 1
      assert render(view) =~ "Not yours"
    end

    test "a user cannot delete a comment of another drop through this page", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      other_drop = drop_fixture(%Drop{}, user)
      {:ok, comment} = Comments.create_comment(other_drop, user, nil, %{body: "Elsewhere"})

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
      render_hook(view, :delete_comment, %{comment_id: comment.id})

      assert Process.alive?(view.pid)
      assert Comments.get_comment!(comment.id)
      assert Comments.count_drop_comments(other_drop.id) == 1
    end

    test "user can load more comments", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      for i <- 1..15 do
        {:ok, _comment} = Comments.create_comment(drop, user, nil, %{body: "Comment #{i}"})
      end

      {:ok, view, initial_html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      initial_comment_count =
        initial_html
        |> Floki.find("#comments > div")
        |> length()

      assert initial_comment_count == 10

      loaded_html =
        view
        |> element("#load-more-comments")
        |> render_click()

      loaded_comment_count =
        loaded_html
        |> Floki.find("#comments > div")
        |> length()

      assert loaded_comment_count == 15
    end

    test "cancel button clears textarea content", %{
      conn: conn,
      drop: drop
    } do
      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      unique = "Some unique draft text #{System.unique_integer()}"

      view
      |> form("#new-comment-form",
        comment: %{body: unique}
      )
      |> render_change()

      view
      |> element("#new-comment-form-cancel-btn")
      |> render_click()

      refute render(view) =~ unique
    end

    test "mounts the edit form if the user is the comment author", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      comment = comment_fixture(drop, user, nil)

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view
             |> element("#edit-comment-form-#{comment.id}")
             |> has_element?()
    end

    test "does not mount the edit form if the user is not the comment author", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      comment = comment_fixture(drop, user, nil)
      another_user = user_fixture()
      conn = sign_in_user(conn, another_user)

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      refute view
             |> element("#edit-comment-form-#{comment.id}")
             |> has_element?()
    end

    test "mounts the reply form for top-level comments only", %{
      conn: conn,
      drop: drop,
      user: user
    } do
      top_level_comment = comment_fixture(drop, user, nil)
      reply_comment = comment_fixture(drop, user, top_level_comment)

      {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert view
             |> element("#reply-form-#{top_level_comment.id}")
             |> has_element?()

      refute view
             |> element("#reply-form-#{reply_comment.id}")
             |> has_element?()
    end
  end
end
