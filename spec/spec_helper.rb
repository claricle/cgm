# frozen_string_literal: true

require "eikogram/cgm"
require_relative "support/cgm_builder"
require_relative "support/cgm_fixtures"
require_relative "support/cleartext_fixtures"
require_relative "support/webcgm_fixtures"
require_relative "support/ractor"

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.expect_with :rspec do |expectations|
    expectations.syntax = :expect
  end
end
