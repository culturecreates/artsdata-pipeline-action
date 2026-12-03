require 'minitest/autorun'
require_relative '../../src/page_fetcher_service/page_fetcher'
require_relative '../../src/notification_service/webhook_notification'
require_relative '../../src/lib/helper'

# Stub subclass: returns canned (data, content_type) pairs per call, and
# no-ops sleep so retry/backoff doesn't slow the suite down.
class StubPageFetcher < PageFetcherService::PageFetcher
  def initialize(responses:)
    super()
    @responses = responses
    @call_count = 0
  end

  def fetch_page_data(page_url:, selector:, accept: nil)
    response = @responses[[@call_count, @responses.length - 1].min]
    @call_count += 1
    response
  end

  def sleep(*); end
end

class PageFetcherContentTypeTest < Minitest::Test
  BRANTFORD_SITEMAP = <<~XML
    <?xml version="1.0" encoding="UTF-8"?><?xml-stylesheet type="text/css" href="//brantfordsymphony.ca/wp-content/plugins/wordpress-seo/css/main-sitemap.css"?>
    <urlset xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
    <url><loc>https://brantfordsymphony.ca/event/holiday-pops/</loc></url>
    </urlset>
  XML

  CASES = {
    'mismatch_exhausts_retries_and_returns_nil' => {
      responses: [['<html>blocked</html>', 'text/html']],
      expected_content_type: 'xml',
      expected_data: nil,
      expected_result_content_type: nil,
      notification_expected: true
    },
    'matching_type_returns_data_immediately' => {
      responses: [['<urlset><loc>http://example.com/a</loc></urlset>', 'text/xml']],
      expected_content_type: 'xml',
      expected_data: '<urlset><loc>http://example.com/a</loc></urlset>',
      expected_result_content_type: 'text/xml',
      notification_expected: false
    },
    'xml_sitemap_labelled_html_is_read_as_xml' => {
      # brantfordsymphony.ca serves its Yoast sitemap as text/html.
      responses: [[BRANTFORD_SITEMAP, 'text/html; charset=UTF-8']],
      expected_content_type: 'xml',
      expected_data: BRANTFORD_SITEMAP,
      expected_result_content_type: 'application/xml',
      notification_expected: false
    },
    'xhtml_block_page_labelled_html_is_still_rejected' => {
      responses: [[%(<?xml version="1.0"?>\n<!DOCTYPE html>\n<html xmlns="http://www.w3.org/1999/xhtml"><body>Access denied</body></html>), 'text/html']],
      expected_content_type: 'xml',
      expected_data: nil,
      expected_result_content_type: nil,
      notification_expected: true
    },
    'nil_expectation_skips_content_type_check' => {
      responses: [['<html>whatever</html>', 'text/html']],
      expected_content_type: nil,
      expected_data: '<html>whatever</html>',
      expected_result_content_type: 'text/html',
      notification_expected: false
    }
  }

  def setup
    NotificationService::WebhookNotification.close rescue nil
    NotificationService::WebhookNotification.setup(workflow_id: 'test', actor: 'test', webhook_url: '')

    @sent_notifications = []
    notifications = @sent_notifications
    NotificationService::WebhookNotification.instance.define_singleton_method(:send_notification) do |stage:, message:|
      notifications << { stage: stage, message: message }
    end
  end

  def teardown
    NotificationService::WebhookNotification.close
  end

  def test_fetcher_with_retry_content_type_validation
    CASES.each do |name, c|
      fetcher = StubPageFetcher.new(responses: c[:responses])
      data, content_type = nil, nil

      capture_io do
        data, content_type = fetcher.fetcher_with_retry(
          page_url: 'https://example.com/tribe_events-sitemap1.xml',
          selector: 'loc',
          expected_content_type: c[:expected_content_type]
        )
      end

      if c[:expected_data].nil?
        assert_nil data, "[#{name}] expected data to be nil"
      else
        assert_equal c[:expected_data], data, "[#{name}] unexpected data"
      end

      if c[:expected_result_content_type].nil?
        assert_nil content_type, "[#{name}] expected content_type to be nil"
      else
        assert_equal c[:expected_result_content_type], content_type, "[#{name}] unexpected content_type"
      end

      assert_equal c[:notification_expected], @sent_notifications.any?, "[#{name}] unexpected notification state"

      @sent_notifications.clear
    end
  end
end

class PageFetcherXmlDocumentTest < Minitest::Test
  XML_DOCUMENT = PageFetcherService::PageFetcher.method(:xml_document?)

  def test_sitemaps_and_feeds_are_xml
    assert XML_DOCUMENT.call(PageFetcherContentTypeTest::BRANTFORD_SITEMAP)
    assert XML_DOCUMENT.call(%(\uFEFF  <?xml version="1.0"?><!-- generated --><sitemapindex><sitemap/></sitemapindex>))
    assert XML_DOCUMENT.call(%(<?xml version="1.0"?>\n<rss version="2.0"><channel/></rss>))
  end

  def test_html_pages_are_not_xml
    refute XML_DOCUMENT.call('<!DOCTYPE html><html><body>blocked</body></html>')
    refute XML_DOCUMENT.call(%(<?xml version="1.0"?><!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "x.dtd"><html/>))
    refute XML_DOCUMENT.call(%(<?xml version="1.0"?><h:html xmlns:h="http://www.w3.org/1999/xhtml"/>))
  end

  def test_sitemap_without_xml_declaration_is_not_sniffed
    refute XML_DOCUMENT.call('<urlset><url><loc>https://example.com/a</loc></url></urlset>')
  end

  def test_non_string_and_empty
    refute XML_DOCUMENT.call(nil)
    refute XML_DOCUMENT.call('')
  end
end
