defmodule LastCrusader.Webmentions.PublicAddressTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Webmentions.PublicAddress

  for url <- [
        "http://localhost/",
        "http://LOCALHOST/",
        "http://localhost./",
        "http://foo.localhost/"
      ] do
    test "#{url} does not resolve to an allowed address" do
      assert {:error, :forbidden_address} = PublicAddress.resolve_public(unquote(url))
    end
  end

  for address <- [
        "::127.0.0.1",
        "100.64.0.1",
        "192.0.0.1",
        "198.18.0.1",
        "224.0.0.1",
        "255.255.255.255",
        "64:ff9b::7f00:1",
        "ff02::1",
        "2002:a9fe:a9fe::1",
        "2002:7f00:1::",
        "2001:0:4136:e378:8000:63bf:3fff:fdd2",
        "100::1",
        "::ffff:0:7f00:1",
        "64:ff9b:1::a9fe:a9fe",
        "fec0::1"
      ] do
    test "#{address} is not public" do
      {:ok, ip} = :inet.parse_strict_address(unquote(to_charlist(address)))
      refute PublicAddress.public_ip?(ip)
    end
  end

  for address <- [
        "93.184.216.34",
        "100.128.0.1",
        "2606:2800:220:1:248:1893:25c8:1946",
        "2002:5db8:d822::1",
        "64:ff9b:1::5db8:d822"
      ] do
    test "#{address} is public" do
      {:ok, ip} = :inet.parse_strict_address(unquote(to_charlist(address)))
      assert PublicAddress.public_ip?(ip)
    end
  end
end
