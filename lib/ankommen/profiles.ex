defmodule Ankommen.Profiles do
  @moduledoc "Profiles: separate progress for each person using the app."

  import Ecto.Query

  alias Ankommen.Repo
  alias Ankommen.Profiles.Profile
  alias Ankommen.Study.{Card, CardState, Setting}

  def list_profiles do
    Repo.all(from p in Profile, order_by: [asc: p.id])
  end

  def get_profile(id) when is_integer(id), do: Repo.get(Profile, id)

  def get_profile(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> get_profile(int)
      _ -> nil
    end
  end

  def get_profile(_), do: nil

  def create_profile(attrs) do
    today = Date.utc_today()

    Repo.transaction(fn ->
      with {:ok, profile} <- Repo.insert(Profile.changeset(%Profile{}, attrs)),
           {:ok, _setting} <-
             Repo.insert(
               Setting.changeset(%Setting{profile_id: profile.id}, %{
                 new_per_day: 6,
                 start_date: today
               })
             ) do
        create_card_states(profile)
        Ankommen.Missions.seed_for_profile(profile.id)
        profile
      else
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  def update_profile(%Profile{} = profile, attrs) do
    profile
    |> Profile.changeset(attrs)
    |> Repo.update()
  end

  defp create_card_states(profile) do
    seed_card_ids()
    |> Enum.each(fn card_id ->
      %CardState{}
      |> CardState.changeset(%{card_id: card_id, profile_id: profile.id})
      |> Repo.insert!()
    end)
  end

  defp seed_card_ids do
    Repo.all(from c in Card, where: c.source == :seed, select: c.id)
  end
end
