# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/io/ssrf_guard"

# The outbound boundary for MASTER contracts and OPENBSD checks. No network:
# resolution is stubbed so every case is deterministic.
class TestSsrfGuard < Minitest::Test
  Guard = Master::Io::SsrfGuard

  def ip(text) = IPAddr.new(text)

  def pin(url, addresses)
    Guard.stub(:resolve_addresses, ->(_) { addresses }) { Guard.pinned_address(URI(url)) }
  end

  def test_non_public_addresses_are_blocked
    %w[127.0.0.1 10.1.2.3 172.16.0.1 192.168.1.1 169.254.169.254 100.64.0.1 0.0.0.0
       224.0.0.1 198.18.0.1 ::1 fe80::1 fd00::1 ::ffff:127.0.0.1 ::ffff:10.0.0.1 2001:db8::1].each do |address|
      assert Guard.blocked_ip?(ip(address)), address
    end
  end

  def test_public_addresses_pass
    %w[93.184.216.34 1.1.1.1 2606:4700:4700::1111].each do |address|
      refute Guard.blocked_ip?(ip(address)), address
    end
  end

  def test_only_clean_urls_on_standard_ports_qualify
    assert Guard.valid_http_uri?(URI("https://example.com/path?q=1"))
    assert Guard.valid_http_uri?(URI("http://example.com/"))
    ["https://example.com:8443/", "http://example.com:22/", "https://user:pw@example.com/",
     "https://example.com/#frag", "ftp://example.com/", "file:///etc/passwd"].each do |url|
      refute Guard.valid_http_uri?(URI(url)), url
    end
  end

  def test_resolver_hosts_are_bounded_before_lookup
    assert Guard.valid_resolver_host?("example.com")
    assert Guard.valid_resolver_host?("[::1]")
    refute Guard.valid_resolver_host?("localhost")
    refute Guard.valid_resolver_host?("#{'a' * 64}.com")
    refute Guard.valid_resolver_host?("bad_label.com")
    refute Guard.valid_resolver_host?("")
  end

  def test_pinned_address_requires_every_answer_to_be_public
    assert_equal "93.184.216.34", pin("https://example.com/", ["93.184.216.34", "2606:4700:4700::1111"])
    assert_nil pin("https://rebind.example/", ["93.184.216.34", "127.0.0.1"])
    assert_nil pin("https://example.com/", [])
    assert_equal "93.184.216.34", pin("https://example.com/", ["::ffff:93.184.216.34"])
  end

  def test_internal_names_are_refused_without_resolution
    resolve = ->(_) { flunk "internal name reached the resolver" }
    Guard.stub(:resolve_addresses, resolve) do
      %w[https://metadata.google.internal/ https://printer.local/ https://router.home.arpa/
         https://x.onion/ https://localhost/ https://169.254.169.254/].each do |url|
        assert_nil Guard.pinned_address(URI(url)), url
      end
    end
  end

  def test_connection_is_pinned_and_ignores_ambient_proxies
    http = Guard.http_for(URI("https://example.com/"), "93.184.216.34", timeout: 3)
    assert_equal "93.184.216.34", http.ipaddr
    refute http.proxy?
    assert http.use_ssl?
    assert_equal 0, http.max_retries
    assert_equal 3, http.read_timeout
    assert_raises(SocketError) { Guard.http_for(URI("https://example.com/"), "10.0.0.1") }
    assert_raises(URI::InvalidURIError) { Guard.http_for(URI("https://example.com:8443/"), "93.184.216.34") }
  end

  def test_request_refuses_before_connecting
    get = Net::HTTP::Get.new("/")
    assert_raises(URI::InvalidURIError) { Guard.request(URI("https://example.com:8443/"), get) }
    Guard.stub(:resolve_addresses, ->(_) { ["10.0.0.1"] }) do
      error = assert_raises(SocketError) { Guard.request(URI("https://example.com/"), get) }
      assert_includes error.message, "refused non-public"
    end
    assert_raises(ArgumentError) { Guard.request(URI("https://example.com/"), get, max_bytes: 0) }
  end
end
