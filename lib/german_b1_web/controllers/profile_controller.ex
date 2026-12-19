defmodule GermanB1Web.ProfileController do
  use GermanB1Web, :controller

  alias GermanB1.Profiles

  def index(conn, _params) do
    render(conn, :index,
      profiles: Profiles.list_profiles(),
      name: "",
      error: nil,
      page_title: "Profil"
    )
  end

  def create(conn, %{"name" => name}) do
    case Profiles.create_profile(%{"name" => name}) do
      {:ok, profile} ->
        conn
        |> put_session("profile_id", profile.id)
        |> put_flash(:info, "Profil angelegt.")
        |> redirect(to: ~p"/")

      {:error, _changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> render(:index,
          profiles: Profiles.list_profiles(),
          name: name,
          error: "Bitte einen Namen mit 1 bis 40 Zeichen eingeben.",
          page_title: "Profil"
        )
    end
  end

  def select(conn, %{"profile_id" => id}) do
    case Profiles.get_profile(id) do
      nil ->
        conn
        |> put_flash(:error, "Profil nicht gefunden.")
        |> redirect(to: ~p"/profil")

      profile ->
        conn
        |> put_session("profile_id", profile.id)
        |> redirect(to: ~p"/")
    end
  end

  def rename(conn, %{"id" => id, "name" => name}) do
    with %{} = profile <- Profiles.get_profile(id),
         {:ok, _profile} <- Profiles.update_profile(profile, %{"name" => name}) do
      conn
      |> put_flash(:info, "Profil umbenannt.")
      |> redirect(to: ~p"/profil")
    else
      _ ->
        conn
        |> put_flash(:error, "Bitte einen Namen mit 1 bis 40 Zeichen eingeben.")
        |> redirect(to: ~p"/profil")
    end
  end
end
