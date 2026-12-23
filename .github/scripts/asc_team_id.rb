# Finds the Team ID (App ID prefix) for a bundle id through the
# App Store Connect API, so nobody has to type it.
# Usage: ruby asc_team_id.rb <key_id> <issuer_id> <path_to_p8> <bundle_id>
require 'openssl'
require 'json'
require 'base64'
require 'net/http'
require 'uri'

def b64url(data)
  Base64.urlsafe_encode64(data, padding: false)
end

def jwt(key_id, issuer_id, p8_path)
  key = OpenSSL::PKey::EC.new(File.read(p8_path))
  now = Time.now.to_i
  header = { alg: 'ES256', kid: key_id, typ: 'JWT' }
  payload = { iss: issuer_id, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' }
  signing_input = "#{b64url(header.to_json)}.#{b64url(payload.to_json)}"
  der = key.sign(OpenSSL::Digest.new('SHA256'), signing_input)
  # JWT needs the raw r||s form, not DER.
  raw = OpenSSL::ASN1.decode(der).value.map { |i| i.value.to_s(2).rjust(32, "\x00".b) }.join
  "#{signing_input}.#{b64url(raw)}"
end

if $PROGRAM_NAME == __FILE__
  abort 'usage: asc_team_id.rb <key_id> <issuer_id> <p8_path> <bundle_id>' if ARGV.length != 4
  key_id, issuer_id, p8_path, bundle_id = ARGV

  uri = URI('https://api.appstoreconnect.apple.com/v1/bundleIds')
  uri.query = URI.encode_www_form('filter[identifier]' => bundle_id, 'fields[bundleIds]' => 'identifier,seedId,platform')
  req = Net::HTTP::Get.new(uri)
  req['Authorization'] = "Bearer #{jwt(key_id, issuer_id, p8_path)}"
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  unless res.is_a?(Net::HTTPSuccess)
    warn "App Store Connect API answered #{res.code}: #{res.body}"
    warn 'Check APP_STORE_CONNECT_KEY_ID, APP_STORE_CONNECT_ISSUER_ID and APP_STORE_CONNECT_PRIVATE_KEY.'
    exit 1
  end
  match = JSON.parse(res.body).fetch('data', []).find { |d| d.dig('attributes', 'identifier') == bundle_id }
  if match.nil?
    warn "No App ID '#{bundle_id}' found in this team. Register it at developer.apple.com > Identifiers."
    exit 1
  end
  puts match.dig('attributes', 'seedId')
end
