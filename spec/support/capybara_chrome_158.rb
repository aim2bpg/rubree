# Temporary backport of https://github.com/teamcapybara/capybara/pull/2868
#
# Chrome 158 rejects the "*" origin that Capybara 3.40.0 passes to
# Storage.clearDataForOrigin when resetting a session. Delete this file once a
# Capybara release newer than 3.40.0 is in the bundle.
if Gem.loaded_specs["capybara"].version == Gem::Version.new("3.40.0")
  require "selenium-webdriver"
  require "capybara/selenium/driver"
  require "capybara/selenium/driver_specializations/chrome_driver"

  module CapybaraChrome158Reset
    def reset!
      # Read before super navigates away to about:blank
      @origin_to_clear = (URI.join(browser.current_url, "/").to_s.chomp("/") if @browser && browser.current_url.start_with?("http"))
      super
    end

    private

    def execute_cdp(cmd, params = {})
      super
    rescue Selenium::WebDriver::Error::InvalidArgumentError
      raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      super(cmd, params.merge(origin: @origin_to_clear)) if @origin_to_clear
    end
  end

  Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChrome158Reset)
end
