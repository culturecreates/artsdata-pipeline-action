require 'minitest/autorun'
require 'json'
require_relative '../../src/lib/jsonld_cleaner'

# culturecreates/artsdata-pipeline-action#150: empty JSON-LD values such as
# "sameAs": "" must not be loaded (they resolve to the page URL).
class JsonLdCleanerTest < Minitest::Test
  # Snippet from https://www.windsorsymphony.com/event/messiah-assumption-church/
  WINDSOR_PAGE = <<~HTML
    <html><head>
    <script type="application/ld+json">
    {"@context":"http://schema.org","@type":"Event","name":"Messiah",
     "location":{"@type":"Place","name":"Our Lady of Assumption Church","description":"",
       "url":"https://www.windsorsymphony.com/venue/our-lady-of-assumption-church/",
       "address":{"@type":"PostalAddress","streetAddress":"2735 University Ave W","addressLocality":"Windsor"},
       "telephone":"519-973-1238","sameAs":""}}
    </script>
    </head><body><p property="name">untouched</p></body></html>
  HTML

  def json_blocks(html)
    html.scan(JsonLdCleaner::SCRIPT_PATTERN).map { |_, body, _| JSON.parse(body) }
  end

  def test_removes_empty_same_as_and_description
    place = json_blocks(JsonLdCleaner.remove_empty_values(WINDSOR_PAGE)).first['location']
    refute place.key?('sameAs')
    refute place.key?('description')
    assert_equal 'Our Lady of Assumption Church', place['name']
    assert_equal '519-973-1238', place['telephone']
    assert_equal 'Windsor', place['address']['addressLocality']
  end

  def test_leaves_html_outside_json_ld_untouched
    cleaned = JsonLdCleaner.remove_empty_values(WINDSOR_PAGE)
    assert_includes cleaned, '<p property="name">untouched</p>'
    assert cleaned.start_with?("<html><head>\n<script type=\"application/ld+json\">")
  end

  def test_unchanged_when_nothing_is_empty
    html = %(<script type="application/ld+json">\n  {"@type": "Event", "sameAs": "https://www.wikidata.org/wiki/Q1"}\n</script>)
    assert_equal html, JsonLdCleaner.remove_empty_values(html)
  end

  def test_whitespace_and_empty_array_items
    html = %(<script type='application/ld+json'>{"@type":"Place","sameAs":["", " ", "http://a.example/"],"url":"  ","image":[""]}</script>)
    place = json_blocks(JsonLdCleaner.remove_empty_values(html)).first
    assert_equal ['http://a.example/'], place['sameAs']
    refute place.key?('url')
    refute place.key?('image')
  end

  def test_empty_id_and_value_objects
    html = %(<script type="application/ld+json">[{"@id":"","@type":"Event","name":{"@value":"","@language":"en"}}]</script>)
    event = json_blocks(JsonLdCleaner.remove_empty_values(html)).first.first
    refute event.key?('@id')
    refute event.key?('name')
    assert_equal 'Event', event['@type']
  end

  def test_keeps_non_string_values
    html = %(<script type="application/ld+json">{"@type":"Offer","price":0,"isAccessibleForFree":false,"sameAs":""}</script>)
    offer = json_blocks(JsonLdCleaner.remove_empty_values(html)).first
    assert_equal 0, offer['price']
    assert_equal false, offer['isAccessibleForFree']
    refute offer.key?('sameAs')
  end

  def test_invalid_json_is_left_alone
    html = %(<script type="application/ld+json">{"sameAs": "", broken</script>)
    assert_equal html, JsonLdCleaner.remove_empty_values(html)
  end

  def test_multiple_blocks_and_non_json_ld_scripts
    html = %(<script>var x = {"sameAs": ""};</script>) +
           %(<script type="application/ld+json">{"@type":"Event","sameAs":""}</script>) +
           %(<script type="application/ld+json">{"@type":"Place","url":""}</script>)
    cleaned = JsonLdCleaner.remove_empty_values(html)
    assert_includes cleaned, %(<script>var x = {"sameAs": ""};</script>)
    assert_equal [{ '@type' => 'Event' }, { '@type' => 'Place' }], json_blocks(cleaned)
  end

  def test_script_close_in_string_stays_escaped
    html = %(<script type="application/ld+json">{"description":"a <\\/script> b","sameAs":""}</script>)
    cleaned = JsonLdCleaner.remove_empty_values(html)
    assert_equal 1, cleaned.scan(%r{</script>}i).size
    assert_equal 'a </script> b', json_blocks(cleaned).first['description']
  end

  def test_non_string_input
    assert_nil JsonLdCleaner.remove_empty_values(nil)
  end
end
