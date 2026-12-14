defmodule LastCrusader.Webmentions.SourceFetcher do
  @moduledoc """
  Fetches a webmention source with a single GET, without following redirects.

  The host is resolved once, checked against internal addresses, and the connection goes to that
  very address, so a DNS answer that changes in between cannot redirect it.
  """
  alias LastCrusader.Webmentions.PublicAddress

  @type response :: %{status: pos_integer(), headers: [{String.t(), String.t()}], body: binary()}

  @defaults [connect_timeout: 5_000, timeout: 10_000, max_body_bytes: 1_000_000]

  @doc "GETs the URL; see the module documentation."
  @spec fetch(String.t()) :: {:ok, response()} | {:error, term()}
  def fetch(url) do
    config = Keyword.merge(@defaults, Application.get_env(:last_crusader, :webmention_fetch, []))
    uri = URI.parse(url)

    with {:ok, scheme} <- scheme(uri),
         {:ok, address} <- PublicAddress.resolve_public(url),
         {:ok, conn} <-
           Mint.HTTP1.connect(scheme, address, uri.port,
             hostname: uri.host,
             mode: :passive,
             transport_opts: [timeout: config[:connect_timeout]]
           ),
         {:ok, conn, ref} <- Mint.HTTP1.request(conn, "GET", request_target(uri), [], nil) do
      deadline = System.monotonic_time(:millisecond) + config[:timeout]
      limits = %{deadline: deadline, max_body_bytes: config[:max_body_bytes]}
      receive_response(conn, ref, limits, %{status: nil, headers: [], body: [], size: 0})
    else
      {:error, _conn, reason} -> {:error, reason}
      error -> error
    end
  end

  defp scheme(%URI{scheme: "http"}), do: {:ok, :http}
  defp scheme(%URI{scheme: "https"}), do: {:ok, :https}
  defp scheme(_uri), do: {:error, :unsupported_scheme}

  defp request_target(%URI{path: path, query: query}) do
    path = if path in [nil, ""], do: "/", else: path
    if query, do: path <> "?" <> query, else: path
  end

  defp receive_response(conn, ref, limits, response) do
    timeout = max(limits.deadline - System.monotonic_time(:millisecond), 0)

    case Mint.HTTP1.recv(conn, 0, timeout) do
      {:ok, conn, parts} ->
        case Enum.reduce_while(parts, {:cont, response}, &handle_part(&1, &2, ref, limits)) do
          {:cont, response} ->
            receive_response(conn, ref, limits, response)

          {:done, response} ->
            Mint.HTTP1.close(conn)

            {:ok,
             %{
               status: response.status,
               headers: response.headers,
               body: IO.iodata_to_binary(response.body)
             }}

          {:error, reason} ->
            Mint.HTTP1.close(conn)
            {:error, reason}
        end

      {:error, conn, reason, _parts} ->
        Mint.HTTP1.close(conn)
        {:error, reason}
    end
  end

  defp handle_part({:status, ref, status}, {:cont, response}, ref, _limits),
    do: {:cont, {:cont, %{response | status: status}}}

  defp handle_part({:headers, ref, headers}, {:cont, response}, ref, limits) do
    if announced_size(headers) > limits.max_body_bytes,
      do: {:halt, {:error, :body_too_large}},
      else: {:cont, {:cont, %{response | headers: headers}}}
  end

  defp handle_part({:data, ref, data}, {:cont, response}, ref, limits) do
    size = response.size + byte_size(data)

    if size > limits.max_body_bytes,
      do: {:halt, {:error, :body_too_large}},
      else: {:cont, {:cont, %{response | body: [response.body, data], size: size}}}
  end

  defp handle_part({:done, ref}, {:cont, response}, ref, _limits), do: {:halt, {:done, response}}
  defp handle_part(_part, acc, _ref, _limits), do: {:cont, acc}

  defp announced_size(headers) do
    with {_, value} <- List.keyfind(headers, "content-length", 0),
         {size, ""} <- Integer.parse(value) do
      size
    else
      _ -> 0
    end
  end
end
