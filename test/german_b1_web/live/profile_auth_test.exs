defmodule GermanB1Web.ProfileAuthTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "live view without profile session redirects to /profil" do
    conn = build_conn()

    assert {:error, {:redirect, %{to: "/profil"}}} = live(conn, ~p"/")
    assert {:error, {:redirect, %{to: "/profil"}}} = live(conn, ~p"/karten")
  end

  test "live view with stale profile id redirects to /profil" do
    conn = build_conn() |> init_test_session(%{"profile_id" => 999_999})

    assert {:error, {:redirect, %{to: "/profil"}}} = live(conn, ~p"/")
  end

  test "sidebar shows current profile name and link to /profil", %{conn: conn, profile: profile} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ profile.name
    assert html =~ ~s(href="/profil")
    assert html =~ "wechseln"
  end
end
