defmodule LastCrusader.Webmentions.SourceFetcher do
  @moduledoc """
  Fetches a webmention source with a single GET, without following redirects.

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

  @doc """
  Deadline, in `System.monotonic_time(:millisecond)`, for a whole check made of several fetches
  (redirects): pass it to each `fetch/2`.
  """
  @spec check_deadline() :: integer()
  def check_deadline, do: now() + config()[:total_timeout]

  @doc "Longest time a check bounded by `check_deadline/0` can take, in milliseconds."
  @spec total_timeout() :: pos_integer()
  def total_timeout, do: config()[:total_timeout]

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
      limits = %{deadline: deadline, max_body_bytes: config[:max_body_bytes]}
      receive_response(conn, ref, limits, %{status: nil, headers: [], body: [], size: 0})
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

  defp receive_response(conn, ref, limits, response) do
    timeout = max(limits.deadline - now(), 0)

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
