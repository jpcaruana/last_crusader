defmodule LastCrusader.Webmentions.SourceFetcher do
  @moduledoc """
  Fetches webmention sources.

  The host is resolved once, checked against internal addresses, and the connection goes to that
  very address, so a DNS answer that changes in between cannot redirect it. Only ports 80 and 443
  are allowed.
  """
  alias LastCrusader.Webmentions.PublicAddress

  @type response :: %{status: pos_integer(), headers: [{String.t(), String.t()}], body: binary()}

  @defaults [
    connect_timeout: 5_000,
    timeout: 10_000,
    total_timeout: 30_000,
    max_body_bytes: 1_000_000,
    allowed_ports: [80, 443]
  ]

  @max_redirects 3
  @redirect_statuses [301, 302, 303, 307, 308]

  @doc "Longest time `fetch_following/1` can take, in milliseconds."
  @spec total_timeout() :: pos_integer()
  def total_timeout, do: config()[:total_timeout]

  @doc """
  GETs the URL and follows up to 3 redirects, each hop checked like `fetch/2`, within `total_timeout/0`.

  Returns the body of the final successful response, with the URL it came from.
  """
  @spec fetch_following(String.t()) :: {:ok, binary(), String.t()} | {:error, term()}
  def fetch_following(url), do: follow(url, @max_redirects, now() + total_timeout())

  defp follow(url, redirects_left, deadline) do
    with {:ok, response} <- fetch(url, deadline) do
      handle_response(response, url, redirects_left, deadline)
    end
  end

  defp handle_response(%{status: status, headers: headers}, url, redirects_left, deadline)
       when status in @redirect_statuses and redirects_left > 0 do
    case List.keyfind(headers, "location", 0) do
      {_, location} ->
        follow(url |> URI.merge(location) |> to_string(), redirects_left - 1, deadline)

      nil ->
        {:error, :redirect_without_location}
    end
  end

  defp handle_response(%{status: status, body: body}, url, _redirects_left, _deadline)
       when status in 200..299,
       do: {:ok, body, url}

  defp handle_response(%{status: status}, _url, _redirects_left, _deadline),
    do: {:error, {:status, status}}

  @doc "GETs the URL, giving up at `deadline` at the latest; see the module documentation."
  @spec fetch(String.t(), integer() | :infinity) :: {:ok, response()} | {:error, term()}
  def fetch(url, deadline \\ :infinity) do
    config = config()
    uri = URI.parse(url)
    deadline = min(deadline, now() + config[:timeout])

    with {:ok, scheme} <- scheme(uri),
         :ok <- check_port(uri.port, config[:allowed_ports]),
         {:ok, address} <- PublicAddress.resolve_public(url),
         {:ok, connect_timeout} <- remaining(deadline, config[:connect_timeout]),
         {:ok, conn} <-
           Mint.HTTP1.connect(scheme, address, uri.port,
             hostname: uri.host,
             mode: :passive,
             transport_opts: [timeout: connect_timeout]
           ),
         {:ok, conn, ref} <- Mint.HTTP1.request(conn, "GET", request_target(uri), [], nil) do
      receive_response(conn, ref, %{deadline: deadline, max_body_bytes: config[:max_body_bytes]})
    else
      {:error, _conn, reason} -> {:error, reason}
      error -> error
    end
  end

  defp config,
    do: Keyword.merge(@defaults, Application.get_env(:last_crusader, :webmention_fetch, []))

  defp now, do: System.monotonic_time(:millisecond)

  defp remaining(deadline, at_most) do
    case min(deadline - now(), at_most) do
      time when time > 0 -> {:ok, time}
      _ -> {:error, :timeout}
    end
  end

  defp scheme(%URI{scheme: "http"}), do: {:ok, :http}
  defp scheme(%URI{scheme: "https"}), do: {:ok, :https}
  defp scheme(_uri), do: {:error, :unsupported_scheme}

  # Other ports could reach services that only trust the server itself, on its own public address.
  defp check_port(_port, :any), do: :ok

  defp check_port(port, allowed),
    do: if(port in allowed, do: :ok, else: {:error, :forbidden_port})

  defp request_target(%URI{path: path, query: query}) do
    path = if path in [nil, ""], do: "/", else: path
    if query, do: path <> "?" <> query, else: path
  end

  defp receive_response(conn, ref, limits) do
    result = receive_parts(conn, ref, limits, %{status: nil, headers: [], body: [], size: 0})
    Mint.HTTP1.close(conn)
    result
  end

  defp receive_parts(conn, ref, limits, response) do
    case Mint.HTTP1.recv(conn, 0, max(limits.deadline - now(), 0)) do
      {:ok, conn, parts} ->
        case Enum.reduce_while(parts, response, &handle_part(&1, &2, ref, limits)) do
          {:done, response} ->
            {:ok,
             %{
               status: response.status,
               headers: response.headers,
               body: IO.iodata_to_binary(response.body)
             }}

          {:error, reason} ->
            {:error, reason}

          response ->
            receive_parts(conn, ref, limits, response)
        end

      {:error, _conn, reason, _parts} ->
        {:error, reason}
    end
  end

  defp handle_part({:status, ref, status}, response, ref, _limits),
    do: {:cont, %{response | status: status}}

  defp handle_part({:headers, ref, headers}, response, ref, limits) do
    if announced_size(headers) > limits.max_body_bytes,
      do: {:halt, {:error, :body_too_large}},
      else: {:cont, %{response | headers: headers}}
  end

  defp handle_part({:data, ref, data}, response, ref, limits) do
    size = response.size + byte_size(data)

    if size > limits.max_body_bytes,
      do: {:halt, {:error, :body_too_large}},
      else: {:cont, %{response | body: [response.body, data], size: size}}
  end

  defp handle_part({:done, ref}, response, ref, _limits), do: {:halt, {:done, response}}
  defp handle_part(_part, response, _ref, _limits), do: {:cont, response}

  defp announced_size(headers) do
    with {_, value} <- List.keyfind(headers, "content-length", 0),
         {size, ""} <- Integer.parse(value) do
      size
    else
      _ -> 0
    end
  end
end
