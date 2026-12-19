defmodule GermanB1Web.ProfileAuth do
  @moduledoc "LiveView on_mount hook that requires a selected profile."

  import Phoenix.LiveView

  def on_mount(:require_profile, _params, session, socket) do
    case GermanB1.Profiles.get_profile(session["profile_id"]) do
      nil ->
        {:halt,
         socket
         |> put_flash(:error, "Bitte wähle ein Profil.")
         |> redirect(to: "/profil")}

      profile ->
        {:cont, Phoenix.Component.assign(socket, :current_profile, profile)}
    end
  end
end
