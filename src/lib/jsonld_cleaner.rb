require 'json'

# Removes empty-string values from the JSON-LD <script> blocks of an HTML page
# before it is parsed into RDF.
#
# Why: schema.org's context types properties such as sameAs, url and image as
# IRIs. In JSON-LD an empty string is a valid relative IRI, so `"sameAs": ""`
# resolves against the page URL and becomes `sameAs <page URL>` — a wrong value
# that also changes the content hash of skolemized blank nodes (one genid per
# page instead of one per entity). An empty string never carries information,
# so every empty (or whitespace-only) value is dropped, not just IRI ones.
# See culturecreates/artsdata-pipeline-action#150.
module JsonLdCleaner
  SCRIPT_PATTERN = %r{(<script\b[^>]*\btype\s*=\s*["']?application/ld\+json["']?[^>]*>)(.*?)(</script\s*>)}im

  # Returns the HTML with empty values removed from each JSON-LD block. Blocks
  # that do not parse as JSON, or that have no empty values, are left untouched,
  # and nothing outside the JSON-LD blocks is changed.
  def self.remove_empty_values(html)
    return html unless html.is_a?(String) && html.match?(/application\/ld\+json/i)

    html.gsub(SCRIPT_PATTERN) do
      open_tag, body, close_tag = Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3)
      "#{open_tag}#{clean_block(body)}#{close_tag}"
    end
  end

  def self.clean_block(body)
    json_text = body.strip.sub(/\A<!\[CDATA\[/, '').sub(/\]\]>\z/, '')
    data = JSON.parse(json_text)
    cleaned = clean(data)
    return body if cleaned == data

    # Escape "</" so the re-serialized JSON cannot close the <script> early.
    JSON.generate(cleaned.nil? ? {} : cleaned).gsub('</', '<\/')
  rescue JSON::ParserError
    body
  end

  # Recursively drops empty strings. A key or array element whose value becomes
  # empty is dropped as well, and so is a value object whose @value is empty.
  def self.clean(value)
    case value
    when String
      value.strip.empty? ? nil : value
    when Array
      items = value.map { |item| clean(item) }.compact
      items.empty? && !value.empty? ? nil : items
    when Hash
      return nil if value.key?('@value') && clean(value['@value']).nil?

      value.each_with_object({}) do |(key, item), result|
        cleaned = clean(item)
        result[key] = cleaned unless cleaned.nil?
      end
    else
      value
    end
  end
end
