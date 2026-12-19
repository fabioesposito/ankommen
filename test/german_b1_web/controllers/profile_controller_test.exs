defmodule GermanB1Web.ProfileControllerTest do
  use GermanB1Web.ConnCase, async: false

  alias GermanB1.Repo
  alias GermanB1.Profiles.Profile
  alias GermanB1.Study.Setting

  defp csrf_post(conn, path, params) do
    html = get(conn, ~p"/profil") |> html_response(200)

    [token | _] =
      LazyHTML.from_document(html)
      |> LazyHTML.query("input[name=_csrf_token]")
      |> LazyHTML.attribute("value")

    post(conn, path, Map.put(params, "_csrf_token", token))
  end

  test "GET /profil lists profiles and shows create form", %{conn: conn, profile: profile} do
    html = get(conn, ~p"/profil") |> html_response(200)

    assert html =~ "Wer lernt?"
    assert html =~ profile.name
    assert html =~ "Profil anlegen"
    assert html =~ ~s(action="/profil")
    assert html =~ ~s(action="/profil/select")
    assert html =~ ~s(action="/profil/#{profile.id}/rename")
  end

  test "POST /profil creates profile, sets session cookie and redirects", %{conn: conn} do
    conn = csrf_post(conn, ~p"/profil", %{"name" => "Fabio"})

    assert redirected_to(conn) == "/"
    profile = Repo.get_by!(Profile, name: "Fabio")
    assert get_session(conn, "profile_id") == profile.id

    setting = Repo.get_by!(Setting, profile_id: profile.id)
    assert setting.new_per_day == 10
    assert setting.start_date == Date.utc_today()
  end

  test "POST /profil rejects blank name with 422", %{conn: conn} do
    before_count = Repo.aggregate(Profile, :count, :id)

    conn = csrf_post(conn, ~p"/profil", %{"name" => "   "})

    assert html_response(conn, 422) =~ "Bitte einen Namen mit 1 bis 40 Zeichen eingeben."
    assert Repo.aggregate(Profile, :count, :id) == before_count
  end

  test "POST /profil/select sets session and redirects; unknown id redirects back", %{
    conn: conn,
    profile: profile
  } do
    conn = csrf_post(conn, ~p"/profil/select", %{"profile_id" => Integer.to_string(profile.id)})
    assert redirected_to(conn) == "/"
    assert get_session(conn, "profile_id") == profile.id

    conn = csrf_post(conn, ~p"/profil/select", %{"profile_id" => "999999"})
    assert redirected_to(conn) == "/profil"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Profil nicht gefunden."
  end

  test "POST /profil/:id/rename updates and rejects blank", %{conn: conn, profile: profile} do
    conn = csrf_post(conn, ~p"/profil/#{profile.id}/rename", %{"name" => "Anna"})
    assert redirected_to(conn) == "/profil"
    assert Repo.get!(Profile, profile.id).name == "Anna"

    conn = csrf_post(conn, ~p"/profil/#{profile.id}/rename", %{"name" => "  "})
    assert redirected_to(conn) == "/profil"

    assert Phoenix.Flash.get(conn.assigns.flash, :error) ==
             "Bitte einen Namen mit 1 bis 40 Zeichen eingeben."

    assert Repo.get!(Profile, profile.id).name == "Anna"
  end
end
