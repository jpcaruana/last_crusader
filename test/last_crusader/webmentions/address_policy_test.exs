defmodule LastCrusader.Webmentions.AddressPolicyTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Webmentions.AddressPolicy

  test "allows only ports 80 and 443" do
    assert AddressPolicy.allowed_port?(80)
    assert AddressPolicy.allowed_port?(443)
    refute AddressPolicy.allowed_port?(4000)
    refute AddressPolicy.allowed_port?(6379)
  end

  test "allows only public addresses" do
    assert AddressPolicy.allowed_ip?({93, 184, 216, 34})
    refute AddressPolicy.allowed_ip?({127, 0, 0, 1})
    refute AddressPolicy.allowed_ip?({10, 0, 0, 1})
  end
end
