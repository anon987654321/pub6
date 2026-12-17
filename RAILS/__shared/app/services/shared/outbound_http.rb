# frozen_string_literal: true

require "ipaddr"
require "net/http"
require "openssl"
require "socket"
require "uri"
require "timeout"

module Shared
  # Where an app is allowed to point an HTTP request, and how it reads the
  # answer. One rule for every app that fetches a URL someone else chose —
  # brgen's federation and link previews, and the post link embeds brgen and
  # amber share: an SSRF rule defined twice is one that will disagree with
  # itself, and the half that is wrong is the half nobody remembers to update.
  module OutboundHttp
    TIMEOUT = 10
    MAX_TOTAL_TIMEOUT = 600

    # Remote servers are untrusted input. A malicious or broken one can answer a
    # gigabyte, so the body is read in chunks and the read stops at the cap
    # rather than holding the whole answer in memory first.
    MAX_BODY = 1_000_000
    MAX_MEDIA_BODY = 8_000_000

    class BodyTooLarge < StandardError; end
    class RejectedDestination < SocketError; end
    class DeadlineExceeded < Timeout::Error; end

    REQUEST_CLASSES = {
      get: Net::HTTP::Get,
      head: Net::HTTP::Head,
      post: Net::HTTP::Post,
      put: Net::HTTP::Put,
      patch: Net::HTTP::Patch,
      delete: Net::HTTP::Delete,
    }.freeze

    NETWORK_ERRORS = [
      Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ETIMEDOUT, Errno::ECONNRESET,
      Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, SocketError, URI::InvalidURIError,
      BodyTooLarge, DeadlineExceeded,
    ].freeze

    # HTTPS alone is not enough: a URL of https://127.0.0.1/ or a name that
    # resolves to RFC1918 is SSRF against our own box.
    UNSAFE_NETS = %w[
      0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8
      169.254.0.0/16 172.16.0.0/12 192.0.0.0/24 192.0.2.0/24
      192.31.196.0/24 192.52.193.0/24 192.88.99.0/24 192.168.0.0/16 192.175.48.0/24 198.18.0.0/15 198.51.100.0/24
      203.0.113.0/24 224.0.0.0/4 240.0.0.0/4
      ::/96 ::1/128 64:ff9b::/96 64:ff9b:1::/48 100::/64
      2001::/23 2001:db8::/32 2002::/16 2620:4f:8000::/48 2d00::/8 2e00::/7 3000::/5 3800::/6
      3c00::/7 3e00::/8 3f00::/8 fec0::/10 fc00::/7 fe80::/10 ff00::/8
    ].map { |cidr| IPAddr.new(cidr) }.freeze

    # IANA defines 2000::/3 as assignable global unicast, but reserves
    # unassigned subranges inside it. UNSAFE_NETS rejects those reservations
    # too; do not treat address space awaiting allocation as a public target.
    GLOBAL_IPV6 = IPAddr.new("2000::/3").freeze

    DNS_LABEL_MAX_BYTES = 63
    DNS_MAX_WIRE_BYTES = 255
    DNS_TIMEOUT_S = 5
    BLOCKED_HOST_SUFFIXES = %w[.localhost .local .internal .home.arpa .onion].freeze

    module_function

    # Bound DNS names before resolution: 63 octets per label and 255 octets
    # for the encoded name. IP literals are allowed through to the IP-range check.
    def valid_resolver_host?(host)
      candidate = host.to_s
      candidate = candidate[1...-1] if candidate.start_with?("[") && candidate.end_with?("]")
      candidate = candidate.delete_suffix(".")
      return false if candidate.empty?

      return true if ip_literal?(candidate)

      labels = candidate.split(".", -1)
      return false if labels.length < 2
      return false if labels.any? do |label|
        label.empty? || label.bytesize > DNS_LABEL_MAX_BYTES ||
          !label.match?(/\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/i)
      end

      labels.sum { |label| label.bytesize + 1 } + 1 <= DNS_MAX_WIRE_BYTES
    end

    def ip_literal?(candidate)
      IPAddr.new(candidate)
      true
    rescue IPAddr::InvalidAddressError
      false
    end

    # Use the operating-system resolver rather than the vulnerable Resolv parser.
    def resolve_addresses(host)
      return [] unless valid_resolver_host?(host)

      Timeout.timeout(DNS_TIMEOUT_S) do
        Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq
      end
    rescue DeadlineExceeded
      raise
    rescue SocketError, SystemCallError, Timeout::Error
      []
    end

    def public_https?(uri)
      return false unless uri.is_a?(URI::HTTPS)
      return false unless uri.port == 443
      return false unless uri.userinfo.nil? && uri.fragment.nil?

      !public_address(uri.hostname).nil?
    rescue URI::InvalidURIError, ArgumentError
      false
    end

    # One bad DNS answer poisons the entire set. Choosing only the public member
    # of a mixed set makes a rebinding-shaped answer look like a benign round
    # robin response; fail closed instead.
    def public_address(host)
      public_address!(host)
    rescue SocketError
      nil
    end

    def public_address!(host)
      name = host.to_s.downcase.delete_suffix(".")
      message = "unsafe or unresolvable remote host"
      unless valid_resolver_host?(name) && name != "localhost" &&
             BLOCKED_HOST_SUFFIXES.none? { |suffix| name.end_with?(suffix) }
        raise RejectedDestination, message
      end

      addresses = resolve_addresses(name)
      raise SocketError, message if addresses.empty?
      raise RejectedDestination, message if addresses.any? { |address| unsafe_ip?(address) }

      ip = IPAddr.new(addresses.first)
      ip = ip.native if ip.respond_to?(:ipv4_mapped?) && ip.ipv4_mapped?
      ip.to_s
    rescue IPAddr::InvalidAddressError, IPAddr::AddressFamilyError
      raise RejectedDestination, "unsafe or unresolvable remote host"
    end

    def unsafe_ip?(addr)
      # Callers pass both parsed addresses (host_resolver_rules) and raw
      # strings; IPAddr.new of an existing IPAddr instance raises
      # AddressFamilyError on current ipaddr, which would refuse every pin.
      ip = addr.is_a?(IPAddr) ? addr : IPAddr.new(addr.to_s)
      ip = ip.native if ip.respond_to?(:ipv4_mapped?) && ip.ipv4_mapped?
      return true if ip.ipv6? && !GLOBAL_IPV6.include?(ip)

      UNSAFE_NETS.any? { |net| net.include?(ip) }
    rescue IPAddr::InvalidAddressError, IPAddr::AddressFamilyError
      # Same class of input as the invalid literal: cannot prove it safe,
      # so treat it as unsafe.
      true
    end

    # Resolve once, check that address, then connect to *that* address.
    #
    # public_https? above resolves the host to validate it, and every caller then
    # handed the hostname to Net::HTTP, which resolved it again at connect time.
    # Between those two lookups an attacker controlling the DNS answer can return
    # a public address for the check and 127.0.0.1 for the connection — classic
    # rebinding, and the reason a validate-then-connect pair is not a guard. The
    # window is not theoretical: every caller fetches a URL a stranger supplied.
    #
    # ipaddr= pins the socket destination while Net::HTTP keeps the original host
    # for the Host header and SNI, so certificate verification still checks the
    # name rather than the address.
    # A socket read timeout limits silence between packets, not the lifetime of
    # a response that drips one byte just before every deadline. The total budget
    # bounds the whole request and defaults to the largest per-socket timeout,
    # preserving the callers' timeout intent without permitting slow-drip hangs.
    # Redirects are returned as responses; callers must refuse them or issue a new
    # request through this policy so Location is never trusted implicitly.
    def request(uri, method: :get, headers: {}, body: nil, max_body: MAX_BODY,
                open_timeout: TIMEOUT, read_timeout: TIMEOUT, write_timeout: TIMEOUT,
                total_timeout: nil)
      total, cap = check_policy!(uri, max_body:, total_timeout:,
                                 open_timeout:, read_timeout:, write_timeout:)
      klass = REQUEST_CLASSES[method.to_s.downcase.to_sym] ||
              raise(ArgumentError, "unsupported outbound HTTP method: #{method.inspect}")
      response = execute(uri, klass, headers:, body:, cap:, total:,
                         open_timeout:, read_timeout:, write_timeout:)
      raise IOError, "outbound HTTP returned no response" unless response

      response
    end

    # Every admission rule runs before any socket opens, in the order callers
    # observe: origin, byte cap, then total deadline.
    def check_policy!(uri, max_body:, total_timeout:, open_timeout:, read_timeout:, write_timeout:)
      raise URI::InvalidURIError, "HTTPS required" unless uri.is_a?(URI::HTTPS)
      raise URI::InvalidURIError, "non-standard HTTPS port" unless uri.port == 443
      raise URI::InvalidURIError, "URL credentials and fragments are refused" unless uri.userinfo.nil? && uri.fragment.nil?

      cap = Integer(max_body)
      raise ArgumentError, "response byte cap must be positive" unless cap.positive?
      total = Float(total_timeout || [open_timeout, read_timeout, write_timeout].map { |value| Float(value) }.max)
      unless total.finite? && total.positive? && total <= MAX_TOTAL_TIMEOUT
        raise ArgumentError, "total timeout must be finite and between 0 and #{MAX_TOTAL_TIMEOUT}s"
      end

      [total, cap]
    end

    # One bounded attempt: pin the address, open the connection, send, and cap
    # the response body. The connection always finishes, including deadline
    # expiry.
    def execute(uri, klass, headers:, body:, cap:, total:, open_timeout:, read_timeout:, write_timeout:)
      response = nil
      http = nil
      Timeout.timeout(total, DeadlineExceeded, "outbound request exceeded its #{total}s total deadline") do
        address = public_address!(uri.hostname)
        http = pinned_connection(uri, address, open_timeout:, read_timeout:, write_timeout:)
        request = klass.new(uri.request_uri)
        headers.each { |key, value| request[key] = value }
        request.body = body if body

        returned = http.request(request) do |incoming|
          response = incoming
          incoming.body = capped_body(incoming, cap)
        end
        response ||= returned
      end
      response
    ensure
      begin
        http.finish if http&.started?
      rescue IOError, SystemCallError
        nil
      end
    end

    def pinned_connection(uri, address, open_timeout: TIMEOUT, read_timeout: TIMEOUT, write_timeout: TIMEOUT)
      unless uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.userinfo.nil? && uri.fragment.nil?
        raise URI::InvalidURIError, "pinned connection requires a clean HTTPS origin on port 443"
      end
      ip = IPAddr.new(address.to_s)
      ip = ip.native if ip.respond_to?(:ipv4_mapped?) && ip.ipv4_mapped?
      raise RejectedDestination, "refusing a non-public pinned address" if unsafe_ip?(ip)

      # Passing nil disables Net::HTTP's implicit :ENV proxy lookup; a proxy
      # would otherwise route around the IP address this guard approved.
      http = Net::HTTP.new(uri.hostname, uri.port, nil)
      # Refuse rather than fall back: without pinning this is the same
      # validate-then-reresolve pair the method exists to remove.
      raise SocketError, "Net::HTTP cannot pin remote address" unless http.respond_to?(:ipaddr=)

      http.ipaddr = ip.to_s
      http.use_ssl = true
      http.open_timeout = open_timeout
      http.read_timeout = read_timeout
      http.write_timeout = write_timeout
      http
    end

    def capped_body(response, limit)
      declared = response["content-length"].to_s
      if declared.match?(/\A\d+\z/) && declared.to_i > limit
        raise BodyTooLarge, "response body exceeds #{limit} bytes"
      end

      body = +""
      response.read_body do |chunk|
        raise BodyTooLarge, "response body exceeds #{limit} bytes" if body.bytesize + chunk.bytesize > limit

        body << chunk
      end
      body
    end
  end
end
