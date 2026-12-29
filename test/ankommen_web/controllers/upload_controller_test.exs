defmodule AnkommenWeb.UploadControllerTest do
  use AnkommenWeb.ConnCase, async: false

  alias Ankommen.Uploads

  setup do
    File.mkdir_p!(Uploads.dir())
    on_exit(fn -> File.rm_rf(Uploads.dir()) end)
    :ok
  end

  test "serves a stored file with its content type", %{conn: conn} do
    source =
      Path.join(
        System.tmp_dir!(),
        "upload-controller-#{System.unique_integer([:positive, :monotonic])}.png"
      )

    File.write!(source, <<137, 80, 78, 71, 1, 2, 3>>)
    on_exit(fn -> File.rm(source) end)

    {:ok, filename} = Uploads.store(source, "bild.png")

    response = get(conn, "/uploads/#{filename}")
    assert response.status == 200
    assert response.resp_body == <<137, 80, 78, 71, 1, 2, 3>>
    assert response |> get_resp_header("content-type") |> hd() =~ "image/png"
  end

  test "returns 404 for unknown files, bad extensions and traversal attempts", %{conn: conn} do
    for path <- [
          "/uploads/nope.png",
          "/uploads/bild.gif",
          "/uploads/secret",
          "/uploads/..%2Fsecret.png",
          "/uploads/%2E%2E%2Fsecret.png"
        ] do
      response = get(conn, path)
      assert response.status == 404, "#{path} returned #{response.status}"
    end

    assert get(conn, "/uploads/nope.png").resp_body =~ "Nicht gefunden"
  end
end
