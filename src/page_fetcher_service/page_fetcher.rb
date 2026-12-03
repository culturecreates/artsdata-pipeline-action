module PageFetcherService
  class PageFetcher
    def initialize()
    end

    def fetcher_with_retry(page_url:, selector: 'body', accept: nil, expected_content_type: nil)
      retry_count = 0
      max_retries = 3
      data = nil
      content_type = nil
      begin
        fetched_data, fetched_content_type = fetch_page_data(page_url: page_url, selector: selector, accept: accept)
        if expected_content_type == 'xml' && !fetched_content_type&.include?('xml') && self.class.xml_document?(fetched_data)
          # Some servers label a real sitemap as text/html (e.g. a WordPress
          # cache plugin). The body is what matters, so read it as XML.
          puts "Content-Type '#{fetched_content_type}' for #{page_url} but the body is an XML document; treating it as XML"
          fetched_content_type = 'application/xml'
        end
        if expected_content_type && !fetched_content_type&.include?(expected_content_type)
          raise "Unexpected Content-Type '#{fetched_content_type}' for #{page_url} " \
                "(expected to include '#{expected_content_type}') — likely a bot-block, " \
                "WAF challenge, or cache response rather than the real resource"
        end
        data, content_type = fetched_data, fetched_content_type
      rescue StandardError => e
        retry_count += 1
        if retry_count < max_retries
          sleep(2 ** retry_count)
          retry
        else
          notification_message =
            "Max retries reached. Unable to fetch the content for page #{page_url}, " \
            "Error: #{e.message}, " \
            "consider passing a custom user agent instead of #{Helper.get_user_agent()}"          
          NotificationService::WebhookNotification.instance.send_notification(
            stage: 'fetching_page_data',
            message: notification_message
          )
          puts notification_message
        end
      end
      [data, content_type]
    end

    # True when the body is an XML document whose root element is not <html>:
    # a sitemap, feed or other XML, as opposed to an HTML or XHTML page such as
    # a bot-block or WAF challenge.
    def self.xml_document?(data)
      return false unless data.is_a?(String)

      head = data[0, 4096].sub(/\A\uFEFF/, '').lstrip
      return false unless head.start_with?('<?xml')

      # Skip the prolog: processing instructions, comments and a doctype.
      prolog = %r{\A(?:<\?.*?\?>|<!--.*?-->|<!DOCTYPE[^>]*>|\s+)*}m
      root = head.sub(prolog, '')[/\A<([A-Za-z_][\w.:-]*)/, 1]
      !root.nil? && root.split(':').last.downcase != 'html'
    end

    private 
    def fetch_page_data(page_url:, selector:, accept: nil)
      raise NotImplementedError, 'Subclasses must implement fetch_page_data'
    end
  end
end