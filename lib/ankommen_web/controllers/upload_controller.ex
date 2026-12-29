defmodule AnkommenWeb.UploadController do
  use AnkommenWeb, :controller

  alias Ankommen.Uploads

  @filename ~r/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/

  def show(conn, %{"file" => file}) do
    if Regex.match?(@filename, file) do
      path = Path.join(Uploads.dir(), file)

      if File.regular?(path) do
        conn
        |> put_resp_content_type(content_type(file))
        |> send_file(200, path)
      else
        not_found(conn)
      end
    else
      not_found(conn)
    end
  end

  def show(conn, _params), do: not_found(conn)

  defp not_found(conn) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(404, "Nicht gefunden")
  end

  defp content_type(file) do
    case Path.extname(file) do
      ext when ext in [".jpg", ".jpeg"] -> "image/jpeg"
      ".png" -> "image/png"
      ".webp" -> "image/webp"
    end
  end
end
