defmodule LastCrusader.Webmentions.PublicAddressTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Webmentions.PublicAddress

  for url <- [
        "http://LOCALHOST/",
        "http://localhost./",
        "http://foo.localhost/",
        "http://[::127.0.0.1]/",
        "http://100.64.0.1/",
        "http://192.0.0.1/",
        "http://198.18.0.1/",
        "http://224.0.0.1/",
        "http://255.255.255.255/",
        "http://[64:ff9b::7f00:1]/",
        "http://[ff02::1]/",
        "http://[2002:a9fe:a9fe::1]/",
        "http://[2002:7f00:1::]/",
        "http://[2001:0:4136:e378:8000:63bf:3fff:fdd2]/",
        "http://[100::1]/",
        "http://[::ffff:0:7f00:1]/",
        "http://[64:ff9b:1::a9fe:a9fe]/",
        "http://[fec0::1]/"
      ] do
    test "#{url} is not public" do
      refute PublicAddress.public_url?(unquote(url))
    end
  end

  for url <- [
        "https://example.com/post",
        "http://93.184.216.34/",
        "http://100.128.0.1/",
        "http://[2606:2800:220:1:248:1893:25c8:1946]/",
        "http://[2002:5db8:d822::1]/",
        "http://[64:ff9b:1::5db8:d822]/"
      ] do
    test "#{url} is public" do
      assert PublicAddress.public_url?(unquote(url))
    end
  end
end
