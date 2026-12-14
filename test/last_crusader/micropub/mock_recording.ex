defmodule LastCrusader.Micropub.MockRecording do
  @moduledoc false

  import Tesla.Mock

  @doc """
  Mocks Tesla with `respond` and sends every request to the test process as
  `{:request, method, url, decoded_json_body}`.
  """
  def mock_recording(respond) do
    test_process = self()

    mock(fn env ->
      body = if env.body in [nil, ""], do: nil, else: Jason.decode!(env.body)
      send(test_process, {:request, env.method, env.url, body})
      respond.(env)
    end)
  end
end
