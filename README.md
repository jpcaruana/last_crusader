# LastCrusader - Indieweb and the Last Crusade

An [Indieweb](https://indieweb.org/) server taylored mainly for _my_ needs, but I hope easily configurable for yours.

- Your content is yours
- You are better connected
- You are in control

Requires at least Elixir 1.15 with OTP 26.

Works fine with latest Elixir/OTP

## Todo

- [X] [IndieAuth](https://indieauth.com/) endpoint
- [X] [Micropub](https://www.w3.org/TR/micropub/) endpoint
  - [ ] [Webmentions](https://indieweb.org/Webmention):
      - [X] send webmentions on new posts
      - [X] receive webmentions
- [X] Comment API

## Running behind nginx

LastCrusader speaks plain HTTP on the configured port (`config :last_crusader, port: 4000`).
Put nginx in front of it to terminate TLS:

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name example.com;

    ssl_certificate     /etc/letsencrypt/live/example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:4000;
        proxy_http_version 1.1;

        proxy_set_header Host              $host;
        proxy_set_header X-Forwarded-For   $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host  $host;
        proxy_set_header X-Forwarded-Port  $server_port;
    }
}
```

- `X-Forwarded-Proto`, `X-Forwarded-Host` and `X-Forwarded-Port` let the app build its public URLs
  (it uses `Plug.RewriteOn`), so they show `https://example.com` rather than `http://127.0.0.1:4000`.
- `X-Forwarded-For` is how the app finds the client IP for the rate limit on `POST /webmention`
  (10 requests per minute per IP by default, see `webmention_rate_limit`). The app uses the
  **rightmost** entry of that header. `$remote_addr` replaces whatever the client sent with the
  address nginx sees, so a client cannot choose its own IP.
  `$proxy_add_x_forwarded_for` also works: it appends that address, and the rightmost entry is the same.
  - Without this header, every request seems to come from nginx: all senders share a single
    10-requests-per-minute budget.
  - Never pass the client's own `X-Forwarded-For` through unchanged: the rightmost entry would then be
    whatever the client wrote.

The app only reads `X-Forwarded-For` on requests coming from a trusted proxy: by default
nginx on the same machine (`127.0.0.1` or `::1`). For any other peer it uses the connection's
address, so a client reaching the app's port directly cannot choose its IP. The resulting client
address is the one the whole app sees (`conn.remote_ip`), in Sentry reports as well. If nginx runs on
another machine, list its address:

```elixir
config :last_crusader, trusted_proxies: [{10, 0, 0, 2}]
```

The app's port still should not be exposed: firewall it so that only nginx can connect.

**If something else sits in front of nginx** (a CDN, a load balancer), `$remote_addr` is that
proxy's address, not the client's. Let nginx recover the client address with the
[realip module](https://nginx.org/en/docs/http/ngx_http_realip_module.html), using the
front proxy's published address ranges:

```nginx
set_real_ip_from  203.0.113.0/24;   # the front proxy's ranges
real_ip_header    X-Forwarded-For;
real_ip_recursive on;
```

`$remote_addr` then holds the client address, and the configuration above stays the same.

To check the rate limit, send 11 requests in under a minute: the last one is answered `429`.

```sh
for i in $(seq 11); do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST https://example.com/webmention
done
```

## Notes to self

- run tests: `mix test`
- run locally: `iex -S mix`
- install git hooks locally: `mix git_hooks.install`
- make a release: `MIX_ENV=prod mix release` or with personal secrets `MIX_ENV=perso mix release`
- make a release that targets a debian: `./debian_release.sh` (uses docker)
