require 'minitest/autorun'
require 'linkeddata'
require_relative '../../src/lib/jsonld_cleaner'

# culturecreates/artsdata-pipeline-action#150: through the same RDFa reader
# the fetchers use, "sameAs": "" must produce no sameAs triple at all.
class EmptyJsonLdValuesTest < Minitest::Test
  PAGE_URL = 'https://www.windsorsymphony.com/event/messiah-assumption-church/'
  SAME_AS = RDF::URI('http://schema.org/sameAs')
  PAGE = <<~HTML
    <html><head><script type="application/ld+json">
    {"@context":"http://schema.org","@type":"Event","name":"Messiah",
     "location":{"@type":"Place","name":"Our Lady of Assumption Church","sameAs":""}}
    </script></head><body></body></html>
  HTML

  def read(html)
    graph = RDF::Graph.new
    RDF::Reader.for(:rdfa).new(html, base_uri: PAGE_URL, logger: false) { |reader| graph << reader }
    graph
  end

  def test_uncleaned_page_reproduces_the_bug
    objects = read(PAGE).query([nil, SAME_AS, nil]).map(&:object)
    assert_equal [RDF::URI(PAGE_URL)], objects
  end

  def test_cleaned_page_has_no_same_as
    graph = read(JsonLdCleaner.remove_empty_values(PAGE))
    assert_empty graph.query([nil, SAME_AS, nil]).to_a
    refute_empty graph.query([nil, RDF::URI('http://schema.org/name'), nil]).to_a
  end
end
