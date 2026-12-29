defmodule Ankommen.UploadsTest do
  use ExUnit.Case, async: false

  alias Ankommen.Uploads

  setup do
    File.mkdir_p!(Uploads.dir())
    on_exit(fn -> File.rm_rf(Uploads.dir()) end)
    :ok
  end

  defp temp_file(ext, content \\ <<1, 2, 3, 4>>) do
    path =
      Path.join(
        System.tmp_dir!(),
        "upload-test-#{System.unique_integer([:positive, :monotonic])}#{ext}"
      )

    File.write!(path, content)
    on_exit(fn -> File.rm(path) end)
    path
  end

  test "store/2 copies a valid image into the uploads directory with a random name" do
    source = temp_file(".png", <<137, 80, 78, 71>>)

    assert {:ok, filename} = Uploads.store(source, "hund.PNG")
    assert filename =~ ~r/^[A-Za-z0-9_-]+\.png$/

    stored = Path.join(Uploads.dir(), filename)
    assert File.exists?(stored)
    assert File.read!(stored) == <<137, 80, 78, 71>>
    assert Uploads.url(filename) == "/uploads/#{filename}"

    assert {:ok, other} = Uploads.store(source, "hund.png")
    refute other == filename
  end

  test "store/2 rejects unsupported types, oversized files and missing sources" do
    for name <- ["bild.gif", "bild.svg", "bild"] do
      source = temp_file(Path.extname(name))
      assert {:error, :invalid_type} = Uploads.store(source, name)
    end

    big = temp_file(".jpg", :binary.copy("a", 5_000_001))
    assert {:error, :too_large} = Uploads.store(big, "gross.jpg")

    assert {:error, :missing} =
             Uploads.store(Path.join(System.tmp_dir!(), "does-not-exist.png"), "x.png")
  end
end
